#!/usr/bin/env bash
# ==============================================================================
# local-ai-starter — Safe Stack Updater (Linux & macOS)
# ==============================================================================
# Pulls latest configured container images and recreates containers while
# preserving all chat history, accounts, and downloaded Ollama models.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/lib.sh
source "${SCRIPT_DIR}/lib.sh"

header "local-ai-starter — Safe Update"

if [ ! -f "${REPO_ROOT}/.env" ]; then
  err "No .env file found. Run ./setup.sh first."
  exit 1
fi

check_docker

info "Pulling latest Docker images for local-ai-starter..."
(
  cd "$REPO_ROOT"
  docker compose pull
  info "Recreating containers (volumes and .env remain intact)..."
  docker compose up -d
)

ok "Update complete! Run ./scripts/doctor.sh to verify health."
