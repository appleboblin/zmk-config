# Using a second dongle (XIAO screen dongle)

Status: **the XIAO works as a second dongle, screen still to come** (Dec 14,
2026). Both halves remember both dongles, and pairing, swapping and
reflashing the XIAO were tested; the screen wasn't (the first one went back). The second dongle is a Seeed XIAO nRF52840
with a Waveshare 1.69" screen, running `term_screen`, a terminal-style
status screen (design: [`../term-screen/SPEC.md`](../term-screen/SPEC.md)).
The task list is Phase 4 in [`PLAN.md`](PLAN.md); the design is §5.11 in
[`SPEC.md`](SPEC.md).

This replaces the earlier plan to use a Prospector. It's the same XIAO and
screen, with different screen firmware.

## What you get

The XIAO dongle joins the spare nice!nano as a second dongle. Everything
about the two modes stays the same:

- `&dual_mode` still switches the left half between standalone and dongle
  mode, and holding Tab at power-on still forces standalone.
- In dongle mode the left half's screen still shows the dongle icon and the
  layer.
- The XIAO adds its own colour screen on the desk: layer, both halves'
  batteries, connection, modifiers.

You can **keep both dongles** and swap between them: unplug one, plug in the
other, and the halves reconnect without pairing again. Use one at a time.
The nice!nano dongle has no screen and doesn't change.

## What changes in the firmware

| Board | Change |
| --- | --- |
| XIAO dongle | new build: `dual_mode_dongle` + `term_screen` on `xiao_ble//zmk` (the shield was `corne_dongle` until PLAN 6.4), with the same dongle code as the nice!nano |
| nice!nano dongle | none; its "no display" setting moved to its own conf file so it doesn't switch off the XIAO's screen |
| Left half, dongle mode | uses zmk-multi-dongle (like the right half) and remembers 2 dongles instead of 1 |
| Left half, standalone | none |
| Right half | remembers 3 pairings instead of 2: the left half, the nice!nano and the XIAO |

## How many dongles each half remembers

| Half | Remembers | Slots |
| --- | --- | --- |
| Left (dongle mode) | 2 | nice!nano, XIAO |
| Right | 3 | left half (standalone), nice!nano, XIAO |

When a half's list is full and a new dongle pairs, the half overwrites one
of the pairings that isn't connected right now. It is meant to pick the one
used least recently, but that bookkeeping isn't saved across reboots, so
after the half has slept or been switched off it usually picks the one
**paired earliest**. On the right half that's the left half, which would
break standalone. So **don't pair a third dongle** without raising these
limits first.

## Now: update the halves (nice!nano dongle only)

1. Flash `corne_left_dual.uf2` (update file) to the left half.
2. Flash the new right firmware to the right half.
3. Check that dongle mode still works with the nice!nano: typing, layer on
   the left screen, `&dual_mode` both ways, standalone. Your existing
   pairings are kept. The nice!nano dongle doesn't need reflashing.

## When the XIAO dongle is ready

1. **Check the XIAO's bootloader** before flashing it: double-tap its
   reset button and open `INFO_UF2.TXT`. See "Known limits" below.
2. **Unplug the nice!nano dongle and turn the right half off.**
3. **Put the left half in dongle mode** (press `&dual_mode` if it's in
   standalone). With the right half off, nothing else can join anything.
4. **Flash the XIAO** and plug it into the computer. Wait until it has the
   left half.
5. **Turn the right half on.** It pairs with the XIAO as the second half.
6. **Check:** typing, the XIAO's screen, `&dual_mode` both ways, and
   standalone with the XIAO still plugged in (the right half should join
   the left within about 15 seconds).
7. **Check the swap:** unplug the XIAO, plug in the nice!nano. Both halves
   should reconnect on their own. Then swap back.

Pairing left first keeps the batteries on the right sides while the dongle
still runs stock YADS. The finished `term_screen` works out which half is
which from your first key press, so the order matters less later.

**If a pairing goes wrong:** clear the XIAO (`settings_reset` for the XIAO)
and pair again. The halves still remember the old XIAO pairing and refuse a
new one from it, so the half that refuses has to be cleared too. That also
wipes its other pairings. (Accepting a re-pair automatically,
`BT_SMP_ALLOW_UNAUTH_OVERWRITE`, was left off on purpose on Nov 30: it lets
any device using the dongle's address replace the pairing.)

## Known limits

- **One dongle at a time.** If both are powered, each half connects to
  whichever reaches it first, and the halves can end up on different
  dongles.
- **The XIAO's bootloader may limit the firmware size.** Its firmware area
  starts at `0x27000`. If the bootloader is older than 0.7.0, it silently
  drops anything at or above `0xAD000`, the same problem the left half had.
  An earlier Prospector test build ended at `0xABEE8`, only about 4 KB below
  that. Check `INFO_UF2.TXT` first; updating the XIAO's bootloader is the fix.
- **RAM is tight.** The screen uses a full-screen display buffer. If a build
  runs out, a smaller buffer is the fix (term PLAN Checkpoint 0).
- **Known ZMK issue** ([#3156](https://github.com/zmkfirmware/zmk/issues/3156)):
  a half may stop registering key presses after connecting to a dongle.
  Resetting that half fixes it.
