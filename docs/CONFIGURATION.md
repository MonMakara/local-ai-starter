# Configuration & Performance Tuning Guide

All Docker Compose and Open WebUI configuration lives in your local `.env` file (created from `.env.example` during setup and excluded from Git).

### Where to Apply Ollama Tuning Changes (Depends on Your Mode)
- **Docker Ollama (`OLLAMA_MODE=docker`):** Edit `.env`, then apply with:
  ```bash
  docker compose up -d
  ```
- **Linux Native Ollama (`OLLAMA_MODE=host`):** Edit `/etc/systemd/system/ollama.service.d/override.conf`, then reload:
  ```bash
  sudo systemctl daemon-reload && sudo systemctl restart ollama
  ```
- **macOS Native Ollama (`OLLAMA_MODE=host`):** Set environment variables via `launchctl setenv` (e.g., `launchctl setenv OLLAMA_FLASH_ATTENTION 1`) and restart the Ollama menu-bar app.

---

## 1. Ollama Performance & VRAM Settings

| Variable | Default (8 GB Preset) | What It Does & When to Change It |
| :--- | :---: | :--- |
| `OLLAMA_FLASH_ATTENTION` | `1` | Enables Flash Attention. Dramatically reduces KV cache VRAM usage and speeds up long prompts. Keep `1` on modern GPUs; set `0` on CPU-only or very old GPUs if issues occur. |
| `OLLAMA_KV_CACHE_TYPE` | `q8_0` | Quantizes the attention KV cache (`f16`, `q8_0`, `q4_0`). `q8_0` cuts KV cache VRAM roughly in half with negligible quality loss — essential for fitting 8K+ context on 8 GB GPUs. Use `q4_0` only if you need even longer context on tight VRAM. |
| `OLLAMA_CONTEXT_LENGTH` | `8192` | Default context window in tokens (prompt + conversation history + response). Higher values use more VRAM. Lower to `4096` if a model spills to CPU; raise to `16384`–`32768` on 12–24 GB GPUs. |
| `OLLAMA_MAX_LOADED_MODELS` | `1` | Maximum models kept in VRAM simultaneously. Keep `1` on single-GPU consumer machines to avoid out-of-memory errors when switching models. |
| `OLLAMA_NUM_PARALLEL` | `1` | Simultaneous requests served at once. Each parallel slot multiplies KV cache memory! Keep `1` for personal use; `2` is comfortable on 24 GB+ GPUs. |
| `OLLAMA_KEEP_ALIVE` | `5m` | How long an idle model stays loaded in VRAM before unloading (`5m`, `15m`, `0` to unload immediately, `-1` to stay loaded forever). `5m` keeps follow-up prompts instant while freeing VRAM for gaming/other apps. |
| `OLLAMA_NO_CLOUD` | `1` | Prevents Ollama from routing requests to cloud models, ensuring 100% local execution. |

---

## 2. Docker Compose Stack Settings

| Variable | Description |
| :--- | :--- |
| `COMPOSE_PATH_SEPARATOR` | Always set to `:` so `COMPOSE_FILE` works identically on Windows, macOS, and Linux. |
| `COMPOSE_PROJECT_NAME` | Project namespace (`local-ai-starter`). Prevents container/volume conflicts with other stacks. |
| `COMPOSE_FILE` | Active Compose files (set automatically by `setup`). Examples:<br>• `docker-compose.yml` (CPU)<br>• `docker-compose.yml:compose/nvidia.yml` (NVIDIA GPU)<br>• `docker-compose.yml:compose/amd.yml` (AMD ROCm)<br>• `compose/host-ollama-linux.yml` (Linux native Ollama)<br>• `compose/host-ollama-macos.yml` (macOS / Windows native Ollama) |
| `OLLAMA_MODE` | `docker` or `host` — tells helper scripts (`select-model`, `doctor`) where to run `ollama` commands. |

---

## 3. Network, Ports & Security

| Variable | Default | Purpose |
| :--- | :---: | :--- |
| `WEBUI_BIND_ADDR` | `127.0.0.1` | Interface Open WebUI listens on. Keep `127.0.0.1` for localhost-only security. |
| `WEBUI_PORT` | `3000` | Port for Open WebUI (`http://127.0.0.1:3000`). |
| `OLLAMA_BIND_ADDR` | `127.0.0.1` | Interface Ollama listens on. **Never** expose `11434` to untrusted networks — Ollama has no built-in authentication. |
| `OLLAMA_PORT` | `11434` | Port for the Ollama API. |
| `WEBUI_SECRET_KEY` | *(auto-generated)* | Signs Open WebUI auth tokens. Keep secret and do not change unless you want to invalidate active browser sessions. |

### Optional: Accessing Open WebUI from Your Phone or Home LAN
1. **Recommended (Safest):** Keep `WEBUI_BIND_ADDR=127.0.0.1` and use a private VPN mesh like **Tailscale** or an authenticated HTTPS reverse proxy (Caddy / Nginx).
2. **Trusted home LAN only:** Set `WEBUI_BIND_ADDR=0.0.0.0` (keep `OLLAMA_BIND_ADDR=127.0.0.1`!), ensure your OS firewall only allows your local subnet on port `3000`, and disable new user signups inside Open WebUI **Admin Settings → General** after creating your account.

---

## 4. Using Behind a Corporate Proxy

Uncomment and set these lines in `.env`:
```env
HTTP_PROXY=http://proxy.company.com:8080
HTTPS_PROXY=http://proxy.company.com:8080
NO_PROXY=localhost,127.0.0.1,ollama,host.docker.internal
```
Keep `NO_PROXY` intact so Open WebUI never routes local Ollama traffic through the proxy.
