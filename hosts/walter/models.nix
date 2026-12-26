{ lib, llamaServer, docker, models, user }:

let
  mtp = {
    spec-type = "draft-mtp,ngram-mod";
    spec-draft-n-max = 3;
  };

  qwen38 = mtp // {
    mmproj = "${models}/mmproj/qwen3.8-27b/mmproj-F16.gguf";
    no-mmproj-offload = true; # The 27B weights leave no room for the projector.
  };

  qwen4 = mtp // {
    ctx-size = 98304; # At 131072, llama.cpp moves some Unsloth experts to the CPU.
    spec-draft-sampling = "probabilistic";
    mmproj = "${models}/mmproj/qwen4-35b-a3b/mmproj-Qwen4-35B-A3B-F16.gguf";
  };

  llamaModels = {
    # AtomicChat leaves enough VRAM for the projector and the Repair LoRA.
    walter-coder = qwen4 // {
      model = "${models}/AtomicChat/Qwen4-35B-A3B-Uncensored-AD-IQ3_S-00001-of-00002.gguf";
      lora = "${models}/AtomicChat/Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf";
    };

    qwen4-35b-a3b = qwen4 // {
      model = "${models}/Unsloth/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf";
      no-mmproj-offload = true;
    };

    "qwen3.8-27b-coder" = qwen38 // {
      model = "${models}/Qwen3.8-27B-TurboFCFusion-735-882-Here-Uncen-NEO-CODER-MAX-MTP-Q4_K_M.gguf";
      chat-template-file = "${./qwen-turbo-mtp.jinja}";
    };

    inkling-2-mini = {
      model = "${models}/Inkling-2-Mini-Uncensored-AD-IQ4_XS.gguf";
      ctx-size = 131072;
      ubatch-size = 128;
      spec-type = "ngram-mod";
    };
  };

  llamaFlags = lib.cli.toCommandLineShell
    (name: { option = "--${name}"; sep = null; explicitBool = false; });

  llama = name: flags: {
    cmd = "${llamaServer} " + llamaFlags ({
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
lib.mapAttrs llama llamaModels // {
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
