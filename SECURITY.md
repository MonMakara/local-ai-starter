# Security & Privacy Policy

## Built-In Privacy & Security Defaults
`local-ai-starter` is designed to be **private and localhost-only by default**:

- **Loopback-only bindings:** Both Open WebUI (`127.0.0.1:3000`) and Ollama (`127.0.0.1:11434`) bind exclusively to `127.0.0.1`. Neither service is exposed to your LAN or public Wi-Fi unless you explicitly change `WEBUI_BIND_ADDR` or `OLLAMA_BIND_ADDR`.
- **No cloud routing:** `OLLAMA_NO_CLOUD=1` is set across all presets.
- **No telemetry:** `DO_NOT_TRACK=true`, `ANONYMIZED_TELEMETRY=false`, and `SCARF_NO_ANALYTICS=true` are enabled for Open WebUI.
- **Per-install secret key:** `setup.sh` and `setup.ps1` generate a unique 256-bit random `WEBUI_SECRET_KEY` inside a gitignored `.env` file (mode `600` on Linux/macOS).
- **Isolated Docker state:** Containers and volumes are namespaced under `local-ai-starter` so existing user setups are never modified.

## Important User Reminders
- **Never commit `.env`** to Git or share your `WEBUI_SECRET_KEY`.
- **Never expose Ollama (`11434`) directly to `0.0.0.0`** on an untrusted network — Ollama does not include built-in authentication.
- If you expose Open WebUI on a private LAN, disable new signups in Open WebUI Admin Settings after creating your account, or place it behind Tailscale / an authenticated HTTPS reverse proxy.

## Reporting a Vulnerability
If you discover a security issue in any script or configuration in this repository, please open a private security advisory on GitHub or contact the maintainer directly before public disclosure.
