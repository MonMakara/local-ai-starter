# local-ai-starter

[![CI Validation](https://github.com/MonMakara/local-ai-starter/actions/workflows/ci.yml/badge.svg)](https://github.com/MonMakara/local-ai-starter/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Platforms](https://img.shields.io/badge/OS-Windows%20%7C%20macOS%20%7C%20Linux-blue.svg)](docs/INSTALLATION.md)

A **clone-and-run, privacy-first Local AI starter kit** powered by **[Ollama](https://ollama.com/)** and **[Open WebUI](https://docs.openwebui.com/)**.

It automatically detects your OS, GPU, VRAM, and existing services — applies tuned hardware presets, lets you pick and download AI models that actually fit your hardware, and runs everything **100% locally** on `127.0.0.1`.

---

## Features

- **Cross-Platform Out of the Box** — Guided interactive installers for **Windows** (`setup.bat` / `setup.ps1`), **Linux**, and **macOS Apple Silicon** (`setup.sh`).
- **Hardware Auto-Detection & Tuned Presets** — Automatically detects NVIDIA GPUs, AMD ROCm, Apple Silicon Unified Memory, or CPU-only setups and configures Flash Attention, `q8_0` KV cache, context window, and VRAM keep-alive.
- **Hardware-Matched Model Selector** — Curated `models/catalog.json` labels models as `[FIT]`, `[TIGHT]`, or `[LARGE]` for your machine across **General Chat**, **Coding**, **Reasoning**, **Vision**, and **Embeddings (RAG)** — plus support for any custom Ollama tag.
- **Safe on Already-Configured Machines** — Detects existing Ollama (`11434`) or busy ports (`3000`), never collides with existing container/volume names, preserves existing `WEBUI_SECRET_KEY`, and includes a read-only `--dry-run` mode.
- **Private & Localhost-Only by Default** — Binds strictly to `127.0.0.1`, sets `OLLAMA_NO_CLOUD=1`, and disables Open WebUI telemetry.
- **Built-In Diagnostics (`doctor`)** — One command checks Docker, health endpoints, `.env` security, installed models, and GPU offload status.

---

## Architecture

```mermaid
flowchart LR
    User["Browser\nhttp://127.0.0.1:3000"] --> WebUI["Open WebUI (Docker)\nChat UI • History • RAG"]
    WebUI -->|Local API| Ollama["Ollama\nInference Engine"]
    Ollama --> HW["NVIDIA GPU / AMD ROCm\nApple Metal / CPU"]
    WebUI -.-> V1[("Volume: webui_data")]
    Ollama -.-> V2[("Volume: ollama_models")]
```

---

## Quick Start

### 1. Clone the repository

```bash
git clone https://github.com/MonMakara/local-ai-starter.git
cd local-ai-starter
```

### 2. Run the guided setup

**Windows (PowerShell or Command Prompt):**
```bat
.\setup.bat
```
*(Uses `setup.bat` to avoid PowerShell `ExecutionPolicy` errors. To preview without changing anything: `.\setup.bat -DryRun`)*

**Linux & macOS:**
```bash
./setup.sh
```
*(To preview without changing anything: `./setup.sh --dry-run`)*

### 3. Open the chat interface

Visit **[http://127.0.0.1:3000](http://127.0.0.1:3000)** (or the port shown at the end of setup).

> **First-time login note:** Open WebUI will ask you to create an Admin account on first launch. This account is stored **100% locally** in your Docker volume — nothing is sent to any external server.

---

## Hardware Presets & Recommended Models

| Hardware Tier | Preset File | Context | KV Cache | Recommended Models |
| :--- | :--- | :---: | :---: | :--- |
| **CPU Only** (8–16 GB RAM) | `cpu-only.env` | `4096` | `f16` | `llama3.2:1b`, `qwen2.5:3b`, `llama3.2:3b` |
| **4–6 GB VRAM** (RTX 3050/4050) | `vram-4-6gb.env` | `4096` | `q8_0` | `llama3.2:3b`, `gemma3:4b`, `nomic-embed-text` |
| **8 GB VRAM** (RTX 4060/3070) | `vram-8gb.env` | `8192` | `q8_0` | `qwen3.5:9b-q4_K_M`, `llama3.1:8b`, `qwen2.5-coder:7b`, `deepseek-r1:8b` |
| **12–16 GB VRAM** (RTX 4070/4080) | `vram-12-16gb.env` | `16384` | `q8_0` | `gemma3:12b`, `qwen2.5:14b`, `qwen2.5-coder:14b`, `deepseek-r1:14b` |
| **24 GB+ VRAM** (RTX 3090/4090) | `vram-24gb-plus.env` | `32768` | `q8_0` | `gemma3:27b`, `qwen2.5:32b`, `qwen2.5-coder:32b` |
| **Apple Silicon** (M1–M4) | `apple-silicon.env` | `8192` | `q8_0` | Sized automatically to ~70% of Unified RAM via native macOS Metal |

See [docs/MODELS.md](docs/MODELS.md) for the full catalog and VRAM breakdown.

---

## Everyday Control & Commands

| Action | Linux / macOS | Windows |
| :--- | :--- | :--- |
| Preview setup safely (no changes) | `./setup.sh --dry-run` | `.\setup.bat -DryRun` |
| Start / Stop stack | `docker compose up -d` / `down` | `docker compose up -d` / `down` |
| Check status / live logs | `docker compose ps` / `logs -f` | `docker compose ps` / `logs -f` |
| Add, switch, or remove models | `./scripts/select-model.sh` | `.\scripts\select-model.bat` |
| Free GPU VRAM immediately | `ollama stop <tag>` *(or via `docker compose exec ollama`)* | `docker compose exec ollama ollama stop <tag>` |
| Check health, ports & GPU offload | `./scripts/doctor.sh` | `.\scripts\doctor.bat` |
| Update images safely (keeps data) | `./scripts/update.sh` | `.\scripts\update.bat` |
| Remove project containers | `./scripts/uninstall.sh` | `.\scripts\uninstall.bat` |

*(Linux/macOS users can also run `make help`, `make setup`, `make models`, `make doctor`, `make logs`, `make update`.)*

See **[docs/USAGE.md](docs/USAGE.md)** for full day-to-day control: Open WebUI settings, unloading VRAM, backup/restore, and connecting VS Code or Python to the local API.

---

## Repository Structure

```text
local-ai-starter/
├── setup.sh / setup.ps1 / setup.bat     # Guided cross-platform installers
├── docker-compose.yml                   # Base stack (localhost-only, isolated volumes)
├── compose/                             # OS & GPU overlays (nvidia, amd, host-ollama)
├── config/presets/                      # Tuned VRAM/CPU/Apple Silicon presets
├── models/catalog.json                  # Single source of truth for model recommendations
├── scripts/                             # Model selector, doctor, updater, uninstall, CI validator
├── docs/                                # Detailed install, config, model & troubleshooting guides
└── .github/                             # CI workflow, issue & PR templates
```

---

## Documentation

- [Installation Guide (Windows, macOS, Linux)](docs/INSTALLATION.md)
- [Daily Control & Operations Guide (Start/Stop, VRAM, Open WebUI, API, Backup)](docs/USAGE.md)
- [Configuration & Performance Tuning Guide](docs/CONFIGURATION.md)
- [Model Selection & VRAM Guide](docs/MODELS.md)
- [Troubleshooting Common Issues](docs/TROUBLESHOOTING.md)
- [Security & Privacy Model](SECURITY.md)
- [Contributing Guide](CONTRIBUTING.md)

---

## License

Released under the [MIT License](LICENSE).
