#!/usr/bin/env python3
"""Writes face/icon_shapes.blood from the icon file of the original Paint for Mac.

    scripts/icons.py path/to/paint-for-mac/src/components/fluent-icons.ts > face/icon_shapes.blood

The shapes are Fluent UI System Icons (24 px regular), Copyright (c) Microsoft Corporation, MIT.
"""
import re
import sys

UNUSED = {"select"}

source = open(sys.argv[1], encoding="utf-8").read()
icons = re.findall(r'^  "([a-z0-9-]+)": "(.*)",?$', source, re.M)
if not icons:
    sys.exit("no icons in that file")

names, shapes = [], []
for name, body in icons:
    if name in UNUSED:
        continue
    body = body.replace('\\"', '"')
    paths = re.findall(r'<path fill="currentColor" d="([^"]+)"/>', body)
    if "".join(f'<path fill="currentColor" d="{p}"/>' for p in paths) != body:
        sys.exit(f"{name} is more than plain paths")
    names.append("".join(w.capitalize() for w in name.split("-")))
    shapes.append(paths)

print("/// The icons, as SVG paths on a square of 24. Written by scripts/icons.py, not by hand.")
print("/// Fluent UI System Icons, Copyright (c) Microsoft Corporation, MIT. See THIRD-PARTY-NOTICES.md.")
print("namespace paint\n")
print("@derive(Copy, Eq, Show) pub enum Icon { " + ", ".join(names) + " }\n")
print("pub fn Icon.shape(i: Icon) -> str {\n    match i {")
for n, s in zip(names, shapes):
    print(f'        .{n} => "{" ".join(s)}"')
print("    }\n}")
