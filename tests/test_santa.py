#!/usr/bin/env python3
"""Headless tests: run routines of the built program on a bare 6502 core."""
import os, sys
sys.path.insert(0, os.path.dirname(__file__))
from sim6502 import CPU

root = os.path.join(os.path.dirname(__file__), '..')
sym = {}
for line in open(os.path.join(root, 'build/santa.lbl')):
    _, a, n = line.split()
    sym[n.lstrip('.')] = int(a, 16)
prg = open(os.path.join(root, 'build/santa.prg'), 'rb').read()

c = CPU()
c.m[0x801:0x801 + len(prg) - 2] = prg[2:]
raster = [250]
def next_raster():
    raster[0] = 251 if raster[0] != 251 else 252
    return raster[0]
c.read_hook[0xD012] = next_raster
keys = []
def getin(cpu):
    cpu.a = keys.pop(0) if keys else 0
    cpu.nz(cpu.a)
c.hooks[0xFFE4] = getin
joy = {'v': 0xFF}
c.read_hook[0xDC00] = lambda: joy['v']
down = set()                        # keys held: (column, row)
def rows():
    v = 0xFF
    for col, row in down:
        if not c.m[0xDC00] & (1 << col): v &= ~(1 << row)
    return v & 0xFF
c.read_hook[0xDC01] = rows

def call(name, a=0, x=0, limit=3_000_000):
    c.a, c.x, c.sp = a, x, 0xFF
    c.push(0xFF); c.push(0xFE); c.pc = sym[name]
    for _ in range(limit):
        if c.pc == 0xFFFF: return
        c.step()
    raise AssertionError(name + ' did not return')

def b(n): return c.m[sym[n]]
def w(n): return c.m[sym[n]] | c.m[sym[n] + 1] << 8
def sb(n, v): c.m[sym[n]] = v & 255
def sw(n, v): sb(n, v); c.m[sym[n] + 1] = (v >> 8) & 255

def start(stage=1):
    sb('lives', 4); sw('score', 0); sb('tres', 0); sb('extra', 0); sb('stage', stage)
    call('reset_presents'); call('new_screen')

def tick(inp=0):
    sb('input', inp); call('tick')

def place(x, y, speed=0):
    sw('xpos', x); sw('ypos', y); sb('speed', speed); sb('walk', 0); sb('started', 1)

LEFT, RIGHT, FIRE = 1, 2, 4
fails = 0
def check(what, ok):
    global fails
    print(('ok   ' if ok else 'FAIL ') + what)
    fails += not ok

rom = '/usr/share/vice/C64/chargen-901225-01.bin'
if os.path.exists(rom):                    # so rendered text is readable
    c.m[0xD000:0xD200] = open(rom, 'rb').read()[:0x200]
call('init')
start()
for _ in range(100): tick()
check('sleigh waits in the shaft until first input', w('ypos') == 40 and b('alive'))

# Take off straight up out of the shaft.
for _ in range(6): tick(FIRE)
for _ in range(4): tick()
print('     (y after take-off: %d)' % w('ypos'))
check('take-off from shaft survives', b('alive') and w('ypos') > 80 and w('fuel') == 394)

start(); place(300, 700)
for _ in range(60):
    tick()
    if not b('alive'): break
check('free fall ends in a crash and costs a life', not b('alive') and b('lives') == 3)

# Every present: walk into it along its ledge, starting just clear of it.
def walk_into(n):
    left = n < 4
    place(196 if left else 1020, ty[n])
    sb('walk', 1)
    tick(LEFT if left else RIGHT)

start()
ty = [672, 512, 354, 226] * 2
for n in range(8):
    before = b('tres')
    walk_into(n)
    check('present %d collected' % (n + 1), b('tres') == before + 1 and b('alive'))
check('score 800 for eight presents', w('score') == 800)

# Leaving by the shaft with all eight.
place(628, 32, -4)
tick()
check('escape: bonus 400, next screen', not b('alive') and b('stage') == 2
      and w('score') == 1200 and b('tres') == 0 and b('lives') == 4)

start(); place(628, 32, -4); tick()
check('leaving without presents is fatal', not b('alive') and b('lives') == 3)

# Landing on the middle ledge floor (row 11, columns 5-7): slow is safe, fast is not.
def drop(speed):
    start(); place(5 * 64 + 40, 800 - 11 * 32 + 12, speed)
    for _ in range(8):
        tick()
        if not b('alive') or b('walk'): break
    return b('alive'), b('walk')
check('gentle landing', drop(-2) == (1, 1))
check('hard landing crashes', drop(-14)[0] == 0)

for stage in (2, 3, 7):
    start(stage); place(628, 40); sb('started', 1)
    for i in range(400):
        sb('walk', 1); sb('speed', 0); place(300, 700); tick()
        if not (11 <= b('sy') <= 51 and 2 <= b('by') <= 23): break
    check('stage %d enemies stay in range' % stage, i == 399)

start(); sw('score', 1900); walk_into(0)
check('extra life at 2000', b('lives') == 5 and w('score') == 2000)

start(); walk_into(0)
check('pickup beep is sounding', c.m[0xD40B] == 0x41)
for _ in range(15): call('wait_frame')
check('pickup beep stops after a quarter second', c.m[0xD40B] == 0x40)

del c.read_hook[0xDC00]              # keyboard: no joystick on the lines
for name, key in (('space', (7, 4)), ('return', (0, 1))):
    down.clear(); down.add(key)
    call('read_input'); check(name + ' thrusts', b('input') == 4)
    call('space_or_fire'); check(name + ' continues', c.z == 1)
down.clear(); call('read_input'); idle = b('input')
call('space_or_fire'); check('no key, nothing happens', idle == 0 and c.z == 0)
c.read_hook[0xDC00] = lambda: joy['v']

def name_of(r):
    a = sym['hinames'] + r * 20
    return bytes(c.m[a:a + 20])
sw('score', 950); call('insert_score')
check('950 goes in at rank 2', b('rank') == 2 and c.m[sym['hiscore_lo'] + 3] == 900 & 255
      and name_of(3)[:3] == bytes([84, 8, 5]))
keys[:] = [0x41, 0x42, 20, 0x43, 13]
call('print_table'); call('enter_name')
check('name entry with delete', name_of(2).rstrip() == bytes([1, 3]))
sw('score', 10); call('insert_score')
check('low score not placed', b('rank') == 0)

# Whole program from the start: answer the prompts, play one game to the end.
c.pc = sym['main']; keys[:] = [ord('Y')]; seen = set()
joy['v'] = 0xEF
names = ('new_screen', 'game_over', 'high_scores', 'newgame')
for i in range(40_000_000):
    for n in names:
        if c.pc == sym[n]: seen.add(n)
    if c.pc == sym['wait_tick']:            # hold fire: thrust into the ceiling
        joy['v'] = 0xEF
    if c.pc == sym['high_scores']: keys[:] = [13]
    if c.pc == sym['insert_score']: joy['v'] = 0xFF
    if c.pc == sym['print_table'] and 'high_scores' in seen: joy['v'] = 0xFF
    c.step()
    if c.pc == sym['space_or_fire']:        # press and let go at the prompts
        joy['v'] = 0xFF if i & 0x10000 else 0xEF
    if 'high_scores' in seen and c.pc == sym['newgame']:
        seen.add('again'); break
check('full game loop: play, game over, table, new game',
      {'new_screen', 'game_over', 'high_scores', 'again'} <= seen)

# Render the game screen from simulated memory, for a visual check.
from PIL import Image
pal = {0: (0, 0, 0), 1: (255, 255, 255), 2: (136, 0, 0), 7: (238, 238, 119)}
start(3)
for _ in range(30): sb('walk', 1); place(628, 40); tick(FIRE if _ < 1 else 0)
img = Image.new('RGB', (320, 200))
for cell in range(1000):
    code, col = c.m[0x400 + cell], c.m[0xD800 + cell] & 15
    for y in range(8):
        bits = c.m[0x3800 + code * 8 + y]
        for x in range(8):
            if col & 8:
                v = (bits >> (6 - (x & 6))) & 3
                rgb = pal[(0, 2, 7, col & 7)[v]]
            else:
                rgb = pal[col] if bits & (128 >> x) else pal[0]
            img.putpixel((cell % 40 * 8 + x, cell // 40 * 8 + y), rgb)
img.resize((960, 600), Image.NEAREST).save(os.path.join(root, 'build/screen.png'))
# Average tick length over many ticks, in frames
frames = [0]
c.hooks.pop(sym['wait_frame'], None)
def frames_for(stage, n=100):
    sb('stage', stage); sb('acc', 0); count = 0
    c.sp = 0xFF
    for _ in range(n):
        c.a = c.x = 0; c.sp = 0xFF; c.push(0xFF); c.push(0xFE); c.pc = sym['wait_tick']
        while c.pc != 0xFFFF:
            if c.pc == sym['wait_frame']: count += 1
            c.step()
    return count / n
f = [frames_for(s) for s in (1, 2, 3)]
check('tick lengths 2.6, 2.6, 3.9 frames', f == [2.6, 2.6, 3.9])
print('%d failure(s)' % fails)
sys.exit(1 if fails else 0)
