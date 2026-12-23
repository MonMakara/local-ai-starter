#!/usr/bin/env bash
# ==============================================================================
# local-ai-starter — Repository Validation Script (Used Locally & in CI)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/lib.sh
source "${SCRIPT_DIR}/lib.sh"

header "Validating local-ai-starter Repository"

# 1. Validate models/catalog.json schema
info "Checking models/catalog.json..."
python3 - "${REPO_ROOT}/models/catalog.json" <<'PY'
import json, sys
path = sys.argv[1]
with open(path, "r", encoding="utf-8") as f:
    data = json.load(f)
assert isinstance(data.get("models"), list) and len(data["models"]) >= 5, "catalog must list models"
required = ["id", "tag", "name", "category", "size_gb", "min_vram_gb", "recommended_vram_gb", "min_ram_gb", "description"]
seen_ids = set()
seen_tags = set()
for m in data["models"]:
    for key in required:
        assert key in m and m[key] not in (None, ""), f"Missing {key} in {m}"
    assert m["id"] not in seen_ids, f"Duplicate id: {m['id']}"
    assert m["tag"] not in seen_tags, f"Duplicate tag: {m['tag']}"
    assert float(m["size_gb"]) > 0
    assert int(m["min_vram_gb"]) <= int(m["recommended_vram_gb"])
    seen_ids.add(m["id"])
    seen_tags.add(m["tag"])
print(f"Validated {len(data['models'])} models in catalog.json")
PY
ok "models/catalog.json passed schema checks."

# 2. Syntax check all Bash scripts
info "Checking Bash syntax (bash -n)..."
for f in "${REPO_ROOT}/setup.sh" "${REPO_ROOT}/scripts/"*.sh; do
  bash -n "$f"
done
ok "All shell scripts passed bash -n."

# 3. Optional ShellCheck
if command -v shellcheck >/dev/null 2>&1; then
  info "Running shellcheck..."
  shellcheck -x "${REPO_ROOT}/setup.sh" "${REPO_ROOT}/scripts/"*.sh
  ok "All shell scripts passed shellcheck."
else
  warn "shellcheck not installed locally (will still run in GitHub Actions CI)."
fi

# 4. Validate all Docker Compose combinations
if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
  info "Validating all Docker Compose configurations..."
  (
    cd "$REPO_ROOT"
    WEBUI_SECRET_KEY=ci_test_secret docker compose -f docker-compose.yml config --quiet
    WEBUI_SECRET_KEY=ci_test_secret docker compose -f docker-compose.yml -f compose/nvidia.yml config --quiet
    WEBUI_SECRET_KEY=ci_test_secret docker compose -f docker-compose.yml -f compose/amd.yml config --quiet
    WEBUI_SECRET_KEY=ci_test_secret docker compose -f compose/host-ollama-macos.yml config --quiet
    WEBUI_SECRET_KEY=ci_test_secret docker compose -f compose/host-ollama-linux.yml config --quiet
  )
  ok "All 5 Docker Compose configurations are valid."
else
  warn "Docker Compose not available in this environment; skipping compose config check."
fi

ok "Repository validation succeeded!"
