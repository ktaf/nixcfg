{ lib, pkgs, user, ... }:

let
  ggufNodes = pkgs.callPackage ../../pkgs/comfyui-gguf.nix { };
  # Keep the upstream folder layout in ~/models/Ideogram.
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
    package = pkgs.pkgsCuda.callPackage ../../pkgs/comfyui.nix { };
    listen = [ "127.0.0.1" ];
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
      cd /var/lib/comfyui
      mkdir -p user/default/workflows
      ln -sfn ${ggufNodes} custom_nodes/ComfyUI-GGUF
      ln -sfn ${./workflows/sdxl-turbo.json} user/default/workflows/sdxl-turbo.json
      ln -sfn ${./workflows/ideogram-4.6.json} user/default/workflows/ideogram-4.6.json
      for file in ${lib.escapeShellArgs ideogramFiles}; do
        mkdir -p "$(dirname "models/$file")"
        ln -sfn "/var/lib/comfyui/walter-models/Ideogram/$file" "models/$file"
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
