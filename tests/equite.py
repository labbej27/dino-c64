#!/usr/bin/env python3
"""Chaque obstacle peut-il être évité ? Joueur idéal : on suit toutes les
hauteurs possibles du dino, image par image. « marge » : images d'erreur
tolérées de part et d'autre de chaque obstacle.
equite.py groupes | equite.py parties"""
import itertools, random, sys
from pathlib import Path
from PIL import Image
ART = Path(__file__).resolve().parent.parent / "art"


def art(n):
    im = Image.open(ART / f"{n}.png").convert("L")
    return [(x, im.height - 1 - y) for y in range(im.height) for x in range(im.width) if im.getpixel((x, y)) > 128]


H, y, v = [0], 0, 96                    # hauteurs successives d'un saut
while True:
    y += v
    v -= 8
    if y <= 0:
        break
    H.append(y >> 4)
N = len(H)
DINO = set(art("DINO1")) | set(art("DINO2"))
IMG = {"C": (art("CACTUS"), 0), **{f"O{r}": (sorted(set(art("BIRD1")) | set(art("BIRD2"))), r) for r in range(3)}}
# TOUCHE[type][x+8] : masque des étapes de saut qui touchent, x relatif au dino
TOUCHE = {t: [sum(1 << k for k in range(N) if any((px + x, py + 10 * r - H[k]) in DINO and py + 10 * r >= 4 for px, py in p))
              for x in range(-8, 17)] for t, (p, r) in IMG.items()}


def suivant(s):
    """Étapes possibles à l'image suivante : au sol, attendre ou sauter."""
    n = (s << 1) & ((1 << N) - 1)
    return n | ((s & 1) | (s >> (N - 1) & 1))


def masque(t, x, dx, marge):
    m = 0
    for k in range(-marge, marge + 1):
        p = ((x + k * dx) >> 4) - 80
        if -8 <= p <= 16:
            m |= TOUCHE[t][p + 8]
    return m


def franchissable(g, dx, marge=1):
    """En un seul saut au plus, à une image près."""
    for phase in range(0, dx, max(1, dx // 6)):
        s, pose, xs = 1, 0, [319 * 16 - phase + (512 // dx + 1) * dx * i for i in range(len(g))]
        while xs[-1] > 60 * 16 and (s or pose):
            for t, x in zip(g, xs):
                m = masque(t, x, dx, marge)
                s &= ~m
                pose &= ~m
            pose |= s >> (N - 1) & 1        # retombé : ne saute plus
            xs, s = [x - dx for x in xs], ((s << 1) & ((1 << N) - 1)) | (s & 1)
        if not (s or pose):
            return False
    return True


def partie(regle, obstacles=60, marge=0):
    """Rend le nombre d'obstacles passés avant un piège, ou None."""
    dx, ens, dist, s, n, serie = 24, [], 0, 1, 0, 1
    while n < obstacles:
        for t, x in ens:
            if 1000 < x < 1800:
                s &= ~masque(t, x, dx, marge)
        if not s:
            return n
        if dist < 0:
            colle = dx > 48 and random.randrange(256) > 200
            if regle:
                colle = colle and serie < regle(dx)
            serie = serie + 1 if colle else 1
            dist = 512 if colle else 20 * dx + 32 * sum(random.randrange(64) for _ in range(4))
            ens.append(("C" if random.randrange(256) < 200 else f"O{random.randrange(3)}", 5104))
            dx = min(dx + 4, 240)
            n += 1
        dist -= dx
        ens = [(t, x - dx) for t, x in ens if x - dx > 0]
        s = suivant(s)
    return None


# Obstacles collés au plus, selon la vitesse : la règle du jeu (src/dino.s).
def regle_jeu(dx):
    return 2 if dx < 72 else 3 if dx < 164 else 4


if __name__ == "__main__":
    if sys.argv[1] == "groupes":
        for n in map(int, sys.argv[2:] or "1234"):
            pire = {}
            for g in itertools.product(IMG, repeat=n):
                bas = [d for d in range(24 if n == 1 else 52, 241, 4) if not franchissable(g, d)]
                pire[g] = max(bas) + 4 if bas else 0
            par = {}
            for g, d in pire.items():
                par.setdefault(d / 16, []).append("".join(g))
            print(n, "collés, sûr à partir de :", {d: (len(l), l[:4]) for d, l in sorted(par.items())[-6:]})
            sols = {g: d for g, d in pire.items() if not set(g) & {"O1", "O2"}}
            for dx in range(52, 241, 4):        # la règle du jeu doit être sûre
                assert n > regle_jeu(dx) or dx >= max(pire.values()), (n, dx)
            print("   sans oiseau haut :", max(sols.values()) / 16)
    else:
        for nom, r in (("original", None), ("corrigé", regle_jeu)):
            for marge in (0, 1):
                random.seed(5)
                p = [partie(r, 60, marge) for _ in range(int(sys.argv[2]))]
                b = [x for x in p if x is not None]
                print(f"{nom}, marge {marge} : {len(b)} parties piégées sur {len(p)}", sorted(b)[:12])
