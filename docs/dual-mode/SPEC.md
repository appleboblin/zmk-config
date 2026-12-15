# Corne dual-mode (dongle / standalone) — design spec

Status: **approved design**, Nov 28 2026. Companion: `PLAN.md` (phased tasks).
Repo: `appleboblin/zmk-config`. Hardware: Corne (choc, Typeractive), nice!nano v2 ×2, nice!view ×2.

## In short (status Nov 28, 2026)

- **What it does:** the left half switches between standalone (Bluetooth/USB to the computer) and dongle mode (a spare nice!nano runs the keymap over USB) with one key, `&dual_mode`. Working and tested on the owner's keyboard.
- **How:** the left half's flash holds two ZMK firmwares plus a 476-byte boot stub that picks one at power-on from a saved mode, after checking the chosen firmware's CRC. The packer (`scripts/pack_left.py`) builds the two left-half UF2 files, locally and in CI.
- **Requirements found while testing:** the left nice!nano needs UF2 bootloader ≥ 0.7.0 (§6.1); custom behavior node names must be ≤ 8 characters (§5.5).
- **Extras:** the left screen shows a dongle icon and the current layer in dongle mode (§5.10); the dongle lets go of both halves for 15 s after `&dual_mode`, so the right half follows the left into standalone (§5.7).
- **In progress:** a second dongle, a XIAO with a colour screen (`term_screen`, `docs/term-screen/`). The XIAO works as a dongle (PLAN Checkpoint 4b, Dec 14); its screen is still to come (§5.11, `SECOND-DONGLE.md`).
- **For everyday use**, read the README's "Dongle and standalone modes" section. The rest of this file is the detailed design.
- **Moved Nov 30:** the dual-mode code and its general design now live in the `zmk-dual-mode` module (`docs/SPEC.md`, `docs/PLAN.md` there). This file keeps what is specific to the Corne: hardware, sizes, pairing with two dongles, the nice!view, the XIAO screen dongle, build targets.

## 1. Goal

One Corne firmware set that runs in two modes, switched **without reflashing**:

| Mode | Central (runs keymap) | Peripherals | Host link |
| --- | --- | --- | --- |
| Dongle (desk) | Dongle (spare nice!nano, or the XIAO screen dongle) | Corne L, Corne R | USB only |
| Standalone (grab-and-go) | Corne L | Corne R | BLE, profiles 0–4 |

Only the left half changes role. The right half is always a peripheral.

## 2. Locked decisions

| ID | Decision |
| --- | --- |
| D1a | Endgame trackball stays separate: stock efogtech firmware + its own ESB dongle / BT. Not part of this repo. |
| D2a | Mode switch = `&dual_mode` key on the SYS layer: persist flag, reboot. |
| D3 | Left-half dual-role = **Option A**: two stock ZMK images + boot stub (sizes verified, §6). Option B is fallback only. |
| D4 | Two interchangeable dongles: XIAO nRF52840 + Waveshare 1.69" with `term_screen` (desk; design in `docs/term-screen/SPEC.md`), and the spare nice!nano with no display (grab-and-go). Updated Nov 30; was "final dongle = Prospector" (§5.11). |
| D5 | Dongle output is USB only. No host BT profiles paired on the dongle. |
| D6 | Power-on override key forces **standalone**. Key position is set at build time in `config/corne.keymap`. |
| D7 | `&bt` keys in dongle mode act on the dongle's unused profiles — accepted, no mode-aware keys. |

## 3. Non-goals

- Trackball integration (deferred; see §10).
- Runtime-configurable override key, ZMK Studio, mode-aware `&bt` keys.
- Automatic dongle detection.
- Forking ZMK. No patches to `zmk/` or `zephyr/`.

## 4. Pinned environment

| Item | Value |
| --- | --- |
| ZMK | `zmkfirmware/zmk` `main` @ `4de3133` (2026-11-14) |
| Zephyr | `zmkfirmware/zephyr` `v4.1.0+zmk-fixes` |
| SDK | Zephyr SDK 0.16.9, `arm-zephyr-eabi` (matches flake `sdk-0_16`) |
| Existing modules | `urob/zmk-helpers`, `urob/zmk-auto-layer`, `appleboblin/nice-view-art` (all `main`) |
| Dongle screen | `appleboblin/zmk-term-screen` (fork of `janpfischer/zmk-dongle-screen` `upgrade-4.1`), pinned in term PLAN 0.3/6.1. Replaces the earlier Prospector module plan (Nov 30) |
| Multi-central bonding | `kristijanribaric/zmk-multi-dongle` @ `2795890` (2026-11-24); builds on ZMK `4de3133`, transport priority 0 < stock 1 (verified Nov 28). Fetched from the unchanged fork `appleboblin/zmk-multi-dongle`: upstream is new (one commit, 2026-11-24) and might not stay available. Sync the fork and move the SHA to take upstream changes |
| Build | `nix develop` + `just build <target>` (repo Justfile) |

## 5. Architecture

### 5.1 Components

| # | Component | Location | Runs on | Type |
| --- | --- | --- | --- | --- |
| C1 | Dongle shield `dual_mode_dongle` (was `corne_dongle` until PLAN 6.4) | zmk-dual-mode `boards/shields/dual_mode_dongle/`; the Corne layouts in `config/dual_mode_dongle.overlay` | dongle (nice!nano; XIAO screen dongle, §5.11) | DTS/Kconfig |
| C2 | Flash layout of the switching part (standalone, dongle-mode images) | zmk-dual-mode `boards/shields/dual_mode/`: shields `dual_mode_standalone`, `dual_mode_peripheral`, one layout per board in `boards/` (PLAN 6.5; was `corne_left_dual_{central,peripheral}`) | left | DTS |
| C3 | Boot stub | zmk-dual-mode `stub/` | left | bare-metal C, own build |
| C4 | `dual-mode` code: mode store, `&dual_mode` behavior, power-on override | `config/dual-mode/` (built through the `config/` Zephyr module, §5.9) | left (both images), dongle, right | C + DTS bindings |
| C5 | Image packer (stub + central + peripheral → one UF2) | zmk-dual-mode `scripts/pack.py` (was `scripts/pack_left.py`) + Justfile recipe | host | Python |
| C6 | Right-half multi-central bonding | `west.yml` + `corne_right.conf` | right | config |

### 5.2 Left-half flash layout (nRF52840, 4 KiB pages)

Moved to zmk-dual-mode `docs/SPEC.md` §3. Since its PLAN 6.11 (Dec 1) one layout serves every board: stub from `0x26000` (the nice!nano's app start), mode `0x28000`, central image `0x29000` (396 KiB), peripheral image `0x8C000` (352 KiB), settings `0xE4000` and `0xEC000`. Until then the nice!nano layout was 4 KiB lower (central image `0x28000`, 400 KiB); moving needed one flash of `corne_left_dual_init.uf2` and a settings reset of the right half and the dongle, done and tested by the owner Dec 1. Headroom on Dec 1: central 386,900 B of 405,504 B, peripheral 336,068 B of 360,448 B.

### 5.3 Boot stub (C3)

Moved to zmk-dual-mode `docs/SPEC.md` §4. The Corne's stub is 544 B since module 6.12 (476 B before).

### 5.4 Mode record

Moved to zmk-dual-mode `docs/SPEC.md` §5. Module PLAN 6.12 (Dec 1, module #14, pinned at `5b1efe8`) turns the 4 KiB mode page into a log of 512 eight-byte records, so the page is erased once per 512 switches instead of on every switch (about 5 million switches instead of 10,000); the left half takes it with the normal update file, no init flash. Its `scripts/dump_mode.py` reads the page back from the bootloader's `CURRENT.UF2` to check this on hardware (module README, "Checking the saved mode"). zmk-config packs with `--name corne_left_dual`, so the files are `corne_left_dual.uf2` (update) and `corne_left_dual_init.uf2` (first install / reset). Never flash `settings_reset` to the left half: it overwrites the stub and clears only one settings partition; use `corne_left_dual_init.uf2`.

### 5.5 `dual-mode` module (C4)

Moved to zmk-dual-mode `docs/SPEC.md` §6. On the Corne:

- All five images compile `corne.keymap` with `CONFIG_ZMK_DUAL_MODE=y` (`corne.conf`, and `dual_mode_dongle.conf` for the dongles).
- `&dual_mode` is on the SYS layer.
- The `dual_mode_config` node in `corne.keymap`: `override-key-position = <LT5>` (top-left key, Tab), `override-hold-ms = <500>`, `switching-positions = <CORNE_LEFT_KEYS>` (every left-half key, defined in the same file).

### 5.6 Dongle (C1)

Since PLAN 6.4 the shield is zmk-dual-mode's generic `dual_mode_dongle` (§11.2): mock kscan plus the Kconfig defaults below, sleep off and battery fetching on. The Corne layouts are in `config/dual_mode_dongle.overlay`, the keymap in `config/dual_mode_dongle.keymap`, and `config/dual_mode_dongle.conf` sets what the dongle used to get from `corne.conf`, because `corne.conf` no longer loads into it. `corne_dongle_nice_nano.conf` is gone. The generic shield is described in zmk-dual-mode `docs/SPEC.md` §7.

### 5.7 Right half (C6)

- Transmit power: both halves use the 0 dBm default since Dec 1 (zmk-config #39; was +8 dBm since `36c2489`), to spare the batteries. Both dongles keep +8 dBm in `dual_mode_dongle.conf`; they run on USB. If keys drop at the usual distance, put `CONFIG_BT_CTLR_TX_PWR_PLUS_8=y` back in `corne.conf`.
- Stock `corne_right`, plus `zmk-multi-dongle`: `CONFIG_ZMK_SPLIT_BLE_ANY_CENTRAL=y`, `CONFIG_BT_MAX_PAIRED=3`.
- Advertises undirected; first bonded central to connect wins. Race: if the dongle is powered and in range when the left half switches to standalone, the right half could stay on the dongle.
- Mitigation (Nov 28): `&dual_mode` in dongle mode passes through the dongle, which forwards it, waits 0.5 s, then disables its BLE central transport (disconnects both halves, stops scanning) for `CONFIG_ZMK_DUAL_MODE_HANDOFF_PAUSE_S` (default 15 s) through ZMK's `zmk_split_transport_central` API. The rebooted left central picks up the advertising right half; when the dongle resumes, neither half advertises for it. Not covered: the power-on override (it bypasses the dongle; meant for when the dongle is away).

### 5.8 Keymap changes

- Add `&dual_mode` on any key (owner picks; default SYS position 17).
- Add the `dual_mode_config` node and `#include` the behavior dtsi (§5.5).
- Nothing else changes for dual-mode: positions, combos, layout. (Separately, the home row mods were removed on Nov 28 because the owner never used them; keymap-drawer labels `&dual_mode` as "Dongle ⇄ BT".)

### 5.9 Repo as a Zephyr module

- `modules/` is west-managed (Zephyr HALs) and gitignored. Never put repo code there.
- The module root is `config/`, not the repo root. Locally the repo root is the west workspace, so `./zephyr/` is the Zephyr checkout (a nested git repo); git cannot track a `zephyr/module.yml` there (tested Nov 28).
- `config/zephyr/module.yml`: `name: zmk-config`, `build: { cmake: ., kconfig: Kconfig, settings: { board_root: ., dts_root: . } }`. West lists the manifest repo (`config`) as a project, so Zephyr discovers the module both locally and in CI (`west init -l config`). No `ZMK_EXTRA_MODULES` change is needed.
- ZMK also adds `config/` as a board and DTS root on its own when `config/boards/` / `config/dts/` exist, and prints a deprecation notice for that. `module.yml` declares both roots so the build keeps working when ZMK drops that fallback; the duplicate roots are harmless (tested Nov 28).
- Host-side tools (`stub/`, `scripts/`) stay at the repo root; they are not part of the module.

### 5.10 Left nice!view in dongle mode (approved Nov 28)

Owner requirement: standalone left screen unchanged (USB or BT icon, profiles, layer). Dongle-mode left screen: a **dongle icon** where the USB/BT icon is, and the **active layer** in the bottom band. Right half unchanged.

Constraint: in dongle mode the keymap runs on the dongle. ZMK's layer event and `keymap.c` are central-only, and the split protocol has no layer message (central commands: poll, invoke behavior, physical layout, HID indicators). So the layer must be sent explicitly.

**C7a: layer relay**: moved to zmk-dual-mode `docs/SPEC.md` §8 (the dongle sends `&dm_layer` with the active layer; the halves raise `dual_mode_layer_changed`). On the Corne, `CONFIG_ZMK_DUAL_MODE_LAYER_DISPLAY=y` is set in `dual_mode_peripheral.conf` and `corne_right.conf`.

**C7b: nice-view-custom** (now nice-view-art, renamed Dec 1, with its options `CONFIG_NICE_VIEW_ART_*`; owner's repo; diff proposed for review, owner pushes)
- Option `NICE_VIEW_ART_PERIPHERAL_DONGLE` (bool, default n; `NICE_VIEW_CUSTOM_PERIPHERAL_DONGLE` before the rename). When on, the peripheral screen:
  - top band, connected: draws a new 10×16 1-bit `dongle_icon` (same format as `bt_rune.c`) instead of the BT rune. Must differ from `LV_SYMBOL_USB`, which the standalone screen uses for USB output. Disconnected: unchanged (`LV_SYMBOL_CLOSE`).
  - bottom band: subscribes to `dual_mode_layer_changed` and draws the layer name, resolved on the peripheral from the keymap devicetree (`display-name`, else `Layer N`, matching the central screen). Before the first message, and again after a disconnect: `CONFIG_NICE_VIEW_ART_PERIPHERAL_LABEL` (the Corne sets `"DONGLE"`), with the BT rune or ✕ in the top band.
- The option includes `<dual_mode/layer.h>` from the zmk-dual-mode module and depends on `ZMK_DUAL_MODE_LAYER_DISPLAY`; nice-view-art builds unchanged when it is off.
- Works alongside `CONFIG_NICE_VIEW_ART_PERIPHERAL_LABEL="DONGLE"` in `dual_mode_peripheral.conf` (was `corne_left_dual_peripheral.conf`), which supplies the text shown until a layer arrives.

Proposed dongle icon (10×16, `X` = foreground):

```
..XXXXXX..
..X....X..
..X.XX.X..
..X....X..
..XXXXXX..
.XXXXXXXX.
.X......X.
.X......X.
.X..XX..X.
.X..XX..X.
.X......X.
.X......X.
.X......X.
.X......X.
.XXXXXXXX.
..........
```

The XIAO screen dongle (Phase 4, §5.11) is also a central, so the relay and the left-screen display work the same with it.

### 5.11 Second dongle: XIAO screen dongle (Nov 30; replanned from the Prospector)

Goal: a XIAO nRF52840 with a Waveshare 1.69" screen (`xiao_ble//zmk` + `term_screen`) is a second dongle. Both halves remember both dongles, so the owner swaps dongles by unplugging one and plugging in the other, with no re-pairing. One dongle at a time. The screen itself (layout, widgets, `&dscr`) is designed in `docs/term-screen/SPEC.md`; this section covers only what touches dual-mode.

Until Nov 29 the plan was a Prospector with `carrefinho/prospector-zmk-module`. It is the same XIAO and screen, so the bootloader and RAM notes below still apply.

**Firmware**
- XIAO build: shield `corne_dongle term_screen` (stock YADS `dongle_screen` first, term PLAN 0.4). It runs the same dongle code as the nice!nano: the `&dual_mode` forward, the 15 s hand-off, and the layer relay. All of these come from the `config/` module and `corne.conf`, not from the board.
- Conf layering (`zmk/app/boards/post_boards_shields.cmake`): ZMK merges, in order, `corne_dongle_<board>`, `corne_dongle`, `corne_dongle_<board>`, `corne_dongle`, `corne_<board>`, `corne`, `corne_dongle_<board>`, `corne_dongle` (`.conf`, where they exist). Later files win. Confirmed again in the Nov 30 build log. So `CONFIG_ZMK_DISPLAY=n` lives in `corne_dongle_nice_nano.conf` (PLAN 4.2): it applies only to the nice!nano dongle, and the XIAO keeps `ZMK_DISPLAY=y` from `corne.conf`. Anything in `corne_dongle.conf` loads last and wins on both dongles, so it must never set the display.
- Board names in conf filenames are the board without qualifiers: `nice_nano`, `xiao_ble`.
- The YADS module's top-level `CMakeLists.txt` calls `zephyr_library()` outside its shield guard, and every west project is passed as a module (Justfile and CI), so it is part of every build. Owner decision Nov 30: accept it, and check that the nice!nano dongle and both halves keep their flash sizes when it is added.
- XIAO bootloader: the app area starts at `0x27000` (`nrf52840_partition_uf2_sdv7.dtsi`). With a UF2 bootloader older than 0.7.0, blocks at or above `0xAD000` are dropped (§6.1). The Prospector spike image ended at `0xABEE8`, about 4 KB below. Term PLAN 0.4 checks the end address against the owner's `INFO_UF2.TXT`. The packer's `0xEA000` check covers only the left half.

**Pairing (zmk-multi-dongle on both halves)**

| Image | Before Nov 30 | Now (PLAN 4.5) |
| --- | --- | --- |
| Left peripheral (dongle mode) | stock ZMK peripheral, `BT_MAX_PAIRED=1` (ZMK default for split peripherals), directed advertising to its one central | `CONFIG_ZMK_SPLIT_BLE_ANY_CENTRAL=y`, `BT_MAX_PAIRED=2` (nice!nano + XIAO) |
| Right | `ANY_CENTRAL=y`, `BT_MAX_PAIRED=2` | `BT_MAX_PAIRED=3` (left central + nice!nano + XIAO) |
| Left central (standalone) | central | unchanged |

- `ZMK_SPLIT_BLE_ANY_CENTRAL` depends on `ZMK_SPLIT_BLE && !ZMK_SPLIT_ROLE_CENTRAL`, so it is valid for the left peripheral image. It reuses ZMK's split GATT service unchanged, so the `&dual_mode` forward and `&dm_layer` keep working.
- `BT_MAX_CONN` stays 1 on both halves: one central at a time.
- `zmk-multi-dongle` implies `BT_KEYS_OVERWRITE_OLDEST`. When the key store is full, a new pairing overwrites the key with the lowest aging counter among keys not in use (`zephyr/subsys/bluetooth/host/keys.c`). The counter is bumped on each connection but only in RAM, and saved to flash only at pairing time (`BT_KEYS_SAVE_AGING_COUNTER_ON_PAIRING` is not set). So after a reboot the choice is roughly "paired earliest", which on the right half is the left central. A third dongle would break standalone; don't pair more dongles without raising the limits.
- Existing bonds survive the switch from the stock peripheral to zmk-multi-dongle: the stock peripheral keeps no transport settings (it finds its central with `bt_foreach_bond`), and bonds saved without an aging counter load through Zephyr's compatibility path. The dongles need no change.
- Pairing order: a new central reserves and saves a peripheral slot the first time it sees one advertising (`zmk/app/src/split/bluetooth/central.c`, `zmk/app/src/ble.c`). Stock YADS shows batteries in slot order; term_screen learns the sides from key presses (term SPEC D8), so the order only matters before that. Pair left first anyway (PLAN Checkpoint 4b). Recovering from a bad pairing means resetting the XIAO; the halves then refuse to re-pair with it, because `BT_SMP_ALLOW_UNAUTH_OVERWRITE` stays off (owner decision Nov 30), so the half must be cleared too, losing its other bonds.
- Both dongles powered at once: each half connects to whichever dongle reaches it first, so the halves can be split across dongles. Usage rule: one dongle at a time.

**Risks**
- XIAO RAM: the Prospector spike used 88%; YADS uses a full-screen LVGL buffer (`LV_Z_VDB_SIZE=100`, ~134 KB). Term PLAN Checkpoint 0 reports RAM; fallback is a smaller buffer in a new `config/corne_dongle_xiao_ble.conf`.
- No-screen fallback for the XIAO: `corne_dongle` on `xiao_ble//zmk` without the screen shield needs its own build entry with `cmake-args: -DCONFIG_ZMK_DISPLAY=n`. With `ZMK_DISPLAY=y` from `corne.conf` and no `zephyr,display` chosen on the bare XIAO, `zmk/app/src/display/main.c` fails to compile, and the setting can't go in `corne_dongle_xiao_ble.conf`, which the screen build also loads.
- ZMK #3156: a peripheral may stop registering keys after connecting; reset it.

## 6. Verified facts (Nov 28 spike, build-only)

| Image | Board | Flash |
| --- | --- | --- |
| Left central (current firmware) | `nice_nano//zmk` | 386,376 B |
| Left peripheral (`-DCONFIG_ZMK_SPLIT_ROLE_CENTRAL=n`) | `nice_nano//zmk` | 332,352 B |
| Right | `nice_nano//zmk` | 332,336 B |
| Dongle, nice!nano | `nice_nano//zmk` | 242,488 B |
| Dongle, Prospector (spike, plan since replaced by term_screen) | `xiao_ble//zmk` | 544,488 B, RAM 88% |

Also confirmed in source: see zmk-dual-mode `docs/SPEC.md` §10.

### 6.1 Hardware finding (Nov 28, Checkpoint 3) — blocks Option A as built

Moved to zmk-dual-mode `docs/SPEC.md` §9. In short: the left nice!nano shipped with UF2 bootloader 0.5.0, which drops blocks at or above `0xAD000`, so dongle mode hung on a truncated image. The owner updated it to 0.11.0 on Nov 28 (`CURRENT.UF2` now ends at `0xEA000`); the module now needs ≥ 0.7.0, and the packer refuses blocks at or above `0xEA000`.

## 7. Build targets

| Artifact | Board | Shield | Extra | Flash to |
| --- | --- | --- | --- | --- |
| `dual_mode_dongle-nice_nano` | `nice_nano//zmk` | `dual_mode_dongle` | — | spare nice!nano |
| `dual_mode_dongle+term_screen-xiao_ble` | `xiao_ble//zmk` | `dual_mode_dongle term_screen` | — | XIAO dongle |
| `corne_left_dual_central` | `nice_nano//zmk` | `corne_left dual_mode_standalone nice_view_adapter nice_view_art` | — | input to packer only |
| `corne_left_dual_peripheral` | `nice_nano//zmk` | `corne_left dual_mode_peripheral nice_view_adapter nice_view_art` | — (the shield's `.conf` makes it a peripheral) | input to packer only |
| `corne_left_dual.uf2` | — | — | packer: stub + both images (update) | left half |
| `corne_left_dual_init.uf2` | — | — | packer: same + INIT over the mode page; the settings are wiped at runtime | left half, first install / reset |
| `corne_right` | `nice_nano//zmk` | `corne_right nice_view_adapter nice_view_art` | multi-dongle | right half |
| `settings_reset` | each board | `settings_reset` | — | recovery for dongle and right only (not the dual left) |

The Justfile needs `artifact-name` and `cmake-args` support from `build.yaml`, because both left builds share board + shield. Today `_build_single` ignores both fields.

## 8. Repo layout (target)

```
zmk-config/
├── stub/                             # C3: stub.c, stub.ld, Makefile or CMake
├── scripts/pack_left.py              # C5
├── config/                           # west manifest repo + Zephyr module root (§5.9)
│   ├── zephyr/module.yml             # name: zmk-config; cmake + kconfig
│   ├── Kconfig, CMakeLists.txt       # module entry points; pull in dual-mode/
│   ├── boards/shields/corne_dongle/  # C1
│   ├── boards/shields/corne_left_dual/ # C2: shields corne_left_dual_{central,peripheral} + shared layout dtsi
│   ├── dts/bindings/                 # zmk,dual-mode + zmk,behavior-dual-mode
│   ├── dts/behaviors/dual_mode.dtsi  # the &dual_mode behavior node
│   ├── dual-mode/                    # C4 sources (src/, include/)
│   ├── corne.keymap                  # + dual_mode_config node, behavior include, &dual_mode binding
│   ├── corne_dongle.keymap           # #include "corne.keymap"
│   ├── corne_dongle.conf, corne_dongle_nice_nano.conf
│   ├── corne.conf / corne_right.conf
│   └── west.yml                      # + zmk-multi-dongle, + zmk-term-screen
├── build.yaml
└── Justfile                          # + artifact-name, cmake-args, pack-left recipe
```

## 9. Risks

| Risk | Mitigation |
| --- | --- |
| Future ZMK growth overflows a partition | Linker fails the build; 23/27 KiB headroom; re-balance or move to Option B |
| UF2 merge confuses the bootloader's block counting | Packer builds one merged image → one UF2 via `uf2conv.py -f 0xADA52840`; never concatenate UF2 files |
| Connection trouble is the split link, not the host link | Phase 2 tests with stock dongle before any custom code |
| Right half races two centrals | v1 usage rule (§5.7) |
| `zmk-multi-dongle` incompatible with ZMK `main` | Verify in Phase 3 before depending on it; fallback = clear bonds on mode switch |
| `zmk-multi-dongle` upstream is new and could later be deleted or force-pushed | Already building from the fork `appleboblin/zmk-multi-dongle` at the pinned SHA (§4), so the build doesn't depend on upstream |
| Screen dongle firmware is a young fork | Keep the nice!nano dongle target (no screen) as the fallback |
| Need to roll back | Flash the current single-image `corne_left` UF2: it uses the stock layout (code at `0x26000`, settings at `0xEC000`) and overwrites the stub. Keep a copy of today's UF2s |
| Bricked mode (bad record) | Stub defaults to standalone; power-on override; `corne_left_dual_init.uf2`; UF2 bootloader always reachable by double-tap reset |

## 10. Deferred: trackball as peripheral (D1b)

Not in scope. Notes for later: the trackball runs `efogdev/zmk` @ `e324927d` (ZMK v0.3.0 + 4 patches for ESB/ble-shell/kscan) on an nRF52833 board in HWMv1 format with ~20 efogdev modules. Porting means an HWMv2 board conversion plus porting ~10 modules to Zephyr 4.1. In the peripheral role it would lose MUI, Studio and ESB. Nothing in this design blocks adding it later as another peripheral.

Looked at again Dec 2 (`efogtech/endgame-trackball-config` @ `6cfe271`); owner chose to keep D1a, with the trackball standalone over Bluetooth to the host. Why the shared-dongle route was ruled out:

- Port cost: 17 efogdev modules. Only `zmk-pmw3610-driver` has a Zephyr 4.1 branch; the rest, including `zmk-pointer-2s-mixer`, target ZMK v0.3. Every efogtech update would need porting again.
- Twist-to-scroll needs both raw sensor streams, so `zmk-pointer-2s-mixer` has to run on the trackball. The scroll and snipe processors are chosen by layer, and the layers live on the central. So the processor modules would also have to build into the dongle (and into the left half for standalone mode), and the sensitivity behaviors would need to run on the trackball.
- No speed gain: as a split peripheral it shares the dongle's BLE link with both halves, which is no faster than its own BLE link to the host.
- If 1000 Hz is ever wanted, efogtech's config also builds the ESB receiver for a Holyiot nRF52840 dongle (`holyiot_dongle_1k`), separate from this repo.

## 11. Standalone module `zmk-dual-mode` (owner decisions Nov 30)

Moved to zmk-dual-mode `docs/SPEC.md` §1 (decisions M1–M6) and §11 (the three stages). Done Nov 30: dual-mode is the module `appleboblin/zmk-dual-mode`, pinned in `west.yml`; this repo uses its `dual_mode_dongle`, `dual_mode_standalone` and `dual_mode_peripheral` shields with the Corne's layout, keymap and settings. None of it changed the Corne's firmware (PLAN Checkpoint 6a and 6b reports).
