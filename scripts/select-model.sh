#!/usr/bin/env bash
# ==============================================================================
# local-ai-starter — Hardware-Aware Interactive Model Selector (Linux & macOS)
# ==============================================================================
# Reads models/catalog.json, compares against detected GPU VRAM / System RAM,
# and lets the user pull one or more models (or custom Ollama tags).
#
# Usage:
#   ./scripts/select-model.sh          Interactive model picker & downloader
#   ./scripts/select-model.sh --list   Print compatibility table only (read-only)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/lib.sh
source "${SCRIPT_DIR}/lib.sh"

LIST_ONLY=0
for arg in "$@"; do
  case "$arg" in
    --list|-l) LIST_ONLY=1 ;;
    --help|-h)
      printf "Usage: ./scripts/select-model.sh [--list]\n"
      exit 0
      ;;
    *)
      err "Unknown option: $arg"
      exit 1
      ;;
  esac
done

CATALOG_FILE="${REPO_ROOT}/models/catalog.json"
detect_hardware

printf "\n%bHardware profile:%b %s" "$C_BOLD" "$C_RESET" "$GPU_NAME"
if [ "$VRAM_GB" -gt 0 ]; then
  printf " (%s GB VRAM, %s GB RAM)\n" "$VRAM_GB" "$SYSTEM_RAM_GB"
else
  printf " (%s GB RAM)\n" "$SYSTEM_RAM_GB"
fi

# Show already-installed models if Ollama is reachable
OLLAMA_PORT="$(read_env_value "${REPO_ROOT}/.env" "OLLAMA_PORT" 2>/dev/null || echo "11434")"
OLLAMA_READY=0
if is_ollama_responding "http://127.0.0.1:${OLLAMA_PORT}"; then
  OLLAMA_READY=1
  printf "\n%bCurrently installed models:%b\n" "$C_BOLD" "$C_RESET"
  run_ollama_cmd "$REPO_ROOT" list 2>/dev/null | sed 's/^/  /' || true
fi

CATALOG_ROWS="$(load_catalog_rows "$CATALOG_FILE")"

printf "\n%bAvailable models from models/catalog.json:%b\n" "$C_BOLD" "$C_RESET"
printf "  %-4s %-8s %-22s %-16s %-8s %s\n" "#" "FIT" "MODEL TAG" "CATEGORY" "SIZE" "NOTES"
printf "  %s\n" "----------------------------------------------------------------------------------------------------"

# Store rows in simple indexed arrays (Bash 3.2 compatible)
TAGS=()
SIZES=()
FITS=()
COUNT=0

while IFS=$'\t' read -r idx tag name category size_gb min_vram rec_vram min_ram desc; do
  [ -z "$tag" ] && continue
  fit="$(compute_fit_label "$min_vram" "$rec_vram" "$min_ram")"
  COUNT=$(( COUNT + 1 ))
  TAGS[COUNT]="$tag"
  SIZES[COUNT]="$size_gb"
  FITS[COUNT]="$fit"

  case "$fit" in
    FIT)   badge="${C_GREEN}[FIT]  ${C_RESET}" ;;
    TIGHT) badge="${C_YELLOW}[TIGHT]${C_RESET}" ;;
    *)     badge="${C_RED}[LARGE]${C_RESET}" ;;
  esac

  printf "  [%2d] %b %-22s %-16s %5s GB %s\n" "$COUNT" "$badge" "$tag" "$category" "$size_gb" "$desc"
done <<EOF
$CATALOG_ROWS
EOF

printf "\n  Legend: %b[FIT]%b = full GPU speed  |  %b[TIGHT]%b = may reduce speed/context  |  %b[LARGE]%b = exceeds detected VRAM\n" \
  "$C_GREEN" "$C_RESET" "$C_YELLOW" "$C_RESET" "$C_RED" "$C_RESET"

if [ "$LIST_ONLY" -eq 1 ]; then
  exit 0
fi

if [ "$OLLAMA_READY" -eq 0 ]; then
  warn "Ollama is not responding at http://127.0.0.1:${OLLAMA_PORT}."
  info "Start your stack first ('docker compose up -d' or start native Ollama), then re-run ./scripts/select-model.sh."
  exit 1
fi

pull_one_model() {
  local tag="$1"
  local size_gb="${2:-0}"
  local fit="${3:-UNKNOWN}"

  if [ "$fit" = "LARGE" ]; then
    warn "${tag} exceeds your detected hardware budget and may run very slowly or fail to load."
    printf "Continue downloading %s anyway? [y/N]: " "$tag"
    read -r confirm_large || confirm_large="n"
    case "${confirm_large:-n}" in
      y|Y|yes|YES) ;;
      *) info "Skipped ${tag}."; return 0 ;;
    esac
  fi

  # Check free disk space (size_gb + 3 GB safety margin)
  local free_gb need_gb size_int
  free_gb="$(free_disk_gb "$REPO_ROOT")"
  size_int="$(printf "%s" "$size_gb" | awk -F'.' '{print $1+1}')"
  need_gb=$(( size_int + 3 ))
  if [ "$free_gb" -gt 0 ] && [ "$size_gb" != "0" ] && [ "$free_gb" -lt "$need_gb" ]; then
    warn "Low disk space: ~${free_gb} GB free, recommended at least ${need_gb} GB for ${tag}."
    printf "Proceed anyway? [y/N]: "
    read -r confirm_disk || confirm_disk="n"
    case "${confirm_disk:-n}" in
      y|Y|yes|YES) ;;
      *) info "Skipped ${tag}."; return 0 ;;
    esac
  fi

  info "Downloading ${tag} from Ollama registry (resumes automatically if interrupted)..."
  if run_ollama_cmd "$REPO_ROOT" pull "$tag"; then
    ok "Successfully downloaded ${tag}!"
  else
    err "Failed to pull '${tag}'. Verify the tag exists at https://ollama.com/library and check your internet connection."
  fi
}

printf "\nOptions:\n"
printf "  Enter model numbers separated by commas (example: 5,7,16)\n"
printf "  [C] Download a custom model tag from https://ollama.com/library\n"
printf "  [R] Remove an installed model\n"
printf "  [U] Unload a loaded model from GPU VRAM (ollama stop)\n"
printf "  [S] Skip / Done\n"
printf "Your selection: "
read -r selection || selection="S"

case "${selection:-S}" in
  s|S|q|Q|"")
    info "No model changes made."
    exit 0
    ;;
  c|C)
    printf "Enter exact Ollama model tag (e.g., mistral:7b or phi4:14b): "
    read -r custom_tag || custom_tag=""
    custom_tag="$(printf "%s" "$custom_tag" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    if [ -n "$custom_tag" ]; then
      pull_one_model "$custom_tag" "0" "CUSTOM"
    fi
    exit 0
    ;;
  r|R)
    printf "Enter exact installed model tag to remove: "
    read -r rm_tag || rm_tag=""
    rm_tag="$(printf "%s" "$rm_tag" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    if [ -n "$rm_tag" ]; then
      run_ollama_cmd "$REPO_ROOT" rm "$rm_tag" && ok "Removed ${rm_tag}." || err "Could not remove ${rm_tag}."
    fi
    exit 0
    ;;
  u|U)
    printf "\nCurrently loaded models:\n"
    run_ollama_cmd "$REPO_ROOT" ps 2>/dev/null | sed 's/^/  /' || true
    printf "Enter exact model tag to unload from VRAM: "
    read -r stop_tag || stop_tag=""
    stop_tag="$(printf "%s" "$stop_tag" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    if [ -n "$stop_tag" ]; then
      run_ollama_cmd "$REPO_ROOT" stop "$stop_tag" && ok "Unloaded ${stop_tag} from VRAM." || err "Could not unload ${stop_tag}."
    fi
    exit 0
    ;;
  *)
    PICKS=()
    IFS=',' read -r -a PICKS <<EOF
$selection
EOF
    for raw in ${PICKS[@]+"${PICKS[@]}"}; do
      num="$(printf "%s" "$raw" | tr -dc '0-9')"
      if [ -n "$num" ] && [ "$num" -ge 1 ] && [ "$num" -le "$COUNT" ] 2>/dev/null; then
        pull_one_model "${TAGS[num]}" "${SIZES[num]}" "${FITS[num]}"
      else
        warn "Ignoring invalid selection: '${raw}'"
      fi
    done
    ;;
esac
