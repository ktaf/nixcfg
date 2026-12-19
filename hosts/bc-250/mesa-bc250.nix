# Adds mesa-bc250 next to mesa, so that no other package is rebuilt.
final: prev: {
  mesa-bc250 = (prev.mesa.override {
    galliumDrivers = [ "radeonsi" "llvmpipe" "zink" ];
    vulkanDrivers = [ "amd" "swrast" ];
  }).overrideAttrs (old: {
    patches = old.patches ++ [ ./mesa-bc250-compute-queue.patch ];
  });
}
