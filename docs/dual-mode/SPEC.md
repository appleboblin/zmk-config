# Corne dual-mode (dongle / standalone) — design spec

Status: **approved design**, Nov 28 2026. Companion: `PLAN.md` (phased tasks).
Repo: `appleboblin/zmk-config`. Hardware: Corne (choc, Typeractive), nice!nano v2 ×2, nice!view ×2.

## In short (status Nov 28, 2026)

- **What it does:** the left half switches between standalone (Bluetooth/USB to the computer) and dongle mode (a spare nice!nano runs the keymap over USB) with one key, `&dual_mode`. Working and tested on the owner's keyboard.
- **How:** the left half's flash holds two ZMK firmwares plus a 476-byte boot stub that picks one at power-on from a saved mode, after checking the chosen firmware's CRC. The packer (`scripts/pack_left.py`) builds the two left-half UF2 files, locally and in CI.
- **Requirements found while testing:** the left nice!nano needs UF2 bootloader ≥ 0.7.0 (§6.1); custom behavior node names must be ≤ 8 characters (§5.5).
- **Extras:** the left screen shows a dongle icon and the current layer in dongle mode (§5.10); the dongle lets go of both halves for 15 s after `&dual_mode`, so the right half follows the left into standalone (§5.7).
- **In progress:** a second dongle, a XIAO with a colour screen (`term_screen`, `docs/term-screen/`); both halves already remember two dongles (§5.11, `SECOND-DONGLE.md`).
- **For everyday use**, read the README's "Dongle and standalone modes" section. The rest of this file is the detailed design.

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
| Existing modules | `urob/zmk-helpers`, `urob/zmk-auto-layer`, `appleboblin/nice-view-custom` (all `main`) |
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

App area available under the Adafruit UF2 bootloader: `0x26000–0xEC000` (792 KiB). Bootloader jumps to `0x26000`.

| Region | Start | End (excl.) | Size | Contents |
| --- | --- | --- | --- | --- |
| stub | `0x26000` | `0x27000` | 4 KiB | C3 boot stub |
| mode | `0x27000` | `0x28000` | 4 KiB | mode record (§5.4) |
| central image | `0x28000` | `0x8C000` | 400 KiB | ZMK `corne_left` central |
| peripheral image | `0x8C000` | `0xE4000` | 352 KiB | ZMK `corne_left` peripheral |
| peripheral settings | `0xE4000` | `0xEC000` | 32 KiB | NVS for peripheral image |
| central settings | `0xEC000` | `0xF4000` | 32 KiB | existing `storage_partition` |
| bootloader | `0xF4000` | — | — | untouched |

Headroom from Nov 28 builds: central 386,376 B in 409,600 (23 KiB free); peripheral 332,352 B in 360,448 (27 KiB free). Build must fail if an image exceeds its partition (Zephyr linker does this when `zephyr,code-partition` is set).

Each image overlay must:
- Redefine `partitions` with the regions above.
- Set `chosen { zephyr,code-partition = <its image>; zephyr,settings-partition = <its settings>; }`.
- Declare the `mode` partition with a node label `dual_mode_partition` so C4 can open it via `FIXED_PARTITION_ID(dual_mode_partition)`.
- Keep `CONFIG_USE_DT_CODE_PARTITION=y` (already set by board) so `CONFIG_FLASH_LOAD_OFFSET` follows the partition.

Separate settings partitions mean BT bonds are per-role: central image stores host + right-half bonds; peripheral image stores the dongle bond. This is intended.

### 5.3 Boot stub (C3)

- Bare-metal, no Zephyr. Linked at `0x26000`, ≤ 4 KiB.
- Behavior: read mode record at `0x27000`. `DONGLE` → target `0x8C000`; anything else (erased, invalid, `STANDALONE`) → target `0x28000`.
- Jump: load MSP from `target[0]`, set `SCB->VTOR = target`, branch to `target[1]`. Zephyr also sets VTOR itself in `prep_c.c`; setting it in the stub is harmless and needed for early faults.
- Must not touch `GPREGRET` (bootloader uses it for DFU entry) and must not write flash.
- Validate target (same rules as the bootloader's own check): MSP `target[0]` must satisfy `0x20000000 <= msp <= 0x20040000` (upper bound inclusive: the stack starts one past RAM end) and be 4-byte aligned; reset vector `target[1]` must have the Thumb bit set and `(target[1] & ~1)` must lie inside the target partition. On failure, fall back to central; if central also fails, spin (the bootloader stays reachable by double-tap reset).

### 5.4 Mode record

- Location: first 8 bytes of `dual_mode_partition`.
- Format: `uint32_t magic = 0x444D4F44` ("DMOD"), `uint32_t mode` (`1 = STANDALONE`, `2 = DONGLE`).
- Missing magic or unknown mode ⇒ STANDALONE (safe default: needs no dongle).
- Write = erase page + write 8 bytes, via Zephyr `flash_area_*`. Only C4 writes it.
- The packer (C5) emits two UF2s from the same images:
  - `corne_left_dual.uf2` (**update**): no blocks for the mode page or either settings partition, so reflashing keeps the current mode and both roles' bonds.
  - `corne_left_dual_init.uf2` (**first install / reset**): additionally writes an INIT record (`magic`, `mode = 0x54494E49` "INIT") over the mode page. The stub boots the central image for it; the central image erases both settings partitions at `POST_KERNEL` (before `settings_load()`) and writes STANDALONE (`src/first_install.c`). The settings partitions can't be erased by UF2: they sit above the bootloader's `0xEA000` limit (§6.1). A corrupted or erased record only means STANDALONE, never a wipe.
- Verified in the Adafruit bootloader source (`0ee8343`): UF2 writes are read-modify-write per 4 KiB page, untouched pages are preserved, and `0xFF` blocks leave a page erased. UF2 installs store `bank_0_crc = 0`, so the bootloader does no CRC check and runtime writes to the mode page cannot invalidate the app.
- The stock `settings_reset` image does **not** work for this layout: it is linked at `0x26000` (overwriting the stub) and clears only `0xEC000`. Use `corne_left_dual_init.uf2` instead.

### 5.5 `dual-mode` module (C4)

Built into: left central image, left peripheral image, dongle, right half. All four compile the shared keymap, which references `&dual_mode`, so all four need the behavior node and driver (see below).

**Kconfig**
- `CONFIG_ZMK_DUAL_MODE` (bool) — enables the module.
- `CONFIG_ZMK_DUAL_MODE_STORE` (bool, default y if `dual_mode_partition` exists in DT) — mode store + override. Off on dongle and right half, where the behavior is a no-op.
- `CONFIG_ZMK_DUAL_MODE_OVERRIDE_WINDOW_MS` (int, default 2000) — boot window in which the override is honored.

**Devicetree binding `zmk,dual-mode`** (one config node, declared in `config/corne.keymap`). Its label must **not** be `dual_mode`; that label belongs to the behavior.

```dts
/ {
    dual_mode_config: dual_mode_config {
        compatible = "zmk,dual-mode";
        override-key-position = <LT5>;   // must be a left-half position
        override-hold-ms = <500>;
    };
};
```

**Behavior `&dual_mode`** (`zmk,behavior-dual-mode`, `#binding-cells = <0>`)
- Defined once in a module dtsi (`config/dts/behaviors/dual_mode.dtsi`, node `dual_mode: dualmode` under `/behaviors`; node names ≤ 8 characters, because the BLE split protocol truncates the behavior name to `ZMK_SPLIT_RUN_BEHAVIOR_DEV_LEN` = 9 bytes; found at Checkpoint 3: `dual_mode` arrived as `dual_mod` and the half ignored it), included by `corne.keymap`. The keymap is compiled as a devicetree overlay into **every** image (left central, left peripheral, right, dongle; confirmed in the Phase 1 peripheral build log), so the node must exist in all of them. The node name must be identical everywhere, because split invokes look behaviors up by device name.
- Locality `BEHAVIOR_LOCALITY_CENTRAL` (changed Nov 28, owner request: the key may go on **any** key, either half, or a combo). It runs on whichever device is central:
  - Left half, store enabled (standalone central): toggle the mode (STANDALONE ⇄ DONGLE), write record, `sys_reboot(SYS_REBOOT_COLD)`. On a failed write: no reboot, mode unchanged.
  - Dongle (split central, store disabled): forward the press to every peripheral slot with `zmk_split_central_invoke_behavior()`. The left half (peripheral image, store enabled) acts on it; the right half (store disabled) ignores it. Unconnected slots return an error, ignored.
  - Right half (peripheral, store disabled): no-op, returns `ZMK_BEHAVIOR_OPAQUE`.
- The override key (below) must still be a left-half key: the left half reads it alone at power-on.

**Power-on override**
- Event listener on `zmk_position_state_changed`, active only during the first `OVERRIDE_WINDOW_MS` after boot, only for events whose position == `override-key-position` and source is local.
- If the key stays pressed for `override-hold-ms`: in the peripheral (dongle-mode) image, write STANDALONE and reboot. In the central image: no-op (already standalone).
- Build-time check: `BUILD_ASSERT` that `override-key-position` is one of `switching-positions`, when that is set (PLAN 6.7; until then the check was hard-coded to the Corne's left half, 0–5, 12–17, 24–29, 36–38).
- Works in both images because the left half generates its own position events in either role (`physical_layouts.c` raises them on every role). Do not read the kscan directly.
- In the peripheral image the press may also be forwarded to the dongle and typed. Acceptable; if the agent can consume it for that position during the window without fighting the split listener's ordering, propose how first.

**Display** (nice-view-custom): no change required in Option A — each image already renders its role's widgets. Optional later: show `DONGLE` / `STANDALONE`.

### 5.6 Dongle (C1)

Since PLAN 6.4 the shield is zmk-dual-mode's generic `dual_mode_dongle` (§11.2): mock kscan plus the Kconfig defaults below, sleep off and battery fetching on. The Corne layouts are in `config/dual_mode_dongle.overlay`, the keymap in `config/dual_mode_dongle.keymap`, and `config/dual_mode_dongle.conf` sets what the dongle used to get from `corne.conf`, because `corne.conf` no longer loads into it. `corne_dongle_nice_nano.conf` is gone. The rest of this section describes the `corne_dongle` shield as built in Phase 2.


- Shield `corne_dongle`: mock kscan, the two Corne matrix transforms and `foostan_corne_{5,6}col` physical layouts, copied from `zmk/app/boards/shields/corne/corne.dtsi` **without** the OLED/kscan nodes. The Nov 28 spike version of this shield built cleanly.
- `Kconfig.defconfig`: `ZMK_SPLIT=y`, `ZMK_SPLIT_ROLE_CENTRAL=y`, `ZMK_SPLIT_BLE_CENTRAL_PERIPHERALS=2`, keyboard name "Corne".
- Keymap: `config/corne_dongle.keymap` containing only `#include "corne.keymap"`. (Not strictly required: ZMK also tries the shield name with `_suffix` parts stripped, so `corne.keymap` would be found. Kept so the build log names the dongle keymap.)
- Conf: the same fallback means ZMK merges `config/corne.conf` into the dongle, then `config/corne_dongle.conf` (later wins). HKRO, USB wake and BT TX power are inherited. `corne_dongle.conf` turns off what is half-specific (`CONFIG_ZMK_SLEEP=n`) and sets `CONFIG_ZMK_SPLIT_BLE_CENTRAL_BATTERY_LEVEL_FETCHING=y`. Expect harmless Kconfig warnings for the inherited nice!view and idle-sleep symbols. Anything added to `corne.conf` later reaches the dongle unless overridden here. `CONFIG_ZMK_DISPLAY=n` is in `corne_dongle_nice_nano.conf` (PLAN 4.2), so it applies only to the nice!nano dongle and the XIAO build keeps its display (§5.11).
- Boards: `nice_nano//zmk` (no display) and `xiao_ble//zmk` + `term_screen` (term SPEC §2).

### 5.7 Right half (C6)

- Stock `corne_right`, plus `zmk-multi-dongle`: `CONFIG_ZMK_SPLIT_BLE_ANY_CENTRAL=y`, `CONFIG_BT_MAX_PAIRED=2`.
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

**C7a: layer relay** (`config/dual-mode/`, no ZMK patches)
- Hidden behavior node `dm_layer` (`zmk,behavior-dual-mode-layer`, one param = layer index), defined in `dual_mode.dtsi` so every image has it. Not bound to any key.
- Dongle (`CONFIG_ZMK_DUAL_MODE_LAYER_RELAY`, default y on the split central without the store): a `zmk_layer_state_changed` listener calls `zmk_split_central_invoke_behavior()` with `&dm_layer <zmk_keymap_highest_layer_active()>` for every peripheral slot. It sends again when a peripheral connects (`zmk_split_peripheral_status_changed`), so a reconnecting left half gets the current layer. Slots that aren't connected return an error, which is ignored. No left/right slot mapping needed.
- Peripherals: the `dm_layer` driver raises a new event `dual_mode_layer_changed { uint8_t layer; }` only when `CONFIG_ZMK_DUAL_MODE_LAYER_DISPLAY=y`. Set in `corne_left_dual_peripheral.conf` and, since Nov 28 (branch `dual-mode/right-dongle-indicator`), in `corne_right.conf`.
- Dongle detection: only a dongle sends layers (the standalone left central has the store, so the relay is off), so "a layer arrived on this connection" means "connected to a dongle". On disconnect from its central (`BT_CONN_CB` `disconnected`, role peripheral) the half resets the layer to `DUAL_MODE_LAYER_UNKNOWN` and raises the event. nice-view-custom draws the dongle icon only while the layer is known, otherwise the BT rune (nice-view-custom `2985f45`). So the right half shows the BT rune on the left central and the dongle icon + layer on a dongle. After connecting, the dongle's first layer arrives about 3 s later (`RECONNECT_DELAY_MS`), and until then the screen shows the BT rune.
- Cost: one small BLE write per layer change.

**C7b: nice-view-custom** (owner's repo; diff proposed for review, owner pushes)
- New option `NICE_VIEW_CUSTOM_PERIPHERAL_DONGLE` (bool, default n). When on, the peripheral screen:
  - top band, connected: draws a new 10×16 1-bit `dongle_icon` (same format as `bt_rune.c`) instead of the BT rune. Must differ from `LV_SYMBOL_USB`, which the standalone screen uses for USB output. Disconnected: unchanged (`LV_SYMBOL_CLOSE`).
  - bottom band: subscribes to `dual_mode_layer_changed` and draws the layer name, resolved on the peripheral from the keymap devicetree (`display-name`, else `Layer N`, matching the central screen). Before the first message: blank.
- The option includes `<dual_mode/events.h>` from this repo's module; nice-view-custom builds unchanged when it is off.
- Replaces `CONFIG_NICE_VIEW_CUSTOM_PERIPHERAL_LABEL="DONGLE"` in `corne_left_dual_peripheral.conf` (now `dual_mode_peripheral.conf`).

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

Also confirmed in source:
- Adafruit nRF52 bootloader (`0ee8343`): UF2 installs set `bank_0_crc = 0` (no CRC check); per-page read-modify-write; completion triggers when `numWritten >= numBlocks` (why UF2s must never be concatenated).
- ZMK `reset_settings_nvs.c` also honors `zephyr,settings-partition`.
- The keymap overlay is applied to peripheral builds too.
- `src/behavior.c` and `behavior_reset.c` (locality `EVENT_SOURCE`) are compiled on every role.
- `settings_nvs.c` honors `chosen { zephyr,settings-partition }`.
- nice!nano code partition `0x26000`, size `0xC6000`; storage `0xEC000`, size `0x8000`.

### 6.1 Hardware finding (Nov 28, Checkpoint 3) — blocks Option A as built

The left nice!nano runs **UF2 Bootloader 0.5.0** (Apr 2021, `INFO_UF2.TXT`), not the `0ee8343` source checked in the spike. Its virtual disk maps flash `0x01000–0xAD000` only (`CURRENT.UF2` = 2752 blocks). Dump of the left half after flashing `corne_left_dual_init.uf2` and switching to dongle mode:

- stub, mode record (`DONGLE`), central image: byte-identical to the build.
- peripheral image `0x8C000–0xAD000`: identical except the page `0xAC000–0xAD000`, which is **erased** (0xFF).
- everything from `0xAD000` up (rest of the peripheral image to `0xDD720`, both settings partitions) is outside the bootloader's range and can't be checked via UF2.

Reading: this bootloader drops UF2 blocks at or above `0xAD000`, so the upper ~190 KiB of the peripheral image and the init file's settings wipe were never written, and the last page below the limit was left erased (consistent with the write never completing). Standalone works because the central image ends at `0x86764`. Dongle mode jumps into a truncated image and hangs (blank nice!view, no USB). The stub's vector-table check can't detect a truncated body.

Not affected: right half (ends `0x77B08`), dongle (`0x61500`), stock single-image left (`0x84780`).

Confirmed in the bootloader source (`adafruit/Adafruit_nRF52_Bootloader`, read Nov 28 via the GitHub API):

| Version | `USER_FLASH_END` (nRF52840) | Source |
| --- | --- | --- |
| 0.5.0, 0.6.x | `0xAD000` (hard-coded) | `src/usb/uf2/uf2cfg.h` |
| 0.7.0 – 0.11.0 | `BOOTLOADER_REGION_START − DFU_APP_DATA_RESERVED` = `0xF4000 − 10×4096` = **`0xEA000`** | `uf2cfg.h`, `Makefile`/`CMakeLists.txt` ("App reserved 40KB (8+32) to match circuitpython for 840") |

- 0.5.0 `write_block()`: a block outside `[USER_FLASH_START, USER_FLASH_END)` returns `-1` and is not counted, so `numWritten` never reaches `numBlocks`, the write never completes and the last cached page is never committed. This explains the erased `0xAC000` page.
- No version accepts UF2 writes at or above `0xEA000`. The `0xEA000–0xF4000` area (40 KiB) is reserved for application data and only writable at runtime.
- A drag-and-drop self-update exists: `update-nice_nano_bootloader-<ver>_nosd.uf2` (UF2 family `0xd663823c`; 0.5.0 already handles that family). Latest: 0.11.0 (2026-05-21). The new bootloader is staged inside the app area, so the application must be reflashed afterwards.

Consequences for Option A (approved Nov 28; left bootloader updated to 0.11.0 the same day, `CURRENT.UF2` now ends at `0xEA000`; fixes 2 and 3 implemented):
1. The left half needs bootloader ≥ 0.7.0. Then `corne_left_dual.uf2` fits (highest address `0xDD720` < `0xEA000`).
2. `corne_left_dual_init.uf2` can't erase the settings partitions by UF2 (`0xE4000–0xF4000` crosses `0xEA000`). Instead: init writes `0xFF` over the mode page only, and the central image wipes both settings partitions at runtime when it boots with an erased mode page (first install), before settings load, then writes STANDALONE.
3. The packer refuses any block at or above `0xEA000`, so this can't recur silently.
4. Optional: the stub checks an image integrity value (e.g. CRC32 + length written by the packer) before jumping, so a truncated image falls back to central instead of hanging.


## 7. Build targets

| Artifact | Board | Shield | Extra | Flash to |
| --- | --- | --- | --- | --- |
| `dual_mode_dongle-nice_nano` | `nice_nano//zmk` | `dual_mode_dongle` | — | spare nice!nano |
| `dual_mode_dongle+term_screen-xiao_ble` | `xiao_ble//zmk` | `dual_mode_dongle term_screen` | — | XIAO dongle |
| `corne_left_dual_central` | `nice_nano//zmk` | `corne_left dual_mode_standalone nice_view_adapter nice_view_custom` | — | input to packer only |
| `corne_left_dual_peripheral` | `nice_nano//zmk` | `corne_left dual_mode_peripheral nice_view_adapter nice_view_custom` | — (the shield's `.conf` makes it a peripheral) | input to packer only |
| `corne_left_dual.uf2` | — | — | packer: stub + both images (update) | left half |
| `corne_left_dual_init.uf2` | — | — | packer: same + `0xFF` over mode and settings | left half, first install / reset |
| `corne_right` | `nice_nano//zmk` | `corne_right nice_view_adapter nice_view_custom` | multi-dongle | right half |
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

## 11. Standalone module `zmk-dual-mode` (owner decisions Nov 30)

Goal: dual-mode as a ZMK module anyone can add to their own config, for any split or non-split keyboard (M5). The dongle can be any ZMK board with BLE. The half that switches between standalone and dongle mode needs an nRF52840 with the Adafruit UF2 bootloader (M3). zmk-config becomes one user of the module.

| ID | Decision |
| --- | --- |
| M1 | New repo `appleboblin/zmk-dual-mode` holds all of dual-mode: the `dual-mode` code (C4), the dongle shield (C1), the flash-layout shields (C2), the boot stub (C3) and the packer (C5). zmk-config keeps the keymap, the `.conf` files, `build.yaml` and the `west.yml` pins. |
| M2 | Move first, unchanged (stage 1), then make it generic (stage 2). Stage 1 must not change any image, so any later difference comes from stage 2. |
| M3 | Switching half, first version: nRF52840 boards with the Adafruit nRF52 UF2 bootloader. Layouts ship for `nice_nano` and `xiao_ble`, with docs for adding a board. MCUboot and other chips later. Dongle mode alone (halves + dongle, no switching) works on any ZMK board with BLE. |
| M4 | Names in code stay `dual_mode` (`&dual_mode`, `CONFIG_ZMK_DUAL_MODE*`, `<dual_mode/…>` headers), so keymaps and nice-view-custom need no change. |
| M5 | Non-split keyboards too (owner, Nov 30): in dongle mode the keyboard is the dongle's one peripheral; in standalone mode it is a normal keyboard with no split. The part that switches is "the switching part": a split keyboard's half, or the whole non-split keyboard. Build-tested only (the owner has no non-split keyboard); the module's CI builds a non-split example (PLAN 6.9). |
| M6 | Shield names start with `dual_mode_`. The dongle is `dual_mode_dongle` (owner, Nov 30); it defaults to 2 peripherals, sleep off and battery fetching on, all overridable in the user's `dual_mode_dongle.conf`. A non-split config sets 1 peripheral. |

### 11.1 Stage 1: move

Target layout:

```
zmk-dual-mode/
├── zephyr/module.yml        # name: zmk-dual-mode; cmake, kconfig, board_root, dts_root
├── CMakeLists.txt, Kconfig  # from config/dual-mode/ (+ the config/ module entry points)
├── src/, include/dual_mode/, tests/
├── dts/bindings/, dts/behaviors/dual_mode.dtsi
├── boards/shields/corne_dongle/, boards/shields/corne_left_dual/   # unchanged in stage 1
├── stub/
└── scripts/pack_left.py, scripts/build_stub.sh
```

zmk-config after stage 1:
- `west.yml` pins `zmk-dual-mode` (remote `appleboblin`) to a commit.
- `config/zephyr/module.yml`, `config/CMakeLists.txt` and `config/Kconfig` go: nothing is left in the `config/` module (§5.9 becomes history).
- Justfile: the stub, packer and host-test recipes run from the module checkout. `DUAL_MODE_DIR=<path>` swaps in a local checkout, like `TERM_SCREEN_DIR`.
- CI `pack-left` job: checks out `zmk-dual-mode` at the commit pinned in `west.yml` and runs its stub build and packer.
- Files are copied into the new repo, not moved with their git history: carrying history over needs a history rewrite (`git filter-repo`), which the repo rules forbid. The first commit names the zmk-config commit it was copied from.

### 11.2 Stage 2: generic

Each item below leaves something open. The agent proposes options with a recommendation before writing it (PLAN rule 2).

| Piece | Now | Generic |
| --- | --- | --- |
| Dongle shield (C1) | `corne_dongle`, Corne layouts copied in | Done in PLAN 6.4: `dual_mode_dongle` (M6), mock kscan, split central. The user's config supplies the physical layout and matrix transform in `config/dual_mode_dongle.overlay`, which ZMK applies after the shield |
| Flash layout (C2) | `corne_left_dual_{central,peripheral}`, nice!nano addresses | Done in PLAN 6.5: shields `dual_mode_standalone` and `dual_mode_peripheral` in one folder `boards/shields/dual_mode/`, with one layout per board in `boards/<board>_<soc>_<variant>.overlay` (`nice_nano_nrf52840_zmk`, `xiao_ble_nrf52840_zmk`), which Zephyr picks by board. A board without one fails with `undefined node label 'central_partition'`, next to a comment saying what to add. Hidden options `ZMK_DUAL_MODE_STANDALONE_IMAGE` / `_PERIPHERAL_IMAGE` say which image is built, so the first-install wipe and the override work when the standalone image has no split (M5). `dual_mode_peripheral.conf` in the shield sets the peripheral role, because a Kconfig default loses to the keyboard shield's. Because the folder is named `dual_mode`, ZMK also loads a user's `config/dual_mode.conf` into both images (owner, Nov 30) |
| Stub and packer (C3, C5) | nice!nano addresses as constants | Done in PLAN 6.6: one header per board, `include/dual_mode/layouts/<board>.h` (`nice_nano.h`, `xiao_ble.h`), is the only place the addresses are written. The board's layout overlay includes it, `build_stub.sh … <board>` compiles and links the stub against it, and `pack.py --board <board>` reads it and checks the overlay's `partition@` node names against it (owner, Nov 30) |
| Power-on override check | `BUILD_ASSERT` on the Corne's left positions | Done in PLAN 6.7: optional `switching-positions` array in the `zmk,dual-mode` node (owner, Nov 30). When set, the build fails unless `override-key-position` is in it; left out, there is no check (a non-split keyboard needs none). zmk-config lists the Corne's left half as `CORNE_LEFT_KEYS` in `corne.keymap`, so term-screen's `left-positions` (term PLAN 4.1) can reuse the same macro |
| Packer output names | `corne_left_dual{,_init}.uf2` | Done in PLAN 6.6: `pack.py --name <name>` writes `<name>.uf2` and `<name>_init.uf2`; zmk-config passes `corne_left_dual`, so its files keep their names |

Consequences for zmk-config:
- Done in PLAN 6.4: `dual_mode_dongle` doesn't start with `corne_`, so `corne.conf` no longer loads into the dongles (§5.6, §5.11 conf layering). `config/dual_mode_dongle.conf` repeats what they need from it (keyboard name, `ZMK_DUAL_MODE`, HKRO, USB wake, TX power). `CONFIG_ZMK_DISPLAY=y` no longer reaches the dongles, so `corne_dongle_nice_nano.conf` and term SPEC I3 went away.
- `build.yaml` targets and the term-screen build (term SPEC §2) use `dual_mode_dongle`.

### 11.3 Stage 3: for other people

- README in the module: what it does, supported boards, how to add it to a config, how to add a board layout, flashing and recovery.
- CI in the module repo: host tests, the stub, and a build of an example config.
- The general design moves from this file into the module's `docs/`. This file keeps the Corne-specific parts (hardware, sizes, pairing notes).
