# Troubleshooting Guide

Start every troubleshooting session by running the built-in doctor script:
- **Linux / macOS:** `./scripts/doctor.sh`
- **Windows:** `.\scripts\doctor.bat`

---

## 1. Windows: "running scripts is disabled on this system"
**Cause:** Default Windows PowerShell `ExecutionPolicy` blocks running `.ps1` files directly.  
**Fix:** Use the provided `.bat` wrappers instead:
```bat
.\setup.bat
.\scripts\select-model.bat
.\scripts\doctor.bat
```

---

## 2. Linux: "permission denied while trying to connect to the Docker daemon socket"
**Cause:** Your Linux user is not in the `docker` group yet.  
**Fix:**
```bash
sudo usermod -aG docker "$USER"
newgrp docker
```
Then re-run `./setup.sh`.

---

## 3. Linux: `could not select device driver "nvidia"`
**Cause:** Your NVIDIA GPU driver is installed on the host, but Docker does not have the NVIDIA Container Toolkit configured.  
**Fix:**
1. Follow the official install guide: https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html
2. Configure and restart Docker:
   ```bash
   sudo nvidia-ctk runtime configure --runtime=docker
   sudo systemctl restart docker
   ```
3. Re-run `./setup.sh`.

---

## 4. Windows: NVIDIA GPU Not Used Inside Docker
**Cause:** Docker Desktop is using Hyper-V instead of WSL2, or Windows NVIDIA drivers are outdated.  
**Fix:**
1. Open **Docker Desktop → Settings → General** and verify **Use the WSL 2 based engine** is checked.
2. Update your Windows NVIDIA driver (Game Ready or Studio).
3. Restart Docker Desktop and test:
   ```bat
   docker run --rm --gpus all nvidia/cuda:12.4.1-base-ubuntu22.04 nvidia-smi
   ```

---

## 5. Responses Are Very Slow (1–4 tokens/sec)
**Cause:** The model is partially or fully spilling onto CPU RAM because VRAM is full.  
**Fix:**
1. Send a quick message, then run `doctor` to inspect `ollama ps` (`PROCESSOR` column).
2. If you see a CPU split (e.g., `40% CPU / 60% GPU`):
   - Switch to a smaller model marked `[FIT]` via `select-model`, **or**
   - Lower `OLLAMA_CONTEXT_LENGTH` in `.env` (e.g., from `8192` to `4096`) and ensure `OLLAMA_FLASH_ATTENTION=1` and `OLLAMA_KV_CACHE_TYPE=q8_0`, then run `docker compose up -d`.

---

## 6. Open WebUI Takes 1–4 Minutes on First Launch
**Cause:** Normal on first boot! Open WebUI initializes its SQLite database and downloads its local embedding model (`sentence-transformers/all-MiniLM-L6-v2`, 30 files from Hugging Face).  
**Fix:** Wait 1–4 minutes on first boot (subsequent restarts take only a few seconds), or follow live progress with:
```bash
docker compose logs -f open-webui
```

---

## 7. Open WebUI Shows No Models / Cannot Connect to Ollama
**Checks:**
1. Make sure at least one model is downloaded (`./scripts/select-model.sh` or `.\scripts\select-model.bat`).
2. Check `.env` `OLLAMA_BASE_URL`:
   - All-in-Docker: `http://ollama:11434`
   - macOS / Windows native Ollama: `http://host.docker.internal:11434`
   - Linux native Ollama (`host-ollama-linux.yml`): `http://127.0.0.1:11434`
3. On macOS, verify the Ollama menu-bar app is running.

---

## 8. Port `3000` or `11434` Already in Use
**Cause:** Another local app (Next.js dev server, existing Open WebUI, or native Ollama) is already using the port.  
**Fix:** Re-run `./setup.sh` / `.\setup.bat` (which auto-detects busy ports and suggests free ones like `3001`), or edit `WEBUI_PORT` / `OLLAMA_PORT` in `.env` and run `docker compose up -d`.

---

## 9. Shell Script Fails With `bash\r: No such file or directory`
**Cause:** Files were downloaded or edited on Windows with CRLF line endings and executed in Linux/WSL2.  
**Fix:** Clone with Git (which respects `.gitattributes`), or normalize line endings:
```bash
sed -i 's/\r$//' setup.sh scripts/*.sh
```
