#!/usr/bin/env bash
# ==============================================================================
# local-ai-starter — Health, GPU, Config & Port Diagnostics (Linux & macOS)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/lib.sh
source "${SCRIPT_DIR}/lib.sh"

PASS_COUNT=0
WARN_COUNT=0
FAIL_COUNT=0

check_pass() { ok "$*"; PASS_COUNT=$(( PASS_COUNT + 1 )); }
check_warn() { warn "$*"; WARN_COUNT=$(( WARN_COUNT + 1 )); }
check_fail() { err "$*"; FAIL_COUNT=$(( FAIL_COUNT + 1 )); }

ui_banner "local-ai-starter Doctor" "System, Docker, Security, GPU Offload & Service Health Check"

# 1. System & Hardware
header "System & Hardware"
detect_hardware
check_pass "OS: ${OS_TYPE} (${ARCH_TYPE}) | RAM: ${SYSTEM_RAM_GB} GB | GPU: ${GPU_NAME} (${VRAM_GB} GB usable VRAM)"
info "Recommended hardware preset: ${RECOMMENDED_PRESET}"

FREE_GB="$(free_disk_gb "$REPO_ROOT")"
if [ "$FREE_GB" -ge 10 ]; then
  check_pass "Free disk space: ~${FREE_GB} GB"
else
  check_warn "Low free disk space: ~${FREE_GB} GB (recommend at least 10 GB free)"
fi

# 2. Docker & Configuration
header "Docker & Local Configuration"
ENV_FILE="${REPO_ROOT}/.env"
OLLAMA_PORT="11434"
WEBUI_PORT="3000"
OLLAMA_MODE="unknown"
if [ -f "$ENV_FILE" ]; then
  OLLAMA_PORT="$(read_env_value "$ENV_FILE" "OLLAMA_PORT" || echo "11434")"
  WEBUI_PORT="$(read_env_value "$ENV_FILE" "WEBUI_PORT" || echo "3000")"
  OLLAMA_MODE="$(read_env_value "$ENV_FILE" "OLLAMA_MODE" || echo "docker")"
fi

if check_docker; then
  check_pass "Docker daemon and Compose v2 are operational."
  if [ "$OS_TYPE" = "linux" ] && [ "$GPU_VENDOR" = "nvidia" ] && [ "$OLLAMA_MODE" != "host" ]; then
    if check_docker_nvidia_support; then
      check_pass "Docker NVIDIA GPU runtime is available."
    else
      check_warn "Host has NVIDIA GPU, but Docker NVIDIA runtime was not detected (only needed if running Ollama inside Docker)."
    fi
  fi
else
  check_fail "Docker check failed."
fi

if [ -f "$ENV_FILE" ]; then
  check_pass "Found local configuration: .env"
  WEBUI_BIND="$(read_env_value "$ENV_FILE" "WEBUI_BIND_ADDR" || echo "127.0.0.1")"
  NO_CLOUD="$(read_env_value "$ENV_FILE" "OLLAMA_NO_CLOUD" || echo "0")"
  SECRET_KEY="$(read_env_value "$ENV_FILE" "WEBUI_SECRET_KEY" || echo "")"

  if [ -z "$SECRET_KEY" ] || [ "$SECRET_KEY" = "CHANGE_ME_RUN_SETUP_OR_OPENSSL_RAND_HEX_32" ]; then
    check_fail "WEBUI_SECRET_KEY is missing or still using placeholder! Re-run ./setup.sh."
  else
    check_pass "WEBUI_SECRET_KEY is configured."
  fi

  if [ "$WEBUI_BIND" = "127.0.0.1" ]; then
    check_pass "Open WebUI is bound strictly to localhost (127.0.0.1:${WEBUI_PORT})."
  else
    check_warn "Open WebUI bind address is '${WEBUI_BIND}' (exposed beyond localhost — verify firewall/auth)."
  fi

  if [ "$NO_CLOUD" = "1" ]; then
    check_pass "OLLAMA_NO_CLOUD=1 (100% local inference enforced)."
  else
    check_warn "OLLAMA_NO_CLOUD is not set to 1."
  fi
else
  check_warn "No .env file found yet (run ./setup.sh to generate one). Checking default ports 11434 & 3000..."
fi

# 3. Services & GPU Offload
header "Services & GPU Offload"
OLLAMA_URL="http://127.0.0.1:${OLLAMA_PORT}"
if is_ollama_responding "$OLLAMA_URL"; then
  ver="$(curl --silent --max-time 3 "${OLLAMA_URL}/api/version" 2>/dev/null || echo "reachable")"
  check_pass "Ollama API responding at ${OLLAMA_URL} (${ver})"
  if [ -f "$ENV_FILE" ] || command -v ollama >/dev/null 2>&1; then
    printf "\n  %bInstalled models:%b\n" "$C_BOLD" "$C_RESET"
    if [ -f "$ENV_FILE" ]; then
      run_ollama_cmd "$REPO_ROOT" list 2>/dev/null | sed 's/^/    /' || true
      printf "\n  %bCurrently loaded models (GPU/CPU offload via 'ollama ps'):%b\n" "$C_BOLD" "$C_RESET"
      run_ollama_cmd "$REPO_ROOT" ps 2>/dev/null | sed 's/^/    /' || true
    else
      ollama list 2>/dev/null | sed 's/^/    /' || true
      printf "\n  %bCurrently loaded models (GPU/CPU offload via 'ollama ps'):%b\n" "$C_BOLD" "$C_RESET"
      ollama ps 2>/dev/null | sed 's/^/    /' || true
    fi
    printf "\n"
  fi
else
  check_warn "Ollama API is not responding at ${OLLAMA_URL}."
fi

WEBUI_URL="http://127.0.0.1:${WEBUI_PORT}"
if is_webui_responding "$WEBUI_URL"; then
  check_pass "Open WebUI is healthy at ${WEBUI_URL}"
else
  check_warn "Open WebUI is not responding at ${WEBUI_URL}/health."
fi

if [ -f "$ENV_FILE" ] && command -v docker >/dev/null 2>&1; then
  printf "\n  %bProject containers:%b\n" "$C_BOLD" "$C_RESET"
  (cd "$REPO_ROOT" && docker compose ps 2>/dev/null | sed 's/^/    /') || true
fi

# Summary Bar
RULE="$(repeat_char "$BOX_H" 68)"
printf "\n%b%s%b\n" "$C_DIM" "$RULE" "$C_RESET"
printf "  %b%s %d passed%b    %b%s %d warnings%b    %b%s %d failed%b\n" \
  "$C_BGREEN" "$SYM_OK" "$PASS_COUNT" "$C_RESET" \
  "$C_BYELLOW" "$SYM_WARN" "$WARN_COUNT" "$C_RESET" \
  "$C_BRED" "$SYM_ERR" "$FAIL_COUNT" "$C_RESET"
printf "%b%s%b\n\n" "$C_DIM" "$RULE" "$C_RESET"

[ "$FAIL_COUNT" -eq 0 ]
