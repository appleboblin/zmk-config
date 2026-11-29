# Corne dual-mode — implementation plan

Read `SPEC.md` first. Section numbers (§) refer to it.

## Status (Nov 28, 2026)

| Phase | What | Status |
| --- | --- | --- |
| 1 | Size spike | done |
| 2 | Stock dongle test | done; owner traced part of the drops to a USB cable |
| 3 | Dual-role left half | done; all Checkpoint 3 tests pass on hardware |
| 4 | Prospector dongle + second-dongle pairing | planned (tasks written Nov 28); starts only if the owner orders a Prospector |
| 5 | Polish | done and verified on hardware: mode on the nice!view, right-half race, keymap-drawer label, right-half dongle/left indicator |

Also done after Checkpoint 3: stub CRC check, CI packing (unverified until the first push), README rewrite.

## Rules for agents

1. The design in `SPEC.md` is approved. Do not change a locked decision (§2) or the flash layout (§5.2) without asking.
2. Anything the spec leaves open (naming inside a file, helper structure, error-handling detail): **propose options with a recommendation and wait for approval** before writing it. The owner works from their own drafts and pseudocode. Prefer small diffs to wholesale rewrites.
3. Stop at every **CHECKPOINT** and report: what changed, build output (flash sizes), anything unverified.
4. Never flash hardware or ask for flashing as part of a task. The owner flashes and reports back.
5. Do not modify `zmk/`, `zephyr/`, `modules/` (west-managed), or `keymap-drawer/` output by hand.
6. Every task that touches firmware must end with `just build <target>` succeeding inside `nix develop`. Report `FLASH:` / `RAM:` lines. The stub (3.6) and packer (3.7) have their own checks.
7. One phase per branch: `dual-mode/phase-N`. Commit per task.

## Phase 2 — stock dongle on the spare nice!nano

Goal: prove dongle mode fixes the connection trouble, with no custom code. (Phase 1, the size spike, is done; results in §6.)

| # | Task | Acceptance |
| --- | --- | --- |
| 2.0 | Save today's working UF2s (left, right) outside the repo as the rollback set | Files exist; owner confirms |
| 2.1 | Make `config/` a Zephyr module per §5.9 (`config/zephyr/module.yml`, `config/Kconfig`, `config/CMakeLists.txt`). Pin `zmk` in `west.yml` (§4) | `just build corne` output size unchanged; module `zmk-config` listed in `zephyr_modules.txt`; a test shield in `config/boards/shields/` is found; the GitHub Actions build (`.github/workflows/build.yml`) still passes |
| 2.2 | Justfile: honor `artifact-name` and `cmake-args` from `build.yaml` in `_parse_targets` / `_build_single` | Two `build.yaml` entries with the same board+shield produce two differently named UF2s |
| 2.3 | Add `config/boards/shields/corne_dongle/` per §5.6 | — |
| 2.4 | Add `config/corne_dongle.keymap` (`#include "corne.keymap"`) and `config/corne_dongle.conf` | Build log shows `Using keymap file: …/corne_dongle.keymap`; combos compile |
| 2.5 | `build.yaml`: add `corne_dongle` on `nice_nano//zmk`, and `corne_left` peripheral variant (`cmake-args: -DCONFIG_ZMK_SPLIT_ROLE_CENTRAL=n`, `artifact-name: corne_left_peripheral`). Keep existing targets. | `just build all` produces dongle, left central, left peripheral, right |
| 2.6 | README: "Dongle mode (test)" flashing order: `settings_reset` on all three → dongle → left peripheral → right | — |

**CHECKPOINT 2.** Owner flashes, uses dongle mode for several days, reports whether the drops are gone.
- Drops gone → continue to Phase 3.
- Drops persist → stop. Investigate the split link (antenna/placement/battery) before building dual-role.

## Phase 3 — dual-role left half (Option A)

Owner decisions (Nov 28): 3.1 wiring = extra shields `corne_left_dual_central` / `corne_left_dual_peripheral` listed after `corne_left`; packer inputs are named `corne_left_dual_*` and are never flashed alone. 3.9: `&dual_mode` on SYS position 17; `override-key-position` = position 0 (`LT5`).
3.2 layout: `config/dual-mode/{Kconfig,CMakeLists.txt}`, `include/dual_mode/mode.h`, `src/mode_record.c` (pure, host-testable), `src/mode_store.c` and `src/override.c` (STORE only), `src/behavior_dual_mode.c`. Enabled via `CONFIG_ZMK_DUAL_MODE=y` in `corne.conf`. 3.3: host gcc test, `just test-dual-mode`. 3.6: plain `arm-zephyr-eabi-gcc` + linker script, `just build-stub`. 3.8: owner runs the test build.

| # | Task | Acceptance |
| --- | --- | --- |
| 3.1 | Left-half layout overlays per §5.2: `central.overlay`, `peripheral.overlay`, each with partitions, `zephyr,code-partition`, `zephyr,settings-partition`, `dual_mode_partition` label. Wire them to the two left targets (shield variant or `EXTRA_DTC_OVERLAY_FILE` via `cmake-args`). **Propose the wiring method first.** | Build logs show `CONFIG_FLASH_LOAD_OFFSET=0x28000` (central) and `0x8C000` (peripheral); both link inside their partitions |
| 3.2 | `config/dual-mode/` skeleton wired through the `config/` module (§5.9): Kconfig symbols (§5.5), CMake, bindings `zmk,dual-mode` and `zmk,behavior-dual-mode` in `config/dts/bindings/`. No logic yet. | Module builds into all four targets with `CONFIG_ZMK_DUAL_MODE=y` |
| 3.3 | Mode store: read/write the §5.4 record through `flash_area_*`; STANDALONE default | Unit-style check: a `native_sim` or host test of encode/decode/defaults, or a reviewed pure function if no test harness. **Propose the test approach first.** |
| 3.4 | `&dual_mode` behavior: `EVENT_SOURCE` locality, toggle + cold reboot when store enabled, no-op otherwise (model on `behavior_reset.c`) | Builds on all targets; dongle and right builds have the store disabled |
| 3.5 | Power-on override listener (§5.5): boot window, hold time, left-half `BUILD_ASSERT` | A right-half position in `override-key-position` fails the build with a clear message |
| 3.5a | Dongle-mode left screen per §5.10: layer relay (C7a) in `config/dual-mode/`, then the nice-view-custom diff (C7b) proposed to the owner. **Needs owner approval of §5.10 first.** | Dongle and left peripheral build with relay and display on; right build unchanged in size; nice-view-custom still builds with the option off |
| 3.6 | Boot stub `stub/` (§5.3): ≤ 4 KiB at `0x26000`, validation + fallback to central, no flash writes, no `GPREGRET`. **Propose build method (plain `arm-zephyr-eabi-gcc` + linker script vs. Zephyr minimal app) first.** | `size` shows ≤ 4096 B; disassembly reviewed for the jump sequence |
| 3.7 | Packer `scripts/pack_left.py` + `just pack-left`: merge stub hex + central hex + peripheral hex (intelhex), refuse overlaps, emit UF2s with family `0xADA52840` via Zephyr's `scripts/build/uf2conv.py`: the update file and the init file (§5.4). Input hexes are each build's `zephyr/zmk.hex` | Outputs `firmware/corne_left_dual.uf2` and `firmware/corne_left_dual_init.uf2`; script prints the address map and fails on overlap; the update file has no block in `0x27000–0x28000` or `0xE4000–0xF4000`; the init file covers both ranges with `0xFF` |
| 3.8 | Right half: add `zmk-multi-dongle` to `west.yml` (pinned SHA), config per §5.7. **First verify it builds on ZMK `main`; report before wiring.** | Right builds; if incompatible, stop and propose the fallback |
| 3.9 | Keymap: `dual_mode_config` node, behavior dtsi include, `&dual_mode` on a left-half SYS key. **Ask the owner which override key and which SYS key.** | keymap-drawer still renders |
| 3.10 | README: modes, switching, override, recovery (`corne_left_dual_init.uf2` for the left half; `settings_reset` only for dongle and right; double-tap reset to bootloader), rollback (flash the saved single-image UF2 from 2.0) | — |

**CHECKPOINT 3.** Owner runs `settings_reset` on the dongle and right, flashes `corne_left_dual_init.uf2` (first install), then the dongle and right firmware, and tests this matrix:

| Test | Expected |
| --- | --- |
| First power-on after the init UF2 | Standalone (no valid record) |
| `&dual_mode` in standalone | Reboots into dongle mode; dongle shows both halves connected |
| `&dual_mode` in dongle mode | Reboots into standalone |
| Override key held at power-on in dongle mode | Standalone |
| Power cycle | Mode persists |
| Reflash `corne_left_dual.uf2` (update file) | Mode and bonds kept |
| Standalone with the dongle unplugged | Right half joins the left; BT profiles work |

**Checkpoint 3 result (Nov 28): all tests pass** on the owner's hardware, after three fixes found during testing:
1. The left nice!nano's bootloader 0.5.0 only writes UF2 blocks below `0xAD000`; updated to 0.11.0 (limit `0xEA000`). Init now writes an INIT record and the central image wipes settings at boot; the packer refuses blocks at or above `0xEA000` (SPEC §6.1).
2. Behavior node names must be ≤ 8 characters for the BLE split protocol (`dual_mode` arrived as `dual_mod`); renamed to `dualmode`, with a `BUILD_ASSERT` (SPEC §5.5).
3. The `&dual_mode` toggle runs on the system work queue and ignores presses in the first 2 s after boot.

Open after Phase 3, all done Nov 28: stub image checksum (§6.1 item 4: manifest + CRC32, falls back to central); CI packing (`pack-left` job in `.github/workflows/build.yml`, unverified until the first push).

## Phase 4 — Prospector + second dongle

Only if the owner orders a Prospector. Owner guide: `PROSPECTOR.md`. Design: SPEC §5.11. Branch: `dual-mode/phase-4`.

Goal: the Prospector becomes a second dongle next to the nice!nano. Both halves remember both dongles, so the owner can swap them without re-pairing. Standalone is unchanged.

| # | Task | Acceptance |
| --- | --- | --- |
| 4.1 | `config/west.yml`: add remote `carrefinho` and project `prospector-zmk-module` pinned to `ed98221` (tip of `feat/new-status-screens`, checked Nov 28; `main` is ZMK v0.3 only). Read the module's CMake/Kconfig before building, as for zmk-multi-dongle. Its top-level `CMakeLists.txt` calls `zephyr_library()` outside its shield guard, and the Justfile passes every west project as `ZMK_EXTRA_MODULES`, so it is part of every build | `just update` fetches it at `ed98221`. Both halves and the nice!nano dongle build with unchanged flash sizes |
| 4.2 | Move `CONFIG_ZMK_DISPLAY=n` from `config/corne_dongle.conf` to a new `config/corne_dongle_nice_nano.conf`. ZMK loads `<shield>_<board>.conf` after `corne.conf` (load order verified Nov 28), so the nice!nano dongle still has no display and the Prospector build keeps `corne.conf`'s display settings. Anything left in `corne_dongle.conf` still loads last and wins on both dongles. Update SPEC §5.6, which still says `corne_dongle.conf` sets it | nice!nano dongle: `CONFIG_ZMK_DISPLAY` not set, flash size unchanged (243,136 B) |
| 4.3 | `build.yaml`: add `board: xiao_ble//zmk`, `shield: corne_dongle prospector_adapter`, `artifact-name: corne_dongle-prospector`. Keep the nice!nano dongle target | Builds locally and in CI. Report FLASH, RAM and the **highest UF2 address**. XIAO app area starts at `0x27000`; the spike (544,488 B, RAM 88%, before our dongle code; module/ZMK SHAs not recorded) ended at `0xABEE8`. Require the end below `0xAD000` unless the owner's `INFO_UF2.TXT` shows bootloader ≥ 0.7.0 (limit `0xEA000`, SPEC §6.1). `CONFIG_ZMK_DUAL_MODE_LAYER_RELAY=y`, `CONFIG_ZMK_DUAL_MODE_HANDOFF_PAUSE_S=15`, store off. On `region 'RAM' overflowed`: `CONFIG_LV_Z_VDB_SIZE=25` in a new `config/corne_dongle_xiao_ble.conf` |
| 4.4 | Prospector screen on idle: it never blanks today, because `CONFIG_ZMK_DISPLAY_BLANK_ON_IDLE` defaults to y only for SSD1306 (`zmk/app/src/display/Kconfig`) and the module has no idle handling; the light sensor only dims it. **Ask the owner** whether to set `CONFIG_ZMK_DISPLAY_BLANK_ON_IDLE=y` (blanks after `CONFIG_ZMK_IDLE_TIMEOUT`, 30 s from `corne.conf`) in `corne_dongle_xiao_ble.conf`. Also fix the misleading `# Display timer` comment in `corne.conf` | Owner's answer recorded here |
| 4.5 | Multi-dongle pairing. `config/corne_left_dual_peripheral.conf`: `CONFIG_ZMK_SPLIT_BLE_ANY_CENTRAL=y`, `CONFIG_BT_MAX_PAIRED=2`. `config/corne_right.conf`: `CONFIG_BT_MAX_PAIRED=3`. `BT_MAX_CONN` stays 1 on both halves. **Ask the owner** whether to also set `CONFIG_BT_SMP_ALLOW_UNAUTH_OVERWRITE=y` on both halves: without it a half refuses to re-pair with a dongle that was reset, so recovering from a wrong pairing order means clearing the half (SPEC §5.11). The trade-off is that any device presenting that dongle's address can replace its bond | Left peripheral image still links inside its partition (333,680 B now, partition 360,448 B; the right image grew 2,264 B between Phase 1 and now, partly from zmk-multi-dongle). `.config` shows `ANY_CENTRAL=y` + `MAX_PAIRED=2` (left peripheral) and `MAX_PAIRED=3` (right). The standalone image is unchanged |
| 4.6 | Layer names for the Prospector screen: `ZMK_LAYER()` (zmk-helpers) already sets `display-name` on every layer. Verify in the dongle's `zephyr.dts`; no keymap change expected | Every layer node has `display-name` |
| 4.7 | README: short "Second dongle / Prospector" section pointing to `PROSPECTOR.md`; replace the "(planned)" wording. Add a separate no-screen fallback target to the docs (`corne_dongle` on `xiao_ble//zmk` with `cmake-args: -DCONFIG_ZMK_DISPLAY=n`; it can't go in `corne_dongle_xiao_ble.conf`, which also applies to the Prospector build) | — |
| 4.8 | Optional, owner approval first: fork `prospector-zmk-module` for a custom layout (`src/layouts/<name>/` + Kconfig choice + CMake branch) | — |

**CHECKPOINT 4a (before the Prospector, nice!nano only).** Owner flashes the left update file and the new right firmware, then checks dongle mode with the nice!nano: typing, left-screen layer, `&dual_mode` both ways, standalone. This is a regression check for 4.5. Existing pairings must survive.

**CHECKPOINT 4b (Prospector).** First the owner reads the Prospector's `INFO_UF2.TXT` (bootloader version, see 4.3). Then, in this order, so the Prospector can only see the left half first (a new central saves its slots in the order it first sees advertising halves, and the battery widget follows that):
1. Unplug the nice!nano and **turn the right half off**.
2. Put the left half in dongle mode (`&dual_mode`). The right half is off, so nothing can race.
3. Flash `corne_dongle-prospector.uf2`, plug the Prospector in, and wait until it shows the left half.
4. Turn the right half on.

A wrong order can only be fixed by resetting the Prospector and clearing the right half, unless 4.5 enabled `BT_SMP_ALLOW_UNAUTH_OVERWRITE`. Test:

| Test | Expected |
| --- | --- |
| Typing through the Prospector | works |
| Prospector screen | layer name, both batteries in the order left, right |
| Left screen in dongle mode | dongle icon + layer |
| `&dual_mode` both ways | switches; with the Prospector plugged in, the right half joins the left within ~15 s |
| Swap back to the nice!nano (Prospector unplugged) | both halves reconnect without re-pairing |
| Swap to the Prospector again | both halves reconnect without re-pairing |

Known upstream issue: ZMK #3156 (a half may stop registering keys after connecting; reset it).

## Phase 5 — polish (each item needs owner approval first)

- Show mode on the nice!view (nice-view-custom). Done without module changes (Nov 28): the dongle-mode image sets `CONFIG_NICE_VIEW_CUSTOM_PERIPHERAL_LABEL="DONGLE"` in `config/corne_left_dual_peripheral.conf`; standalone shows the central screen (BT profiles + layer).
- Mitigate the right-half central race (§5.7). Done (Nov 28): the dongle lets go of both halves for 15 s after forwarding `&dual_mode`. Verified on hardware Nov 28: the right half follows the left into standalone.
- Right half shows dongle vs. left half (§5.10, branch `dual-mode/right-dongle-indicator` + nice-view-custom `peripheral-dongle-detect`). Verified on hardware Nov 28: dongle icon + layer on the dongle, Bluetooth icon on the left half.
- `keymap-drawer` label for `&dual_mode`. Done (Nov 28): "Dongle ⇄ BT".

## Reference commands (inside `nix develop`)

```bash
just init                      # first time
just build corne_dongle        # by expression; see `just list`
just build corne_left
just pack-left                 # Phase 3+
```

`FLASH:` / `RAM:` lines are printed by the linker at the end of each `west build`.

Phase 1 sizes were measured with `west build -p -s zmk/app -b nice_nano//zmk -- -DSHIELD="corne_left;nice_view_adapter;nice_view_custom" -DZMK_CONFIG=$PWD/config -DZMK_EXTRA_MODULES="…"`, adding `-DCONFIG_ZMK_SPLIT_ROLE_CENTRAL=n` for the peripheral.
