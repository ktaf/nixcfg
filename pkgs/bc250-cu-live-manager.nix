{ lib
, stdenvNoCC
, fetchFromGitHub
, makeWrapper
, bash
, coreutils
, gawk
, gnugrep
, gnused
, libdrm
, pciutils
, python3
, systemd
, umr
}:

stdenvNoCC.mkDerivation {
  pname = "bc250-cu-live-manager";
  version = "unstable-2026-07-30";

  src = fetchFromGitHub {
    owner = "WinnieLV";
    repo = "bc250-cu-live-manager";
    rev = "a929085d791f126ce76a60eb609610820fb08066";
    hash = "sha256-c1+xjMI29vyxIUXsAH9I7aeQ06g/1ZcRzXjlJtru8Fc=";
  };

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall
    install -Dm755 bc250-cu-live-manager.sh "$out/bin/bc250-cu-live-manager"
    patchShebangs "$out/bin/bc250-cu-live-manager"
    # Abort cpu-unlock if the governor cannot stop or the SMU mailbox stays busy.
    substituteInPlace "$out/bin/bc250-cu-live-manager" \
      --replace-fail 'systemctl stop "$GOVERNOR_SERVICE"' 'systemctl stop "$GOVERNOR_SERVICE" || return 1' \
      --replace-fail '[ "$SECONDS" -lt "$deadline" ] || break' '[ "$SECONDS" -lt "$deadline" ] || return 2' \
      --replace-fail '/usr/bin/bash' '${lib.getExe bash}'
    wrapProgram "$out/bin/bc250-cu-live-manager" \
      --set-default UMR ${lib.getExe' umr "umr"} \
      --prefix PATH : ${lib.makeBinPath [
        bash coreutils gawk gnugrep gnused pciutils python3 systemd umr
      ]} \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ libdrm ]}
    runHook postInstall
  '';

  meta = {
    description = "BC-250 runtime CU/WGP dispatch control through UMR";
    homepage = "https://github.com/WinnieLV/bc250-cu-live-manager";
    platforms = [ "x86_64-linux" ];
    mainProgram = "bc250-cu-live-manager";
  };
}
