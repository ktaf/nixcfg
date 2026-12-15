{ config, lib, pkgs, user, ... }:

let
  # MTP drafts with the model's MTP layer. ngram-mod drafts tokens that repeat the context,
  # for example when an agent rewrites a file.
  mtp = { spec-type = "draft-mtp,ngram-mod"; spec-draft-n-max = 3; };
  # Image input needs the model's vision projector (mmproj) from ~/models/mmproj.
  # The 27B models leave no VRAM for it, so their projector runs on the CPU.
  qwenVision = { mmproj = "mmproj/qwen3.8-27b/mmproj-F16.gguf"; no-mmproj-offload = true; };
  # Qwen4 35B-A3B. The 10.7 GiB n-gram table in part 2 stays on disk (--lazy-mode auto).
  # Part 1 goes on the GPU. Probabilistic drafts gave 5% more tokens/s at temperature 1.0.
  qwen4 = mtp // {
    ctx-size = 98304;
    spec-draft-sampling = "probabilistic";
    mmproj = "mmproj/qwen4-35b-a3b/mmproj-Qwen4-35B-A3B-F16.gguf";
  };
  llamaModels = {
    # AtomicChat v6 uncensored. Part 1 is 18.22 GiB, 0.89 GiB less than Unsloth's UD-IQ4_XS,
    # so the vision projector also fits on the GPU.
    # The Repair LoRA changes only the output layer. --ubatch-size 2048 cost 8% tokens/s.
    walter-coder = qwen4 // {
      model = "AtomicChat/Qwen4-35B-A3B-Uncensored-AD-IQ3_S-00001-of-00002.gguf";
      lora = "AtomicChat/Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf";
    };
    "qwen3.8-27b-coder" = mtp // qwenVision // {
      model = "Qwen3.8-27B-TurboFCFusion-735-882-Here-Uncen-NEO-CODER-MAX-MTP-Q4_K_M.gguf";
      chat-template-file = "${./qwen-turbo-mtp.jinja}";
    };
    "qwen3.8-27b" = mtp // qwenVision // { model = "Unsloth/Qwen3.8-27B-UD-Q4_K_XL.gguf"; };
    "qwen3.8-27b-q5" = mtp // qwenVision // { model = "Unsloth/Qwen3.8-27B-UD-Q5_K_XL.gguf"; ctx-size = 32768; };
    # At 131072 tokens, IQ4_XS no longer fits and --fit moves experts to the CPU.
    # Its vision projector runs on the CPU.
    qwen4-35b-a3b = qwen4 // {
      model = "Unsloth/Qwen4-35B-A3B-UD-IQ4_XS-00001-of-00002.gguf";
      no-mmproj-offload = true;
    };
    inkling-2-mini = { model = "Inkling-2-Mini-Uncensored-AD-IQ4_XS.gguf"; ctx-size = 131072; ubatch-size = 128; spec-type = "ngram-mod"; };
  };

  # vLLM models: Hugging Face ID plus vLLM flags. Nixpkgs marks CUDA vLLM as
  # broken, so vLLM runs from its official container.
  vllmModels = {
    vllm-gemma4-26b-moe = [
      "cyankiwi/gemma-4-26B-A4B-it-AWQ-4bit"
      "--max-model-len" "65536"
      "--gpu-memory-utilization" "0.92"
      "--max-num-seqs" "4"
      "--reasoning-parser" "gemma4"
      "--enable-auto-tool-choice"
      "--tool-call-parser" "gemma4"
    ];
  };

  llamaCpp = pkgs.llama-cpp.override { cudaSupport = true; };
  llamaFlags = lib.cli.toCommandLineShell
    (name: { option = "--${name}"; sep = null; explicitBool = false; });
  llamaServer = name: flags: {
    cmd = "${lib.getExe' llamaCpp "llama-server"} " + llamaFlags ({
      host = "127.0.0.1";
      port = "\${PORT}";
      alias = name;
      ctx-size = 65536;
      parallel = 1;
      flash-attn = "on";
      jinja = true;
    } // flags // lib.mapAttrs (_: file: "/run/llama-swap/models/${file}")
      (lib.getAttrs (lib.intersectLists [ "model" "mmproj" "lora" ] (lib.attrNames flags)) flags));
  };

  docker = lib.getExe config.virtualisation.docker.package;
  vllmServer = name: args: {
    cmd = lib.escapeShellArgs ([
      docker "run" "--rm" "--name" name
      "--device" "nvidia.com/gpu=all"
      "--ipc=host"
      "--publish" "127.0.0.1:\${PORT}:8000"
      "--volume" "walter-huggingface:/root/.cache/huggingface"
      "vllm/vllm-openai:v0.32.0"
      "--served-model-name" name
      "--model"
    ] ++ args);
    cmdStop = "${docker} stop ${name}";
  };

  # Strata runs Qwen4 with its own engine and .strata pack (github.com/Niko1221/Strata).
  # The folder holds Qwen4-35B-A3B-Balanced.strata, Qwen4-35B-A3B-PLE-Q4.gguf and Qwen4-35B-A3B-MTP.strata.
  strata = {
    cmd = lib.escapeShellArgs [
      docker "run" "--rm" "--name" "qwen4-35b-a3b-strata"
      "--device" "nvidia.com/gpu=all"
      "--ulimit" "memlock=-1:-1"
      "--shm-size" "2g"
      "--publish" "127.0.0.1:\${PORT}:8080"
      "--volume" "walter-strata:/data"
      "--volume" "/home/${user}/models/Strata/Qwen4-35B-A3B:/models:ro"
      "--env" "API_KEY"
      "--env" "FAMILY=qwen4-35b-a3b"
      "--env" "MODEL=Balanced"
      "--env" "MODEL_PATH=/models"
      "--env" "CONTEXT=131072"
      "--env" "PARALLEL=1"
      "ghcr.io/niko1221/strata:0.2.29-cuda13"
    ];
    cmdStop = "${docker} stop --time 120 qwen4-35b-a3b-strata";
    # `--env API_KEY` copies the key from this environment, so the key is not in the process list.
    env = [ "API_KEY=\${env.WALTER_AI_API_KEY}" ];
    checkEndpoint = "/health";
  };

  # ComfyUI shares the GPU through llama-swap. Before a text model loads,
  # this waits for queued images, unloads ComfyUI's models and ends the lease.
  releaseComfyGpu = pkgs.writeShellApplication {
    name = "release-comfyui-gpu";
    runtimeInputs = [ pkgs.curl pkgs.jq ];
    text = ''
      comfy=http://127.0.0.1:8188
      until curl -fs "$comfy/queue" | jq -e '.queue_running + .queue_pending == []' >/dev/null; do
        kill -0 "$1" 2>/dev/null || exit 0
        sleep 1
      done
      curl -fs -X POST "$comfy/free" -H 'Content-Type: application/json' \
        -d '{"unload_models": true, "free_memory": true}' || true
      while stats=$(curl -fs "$comfy/system_stats"); do
        jq -e '.devices[0].torch_vram_total <= 64 * 1024 * 1024' <<<"$stats" >/dev/null && break
        sleep 1
      done
      kill -INT "$1" 2>/dev/null || true
    '';
  };
  comfyLease = {
    cmd = "${pkgs.coreutils}/bin/sleep infinity";
    cmdStop = "${lib.getExe releaseComfyGpu} \${PID}";
    proxy = "http://127.0.0.1:8188";
    checkEndpoint = "/";
    unlisted = true;
    ttl = 0;
    unloadTimeout = 3600;
  };

  textModels = lib.mapAttrs llamaServer llamaModels // lib.mapAttrs vllmServer vllmModels
    // { qwen4-35b-a3b-strata = strata; };
in
{
  services.llama-swap = {
    enable = true;
    listenAddress = "0.0.0.0";
    port = 8000;
    # The API key exists only at runtime, so Nix cannot validate the config.
    validateConfigFile = false;
    settings = {
      apiKeys = [ "\${env.WALTER_AI_API_KEY}" ];
      # The first vLLM start downloads the model and compiles CUDA graphs.
      healthCheckTimeout = 1800;
      globalTTL = 0;
      captureBuffer = 0;
      helpagent.disable = true;
      security.cors = {
        allowedOrigins = [
          "http://walter.local:8000"
          "http://walter.local:8080"
          "http://192.168.1.173:8000"
          "http://192.168.1.173:8080"
        ];
        allowCredentials = true;
      };
      # Browser sockets stay open; Open WebUI sockets end with each image job.
      models = textModels // { comfyui_auto = comfyLease; comfyui_webui = comfyLease; };
      routing.router = {
        use = "group";
        settings.groups = {
          text = {
            members = lib.attrNames textModels;
            swap = true;
            exclusive = true;
          };
          images = {
            members = [ "comfyui_auto" "comfyui_webui" ];
            swap = false;
            exclusive = true;
          };
        };
      };
    };
  };

  hardware.nvidia-container-toolkit.enable = true;
  virtualisation.docker.enable = true;
  users.users.${user}.extraGroups = [ "comfyui" "docker" ];
  environment.systemPackages = [ llamaCpp ];

  systemd.services = {
    walter-ai-credentials = {
      description = "Create Walter's local AI credentials";
      before = [ "llama-swap.service" "open-webui.service" ];
      path = [ pkgs.coreutils pkgs.openssl ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        StateDirectory = "walter-ai";
        StateDirectoryMode = "0755";
        UMask = "0077";
      };
      script = ''
        cd /var/lib/walter-ai
        for name in api-key admin-password webui-secret; do
          if [ ! -s "$name" ]; then
            openssl rand -hex 32 > "$name"
          fi
        done
        chown ${lib.escapeShellArg user} api-key admin-password
        chmod 0400 api-key admin-password
        printf 'WALTER_AI_API_KEY=%s\n' "$(cat api-key)" > gateway-environment
        {
          printf 'OPENAI_API_KEY=%s\n' "$(cat api-key)"
          printf 'COMFYUI_API_KEY=%s\n' "$(cat api-key)"
          printf 'WEBUI_ADMIN_PASSWORD=%s\n' "$(cat admin-password)"
          printf 'WEBUI_SECRET_KEY=%s\n' "$(cat webui-secret)"
        } > environment
      '';
    };

    llama-swap = {
      requires = [ "walter-ai-credentials.service" "comfyui.service" ];
      wants = [ "docker.service" ];
      after = [ "walter-ai-credentials.service" "comfyui.service" "docker.service" ];
      serviceConfig = {
        EnvironmentFile = "/var/lib/walter-ai/gateway-environment";
        RuntimeDirectory = "llama-swap";
        BindReadOnlyPaths = [ "/home/${user}/models:/run/llama-swap/models" ];
        # vLLM runs through the Docker socket; a private user namespace hides its group.
        SupplementaryGroups = [ "docker" ];
        PrivateUsers = lib.mkForce false;
        # Stop llama-swap first, so it can wait for queued ComfyUI images.
        KillMode = "mixed";
        TimeoutStopSec = "65min";
      };
    };
  };
}
