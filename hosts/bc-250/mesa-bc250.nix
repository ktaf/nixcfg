# Adds mesa-bc250 next to mesa, so that no other package is rebuilt.
final: prev: {
  mesa-bc250 = prev.mesa.overrideAttrs (old: {
    patches = old.patches ++ [ ./mesa-bc250-compute-queue.patch ];
  });
}
