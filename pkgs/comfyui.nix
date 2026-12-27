{ comfyui, python3, fetchFromGitHub, fetchPypi, extraPackages ? (_: [ ]) }:

let
  # The PyTorch binaries add a CUDA suffix to their version, for example 2.15.0+cu132.
  skipVersionCheck = package: package.overridePythonAttrs { dontCheckPythonMetadata = true; };

  # Ideogram 4.6 needs ComfyUI 0.48 and its matching frontend and nodes.
  python = python3.override {
    packageOverrides = _final: prev: {
      torch = skipVersionCheck prev.torch-bin;
      torchvision = skipVersionCheck prev.torchvision-bin;
      torchaudio = skipVersionCheck prev.torchaudio-bin;
      comfyui-frontend-package = prev.comfyui-frontend-package.overridePythonAttrs rec {
        version = "1.61.13";
        src = fetchPypi {
          pname = "comfyui_frontend_package";
          inherit version;
          hash = "sha256-5tvBu0gMq6YRAgXpACago03Dal8WS2PeeqOJTb6uwyE=";
        };
        env.COMFYUI_FRONTEND_VERSION = version;
      };
      comfy-aimdo = prev.comfy-aimdo.overridePythonAttrs rec {
        version = "0.6.2";
        src = fetchFromGitHub {
          owner = "Comfy-Org";
          repo = "comfy-aimdo";
          tag = "v${version}";
          hash = "sha256-Kf8dPra8N7TxTdZpwgcvEVWOnjFIFMJ3Ol2pusH3PZM=";
        };
      };
      comfy-kitchen = prev.comfy-kitchen.overridePythonAttrs rec {
        version = "0.2.43";
        src = fetchFromGitHub {
          owner = "Comfy-Org";
          repo = "comfy-kitchen";
          tag = "v${version}";
          fetchSubmodules = true;
          hash = "sha256-sh4JxtnsqOhFd98cBQAXvhCuqLhBdBKQxoZOwm3NheY=";
        };
      };
    };
  };
in
(comfyui.override { python3 = python; inherit extraPackages; }).overrideAttrs (final: old: {
  version = "0.48.2";
  src = fetchFromGitHub {
    owner = "Comfy-Org";
    repo = "ComfyUI";
    tag = "v${final.version}";
    hash = "sha256-qImwjEzWFpbDwUCLMpGIa4TbQ/pZOPFgf7/zPN3KWZs=";
  };
  # Keep the templates and documentation from nixpkgs.
  postPatch = (old.postPatch or "") + ''
    substituteInPlace requirements.txt \
      --replace-fail "comfyui-workflow-templates==0.11.132" "comfyui-workflow-templates" \
      --replace-fail "comfyui-embedded-docs==0.5.19" "comfyui-embedded-docs"
  '';
})
