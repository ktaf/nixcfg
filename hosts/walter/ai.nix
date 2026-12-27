{ config, lib, pkgs, user, ... }:

let
  llamaCpp = pkgs.llama-cpp.override { cudaSupport = true; };
  glimmerTurbo = pkgs.callPackage ../../pkgs/glimmer-turbo.nix { };
  models = "/run/llama-swap/models";
  textModels = import ./models.nix {
    inherit lib models user;
    llamaServer = lib.getExe' llamaCpp "llama-server";
    glimmerServer = lib.getExe' glimmerTurbo "llama-server";
    docker = lib.getExe config.virtualisation.docker.package;
  };

  # Wait for queued images and free VRAM before starting a text model.
  comfyUrl = "http://127.0.0.1:${toString config.services.comfyui.port}";
  releaseComfyGpu = pkgs.writeShellApplication {
    name = "release-comfyui-gpu";
    runtimeInputs = [ pkgs.curl pkgs.jq ];
    text = ''
      comfy=${comfyUrl}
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
    proxy = comfyUrl;
    checkEndpoint = "/";
    unlisted = true;
    ttl = 0;
    unloadTimeout = 3600;
  };

  # Browser sockets stay open. Open WebUI closes its socket after each image.
  imageModels = {
    comfyui_auto = comfyLease;
    comfyui_webui = comfyLease;
  };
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
        allowedOrigins = lib.concatMap
          (host: [
            "http://${host}:${toString config.services.llama-swap.port}"
            "http://${host}:${toString config.services.open-webui.port}"
          ]) [ "walter.local" "192.168.1.173" ];
        allowCredentials = true;
      };

      models = textModels // imageModels;
      routing.router = {
        use = "group";
        settings.groups = {
          text = {
            members = lib.attrNames textModels;
            swap = true;
            exclusive = true;
          };
          images = {
            members = lib.attrNames imageModels;
            swap = false;
            exclusive = true;
          };
        };
      };
    };
  };

  hardware.nvidia-container-toolkit.enable = true;
  virtualisation.docker.enable = true;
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
        BindReadOnlyPaths = [ "/home/${user}/models:${models}" ];
        # A private user namespace hides the Docker socket group.
        SupplementaryGroups = [ "docker" ];
        PrivateUsers = lib.mkForce false;
        # Stop llama-swap first, so it can wait for queued ComfyUI images.
        KillMode = "mixed";
        TimeoutStopSec = "65min";
      };
    };
  };
}
