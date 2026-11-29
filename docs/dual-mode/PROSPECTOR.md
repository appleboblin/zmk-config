# Using a Prospector as the dongle

Status: **planned, not built yet** (Nov 28, 2026). This is what will
change if you order a [Prospector](https://github.com/carrefinho/prospector),
and what you'll do when it arrives. The task list for the work is Phase 4 in
[`PLAN.md`](PLAN.md); the design is §5.11 in [`SPEC.md`](SPEC.md).

## What you get

The Prospector joins the spare nice!nano as a second dongle. Everything
about the two modes stays the same:

- `&dual_mode` still switches the left half between standalone and dongle
  mode, and holding Tab at power-on still forces standalone.
- In dongle mode the left half's screen still shows the dongle icon and the
  layer.
- The Prospector adds its own colour screen on the desk: layer, both halves'
  batteries, connection, modifiers.

You can **keep both dongles** and swap between them: unplug one, plug in the
other, and the halves reconnect without pairing again. Use one at a time.

## What changes in the firmware

| Board | Change |
| --- | --- |
| Prospector | new build: `corne_dongle` + `prospector_adapter` on `xiao_ble//zmk`, with the same dongle code as the nice!nano |
| nice!nano dongle | none in behaviour; its "no display" setting moves to its own conf file so it doesn't switch off the Prospector's screen |
| Left half, dongle mode | uses zmk-multi-dongle (like the right half) and remembers 2 dongles instead of 1 |
| Left half, standalone | none |
| Right half | remembers 3 pairings instead of 2: the left half, the nice!nano and the Prospector |

## How many dongles each half remembers

| Half | Remembers | Slots |
| --- | --- | --- |
| Left (dongle mode) | 2 | nice!nano, Prospector |
| Right | 3 | left half (standalone), nice!nano, Prospector |

When a half's list is full and a new dongle pairs, the half overwrites one
of the pairings that isn't connected right now. It is meant to pick the one
used least recently, but that bookkeeping isn't saved across reboots, so
after the half has slept or been switched off it usually picks the one
**paired earliest**. On the right half that's the left half, which would
break standalone. So **don't pair a third dongle** without raising these
limits first.

## When the Prospector arrives

The steps below come from Phase 4 in the plan. The firmware is built and
checked before you flash anything.

A new dongle claims the first half it sees and remembers that order, and
the Prospector's battery widget shows the halves in that order. So the right
half must stay **off** until the Prospector has the left half.

1. **Update the halves first, still using the nice!nano dongle.**
   - Flash `corne_left_dual.uf2` (update file) to the left half.
   - Flash the new right firmware to the right half.
   - Check that dongle mode still works with the nice!nano: typing, layer on
     the left screen, `&dual_mode` both ways. Your existing pairings are kept.
2. **Check the Prospector's bootloader** before flashing it: double-tap its
   reset button and open `INFO_UF2.TXT`. See "Known limits" below.
3. **Unplug the nice!nano dongle and turn the right half off.**
4. **Put the left half in dongle mode** (press `&dual_mode` if it's in
   standalone). With the right half off, nothing else can join anything.
5. **Flash the Prospector** (copy `corne_dongle-prospector.uf2` onto its
   drive) and plug it into the computer. Wait until its screen shows the left
   half connected.
6. **Turn the right half on.** It pairs with the Prospector as the second
   half.
7. **Check:** typing, the Prospector's screen (layer, both batteries in the
   order left, right), `&dual_mode` both ways, and standalone with the
   Prospector still plugged in (the right half should join the left within
   about 15 seconds).
8. **Check the swap:** unplug the Prospector, plug in the nice!nano. Both
   halves should reconnect on their own.

**If the battery order comes out reversed** (the right half got paired
first): the fix is to clear the Prospector (`settings_reset` for the XIAO)
and pair again. But the halves still remember the old Prospector pairing and
refuse a new one from the same dongle, so the right half has to be cleared
too. That also wipes its pairings with the left half and the nice!nano. So
take care with steps 3–6.

## Known limits

- **One dongle at a time.** If both are powered, each half connects to
  whichever reaches it first, and the halves can end up on different
  dongles.
- **Prospector screen firmware is work-in-progress, and upstream is quiet.**
  It's the `feat/new-status-screens` branch, pinned at `ed98221`. Nothing
  has been pushed upstream since Feb 17, 2026 (UTC). Its `main` branch only
  supports ZMK v0.3. If a future ZMK update breaks it, the Prospector can
  still run the plain dongle firmware without a screen. That's a separate
  build with the display switched off (`-DCONFIG_ZMK_DISPLAY=n`), because the
  XIAO on its own has no screen for ZMK to drive.
- **The Prospector's bootloader may limit the firmware size.** It's a Seeed
  XIAO nRF52840 with its own UF2 bootloader, and its firmware area starts at
  `0x27000`. If that bootloader is older than 0.7.0, it silently drops
  anything at or above `0xAD000`, the same problem the left half had. The
  earlier test build ended at `0xABEE8`, only about 4 KB below that. Check
  `INFO_UF2.TXT` first. A bigger screen layout could cross the limit, and
  updating the XIAO's bootloader is the fix.
- **RAM is tight.** An earlier test build used 88% of the Prospector's RAM.
  If a build runs out, the module's documented fix is
  `CONFIG_LV_Z_VDB_SIZE=25` (smaller display buffer).
- **Known ZMK issue** ([#3156](https://github.com/zmkfirmware/zmk/issues/3156)):
  a half may stop registering key presses after connecting to a dongle.
  Resetting that half fixes it.
- **The Prospector's screen stays on all the time.** ZMK only turns a screen
  off when idle if `CONFIG_ZMK_DISPLAY_BLANK_ON_IDLE` is on, and that's off
  by default for this kind of screen (it's on only for small OLEDs). The
  ambient light sensor dims it in the dark. If you'd like it to switch off
  when you stop typing, the Prospector build can turn that option on
  (Phase 4 asks you first).

## A custom screen layout

The Prospector module has four built-in layouts (`classic`, `field`,
`operator`, `radii`), each a folder of small LVGL widget files. A layout of
your own means forking the module and adding a folder, like
nice-view-custom. That's optional and comes after the basics work (Phase 4,
last task).
