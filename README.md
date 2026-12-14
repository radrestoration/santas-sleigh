# Santa's Sleigh

Santa's Sleigh is a BBC Micro BASIC game by Andrew Waite, (c) The Micro User. Someone has stolen
Santa's presents and hidden them in an old warehouse: fly the sleigh around it, collect all eight
and leave through the tunnel at the bottom, without hitting the spikes, landing too hard or
meeting the spider and the bouncers.

These are ports to the **Commodore 64** and the **unexpanded VIC-20**, rewritten in 6502 assembler.
The room layout and the shapes come from the original program: they were extracted into
`src/data.inc` and `src/vicu.inc`. The program itself is not included, and building does not need it.

- Original game: Andrew Waite, (c) The Micro User. A type-in listing, "Game of the Month" in
  *The Micro User*, December 1986 (Vol. 4 No. 10)
- C64 and VIC-20 ports by Rad Restoration (contact@radrestoration.com)

## References

- [The Micro User, December 1986](https://archive.org/details/micro-user-046): scan of the issue (archive.org)
- [Santa's Sleigh at the BBC Micro Games Archive](https://bbcmicro.co.uk/game.php?id=1416), also
  noting its appearance in *Electron User*, December 1986
- [StarDot forum thread](https://stardot.org.uk/forums/viewtopic.php?t=18167) on the game's origins

## Screenshots

### Commodore 64

<p align="center">
  <img src="screenshots/c64-instructions.png" alt="Commodore 64: the instructions" width="30%">
  <img src="screenshots/c64-room.png" alt="Commodore 64: flying in the first room" width="30%">
  <img src="screenshots/c64-enemies.png" alt="Commodore 64: the spider and bouncers" width="30%">
</p>

### VIC-20

<p align="center">
  <img src="screenshots/vic20-title.png" alt="VIC-20: the title screen" width="30%">
  <img src="screenshots/vic20-room.png" alt="VIC-20: flying in the first room" width="30%">
  <img src="screenshots/vic20-enemies.png" alt="VIC-20: the spider and bouncers" width="30%">
</p>

## Running

Both versions are made for **NTSC** machines.

- **C64** (`santa.d64`): `LOAD"*",8` then `RUN`, or `./run-c64.sh` (VICE).
- **VIC-20, no expansion** (`santa-vic.d64`): `LOAD"*",8` then `RUN`, or `./run-vic20.sh` (VICE).

Neither has been tried on real hardware yet.

## Controls

| | |
|---|---|
| Z / X, or joystick left / right | steer |
| SPACE, RETURN or joystick fire | thrust; start and continue |
| Y / N | sound on or off, when asked (VIC-20: SPACE, RETURN or fire also mean yes) |
| RETURN | finish entering your name (VIC-20: joystick fire also) |

The C64 uses the joystick in port 2.

## The game

You start with four lives and get one more at 2000 points. Each present is worth 100, and fuel left
over when you escape is added to your score. Land only on the brick floors, and gently. The spider
joins on screen 2 and the bouncers on screen 3. Nothing moves until your first key.

Differences from the BBC game: the room is two rows shorter, and gravity waits for you. The C64
keeps eight high scores; the VIC-20 keeps three and shows its instructions before loading the game.

## Building

Needs [cc65](https://cc65.github.io/) (ca65, ld65), python3 and the shared
[rad-tools](https://github.com/radrestoration/rad-tools) folder (it writes the disc images, and the tests use
its 6502). If they are not on your PATH, or rad-tools is not in a `tools/rad-tools` folder beside the ports,
copy `tools.cfg.tmpl` to `tools.cfg` and set the paths.

    make            # both disc images, in build/
    make run        # C64 in VICE
    make run-vic    # VIC-20 in VICE
    make test       # headless tests (also make test-vic); need Pillow
    make help       # all targets

| | |
|---|---|
| `src/santa.s`, `santa.cfg` | the C64 game |
| `src/vic.s`, `vic.cfg` | the VIC-20 game |
| `src/vicload.s`, `vicload.cfg` | the VIC-20 instructions and loader |
| `src/data.inc`, `src/vicu.inc` | data made from the original program |
| `tools/gen.py` | makes them (`make data BASIC=...`); also holds the C64's screen texts |
| `tests/` | a small 6502 simulator and the tests |
