# Walter

Named after Walter Bishop from *Fringe*. My local AI workstation.

Intel i5-13600K, RTX 3090 (24 GB), 24 GB RAM, 512 GB NVMe, NixOS with NVIDIA's
open kernel modules. Everything comes from nixpkgs, with these exceptions:

- vLLM runs from its official container, because nixpkgs marks CUDA vLLM as broken.
- Open WebUI runs from its official container, because the Nix cache has no binary for it.
- [Strata](https://github.com/Niko1221/Strata) runs from its official container.
- `walter-coder` runs on [glimmer-turbo](https://github.com/NevermindNilas/glimmer-turbo),
  a patched llama.cpp for Muse Glimmer 1.5 on the RTX 3090 ([`glimmer-turbo.nix`](../../pkgs/glimmer-turbo.nix)).
- ComfyUI is 0.48.2 instead of the nixpkgs 0.45.4, because Ideogram 4.6 needs 0.48.

| Use | Address |
| --- | --- |
| Open WebUI: chat and images | http://192.168.1.173:8080 |
| OpenAI-compatible API | http://192.168.1.173:8000/v1 |
| Model controls | http://192.168.1.173:8000/ui |
| ComfyUI | http://192.168.1.173:8000/comfyui/ |

## Models

[llama-swap](https://github.com/mostlygeek/llama-swap) serves one text model
at a time on port 8000. Pick a model in Open WebUI or name it in an API request.
[`ai.nix`](ai.nix) handles routing, GPU sharing and credentials.

Edit [`models.nix`](models.nix) to change a model or its launch flags.

- For llama.cpp, add an entry with `llama` or `qwen4`. The `${models}` directory maps
  to `~/models` on Walter.
- vLLM downloads Gemma from Hugging Face into the `walter-huggingface` Docker volume.
- Strata reads the Balanced pack, PLE and MTP files from `~/models/Strata/Qwen4-35B-A3B`.

### Muse Glimmer 1.5 30B Uncensored (`walter-coder`)

The model needs four files:

| Folder in `~/models` | File | Source |
| --- | --- | --- |
| `Meta` | `Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf` | [Meta](https://huggingface.co/meta-models/Muse-Glimmer-1.5-30B-GGUF) |
| `Meta` | `dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf` | Meta |
| `Meta` | `mmproj-Muse-Glimmer-1.5-30B-INT4.gguf` | Meta |
| `AtomicChat` | `Muse-Glimmer-1.5-30B-Uncensored-LoRA.gguf` | [AtomicChat](https://huggingface.co/AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-GGUF) |

The LoRA adds the uncensored edit at strength 1.1. The other AtomicChat files already
contain this edit, but they do not use the fast INT4 path of glimmer-turbo.

### Performance

- Flash attention is on, and the whole model stays on the GPU when it fits.
  If it does not fit, llama.cpp's `--fit` moves MoE expert weights to RAM.
- The Qwen4 models use MTP speculative decoding. The AtomicChat file contains the old MTP
  layer, so it loads Unsloth's newer one from `Unsloth/mtp-Qwen4-35B-A3B-Q4_K.gguf`. This
  increased the speed from 127 to 141 tokens/s. The Qwen4 DFlash-2 draft model gave only 107.
- Qwen4 keeps its 10.7 GiB n-gram table on disk. Probabilistic drafts improved
  generation speed by 5% at temperature 1.0. A microbatch of 2048 cut speed by 8%
  on `qwen4-35b-a3b-uncensored`.
- Muse Glimmer and Qwen4 accept images through their vision projector (`mmproj`).
  `qwen4-35b-a3b-uncensored` and `walter-coder` run the projector on the GPU. `qwen4-35b-a3b`
  runs it on the CPU.
- `walter-coder` uses the DFlash-2 draft model. The glimmer-turbo author measured 192 tokens/s
  on an RTX 3090, against 113 with stock llama.cpp. This is not measured on Walter yet.
- The Qwen4 models also use `ngram-mod` speculative decoding. It drafts tokens that
  repeat the context, for example when the model rewrites a file.
- [gpu-unlock](https://github.com/Zagitta/gpu-unlock) removes the GeForce tensor-core
  limit on the 3090 before the NVIDIA driver loads ([`gpu-unlock.nix`](gpu-unlock.nix)).

Measured generation speed in tokens per second

| Model | Type | Without MTP | With MTP |
| --- | --- | --- | --- |
| Qwen4 35B-A3B Uncensored AD-IQ3_S | MoE | – | 141 |
| Qwen4 35B-A3B UD-IQ4_XS | MoE | – | 125 |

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
password to `~/.config/walter/`. `walter-coder` is Muse Glimmer 1.5 30B Uncensored.
`claude-walter` uses `walter-coder`. `opencode-walter` uses `walter-coder` by default and
also lists `qwen4-35b-a3b-uncensored` (AtomicChat v6 AD-IQ3_S with the Repair LoRA),
`qwen4-35b-a3b` (Unsloth UD-IQ4_XS) and `qwen4-35b-a3b-strata`.
Ports 8000 and 8080 are open only on the wired LAN. Use a VPN for remote access.
