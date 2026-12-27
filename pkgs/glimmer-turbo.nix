{ lib, fetchFromGitHub, llama-cpp }:

let
  glimmerTurbo = fetchFromGitHub {
    owner = "NevermindNilas";
    repo = "glimmer-turbo";
    rev = "109555b1c7768ebc97f8bb292c87b97141e7e820";
    hash = "sha256-PiDQYQIUUkOInGmDnBAH+nT2FUV+2rsx/TcE8t7ZzFg=";
  };
in
(llama-cpp.override { cudaSupport = true; }).overrideAttrs (old: {
  pname = "glimmer-turbo";
  version = "1.2.0-unstable-2026-12-26";

  # The patches apply only to the llama.cpp commit in glimmer-turbo's versions.env.
  src = fetchFromGitHub {
    owner = "ggml-org";
    repo = "llama.cpp";
    rev = "e922afc6eaafefa3aafe1ef5a806643171b46841";
    hash = "sha256-Anq+MY38LK85m4GODvBt9totUoLRrk6p5OsDhXQ0aMM=";
  };

  patches = map (name: "${glimmerTurbo}/patches/glimmer-${name}.patch") [
    "turbo"
    "w8-attn"
    "mask-free-attn"
    "chat-cache"
    "multi-slot"
    "prompt-bits"
  ];

  cmakeFlags = old.cmakeFlags ++ [ (lib.cmakeFeature "CMAKE_CUDA_ARCHITECTURES" "86") ]; # RTX 3090
  doCheck = false; # The added tests need a GPU.
})
