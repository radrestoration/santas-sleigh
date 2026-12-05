"""Minimal NMOS 6502 core for headless tests (documented opcodes, no decimal)."""
class CPU:
    def __init__(s):
        s.m = bytearray(65536); s.a = s.x = s.y = 0; s.sp = 0xFF; s.pc = 0
        s.c = s.z = s.n = s.v = 0; s.hooks = {}; s.read_hook = {}

    def rd(s, a):
        h = s.read_hook.get(a)
        return h() if h else s.m[a]

    def push(s, v): s.m[0x100 + s.sp] = v; s.sp = (s.sp - 1) & 255
    def pop(s): s.sp = (s.sp + 1) & 255; return s.m[0x100 + s.sp]
    def fetch(s): v = s.m[s.pc]; s.pc = (s.pc + 1) & 0xFFFF; return v
    def word(s): l = s.fetch(); return l | s.fetch() << 8
    def zw(s, z): return s.m[z] | s.m[(z + 1) & 255] << 8
    def nz(s, v): v &= 255; s.n = v >> 7; s.z = int(v == 0); return v

    def addr(s, mode):
        if mode == 'imm': a = s.pc; s.pc += 1; return a
        if mode == 'zp': return s.fetch()
        if mode == 'zpx': return (s.fetch() + s.x) & 255
        if mode == 'zpy': return (s.fetch() + s.y) & 255
        if mode == 'abs': return s.word()
        if mode == 'abx': return (s.word() + s.x) & 0xFFFF
        if mode == 'aby': return (s.word() + s.y) & 0xFFFF
        if mode == 'izx': return s.zw((s.fetch() + s.x) & 255)
        if mode == 'izy': return (s.zw(s.fetch()) + s.y) & 0xFFFF

    def adc(s, v):
        r = s.a + v + s.c
        s.v = int((~(s.a ^ v) & (s.a ^ r) & 0x80) != 0); s.c = int(r > 255); s.a = s.nz(r)

    def cmp(s, reg, v): s.c = int(reg >= v); s.nz(reg - v)

    def step(s):
        if s.pc in s.hooks:
            s.hooks[s.pc](s); lo = s.pop(); s.pc = (lo | s.pop() << 8) + 1; return
        op = s.fetch()
        if op in OPS:
            name, mode = OPS[op]
            a = None if mode == 'acc' else s.addr(mode)
            if name in ('sta', 'stx', 'sty'): s.m[a] = getattr(s, name[2]); return
            if name in ('asl', 'lsr', 'rol', 'ror', 'inc', 'dec'):
                v = s.a if a is None else s.rd(a)
                if name == 'asl': c, v = v >> 7, v << 1
                elif name == 'rol': c, v = v >> 7, v << 1 | s.c
                elif name == 'lsr': c, v = v & 1, v >> 1
                elif name == 'ror': c, v = v & 1, v >> 1 | s.c << 7
                else: c, v = s.c, v + (1 if name == 'inc' else -1)
                s.c = c; v = s.nz(v)
                if a is None: s.a = v
                else: s.m[a] = v
                return
            v = s.rd(a)
            if name in ('lda', 'ldx', 'ldy'): setattr(s, name[2], s.nz(v))
            elif name == 'adc': s.adc(v)
            elif name == 'sbc': s.adc(v ^ 255)
            elif name == 'and': s.a = s.nz(s.a & v)
            elif name == 'ora': s.a = s.nz(s.a | v)
            elif name == 'eor': s.a = s.nz(s.a ^ v)
            elif name == 'cmp': s.cmp(s.a, v)
            elif name == 'cpx': s.cmp(s.x, v)
            elif name == 'cpy': s.cmp(s.y, v)
            elif name == 'bit': s.z = int(not s.a & v); s.n = v >> 7; s.v = (v >> 6) & 1
            return
        br = {0x10: ('n', 0), 0x30: ('n', 1), 0x50: ('v', 0), 0x70: ('v', 1),
              0x90: ('c', 0), 0xB0: ('c', 1), 0xD0: ('z', 0), 0xF0: ('z', 1)}
        if op in br:
            f, want = br[op]; o = s.fetch()
            if getattr(s, f) == want: s.pc = (s.pc + o - (256 if o > 127 else 0)) & 0xFFFF
        elif op == 0x4C: s.pc = s.word()
        elif op == 0x20:
            t = s.word(); r = s.pc - 1; s.push(r >> 8); s.push(r & 255); s.pc = t
        elif op == 0x60: lo = s.pop(); s.pc = (lo | s.pop() << 8) + 1
        elif op == 0x48: s.push(s.a)
        elif op == 0x68: s.a = s.nz(s.pop())
        elif op == 0xAA: s.x = s.nz(s.a)
        elif op == 0xA8: s.y = s.nz(s.a)
        elif op == 0x8A: s.a = s.nz(s.x)
        elif op == 0x98: s.a = s.nz(s.y)
        elif op == 0x9A: s.sp = s.x
        elif op == 0xE8: s.x = s.nz(s.x + 1)
        elif op == 0xC8: s.y = s.nz(s.y + 1)
        elif op == 0xCA: s.x = s.nz(s.x - 1)
        elif op == 0x88: s.y = s.nz(s.y - 1)
        elif op == 0x18: s.c = 0
        elif op == 0x38: s.c = 1
        elif op in (0x78, 0x58, 0xD8, 0xEA): pass
        else: raise RuntimeError('opcode %02X at %04X' % (op, s.pc - 1))

OPS = {}
def _g(name, **modes):
    for m, op in modes.items(): OPS[op] = (name.rstrip('_'), m)
for n, base in (('ora', 0x00), ('and_', 0x20), ('eor', 0x40), ('adc', 0x60),
                ('lda', 0xA0), ('cmp', 0xC0), ('sbc', 0xE0)):
    _g(n, izx=base+1, zp=base+5, imm=base+9, abs=base+13, izy=base+17, zpx=base+21,
       aby=base+25, abx=base+29)
_g('sta', izx=0x81, zp=0x85, abs=0x8D, izy=0x91, zpx=0x95, aby=0x99, abx=0x9D)
for n, base in (('asl', 0), ('rol', 0x20), ('lsr', 0x40), ('ror', 0x60)):
    _g(n, zp=base+6, acc=base+10, abs=base+14, zpx=base+22, abx=base+30)
_g('dec', zp=0xC6, abs=0xCE, zpx=0xD6, abx=0xDE)
_g('inc', zp=0xE6, abs=0xEE, zpx=0xF6, abx=0xFE)
_g('ldx', imm=0xA2, zp=0xA6, abs=0xAE, zpy=0xB6, aby=0xBE)
_g('ldy', imm=0xA0, zp=0xA4, abs=0xAC, zpx=0xB4, abx=0xBC)
_g('stx', zp=0x86, abs=0x8E, zpy=0x96)
_g('sty', zp=0x84, abs=0x8C, zpx=0x94)
_g('cpx', imm=0xE0, zp=0xE4, abs=0xEC)
_g('cpy', imm=0xC0, zp=0xC4, abs=0xCC)
_g('bit', zp=0x24, abs=0x2C)
