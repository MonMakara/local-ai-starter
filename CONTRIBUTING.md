# Contributing to local-ai-starter

Thank you for helping make local AI easier and safer for everyone!

## Ways to Contribute
- **Add or update models** in `models/catalog.json` (must be real, verified tags on https://ollama.com/library with honest VRAM requirements including KV cache overhead).
- **Improve OS or GPU support** (Windows, macOS, Linux, NVIDIA, AMD ROCm).
- **Improve documentation** in `docs/` or `README.md`.
- **Report bugs** using the issue templates (please include your `doctor` output!).

## Guidelines
1. **Cross-platform compatibility:**
   - Keep all `.sh` scripts **Bash 3.2 compatible** (macOS default Bash) and clean under `shellcheck`.
   - Keep all `.ps1` scripts compatible with **Windows PowerShell 5.1 and PowerShell 7+**, and write `.env` as UTF-8 **without BOM**.
   - Never hardcode `container_name` or reuse generic volume names like `open-webui`.
2. **Security by default:**
   - Keep default bindings strictly on `127.0.0.1`.
   - Never commit `.env` files, API keys, or secret keys.
3. **Validate before opening a PR:**
   ```bash
   ./scripts/validate.sh
   ```
   GitHub Actions CI automatically checks `models/catalog.json`, every Docker Compose overlay combination, `shellcheck`, and PowerShell syntax.
