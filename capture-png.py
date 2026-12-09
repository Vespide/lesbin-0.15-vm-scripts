#!/usr/bin/env python3
"""Réduit une capture QMP locale pour inspection."""
import pathlib
import sys
sys.path.insert(0, '/2tb/anasoft/Codex/Decompilation/outils-retro/portables-analyse/python')
from PIL import Image

source = pathlib.Path(sys.argv[1])
with Image.open(source) as image:
    image.thumbnail((1280, 900))
    image.save(source.with_suffix('.png'))
