# Walter

Named after Walter Bishop from *Fringe*. My local AI workstation.

Intel i5-13600K, RTX 3090 (24 GB), 24 GB RAM, 512 GB NVMe, NixOS with NVIDIA's
open kernel modules. Everything comes from nixpkgs, except vLLM, which runs
from its official container because nixpkgs marks CUDA vLLM as broken.

| Use | Address |
| --- | --- |
| Open WebUI: chat and images | http://192.168.1.173:8080 |
| OpenAI-compatible API | http://192.168.1.173:8000/v1 |
| Model controls | http://192.168.1.173:8000/ui |
| ComfyUI | http://192.168.1.173:8000/comfyui/ |

## Models

[llama-swap](https://github.com/mostlygeek/llama-swap) serves one model at a
time on port 8000. Pick a model by name in Open WebUI or in the API request;
llama-swap stops the old model and starts the new one. A model can use
llama.cpp or vLLM, so you switch the engine the same way.

All models are in the list at the top of [`ai.nix`](ai.nix):

- `llamaModels`: a GGUF file in `~/models` and its `llama-server` flags.
- `vllmModels`: a Hugging Face model ID and its `vllm serve` flags.

To add a model, copy a line, change the name and file, then rebuild.

Performance defaults:

- Flash attention is on, and the whole model stays on the GPU when it fits.
  If it does not fit, llama.cpp's `--fit` moves MoE expert weights to RAM.
- Models with an MTP layer (Qwen3.8 family) use MTP speculative decoding.
- The Qwen3.8 models and Inkling also use `ngram-mod` speculative decoding. It drafts
  tokens that repeat the context. When the model rewrites a file, `walter-coder` goes
  from about 70–90 to 341 tokens/s and Inkling from 60 to 64. Chat speed does not change.
- [gpu-unlock](https://github.com/Zagitta/gpu-unlock) removes the GeForce tensor-core
  limit on the 3090 before the NVIDIA driver loads ([`gpu-unlock.nix`](gpu-unlock.nix)).

Measured generation speed (tokens/s):

| Model | Type | Without MTP | With MTP |
| --- | --- | --- | --- |
| Qwen3.8 27B Q4 | dense | 25–31 | 55–62 |
| Gemma 4 26B-A4B Q4 | MoE | 134–166 | – |
| RavenX 35B-A3B Q4 | MoE | 172 | 182 |
| Inkling 2 Mini IQ4_XS | MoE | 63 | – |

## Images

ComfyUI shares the GPU through llama-swap. A text request waits for queued
images, then ComfyUI unloads its models. SDXL Turbo and a four-step workflow
are included.

## Access

Run `walter-connect` once on the laptop. It copies the API key and the Open WebUI
password to `~/.config/walter/`. `claude-walter` uses `walter-coder`.
`opencode-walter` uses `walter-coder` by default and also lists `inkling-2-mini`,
`bughunter-9b-q6` and `qwen4-35b-a3b`.
Ports 8000 and 8080 are open only on the wired LAN. Use a VPN for remote access.
