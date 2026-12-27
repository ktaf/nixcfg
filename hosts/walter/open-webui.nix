{ config, ... }:

let
  inherit (config.services.open-webui) port;
  gateway = "http://127.0.0.1:${toString config.services.llama-swap.port}";
in
{
  # The official image needs no compilation. The Nix cache has no Open WebUI because of its license.
  virtualisation.oci-containers.backend = "docker";
  virtualisation.oci-containers.containers.open-webui = {
    serviceName = "open-webui";
    image = "ghcr.io/open-webui/open-webui:v0.14.1-slim";
    networks = [ "host" ];
    volumes = [ "/var/lib/open-webui/data:/app/backend/data" ];
    environmentFiles = [ "/var/lib/walter-ai/environment" ];
    environment = {
      PORT = toString port;
      WEBUI_URL = "http://walter.local:${toString port}";
      ENABLE_PERSISTENT_CONFIG = "false";
      HF_HUB_OFFLINE = "1";

      # Accounts
      WEBUI_AUTH = "true";
      WEBUI_ADMIN_NAME = "Kourosh";
      WEBUI_ADMIN_EMAIL = "kourosh@walter.local";
      ENABLE_SIGNUP = "false";
      BYPASS_MODEL_ACCESS_CONTROL = "true"; # Let every user use every model from llama-swap

      # Chat
      ENABLE_OLLAMA_API = "false";
      OPENAI_API_BASE_URL = "${gateway}/v1";
      DEFAULT_MODELS = "walter-coder";

      # Images
      ENABLE_IMAGE_GENERATION = "true";
      IMAGE_GENERATION_ENGINE = "comfyui";
      COMFYUI_BASE_URL = "${gateway}/upstream/comfyui_webui";
      COMFYUI_WORKFLOW = builtins.readFile ./workflows/sdxl-turbo-api.json;
      COMFYUI_WORKFLOW_NODES = builtins.toJSON [
        { type = "model"; node_ids = [ "4" ]; key = "ckpt_name"; }
        { type = "prompt"; node_ids = [ "6" ]; key = "text"; }
        { type = "width"; node_ids = [ "5" ]; key = "width"; }
        { type = "height"; node_ids = [ "5" ]; key = "height"; }
        { type = "steps"; node_ids = [ "3" ]; key = "steps"; }
        { type = "seed"; node_ids = [ "3" ]; key = "seed"; }
      ];
      IMAGE_GENERATION_MODEL = "sd_xl_turbo_1.0_fp16.safetensors";
      IMAGE_SIZE = "512x512";
      IMAGE_STEPS = "4";

      # Local chat and images do not need embeddings or transcription.
      RAG_EMBEDDING_MODEL = "";
      BYPASS_EMBEDDING_AND_RETRIEVAL = "true";
      RAG_EMBEDDING_MODEL_AUTO_UPDATE = "false";
      WHISPER_MODEL_AUTO_UPDATE = "false";
    };
  };

  systemd.services.open-webui = {
    requires = [ "walter-ai-credentials.service" ];
    after = [ "walter-ai-credentials.service" "llama-swap.service" ];
  };
}
