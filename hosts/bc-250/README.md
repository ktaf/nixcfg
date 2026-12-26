# BC-250

NixOS implementation of a SteamOS‑like setup for the **ASRock AMD‑BC‑250** — tuned to boot fast, stay lean, and drop you straight into gaming mode.

This repo focuses on *control, reproducibility, and performance* rather than mimicking SteamOS bit‑for‑bit.

## Highlights

* SteamOS‑style console experience built on **pure NixOS**
* Boots directly into Steam / Gamescope
* Minimal background services, low idle overhead
* SMU GPU governor packaged in nixpkgs and configured through NixOS
* Jovian has been tested and works, but is noticeably heavier and laggier on this hardware

## GPU Governor

This host uses the stock `cyan-skillfish-governor-smu` package from nixpkgs.

* Upstream: [filippor/cyan-skillfish-governor](https://github.com/filippor/cyan-skillfish-governor)
* [configuration.nix](configuration.nix) installs the package.
* [tuning.nix](tuning.nix) generates `/etc/cyan-skillfish-governor-smu/config.toml` and starts the systemd service at boot.
* The voltage curve follows [v0.4.15 defaults](https://github.com/filippor/cyan-skillfish-governor/blob/v0.4.15/default-config.toml) from 500 to 1600 MHz, with an idle point at 350 MHz and 700 mV.
  The upper points are 925 mV at 1700 MHz, 940 mV at 1850 MHz and 980 mV at 2000 MHz.
* `gpu-usage.fix-freq` supplies the SMU clock to `sensors` and MangoHud. The stock reading can be wrong with eight cores enabled.
* Above 90°C GPU edge, the governor lowers the clock ceiling by 25 MHz per cycle, even below the game minimum.
  It holds the reduced ceiling until GPU edge falls below 85°C, then restores the 2000 MHz ceiling.
* `gpu-usage.temp-read = "sysfs"` reads the GPU temperature from hwmon `temp1_input` instead of keeping a DRM handle open.
  It is the same sensor. Without the DRM handle, gamescope session handovers are faster
  ([measured](https://github.com/MastaG/linux-cachyos-bc250#cyan-skillfish-governor-recommendations) at 0.09 s instead of 4.4 s).
  The governor logs `temperature read: sysfs` at startup.
* D-Bus support enables the packaged `cyan-skillfish-performance-mode` helper.
* The service includes `util-linux` in its command path for the GPU metrics bind mount.

### Clock response in games

Press Play in Steam. Each `app-steam-app<ID>-<PID>.scope` pulls in [bc250-game-clock.service](steamos.nix).
The first game requests a 1000 MHz minimum. When the last game exits, the governor returns to the 350–2000 MHz range, subject to thermal limits.
This works without per-game launch options. Opening the dashboard while a game runs keeps the game minimum.

The governor samples GPU load 65 times at 1 ms intervals and adjusts the clock every 80 ms.

| Setting | Default / before | Now | Effect |
|---|---|---|---|
| `load-target.upper` | 0.95 | 0.85 | Clock rises when the GPU is busy more than 85% of the time, leaving frame-time headroom |
| `load-target.lower` | 0.65 | 0.70 | Clock may fall when the GPU is busy less than 70% of the time |
| `timing.ramp-rates.normal` | 1 | 0.625 MHz/ms | 50 MHz per 80 ms cycle |
| `timing.down-events` | 25 | 10 | About 800 ms of sustained low load per 50 MHz drop |
| `timing.burst-samples` | 32 × 2 ms | 64 × 1 ms | A burst still requires about 64 ms of continuous GPU work |
| `timing.ramp-rates.burst` | 200 × normal | 1.25 MHz/ms | Each burst adds up to 100 MHz per 80 ms cycle |

Change the governor settings in `tuning.nix`, then rebuild:

```bash
sudo nixos-rebuild switch --flake .#bc-250
```

Check the service and logs:

```bash
systemctl --no-pager --full status cyan-skillfish-governor-smu.service
journalctl -u cyan-skillfish-governor-smu.service -b --no-pager
```

## Mesa async compute

[mesa-bc250.nix](mesa-bc250.nix) adds the package `mesa-bc250`: the nixpkgs Mesa with one local patch,
[mesa-bc250-compute-queue.patch](mesa-bc250-compute-queue.patch).
`steamos.nix` sets it as `hardware.graphics.package`. The NixOS Steam module also uses this driver.
Keep both `mesa` and `mesa-bc250` out of `environment.systemPackages` so Vulkan discovers RADV only once.
`vulkaninfo --summary` should list one AMD BC-250. Mesa's overlay and screenshot helpers remain in `/run/opengl-driver/bin`.

Upstream Mesa disables the compute queue on this GPU. The patch enables it, so games can run compute work in parallel with graphics work.
The kernel is the stock NixOS kernel.

Only the 64-bit Mesa is patched and built locally; `cache.nixos.org` has no patched build.
The 32-bit Mesa is the nixpkgs package from the cache. Only 32-bit programs load it, and the games that use async compute are 64-bit.
Shader caches are rebuilt one time after the first boot with the patched Mesa.

This patch has not been hardware-tested here. The patch authors say that it needs two kernel patches.
In Linux 7.3.8, those kernel patches change only the ROCm (KFD) paths, which games do not use.
[bc250-async-compute-bazzite](https://github.com/tri3gubki-ops/bc250-async-compute-bazzite) tested the same Mesa change on Bazzite 7.2 kernels,
which do not have those kernel patches.

The patched Mesa is the system driver, so gamescope also uses the compute queue. A compute queue fault can stop the full screen, not only a game.
If that occurs, boot the previous generation. Then remove the `package` line in `steamos.nix` and rebuild.

A Mesa update that conflicts with the patch stops the build. Remove the overlay when upstream Mesa enables the compute queue.

## 40-CU runtime unlock

The `bc250-cu-live-manager` package uses [WinnieLV's UMR workflow](https://github.com/WinnieLV/bc250-cu-live-manager)
to clear the harvest mask and enable all WGP dispatch registers. It uses the stock NixOS kernel and requires no kernel recompilation.
The source is pinned to a commit and hash in [the package](../../pkgs/bc250-cu-live-manager.nix).

Normal boot applies the unlock before user sessions and the GPU governor start, without boot-menu interaction.
Build the configuration, then reboot:

```bash
sudo nixos-rebuild boot --flake .#bc-250
sudo reboot
```

The `24cu` boot specialisation disables the unlock service and restores the stock layout after reboot.
For headless recovery, select its installed entry ID with `sudo bootctl set-oneshot ENTRY-ID` before rebooting.
Use `bootctl list --no-pager` to find the entry marked `NixOS (24cu)` for the intended generation.

Inspect the routing and test the command plan without changing it:

```bash
sudo bc250-cu-live-manager status
sudo bc250-cu-live-manager --dry-run enable all
```

For a manual runtime trial from a `24cu` boot, run `sudo bc250-cu-live-manager enable all` and review the tool's prompts.
This applies the registers immediately and does not save a boot service.

After rebooting into the normal entry:

```bash
systemctl status bc250-40cu-unlock.service --no-pager
sudo bc250-cu-live-manager status
```

This updates live hardware dispatch. The driver's cached CU count and Vulkan reports may still show 24 CUs.
A readback of the routing masks alone does not prove performance gains or CU correctness; compare the same workload before and after.
GPU resets may clear the live register settings. The boot service does not watch for resets.

With 40 CUs, a 2000 MHz ceiling and governor throttling disabled, GPU edge reached 111°C in the Gears pause menu.
The [original project's results](https://github.com/duggasco/bc250-40cu-unlock) also show increased power and temperature with 40 CUs.
Both boot profiles use the same GPU limits and the `performance` CPU governor.

Build just the tool with `nix build .#bc250-cu-live-manager`.
Do not use its imperative `install-service` command on NixOS; [cu-unlock.nix](cu-unlock.nix) manages the boot service.

### Patched-driver alternative

[duggasco's patch](https://github.com/duggasco/bc250-40cu-unlock) applies during driver enumeration, so the driver can also report all 40 CUs.
It requires rebuilding `amdgpu` for each kernel ABI, but does not require rebuilding the rest of the kernel.
The original installer writes to `/lib/modules` and is not suitable for the Nix store.

A full custom kernel can also be exposed as a flake package and selected with `linuxPackagesFor`.
Neither a custom kernel nor a module package is automatically published to `cache.nixos.org`.
For prebuilt updates, a builder or CI must build each pinned revision and publish its closure to a configured Nix binary cache.
Clients then download matching cached outputs during rebuilds. Cache misses still require a build somewhere.

## ACPI tables

The P3.00 firmware has two CPU power-management bugs. [tuning.nix](tuning.nix) fixes both with initrd ACPI table overrides
from [ktaf/bc250-acpi-fix](https://github.com/ktaf/bc250-acpi-fix), a fork of the community repo. Both tables are compiled from source with `iasl` at a pinned commit.

* **No P-states.** The firmware ships no usable `_PSS`. `SSDT-PST` adds 8 P-states for `acpi-cpufreq`.
* **No deep C-states.** The firmware "AMD CPU" SSDT puts `_CST` on `\_PR.C000..C00B`, but the DSDT names the CPUs `\_PR.P000..P00B`.
  The table fails to load with 12 `AE_NOT_FOUND` errors, so cores never enter CC6.
  `SSDT-CST` is the same table with the scopes renamed and the OEM revision raised to 2, so the kernel replaces the firmware table.
  The fork's README explains why the upstream `SSDT-CST` was replaced.

To update, push to the fork, then change `rev` and `hash` in [tuning.nix](tuning.nix).

After the fix, idle Steam UI dropped from 36–62 W / 69–71 °C to 32–37 W / 60 °C Tctl (24-CU boot, one sample each, not a controlled test).
Single-core boost reached about 3.5 GHz with the performance governor.
With 40 CUs, the SMU governor, vkmark `effect2d` and 40% load on all 12 threads, CC6 on and off measured the same:
about 140 W PPT and the same vkmark score. Both runs reached 95 °C Tctl within 50 seconds.

Check the running system:

```bash
sudo dmesg | grep -E "Table Upgrade|AE_NOT_FOUND"   # expect "override [SSDT- AMD- AMD CPU]", no AE_NOT_FOUND
cat /sys/devices/system/cpu/cpuidle/current_driver  # acpi_idle
grep . /sys/devices/system/cpu/cpu0/cpuidle/state*/{name,desc,usage}  # C2 = ACPI IOPORT 0x414 (CC6)
```

If CC6 causes instability, add `processor.max_cstate=1` to `boot.kernelParams` to keep C1 only.

## Storage and memory

* Root uses Btrfs with `compress=zstd:3`, `noatime`, and SSD options. `/boot` uses FAT without compression.
* Zswap caches compressed pages in RAM and uses the 16 GiB NVMe swap file at `/swapfile` for backing storage.
* The zswap shrinker can write cold pages to disk under memory pressure. `vm.swappiness` is 100.
* `vm.watermark_scale_factor = 200` starts background reclaim earlier to leave more free memory for bursts of GPU allocations.
* SSD TRIM runs weekly. Automatic Btrfs scrubbing is not enabled.

Check the running system:

```bash
findmnt -no FSTYPE,OPTIONS /
cat /sys/module/zswap/parameters/{enabled,compressor,max_pool_percent,shrinker_enabled}
grep -E '^(Zswap|Zswapped|SwapFree):' /proc/meminfo
swapon --show
free -h
sysctl vm.swappiness vm.page-cluster vm.watermark_boost_factor vm.watermark_scale_factor
systemctl status fstrim.timer --no-pager
```

`Zswap` shows RAM used by the compressed pool. `Zswapped` shows the original size of those pages.

## Removing a previous Decky installation

Decky is no longer configured. Rebuild to remove its service, then disable CEF Remote Debugging in Steam's Developer settings.
Remove the marker created by the previous configuration as the Steam user, then restart the Steam session:

```bash
rm -f "${XDG_DATA_HOME:-$HOME/.local/share}/Steam/.cef-enable-remote-debugging"
systemctl --user restart steam-gamescope.service
```

Saved plugins and settings in `/var/lib/decky-loader` are retained.

## Sleep

ACPI suspend on this board does not resume; the board needs a power cycle.
[tuning.nix](tuning.nix) sets `AllowSuspend`, `AllowHibernation`, `AllowHybridSleep` and `AllowSuspendThenHibernate` to `no`,
so logind refuses sleep from Steam's Sleep button, the power key or idle instead of hanging the board.

```bash
systemctl suspend   # expect an error: Sleep verb "suspend" is not supported
```

## Notes

* **BIOS of choice:** P3 Modded version
* Kernel parameters and firmware choices matter on this device — keep it lean
* This setup assumes you want performance *only when gaming*, not permanently maxed clocks

## Reference

Excellent low‑level documentation for the BC‑250 lives here:

[https://elektricm.github.io/amd-bc250-docs](https://elektricm.github.io/amd-bc250-docs)

---

If you’re treating the BC‑250 like a tiny console rather than a desktop PC, this repo is opinionated in your favor.
