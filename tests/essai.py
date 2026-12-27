#!/usr/bin/env python3
"""Joue à la cartouche dans VICE et compare chaque image aux règles d'origine.
essai.py cartouche.crt étiquettes.lbl dossier_captures [ntsc] [images_max]"""
import os, re, socket, struct, subprocess, sys, time
from pathlib import Path
from PIL import Image

crt, lbl, out = sys.argv[1], sys.argv[2], Path(sys.argv[3])
NTSC = "ntsc" in sys.argv
MAXF = int(sys.argv[-1]) if sys.argv[-1].isdigit() else 6000
L = {m[2]: int(m[1], 16) for m in re.finditer(r"al (\w+) \.(\S+)", open(lbl).read())}
PAL = [0x000000, 0xFFFFFF, 0x813338, 0x75CEC8, 0x8E3C97, 0x56AC4D, 0x2E2C9B, 0xEDF171, 0x8E5029,
       0x553800, 0xC46C71, 0x4A4A4A, 0x7B7B7B, 0xA9FF9F, 0x706DEB, 0xB2B2B2]
FEU, HAUT = 16, 1
# Manette simulée (37), sauf pour le clavier : elle fausse les colonnes 5 à 7.
MANETTE = "0" if "clavier" in sys.argv else "37"
CADRE = (124, 38, 476, 262)


class Vice:
    def __init__(self):
        self.p = subprocess.Popen(["x64sc", "-default", *([] if "son" in sys.argv else ["-warp"]), "-sounddev", *(["wav", "-soundarg", str(out / "son.wav")] if "son" in sys.argv else ["dummy"]), "-binarymonitor",
                                   "-binarymonitoraddress", "ip4://127.0.0.1:6502", "-controlport1device", MANETTE, "-controlport2device", MANETTE,
                                   "-ntsc" if NTSC else "-pal", "-cartcrt", crt],
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(100):
            try:
                self.s = socket.create_connection(("127.0.0.1", 6502), timeout=20)
                break
            except OSError:
                time.sleep(0.2)
        self.id = 0
        self.points = []

    def recv(self, n):
        b = b""
        while len(b) < n:
            d = self.s.recv(n - len(b))
            if not d:
                raise EOFError
            b += d
        return b

    def packet(self):
        h = self.recv(12)
        n, typ, err, rid = struct.unpack("<IBBI", h[2:])
        return typ, err, rid, self.recv(n)

    def cmd(self, c, body=b""):
        self.id += 1
        self.s.sendall(struct.pack("<BBIIB", 2, 2, len(body), self.id, c) + body)
        while True:
            typ, err, rid, data = self.packet()
            if rid == self.id:
                assert err == 0, (hex(c), err)
                return data

    def mem(self, a, n=1):
        return self.cmd(1, struct.pack("<BHHBH", 0, a, a + n - 1, 0, 0))[2:]

    def poke(self, a, data):
        self.cmd(2, struct.pack("<BHHBH", 0, a, a + len(data) - 1, 0, 0) + bytes(data))

    def stop_at(self, a):
        n = struct.unpack("<I", self.cmd(0x12, struct.pack("<HHBBBB", a, a, 1, 1, 4, 0))[:4])[0]
        self.points.append(n)
        return n

    def remove(self, n):
        self.points.remove(n)
        self.cmd(0x13, struct.pack("<I", n))

    def go(self):
        """Repart et attend le prochain point d'arrêt ; rend l'adresse."""
        self.id += 1
        self.s.sendall(struct.pack("<BBIIB", 2, 2, 0, self.id, 0xAA))
        resumed = False
        while True:
            typ, err, rid, data = self.packet()
            if typ == 0x63:
                resumed = True
            if typ == 0x62 and resumed:
                return struct.unpack("<H", data[:2])[0]

    def until(self, a):
        n = self.stop_at(a)
        while self.go() != a:
            pass
        self.remove(n)

    def joy(self, v, port=1):
        self.cmd(0xA2, struct.pack("<HH", port, 0xFF & ~v))   # lignes à 0 = enfoncé

    def shot(self, name):
        d = self.cmd(0x84, b"\1\0")
        n, w, h, ox, oy, iw, ih, bpp = struct.unpack("<IHHHHHHB", d[:17])
        px = d[4 + n:][-w * h:]
        im = Image.new("RGB", (w, h))
        im.putdata([(PAL[p & 15] >> 16, PAL[p & 15] >> 8 & 255, PAL[p & 15] & 255) for p in px])
        im = im.crop(im.getbbox() if "--brut" in sys.argv else CADRE)
        im.resize((im.width * 2, im.height * 2), 0).save(out / name)


def art(n):
    im = Image.open(Path(__file__).parent.parent / "art" / f"{n}.png").convert("L")
    return {(x, im.height - 1 - y) for y in range(im.height) for x in range(im.width) if im.getpixel((x, y)) > 128}


DINO = [art("DINO1"), art("DINO2")]
ENN = {1: [art("CACTUS")] * 2, 2: [art("BIRD1"), art("BIRD2")], 3: [art("ROCK1")] * 2, 4: [art("ROCK2")] * 2}


def hits(h, anim, ens):
    dino = {(x + 80, y + h) for x, y in DINO[anim >> 7 & 1]}
    for t, x, r in ens:
        x >>= 4
        if t and 60 < x < 100:
            if any((px + x, py + 10 * r) in dino and py + 10 * r >= 4 for px, py in ENN[t][(x >> 3) % 4 >= 2]):
                return True
    return False


def phys(y, vy, an, dx):
    y += vy
    if y < 0:
        y, vy, an = 0, 0, (an + dx) & 255
    return y, vy - 8, an


def plan(y, vy, an, dx, ens, depth=45):
    """Faut-il sauter ? None si aucune issue."""
    ens = [e for e in ens if e[0] in (1, 2) and -112 < e[1] < 5120]
    seen = set()

    def ok(y, vy, an, ens, d):
        if d == 0:
            return True
        k = (y, vy, d)
        if k in seen:
            return False
        seen.add(k)
        if hits(y >> 4, an, ens):
            return False
        nxt = [(t, x - dx, r) for t, x, r in ens]
        for jump in ((False, True) if y == 0 else (False,)):
            if ok(*phys(y, 96 if jump else vy, an, dx), nxt, d - 1):
                return True
        return False
    def essaie(jump, avance):
        seen.clear()
        return ok(*phys(y, 96 if jump else vy, an, dx), [(t, x - avance * dx, r) for t, x, r in ens], depth)
    if y or essaie(False, 3) and essaie(False, 1):      # deux images de marge
        return False
    return True if essaie(True, 1) else not essaie(False, 1)


v = Vice()
word = lambda b, i=0: struct.unpack("<h", b[i:i + 2])[0]


def tirage(lo, hi):
    w = hi << 8 | lo
    for _ in range(8):
        w = w >> 1 ^ (0xB400 if w & 1 else 0)
    return w & 255


# Moitié du temps sans rien toucher ; octets évités : 0 et le remuage par la hauteur.
TRUQUE = [(lo, hi) for lo in range(1, 256, 7) for hi in range(0, 256, 5) if all(tirage(lo ^ h, hi) > 200 for h in (0,))]


def etat():
    z = v.mem(L["dx"], L["choc"] - L["dx"] + 1)
    g = lambda n, k=1: z[L[n] - L["dx"]:L[n] - L["dx"] + k]
    b = v.mem(L["e_type"], 33)
    ens = [(b[i], struct.unpack("<h", bytes([b[7 + i], b[14 + i]]))[0], b[21 + i]) for i in range(7)]
    return dict(dx=g("dx")[0], y=word(g("y_pos", 2)), vy=word(g("y_vit", 2)), an=g("anim")[0], haut=g("haut")[0],
                de=word(g("dist_e", 2)), dr=word(g("dist_r", 2)), accu=g("accu")[0], ens=ens,
                score=int(bytes(b[28:33])))


def clavier():
    """Vraies touches envoyées à la fenêtre de VICE."""
    def x(*a):
        return subprocess.run(["xdotool", *a], check=True, capture_output=True, text=True).stdout.split()

    def images(k):
        n = v.stop_at(L["attend_image"])
        for _ in range(k):
            v.go()
        v.remove(n)

    def attend(nom, tours=400):
        n = v.stop_at(L[nom])
        m = v.stop_at(L["attend_image"])
        for _ in range(tours):
            if v.go() == L[nom]:
                v.remove(n), v.remove(m)
                return
        sys.exit(f"{nom} jamais atteint")

    def touche(k, suite):
        x("keydown", k)
        time.sleep(0.1)
        attend(suite)
        x("keyup", k)
        time.sleep(0.1)
        print(f"touche {k} -> {suite}")

    v.cmd(0xCC, b"\1")
    attend("accueil_ecran")
    images(5)
    x("windowfocus", x("search", "--onlyvisible", "--name", "VICE")[-1])
    touche("space", "nouvelle_partie")
    attend("boucle_jeu")
    # Temps de calcul : l'affichage doit finir avant le haut de l'écran (ligne 51).
    v.stop_at(L["fin_affichage"]), v.stop_at(L["marque"]), v.stop_at(L["fin_etape"])
    aff = calc = 0
    haut = 263 if NTSC else 312
    for _ in range(600):
        a = v.go()
        r = v.mem(0xD011, 2)
        li = ((r[0] >> 7) << 8 | r[1]) - 251
        li += haut if li < 0 else 0
        v.poke(L["e_type"], [1, 2, 1, 2, 0, 0, 0])      # cas chargé : 4 ennemis près du dino
        v.poke(L["e_lo"], [0x70, 0x60, 0x20, 0x30])
        v.poke(L["e_hi"], [5, 5, 5, 5])
        if a == L["fin_affichage"]:
            aff = max(aff, li)
        elif a == L["fin_etape"]:
            calc = max(calc, li)
        else:
            v.poke(L["choc"], [0])      # la partie continue malgré les chocs forcés
    print(f"affichage fini en {aff} lignes (limite {haut - 200}), étape finie en {calc} sur {haut}")
    assert 0 < aff < haut - 200 and 0 < calc < haut - 10
    for i in list(v.points):
        v.remove(i)
    v.poke(L["choc"], [0]), v.poke(L["e_type"], [0] * 7)
    for k in ("Prior", "Down", "space"):      # RESTORE sans effet ; curseur et espace sautent
        n = v.stop_at(L["fin_etape"])
        x("keydown", k)
        time.sleep(0.1)
        vol = False
        for i in range(80):
            if i == 40:
                x("keyup", k)
                time.sleep(0.1)
            assert v.go() == L["fin_etape"]
            v.poke(L["e_type"], [0] * 7)
            vol |= etat()["haut"] > 0
        v.remove(n)
        assert vol == (k != "Prior"), (k, vol)
        print(f"touche {k} : saut {vol}")
    touche("p", "pause")
    images(8)
    avant = etat()
    images(30)
    assert etat() == avant
    v.shot("7-pause.png")
    touche("p", "attend_relache")
    attend("physique")
    images(5)
    assert set(v.mem(0x4000 + 400, 80)) == {32}, "texte de pause resté à l'écran"
    v.poke(L["e_type"], [0] * 7)
    touche("Escape", "pause")
    images(8)
    touche("q", "accueil_ecran")
    images(6)
    v.shot("8-accueil.png")


try:
    if "clavier" in sys.argv:
        clavier()
        sys.exit(0)
    v.joy(0, 0), v.joy(0, 1)
    n = v.stop_at(L["accueil_ecran"])
    v.cmd(0xCC, b"\1")                    # redémarre, point d'arrêt posé
    while v.go() != L["accueil_ecran"]:
        pass
    v.remove(n)
    n = v.stop_at(L["attend_image"])
    for _ in range(6):
        v.go()
    v.remove(n)
    v.shot("1-accueil.png")
    v.joy(FEU)
    v.until(L["nouvelle_partie"])
    v.joy(0)
    v.until(L["boucle_jeu"])
    v.stop_at(L["fin_etape"])
    v.stop_at(L["fin_partie"])
    serie, groupes = 0, {}
    prev, frames, errors, kinds, maxdx, played = None, 0, 0, {}, 0, 0
    jump = False
    regs = 0
    t0 = time.time()
    while frames < MAXF and time.time() - t0 < 45:
        a = v.go()
        e = etat()
        if a == L["fin_partie"]:
            # Le choc annoncé doit être réel dans le modèle.
            assert hits(prev["y"] >> 4, prev["an"], prev["ens"]), ("choc à tort", prev)
            print("choc réel :", prev, "saut demandé :", jump)
            break
        frames += 1
        if prev:
            def verifie(nom, a, b):
                global errors
                if a != b:
                    errors += 1
                    print(f"ÉCART image {frames} {nom}: C64 {a}, modèle {b}")
            verifie("choc", False, hits(prev["y"] >> 4, prev["an"], prev["ens"]))
            spawn = prev["de"] < 0
            verifie("dx", e["dx"], min(prev["dx"] + 4, 255) if spawn and prev["dx"] < 240 else prev["dx"])
            y, vy, an = phys(prev["y"], 96 if jump and prev["y"] == 0 else prev["vy"], prev["an"], e["dx"])
            verifie("saut", (e["y"], e["vy"], e["an"], e["haut"]), (y, vy, an, y >> 4))
            if not spawn:
                verifie("distance", e["de"], prev["de"] - e["dx"])
            else:
                d = e["de"] + e["dx"]
                serie = serie + 1 if d == 512 else 1
                groupes[serie] = groupes.get(serie, 0) + 1
                assert serie <= (2 if prev["dx"] < 72 else 3 if prev["dx"] < 164 else 4), ("groupe", serie, prev["dx"])
                assert d == 512 or 20 * prev["dx"] <= d <= 20 * prev["dx"] + 32 * 252, ("distance", d)
            tot = prev["accu"] + e["dx"]
            verifie("score", (e["score"], e["accu"]), (prev["score"] + (tot >> 8), tot & 255))
            for o, w in zip(prev["ens"], e["ens"]):
                if o[0]:
                    x = o[1] - e["dx"]
                    verifie("ennemi", w[0], o[0] if x >= -112 else 0)
                    if x >= -112:
                        verifie("position", w[1:], (x, o[2]))
                elif w[0]:
                    kinds[(w[0], w[2])] = kinds.get((w[0], w[2]), 0) + 1
                    verifie("apparition", w[1], 319 * 16 - e["dx"])
        if frames % 97 == 0:            # registres des sprites = positions calculées
            sx, sh, on = v.mem(L["spr_x"], 8), v.mem(L["spr_h"])[0], v.mem(L["spr_on"])[0]
            for i, (t, x, r) in enumerate(e["ens"]):
                assert bool(on >> (i + 1) & 1) == bool(t)
                if t:
                    assert sx[i + 1] + 256 * (sh >> (i + 1) & 1) == (x >> 4) + 24
            regs += 1
        maxdx = max(maxdx, e["dx"])
        if frames in (150, 700, 1500):
            v.shot(f"2-jeu-{frames}.png")
        if e["haut"] > 25 and any(t and 40 < x >> 4 < 140 for t, x, r in e["ens"]) and not (out / "3-saut.png").exists():
            v.joy(0)
            v.shot("3-saut.png")
        if any(t == 2 and 60 < x >> 4 < 250 for t, x, r in e["ens"]) and not (out / "4-oiseau.png").exists():
            v.shot("4-oiseau.png")
        jump = bool(plan(e["y"], e["vy"], e["an"], e["dx"], e["ens"]))
        v.joy((FEU if frames & 64 else HAUT) if jump else 0, 1 if frames & 128 else 0)
        v.joy(0, 0 if frames & 128 else 1)
        if e["de"] < 0 and frames % 500 > 200:      # hasard truqué : réclame un groupe
            v.poke(L["hasard"], TRUQUE[frames % len(TRUQUE)])
        prev = e
    print(f"{frames} images, vitesse max {maxdx / 16} points/image, score {e['score']}, "
          f"groupes {groupes}, apparitions {kinds}, {regs} contrôles de sprites, {errors} écarts")
    while a != L["fin_partie"]:          # on se laisse perdre
        v.joy(0, 0), v.joy(0, 1)
        a = v.go()
    v.joy(0, 0), v.joy(0, 1)
    n = v.stop_at(L["attend_image"])
    for _ in range(8):
        v.go()
    v.shot("5-fin.png")
    final = etat()["score"]
    rec = int(bytes(v.mem(L["record"], 5)))
    assert rec == final, (rec, final)
    v.remove(n)
    # Rejouer, puis perdre tout de suite : pas de record.
    n = v.stop_at(L["attend_image"])
    for _ in range(60):
        v.go()
    v.joy(FEU)
    v.remove(n)
    v.until(L["nouvelle_partie"])
    v.joy(0)
    v.until(L["fin_partie"])
    n = v.stop_at(L["attend_image"])
    for _ in range(8):
        v.go()
    v.shot("6-perdu.png")
    assert int(bytes(v.mem(L["record"], 5))) == rec
    print("record gardé :", rec, "; deuxième score :", etat()["score"])
    sys.exit(1 if errors else 0)
finally:
    if "son" in sys.argv:                # fermeture propre : le fichier son est complété
        v.s.sendall(struct.pack("<BBIIB", 2, 2, 0, 9, 0xBB))
        time.sleep(3)
    v.p.kill()
