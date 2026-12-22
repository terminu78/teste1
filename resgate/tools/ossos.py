"""Malha com ossos: cada vértice segue os 3 ossos mais próximos, medidos por dentro do corpo."""
import json, heapq
import numpy as np
from scipy import ndimage as nd

Q = 8

def malha(fig, J, BONES, out, bias={}, STEP=34):
    """fig: máscara; J: nome -> ponto; BONES: pares de nomes; bias: osso -> folga que puxa mais pele para ele"""
    H, W = fig.shape; names = list(J); small = nd.zoom(fig.astype(float), 1 / Q, order=1) > .3; sh, sw = small.shape
    def geo(p, q): # distância por dentro do corpo até o osso: braço encostado no cabelo não se mistura
        dist = np.full(small.shape, 1e9); heap = []
        for t in np.linspace(0, 1, 60):
            x = int((p[0] + (q[0] - p[0]) * t) / Q); y = int((p[1] + (q[1] - p[1]) * t) / Q)
            if 0 <= y < sh and 0 <= x < sw and dist[y, x] > 0: dist[y, x] = 0; heapq.heappush(heap, (0., y, x))
        while heap:
            d, y, x = heapq.heappop(heap)
            if d > dist[y, x]: continue
            for dy, dx in ((0, 1), (1, 0), (0, -1), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
                v, u = y + dy, x + dx
                if 0 <= v < sh and 0 <= u < sw:
                    e = d + Q * np.hypot(dy, dx) * (1 if small[v, u] else 6)
                    if e < dist[v, u]: dist[v, u] = e; heapq.heappush(heap, (e, v, u))
        return dist
    D = np.array([geo(J[p], J[q]) for p, q in BONES])
    for b, v in bias.items(): D[b] -= v
    near = nd.binary_dilation(fig, iterations=2); ids = {}; verts = []; tris = []
    def vert(i, j):
        if (i, j) not in ids:
            x, y = min(i * STEP, W - 1), min(j * STEP, H - 1); d = D[:, min(y // Q, sh - 1), min(x // Q, sw - 1)]
            k = np.argsort(d)[:3]; v = np.exp(-(d[k] - d[k[0]]) / 24.); v /= v.sum()
            ids[i, j] = len(verts); verts.append([x, y] + [int(b) for b in k] + [round(float(b), 3) for b in v])
        return ids[i, j]
    for j in range(H // STEP + 1):
        for i in range(W // STEP + 1):
            if near[j * STEP:(j + 1) * STEP, i * STEP:(i + 1) * STEP].any():
                p, q, r, s = vert(i, j), vert(i + 1, j), vert(i + 1, j + 1), vert(i, j + 1); tris += [p, q, r, p, r, s]
    out.write_text(json.dumps(dict(size=[W, H], joints=[J[n] for n in names], names=names, bones=[[names.index(p), names.index(q)] for p, q in BONES], verts=verts, tris=tris)))
    print(out.name, len(verts), 'vértices')
