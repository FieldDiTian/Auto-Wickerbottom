# -*- coding: utf-8 -*-
"""How the home's stores grow, and what stands ripe and unpicked.

python3 playtest/home_stock.py NAME X Z CLUSTER...   (one kept snapshot each, any order)
"""
import re, subprocess, sys
from collections import Counter
from pathlib import Path

SEASONS = (('秋', 20), ('冬', 15), ('春', 20), ('夏', 15))
GOODS = ('cutgrass', 'twigs', 'log', 'rock_avocado_fruit', 'food')


def season(day):
    left = (day - 1) % 70
    for name, length in SEASONS:
        if left < length:
            return name
        left -= length


def saves(cluster):
    for path in Path(cluster).glob('Master/save/session/*/0*'):
        meta = path.with_suffix('.meta')
        if path.suffix or not meta.exists():
            continue
        yield int(re.search(rb'cycles=(\d+)', meta.read_bytes())[1]) + 1, path


def read(path, x, z):
    lua = Path(__file__).with_suffix('.lua')
    out = subprocess.run(['lua5.1', str(lua), str(path), x, z], capture_output=True, text=True, check=True).stdout
    goods, plants = {}, {}
    for row in (line.split('\t') for line in out.splitlines()):
        if row[0] == 'goods':
            goods[row[1]] = int(row[2])
        else:
            plants[row[1], row[2]] = row[3]
    return goods, plants


def main(name, x, z, *clusters):
    days = {}
    for cluster in clusters:
        for day, path in saves(cluster):
            days.setdefault(day, path)
    print(name, 'day season', *GOODS, '| ripe / ripe since the row before / all')
    before, last = {}, None
    for day in sorted(days):
        if last is not None and day - last < 3:
            continue
        goods, plants = read(days[day], x, z)
        ripe, stale, total = Counter(), Counter(), Counter()
        for (kind, at), state in plants.items():
            total[kind] += 1
            ripe[kind] += state == 'ripe'
            stale[kind] += state == 'ripe' and before.get((kind, at)) == 'ripe'
        print(day, season(day), *(goods[g] for g in GOODS), '|',
              ' '.join(f'{k}:{ripe[k]}/{stale[k]}/{total[k]}' for k in sorted(total) if total[k] > 2))
        before, last = plants, day


if __name__ == '__main__':
    main(*sys.argv[1:])
