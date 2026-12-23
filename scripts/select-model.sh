#!/usr/bin/env bash
# ==============================================================================
# local-ai-starter — Hardware-Aware Interactive Model Selector (Linux & macOS)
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

if [ "$VRAM_GB" -gt 0 ]; then
  ui_kv "Hardware" "${GPU_NAME} (${VRAM_GB} GB VRAM, ${SYSTEM_RAM_GB} GB RAM)"
else
  ui_kv "Hardware" "${GPU_NAME} (${SYSTEM_RAM_GB} GB RAM)"
fi

OLLAMA_PORT="$(read_env_value "${REPO_ROOT}/.env" "OLLAMA_PORT" 2>/dev/null || echo "11434")"
OLLAMA_READY=0
if is_ollama_responding "http://127.0.0.1:${OLLAMA_PORT}"; then
  OLLAMA_READY=1
  printf "\n  %bCurrently installed models:%b\n" "$C_BOLD" "$C_RESET"
  run_ollama_cmd "$REPO_ROOT" list 2>/dev/null | sed 's/^/    /' || true
fi

CATALOG_ROWS="$(load_catalog_rows "$CATALOG_FILE")"
TABLE_RULE="$(repeat_char "$BOX_H" 98)"

printf "\n  %bModel Catalog (matched to your hardware):%b\n" "$C_BOLD" "$C_RESET"
printf "  %b%-4s  %-8s  %-20s  %-16s  %-8s  %s%b\n" "$C_DIM" "#" "FIT" "MODEL TAG" "CATEGORY" "SIZE" "DESCRIPTION" "$C_RESET"
printf "  %b%s%b\n" "$C_DIM" "$TABLE_RULE" "$C_RESET"

TAGS=()
SIZES=()
FITS=()
COUNT=0

while IFS=$'\t' read -r _ tag _ category size_gb min_vram rec_vram min_ram desc; do
  [ -z "$tag" ] && continue
  fit="$(compute_fit_label "$min_vram" "$rec_vram" "$min_ram")"
  COUNT=$(( COUNT + 1 ))
  TAGS[COUNT]="$tag"
  SIZES[COUNT]="$size_gb"
  FITS[COUNT]="$fit"

  case "$fit" in
    FIT)   badge="${C_BGREEN}${SYM_FIT} FIT  ${C_RESET}" ;;
    TIGHT) badge="${C_BYELLOW}${SYM_TIGHT} TIGHT${C_RESET}" ;;
    *)     badge="${C_RED}${SYM_LARGE} LARGE${C_RESET}" ;;
  esac

  printf "  %b[%2d]%b  %b   %b%-20s%b  %-16s  %5s GB  %b%s%b\n" \
    "$C_BCYAN" "$COUNT" "$C_RESET" \
    "$badge" \
    "$C_BOLD" "$tag" "$C_RESET" \
    "$category" \
    "$size_gb" \
    "$C_DIM" "$desc" "$C_RESET"
done <<EOF
$CATALOG_ROWS
EOF

printf "  %b%s%b\n" "$C_DIM" "$TABLE_RULE" "$C_RESET"
printf "  %b%s FIT%b full GPU speed   %b%s TIGHT%b may reduce speed/context   %b%s LARGE%b exceeds VRAM\n" \
  "$C_BGREEN" "$SYM_FIT" "$C_RESET" \
  "$C_BYELLOW" "$SYM_TIGHT" "$C_RESET" \
  "$C_RED" "$SYM_LARGE" "$C_RESET"

if [ "$LIST_ONLY" -eq 1 ]; then
  exit 0
fi

if [ "$OLLAMA_READY" -eq 0 ]; then
  printf "\n"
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
    ui_prompt "Continue downloading ${tag} anyway? [y/N]: "
    read -r confirm_large || confirm_large="n"
    case "${confirm_large:-n}" in
      y|Y|yes|YES) ;;
      *) info "Skipped ${tag}."; return 0 ;;
    esac
  fi

  local free_gb need_gb size_int
  free_gb="$(free_disk_gb "$REPO_ROOT")"
  size_int="$(printf "%s" "$size_gb" | awk -F'.' '{print $1+1}')"
  need_gb=$(( size_int + 3 ))
  if [ "$free_gb" -gt 0 ] && [ "$size_gb" != "0" ] && [ "$free_gb" -lt "$need_gb" ]; then
    warn "Low disk space: ~${free_gb} GB free, recommended at least ${need_gb} GB for ${tag}."
    ui_prompt "Proceed anyway? [y/N]: "
    read -r confirm_disk || confirm_disk="n"
    case "${confirm_disk:-n}" in
      y|Y|yes|YES) ;;
      *) info "Skipped ${tag}."; return 0 ;;
    esac
  fi

  info "Downloading ${C_BOLD}${tag}${C_RESET} from Ollama registry (resumes automatically if interrupted)..."
  if run_ollama_cmd "$REPO_ROOT" pull "$tag"; then
    ok "Successfully downloaded ${tag}!"
  else
    err "Failed to pull '${tag}'. Verify the tag exists at https://ollama.com/library and check your internet connection."
  fi
}

printf "\n  %bWhat would you like to do?%b\n" "$C_BOLD" "$C_RESET"
printf "    %b1,5,16%b  Download model(s) by number (comma-separated)\n" "$C_BCYAN" "$C_RESET"
printf "    %b[C]%b     Download any custom tag from https://ollama.com/library\n" "$C_BCYAN" "$C_RESET"
printf "    %b[R]%b     Remove an installed model\n" "$C_BCYAN" "$C_RESET"
printf "    %b[U]%b     Unload a loaded model from GPU VRAM (ollama stop)\n" "$C_BCYAN" "$C_RESET"
printf "    %b[S]%b     Skip / Done\n" "$C_BCYAN" "$C_RESET"
ui_prompt "Your choice [S]: "
read -r selection || selection="S"

case "${selection:-S}" in
  s|S|q|Q|"")
    info "No model changes made."
    exit 0
    ;;
  c|C)
    ui_prompt "Enter exact Ollama model tag (e.g., mistral:7b or phi4:14b): "
    read -r custom_tag || custom_tag=""
    custom_tag="$(printf "%s" "$custom_tag" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    if [ -n "$custom_tag" ]; then
      pull_one_model "$custom_tag" "0" "CUSTOM"
    fi
    exit 0
    ;;
  r|R)
    ui_prompt "Enter exact installed model tag to remove: "
    read -r rm_tag || rm_tag=""
    rm_tag="$(printf "%s" "$rm_tag" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    if [ -n "$rm_tag" ]; then
      if run_ollama_cmd "$REPO_ROOT" rm "$rm_tag"; then
        ok "Removed ${rm_tag}."
      else
        err "Could not remove ${rm_tag}."
      fi
    fi
    exit 0
    ;;
  u|U)
    printf "\n  %bCurrently loaded models:%b\n" "$C_BOLD" "$C_RESET"
    run_ollama_cmd "$REPO_ROOT" ps 2>/dev/null | sed 's/^/    /' || true
    ui_prompt "Enter exact model tag to unload from VRAM: "
    read -r stop_tag || stop_tag=""
    stop_tag="$(printf "%s" "$stop_tag" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    if [ -n "$stop_tag" ]; then
      if run_ollama_cmd "$REPO_ROOT" stop "$stop_tag"; then
        ok "Unloaded ${stop_tag} from VRAM."
      else
        err "Could not unload ${stop_tag}."
      fi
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
