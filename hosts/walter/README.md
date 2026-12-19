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

[llama-swap](https://github.com/mostlygeek/llama-swap) serves one text model
at a time on port 8000. Pick a model in Open WebUI or name it in an API request.
[`ai.nix`](ai.nix) handles routing, GPU sharing and credentials.

Edit [`models.nix`](models.nix) to change a model or its launch flags.

- For llama.cpp, add an entry to `llamaModels`. The `${models}` directory maps to
  `~/models` on Walter.
- vLLM downloads Gemma from Hugging Face into the `walter-huggingface` Docker volume.
- Strata reads the Balanced pack, PLE and MTP files from `~/models/Strata/Qwen4-35B-A3B`.

### Optional Qwen3.8 presets

These two GGUF files are absent on Walter. To restore either preset, put its
file in `~/models/Unsloth`, copy its entry into `llamaModels` and rebuild.

```nix
"qwen3.8-27b" = qwen38 // {
  model = "${models}/Unsloth/Qwen3.8-27B-UD-Q4_K_XL.gguf";
};

"qwen3.8-27b-q5" = qwen38 // {
  model = "${models}/Unsloth/Qwen3.8-27B-UD-Q5_K_XL.gguf";
  ctx-size = 32768;
};
```

### Performance

- Flash attention is on, and the whole model stays on the GPU when it fits.
  If it does not fit, llama.cpp's `--fit` moves MoE expert weights to RAM.
- Models with an MTP layer (Qwen3.8 and Qwen4) use MTP speculative decoding.
- Qwen4 keeps its 10.7 GiB n-gram table on disk. Probabilistic drafts improved
  generation speed by 5% at temperature 1.0. A microbatch of 2048 cut speed by 8%
  on `walter-coder`.
- Qwen3.8 and Qwen4 accept images through their vision projector (`mmproj`).
  `walter-coder` runs the projector on the GPU. The other models run it on the CPU.
- These models and Inkling also use `ngram-mod` speculative decoding. It drafts
  tokens that repeat the context. When the model rewrites a file, `qwen3.8-27b-coder` goes
  from about 70–90 to 341 tokens/s and Inkling from 60 to 64. Chat speed does not change.
- [gpu-unlock](https://github.com/Zagitta/gpu-unlock) removes the GeForce tensor-core
  limit on the 3090 before the NVIDIA driver loads ([`gpu-unlock.nix`](gpu-unlock.nix)).

Measured generation speed in tokens per second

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
