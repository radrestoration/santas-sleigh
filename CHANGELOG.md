# Changelog

Santa's Sleigh ports (Commodore 64, VIC-20), newest first. `make publish TAG=vX.Y.Z[-rcN]` uses
the `## vX.Y.Z[-rcN]` section below as the GitHub release notes, so add the section (heading plus
text) before publishing. Keep unreleased work under `## Unreleased`.

## v1.0 - 2026-12-05

First release: a C64 disc and a disc for the unexpanded VIC-20, both made for NTSC machines.

### Both

- The BBC Micro game rewritten in 6502: the room, the eight presents, thrust, gravity and fuel,
  the spider (from screen 2) and the bouncers (from screen 3), the bonus for fuel left over, the
  extra life and a high score table with name entry.
- The room is two rows shorter than the BBC's, to fit 25 text rows.
- Gravity waits for your first key.
- Z / X steer; SPACE, RETURN or joystick fire thrust.

### VIC-20

- Runs without memory expansion: instructions load first, then the game.
- A title screen with the top three scores and twinkling stars, and an expanding explosion.

