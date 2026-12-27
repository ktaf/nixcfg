{ config, ... }:

let
  gateway = "http://127.0.0.1:${toString config.services.llama-swap.port}";
in
{
  # Open WebUI needs both packages, and their builds fail in nixos-unstable. FastAPI 0.162
  # emits its own spans, and the SQLAlchemy package refuses SQLAlchemy 2.1.
  # Remove this overlay when nixos-unstable has both fixes from nixpkgs master
  # (https://github.com/NixOS/nixpkgs/issues/607338).
  nixpkgs.overlays = [
    (_: prev: {
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (_: python: {
          opentelemetry-instrumentation-fastapi =
            python.opentelemetry-instrumentation-fastapi.overridePythonAttrs {
              disabledTestPaths = map
                (test: "instrumentation/opentelemetry-instrumentation-fastapi/tests/test_fastapi_instrumentation.py::${test}")
                [
                  "TestFastAPIManualInstrumentation::test_sub_app_fastapi_call"
                  "TestFastAPIManualInstrumentation::test_uninstrument_app"
                  "TestFastAPIManualInstrumentation::test_uninstrument_app_after_instrument"
                  "TestFastAPIFallback::test_no_instrumentation"
                  "TestFastAPIHostHeaderURL::test_sub_app_fastapi_call"
                  "TestFastAPIHostHeaderURLNewSemconv::test_sub_app_fastapi_call"
                  "TestFastAPIHostHeaderURLBothSemconv::test_sub_app_fastapi_call"
                ];
            };
          opentelemetry-instrumentation-sqlalchemy =
            python.opentelemetry-instrumentation-sqlalchemy.overridePythonAttrs {
              postPatch = ''
                sed -i -E 's/sqlalchemy >= 1\.0\.0, < [0-9.]+/sqlalchemy >= 1.0.0/' src/opentelemetry/instrumentation/sqlalchemy/package.py
              '';
              pythonRelaxDeps = [ "sqlalchemy" ];
            };
        })
      ];
    })
  ];

  services.open-webui = {
    enable = true;
    host = "0.0.0.0";
    port = 8080;
    environmentFile = "/var/lib/walter-ai/environment";
    environment = {
      WEBUI_URL = "http://walter.local:${toString config.services.open-webui.port}";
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
    serviceConfig.Restart = "on-failure";
  };
}
