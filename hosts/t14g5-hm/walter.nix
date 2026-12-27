{ config, pkgs, ... }:

let
  host = "192.168.1.173";
  baseURL = "http://${host}:8000";

  # Match hosts/walter/models.nix across OpenCode and Claude Code.
  defaultModel = "walter-coder";
  defaultContext = 262144;
  qwen4Context = 98304;
  maxOutput = 16384; # Muse Glimmer always reasons, and reasoning uses output tokens.

  textModel = context: {
    capabilities = {
      tools = true;
      input = [ "text" ];
      output = [ "text" ];
    };
    limit = {
      inherit context;
      output = maxOutput;
    };
  };
in
{
  programs.opencode = {
    enable = true;
    mutableSettings = true;
    settings = {
      model = "walter/${defaultModel}";
      providers.walter = {
        package = "@opencode/ai/providers/openai-compatible";
        settings = {
          baseURL = "${baseURL}/v1";
          apiKey = "{file:${config.xdg.configHome}/walter/api-key}";
        };
        models = {
          ${defaultModel} = textModel defaultContext;
          qwen4-35b-a3b-uncensored = textModel qwen4Context;
          qwen4-35b-a3b = textModel qwen4Context;
          qwen4-35b-a3b-strata = textModel 131072;
        };
      };
      compaction = {
        auto = true;
        buffer = "25%";
        keep.tokens = 4096;
      };
    };
  };

  home.packages = [
    (pkgs.writeShellApplication {
      name = "walter-connect";
      runtimeInputs = [ pkgs.openssh pkgs.coreutils ];
      text = ''
        host="''${1:-${host}}"
        credentials="''${XDG_CONFIG_HOME:-$HOME/.config}/walter"
        response=$(ssh -o IPQoS=none -o ConnectTimeout=10 "kourosh@$host" \
          'cat /var/lib/walter-ai/api-key /var/lib/walter-ai/admin-password')
        mapfile -t values <<< "$response"
        if [[ ''${#values[@]} != 2 || -z ''${values[0]} || -z ''${values[1]} ]]; then
          echo "Expected an API key and admin password from Walter." >&2
          exit 1
        fi

        umask 077
        mkdir -p "$credentials"
        printf '%s\n' "''${values[0]}" > "$credentials/api-key"
        printf '%s\n' "''${values[1]}" > "$credentials/admin-password"
        printf 'Credentials saved in %s\n' "$credentials"
        printf 'Chat: http://%s:8080\nImages: http://%s:8000/comfyui/\n' "$host" "$host"
      '';
    })
    (pkgs.writeShellApplication {
      name = "opencode-walter";
      runtimeInputs = [ pkgs.opencode ];
      text = ''
        export OPENCODE_CONFIG=${config.xdg.configHome}/opencode/home-manager.json
        exec opencode "$@"
      '';
    })
    (pkgs.writeShellApplication {
      name = "claude-walter";
      runtimeInputs = [ pkgs.claude-code pkgs.coreutils ];
      text = ''
        export ANTHROPIC_BASE_URL=${baseURL}
        ANTHROPIC_AUTH_TOKEN="$(cat "''${XDG_CONFIG_HOME:-$HOME/.config}/walter/api-key")"
        export ANTHROPIC_AUTH_TOKEN
        export ANTHROPIC_MODEL=${defaultModel}
        export ANTHROPIC_CUSTOM_MODEL_OPTION=$ANTHROPIC_MODEL
        export ANTHROPIC_DEFAULT_SONNET_MODEL=$ANTHROPIC_MODEL
        export ANTHROPIC_DEFAULT_OPUS_MODEL=$ANTHROPIC_MODEL
        export ANTHROPIC_DEFAULT_HAIKU_MODEL=$ANTHROPIC_MODEL
        export CLAUDE_CODE_MAX_OUTPUT_TOKENS=${toString maxOutput}
        export CLAUDE_CODE_MAX_CONTEXT_TOKENS=${toString defaultContext}
        export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
        exec claude "$@"
      '';
    })
  ];

  xdg.desktopEntries = {
    walter-chat = {
      name = "Walter Chat";
      exec = "xdg-open http://${host}:8080";
      icon = "internet-web-browser";
      terminal = false;
      categories = [ "Network" ];
    };
    walter-images = {
      name = "Walter Images";
      exec = "xdg-open ${baseURL}/comfyui/";
      icon = "applications-graphics";
      terminal = false;
      categories = [ "Graphics" ];
    };
  };
}
