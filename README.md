# Redmi Note 14 4G / HyperOS 4 temp root + advanced texture & stack

Temporary root for the locked Redmi Note 14 4G (`tanzanite`, MT6789) on HyperOS
4, then persistence of Xiaomi Soft Glass / advanced texture and recent-stack
props. No bootloader unlock, flashing, or wipe is used.

## Tested target

- Device: Redmi Note 14 4G, global, `tanzanite` / `tanzanite_global`, MT6789
- Build: `OS4.0.1.0.XOGMIXM`, Android 17, SPL 2026-12-01
- Kernel: `6.12.69-android16-6-g0a1dc0413ec7-ab16271006-4k`
- Bootloader: locked, verified boot green, `ro.debuggable=0`
- Root manager: KernelSU (stock), package `me.weishu.kernelsu`
- Exploit: CVE-2026-98260, PuddingRoot-derived `fake` chain

The exploit grants temporary root only. After reboot, root is gone; the props
set by `apply_props.sh` persist.

## Screenshots

<table>
  <tr>
    <td><img src="screenshots/control-center.png" width="300" alt="HyperOS 4 control center"><br>Control center after the verified run</td>
    <td><img src="screenshots/advanced-textures-settings.png" width="300" alt="Advanced textures settings"><br>Display &amp; brightness with Advanced textures on</td>
    <td><img src="screenshots/visual-style-inside.png" width="300" alt="Visual style inside"><br>Visual style with Soft glass selected</td>
  </tr>
</table>

## What was wrong and what was fixed

The stock PuddingRoot `fake` chain runs three writes in order:

1. `fake_cred` - overwrite `task_struct.cred`
2. `selinux` - zero the `selinux_state` enforcing byte
3. `fake_uid` - zero the dirtied `cred->uid`/`gid`

Each write uses `run_plant()`, which stops the spray threads but leaves their
socket pools open. `ensure_pool()` and `ensure_o2_pool()` returned early when
the global pool count was already non-zero, so later stages kept writing into
full socket buffers. The result was a missed reclaim: `fake_cred` succeeded,
then `selinux` missed (`free_seen=1 hit=0 after ~3s`) and the process parked.

This patch:

- Adds `stash_pools()` to preserve each successful plant's pools/FDs.
- Calls `stash_pools()` + `ensure_pool()` at the start of every `run_plant()`.
- Extends `release_spray()` to close every preserved pool after KernelSU loads.
- Widens spray windows: `WAIT_FREE_MS=4000`, `WAIT_HIT_MS=5000`,
  `SPRAY_MAX_ROUNDS=10`.

`libtimer-patched.so` in this repo is the tested static aarch64 payload built
from `src/timer.c` with `src/devices/pudding-global/offsets.h`.

## Offset verification

The Xiaomi 17 / Note 14 4G `pudding-global` profile was verified from the OS4
boot image, not guessed:

- Kernel section SHA256: `9b1bbf382a5600cdacf6694488cc05301c54bfb8005bf27f12f8e6cac81e482d`
- `do_timer_create` BL return: `0xffffffc08035477c`, low21 `0x15477c`
- `copy_process` BL return: `0xffffffc0800f42d8`, low21 `0xf42d8`
- Decompressed call sites: `0x354778` = `97f7b405` BL, `0xf42d4` = `9401342d` BL
- BTF: `task_struct=0x1440`, `cred@0x900`, `cred=0xb8`, `uid@0x8`,
  `security@0x80`, `it@0x78`
- `TASK_ALLOC_BYTES=0x1840` confirmed at runtime

The PuddingRoot Boot Image Checker reports `call site mismatch` on this build
because it does not support LZ4-compressed kernels. Direct verification above
is authoritative.

## Build

On Debian/Kali with `clang`, `lld`, `musl-dev`, `musl-dev:arm64`, and
`gcc-aarch64-linux-gnu`:

```sh
sudo apt install clang lld musl-dev musl-dev:arm64 gcc-aarch64-linux-gnu
./build.sh
```

`build.sh` creates a small sysroot from `/usr/include/aarch64-linux-musl` and
`/usr/lib/aarch64-linux-musl`, then borrows `crtbeginT.o`/`libgcc.a` from the
gcc-cross directory. Override with `MUSL_SYSROOT` and `GCC_LIB_DIR` if needed.

## Run

Use one exploit run per cold boot. Reboot before retrying after a failed or
parked run.

```sh
adb push libtimer-patched.so /data/local/tmp/a/ptimer
adb shell chmod 755 /data/local/tmp/a/ptimer
adb shell 'export KSU_PKG=me.weishu.kernelsu; cd /data/local/tmp; /data/local/tmp/a/ptimer fake -d'
adb shell 'cat /data/local/tmp/timer.log'
```

A successful log reaches:

```text
[+] stage fake_cred ... hit=1
[+] stage selinux ... hit=1
[+] stage fake_uid ... hit=1
[+] cred writes landed, waking child
[child] woke uid=0 euid=0
[+] child report uid=0 euid=0 setuid(0)=0 errno=0 resuid=0/0/0
```

Verify root:

```sh
adb shell su -c id
adb shell su -c 'grep "^kernelsu " /proc/modules'
```

Expected: `uid=0(root) ... context=u:r:ksu:s0` and a live `kernelsu` module.

## Apply props

Run as root while the temporary root is still alive:

```sh
adb push apply_props.sh /data/local/tmp/apply_props.sh
adb shell chmod 755 /data/local/tmp/apply_props.sh
adb shell su -c sh /data/local/tmp/apply_props.sh
```

`apply_props.sh` uses KernelSU's `resetprop -p` because the standard `setprop`
is denied for the relevant `persist.sys.*` keys. It sets:

- `persist.sys.background_blur_supported=true`
- `persist.sys.background_blur_status_default=true`
- `persist.sys.advanced_visual_release=4`
- `persist.sys.bionic_material_supported=true`
- `persist.sys.computility.cpulevel=6`
- `persist.sys.computility.gpulevel=6`
- `secure background_blur_enable=1`
- `global task_stack_view_layout_style=3`

It also saves all current props to `/sdcard/prop_backup_full.txt` and
force-stops the launcher.

Then reboot:

```sh
adb reboot
```

After reboot, root is gone but the props persist:

```sh
adb shell getprop persist.sys.background_blur_supported
adb shell getprop persist.sys.computility.cpulevel
adb shell settings get global task_stack_view_layout_style
```

On this build, `persist.sys.advanced_visual_release` is normalized from `4` to
`6` after reboot; that is expected.

## Rollback

With temporary root active again:

```sh
adb shell su -c /data/adb/ksu/bin/resetprop -p -d persist.sys.background_blur_supported
adb shell su -c /data/adb/ksu/bin/resetprop -p -d persist.sys.background_blur_status_default
adb shell su -c /data/adb/ksu/bin/resetprop -p -d persist.sys.advanced_visual_release
adb shell su -c /data/adb/ksu/bin/resetprop -p -d persist.sys.bionic_material_supported
adb shell su -c /data/adb/ksu/bin/resetprop -p persist.sys.computility.cpulevel 2
adb shell su -c /data/adb/ksu/bin/resetprop -p persist.sys.computility.gpulevel 2
adb shell settings delete secure background_blur_enable
adb shell settings put global task_stack_view_layout_style 1
adb reboot
```

## Notes / limitations

- Shark-en 2.6.1 was attempted three times on this build and never got root;
  its last run failed at fake-cred with `burst hit=0 after 3249ms`. Do not
  retry it without a new explicit decision.
- The G5 low-end blur gate may need a separate
  `resetprop ro.config.low_ram.middle.threshold_gb` change. That was not part of
  the verified success path.
- No bootloader unlock, flashing, or data wipe is needed at any point.
- See `ATTRIBUTION.md` for upstream exploit credits and licensing.
