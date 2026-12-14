#!/usr/bin/env python3
"""Make the data include files (kept in src/, so building does not need this) from the original tokenised BBC BASIC program.

gen.py PROGRAM data.inc            C64 data
gen.py PROGRAM data.inc vicu.inc   C64 and VIC-20 data
"""
import math, os, random, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import radtools                             # rad-tools: common/soundmap.py (the SID frequency sums)
import soundmap

src, out = sys.argv[1], sys.argv[2]
HEADER = "; Made by tools/gen.py from the original BASIC program: do not edit by hand.\n"
raw = open(src, 'rb').read()

# Only VDU 23 and DATA lines are needed; both are plain ASCII apart from the
# leading keyword token (&EF = VDU, &DC = DATA).
lines, i = {}, 0
while raw[i] == 13 and raw[i + 1] != 255:
    n, length = raw[i + 1] * 256 + raw[i + 2], raw[i + 3]
    lines[n] = raw[i + 4:i + length]
    i += length

glyph = {}
for body in lines.values():
    if body[:1] == b'\xef':
        v = body[1:].decode('latin1').replace(' ', '')
        if v.startswith('23,') and v.count(',') == 9:
            f = [int(x) for x in v.split(',')]
            glyph[f[1]] = f[2:]

def data(*nums):
    return [int(x) for n in nums for x in lines[n].split(b'\xdc')[1].decode().split(',')]

BLACK, RED, YELLOW, WHITE = 0, 1, 2, 3     # MODE 5 logical colours = C64 bit pairs

def cell(code, fg, bg=BLACK):
    return [[fg if row & (128 >> x) else bg for x in range(8)] for row in glyph[code]]

# The original plots presents with VDU 5 at Y=(32-row)*32, which is one pixel
# line above the text row, over the ledge character.
parcel = [[YELLOW if glyph[251][y] & (128 >> x) else
           RED if glyph[250][y] & (128 >> x) else BLACK for x in range(8)]
          for y in range(8)]
present = parcel[1:] + cell(225, WHITE)[7:]
present_top = [[BLACK] * 8 for _ in range(7)] + parcel[:1]

# Tile numbers 0-5 are single BBC characters; the rest are left/right pairs.
TILES = [
    ('BLANK', [[0] * 8 for _ in range(8)]),
    ('BRICK', cell(224, WHITE, RED)),
    ('LEDGE', cell(225, WHITE)),
    ('CROSS', cell(234, YELLOW)),
    ('SPIKE', cell(235, RED)),
    ('PRESENT', present), ('PRTOP', present_top),
    ('THREADL', cell(230, RED)), ('THREADR', cell(231, RED)),
    ('SPIDERL', cell(228, RED)), ('SPIDERR', cell(229, RED)),
    ('BOUNCEL', cell(240, RED)), ('BOUNCER', cell(241, RED)),
]
TILE = {224: 1, 225: 2, 234: 3, 235: 4}

# The BBC playfield is rows 0-25; the C64 drops the empty rows 16 and 22.
DROPPED = (16, 22)
def newrow(r):
    return r - sum(r >= d for d in DROPPED)

bbc = [[0] * 20 for _ in range(32)]
for y in range(30):
    bbc[y][0] = bbc[y][19] = 1
runs = data(2350, 2360, 2370, 2380)
assert len(runs) == 56 * 4
for k in range(0, len(runs), 4):
    x, y, w, v = runs[k:k + 4]
    for c in range(w):
        p = y * 20 + x + c
        bbc[p // 20][p % 20] = TILE[v]
rows = [bbc[r] for r in range(26) if r not in DROPPED]
rows.append(bbc[26])                       # shaft walls beside the status line
assert len(rows) == 25

tx = data(2390)[0::2]
cells = data(2400)
presents = []
for n in range(8):
    col, row = cells[2 * n], cells[2 * n + 1]
    bbc_ty = data(2390)[2 * n + 1]
    fudge = bbc_ty - (32 - row) * 32       # one original value is 2 units high
    presents.append((col, newrow(row), tx[n], (25 - newrow(row)) * 32 + fudge))

o = []
def table(name, vals):
    o.append(name + ':')
    for k in range(0, len(vals), 16):
        o.append('  .byte ' + ','.join(str(v & 255) for v in vals[k:k + 16]))

for n, (name, _) in enumerate(TILES):
    o.append('T_%s = %d' % (name, n))
o.append('NTILES = %d' % len(TILES))

chars = []                                 # two multicolour cells per BBC char
for _, t in TILES:
    for half in (0, 4):
        for row in t:
            chars.append(sum(row[half + p] << (6 - 2 * p) for p in range(4)))
table('tile_chars', chars)
table('level', [t for r in rows for t in r])
table('pr_col', [p[0] for p in presents])
table('pr_row', [p[1] for p in presents])
for nm, idx in (('pr_tx', 2), ('pr_ty', 3)):
    table(nm + '_lo', [p[idx] for p in presents])
    table(nm + '_hi', [p[idx] >> 8 for p in presents])
# BBC text row -> C64 row, for the moving enemies
table('rowmap', [min(max(newrow(r) - (r in DROPPED), 0), 24) for r in range(32)])

def sprite(pix):                           # pix: 21 rows of 12 bit-pair values
    b = []
    for row in pix:
        for k in range(0, 12, 4):
            b.append(sum(row[k + p] << (6 - 2 * p) for p in range(4)))
    return b + [0]

def sleigh(code):                          # pair 2 = sprite's own colour
    p = [[0] * 12 for _ in range(21)]
    for y in range(8):
        for x in range(8):
            if glyph[code][y] & (128 >> x): p[y][x] = 2
    return sprite(p)

def burst(seed):                           # PROCexplode: 20 random rays
    rnd = random.Random(seed)
    p = [[0] * 12 for _ in range(21)]
    for _ in range(20):
        ex, ey = rnd.randrange(12), rnd.randrange(21)
        for s in range(0, 21):
            if rnd.random() < 0.6:
                p[round(10 + (ey - 10) * s / 20)][round(5 + (ex - 5) * s / 20)] = 2
    return sprite(p)

table('sprite_data', sleigh(226) + sleigh(227) + burst(1) + burst(2))

def sidfreq(pitch):                        # BBC SOUND pitch -> SID (NTSC clock; this port tunes middle C to 261.63 Hz)
    return soundmap.sid_reg(soundmap.bbc_pitch_hz(pitch, 261.63), soundmap.CLOCK_NTSC)
table('freq_lo', [sidfreq(p) for p in range(256)])
table('freq_hi', [sidfreq(p) >> 8 for p in range(256)])

def screencode(ch):                        # lower/upper case character set
    if 'a' <= ch <= 'z': return ord(ch) - 96
    if ch == '@': return 0
    return ord(ch)

# Text pages: (row, column, colour, text). Colour 1 white 2 red 3 cyan 5 green 7 yellow
def page(name, items):
    o.append(name + ':')
    for row, col, colour, text in items:
        assert col + len(text) <= 40, text
        a = row * 40 + col
        o.append('  .byte %d,%d,%d,%s,255' % (a & 255, a >> 8, colour,
                 ','.join(str(screencode(c)) for c in text)))
    o.append('  .byte 0,255')

page('pg_inst', [
    (1, 2, 7, "Santa's Sleigh......by Andrew Waite"),
    (3, 0, 2, "Someone has stolen Santa's presents and"),
    (4, 0, 2, "hidden them in an old warehouse. It is"),
    (5, 0, 2, "guarded by a gruesome spider and two"),
    (6, 0, 2, "grisly bouncers."),
    (8, 0, 3, "Santa can land on the brick floors but"),
    (9, 0, 3, "watch out for the spikes and don't"),
    (10, 0, 3, "crash land too quickly! Santa's sleigh"),
    (11, 0, 3, "has a limited supply of fuel so you'll"),
    (12, 0, 3, "have to be very careful."),
    (14, 0, 2, "After collecting all the presents in a"),
    (15, 0, 2, "room, move on to the next through the"),
    (16, 0, 2, "tunnel at the bottom of the screen."),
    (18, 3, 3, "Z=LEFT  X=RIGHT  SPACE/RETURN=FIRE"),
    (19, 6, 5, "or use a joystick in port 2."),
])
page('pg_sound', [(22, 2, 7, "Do you want sound in the game Y/N?")])
page('pg_press', [(22, 2, 7, "       Press Space or Fire        ")])
page('pg_hi', [(1, 11, 5, "TODAY'S HI SCORES")])
page('pg_yours', [(20, 9, 5, "Your score was")])
page('pg_name', [(22, 8, 7, "Please enter your name")])
page('pg_again', [(23, 3, 7, "Hold Space or Fire for a new game")])
page('pg_escape', [(2, 6, 1, "you escape to find"), (4, 8, 1, "more presents...")])
o.append('default_name:\n  .byte ' + ','.join(str(screencode(c)) for c in "The Micro User"))
o.append('DEFAULT_NAME_LEN = 14')
open(out, 'w').write(HEADER + '\n'.join(o) + '\n')

# ------------------------------------------------------------ unexpanded VIC-20
# One character per BBC character.  Hi-res cells keep all eight pixels in one
# colour; multicolour cells have four double-width pixels.  Multicolour pairs:
# 00 background, 10 cell colour, 11 auxiliary (set to red).
if len(sys.argv) > 3:
    def hires(t):
        return [sum(128 >> x for x in range(8) if row[x]) for row in t]

    def multi(t, pairs):                    # a set colour wins over black/red
        b = []
        for row in t:
            v = 0
            for p in range(4):
                two = row[2 * p:2 * p + 2]
                top = WHITE if WHITE in two else YELLOW if YELLOW in two else max(two)
                v |= pairs[top] << (6 - 2 * p)
            b.append(v)
        return b

    brick = multi(cell(224, WHITE, RED), {BLACK: 0, RED: 3, WHITE: 2})
    parcel_pairs = {BLACK: 0, RED: 3, YELLOW: 2, WHITE: 2}   # ledge line: yellow
    art = dict(TILES)
    vic = []                                # (bytes, colour RAM value)
    for name, t in TILES:
        if name == 'BRICK':
            vic.append((brick, 8 | 1))
        elif name in ('PRESENT', 'PRTOP'):
            vic.append((multi(t, parcel_pairs), 8 | 7))
        elif name[-1] in 'LR' and name not in ('LEDGE',):
            continue                        # pairs: added below
        else:
            colour = {'BLANK': 1, 'LEDGE': 1, 'CROSS': 7, 'SPIKE': 2}[name]
            vic.append((hires(t), colour))
    names = [n for n, _ in TILES if not n.startswith(('THREAD', 'SPIDER', 'BOUNCE'))]
    for name in ('THREADL', 'THREADR', 'SPIDERL', 'SPIDERR', 'BOUNCEL', 'BOUNCER'):
        names.append(name)
        vic.append((hires(art[name]), 2))
    names.append('SLEIGH')
    vic.append((glyph[226], 2))


    made = dict(zip(names, vic))
    order = ['BLANK', 'BRICK', 'LEDGE', 'SPIKE', 'PRESENT', 'PRTOP', 'THREADL',
             'THREADR', 'SPIDERL', 'SPIDERR', 'BOUNCEL', 'BOUNCER']
    number = {'BLANK': 0, 'BRICK': 1, 'LEDGE': 2, 'SPIKE': 3}
    # The room is mirrored: keep the left half, two bits per cell.
    half = []
    for r in rows:
        assert [TILES[t][0] for t in r] == [TILES[t][0] for t in r[::-1]]
        half += [number[TILES[t][0]] for t in r[:10]]
    packed = [sum(v << (2 * i) for i, v in enumerate(half[k:k + 4]))
              for k in range(0, len(half), 4)]
    o = ['.segment "CHARS"']
    table('charset', [b for n in order for b in made[n][0]])
    o.append('.segment "RODATA"')
    table('tilecol', [2 if n == 'BLANK' else made[n][1] for n in order])
    table('level', packed)
    table('sleigh', glyph[226] + glyph[227])
    assert [p[0] for p in presents] == [2] * 4 + [17] * 4
    assert [p[1] for p in presents[:4]] == [p[1] for p in presents[4:]]
    table('pr_row', [p[1] for p in presents[:4]])
    table('pr_ty_lo', [p[3] for p in presents[:4]])
    table('pr_ty_hi', [p[3] >> 8 for p in presents[:4]])
    open(sys.argv[3], 'w').write(HEADER + '\n'.join(o) + '\n')
