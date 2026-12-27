{ lib, llamaServer, glimmerServer, docker, models, user }:

let
  qwen4 = {
    spec-type = "draft-mtp,ngram-mod";
    spec-draft-n-max = 3;
    ctx-size = 98304; # At 131072, llama.cpp moves some Unsloth experts to the CPU.
    spec-draft-sampling = "probabilistic";
    mmproj = "${models}/mmproj/qwen4-35b-a3b/mmproj-Qwen4-35B-A3B-F16.gguf";
  };

  llamaModels = {
    # AtomicChat leaves enough VRAM for the projector and the Repair LoRA.
    qwen4-35b-a3b-uncensored = qwen4 // {
      model = "${models}/AtomicChat/Qwen4-35B-A3B-Uncensored-AD-IQ3_S-00001-of-00002.gguf";
      lora = "${models}/AtomicChat/Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf";
    };

    qwen4-35b-a3b = qwen4 // {
      model = "${models}/Unsloth/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf";
      no-mmproj-offload = true;
    };
  };

  llamaFlags = lib.cli.toCommandLineShell
    (name: { option = "--${name}"; sep = null; explicitBool = false; });

  llama = server: name: flags: {
    cmd = "${server} " + llamaFlags ({
      host = "127.0.0.1";
      port = "\${PORT}";
      alias = name;
      ctx-size = 65536;
      parallel = 1;
      flash-attn = "on";
      jinja = true;
    } // flags);
  };

  dockerRun = name: args: lib.escapeShellArgs ([
    docker
    "run"
    "--rm"
    "--name"
    name
    "--device"
    "nvidia.com/gpu=all"
  ] ++ args);

  gemma = "vllm-gemma4-26b-moe";
  strata = "qwen4-35b-a3b-strata";
in
lib.mapAttrs (llama llamaServer) llamaModels // {
  # Meta's INT4 weights and the rank-1 LoRA both use glimmer-turbo's fast INT4 path.
  walter-coder = llama glimmerServer "walter-coder" {
    model = "${models}/Meta/Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf";
    lora-scaled = "${models}/AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-LoRA.gguf:1.1";
    mmproj = "${models}/Meta/mmproj-Muse-Glimmer-1.5-30B-INT4.gguf";
    image-max-tokens = 4096;
    spec-draft-model = "${models}/Meta/dflash-Muse-Glimmer-1.5-30B-INT4-Q4_K.gguf";
    spec-type = "draft-dflash2";
    spec-draft-n-max = 15;
    n-gpu-layers = 999;
    spec-draft-ngl = 999;
    ctx-size = 262144;
    batch-size = 1536;
    cache-type-k = "q8_0";
    cache-type-v = "q8_0";
    reasoning-effort = "medium"; # The model default is xhigh, and reasoning cannot be off.
    temp = "1.0";
    top-p = "0.95";
    top-k = 64;
    min-p = 0;
  } // {
    env = [ "SPEC_TREE_N=32" "SPEC_TREE_GROW=0.01,0.5,0.8,0.1" ];
  };

  ${gemma} = {
    cmd = dockerRun gemma [
      "--ipc=host"
      "--publish"
      "127.0.0.1:\${PORT}:8000"
      "--volume"
      "walter-huggingface:/root/.cache/huggingface"
      "vllm/vllm-openai:v0.32.0"
      "--served-model-name"
      gemma
      "--model"
      "cyankiwi/gemma-4-26B-A4B-it-AWQ-4bit"
      "--max-model-len"
      "65536"
      "--gpu-memory-utilization"
      "0.92"
      "--max-num-seqs"
      "4"
      "--reasoning-parser"
      "gemma4"
      "--enable-auto-tool-choice"
      "--tool-call-parser"
      "gemma4"
    ];
    cmdStop = "${docker} stop ${gemma}";
  };

  ${strata} = {
    cmd = dockerRun strata [
      "--ulimit"
      "memlock=-1:-1"
      "--shm-size"
      "2g"
      "--publish"
      "127.0.0.1:\${PORT}:8080"
      "--volume"
      "walter-strata:/data"
      "--volume"
      "/home/${user}/models/Strata/Qwen4-35B-A3B:/models:ro"
      "--env"
      "API_KEY"
      "--env"
      "FAMILY=qwen4-35b-a3b"
      "--env"
      "MODEL=Balanced"
      "--env"
      "MODEL_PATH=/models"
      "--env"
      "CONTEXT=131072"
      "--env"
      "PARALLEL=1"
      "ghcr.io/niko1221/strata:0.2.29-cuda13"
    ];
    cmdStop = "${docker} stop --time 120 ${strata}";
    env = [ "API_KEY=\${env.WALTER_AI_API_KEY}" ];
    checkEndpoint = "/health";
  };
}
