#!/usr/bin/env python3
import sys
import yaml
from jinja2 import Template

if len(sys.argv) != 3:
    sys.exit("Usage: render_config.py <input.yaml> <output.yaml>")

with open(sys.argv[1], "r", encoding="utf-8") as f:
    rendered = f.read()

# Dwa przebiegi rozwiązują również zagnieżdżone szablony (zmienna w zmiennej)
for _ in range(2):
    data = yaml.safe_load(rendered) or {}
    rendered = Template(rendered).render(**data)

with open(sys.argv[2], "w", encoding="utf-8") as f:
    f.write(rendered)

