"""The 6502 for the headless tests: rad-tools' shared common/sim6502.py, plus the two things these tests use on top of it.

  hooks[addr] = fn(cpu)    a routine run in Python in place of a JSR'd one (the shared CPU's traps)
  read_hook[addr] = fn()   the byte a read of addr gives (a raster line, the joystick, the keyboard rows)
"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tools'))
import radtools                             # finds rad-tools and puts its common/ on the path
import sim6502


class CPU(sim6502.CPU):
    def __init__(s):
        super().__init__()
        s.hooks = s.traps
        s.read_hook = {}

    def rd(s, a):
        a &= 0xFFFF
        h = s.read_hook.get(a)
        return h() if h else s.m[a]
