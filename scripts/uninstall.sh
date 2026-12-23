#!/usr/bin/env bash
# ==============================================================================
# local-ai-starter — Safe Uninstall (Only touches local-ai-starter resources)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/lib.sh
source "${SCRIPT_DIR}/lib.sh"

header "local-ai-starter — Safe Uninstall"

if [ ! -f "${REPO_ROOT}/.env" ]; then
  warn "No .env found in ${REPO_ROOT}. Nothing to uninstall."
  exit 0
fi

check_docker

printf "This will stop and remove ONLY containers belonging to this project (%s).\n" "$REPO_ROOT"
printf "Any other Docker containers or native host Ollama installations will NOT be touched.\n\n"
printf "Choose uninstall mode:\n"
printf "  [1] Stop & remove containers only (KEEPS chat history & downloaded models)\n"
printf "  [2] Stop & remove containers AND local-ai-starter Docker volumes (DELETES data)\n"
printf "  [3] Cancel\n"
printf "Choose [1/2/3] (default 3): "
read -r choice || choice="3"

case "${choice:-3}" in
  1)
    (cd "$REPO_ROOT" && docker compose down)
    ok "Stopped and removed local-ai-starter containers. Your data volumes and .env are preserved."
    ;;
  2)
    printf "Type DELETE to confirm removing local-ai-starter Docker volumes: "
    read -r confirm || confirm=""
    if [ "$confirm" = "DELETE" ]; then
      (cd "$REPO_ROOT" && docker compose down -v)
      ok "Removed local-ai-starter containers and project volumes."
    else
      info "Cancelled."
    fi
    ;;
  *)
    info "Cancelled."
    ;;
esac
