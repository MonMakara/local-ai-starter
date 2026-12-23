# Changelog

All notable changes to `local-ai-starter` will be documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2026-12-23

### Added
- Cross-platform guided setup scripts: `setup.sh` (Linux & macOS), `setup.ps1` + `setup.bat` (Windows PowerShell 5.1 & 7+).
- Read-only `--dry-run` / `-DryRun` mode for safe verification on already-configured machines.
- Automatic hardware detection (NVIDIA VRAM, AMD ROCm, Apple Silicon Unified Memory, CPU/RAM) and 6 tuned presets (`cpu-only`, `vram-4-6gb`, `vram-8gb`, `vram-12-16gb`, `vram-24gb-plus`, `apple-silicon`).
- Hardware-filtered interactive model selector (`select-model.sh` / `.ps1` / `.bat`) powered by `models/catalog.json` with disk-space and VRAM fit checks.
- Docker Compose base stack and modular overlays (`nvidia.yml`, `amd.yml`, `host-ollama-linux.yml`, `host-ollama-macos.yml`) with localhost-only bindings and collision-free volume/project names.
- Built-in diagnostics (`doctor.sh` / `.ps1` / `.bat`), safe updater (`update`), safe uninstall (`uninstall`), and optional native Linux systemd Ollama installer (`install-native-linux.sh`).
- Full documentation suite (`INSTALLATION.md`, `USAGE.md`, `CONFIGURATION.md`, `MODELS.md`, `TROUBLESHOOTING.md`), `CONTRIBUTING.md`, `SECURITY.md`, and GitHub Actions CI validation workflow.
