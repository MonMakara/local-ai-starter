# Daily Control & Operations Guide

This guide explains how to **start, stop, monitor, tune, back up, and control** your local AI stack day to day on Windows, macOS, and Linux.

---

## 1. Starting, Stopping & Controlling Services

Because `setup` saves `COMPOSE_FILE` and `COMPOSE_PATH_SEPARATOR=:` into `.env`, standard Docker Compose commands automatically use your exact GPU / host-Ollama overlays from the project folder:

| Task | Command | Notes |
| :--- | :--- | :--- |
| **Start the stack** | `docker compose up -d` | Runs in the background; preserves all data |
| **Stop the stack** | `docker compose down` | Stops & removes containers; **keeps** all models & chat history; won't auto-start on next reboot |
| **Restart services** | `docker compose restart` | Useful after a temporary glitch |
| **Check running status** | `docker compose ps` | Shows container state & `(healthy)` badge |
| **View live logs** | `docker compose logs -f --tail=100` | Press `Ctrl+C` to stop following logs |
| **Apply `.env` changes** | `docker compose up -d` | Recreates only containers whose `.env` settings changed |
| **Update images safely** | `./scripts/update.sh` *(Linux/macOS)*<br>`.\scripts\update.bat` *(Windows)* | Pulls newer Open WebUI / Ollama without touching volumes |
| **Health & GPU check** | `./scripts/doctor.sh` *(Linux/macOS)*<br>`.\scripts\doctor.bat` *(Windows)* | Verifies Docker, ports, `.env`, Ollama API, and GPU offload |

> **Controlling startup on reboot:** Containers use `restart: unless-stopped`. If you leave them running, they resume automatically when Docker starts after a reboot. If you run `docker compose down`, they stay stopped across reboots until you run `docker compose up -d`.

---

## 2. Controlling Models & GPU VRAM

### Add, List, or Delete Models
Run the interactive hardware-matched model manager anytime:
- **Linux / macOS:** `./scripts/select-model.sh`
- **Windows:** `.\scripts\select-model.bat`

### Free GPU VRAM Immediately (Unload Loaded Model)
By default, idle models unload automatically after `OLLAMA_KEEP_ALIVE` (`5m` in the 8 GB preset). If you want to free GPU VRAM **immediately** (for example, before launching a game or ML training job):

- **If running Ollama in Docker (`OLLAMA_MODE=docker`):**
  ```bash
  docker compose exec ollama ollama ps          # see loaded model name
  docker compose exec ollama ollama stop <tag>  # unload immediately
  ```
- **If running Native Host Ollama (`OLLAMA_MODE=host`):**
  ```bash
  ollama ps
  ollama stop <tag>
  ```

### Verify Full GPU Offload
Right after sending a message in Open WebUI, check `ollama ps` (or run `doctor`):
- `100% GPU` → full speed
- Mixed `CPU/GPU` → model + context slightly exceeds VRAM (try a smaller `[FIT]` model or lower `OLLAMA_CONTEXT_LENGTH` in `.env`)

---

## 3. Controlling Open WebUI Properly (Recommended First-Day Settings)

Open `http://127.0.0.1:3000` (or the port shown at the end of setup) and follow these quick best practices:

1. **Create your local Admin account:** Stored 100% inside your local Docker volume (`local-ai-starter_webui_data`).
2. **Lock down signups (recommended if you ever enable LAN access):**
   - Go to **Admin Panel → Settings → General → Enable New Sign Ups** → toggle **OFF** → Save.
3. **Set a default model:**
   - Go to **Admin Panel → Settings → Models** to pick which model opens automatically in new chats.
4. **Control context length, temperature & system prompts:**
   - Click the **Controls (sliders icon)** in the top-right of any chat to adjust `System Prompt`, `Temperature`, or `num_ctx` per conversation, or configure defaults per model in **Workspace → Models**.
5. **Chat with PDFs / local documents (RAG):**
   - Download `nomic-embed-text` (`0.3 GB`, option `#16` in `select-model`).
   - Upload documents in **Workspace → Knowledge**, or attach a PDF/Markdown file directly in chat with the `+` button.

---

## 4. Connecting Code Editors & Apps (OpenAI-Compatible Local API)

Ollama exposes a local **OpenAI-compatible API** at `http://127.0.0.1:11434/v1` (or your configured `OLLAMA_PORT`). You can connect tools like **VS Code (Continue / Cline)**, **Python (`openai` SDK)**, or **curl** directly:

### Quick `curl` Test
```bash
curl http://127.0.0.1:11434/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "qwen3.5:9b-q4_K_M",
    "messages": [{"role": "user", "content": "Say hello in one sentence."}]
  }'
```

### Python (`openai` SDK)
```python
from openai import OpenAI

client = OpenAI(base_url="http://127.0.0.1:11434/v1", api_key="ollama")
resp = client.chat.completions.create(
    model="qwen3.5:9b-q4_K_M",
    messages=[{"role": "user", "content": "Explain Docker volumes briefly."}],
)
print(resp.choices[0].message.content)
```

---

## 5. Backing Up & Restoring Your Chats

All Open WebUI users, settings, knowledge bases, and chat history live in the Docker volume `local-ai-starter_webui_data`.

### Backup (Linux / macOS / Windows PowerShell)
```bash
docker compose down
docker run --rm \
  -v local-ai-starter_webui_data:/data:ro \
  -v "$(pwd)":/backup \
  alpine tar czf /backup/open-webui-backup.tar.gz -C /data .
docker compose up -d
```
*(In Windows PowerShell, replace `$(pwd)` with `${PWD}`.)*

### Restore
```bash
docker compose down
docker run --rm \
  -v local-ai-starter_webui_data:/data \
  -v "$(pwd)":/backup:ro \
  alpine sh -c "rm -rf /data/* && tar xzf /backup/open-webui-backup.tar.gz -C /data"
docker compose up -d
```
*(Remember to also keep your `.env` `WEBUI_SECRET_KEY` if you want existing browser sessions to stay signed in.)*

---

## 6. Switching Hardware Presets or Changing Ports

You can re-run `./setup.sh` (Linux/macOS) or `.\setup.bat` (Windows) anytime:
- Your previous `.env` is backed up to `.env.bak`.
- Your existing `WEBUI_SECRET_KEY` is preserved automatically.
- Your chat history and downloaded models stay intact.

---

## 7. Uninstalling Cleanly

Run the safe uninstaller:
- **Linux / macOS:** `./scripts/uninstall.sh`
- **Windows:** `.\scripts\uninstall.bat`

It only affects containers and volumes created by `local-ai-starter` and asks explicit confirmation (`DELETE`) before removing data volumes.
