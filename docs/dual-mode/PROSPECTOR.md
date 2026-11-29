# Using a Prospector as the dongle

Status: **planned, not built yet** (Nov 28, 2026). This is what will
change if you order a [Prospector](https://github.com/carrefinho/prospector),
and what you'll do when it arrives. The task list for the work is Phase 4 in
[`PLAN.md`](PLAN.md); the design is §5.11 in [`SPEC.md`](SPEC.md).

## What you get

The Prospector replaces the spare nice!nano as the dongle. Everything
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

When a half's list is full and a new dongle pairs, the half forgets the
pairing it used least recently (one that isn't connected right now). On
the right half that could be the left half, which would break standalone.
So **don't pair a third dongle** without raising these limits first.

## When the Prospector arrives

The steps below come from Phase 4 in the plan. The firmware is built and
checked before you flash anything.

1. **Update the halves first, still using the nice!nano dongle.**
   - Flash `corne_left_dual.uf2` (update file) to the left half.
   - Flash the new right firmware to the right half.
   - Check that dongle mode still works with the nice!nano: typing, layer on
     the left screen, `&dual_mode` both ways. Your existing pairings are kept.
2. **Unplug the nice!nano dongle.**
3. **Flash the Prospector** (double-tap its reset button, copy
   `corne_dongle-prospector.uf2`) and plug it into the computer.
4. **Put the left half in dongle mode** if it isn't already.
5. **Pair left first, then right.** The Prospector's battery widget orders the
   halves by pairing order. Turn the right half off, turn the left half on
   and wait until the Prospector shows it, then turn the right half on.
6. **Check:** typing, the Prospector's screen (layer, both batteries),
   `&dual_mode` both ways, and standalone with the Prospector still plugged in
   (the right half should join the left within about 15 seconds).
7. **Check the swap:** unplug the Prospector, plug in the nice!nano. Both
   halves should reconnect on their own.

## Known limits

- **One dongle at a time.** If both are powered, each half connects to
  whichever reaches it first, and the halves can end up on different
  dongles.
- **Prospector screen firmware is unmaintained work-in-progress.** It's the
  `feat/new-status-screens` branch, pinned at `ed98221`; nothing has been
  pushed upstream since Feb 17, 2026. Its `main` branch only supports ZMK
  v0.3. If a future ZMK update breaks it, the Prospector can still run the
  plain dongle firmware without a screen.
- **RAM is tight.** An earlier test build used 88% of the Prospector's RAM.
  If a build runs out, the module's documented fix is
  `CONFIG_LV_Z_VDB_SIZE=25` (smaller display buffer).
- **Known ZMK issue** ([#3156](https://github.com/zmkfirmware/zmk/issues/3156)):
  a half may stop registering key presses after connecting to a dongle.
  Resetting that half fixes it.
- **Idle screen:** `corne.conf` turns displays off after 30 seconds without
  typing (`CONFIG_ZMK_IDLE_TIMEOUT=30000`), and the dongle shares that
  setting. To keep the Prospector's screen on longer, set a different value
  for the Prospector build only (Phase 4 asks you first).

## A custom screen layout

The Prospector module has four built-in layouts (`classic`, `field`,
`operator`, `radii`), each a folder of small LVGL widget files. A layout of
your own means forking the module and adding a folder, like
nice-view-custom. That's optional and comes after the basics work (Phase 4,
last task).
