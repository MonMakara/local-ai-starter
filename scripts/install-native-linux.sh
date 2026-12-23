#!/usr/bin/env bash
# ==============================================================================
# local-ai-starter — Optional Native Linux systemd Ollama Installer
# ==============================================================================
# Mirrors a tuned native Linux setup:
#   - Official Ollama systemd service (/etc/systemd/system/ollama.service)
#   - Hardware-tuned /etc/systemd/system/ollama.service.d/override.conf
#   - Bound strictly to 127.0.0.1:11434 with OLLAMA_NO_CLOUD=1
#
# Usage:
#   ./scripts/install-native-linux.sh [--preset vram-8gb] [--dry-run]
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/lib.sh
source "${SCRIPT_DIR}/lib.sh"

DRY_RUN=0
PRESET_OVERRIDE=""

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run|-n) DRY_RUN=1; shift ;;
    --preset) PRESET_OVERRIDE="${2:-}"; shift 2 ;;
    --help|-h)
      printf "Usage: ./scripts/install-native-linux.sh [--preset <name>] [--dry-run]\n"
      exit 0
      ;;
    *) err "Unknown argument: $1"; exit 1 ;;
  esac
done

detect_hardware
if [ "$OS_TYPE" != "linux" ]; then
  err "This script is for Linux systemd systems only."
  exit 1
fi

PRESET_KEY="${PRESET_OVERRIDE:-$RECOMMENDED_PRESET}"
PRESET_FILE="${REPO_ROOT}/config/presets/${PRESET_KEY}.env"
if [ ! -f "$PRESET_FILE" ]; then
  err "Preset not found: $PRESET_FILE"
  exit 1
fi

header "Native Linux Ollama systemd Setup (Preset: ${PRESET_KEY})"

P_NUM_PARALLEL="$(read_env_value "$PRESET_FILE" "OLLAMA_NUM_PARALLEL" || echo "1")"
P_MAX_MODELS="$(read_env_value "$PRESET_FILE" "OLLAMA_MAX_LOADED_MODELS" || echo "1")"
P_CONTEXT="$(read_env_value "$PRESET_FILE" "OLLAMA_CONTEXT_LENGTH" || echo "8192")"
P_KEEP_ALIVE="$(read_env_value "$PRESET_FILE" "OLLAMA_KEEP_ALIVE" || echo "5m")"
P_NO_CLOUD="$(read_env_value "$PRESET_FILE" "OLLAMA_NO_CLOUD" || echo "1")"
P_FLASH_ATTN="$(read_env_value "$PRESET_FILE" "OLLAMA_FLASH_ATTENTION" || echo "1")"
P_KV_CACHE="$(read_env_value "$PRESET_FILE" "OLLAMA_KV_CACHE_TYPE" || echo "q8_0")"

OVERRIDE_CONTENT="[Service]
Environment=\"OLLAMA_HOST=127.0.0.1:11434\"
Environment=\"OLLAMA_NUM_PARALLEL=${P_NUM_PARALLEL}\"
Environment=\"OLLAMA_MAX_LOADED_MODELS=${P_MAX_MODELS}\"
Environment=\"OLLAMA_CONTEXT_LENGTH=${P_CONTEXT}\"
Environment=\"OLLAMA_KEEP_ALIVE=${P_KEEP_ALIVE}\"
Environment=\"OLLAMA_NO_CLOUD=${P_NO_CLOUD}\"
Environment=\"OLLAMA_FLASH_ATTENTION=${P_FLASH_ATTN}\"
Environment=\"OLLAMA_KV_CACHE_TYPE=${P_KV_CACHE}\"
"

if [ "$DRY_RUN" -eq 1 ]; then
  warn "DRY-RUN MODE: Would install Ollama (if missing) and write /etc/systemd/system/ollama.service.d/override.conf:"
  printf "\n%s\n" "$OVERRIDE_CONTENT"
  exit 0
fi

if ! command -v ollama >/dev/null 2>&1; then
  info "Installing native Ollama via official installer (https://ollama.com/install.sh)..."
  curl -fsSL https://ollama.com/install.sh | sh
else
  ok "Native Ollama is already installed: $(ollama --version 2>/dev/null || echo 'present')"
fi

info "Writing /etc/systemd/system/ollama.service.d/override.conf (requires sudo)..."
sudo mkdir -p /etc/systemd/system/ollama.service.d
printf "%s" "$OVERRIDE_CONTENT" | sudo tee /etc/systemd/system/ollama.service.d/override.conf >/dev/null
sudo systemctl daemon-reload
sudo systemctl enable ollama
sudo systemctl restart ollama

ok "Native Ollama service is configured and restarted!"
info "Next: run ./setup.sh and choose [1] Reuse existing host Ollama to pair it with Open WebUI."
