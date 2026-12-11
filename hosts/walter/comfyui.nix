{ lib, pkgs, user, ... }:

let
  # ComfyUI 0.48 adds Ideogram 4.6. Remove the ComfyUI, frontend, comfy-aimdo and
  # comfy-kitchen overrides when nixpkgs has ComfyUI 0.48 or newer.
  python = pkgs.python3.override {
    packageOverrides = _final: prev: {
      torch = prev.torch-bin;
      torchvision = prev.torchvision-bin;
      torchaudio = prev.torchaudio-bin;
      comfyui-frontend-package = prev.comfyui-frontend-package.overridePythonAttrs rec {
        version = "1.61.13";
        src = pkgs.fetchPypi {
          pname = "comfyui_frontend_package";
          inherit version;
          hash = "sha256-5tvBu0gMq6YRAgXpACago03Dal8WS2PeeqOJTb6uwyE=";
        };
        env.COMFYUI_FRONTEND_VERSION = version;
      };
      comfy-aimdo = prev.comfy-aimdo.overridePythonAttrs rec {
        version = "0.6.2";
        src = pkgs.fetchFromGitHub {
          owner = "Comfy-Org";
          repo = "comfy-aimdo";
          tag = "v${version}";
          hash = "sha256-Kf8dPra8N7TxTdZpwgcvEVWOnjFIFMJ3Ol2pusH3PZM=";
        };
      };
      comfy-kitchen = prev.comfy-kitchen.overridePythonAttrs rec {
        version = "0.2.43";
        src = pkgs.fetchFromGitHub {
          owner = "Comfy-Org";
          repo = "comfy-kitchen";
          tag = "v${version}";
          fetchSubmodules = true;
          hash = "sha256-sh4JxtnsqOhFd98cBQAXvhCuqLhBdBKQxoZOwm3NheY=";
        };
      };
    };
  };
  comfyui = (pkgs.comfyui.override { python3 = python; }).overrideAttrs (old: {
    version = "0.48.2";
    src = pkgs.fetchFromGitHub {
      owner = "Comfy-Org";
      repo = "ComfyUI";
      tag = "v0.48.2";
      hash = "sha256-qImwjEzWFpbDwUCLMpGIa4TbQ/pZOPFgf7/zPN3KWZs=";
    };
    # The template and documentation packages stay at the nixpkgs versions. ComfyUI only warns about them.
    postPatch = (old.postPatch or "") + ''
      substituteInPlace requirements.txt \
        --replace-fail "comfyui-workflow-templates==0.11.132" "comfyui-workflow-templates" \
        --replace-fail "comfyui-embedded-docs==0.5.19" "comfyui-embedded-docs"
    '';
  });
  ggufNodes = pkgs.callPackage ../../pkgs/comfyui-gguf.nix { };
  # Ideogram 4.6 files from ideogram-ai/Ideogram-4.6-dev-Comfy, in ~/models/Ideogram with the repository's folders.
  ideogramFiles = [
    "diffusion_models/ideogram_4.6_int8_convrot.safetensors"
    "text_encoders/qwen3vl_8b_int8_convrot.safetensors"
    "vae/flux2-vae.safetensors"
    "loras/qwen3vl_8b_ideogram_4.6_magic_prompt_lora_bf16.safetensors"
  ];
in
{
  services.comfyui = {
    enable = true;
    package = comfyui;
    listen = [ "127.0.0.1" ];
    port = 8188;
    extraPackages = ps: [ ps.gguf ps.comfyui-manager ];
    extraArgs = [
      "--disable-auto-launch"
      "--preview-method=auto"
      "--enable-manager"
      "--enable-manager-legacy-ui"
    ];
    models = [
      {
        name = "sd_xl_turbo_1.0_fp16.safetensors";
        url = "https://huggingface.co/stabilityai/sdxl-turbo/resolve/71153311d3dbb46851df1931d3ca6e939de83304/sd_xl_turbo_1.0_fp16.safetensors";
        hash = "sha256-6GmsfWlCyzJ9aNXtg6QER6rfIODDNY2YssyeJw2w2iY=";
        installPaths = "checkpoints";
      }
    ];
  };

  systemd.services.comfyui = {
    path = [ pkgs.git ];
    environment = {
      HOME = "/var/lib/comfyui";
      HF_HOME = "/var/cache/comfyui/huggingface";
      TORCH_HOME = "/var/cache/comfyui/torch";
      XDG_CONFIG_HOME = "/var/lib/comfyui/config";
      PYTHONPYCACHEPREFIX = "/var/cache/comfyui/pycache";
    };
    preStart = lib.mkAfter ''
      mkdir -p /var/lib/comfyui/user/default/workflows
      ln -sfn ${ggufNodes} /var/lib/comfyui/custom_nodes/ComfyUI-GGUF
      ln -sfn ${./workflows/sdxl-turbo.json} /var/lib/comfyui/user/default/workflows/sdxl-turbo.json
      ln -sfn ${./workflows/ideogram-4.6.json} /var/lib/comfyui/user/default/workflows/ideogram-4.6.json
      for file in ${lib.escapeShellArgs ideogramFiles}; do
        mkdir -p "$(dirname "/var/lib/comfyui/models/$file")"
        ln -sfn "/var/lib/comfyui/walter-models/Ideogram/$file" "/var/lib/comfyui/models/$file"
      done
    '';
    serviceConfig = {
      CacheDirectory = "comfyui";
      StateDirectoryMode = lib.mkForce "0770";
      SupplementaryGroups = [ "video" "render" ];
      BindReadOnlyPaths = [ "/home/${user}/models:/var/lib/comfyui/walter-models" ];
    };
  };
}
