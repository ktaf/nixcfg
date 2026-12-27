{ lib, llamaServer, glimmerServer, docker, models, user }:

let
  toFlags = lib.cli.toCommandLineShell
    (name: { option = "--${name}"; sep = null; explicitBool = false; });

  llama = server: flags: name: {
    cmd = "${server} " + toFlags ({
      host = "127.0.0.1";
      port = "\${PORT}";
      alias = name;
      parallel = 1;
      flash-attn = "on";
      jinja = true;
    } // flags);
  };

  qwen4 = flags: llama llamaServer ({
    ctx-size = 98304; # At 131072, llama.cpp moves some Unsloth experts to the CPU.
    mmproj = "${models}/mmproj/qwen4-35b-a3b/mmproj-Qwen4-35B-A3B-F16.gguf";
    spec-type = "draft-mtp,ngram-mod";
    spec-draft-n-max = 3;
    spec-draft-sampling = "probabilistic";
  } // flags);

  container = args: name: {
    cmd = "${docker} run --rm --name ${name} --device nvidia.com/gpu=all ${args}";
    cmdStop = "${docker} stop ${name}";
  };
in
# Every entry gets its own name as the last argument.
lib.mapAttrs (name: model: model name) {
  # Meta's INT4 weights and the rank-1 LoRA both use glimmer-turbo's fast INT4 path.
  walter-coder = name: llama glimmerServer
    {
      model = "${models}/Meta/Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf";
      lora-scaled = "${models}/AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-LoRA.gguf:1.1";
      n-gpu-layers = 999;
      ctx-size = 262144;
      batch-size = 1536;
      cache-type-k = "q8_0";
      cache-type-v = "q8_0";

      mmproj = "${models}/Meta/mmproj-Muse-Glimmer-1.5-30B-INT4.gguf";
      image-max-tokens = 4096;

      spec-type = "draft-dflash2";
      spec-draft-model = "${models}/Meta/dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf";
      spec-draft-ngl = 999;
      spec-draft-n-max = 15;

      reasoning-effort = "medium"; # The model default is xhigh, and reasoning cannot be off.
      temp = "1.0";
      top-p = "0.95";
      top-k = 64;
      min-p = 0;
    }
    name // {
    env = [ "SPEC_TREE_N=32" "SPEC_TREE_GROW=0.01,0.5,0.8,0.1" ];
  };

  # AtomicChat leaves enough VRAM for the projector, the Repair LoRA and a newer MTP layer.
  qwen4-35b-a3b-uncensored = qwen4 {
    model = "${models}/AtomicChat/Qwen4-35B-A3B-Uncensored-AD-IQ3_S-00001-of-00002.gguf";
    lora = "${models}/AtomicChat/Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf";
    spec-draft-model = "${models}/Unsloth/mtp-Qwen4-35B-A3B-Q4_K.gguf";
  };

  qwen4-35b-a3b = qwen4 {
    model = "${models}/Unsloth/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf";
    no-mmproj-offload = true;
  };

  qwen4-35b-a3b-strata = name: container ''
    --stop-timeout 120 --ulimit memlock=-1:-1 --shm-size 2g
    --publish 127.0.0.1:''${PORT}:8080
    --volume walter-strata:/data
    --volume /home/${user}/models/Strata/Qwen4-35B-A3B:/models:ro
    --env API_KEY
    --env FAMILY=qwen4-35b-a3b
    --env MODEL=Balanced
    --env MODEL_PATH=/models
    --env CONTEXT=131072
    --env PARALLEL=1
    ghcr.io/niko1221/strata:0.2.44-cuda13
  ''
    name // {
    env = [ "API_KEY=\${env.WALTER_AI_API_KEY}" ];
    checkEndpoint = "/health";
  };

  vllm-gemma4-26b-moe = name: container ''
    --ipc=host
    --publish 127.0.0.1:''${PORT}:8000
    --volume walter-huggingface:/root/.cache/huggingface
    vllm/vllm-openai:v0.32.0
    --model cyankiwi/gemma-4-26B-A4B-it-AWQ-4bit
    --served-model-name ${name}
    --max-model-len 65536
    --max-num-seqs 4
    --gpu-memory-utilization 0.92
    --reasoning-parser gemma4
    --enable-auto-tool-choice
    --tool-call-parser gemma4
  ''
    name;
}
