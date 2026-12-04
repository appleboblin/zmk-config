# Corne dual-mode — implementation plan

Read `SPEC.md` first. Section numbers (§) refer to it.

## Status (Nov 30, 2026)

| Phase | What | Status |
| --- | --- | --- |
| 1 | Size spike | done |
| 2 | Stock dongle test | done; owner traced part of the drops to a USB cable |
| 3 | Dual-role left half | done; all Checkpoint 3 tests pass on hardware |
| 4 | Second dongle (XIAO screen dongle) + two-dongle pairing | 4.2 and 4.5 done Nov 30, Checkpoint 4a pending; screen work in `docs/term-screen/` |
| 5 | Polish | done and verified on hardware: mode on the nice!view, right-half race, keymap-drawer label, right-half dongle/left indicator |
| 6 | Standalone module `zmk-dual-mode` (SPEC §11) | stage 1 (6.1–6.3) done Nov 30, every image unchanged; stage 2 (6.4–6.7) done Nov 30, images unchanged; Checkpoint 6b reported; 6.10 done, and the rest of stage 3 (6.8, 6.9) continues in zmk-dual-mode `docs/PLAN.md`. Comes before term PLAN Phase 4 |

Also done after Checkpoint 3: stub CRC check, CI packing (unverified until the first push), README rewrite.

**Merged Dec 1, waiting for a hardware check:** zmk-dual-mode #14 (module PLAN 6.12, pinned at `5b1efe8`: the mode page is a log of records, so it wears about 512 times slower; `scripts/dump_mode.py` checks it on hardware) and zmk-config #39 (the halves at the default 0 dBm transmit power). Flash the left half with `corne_left_dual.uf2` (keeps mode and bonds) and the right half with its usual UF2. Hardware checks: switching still works and each switch adds a record (`dump_mode.py` on `CURRENT.UF2` before and after), and the halves keep their range.

**Waiting for a hardware check (Dec 3): dongles off the Bluetooth list.** The dongles showed up as a second "Corne" in Bluetooth lists. zmk-dual-mode #18 stops them advertising, and zmk-config #47 names them "Corne Dongle". `west.yml` doesn't pin #18 yet, so a plain `just build` makes dongles that still advertise. To build with it:

```bash
# zmk-dual-mode: the branch, or main once #18 is merged
git clone -b dual-mode/dongle-advertising https://github.com/appleboblin/zmk-dual-mode ~/github/zmk-dual-mode
# (already cloned: git fetch, then git switch dual-mode/dongle-advertising)

# zmk-config: the branch, or main once #47 is merged
cd ~/github/zmk-config
git fetch
git switch dongle-name
nix develop
just update   # new clone: just init
DUAL_MODE_DIR=~/github/zmk-dual-mode just build dual_mode_dongle

# Must print a line for each dongle; "is not set" means advertising is off
grep DONGLE_ADVERTISING .build/dual_mode_dongle*/zephyr/.config
```

Flash only the dongles (`dual_mode_dongle-nice_nano.uf2`, `dual_mode_dongle+term_screen-xiao_ble.uf2`); the halves don't change. Then check:

- In dongle mode, a phone's Bluetooth scan shows no new "Corne" or "Corne Dongle".
- Both halves reconnect to the dongle and type.
- In standalone mode the left half still connects over Bluetooth as "Corne".

After #18 is merged: move the `west.yml` pin and add `CONFIG_ZMK_DUAL_MODE_DONGLE_ADVERTISING` (default `n`; `y` turns advertising back on) to the README's settings table. With the older pin, setting it breaks the build.

## Rules for agents

1. The design in `SPEC.md` is approved. Do not change a locked decision (§2) or the flash layout (§5.2) without asking.
2. Anything the spec leaves open (naming inside a file, helper structure, error-handling detail): **propose options with a recommendation and wait for approval** before writing it. The owner works from their own drafts and pseudocode. Prefer small diffs to wholesale rewrites.
3. Stop at every **CHECKPOINT** and report: what changed, build output (flash sizes), anything unverified.
4. Never flash hardware or ask for flashing as part of a task. The owner flashes and reports back.
5. Do not modify `zmk/`, `zephyr/`, `modules/` (west-managed), or `keymap-drawer/` output by hand.
6. Every task that touches firmware must end with `just build <target>` succeeding inside `nix develop`. Report `FLASH:` / `RAM:` lines. The stub (3.6) and packer (3.7) have their own checks.
7. One PR per phase, from a branch such as `dual-mode/phase-N`. PRs are squash-merged with plain-language titles and descriptions (see `CLAUDE.md`).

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

## Phase 4 — second dongle (XIAO screen dongle)

Owner guide: `SECOND-DONGLE.md`. Design: SPEC §5.11. Merged in #10.

Goal: a XIAO nRF52840 with a Waveshare 1.69" screen becomes a second dongle next to the nice!nano. Both halves remember both dongles, so the owner can swap them without re-pairing. Standalone is unchanged.

Replanned Nov 30: the dongle runs `term_screen`, a fork of YADS, instead of the Prospector module. Its design, the XIAO build target and the screen work are in `docs/term-screen/SPEC.md` and `docs/term-screen/PLAN.md` (term PLAN 0.3, 0.4, 6.1). This phase only covers what both dongles need from this repo.

| # | Task | Status |
| --- | --- | --- |
| 4.1 | ~~Prospector module in `west.yml`~~ | Dropped Nov 30; YADS fork goes in through term PLAN 0.3/6.1 |
| 4.2 | Move `CONFIG_ZMK_DISPLAY=n` from `config/corne_dongle.conf` to a new `config/corne_dongle_nice_nano.conf`. ZMK loads `<shield>_<board>.conf` only for that board, so the nice!nano dongle keeps no display and the XIAO build keeps `corne.conf`'s `ZMK_DISPLAY=y`. Anything left in `corne_dongle.conf` still loads last and wins on both dongles | Done Nov 30. nice!nano dongle: `CONFIG_ZMK_DISPLAY` not set, 242,792 B before and after |
| 4.3 | ~~XIAO build target~~ | Moved to term PLAN 0.4, including the bootloader end-address check (SPEC §5.11) |
| 4.4 | ~~Idle blanking for the Prospector~~ | Dropped: YADS has its own idle timeout (term SPEC §8.4) |
| 4.5 | Multi-dongle pairing. `config/corne_left_dual_peripheral.conf`: `CONFIG_ZMK_SPLIT_BLE_ANY_CENTRAL=y`, `CONFIG_BT_MAX_PAIRED=2`. `config/corne_right.conf`: `CONFIG_BT_MAX_PAIRED=3`. `BT_MAX_CONN` stays 1 on both halves. Owner decision Nov 30: `CONFIG_BT_SMP_ALLOW_UNAUTH_OVERWRITE` stays **off** | Done Nov 30. Left peripheral 335,988 B (was 334,136 B; partition 360,448 B). Right 335,108 B (was 335,316 B). Left central unchanged (386,832 B). `.config`: `ANY_CENTRAL=y`, `MAX_PAIRED=2` (left peripheral), `MAX_PAIRED=3` (right), `BT_MAX_CONN=1` on both |
| 4.6 | ~~Layer `display-name`s~~ | Dropped: term_screen uses `zmk_keymap_layer_name()` (term SPEC I6) |
| 4.7 | README: short "Second dongle" section pointing to `SECOND-DONGLE.md` | — |
| 4.8 | ~~Fork the Prospector module~~ | Dropped: that fork is now `zmk-term-screen` |

**CHECKPOINT 4a (now, nice!nano only).** Owner flashes the left update file (`corne_left_dual.uf2`) and the new right firmware, then checks dongle mode with the nice!nano: typing, left-screen layer, `&dual_mode` both ways, standalone. Regression check for 4.5; existing pairings must survive. The nice!nano dongle needs no reflash (unchanged).

**CHECKPOINT 4b (XIAO dongle, after term PLAN Checkpoint 0).** First the owner reads the XIAO's `INFO_UF2.TXT` (bootloader version, SPEC §5.11). Pair in this order:
1. Unplug the nice!nano and **turn the right half off**.
2. Put the left half in dongle mode (`&dual_mode`). The right half is off, so nothing can race.
3. Flash the XIAO dongle, plug it in, and wait until it shows the left half.
4. Turn the right half on.

The order matters less than it did for the Prospector: term_screen learns which half is which from key presses (term SPEC D8). It still keeps stock YADS (term Phase 1) showing the batteries the right way round. A wrong pairing can only be fixed by resetting the XIAO and clearing the half that refuses it (`BT_SMP_ALLOW_UNAUTH_OVERWRITE` is off). Test:

| Test | Expected |
| --- | --- |
| Typing through the XIAO dongle | works |
| Left screen in dongle mode | dongle icon + layer |
| `&dual_mode` both ways | switches; with the XIAO plugged in, the right half joins the left within ~15 s |
| Swap back to the nice!nano (XIAO unplugged) | both halves reconnect without re-pairing |
| Swap to the XIAO again | both halves reconnect without re-pairing |

Known upstream issue: ZMK #3156 (a half may stop registering keys after connecting; reset it).

## Phase 5 — polish (each item needs owner approval first)

- Show mode on the nice!view (nice-view-custom). Done without module changes (Nov 28): the dongle-mode image sets `CONFIG_NICE_VIEW_CUSTOM_PERIPHERAL_LABEL="DONGLE"` in `config/corne_left_dual_peripheral.conf`; standalone shows the central screen (BT profiles + layer).
- Mitigate the right-half central race (§5.7). Done (Nov 28): the dongle lets go of both halves for 15 s after forwarding `&dual_mode`. Verified on hardware Nov 28: the right half follows the left into standalone.
- Right half shows dongle vs. left half (§5.10, branch `dual-mode/right-dongle-indicator` + nice-view-custom `peripheral-dongle-detect`). Verified on hardware Nov 28: dongle icon + layer on the dongle, Bluetooth icon on the left half.
- `keymap-drawer` label for `&dual_mode`. Done (Nov 28): "Dongle ⇄ BT".

## Phase 6 — standalone module `zmk-dual-mode` (SPEC §11)

Goal: dual-mode as a module that works with any split or non-split keyboard (SPEC M5); zmk-config becomes one user of it. Owner decisions Nov 30 (SPEC M1–M4): all of dual-mode moves, the repo is `appleboblin/zmk-dual-mode`, the switching half supports nRF52840 + UF2 bootloader first, and the code moves unchanged before it's made generic. Comes before term PLAN Phase 4.

Rule 7 is per task here, not per phase: one PR per task, in whichever repo the task touches.

**Stage 1 — move (no change to any image)**

| # | Task | Acceptance |
| --- | --- | --- |
| 6.1 | Owner creates the empty repo `appleboblin/zmk-dual-mode` on GitHub | Repo exists with a `main` branch Done Nov 30: public, MIT, squash merges only, `CLAUDE.md` with the same workflow and style (#1) |
| 6.2 | Module repo: copy the files in SPEC §11.1 from zmk-config, add `zephyr/module.yml` (`name: zmk-dual-mode`). Paths inside files that point at zmk-config (comments, `SPEC §` references) say "zmk-config `docs/dual-mode/SPEC.md`" | Host tests (`test-dual-mode`, CRC test) pass from the new location Done Nov 30 (module #2, `55f38cf`): copied from zmk-config `e38d9cd`; only paths changed. Host tests pass; the stub builds byte for byte the same |
| 6.3 | zmk-config: pin `zmk-dual-mode` in `west.yml`, delete the moved files and the `config/` module entry points, point the Justfile and the CI `pack-left` job at the module, add `DUAL_MODE_DIR` | Every target in `build.yaml` builds; `just pack-left` works. Flash sizes match the Nov 30 numbers (PLAN 4.5, term Checkpoint 0/3), and the packed `corne_left_dual.uf2`, the right half and both dongles are byte for byte the same as before the move. Any difference is explained (e.g. a source path compiled into a log string) Done Nov 30. `zmk-dual-mode` is listed first in `west.yml`: listed after the other modules, the dual-mode code linked later and the right half and left peripheral changed byte order (same symbols and sizes) |

**CHECKPOINT 6a.** Report sizes and the byte comparison. If every image matches, nothing needs flashing. CI runs on the PR, but packing is only checked once it's merged.

**Checkpoint 6a report (Nov 30).** Clean builds of `main` and of the 6.3 branch, compared hex for hex: all seven images and both packed left-half files are byte for byte the same, so nothing needs flashing. Sizes: left 386,796 B, left central 386,832 B, left peripheral 335,988 B, right 335,108 B, nice!nano dongle 242,792 B, XIAO dongle 415,028 B, settings_reset 52,508 B; stub 476 B. `.config` differs only in the module symbol (`CONFIG_ZEPHYR_ZMK_DUAL_MODE_MODULE` instead of `…_ZMK_CONFIG_MODULE`). The XIAO is 415,028 B from a clean build of `main` too; term PLAN 3.1's 417,412 B came from an older build folder and doesn't reproduce. Unverified: the CI packing job until the PR runs.

**Stage 2 — generic.** Each task: propose first (rule 2), then one PR in the module and, where needed, one in zmk-config.

| # | Task | Acceptance |
| --- | --- | --- |
| 6.4 | Generic dongle shield (SPEC §11.2). zmk-config moves the Corne layout into its own overlay and copies the settings it needs from `corne.conf` into the dongle conf; `corne_dongle_nice_nano.conf` goes | Both dongles build; their `.config` keeps HKRO, USB wake, TX power, battery fetching, sleep off; the XIAO keeps its display, the nice!nano has none Done Nov 30: shield `dual_mode_dongle` (SPEC M6), module #3 (`8dbcde5`). Both dongles' `.config` differ only in the shield symbol and their images are byte for byte the same as before, so nothing needs reflashing; only the file names change (`dual_mode_dongle-nice_nano.uf2`, `dual_mode_dongle+term_screen-xiao_ble.uf2`). Halves and packed files unchanged |
| 6.5 | Per-board flash layouts and generic `dual_mode_*` switching shields; `nice_nano` and `xiao_ble` layouts. The standalone image may be a non-split keyboard (SPEC M5) | Left images build at the same addresses as SPEC §5.2. A board without a layout fails with a clear message. A non-split example builds both images Done Nov 30 (SPEC §11.2 row C2), module #4 (`b67bdb6`). nice!nano left images and both packed files byte for byte the same as before; `cmake-args` gone from `build.yaml`. Non-split check, build only: REVIUNG41 (nice!nano) and Hummingbird (XIAO) build both images; standalone has no split and the first-install wipe, dongle-mode is a split peripheral. XIAO layout: standalone image at `0x29000` (396 KiB), dongle-mode at `0x8C000`. A XIAO switching part can't be packed until 6.6 |
| 6.6 | Stub and packer take their addresses from the board layout | Packed UF2s for the nice!nano left half match stage 1 byte for byte Done Nov 30 (SPEC §11.2), module #5 (`4917ddd`). The packer is now `scripts/pack.py --board nice_nano --name corne_left_dual`. Stub and both packed files byte for byte the same as before. XIAO check, build only: the Hummingbird test keyboard packs with stub `0x27000`, standalone image `0x29000`. Packing for the wrong board, a node name out of step with the header, and an unknown board each fail with a message |
| 6.7 | Switching-part positions in the `zmk,dual-mode` node; either half can switch, or the whole non-split keyboard | A position outside the list fails the build Done Nov 30 (SPEC §11.2), module #6 (`30d06ed`): `switching-positions`, optional (owner). An override key on the right half fails the build with a message; the non-split test keyboard builds without the list. Every image unchanged |

**CHECKPOINT 6b.** Owner flashes every image and repeats the Checkpoint 3 and 4a tests.

**Checkpoint 6b report (Nov 30).** Stage 2 left every image byte for byte the same as before stage 1: both dongles, both halves, both left-half images, both packed files and the stub (clean builds, compared hex for hex after each of 6.4–6.7). Flashing would install the same firmware, so the Checkpoint 3 and 4a results still hold. Only names changed: the dongle files are now `dual_mode_dongle-nice_nano.uf2` and `dual_mode_dongle+term_screen-xiao_ble.uf2`. Build-only checks: non-split keyboards (REVIUNG41 on a nice!nano, Hummingbird on a XIAO) build both images, and the XIAO one packs. Unverified on hardware: any non-split keyboard and any XIAO switching part (the owner has neither). Owner flashed the test build (`firmware/test-2026-11-30/`) on Nov 30: works so far; the other Checkpoint 3/4a tests not yet repeated.

**Stage 3 — for other people**

| # | Task | Acceptance |
| --- | --- | --- |
| 6.8 | Module README (SPEC §11.3) | — Moved to zmk-dual-mode `docs/PLAN.md` |
| 6.9 | Module CI: host tests, stub, and example builds of a split and a non-split keyboard | Green on `main` Moved to zmk-dual-mode `docs/PLAN.md` |
| 6.10 | Move the general design into the module's `docs/`; this SPEC keeps the Corne-specific parts | Links work both ways Done Nov 30: the general design is zmk-dual-mode `docs/SPEC.md` (§12 maps the old section numbers); the remaining tasks (6.8, 6.9) are in its `docs/PLAN.md`. This SPEC keeps the Corne-specific parts and points there |

Later module work is tracked in zmk-dual-mode `docs/PLAN.md`. The ones that touched this config: 6.11 (Dec 1), one flash layout for every board, which moved the nice!nano layout up 4 KiB. Owner flashed `corne_left_dual_init.uf2` with a settings reset of the right half and the nice!nano dongle, re-paired, and confirmed both modes work as before. Pinned here at `673ecf4`. 6.12 (Dec 1), the mode page as a log of records: pinned at `5b1efe8` (#40); the left half takes it with `corne_left_dual.uf2`, no init flash; not yet tried on hardware.

## Reference commands (inside `nix develop`)

```bash
just init                      # first time
just build dual_mode_dongle    # both dongles; by expression, see `just list`
just build corne_left
just pack-left                 # Phase 3+
```

`FLASH:` / `RAM:` lines are printed by the linker at the end of each `west build`.

Phase 1 sizes were measured with `west build -p -s zmk/app -b nice_nano//zmk -- -DSHIELD="corne_left;nice_view_adapter;nice_view_custom" -DZMK_CONFIG=$PWD/config -DZMK_EXTRA_MODULES="…"`, adding `-DCONFIG_ZMK_SPLIT_ROLE_CENTRAL=n` for the peripheral.
