#!/usr/bin/env bash
# ==============================================================================
# local-ai-starter — Guided Interactive Setup (Linux & macOS)
# ==============================================================================
# Usage:
#   ./setup.sh            Run interactive guided setup
#   ./setup.sh --dry-run  Preview detection, ports & models without changing anything
#   ./setup.sh --help     Show help
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib.sh
source "${SCRIPT_DIR}/scripts/lib.sh"

DRY_RUN=0
for arg in "$@"; do
  case "$arg" in
    --dry-run|-n)
      DRY_RUN=1
      ;;
    --help|-h)
      cat <<'USAGE'
local-ai-starter — Cross-platform Local AI Setup (Ollama + Open WebUI)

Usage:
  ./setup.sh            Run full guided setup
  ./setup.sh --dry-run  Check OS, GPU, ports, and compatible models without making changes
  ./setup.sh --help     Show this help message
USAGE
      exit 0
      ;;
    *)
      err "Unknown option: $arg (use --help for usage)"
      exit 1
      ;;
  esac
done

ENV_FILE="${SCRIPT_DIR}/.env"
CATALOG_FILE="${SCRIPT_DIR}/models/catalog.json"

printf "%b" "$C_BOLD$C_CYAN"
cat <<'BANNER'
========================================================================
   local-ai-starter — Private Local AI Setup (Ollama + Open WebUI)
========================================================================
BANNER
printf "%b\n" "$C_RESET"

if [ "$DRY_RUN" -eq 1 ]; then
  warn "DRY-RUN MODE enabled: no files, containers, or services will be modified."
else
  # Ensure helper scripts are executable (covers GitHub ZIP downloads)
  chmod +x "${SCRIPT_DIR}/setup.sh" "${SCRIPT_DIR}/scripts/"*.sh 2>/dev/null || true
fi

# ------------------------------------------------------------------------------
# Step 1: Prerequisites & Disk Space
# ------------------------------------------------------------------------------
header "Step 1/6 — Checking Prerequisites"
detect_hardware
ok "Operating System: ${OS_TYPE} (${ARCH_TYPE})"

if ! check_docker; then
  if [ "$DRY_RUN" -eq 1 ]; then
    warn "Docker check failed above (continuing because --dry-run is active)."
  else
    exit 1
  fi
else
  ok "Docker and Docker Compose v2 are running."
fi

FREE_GB="$(free_disk_gb "$SCRIPT_DIR")"
if [ "$FREE_GB" -gt 0 ] && [ "$FREE_GB" -lt 10 ]; then
  warn "Low free disk space detected (~${FREE_GB} GB). Docker images + a 7B-9B model typically need 12-15 GB."
elif [ "$FREE_GB" -gt 0 ]; then
  ok "Available disk space: ~${FREE_GB} GB"
fi

# ------------------------------------------------------------------------------
# Step 2: Hardware Auto-Detection
# ------------------------------------------------------------------------------
header "Step 2/6 — Detecting Hardware"
info "System RAM : ${SYSTEM_RAM_GB} GB"
info "GPU        : ${GPU_NAME}"
if [ "$GPU_VENDOR" = "apple" ]; then
  info "Usable VRAM: ~${VRAM_GB} GB (Apple Unified Memory / Metal)"
elif [ "$VRAM_GB" -gt 0 ]; then
  info "VRAM       : ${VRAM_GB} GB (${GPU_COUNT} GPU(s) detected)"
else
  info "VRAM       : None (CPU inference mode)"
fi
ok "Recommended hardware preset: ${RECOMMENDED_PRESET}"

# ------------------------------------------------------------------------------
# Step 3: Runtime Mode & Port Conflict Detection (Safe for Existing Setups!)
# ------------------------------------------------------------------------------
header "Step 3/6 — Checking Ports & Existing Services"

OLLAMA_MODE="docker"
COMPOSE_FILE="docker-compose.yml"
OLLAMA_PORT="11434"
OLLAMA_BASE_URL="http://ollama:11434"
WEBUI_PORT="3000"
WEBUI_BIND_ADDR="127.0.0.1"
OLLAMA_BIND_ADDR="127.0.0.1"

HOST_OLLAMA_UP=0
OWN_OLLAMA_RUNNING=0
EXISTING_OLLAMA_PORT=""
if [ -f "$ENV_FILE" ]; then
  EXISTING_OLLAMA_PORT="$(read_env_value "$ENV_FILE" "OLLAMA_PORT" || true)"
  if command -v docker >/dev/null 2>&1 && (cd "$SCRIPT_DIR" && docker compose ps --status running --services 2>/dev/null | grep -qx "ollama"); then
    OWN_OLLAMA_RUNNING=1
  fi
fi

if [ "$OWN_OLLAMA_RUNNING" -eq 0 ] && is_ollama_responding "http://127.0.0.1:11434"; then
  HOST_OLLAMA_UP=1
fi

if [ "$OWN_OLLAMA_RUNNING" -eq 1 ]; then
  OLLAMA_MODE="docker"
  OLLAMA_PORT="${EXISTING_OLLAMA_PORT:-11434}"
  OLLAMA_BASE_URL="http://ollama:11434"
  ok "Keeping existing local-ai-starter Docker Ollama on port ${OLLAMA_PORT}."
elif [ "$OS_TYPE" = "macos" ]; then
  info "macOS detected: Open WebUI runs in Docker while native macOS Ollama provides Metal GPU speed."
  OLLAMA_MODE="host"
  COMPOSE_FILE="compose/host-ollama-macos.yml"
  OLLAMA_BASE_URL="http://host.docker.internal:11434"
  if [ "$HOST_OLLAMA_UP" -eq 1 ]; then
    ok "Native macOS Ollama is already running on http://127.0.0.1:11434"
  else
    warn "Native macOS Ollama is not responding on http://127.0.0.1:11434 yet."
    info "Install/start Ollama for macOS from https://ollama.com/download/mac before chatting."
  fi
else
  # Linux runtime detection
  if [ "$HOST_OLLAMA_UP" -eq 1 ]; then
    ok "Existing Ollama server detected on http://127.0.0.1:11434!"
    if [ "$DRY_RUN" -eq 1 ]; then
      info "[Dry-Run] Would offer: (1) Reuse existing host Ollama [Recommended] or (2) Run isolated Docker Ollama on a free port."
      OLLAMA_MODE="host"
      COMPOSE_FILE="compose/host-ollama-linux.yml"
      OLLAMA_BASE_URL="http://127.0.0.1:11434"
    else
      printf "\nHow would you like to connect Ollama?\n"
      printf "  [1] Reuse your existing host Ollama at 127.0.0.1:11434 (Recommended — zero duplicate models)\n"
      printf "  [2] Run a separate isolated Docker Ollama container on a different port\n"
      printf "Choose [1/2] (default 1): "
      read -r ollama_choice || ollama_choice=""
      ollama_choice="${ollama_choice:-1}"
      if [ "$ollama_choice" = "2" ]; then
        OLLAMA_MODE="docker"
        OLLAMA_PORT="$(find_next_free_port 11435)"
        OLLAMA_BASE_URL="http://ollama:11434"
        info "Isolated Docker Ollama will bind to 127.0.0.1:${OLLAMA_PORT}"
      else
        OLLAMA_MODE="host"
        COMPOSE_FILE="compose/host-ollama-linux.yml"
        OLLAMA_BASE_URL="http://127.0.0.1:11434"
        ok "Reusing existing host Ollama (127.0.0.1:11434)."
      fi
    fi
  elif is_port_in_use 11434; then
    OLLAMA_PORT="$(find_next_free_port 11435)"
    warn "Port 11434 is used by another process. Docker Ollama will use 127.0.0.1:${OLLAMA_PORT}."
  fi
fi

# If running Ollama in Docker on Linux, check GPU passthrough safely
if [ "$OS_TYPE" != "macos" ] && [ "$OLLAMA_MODE" = "docker" ]; then
  if [ "$GPU_VENDOR" = "nvidia" ]; then
    if check_docker_nvidia_support; then
      COMPOSE_FILE="docker-compose.yml:compose/nvidia.yml"
      ok "NVIDIA Docker GPU runtime detected — enabling compose/nvidia.yml."
    else
      warn "NVIDIA GPU (${GPU_NAME}) found on host, but Docker NVIDIA runtime was NOT detected!"
      printf "\nTo enable GPU inside Docker on Linux, install NVIDIA Container Toolkit:\n"
      printf "  https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html\n"
      printf "  Then run: sudo nvidia-ctk runtime configure --runtime=docker && sudo systemctl restart docker\n\n"
      if [ "$DRY_RUN" -eq 1 ]; then
        info "[Dry-Run] Would offer to exit & install GPU toolkit, or continue in CPU mode."
      else
        printf "  [1] Exit now so I can install NVIDIA Container Toolkit (Recommended)\n"
        printf "  [2] Continue in CPU-only mode for now\n"
        printf "Choose [1/2] (default 1): "
        read -r gpu_choice || gpu_choice=""
        gpu_choice="${gpu_choice:-1}"
        if [ "$gpu_choice" != "2" ]; then
          info "Exiting cleanly. Re-run ./setup.sh after restarting Docker."
          exit 0
        fi
        COMPOSE_FILE="docker-compose.yml"
        RECOMMENDED_PRESET="cpu-only"
        warn "Continuing in CPU-only mode."
      fi
    fi
  elif [ "$GPU_VENDOR" = "amd" ]; then
    COMPOSE_FILE="docker-compose.yml:compose/amd.yml"
    ok "AMD ROCm device detected — enabling compose/amd.yml."
  fi
fi

# Check WebUI port (handle re-runs cleanly if our own container already holds EXISTING_WEBUI_PORT)
EXISTING_WEBUI_PORT=""
OWN_WEBUI_RUNNING=0
if [ -f "$ENV_FILE" ]; then
  EXISTING_WEBUI_PORT="$(read_env_value "$ENV_FILE" "WEBUI_PORT" || true)"
  if command -v docker >/dev/null 2>&1 && (cd "$SCRIPT_DIR" && docker compose ps --status running --services 2>/dev/null | grep -qx "open-webui"); then
    OWN_WEBUI_RUNNING=1
  fi
fi

if [ "$OWN_WEBUI_RUNNING" -eq 1 ] && [ -n "$EXISTING_WEBUI_PORT" ]; then
  WEBUI_PORT="$EXISTING_WEBUI_PORT"
  ok "Keeping existing local-ai-starter Open WebUI port: ${WEBUI_PORT}"
elif is_port_in_use "$WEBUI_PORT"; then
  SUGGESTED_PORT="$(find_next_free_port 3001)"
  if is_webui_responding "http://127.0.0.1:${WEBUI_PORT}"; then
    warn "Port ${WEBUI_PORT} already has a running Open WebUI instance!"
  else
    warn "Port ${WEBUI_PORT} is already in use by another application."
  fi
  info "Next available localhost port: ${SUGGESTED_PORT}"
  if [ "$DRY_RUN" -eq 1 ]; then
    WEBUI_PORT="$SUGGESTED_PORT"
  else
    while true; do
      printf "Enter Open WebUI port 1024-65535 (default %s): " "$SUGGESTED_PORT"
      read -r custom_port || custom_port=""
      custom_port="${custom_port:-$SUGGESTED_PORT}"
      if ! is_valid_port "$custom_port"; then
        warn "Invalid port '${custom_port}'. Please enter a number between 1024 and 65535."
        continue
      fi
      if is_port_in_use "$custom_port"; then
        warn "Port ${custom_port} is already in use. Please choose another port."
        continue
      fi
      WEBUI_PORT="$custom_port"
      break
    done
  fi
else
  ok "Port ${WEBUI_PORT} is free for Open WebUI."
fi

# ------------------------------------------------------------------------------
# Step 4: Hardware Preset & .env Configuration
# ------------------------------------------------------------------------------
header "Step 4/6 — Configuring Hardware Preset & .env"

PRESET_KEY="$RECOMMENDED_PRESET"
if [ "$DRY_RUN" -eq 0 ]; then
  printf "Available hardware presets:\n"
  printf "  [1] cpu-only       — No GPU / < 4 GB VRAM (4K context)\n"
  printf "  [2] vram-4-6gb     — 4-6 GB VRAM GPU (4K context, Q8 KV cache)\n"
  printf "  [3] vram-8gb       — 8 GB VRAM GPU (8K context, Flash Attention, Q8 KV cache)\n"
  printf "  [4] vram-12-16gb   — 12-16 GB VRAM GPU (16K context, Flash Attention, Q8 KV cache)\n"
  printf "  [5] vram-24gb-plus — 24 GB+ VRAM GPU (32K context, 2 parallel slots)\n"
  printf "  [6] apple-silicon  — macOS Apple Silicon (Metal Unified Memory)\n"
  printf "Press Enter to accept recommended [%s], or pick 1-6: " "$RECOMMENDED_PRESET"
  read -r preset_choice || preset_choice=""
  case "${preset_choice:-}" in
    1) PRESET_KEY="cpu-only" ;;
    2) PRESET_KEY="vram-4-6gb" ;;
    3) PRESET_KEY="vram-8gb" ;;
    4) PRESET_KEY="vram-12-16gb" ;;
    5) PRESET_KEY="vram-24gb-plus" ;;
    6) PRESET_KEY="apple-silicon" ;;
    "") PRESET_KEY="$RECOMMENDED_PRESET" ;;
    *) warn "Unrecognized choice; using recommended preset: ${RECOMMENDED_PRESET}" ;;
  esac
fi

PRESET_FILE="${SCRIPT_DIR}/config/presets/${PRESET_KEY}.env"
if [ ! -f "$PRESET_FILE" ]; then
  err "Preset file missing: $PRESET_FILE"
  exit 1
fi

P_NUM_PARALLEL="$(read_env_value "$PRESET_FILE" "OLLAMA_NUM_PARALLEL" || echo "1")"
P_MAX_MODELS="$(read_env_value "$PRESET_FILE" "OLLAMA_MAX_LOADED_MODELS" || echo "1")"
P_CONTEXT="$(read_env_value "$PRESET_FILE" "OLLAMA_CONTEXT_LENGTH" || echo "8192")"
P_KEEP_ALIVE="$(read_env_value "$PRESET_FILE" "OLLAMA_KEEP_ALIVE" || echo "5m")"
P_NO_CLOUD="$(read_env_value "$PRESET_FILE" "OLLAMA_NO_CLOUD" || echo "1")"
P_FLASH_ATTN="$(read_env_value "$PRESET_FILE" "OLLAMA_FLASH_ATTENTION" || echo "1")"
P_KV_CACHE="$(read_env_value "$PRESET_FILE" "OLLAMA_KV_CACHE_TYPE" || echo "q8_0")"

info "Selected preset  : ${PRESET_KEY}"
info "Compose stack    : ${COMPOSE_FILE}"
info "Ollama mode/URL  : ${OLLAMA_MODE} (${OLLAMA_BASE_URL})"
info "Open WebUI URL   : http://${WEBUI_BIND_ADDR}:${WEBUI_PORT}"
info "Ollama tuning    : context=${P_CONTEXT}, flash_attn=${P_FLASH_ATTN}, kv_cache=${P_KV_CACHE}, keep_alive=${P_KEEP_ALIVE}"

if [ "$DRY_RUN" -eq 1 ]; then
  header "Step 5/6 — Service Launch (Skipped in Dry-Run)"
  info "[Dry-Run] Would write .env (preserving WEBUI_SECRET_KEY if present) and run: docker compose up -d"

  header "Step 6/6 — Compatible Models Preview (from models/catalog.json)"
  bash "${SCRIPT_DIR}/scripts/select-model.sh" --list

  header "Dry-Run Complete"
  ok "No files or containers were modified. Run './setup.sh' without --dry-run when ready."
  exit 0
fi

# Preserve existing WEBUI_SECRET_KEY if re-running setup
SECRET_KEY=""
if [ -f "$ENV_FILE" ]; then
  EXISTING_KEY="$(read_env_value "$ENV_FILE" "WEBUI_SECRET_KEY" || true)"
  if [ -n "$EXISTING_KEY" ] && [ "$EXISTING_KEY" != "CHANGE_ME_RUN_SETUP_OR_OPENSSL_RAND_HEX_32" ]; then
    SECRET_KEY="$EXISTING_KEY"
    ok "Preserved existing WEBUI_SECRET_KEY from .env (existing logins remain valid)."
  fi
  cp "$ENV_FILE" "${ENV_FILE}.bak"
  info "Backed up previous .env to .env.bak"
fi

if [ -z "$SECRET_KEY" ]; then
  SECRET_KEY="$(generate_secret_key)"
  ok "Generated a new random local WEBUI_SECRET_KEY."
fi

cat >"$ENV_FILE" <<EOF
# Generated by local-ai-starter setup.sh on $(date -u '+%Y-%m-%d %H:%M:%S UTC')
# NEVER commit this file to Git.

COMPOSE_PATH_SEPARATOR=:
COMPOSE_PROJECT_NAME=local-ai-starter
COMPOSE_FILE=${COMPOSE_FILE}

OLLAMA_MODE=${OLLAMA_MODE}
HARDWARE_PRESET=${PRESET_KEY}

WEBUI_BIND_ADDR=${WEBUI_BIND_ADDR}
WEBUI_PORT=${WEBUI_PORT}

OLLAMA_BIND_ADDR=${OLLAMA_BIND_ADDR}
OLLAMA_PORT=${OLLAMA_PORT}
OLLAMA_BASE_URL=${OLLAMA_BASE_URL}

WEBUI_SECRET_KEY=${SECRET_KEY}

OLLAMA_IMAGE=ollama/ollama:latest
OPEN_WEBUI_IMAGE=ghcr.io/open-webui/open-webui:main

OLLAMA_NUM_PARALLEL=${P_NUM_PARALLEL}
OLLAMA_MAX_LOADED_MODELS=${P_MAX_MODELS}
OLLAMA_CONTEXT_LENGTH=${P_CONTEXT}
OLLAMA_KEEP_ALIVE=${P_KEEP_ALIVE}
OLLAMA_NO_CLOUD=${P_NO_CLOUD}
OLLAMA_FLASH_ATTENTION=${P_FLASH_ATTN}
OLLAMA_KV_CACHE_TYPE=${P_KV_CACHE}

SCARF_NO_ANALYTICS=true
DO_NOT_TRACK=true
ANONYMIZED_TELEMETRY=false
EOF
chmod 600 "$ENV_FILE" 2>/dev/null || true
ok "Wrote ${ENV_FILE} (mode 600)."

# ------------------------------------------------------------------------------
# Step 5: Launch Services & Wait for Healthchecks
# ------------------------------------------------------------------------------
header "Step 5/6 — Starting Local AI Stack"
info "Pulling/starting Docker services (this may take a few minutes on first run)..."
(
  cd "$SCRIPT_DIR"
  docker compose up -d
)

# Wait for Ollama
OLLAMA_CHECK_URL="http://127.0.0.1:${OLLAMA_PORT}"
info "Waiting for Ollama API at ${OLLAMA_CHECK_URL} ..."
waited=0
while ! is_ollama_responding "$OLLAMA_CHECK_URL"; do
  if [ "$waited" -ge 60 ]; then
    warn "Ollama did not respond within 60s. Check logs with: docker compose logs ollama"
    break
  fi
  sleep 2
  waited=$(( waited + 2 ))
done
if is_ollama_responding "$OLLAMA_CHECK_URL"; then
  ok "Ollama API is ready!"
fi

# Wait for Open WebUI (first boot downloads local embedding model from HuggingFace & initializes SQLite)
WEBUI_CHECK_URL="http://127.0.0.1:${WEBUI_PORT}"
info "Waiting for Open WebUI at ${WEBUI_CHECK_URL}/health ..."
info "(First boot downloads Open WebUI's local embedding model & initializes DB — usually 1-4 minutes once.)"
waited=0
while ! is_webui_responding "$WEBUI_CHECK_URL"; do
  if [ "$waited" -ge 300 ]; then
    warn "Open WebUI is still starting after 300s. Check logs with: docker compose logs -f open-webui"
    break
  fi
  sleep 3
  waited=$(( waited + 3 ))
  if [ $(( waited % 15 )) -eq 0 ]; then
    info "Still initializing Open WebUI (${waited}s elapsed)..."
  fi
done
if is_webui_responding "$WEBUI_CHECK_URL"; then
  ok "Open WebUI is healthy and ready!"
fi

# ------------------------------------------------------------------------------
# Step 6: Hardware-Matched Model Selection & Download
# ------------------------------------------------------------------------------
header "Step 6/6 — Select AI Model(s) to Download"
bash "${SCRIPT_DIR}/scripts/select-model.sh"

# ------------------------------------------------------------------------------
# Completion Summary
# ------------------------------------------------------------------------------
header "Setup Complete!"
printf "%b  Open WebUI URL :%b http://%s:%s\n" "$C_BOLD" "$C_RESET" "$WEBUI_BIND_ADDR" "$WEBUI_PORT"
printf "%b  Ollama Mode    :%b %s (%s)\n" "$C_BOLD" "$C_RESET" "$OLLAMA_MODE" "$OLLAMA_BASE_URL"
printf "%b  Hardware Preset:%b %s\n\n" "$C_BOLD" "$C_RESET" "$PRESET_KEY"

printf "%bFirst-time login note:%b\n" "$C_YELLOW" "$C_RESET"
printf "  When you open http://%s:%s, Open WebUI asks you to create an Admin account.\n" "$WEBUI_BIND_ADDR" "$WEBUI_PORT"
printf "  This account is stored 100%% locally in your Docker volume — nothing is sent to the cloud.\n\n"

printf "%bUseful day-2 commands:%b\n" "$C_BOLD" "$C_RESET"
printf "  Add or remove models : ./scripts/select-model.sh\n"
printf "  Check health & GPU   : ./scripts/doctor.sh\n"
printf "  Update containers    : ./scripts/update.sh\n"
printf "  Stop / Start / Logs  : docker compose down  |  up -d  |  logs -f\n"
printf "  Full control guide   : docs/USAGE.md\n"
