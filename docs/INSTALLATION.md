# Installation Guide

This guide covers prerequisites and setup steps for **Windows**, **Linux**, and **macOS**, including machines that already have Ollama or Open WebUI installed.

---

## 1. Windows 10 / 11

### Prerequisites
1. **Docker Desktop for Windows** with the **WSL2 backend** enabled:
   - Download: https://docs.docker.com/desktop/setup/install/windows-install/
2. **NVIDIA GPU users (optional, for GPU acceleration):**
   - Install the latest **NVIDIA Game Ready or Studio Driver** on Windows.
   - Docker Desktop on WSL2 automatically exposes your NVIDIA GPU to containers — no separate Linux toolkit installation is required on Windows.
3. **Git** (optional, or download the repository ZIP from GitHub):
   - Download: https://git-scm.com/download/win

### Run Setup
Open PowerShell or Command Prompt in the cloned folder and run:
```bat
.\setup.bat
```
> **Why `setup.bat`?** Windows blocks unsigned `.ps1` scripts by default (`ExecutionPolicy`). `setup.bat` launches `setup.ps1` with `-ExecutionPolicy Bypass` cleanly for that single run.

To preview hardware detection and compatible models without making changes:
```bat
.\setup.bat -DryRun
```

---

## 2. Linux (Ubuntu, Debian, Fedora, Arch, etc.)

### Option A: All-in-Docker (Easiest)
1. Install **Docker Engine** and the **Docker Compose v2 plugin**:
   - https://docs.docker.com/engine/install/
2. Allow your user to run Docker without `sudo`:
   ```bash
   sudo usermod -aG docker "$USER"
   newgrp docker
   ```
3. **NVIDIA GPU users:** Install the **NVIDIA Container Toolkit** so containers can access your GPU:
   - Guide: https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html
   - Then configure Docker:
     ```bash
     sudo nvidia-ctk runtime configure --runtime=docker
     sudo systemctl restart docker
     ```
4. Run setup:
   ```bash
   ./setup.sh
   ```

### Option B: Native Linux systemd Ollama + Docker Open WebUI
If you prefer running Ollama natively on Linux via `systemd` (with `/etc/systemd/system/ollama.service.d/override.conf` tuned for your GPU) and Open WebUI in Docker:

1. Run the optional native Ollama installer first (supports `--dry-run`):
   ```bash
   ./scripts/install-native-linux.sh
   ```
2. Then run `./setup.sh` and select **`[1] Reuse your existing host Ollama at 127.0.0.1:11434`**.

---

## 3. macOS (Apple Silicon M1 / M2 / M3 / M4 & Intel)

### Prerequisites
1. **Docker Desktop for Mac** (runs Open WebUI):
   - https://docs.docker.com/desktop/setup/install/mac-install/
2. **Native Ollama for macOS** (required for Apple Metal GPU acceleration — Docker containers on macOS cannot access Apple Metal directly):
   - Download: https://ollama.com/download/mac
   - Launch the Ollama app so it appears in your menu bar and listens on `127.0.0.1:11434`.

### Run Setup
```bash
./setup.sh
```
`setup.sh` automatically selects `compose/host-ollama-macos.yml`, connecting Docker Open WebUI to native macOS Ollama via `http://host.docker.internal:11434`.

---

## 4. Already Have Ollama or Open WebUI Installed?

`local-ai-starter` is designed to coexist safely with existing installations:
- **Zero container/volume collisions:** Uses project-scoped names (`local-ai-starter`) and dedicated volumes (`local-ai-starter_webui_data`, `local-ai-starter_ollama_models`).
- **Existing Ollama on `11434`:** Setup detects it automatically and offers either to **reuse it** (recommended, zero duplicate models) or start an **isolated Docker Ollama** on a free port (`11435+`).
- **Busy port `3000`:** Setup detects if port `3000` is occupied and suggests the next available port (`3001`, `3002`, etc.).
- **Safe preview:** Run `./setup.sh --dry-run` (or `.\setup.bat -DryRun`) first to inspect everything with zero modifications.
