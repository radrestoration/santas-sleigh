#!/usr/bin/env python3
"""Headless tests of the unexpanded VIC-20 build on a bare 6502 core."""
import os, sys
sys.path.insert(0, os.path.dirname(__file__))
from sim6502 import CPU

root = os.path.join(os.path.dirname(__file__), '..')
sym = {}
for line in open(os.path.join(root, 'build/vic.lbl')):
    _, a, n = line.split()
    sym[n.lstrip('.')] = int(a, 16)
prg = open(os.path.join(root, 'build/vic.prg'), 'rb').read()

c = CPU()
assert prg[:2] == b'\x01\x10' and 0x1001 + len(prg) - 2 <= 0x1E00
def load(): c.m[0x1001:0x1001 + len(prg) - 2] = prg[2:]
load()
# stand-in for the character ROM: each character is its screen code repeated
for n in range(256):
    c.m[0x8000 + n * 8:0x8008 + n * 8] = bytes([n]) * 8
raster = [0]
def line():
    raster[0] ^= 1
    return 122 if raster[0] else 0
c.read_hook[0x9004] = line
fire = {'on': False}
c.read_hook[0x911F] = lambda: 0xDF if fire['on'] else 0xFF
c.read_hook[0x9120] = lambda: 0xFF
# Key matrix taken from the KERNAL's decode table: index = column * 8 + row
KEYS = {'Z': (4, 1), 'X': (3, 2), 'RETURN': (1, 7), 'SPACE': (4, 0)}
kernal = '/usr/share/vice/VIC20/kernal.901486-07.bin'
if os.path.exists(kernal):
    table = open(kernal, 'rb').read()[0xC5E:0xC5E + 64]
    for name, code in (('Z', 90), ('X', 88), ('RETURN', 13), ('SPACE', 32)):
        i = table.index(code)
        assert KEYS[name] == (i // 8, i % 8), name
down = set()
def rows():
    v = 0xFF
    for k in down:
        col, row = KEYS[k]
        if not c.m[0x9120] & (1 << col): v &= ~(1 << row)
    return v & 0xFF
c.read_hook[0x9121] = rows

def call(name, limit=3_000_000):
    c.sp = 0xFF; c.push(0xFF); c.push(0xFE); c.pc = sym[name]
    for _ in range(limit):
        if c.pc == 0xFFFF: return
        c.step()
    raise AssertionError(name + ' did not return')
def b(n): return c.m[sym[n]]
def sb(n, v): c.m[sym[n]] = v & 255
def w(n): return b(n) | c.m[sym[n] + 1] << 8
def sw(n, v): sb(n, v); c.m[sym[n] + 1] = (v >> 8) & 255
def num(n, k): return int(''.join(str(c.m[sym[n] + i]) for i in range(k)))
def setnum(n, k, v):
    for i, d in enumerate(str(v).zfill(k)): c.m[sym[n] + i] = int(d)

# run the real start-up as far as the title screen's wait
c.m[0x900E] = 15                    # as left by the loader
typed = []
def scnkey(cpu): cpu.m[0xCB] = 64
def getin(cpu):
    cpu.a = typed.pop(0) if typed else 0
    cpu.nz(cpu.a)
c.hooks[0xFF9F] = scnkey
c.hooks[0xFFE4] = getin
c.pc = sym['main']
for _ in range(200000):
    if c.pc == sym['title']: break
    c.step()
assert c.pc == sym['title']

def start(stage=1):
    sb('lives', 4); sb('stage', stage); setnum('score', 5, 0); sb('extra', 0)
    call('reset_presents'); call('new_screen')
def tick(inp=0): sb('input', inp); call('tick')
def place(x, y, speed=0):
    call('erase_sleigh')
    sw('xpos', x); sw('ypos', y); sb('speed', speed); sb('walk', 0); sb('started', 1)
LEFT, RIGHT, FIRE = 1, 2, 4
fails = 0
def check(what, ok):
    global fails
    print(('ok   ' if ok else 'FAIL ') + what); fails += not ok
def screen(): return bytes(c.m[0x1E00:0x1E00 + 500]) + bytes(v & 15 for v in c.m[0x9600:0x9600 + 500])

start()
for keys, want in ((set(), 0), ({'Z'}, 1), ({'X'}, 2), ({'RETURN'}, 4),
                   ({'Z', 'RETURN'}, 5), ({'X', 'RETURN'}, 6), ({'SPACE'}, 4), ({'Z', 'SPACE'}, 5)):
    down.clear(); down.update(keys); call('read_input')
    check('keys %s' % (sorted(keys) or 'none'), b('input') == want)
down.clear(); down.add('SPACE'); call('fire_held')
check('space starts a game', c.z == 1)
down.clear(); down.add('RETURN'); call('fire_held')
check('return starts a game', c.z == 1)
down.clear(); call('fire_held')
check('no key, no start', c.z == 0)
for _ in range(50): tick()
check('waits for first input', w('ypos') == 40 and b('alive'))
for _ in range(6): tick(FIRE)
for _ in range(4): tick()
check('take-off', b('alive') and w('ypos') > 80 and num('fuel', 3) == 394)

start(); call('erase_sleigh'); clean = screen()
ok = True
for x in range(520, 760, 4):
    for y in (300, 303, 317, 331):
        place(x, y); call('draw_sleigh'); call('erase_sleigh')
        ok &= screen() == clean
check('sleigh draw and erase leaves the room untouched', ok)

# The sleigh's pixels land where they should
start(); place(5 * 8 * 8 + 24, 799 - 4 * 105); call('draw_sleigh')
def pixel(x, y):
    n = y // 8 * 20 + x // 8
    return bool(c.m[0x1C00 + c.m[0x1E00 + n] * 8 + y % 8] & (128 >> x % 8))
shape = [48, 112, 120, 176, 58, 57, 127, 126]
check('sleigh drawn at the right pixels',
      all(pixel(43 + i, 105 + j) == bool(shape[j] & (128 >> i)) for i in range(8) for j in range(8)))

start(); place(300, 700)
for _ in range(60):
    tick()
    if not b('alive'): break
check('free fall crashes', not b('alive') and b('lives') == 3)

start(); ty = [672, 512, 354, 226]
for n in range(8):
    place(196 if n < 4 else 1020, ty[n & 3]); sb('walk', 1)
    before = b('tres'); tick(LEFT if n < 4 else RIGHT)
    check('present %d' % (n + 1), b('tres') == before + 1 and b('alive'))
check('score 800', num('score', 5) == 800)
place(628, 32, -4); tick()
check('escape with bonus', not b('alive') and b('stage') == 2 and num('score', 5) == 1200)
start(); place(628, 32, -4); tick()
check('leaving without presents is fatal', not b('alive') and b('lives') == 3)

def drop(speed):
    start(); place(5 * 64 + 40, 800 - 11 * 32 + 12, speed)
    for _ in range(8):
        tick()
        if not b('alive') or b('walk'): break
    return b('alive'), b('walk')
check('gentle landing', drop(-2) == (1, 1))
check('hard landing crashes', drop(-14)[0] == 0)

for stage in (2, 3):
    start(stage)
    for i in range(300):
        place(300, 700); sb('walk', 1); tick()
        if not (11 <= b('sy') <= 51 and 2 <= b('by') <= 23): break
    check('stage %d enemies stay in range' % stage, i == 299)

start(); setnum('score', 5, 1900); place(196, 672); sb('walk', 1); tick(LEFT)
check('extra life at 2000', b('lives') == 5 and num('score', 5) == 2000)

# Sound off: nothing turns the volume back up, even the explosion
sb('sndmask', 0xF0); start(); place(628, 400); call('explode'); call('volume_full')
check('sound off stays off', c.m[0x900E] & 15 == 0)
sb('sndmask', 0xFF); call('volume_full')
check('sound on', c.m[0x900E] == 0x2F)

# Explosion: sparks stay inside the box, wherever the crash is
frames = []
for x, y in ((628, 400), (64, 799), (1200, 40), (628, 8), (64, 8)):
    start(); place(x, y)
    guard = bytes(c.m[0x1D48:0x1E00])
    c.sp = 0xFF; c.push(0xFF); c.push(0xFE); c.pc = sym['explode']
    lit = []
    while c.pc != 0xFFFF:
        if c.pc == sym['show_burst']: lit.append(sum(bin(v).count('1') for v in c.m[0x1D00:0x1D48]))
        c.step()
    cells = [i for i in range(500) if 32 <= c.m[0x1E00 + i] <= 40]
    check('explosion at %d,%d' % (x, y), len(lit) == 8 and min(lit) > 0 and len(cells) == 9
          and bytes(c.m[0x1D48:0x1E00]) == guard and b('lives') == 3)

# Top three table
def entry(r):
    a = 0x340 + r * 13
    return int(''.join(map(str, c.m[a:a + 5]))), bytes(c.m[a + 5:a + 13])
def put_score(v, keys):
    setnum('score', 5, v); call('insert')
    if b('rank') != 0xFF:
        typed[:] = keys; call('enter_name')
    return b('rank')
for a in range(3):
    c.m[0x340 + a * 13:0x34D + a * 13] = bytes(5) + b'.' * 8
check('score of zero is not entered', put_score(0, []) == 0xFF)
check('first entry', put_score(500, [65, 66, 13]) == 0 and entry(0) == (500, bytes([1, 2]) + b'.' * 6))
check('higher score goes above', put_score(900, [67, 13]) == 0 and entry(1)[0] == 500)
check('middle, with delete', put_score(700, [68, 69, 20, 70, 13]) == 13
      and [entry(r)[0] for r in range(3)] == [900, 700, 500] and entry(1)[1][:3] == bytes([4, 6, 46]))
check('last place pushes the old one off', put_score(600, [32, 71, 13]) == 26
      and [entry(r)[0] for r in range(3)] == [900, 700, 600])
check('too low', put_score(100, []) == 0xFF and entry(2)[0] == 600)
put_score(950, [ord(ch) for ch in 'ABCDEFGHIJ'] + [13])
check('names stop at eight letters', entry(0) == (950, bytes(range(1, 9))) and entry(1)[0] == 900
      and entry(1)[1][:1] == bytes([3]))
row = bytes(c.m[0x1E00 + 162:0x1E00 + 178])
check('table row on screen', row == b'1 ' + bytes(range(1, 9)) + b' 00950')
call('text_screen')
for _ in range(300): call('sparkle')
sides = {c.m[0x1E00 + r * 20 + x] for r in range(25) for x in (0, 19)}
check('sparkle draws only stars and spaces', sides == {32, 42})
rowsets, colours, strings = set(), set(), 0
for _ in range(600):
    call('sparkle')
    for x in (0, 19):
        stars = [r for r in range(25) if c.m[0x1E00 + r * 20 + x] == 42]
        rowsets |= {(x, r) for r in stars}
        colours |= {c.m[0x9600 + r * 20 + x] & 15 for r in stars}
        strings += any(r + 1 in stars for r in stars)
check('stars reach every other row, both sides, never in strings',
      rowsets == {(x, r) for x in (0, 19) for r in range(2, 17, 2)} and not strings and 0 not in colours)

# Whole program: title, a game flown into the ceiling, game over, title again
load()                              # the start-up code has been overwritten
c.pc = sym['main']; titles = 0; games = 0
over = score_line = None
def text(at, n): return ''.join(chr(v + 64) if v < 27 else chr(v) for v in c.m[0x1E00 + at:0x1E00 + at + n])
for i in range(30_000_000):
    if c.pc == sym['title']:
        titles += 1
        if titles == 2: over = bytes(c.m[0x1E00 + 305:0x1E00 + 315])
    if c.pc == sym['new_screen']: games += 1
    if titles >= 2 and c.pc == sym['fire_held']:
        score_line = text(122, 16); break
    fire['on'] = bool(i & 0x8000) if c.pc < sym['wait_frame'] or True else False
    c.step()
check('title, four lives, game over, title', titles >= 2 and games >= 4)
check('GAME OVER shown over the room', over == bytes([41, 42, 43, 44, 0, 0, 45, 46, 44, 47]))
check('score shown afterwards', score_line is not None and score_line[:4] == 'YOUR'
      and score_line[11:] == ''.join(str(c.m[sym['score'] + i]) for i in range(5)))

from PIL import Image
pal = [(0,0,0),(255,255,255),(160,40,40),(0,255,255),(160,0,160),(0,160,0),(0,0,160),(230,230,90)]
rom = '/usr/share/vice/C128/chargen-325173-01D.bin'
if os.path.exists(rom):
    c.m[0x8000:0x8400] = open(rom, 'rb').read()[:0x400]
load(); c.pc = sym['main']
while c.pc != sym['title']: c.step()
start(3); setnum('score', 5, 0)
for _ in range(12): tick(FIRE)
img = Image.new('RGB', (160, 200))
for n in range(500):
    code, col = c.m[0x1E00 + n], c.m[0x9600 + n] & 15
    for y in range(8):
        bits = c.m[0x1C00 + code * 8 + y]
        for x in range(8):
            if col & 8: rgb = (pal[0], pal[0], pal[col & 7], pal[2])[bits >> (6 - (x & 6)) & 3]
            else: rgb = pal[col] if bits & (128 >> x) else pal[0]
            img.putpixel((n % 20 * 8 + x, n // 20 * 8 + y), rgb)
img.resize((960, 600), Image.NEAREST).save(os.path.join(root, 'build/vic.png'))
print('%d failure(s)' % fails)
sys.exit(1 if fails else 0)
