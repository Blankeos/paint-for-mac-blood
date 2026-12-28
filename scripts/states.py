#!/usr/bin/env python3
"""Writes the script that brings the window into each of its states and saves a picture of it: `states.py light|dark`."""
import sys

theme = sys.argv[1]
out = []


def shot(name):
    out.append(f"shot {theme}-{name}")


def swatch(i):
    out.append(f"click {594 + 20 * (i % 10)},{68 + 20 * (i // 10)}")


def drag(*points):
    out.append("drag " + " ".join(f"{x},{y}" for x, y in points))


def away():
    out.append("move 1000,20")


shot("start")
for tool, key in [("select", "v"), ("pencil", "p"), ("eraser", "e"), ("text", "t"), ("line", "l"), ("rect", "r"), ("ellipse", "o"), ("fill", "g"), ("eyedropper", "i"), ("hand", "h")]:
    out.append(f"type {key}")
    shot(f"tool-{tool}")
out.append("type b")
drag((260, 300), (330, 330), (400, 300), (470, 360), (560, 330))
swatch(3)
out.append("type r")
drag((560, 400), (700, 520))
swatch(7)
out.append("type g")
out.append("click 620,460")
swatch(6)
out.append("type o")
drag((300, 430), (480, 560))
out += ["click 1007,772", "click 1007,772"]
away()
shot("layers")
out.append("type v")
drag((320, 280), (520, 400))
away()
shot("select")
out += ["click 1100,364", "type v"]
drag((240, 280), (520, 400))
out += ["down 380,256", "move 440,276"]
shot("rotate")
out += ["up 440,276", "key enter", "double 1120,242"]
away()
shot("rename")
out += ["key esc", "type t", "click 420,470", "type Hello\\nPaint"]
away()
shot("text")
out.append("key esc")
for i, (name, x) in enumerate([("file", 102), ("edit", 142), ("view", 186)]):
    out.append(f"click {x},20")
    away()
    shot(f"menu-{name}")
    out.append("key esc")
out.append("key cmd+n")
shot("new")
out += ["key cmd+a", "type 9"]
shot("new-error")
out += ["key esc", "click 124,92"]
away()
shot("resize")
out += ["key esc", "type ?"]
shot("shortcuts")
out += ["key esc", "key cmd+o"]
shot("confirm")
out += ["key esc", "over on"]
shot("drop")
out += ["over off", "key esc", "key back"]
shot("toast")
print("\n".join(out))
