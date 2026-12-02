#!/usr/bin/env python3
import re, sys, math, collections
a_path, b_path = sys.argv[1], sys.argv[2]
num = re.compile(r'(~-?[0-9A-Za-z.+-]+)')
def same(x, y):
    if x == y: return True
    xs, ys = num.split(x), num.split(y)
    if len(xs) != len(ys): return False
    for p, q in zip(xs, ys):
        if p == q: continue
        if p.startswith('~') and q.startswith('~'):
            try: u, v = float(p[1:]), float(q[1:])
            except ValueError: return False
            if math.isnan(u) and math.isnan(v): continue
            if abs(u - v) <= 1e-4 * max(1.0, abs(u), abs(v)): continue
        return False
    return True
A = open(a_path, encoding='utf-8').read().split('\n')
B = open(b_path, encoding='utf-8').read().split('\n')
print(f'{len(A)} vs {len(B)} lines')
bad = collections.OrderedDict(); n = 0
for i, (x, y) in enumerate(zip(A, B)):
    kx, _, vx = x.partition('\t=> '); ky, _, vy = y.partition('\t=> ')
    if kx != ky:
        print(f'KEY MISMATCH at line {i+1}:\n  {kx[:300]}\n  {ky[:300]}'); break
    if not same(vx, vy):
        n += 1
        fid = kx.split(' ')[0]
        bad.setdefault(fid, []).append((kx, vx, vy))
print(f'{n} differing lines in {len(bad)} members')
show = int(sys.argv[3]) if len(sys.argv) > 3 else 3
for fid, items in bad.items():
    print(f'\n== {fid}: {len(items)} differ')
    for kx, vx, vy in items[:show]:
        print(f'  {kx[:260]}\n    kotlin: {vx[:400]}\n    swift : {vy[:400]}')
