# Model Selection & VRAM Guide

Choosing the right model for your hardware is the biggest factor in getting a fast, enjoyable local AI experience.

---

## Understanding VRAM & Quantization

1. **Parameters (`3B`, `8B`, `14B`, `32B`):** Larger models generally know more and reason better, but require more VRAM and generate tokens more slowly.
2. **Quantization (`Q4_K_M`, `Q8_0`):** Compresses model weights so they fit on consumer GPUs:
   - `Q4_K_M` (4-bit) is the sweet spot — ~75% smaller than full precision with very high quality.
3. **Why a 6.6 GB model needs an 8 GB GPU:**
   Total VRAM usage = **Model Weights** + **KV Cache (context window)** + **CUDA/Runtime Overhead (~0.5–1 GB)**.
   - Example: `qwen3.5:9b-q4_K_M` (~6.6 GB) + 8K context with `OLLAMA_FLASH_ATTENTION=1` & `OLLAMA_KV_CACHE_TYPE=q8_0` fits cleanly inside an **8 GB RTX 4060** (~30–35 tokens/sec).
   - If a model exceeds VRAM, Ollama spills layers to CPU RAM — it still works, but speed drops dramatically (often 2–5 tokens/sec).

---

## Curated Model Catalog (`models/catalog.json`)

Run `./scripts/select-model.sh` (Linux/macOS) or `.\scripts\select-model.bat` (Windows) anytime to see live `[FIT]` / `[TIGHT]` / `[LARGE]` badges for your hardware and download models interactively.

| Model Tag | Category | Download Size | Min VRAM | Recommended VRAM | Best For |
| :--- | :--- | :---: | :---: | :---: | :--- |
| `llama3.2:1b` | Fast / Light | 1.3 GB | 2 GB | 4 GB | Older CPUs, instant replies |
| `qwen2.5:3b` | Fast / Light | 1.9 GB | 3 GB | 4 GB | Fast multilingual chat on CPU / 4 GB GPU |
| `llama3.2:3b` | Fast / Light | 2.0 GB | 3 GB | 4 GB | General light chat on CPU / 4–6 GB GPU |
| `gemma3:4b` | Vision + Chat | 3.3 GB | 4 GB | 6 GB | Text + image chat on 4–6 GB GPUs |
| `qwen3.5:9b-q4_K_M` | General Chat | 6.6 GB | 7 GB | 8 GB | Strong all-round assistant on 8 GB GPUs |
| `llama3.1:8b` | General Chat | 4.9 GB | 6 GB | 8 GB | Fast general chat with extra VRAM headroom |
| `qwen2.5-coder:7b` | Coding | 4.7 GB | 6 GB | 8 GB | Code writing & debugging on 6–8 GB GPUs |
| `deepseek-r1:8b` | Reasoning | 4.9 GB | 6 GB | 8 GB | Step-by-step math & logic on 6–8 GB GPUs |
| `gemma3:12b` | Vision + Chat | 8.1 GB | 10 GB | 12 GB | High-quality text + vision on 12–16 GB GPUs |
| `qwen2.5:14b` | General Chat | 9.0 GB | 11 GB | 12 GB | Stronger writing & analysis on 12–16 GB GPUs |
| `qwen2.5-coder:14b` | Coding | 9.0 GB | 11 GB | 12 GB | High-accuracy coding on 12–16 GB GPUs |
| `deepseek-r1:14b` | Reasoning | 9.0 GB | 11 GB | 12 GB | Deep reasoning on 12–16 GB GPUs |
| `gemma3:27b` | Vision + Chat | 17.4 GB | 20 GB | 24 GB | Flagship local multimodal on 24 GB+ GPUs |
| `qwen2.5:32b` | General Chat | 19.8 GB | 22 GB | 24 GB | Near-frontier local chat on 24 GB+ GPUs |
| `qwen2.5-coder:32b` | Coding | 19.8 GB | 22 GB | 24 GB | Top-tier local coding on 24 GB+ GPUs |
| `nomic-embed-text` | Embeddings (RAG) | 0.3 GB | 1 GB | 1 GB | Chatting with PDFs & documents in Open WebUI |

---

## Downloading Any Other Model

You are not limited to the curated list! Browse thousands of models at **[https://ollama.com/library](https://ollama.com/library)**, then:
- Choose `[C]` inside `select-model.sh` / `select-model.bat`, **or**
- Pull directly via CLI:
  - Docker Ollama: `docker compose exec ollama ollama pull <model:tag>`
  - Host Ollama: `ollama pull <model:tag>`

---

## Checking Whether a Model Is Running 100% on GPU

While a model is actively loaded (right after sending a chat message), run:
```bash
./scripts/doctor.sh      # Linux / macOS
.\scripts\doctor.bat     # Windows
```
Look at the `PROCESSOR` column from `ollama ps`:
- `100% GPU` — Optimal full GPU acceleration.
- `60% GPU / 40% CPU` — Partial offload; switch to a smaller model or lower `OLLAMA_CONTEXT_LENGTH` in `.env`.
- `100% CPU` — GPU passthrough is not active (see [docs/TROUBLESHOOTING.md](TROUBLESHOOTING.md)).
