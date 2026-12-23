#!/usr/bin/env bash
# shellcheck disable=SC2034
# ==============================================================================
# local-ai-starter — Shared Shell Library (Bash 3.2+ compatible for macOS/Linux)
# ==============================================================================
# Note: SC2034 is disabled file-wide because this library intentionally defines
# shared UI constants and hardware variables consumed by sourcing scripts.

# --- Terminal Capabilities (Color + UTF-8 Detection) --------------------------
USE_COLOR=0
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != "dumb" ]; then
  USE_COLOR=1
fi

USE_UTF8=0
case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
  *UTF-8*|*utf-8*|*utf8*|*UTF8*) USE_UTF8=1 ;;
esac

if [ "$USE_COLOR" -eq 1 ]; then
  C_RESET='\033[0m'
  C_BOLD='\033[1m'
  C_DIM='\033[2m'
  C_UNDERLINE='\033[4m'
  C_RED='\033[0;31m'
  C_GREEN='\033[0;32m'
  C_YELLOW='\033[0;33m'
  C_BLUE='\033[0;34m'
  C_MAGENTA='\033[0;35m'
  C_CYAN='\033[0;36m'
  C_BGREEN='\033[1;32m'
  C_BCYAN='\033[1;36m'
  C_BYELLOW='\033[1;33m'
  C_BRED='\033[1;31m'
else
  C_RESET=''
  C_BOLD=''
  C_DIM=''
  C_UNDERLINE=''
  C_RED=''
  C_GREEN=''
  C_YELLOW=''
  C_BLUE=''
  C_MAGENTA=''
  C_CYAN=''
  C_BGREEN=''
  C_BCYAN=''
  C_BYELLOW=''
  C_BRED=''
fi

if [ "$USE_UTF8" -eq 1 ]; then
  SYM_OK="✔"
  SYM_INFO="ℹ"
  SYM_WARN="▲"
  SYM_ERR="✖"
  SYM_PROMPT="❯"
  SYM_BULLET="•"
  SYM_FIT="●"
  SYM_TIGHT="◐"
  SYM_LARGE="○"
  BOX_TL="╭"
  BOX_TR="╮"
  BOX_BL="╰"
  BOX_BR="╯"
  BOX_H="─"
  BOX_V="│"
  BAR_FULL="█"
  BAR_EMPTY="░"
else
  SYM_OK="[OK]"
  SYM_INFO="[i]"
  SYM_WARN="[!]"
  SYM_ERR="[X]"
  SYM_PROMPT=">"
  SYM_BULLET="-"
  SYM_FIT="*"
  SYM_TIGHT="~"
  SYM_LARGE="x"
  BOX_TL="+"
  BOX_TR="+"
  BOX_BL="+"
  BOX_BR="+"
  BOX_H="-"
  BOX_V="|"
  BAR_FULL="#"
  BAR_EMPTY="-"
fi

# --- Friendly UI Primitives ---------------------------------------------------
repeat_char() {
  local ch="$1" count="$2" i=0 out=""
  while [ "$i" -lt "$count" ]; do
    out="${out}${ch}"
    i=$(( i + 1 ))
  done
  printf "%s" "$out"
}

ui_banner() {
  local title="$1"
  local subtitle="${2:-}"
  local color="${3:-$C_BCYAN}"
  local width=66
  local border
  border="$(repeat_char "$BOX_H" "$width")"
  printf "\n%b%s%s%s%b\n" "$color" "$BOX_TL" "$border" "$BOX_TR" "$C_RESET"
  printf "%b%s%b  %b%-62s%b  %b%s%b\n" "$color" "$BOX_V" "$C_RESET" "$C_BOLD" "$title" "$C_RESET" "$color" "$BOX_V" "$C_RESET"
  if [ -n "$subtitle" ]; then
    printf "%b%s%b  %b%-62s%b  %b%s%b\n" "$color" "$BOX_V" "$C_RESET" "$C_DIM" "$subtitle" "$C_RESET" "$color" "$BOX_V" "$C_RESET"
  fi
  printf "%b%s%s%s%b\n\n" "$color" "$BOX_BL" "$border" "$BOX_BR" "$C_RESET"
}

ui_step() {
  local current="$1"
  local total="$2"
  local title="$3"
  local filled empty bar rule
  filled="$(repeat_char "$BAR_FULL" "$current")"
  empty="$(repeat_char "$BAR_EMPTY" $(( total - current )))"
  bar="${filled}${empty}"
  rule="$(repeat_char "$BOX_H" 68)"
  printf "\n%bStep %s/%s%b  %b[%s]%b  %b%s%b\n" \
    "$C_BCYAN" "$current" "$total" "$C_RESET" \
    "$C_GREEN" "$bar" "$C_RESET" \
    "$C_BOLD" "$title" "$C_RESET"
  printf "%b%s%b\n" "$C_DIM" "$rule" "$C_RESET"
}

header() {
  local rule
  rule="$(repeat_char "$BOX_H" 68)"
  printf "\n%b%s%b\n" "$C_BCYAN" "$*" "$C_RESET"
  printf "%b%s%b\n" "$C_DIM" "$rule" "$C_RESET"
}

ui_kv() {
  local label="$1"
  local value="$2"
  printf "  %b%s%b %b%-18s%b %s\n" "$C_DIM" "$SYM_BULLET" "$C_RESET" "$C_BOLD" "$label" "$C_RESET" "$value"
}

ui_prompt() {
  printf "\n  %b%s%b %s" "$C_BCYAN" "$SYM_PROMPT" "$C_RESET" "$*"
}

info() { printf "  %b%s%b %s\n" "$C_CYAN" "$SYM_INFO" "$C_RESET" "$*"; }
ok()   { printf "  %b%s%b %s\n" "$C_BGREEN" "$SYM_OK" "$C_RESET" "$*"; }
warn() { printf "  %b%s%b %s\n" "$C_BYELLOW" "$SYM_WARN" "$C_RESET" "$*"; }
err()  { printf "  %b%s%b %s\n" "$C_BRED" "$SYM_ERR" "$C_RESET" "$*" >&2; }

format_duration() {
  local secs="$1"
  local mins=$(( secs / 60 ))
  local rem=$(( secs % 60 ))
  if [ "$mins" -gt 0 ]; then
    printf "%dm %02ds" "$mins" "$rem"
  else
    printf "%ds" "$rem"
  fi
}

# Wait with a smooth TTY spinner (falls back to clean periodic lines in CI/pipes)
wait_for_url() {
  local url="$1"
  local label="$2"
  local max_secs="$3"
  local elapsed=0
  local frame_idx=0
  local spin_chars

  if [ "$USE_UTF8" -eq 1 ]; then
    spin_chars="⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏"
  else
    spin_chars="| / - \\"
  fi

  # Convert space-separated spinner frames into positional params cleanly (Bash 3.2 safe)
  # shellcheck disable=SC2086
  set -- $spin_chars
  local frame_count=$#

  while ! http_get_ok "$url"; do
    if [ "$elapsed" -ge "$max_secs" ]; then
      if [ -t 1 ]; then
        printf "\r\033[K"
      fi
      return 1
    fi
    if [ -t 1 ]; then
      local pos=$(( (frame_idx % frame_count) + 1 ))
      local frame=""
      local j=1
      for f in "$@"; do
        if [ "$j" -eq "$pos" ]; then frame="$f"; break; fi
        j=$(( j + 1 ))
      done
      printf "\r\033[K  %b%s%b %s %b(%s elapsed)%b" \
        "$C_CYAN" "$frame" "$C_RESET" "$label" "$C_DIM" "$(format_duration "$elapsed")" "$C_RESET"
      sleep 1
      elapsed=$(( elapsed + 1 ))
      frame_idx=$(( frame_idx + 1 ))
    else
      if [ "$elapsed" -gt 0 ] && [ $(( elapsed % 15 )) -eq 0 ]; then
        info "${label} ($(format_duration "$elapsed") elapsed)..."
      fi
      sleep 3
      elapsed=$(( elapsed + 3 ))
    fi
  done

  if [ -t 1 ]; then
    printf "\r\033[K"
  fi
  WAIT_ELAPSED="$elapsed"
  return 0
}

# --- Paths --------------------------------------------------------------------
get_repo_root() {
  local src="${BASH_SOURCE[0]}"
  local dir
  dir="$(cd "$(dirname "$src")/.." && pwd)"
  printf "%s\n" "$dir"
}

# --- Safe .env Reader (never executes arbitrary shell code) -------------------
read_env_value() {
  local env_file="$1"
  local key="$2"
  local line val
  [ -f "$env_file" ] || return 1
  line="$(grep -E "^[[:space:]]*${key}=" "$env_file" | tail -n 1 || true)"
  [ -n "$line" ] || return 1
  val="${line#*=}"
  val="$(printf "%s" "$val" | tr -d '\r')"
  case "$val" in
    \"*\") val="${val#\"}"; val="${val%\"}" ;;
    \'*\') val="${val#\'}"; val="${val%\'}" ;;
  esac
  printf "%s\n" "$val"
}

# --- OS & Architecture Detection ----------------------------------------------
detect_os() {
  local uname_s uname_m
  uname_s="$(uname -s 2>/dev/null || echo unknown)"
  uname_m="$(uname -m 2>/dev/null || echo unknown)"

  case "$uname_s" in
    Linux*)  OS_TYPE="linux" ;;
    Darwin*) OS_TYPE="macos" ;;
    *)       OS_TYPE="other" ;;
  esac

  case "$uname_m" in
    arm64|aarch64) ARCH_TYPE="arm64" ;;
    x86_64|amd64)  ARCH_TYPE="x86_64" ;;
    *)             ARCH_TYPE="$uname_m" ;;
  esac
}

# --- System RAM & GPU / VRAM Detection ----------------------------------------
detect_system_ram_gb() {
  local ram_gb=8
  if [ "$OS_TYPE" = "macos" ]; then
    local bytes
    bytes="$(sysctl -n hw.memsize 2>/dev/null || echo 0)"
    if [ "$bytes" -gt 0 ] 2>/dev/null; then
      ram_gb=$(( bytes / 1024 / 1024 / 1024 ))
    fi
  elif [ -r /proc/meminfo ]; then
    local kb
    kb="$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null || echo 0)"
    if [ "$kb" -gt 0 ] 2>/dev/null; then
      ram_gb=$(( (kb + 524288) / 1048576 ))
    fi
  fi
  [ "$ram_gb" -lt 1 ] && ram_gb=4
  SYSTEM_RAM_GB="$ram_gb"
}

detect_hardware() {
  detect_os
  detect_system_ram_gb

  GPU_VENDOR="none"
  GPU_NAME="CPU Only (No dedicated GPU detected)"
  VRAM_GB=0
  GPU_COUNT=0
  RECOMMENDED_PRESET="cpu-only"

  if [ "$OS_TYPE" = "macos" ]; then
    if [ "$ARCH_TYPE" = "arm64" ]; then
      GPU_VENDOR="apple"
      local chip
      chip="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo "Apple Silicon")"
      GPU_NAME="${chip} (Metal Unified Memory)"
      VRAM_GB=$(( (SYSTEM_RAM_GB * 70) / 100 ))
      [ "$VRAM_GB" -lt 4 ] && VRAM_GB=4
      GPU_COUNT=1
      RECOMMENDED_PRESET="apple-silicon"
    else
      GPU_VENDOR="none"
      GPU_NAME="Intel Mac (CPU mode)"
      VRAM_GB=0
      RECOMMENDED_PRESET="cpu-only"
    fi
    return 0
  fi

  if command -v nvidia-smi >/dev/null 2>&1; then
    local smi_out
    smi_out="$(nvidia-smi --query-gpu=name,memory.total --format=csv,noheader,nounits 2>/dev/null || true)"
    if [ -n "$smi_out" ]; then
      local best_mb=0 best_name="" count=0 line g_name g_mb
      while IFS= read -r line; do
        [ -z "$line" ] && continue
        g_name="$(printf "%s" "$line" | awk -F',' '{print $1}' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
        g_mb="$(printf "%s" "$line" | awk -F',' '{print $2}' | tr -dc '0-9')"
        count=$(( count + 1 ))
        if [ -n "$g_mb" ] && [ "$g_mb" -gt "$best_mb" ] 2>/dev/null; then
          best_mb="$g_mb"
          best_name="$g_name"
        fi
      done <<EOF
$smi_out
EOF
      if [ "$best_mb" -gt 0 ]; then
        GPU_VENDOR="nvidia"
        GPU_NAME="$best_name"
        GPU_COUNT="$count"
        VRAM_GB=$(( (best_mb + 512) / 1024 ))
      fi
    fi
  fi

  if [ "$GPU_VENDOR" = "none" ] && [ -e /dev/kfd ]; then
    GPU_VENDOR="amd"
    GPU_NAME="AMD ROCm GPU (/dev/kfd detected)"
    GPU_COUNT=1
    VRAM_GB=8
    if command -v rocm-smi >/dev/null 2>&1; then
      local rocm_mb
      rocm_mb="$(rocm-smi --showmeminfo vram 2>/dev/null | awk '/Total Memory/ {print $NF; exit}' | tr -dc '0-9' || true)"
      if [ -n "$rocm_mb" ] && [ "$rocm_mb" -gt 1048576 ] 2>/dev/null; then
        VRAM_GB=$(( rocm_mb / 1024 / 1024 / 1024 ))
      fi
    fi
  fi

  if [ "$GPU_VENDOR" = "none" ] || [ "$VRAM_GB" -lt 4 ]; then
    RECOMMENDED_PRESET="cpu-only"
  elif [ "$VRAM_GB" -le 6 ]; then
    RECOMMENDED_PRESET="vram-4-6gb"
  elif [ "$VRAM_GB" -le 10 ]; then
    RECOMMENDED_PRESET="vram-8gb"
  elif [ "$VRAM_GB" -le 20 ]; then
    RECOMMENDED_PRESET="vram-12-16gb"
  else
    RECOMMENDED_PRESET="vram-24gb-plus"
  fi
}

# --- Docker & GPU Runtime Checks ----------------------------------------------
check_docker() {
  if ! command -v docker >/dev/null 2>&1; then
    err "Docker is not installed."
    if [ "$OS_TYPE" = "macos" ]; then
      info "Install Docker Desktop for Mac: https://docs.docker.com/desktop/setup/install/mac-install/"
    else
      info "Install Docker Engine: https://docs.docker.com/engine/install/"
    fi
    return 1
  fi

  local docker_err
  if ! docker_err="$(docker info 2>&1 >/dev/null)"; then
    if printf "%s" "$docker_err" | grep -qi "permission denied"; then
      err "Permission denied connecting to the Docker daemon."
      info "Add your user to the docker group and reload your shell:"
      printf "      sudo usermod -aG docker %s && newgrp docker\n" "${USER:-$(id -un)}"
    else
      err "Docker is installed, but the Docker daemon is not running."
      if [ "$OS_TYPE" = "macos" ]; then
        info "Open Docker Desktop and wait until it shows 'Engine running'."
      else
        info "Start Docker with: sudo systemctl start docker"
      fi
    fi
    return 1
  fi

  if ! docker compose version >/dev/null 2>&1; then
    err "Docker Compose v2 ('docker compose') is not available."
    info "Install the Compose plugin: https://docs.docker.com/compose/install/"
    return 1
  fi

  return 0
}

check_docker_nvidia_support() {
  local runtimes
  runtimes="$(docker info --format '{{.Runtimes}}' 2>/dev/null || true)"
  if printf "%s" "$runtimes" | grep -qi "nvidia"; then
    return 0
  fi
  if [ -f /etc/cdi/nvidia.yaml ] || [ -f /var/run/cdi/nvidia.yaml ]; then
    return 0
  fi
  if grep -qi microsoft /proc/version 2>/dev/null; then
    return 0
  fi
  return 1
}

is_valid_port() {
  local p="$1"
  case "$p" in
    ''|*[!0-9]*) return 1 ;;
  esac
  [ "$p" -ge 1024 ] && [ "$p" -le 65535 ]
}

# --- Port & Endpoint Checks ---------------------------------------------------
is_port_in_use() {
  local port="$1"
  if command -v ss >/dev/null 2>&1; then
    if ss -tln 2>/dev/null | awk '{print $4}' | grep -Eq "(:|\\.)${port}$"; then
      return 0
    fi
    return 1
  elif command -v lsof >/dev/null 2>&1; then
    if lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; then
      return 0
    fi
    return 1
  elif command -v python3 >/dev/null 2>&1; then
    if python3 -c "import socket,sys; s=socket.socket(); s.settimeout(0.5); r=s.connect_ex(('127.0.0.1', int(sys.argv[1]))); s.close(); sys.exit(0 if r==0 else 1)" "$port" 2>/dev/null; then
      return 0
    fi
    return 1
  fi
  return 1
}

find_next_free_port() {
  local port="$1"
  local attempts=0
  while is_port_in_use "$port" && [ "$attempts" -lt 50 ]; do
    port=$(( port + 1 ))
    attempts=$(( attempts + 1 ))
  done
  printf "%s\n" "$port"
}

http_get_ok() {
  local url="$1"
  if command -v curl >/dev/null 2>&1; then
    curl --silent --fail --max-time 3 "$url" >/dev/null 2>&1
    return $?
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c "import urllib.request,sys; urllib.request.urlopen(sys.argv[1], timeout=3)" "$url" >/dev/null 2>&1
    return $?
  fi
  return 1
}

is_ollama_responding() {
  local base_url="${1:-http://127.0.0.1:11434}"
  http_get_ok "${base_url}/api/version"
}

is_webui_responding() {
  local base_url="${1:-http://127.0.0.1:3000}"
  http_get_ok "${base_url}/health"
}

# --- Disk Space & Secret Generation -------------------------------------------
free_disk_gb() {
  local target_dir="${1:-.}"
  local kb
  kb="$(df -Pk "$target_dir" 2>/dev/null | awk 'NR==2 {print $4}' | tr -dc '0-9')"
  if [ -n "$kb" ] && [ "$kb" -gt 0 ] 2>/dev/null; then
    printf "%s\n" $(( kb / 1024 / 1024 ))
  else
    printf "0\n"
  fi
}

generate_secret_key() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 32
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c "import secrets; print(secrets.token_hex(32))"
  else
    LC_ALL=C tr -dc 'a-f0-9' </dev/urandom | head -c 64
    printf "\n"
  fi
}

# --- Model Catalog Parsing (python3 preferred, jq fallback) -------------------
load_catalog_rows() {
  local catalog_file="$1"
  if [ ! -f "$catalog_file" ]; then
    err "Model catalog not found: $catalog_file"
    return 1
  fi

  if command -v python3 >/dev/null 2>&1; then
    python3 - "$catalog_file" <<'PY'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)
for idx, m in enumerate(data.get("models", []), start=1):
    fields = [
        str(idx),
        str(m["tag"]),
        str(m["name"]),
        str(m["category"]),
        str(m["size_gb"]),
        str(m["min_vram_gb"]),
        str(m["recommended_vram_gb"]),
        str(m["min_ram_gb"]),
        str(m["description"]).replace("\t", " "),
    ]
    print("\t".join(fields))
PY
    return $?
  elif command -v jq >/dev/null 2>&1; then
    jq -r '.models | to_entries[] | [(.key + 1), .value.tag, .value.name, .value.category, .value.size_gb, .value.min_vram_gb, .value.recommended_vram_gb, .value.min_ram_gb, .value.description] | @tsv' "$catalog_file"
    return $?
  else
    err "Neither python3 nor jq is installed — one is required to read models/catalog.json."
    info "Install python3 or jq and re-run."
    return 1
  fi
}

compute_fit_label() {
  local min_vram="$1"
  local rec_vram="$2"
  local min_ram="$3"

  if [ "$GPU_VENDOR" = "none" ] || [ "$VRAM_GB" -lt 2 ]; then
    if [ "$SYSTEM_RAM_GB" -ge "$min_ram" ] && [ "$min_vram" -le 4 ]; then
      printf "FIT"
    elif [ "$SYSTEM_RAM_GB" -ge "$min_ram" ] && [ "$min_vram" -le 8 ]; then
      printf "TIGHT"
    else
      printf "LARGE"
    fi
  else
    if [ "$VRAM_GB" -ge "$rec_vram" ]; then
      printf "FIT"
    elif [ "$VRAM_GB" -ge "$min_vram" ]; then
      printf "TIGHT"
    else
      printf "LARGE"
    fi
  fi
}

# --- Run Ollama Commands Transparently (Host or Docker) -----------------------
run_ollama_cmd() {
  local repo_root="$1"
  shift
  local mode="docker"
  if [ -f "${repo_root}/.env" ]; then
    mode="$(read_env_value "${repo_root}/.env" "OLLAMA_MODE" || echo "docker")"
  elif command -v ollama >/dev/null 2>&1 && is_ollama_responding "http://127.0.0.1:11434"; then
    mode="host"
  fi

  if [ "$mode" = "host" ]; then
    if command -v ollama >/dev/null 2>&1; then
      ollama "$@"
    else
      err "OLLAMA_MODE=host is configured, but 'ollama' CLI was not found on PATH."
      return 1
    fi
  else
    (
      cd "$repo_root" || exit 1
      if [ -t 1 ]; then
        docker compose exec ollama ollama "$@"
      else
        docker compose exec -T ollama ollama "$@"
      fi
    )
  fi
}
