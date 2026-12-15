# Walter

Named after Walter Bishop from *Fringe*. My local AI workstation.

Intel i5-13600K, RTX 3090 (24 GB), 24 GB RAM, 512 GB NVMe, NixOS with NVIDIA's
open kernel modules. Everything comes from nixpkgs, with these exceptions:

- vLLM runs from its official container, because nixpkgs marks CUDA vLLM as broken.
- [Strata](https://github.com/Niko1221/Strata) runs from its official container.
- ComfyUI is 0.48.2 instead of the nixpkgs 0.45.4, because Ideogram 4.6 needs 0.48.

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
- `strata`: `qwen4-35b-a3b-strata`, Qwen4 35B-A3B with Strata's Balanced pack from
  `~/models/Strata/Qwen4-35B-A3B`.

To add a model, copy a line, change the name and file, then rebuild.

Performance defaults:

- Flash attention is on, and the whole model stays on the GPU when it fits.
  If it does not fit, llama.cpp's `--fit` moves MoE expert weights to RAM.
- Models with an MTP layer (Qwen3.8 and Qwen4) use MTP speculative decoding.
- Qwen3.8 and Qwen4 accept images through their vision projector (`mmproj`).
  `walter-coder` runs the projector on the GPU. The other models run it on the CPU.
- These models and Inkling also use `ngram-mod` speculative decoding. It drafts
  tokens that repeat the context. When the model rewrites a file, `qwen3.8-27b-coder` goes
  from about 70–90 to 341 tokens/s and Inkling from 60 to 64. Chat speed does not change.
- [gpu-unlock](https://github.com/Zagitta/gpu-unlock) removes the GeForce tensor-core
  limit on the 3090 before the NVIDIA driver loads ([`gpu-unlock.nix`](gpu-unlock.nix)).

Measured generation speed (tokens/s):

| Model | Type | Without MTP | With MTP |
| --- | --- | --- | --- |
| Qwen3.8 27B Q4 | dense | 25–31 | 55–62 |
| Qwen4 35B-A3B UD-IQ4_XS | MoE | – | 125 |
| Inkling 2 Mini IQ4_XS | MoE | 63 | – |

## Images

ComfyUI shares the GPU through llama-swap. A text request waits for queued
images, then ComfyUI unloads its models. SDXL Turbo and a four-step workflow
are included.

The `ideogram-4.6` workflow uses the int8 files of
[Ideogram 4.6](https://huggingface.co/ideogram-ai/Ideogram-4.6-dev-Comfy), the
pair that ComfyUI recommends for a 24 GB card. Keep the repository's folders in
`~/models/Ideogram`.

## Access

Run `walter-connect` once on the laptop. It copies the API key and the Open WebUI
password to `~/.config/walter/`. `walter-coder` is Qwen4 35B-A3B Uncensored (AtomicChat
v6 AD-IQ3_S with the Repair LoRA). `claude-walter` uses `walter-coder`. `opencode-walter`
uses `walter-coder` by default and also lists `qwen3.8-27b-coder`, `inkling-2-mini`,
`qwen4-35b-a3b` (Unsloth UD-IQ4_XS) and `qwen4-35b-a3b-strata`.
Ports 8000 and 8080 are open only on the wired LAN. Use a VPN for remote access.
