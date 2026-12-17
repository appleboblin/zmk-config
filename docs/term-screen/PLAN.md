# zmk-term-screen — implementation plan

Read `SPEC.md` first. Section numbers (§) refer to it.

## Status (Dec 16, 2026)

| Phase | What | Status | Needs hardware |
| --- | --- | --- | --- |
| 0 | Fork, dev wiring, stock YADS build, simulator | done Nov 30; Checkpoint 0 report below | no |
| 1 | Stock YADS on the XIAO | Checkpoint 1 passed Dec 16 on the term_screen build, with the 1.69inch LCD Module (24382) (below) | yes |
| 2 | Rename, fonts, palette, static screen | 2.1–2.4 done Nov 30 (checked in the simulator); Checkpoint 2 passed Dec 16 (photos, below); 2.5 needs no change | 2.5 yes; Checkpoint 2 photo yes |
| 3 | Live widgets | 3.1–3.6 done Nov 30 (simulator); Checkpoint 3 partly checked Dec 16 (below) | yes |
| 4 | Side learning, latched NUMPAD, caps word | 4.1–4.3 done Nov 30 (simulator); Checkpoint 4 partly checked Dec 16 (below) | yes |
| 5 | `&dscr` screen controls | 5.1–5.3 done Nov 30 (simulator); 5.4 and 5.5 done Dec 1 (fork #14, #15, simulator); Checkpoint 5 partly checked Dec 16 (below) | yes |
| 6 | zmk-config integration and docs | 6.2 done Nov 30, 6.3 Dec 1 | no |
| 7 | Low priority and stretch | not started | yes |
| 8 | Any keyboard: bar and latch from the keymap, single controller | 8.1 done Nov 30; 8.2, 8.2a, 8.3 Dec 1 (simulator) | yes |
| 9 | Layout for the rounded corners and arm's length | 9.1 and 9.2 done Dec 4 (simulator) | yes |

Phases 0 and 2.1–2.3 can run before the parts arrive.

**Dec 16, the new screen works:**
- The 1.69inch LCD Module (24382), wired per SPEC §3 with pins pushed in, shows the term_screen picture with `firmware/dual_mode_dongle+term_screen-xiao_ble.uf2` (the Dec 14 build from fork #21's pins). Before that it was black with the backlight on: the XIAO still ran a build with the old pins (CS D9, DC D7, RST D3).
- The test files from Dec 14 and stock YADS use the old pins, so Checkpoint 1 can't run stock YADS with this wiring; it runs on the term_screen build instead.
- With the connector by the bezel's dot, the picture needs `DONGLE_SCREEN_FLIPPED=y`; the owner checked a flipped build on the panel (`firmware/test-2026-12-16/`). It's now set for the XIAO in `build.yaml`.
- The wires are soldered straight to the XIAO's pads (no header pins: the case clips in the bare board), and the screen still works.
- Checkpoint 1 so far, on the term_screen build: both halves connect and show their batteries; the layer box follows layer changes; `DSCR_TOG`, `DSCR_DN` and `DSCR_UP` work. Max brightness raised to 100 %, start lowered to 50 % (SPEC §8.3). The screen turns off after the idle timeout and back on with a key press (checked with a 30 s test build, in `firmware/test-2026-12-16/`). Checkpoint 1 passed.
- With the centred bezel's frame on, the frame covers a little of the picture on the left (the cable side). The owner accepts it for now; if it's fixed, measure the lit area's borders on the glass and correct `lit_x` in term-screen-case `hardware.scad`.
- Brightness steps: after going down to 1 %, up runs 11, 21 … 91, 100. The owner chose to snap the steps to multiples of 10, and up from off at the minimum to come back at 1 %: fork #22, checked on the XIAO, merged and pinned Dec 16. Screen keys don't restart the idle countdown: fork issue #23, can wait.

**Dec 16, Checkpoints 2–5 from photos.** Three photos of the assembled dongle (owner's phone, not in the repo): the normal screen, NUMPAD latched, and caps word with Ctrl held. Compared with the fork's simulator screenshots (`docs/screens/`, the layout since fork #17; `renders/` here are older).
- Checkpoint 2 passed: same layout box for box; prompt, `GRAPHITE` and the tmux list fit. The phone overexposed the panel (background bright blue, pastels white), so colours were judged by the owner in person: they look right. `FUNCTION` wasn't shown. 2.5: no change to insets or flip beyond the flip already set.
- Checkpoint 3, seen: halves on (layer name, both batteries, the left one fuller, on the correct sides), `gph*` in the bar, `usb` badge, `CTL` highlighted while held. Not yet checked: OFFLINE at boot, NAV and SYS in the bar, a half turned off, the badge going red.
- Checkpoint 4, seen: NUMPAD latched (peach, lock in the box and `pad` + lock in the bar; the lock looks centred) and caps word (prompt uppercase). Not yet checked: which latch paths (`&sl`, `num_word`, toggle) and that caps word's look ends with it. Side learning: the sides stay correct across power cycles, because ZMK numbers the halves by pairing order (left paired first); the re-pair-right-first test was skipped (owner).
- Checkpoint 5, seen: the three screen keys, the steps, and a brightness key turning an off screen on. Not yet checked: `brightness NN%` in the prompt, a manual off staying off through typing, nothing reaching the host, the keys doing nothing in standalone mode.

**Next session (written Dec 16):**
1. The open items of Checkpoints 3–5 above, as they come up in daily use.
2. The case is being changed for the new screen (term-screen-case #3). Print the bezel only after measuring the screen (its README).

**Dec 14, hardware so far:**
- The XIAO arrived: a nRF52840 **Sense** with UF2 bootloader **0.6.1** (S140 7.3.0). Blocks at or above `0xAD000` would be dropped; the term_screen build ends at `0x8E800`, stock YADS at `0x9AF00`. Not updated: not needed, and a failed update needs SWD.
- The XIAO works as a second dongle without a screen: zmk-config dual-mode Checkpoint 4b passed.
- The Touch LCD (27057) never showed a picture. It was only tested with pins pushed into the XIAO, not soldered. The backlight lit, and a USB-logging build (4 MHz SPI) showed the ST7789 driver starting with no errors and the cursor redrawing every 500 ms, so the firmware side works on hardware. It went back to the seller, so whether the panel or the contacts were at fault is unknown. The XIAO's log comes out on its second USB serial port (interface 03).
- Its cable repeats four colours (blue, yellow, orange, green) for the touch wires; the 24382 has an 8-wire cable.
- The first bezel (touch version) was printed and was too tight: 0.1 mm clearance, sanded to fit. The new design uses 0.3 mm and checks it in `build.sh`.
- Test firmware from that day is in `firmware/test-2026-12-14/`.

**From Dec 1, still true:**
- Once a screen works: Checkpoint 1 (stock YADS on the XIAO, with the power wiring: VCC to 3V3, not yet confirmed), 2.5, and Checkpoints 2–5 (photos, side learning, latched NUMPAD, caps word, `&dscr`), in PLAN order. Every widget has only run in the simulator.
- XIAO RAM is at 89.2 % (233,784 B, Dec 1), close to the ~90 % line; LVGL's heap is 24 KiB and peaks at about 14.3 KB in the simulator. Watch it on hardware.
- Phase 7 (low priority) needs owner approval per item.
- 5.4 (a screen you turned off stays off) and 5.5 (idle timing) are done in the simulator and pinned (`c5d762b`, Dec 1); Checkpoint 5 now also covers them on hardware. Fork #16 (`7f5047c`, Dec 1) only renamed the widgets' `NAME_MAX`/`LINE_MAX`, which clashed with the C library's, to `LAYER_NAME_MAX`, `PROMPT_NAME_MAX` and `PROMPT_LINE_MAX`; the firmware is byte for byte the same, so the pin stays at `c5d762b` until the next screen change.
- Simulator tools: `SIM_PERIPHERALS=1 just sim` draws the one-battery screen; `SIM_DUMP_STEP=N` plus the fork's `sim/frame_to_png.py` makes a screenshot; per-step screen checksums in the log prove a change didn't move pixels (fork `sim/README.md`).

## Rules for agents

1. The design in `SPEC.md` is approved. Do not change a locked decision (§1), the palette (§4), the fonts (§5) or the layout (§6) without asking.
2. Anything the spec leaves open (file names, helper structure, error handling, how to wire a build): **propose options with a recommendation and wait for approval** before writing it. The owner works from their own drafts and pseudocode. Prefer small diffs to wholesale rewrites.
3. Stop at every **CHECKPOINT** and report: what changed, build output (`FLASH:` / `RAM:`), anything unverified.
4. Never flash hardware or ask for flashing as part of a task. The owner flashes and reports back.
5. No patches to `zmk/` or `zephyr/` (SPEC D3). Do not edit west-managed `modules/`.
6. Firmware builds run in the zmk-config workspace inside `nix develop` with `just build <target>`. Every firmware task ends with a successful build of the XIAO dongle target; tasks that touch the keymap or `&dscr` also build left central, left peripheral, right and the nice!nano dongle.
7. One PR per task, from a branch such as `term-screen/N.M-<name>`, in this repo and in zmk-config. PRs are squash-merged with plain-language titles and descriptions (see each repo's `AGENTS.md`). Phases 0 and 2 were one PR per phase.
8. When hardware results change a number in the spec (corner radius, offsets, brightness), update `SPEC.md` in the same branch and say so in the checkpoint report.

## Phase 0 — fork and build (no hardware)

Goal: stock YADS builds for the Corne XIAO dongle inside zmk-config, with sizes known.

| # | Task | Acceptance |
| --- | --- | --- |
| 0.1 | Owner forks `janpfischer/zmk-dongle-screen`, renames it `zmk-term-screen`, makes `main` track `upgrade-4.1` at a chosen commit | Done Nov 30: `main` = `a8cec26`, recorded in SPEC D1 |
| 0.2 | Add `docs/SPEC.md`, `docs/PLAN.md`, `AGENTS.md` ("follow docs/PLAN.md and docs/SPEC.md", with `CLAUDE.md` importing it), font license placeholder. Until then they live in zmk-config `docs/term-screen/`; move them (with `renders/`) and leave a link | Files on `main` |
| 0.3 | Dev wiring in zmk-config: how the local fork gets into builds. **Propose first:** (a) `west.yml` entry on a branch pointing at the fork, or (b) a Justfile option passing `-DZMK_EXTRA_MODULES=<local path>` so uncommitted fork changes build without pushing | Done Nov 30, owner chose (b): `west.yml` pins the fork (CI); `TERM_SCREEN_DIR=<path> just build …` swaps in a local checkout (an environment variable, because `just build` runs nested `just` calls). Documented in the zmk-config README. 6.1 only moves the pin |
| 0.4 | zmk-config (PR #11): `build.yaml` target `xiao_ble//zmk` + `corne_dongle dongle_screen` (stock YADS shield name). The display stays off for the nice!nano through `corne_dongle_nice_nano.conf` (SPEC I3); don't touch `corne_dongle.conf` | XIAO target builds; nice!nano `corne_dongle` still builds and has no display (`CONFIG_ZMK_DISPLAY` not set in its `.config`). The nice!nano dongle and both halves keep their flash sizes with the module added (SPEC I9; Nov 30 sizes: dongle 242,792 B, right 335,108 B, left peripheral 335,988 B, left central 386,832 B). Report the XIAO image's **highest UF2 address**: it must end below `0xAD000` unless the owner's `INFO_UF2.TXT` shows bootloader ≥ 0.7.0 (zmk-config SPEC §5.11) |
| 0.5 | Desktop simulator: the screen firmware on `native_sim//zmk_display_testing` in an SDL window (280×240 at 3×), so Phases 2–3 can be checked against `renders/` without hardware. Fork `sim/` (separate module: overlay, conf, Corne layer-name keymap, BLE/USB/battery stand-ins with fake data on a 2 s loop); zmk-config `just sim` + SDL2/pkg-config in `flake.nix`. Can't check: panel colours, corner radius, backlight, pairing, XIAO RAM/flash | Done Nov 30 (owner approved). `just sim` builds and runs from the pin and from `TERM_SCREEN_DIR`; owner saw the window live. Opens through XWayland: SDL's native Wayland window fails here (no Vulkan). Firmware images unchanged by it |

**Checkpoint 0 report (Nov 30).** Target `xiao_ble//zmk` + `corne_dongle dongle_screen`, `just build xiao_ble`, artifact `corne_dongle+dongle_screen-xiao_ble.uf2`. Fork at `bf70061` (base `a8cec26` + NULL-event and `<stdio.h>` fixes found by the simulator, +16 B). FLASH 476,084 B (476,068 B at `a8cec26`), RAM 227,896 B (86.94%). UF2 `0x27000`–`0x9B400`, 72,704 B below the old-bootloader limit `0xAD000`. YADS sets `CONFIG_LV_Z_VDB_SIZE=50`, not 100 as noted below, and RAM is under 90%, so no buffer change for now. `.config`: `ZMK_DISPLAY=y`, `SHIELD_DONGLE_SCREEN=y`, layer relay on, hand-off 15 s, sleep off, battery fetching on. Module present, other images unchanged: nice!nano dongle 242,792 B (no display), right 335,108 B, left central 386,832 B, left peripheral 335,988 B, settings_reset 52,508 B. New warning from YADS only: `output_status.c:73` doesn't handle `ZMK_TRANSPORT_NONE` (`-Wswitch`); its widget is replaced in Phase 3. Unverified: CI build, hardware.

**CHECKPOINT 0.** Report `FLASH:` / `RAM:` and the highest UF2 address for the XIAO dongle. RAM is the number to watch: YADS uses a full-screen LVGL buffer (`LV_Z_VDB_SIZE=100`, ~134 KB). If RAM is above ~90 %, propose a smaller buffer before Phase 2.

## Phase 1 — stock YADS on the XIAO (hardware)

Goal: prove the wiring, panel and pairing before changing any code.

| # | Task | Acceptance |
| --- | --- | --- |
| 1.1 | Owner wires XIAO ↔ screen per SPEC §3 (touch pins cut) | — |
| 1.2 | Corner test pattern: a throwaway build or Kconfig flag in the fork that draws 1 px outlines inset 0/10/20/30 px and a grid. **Propose the method first** (keep it out of the final shield) | Build produces a UF2 |
| 1.3 | Flashing order note for the owner: `settings_reset` on dongle → XIAO dongle → pair halves in dongle mode (left first, right half off until the left has paired) | In zmk-config `docs/dual-mode/SECOND-DONGLE.md` (written Nov 30; check it still matches) |

**CHECKPOINT 1.** Owner flashes and reports:

| Test | Expected |
| --- | --- |
| Screen lights and shows YADS | Status screen visible, landscape |
| Both halves connect | Batteries for both halves |
| Layer change | YADS layer widget updates |
| Brightness | Backlight dims (confirms BL on a PWM pin) |
| Idle | Screen turns off after the YADS timeout, wakes on a key |
| Test pattern | Owner reports the smallest inset fully visible in each corner, and which way the screen must flip for the case |

Results go into SPEC §3 (safe area, flip) and §11 checkboxes.

## Phase 2 — rename and look

| # | Task | Acceptance |
| --- | --- | --- |
| 2.1 | Rename shield `dongle_screen` → `term_screen` and its Kconfig/DT symbols; keep YADS behavior unchanged. **Propose which YADS symbols keep their names** (e.g. `DONGLE_SCREEN_IDLE_TIMEOUT_S`) vs. get a `TERM_SCREEN_` prefix | zmk-config `build.yaml` uses `term_screen`; firmware behaves like Phase 1 Done Nov 30: shield, `SHIELD_TERM_SCREEN` and module renamed; `DONGLE_SCREEN_*` options keep their names (owner). Same 476,084 B as before |
| 2.2 | Font generation: script that runs `lv_font_conv` for the four fonts in SPEC §5 (ranges, 4 bpp), plus Meslo and Nerd Fonts license files. **Propose how the tool runs** (`npx` in the nix shell, a pinned npm package, or a flake output) | Re-running the script reproduces the committed `.c` files byte for byte; total font flash reported Done Nov 30: fork `scripts/gen_fonts.sh`; `lv_font_conv` 1.5.3 and `nerd-fonts.meslo-lg` 3.4.0 from zmk-config's flake (`TERM_SCREEN_MESLO_DIR`). Reproduces byte for byte; headers carry no machine paths. Fonts 20,584 B (12 px 3,486, 14 px 4,265, 40 px 12,143, bold 690). Licences in `src/fonts/` plus a Font Awesome CC BY 4.0 note for the lock (SPEC §5 doesn't list it) |
| 2.3 | Palette header with the SPEC §4 colors as named constants | Used by 2.4; no raw hex elsewhere Done Nov 30: `include/term_screen/palette.h`, `TS_*` by Catppuccin name (owner) |
| 2.4 | Static screen: replace the YADS layout with §6 boxes and §7 text, filled with the fixed values of the final render's state 1 (Graphite, 82 % / 43 %, `SFT`). No live data yet | Builds Done Nov 30, in the simulator: one file per widget (owner) + `widgets/common.c` (coloured runs as LVGL spangroups placed by cap-height centre, titled panels). Matches `renders/1-normal.png` vertically to the pixel. YADS widgets, fonts and their Kconfig options removed |
| 2.5 | Apply Phase 1 results: corner insets, flip | SPEC updated if numbers changed |

**Checkpoint 2 report, simulator part (Nov 30).** Fork `38de5c8`. XIAO: FLASH 413,644 B (−62,440 B vs stock YADS), RAM 224,568 B (85.67%), UF2 ends `0x8C000`. nice!nano dongle and both halves unchanged. Findings:
- LVGL rounds each glyph advance to whole pixels: 14 px Meslo is 8 px per character (not 8.4), 12 px is 7 (not 7.2). Text runs are narrower than in `renders/` (−4 px across a battery bar, −6 px across the mods row); the device will look like the simulator. The 30-character prompt is 240 px, not 252 (SPEC §5 width budget).
- LVGL truncates to RGB565 (`lv_color_to_u16`), so base, crust, subtext1 and yellow are one step below SPEC §4's rounded values. Noted in `palette.h`; hex unchanged.
- The simulator first showed base as green: `sim.conf` turned the byte swap off. LVGL 9 still applies `LV_COLOR_16_SWAP` (v8 compatibility), and SDL's `RGB_565` reads big-endian, so the simulator now uses the panel's byte order.
- YADS's battery widget woke the screen when a half reconnected (`brightness_wake_screen_on_reconnect`). It went with the widget; 3.4 must call it again.
- `ZMK_WPM`, Montserrat 40 and canvas are still on in the XIAO build, from zmk-config's shared `corne.conf` (nice!view settings). Possible flash/RAM trim later in a `corne_dongle_xiao_ble.conf`.

**CHECKPOINT 2.** Owner flashes and sends a photo next to the render. Review: text fits (prompt, `GRAPHITE`, `FUNCTION`), alignment, colors on the real panel (crust vs base), default brightness. Adjust numbers in SPEC before Phase 3.

## Phase 3 — live widgets

One task per widget; each ends with a build and a short note of what it subscribes to.

| # | Task | Acceptance |
| --- | --- | --- |
| 3.1 | W1 prompt (§7.1): host from `CONFIG_ZMK_KEYBOARD_NAME` (lowercased, spaces → `-`), custom host string, host on/off, optional user; 16-character check with build warning; cursor blink 500 ms paused while the screen is off | Done Nov 30 (fork `ce371d3`), with 3.6 in one PR. All four §7.1 rows checked in the simulator; `appleboblin` + `mycorne-keyboard` shows `appleboblin@myco…` and CMake warns. `…` added to the 14 px font (owner). Blink paused via new `brightness_screen_is_on()`. XIAO 417,412 B (+888) |
| 3.2 | W2 layer box: highest layer name uppercased; OFFLINE when both halves are disconnected (border, title, text red) | Done Nov 30 (fork `f232f89`): connection per slot in `src/halves.c` from battery events (SPEC §8.2). Simulator: OFFLINE at boot, then each layer name in turn; one half dropping keeps the name. XIAO 414,332 B (+688) |
| 3.3 | W6 bar: endpoint-aware badge (§7.5), layer list with base slot, `pad`/`sys` only when active, `*` on the highest, `TERM_SCREEN_SHOW_LOWER_LAYERS` | Done Nov 30 (fork `6e752d7`). Badge shows the output in use (pink), else the preferred one (red), so a fallback to another output is shown truthfully. Simulator: every slot and `*`, `pad`/`sys` appearing, `qwt`, gray while OFFLINE, red badge for a 'host asleep' step; `bleN` needs hardware. XIAO 415,400 B (+1,068) |
| 3.4 | W3/W4 batteries: cells, thresholds, disconnected state; source 0 = left for now. Also call `brightness_wake_screen_on_reconnect()` when a half reconnects (removed with the YADS battery widget in 2.4) | Done Nov 30 (fork `2555641`). Reconnect wake in `halves.c` (once per 0 → >0, whichever listener applies first). Simulator: both `--%` red at boot, 82 % green / 43 % yellow, right half disconnected red, 91 % back (wake logged once), 12 % red. XIAO 416,524 B (+660) |
| 3.5 | W5 mods: uppercase pink active, lowercase gray inactive | Done Nov 30 (fork `ffb21ec`). Reads the HID report in the display callback, after ZMK's own HID listener (listener order is link order). Simulator: SFT, CTL, right shift + GUI, right alt, all four, none. XIAO 415,864 B (+464) |
| 3.6 | `❯` color from connection state (§8.2) | Done Nov 30 with 3.1: `❯` green while both halves are connected (`halves.c`), red otherwise; simulator red at boot and while the right half is gone |

**CHECKPOINT 3.** Owner tests:

| Test | Expected |
| --- | --- |
| Boot, halves off | OFFLINE, red `❯`, both batteries `--%` red |
| Halves on | Layer name, batteries, green `❯` |
| Hold NAV on QWERTY | Box `NAV`; bar `qwt nr nav* fn` |
| FN + NUMROW | Box `SYS`; bar `… sys*`; `nr`/`fn` gray (default) |
| Turn off right half | Right panel red `--%`, red `❯`, layer still shown |
| Hold Shift / Ctrl | `SFT` / `CTL` pink |
| Unplug and replug USB, or sleep the computer | Badge red while inactive, pink after |

## Phase 4 — side learning, latched NUMPAD, caps word

| # | Task | Acceptance |
| --- | --- | --- |
| 4.1 | Side learning per §7.3 / D8. Owner chose (Nov 30): automatic from the physical layout, with an optional `left-positions` list in a `zmk,term-screen` node in the user's keymap | Done Nov 30 (fork #4, `c01f447`). `halves.c` learns the left slot from key presses; the battery panels redraw only when something changed. No zmk-config change: the Corne needs no list. Simulator: a slot-1 left key swaps the panels, a right key doesn't, a slot-0 left key swaps back. Both Corne layouts and every split layout ZMK ships divide evenly. XIAO 415,316 B (+288), RAM unchanged, UF2 ends `0x8C700`; every other image unchanged |
| 4.2 | Held-key counter and latched NUMPAD (§8.1): peach border/title/text, lock as its own label, bar `pad` + lock without `*`. Owner, Nov 30: the latching layer comes from the `zmk,term-screen` node in the keymap (`latch` on the NUMPAD bar slot, using the keymap's `NUMPAD` macro), not a fixed layer 5 | Done Nov 30 (fork #6, `3762eb2`), simulator: NUMPAD with no key held is peach with the lock (box and bar, no `*`), matching `renders/2-numpad-latched.png`; held it stays pink `pad*`; every other scripted step pixel-identical to before. The lock is its own label (`LOCK_DY` in `layer_box.c` to tune on hardware). LVGL's heap ran out at 16 KiB with the lock (peak 14.3 KiB plus fragmentation; it was already 84 % full): raised to 24 KiB (owner). The simulator now logs LVGL heap use per step. XIAO 416,108 B (+868), RAM 233,144 B (88.9 %); every other image unchanged |
| 4.3 | Caps word (§8.5): read `data->active` after position and keycode events; prompt uppercase peach, `❯` keeps its color. Comment in code pointing at SPEC D9 | Done Nov 30 (fork #7, `d907e26`), simulator: caps word turns the prompt uppercase and peach (`CORNE ~ ❯ STATUS`), `❯` stays green; turning it off restores the prompt pixel for pixel; every earlier step unchanged. Reads every caps word instance, in the display callback. XIAO 416,420 B (+312), RAM 233,656 B (89.1 %, +512 for the prompt's two text copies): close to the ~90 % line, so watch RAM in Phase 5 |

**CHECKPOINT 4.** Owner tests:

| Test | Expected |
| --- | --- |
| Re-pair halves right first, then press a left key | Batteries land on the correct sides after the first key press |
| Hold `smart_num` | Box `NUMPAD` pink, bar `pad*` |
| Tap `smart_num` (sticky) | Peach + lock until the next key |
| Double-tap (`num_word`) | Peach + lock while typing digits; back to normal after a non-digit |
| `nmpd` combo (toggle) | Peach + lock until toggled off |
| Caps word | Prompt uppercase peach; ends when caps word ends (including a modifier press, per PR #1451 config) |
| Lock glyph | Vertically centered in the box and the bar; owner reports any offset to tune |

## Phase 5 — `&dscr` screen controls

| # | Task | Acceptance |
| --- | --- | --- |
| 5.1 | Behavior `&dscr` (node `dscr`, ≤ 8 characters, `#binding-cells = <1>`, `DSCR_TOG`/`DSCR_DN`/`DSCR_UP`), locality central; compiled whenever the module is present, no-op without `term_screen`. **Propose how it reaches the YADS brightness/toggle code** (direct call vs. an internal event) | Builds in all five images (left central, left peripheral, right, nice!nano dongle, XIAO dongle); left images still fit their partitions (SPEC zmk-config §5.2) Done Nov 30 (fork #8, `836bb32`), direct call (owner). Builds in all five images, each 80–128 B larger, RAM unchanged; left central 386,916 B of 409,600, left peripheral 336,084 B of 360,448. Simulator: toggle off (0 %) and on (80 %), down to 70 %, up to 80 %; the picture unchanged, as it should be (no backlight in the simulator) |
| 5.2 | Brightness feedback `brightness NN%` (or `bri NN%` when the line is too long) for 1.5 s (§7.1, §8.3) | Both forms tested by setting a long user Done Nov 30 (fork #9, `1a47a23`), simulator: `corne ~ ❯ brightness 70%` for 1.5 s after a step, then `status` again; with user `appleboblin` (37 characters) `bri 70%`. Uppercase in caps word. No new screen objects (the command text changes on ZMK's display work queue); LVGL heap peak unchanged; the simulator now also takes a checksum 1 s into each step. XIAO 417,096 B (+548), RAM unchanged (89.1 %); other images unchanged |
| 5.3 | zmk-config: SYS RM0/RM1/RM2 bindings; keymap-drawer labels. **Ask the owner for the labels** | keymap-drawer renders Done Nov 30: `&dscr DSCR_TOG` / `DSCR_DN` / `DSCR_UP` on SYS RM0–RM2; keymap-drawer labels `Scr`, `Bri−`, `Bri+` (owner) |
| 5.4 | A screen turned off stays off (§8.3, §8.4). Found Dec 1: the idle thread cleared YADS's `off_through_modifier` after the 600 s timeout, so the next key press (or a half reconnecting) turned a manually-off screen back on; a brightness key while off lit the backlight while the code still counted the screen as off; and turning the screen back on didn't restart the idle countdown | Done Dec 1 (fork #14, `d9e32e5`). Owner chose: the flag stays set (option A), so RM0-off or RM1 below the minimum lasts until RM0, a brightness key (which turns the screen on at the new level) or a dongle reset; typing, the idle timeout and a reconnect don't undo it. Simulator, 3 s idle timeout and a test script (not committed), old against new: typing after the timeout and a reconnect stay at 0 % (old: back to 80 %), RM1 while off gives 70 % (old: 0 %), then it times out again. XIAO 417,096 B (−16), RAM unchanged; other images unchanged |
| 5.5 | Idle timing gaps (owner approved Dec 1, a separate PR from 5.4): `last_activity` was 64-bit, written by the key listener and read by the idle thread in two accesses on this CPU; a wake (`k_wakeup()`) just before the thread went to sleep was lost | Done Dec 1 (fork #15, `c5d762b`, with `main` merged in after #14): `last_activity` is an `atomic_t` from `k_uptime_get_32()`, read before the clock and subtracted unsigned (right across the 49.7-day wrap); the thread waits on a semaphore. Simulator: every screen checksum matches `main`, and the idle test script gives the same brightness sequence as `main`. After the merge the same checks pass against `main`. XIAO 417,136 B (+40 on 5.4), RAM 233,784 B (89.2 %, unchanged); other images unchanged |

**CHECKPOINT 5.** Owner tests: RM0 toggles the screen (and a key press doesn't wake it after a manual off, even after more than 10 minutes; turning a half off and on doesn't wake it either; RM1 or RM2 while off turns it on at the new level), RM1/RM2 step brightness with `brightness NN%` feedback, nothing reaches the host (check with `wev` or `evtest`), and in standalone mode the keys do nothing.

## Phase 6 — zmk-config integration and docs

| # | Task | Acceptance |
| --- | --- | --- |
| 6.1 | zmk-config `west.yml`: pin `zmk-term-screen` to a commit; remove any dev-only wiring from 0.3 | CI build passes with the XIAO target |
| 6.2 | zmk-config `docs/dual-mode/SPEC.md`: update D4 and §5.6 (final dongle = XIAO + `term_screen`, link to this spec) | Done Nov 30 (zmk-config #10) |
| 6.3 | README in this repo: what it is, hardware, wiring, `west.yml` / `build.yaml` snippets, Kconfig options, credits to YADS | Done Dec 1 (fork #11, `ffe33a4`): what it shows with simulator screenshots (`docs/screens/`), hardware and wiring, `west.yml` / `build.yaml` snippets, keymap settings (bar, `left-positions`, `&dscr`), options, notes, simulator, fonts, credits to YADS. Says it is simulator-checked only; power wiring (3V3) still to confirm on hardware |
| 6.4 | Mark SPEC §11 checkboxes from the checkpoint reports | — |

## Phase 7 — low priority and stretch (each needs owner approval first)

- Caps lock indicator: `CAPS` peach (`hid_indicators_changed`). The mods row has no room for it since 9.1, so propose a new place first.
- Num lock indicator behind `TERM_SCREEN_NUMLOCK_INDICATOR` (default n); `CAPS NUM` when both.
- Stretch: boot line (the prompt types `status` before the panels appear).

## Phase 8 — any keyboard (owner approved the node design Nov 30; done Dec 1)

Goal: term-screen works on any keyboard without code changes. Owner, Nov 30: settings go in a `zmk,term-screen` node in the user's keymap, using the keymap's layer macros. Sketch the owner liked:

```dts
term_screen_config: term_screen_config {
    compatible = "zmk,term-screen";
    bar {
        base   { layers = <QWERT GRAPHITE>; labels = "qwt", "gph"; };  // one slot, first active wins
        numrow { layers = <NUMROW>; labels = "nr"; };
        nav    { layers = <NAV>;    labels = "nav"; };
        fn     { layers = <FN>;     labels = "fn"; };
        numpad { layers = <NUMPAD>; labels = "pad"; only-while-active; latch; };
        sys    { layers = <SYS>;    labels = "sys"; only-while-active; };
    };
};
```

| # | Task | Notes |
| --- | --- | --- |
| 8.1 | Bottom bar from the node: slots in order, `only-while-active`, `latch` (§7.5) | Done Nov 30 (fork #5, `6f9060d`), before 4.2 (owner). The Corne's bar moved into `corne.keymap`; the simulator screen is pixel-identical at every scripted step (new per-step screen checksums in `sim_stubs.c`). Too-long labels and layers past the keymap fail the build with a message. Without a node: one slot per layer, first three letters (gives `num` twice on the Corne, hence 8.2). XIAO 415,240 B (−76), RAM unchanged; every other image unchanged |
| 8.2 | Bar without a node: one slot per layer, labelled from its name; layers past what fits show only while active | Done Dec 1 (fork #10, `fffaccb`). Owner chose: shortest start of the name that no other layer shares, 3–6 letters, lowercased (`gra qwe numr nav fun nump sys` for the Corne's names); names alike for 6 letters get the layer number; layers shown in keymap order while they fit the 30-character bar, the rest only while active. Checked in the simulator with the Corne's names and a 13-layer keymap. Keymaps with a bar node: firmware byte for byte the same |
| 8.2a | The simulator draws the real bar | Done Dec 1 (fork #12, `5aec99e`; owner chose a shared file). The layer numbers and the bar node moved out of `corne.keymap` into `config/term_screen_bar.dtsi`, which it includes; `just sim` adds `config/` to the devicetree include path and the simulator keymap includes the file when it finds it, else its own copy of the Corne's bar. Screens identical at every step with either; a changed label in the file changes them. Layer names stay copied in the simulator keymap. Firmware byte for byte the same |
| 8.3 | Single controller (one peripheral): one battery panel; `❯` green when every expected peripheral is connected | Done Dec 1 (fork #13, `6ccdf31`). Owner chose the render: one full-width `battery` panel, 20-cell bar and `NN%` on one centred line (SPEC §6 W3', §7.3), when `CONFIG_ZMK_SPLIT_BLE_CENTRAL_PERIPHERALS=1`; `❯` and `OFFLINE` already followed the number of peripherals. Checked in the simulator (`SIM_PERIPHERALS=1`: 82 %, 12 %, disconnected) with frame dumps; split screens pixel-identical at every step. XIAO (2 peripherals) 417,112 B (+16), RAM 233,784 B (+128, 89.2 %); a 1-peripheral XIAO build is 416,552 B, RAM 89.1 %. Simulator gained `sim/Kconfig` (`SIM_PERIPHERALS`, `SIM_DUMP_STEP`) and `sim/frame_to_png.py`; zmk-config `just sim` passes them |

## Phase 9 — layout for the case (owner, Dec 4)

| # | Task | Notes |
| --- | --- | --- |
| 9.1 | Keep text clear of the rounded corners and the case's frame; larger batteries, mods and badge (SPEC §6) | Done Dec 4 (fork #17, `c5e078d`). Checked in the simulator at every scripted step up to caps word, and with one peripheral. XIAO 425,204 B, RAM 233,784 B (89.2 %, unchanged) |
| 9.2 | Pin #17's commit in `west.yml`, build the XIAO dongle | Done Dec 4 |

## Reference commands (zmk-config, inside `nix develop`)

```bash
just build xiao                # XIAO dongle (exact target name set in 0.4)
just build dual_mode_dongle-nice_nano  # nice!nano dongle, no screen
TERM_SCREEN_DIR=~/github/zmk-term-screen just sim   # simulator from a local checkout
just build corne_left          # keymap/&dscr changes: build all images
just pack-left
```

`FLASH:` / `RAM:` lines are printed by the linker at the end of each `west build`.
