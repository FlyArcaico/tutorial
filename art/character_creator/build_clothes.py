# Slime Ascension — ropa clásica del creador de personajes (plantillas originales 585x559).
# Uso: blender -b --factory-startup --python build_clothes.py -- [solo=clothes,debugtemplate]
# Tonos de gris: Roblox multiplica por el color elegido (Clothing.Color3), así que lo claro
# toma el color y lo oscuro (cuero, sombras, costuras) se queda oscuro.
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ccart import C, finish, grid, lsart, smooth  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
ONLY = set()
for a in argv:
    if a.startswith("solo="):
        ONLY = set(a[5:].split(","))


def want(name):
    return not ONLY or name in ONLY


TW, TH = 585, 559
# (x, y, ancho, alto) de cada cara en la plantilla oficial
TORSO = {"F": (231, 74, 128, 128), "B": (427, 74, 128, 128), "R": (165, 74, 64, 128), "L": (361, 74, 64, 128),
         "U": (231, 8, 128, 64), "D": (231, 204, 128, 64)}
RLIMB = {"L": (19, 355, 64, 128), "B": (85, 355, 64, 128), "R": (151, 355, 64, 128), "F": (217, 355, 64, 128),
         "U": (217, 289, 64, 64), "D": (217, 485, 64, 64)}
LLIMB = {"F": (308, 355, 64, 128), "L": (374, 355, 64, 128), "B": (440, 355, 64, 128), "R": (506, 355, 64, 128),
         "U": (308, 289, 64, 64), "D": (308, 485, 64, 64)}
# Vuelta alrededor de cada pieza (píxeles desde el frente, para dibujos continuos)
TORSO_WRAP = {"F": 0, "L": 128, "B": 192, "R": 320}
LIMB_WRAP = {"F": 0, "L": 64, "B": 128, "R": 192}
# Cortes de R15 (fracción de altura): torso superior/inferior, brazo/antebrazo/mano, muslo/pierna/pie
TORSO_SPLIT = 0.81
ARM_SPLIT = (0.464, 0.881)
LEG_SPLIT = (0.458, 0.895)


def fabric_noise(H, W, seed, S):
    rng = np.random.default_rng(seed)
    n = rng.random((H, W)).astype(np.float32)
    return lsart.blur(n, 0.8 * S) - 0.5


def build_template(name, design, seed=1):
    S = 2
    H, W = TH * S, TW * S
    tone = np.zeros((H, W), np.float32)
    alpha = np.zeros((H, W), np.float32)
    noise = fabric_noise(H, W, seed, S)
    limbs = ("rarm", "larm") if design.kind == "shirt" else ("rleg", "lleg")
    for part, faces in (("torso", TORSO), (limbs[0], RLIMB), (limbs[1], LLIMB)):
        for face, (fx, fy, fw, fh) in faces.items():
            x0, y0, x1, y1 = fx * S, fy * S, (fx + fw) * S, (fy + fh) * S
            gx, gy = grid(y1 - y0, x1 - x0)
            u, v = gx / (x1 - x0), gy / (y1 - y0)
            wrap_table = TORSO_WRAP if part == "torso" else LIMB_WRAP
            P = (wrap_table[face] + u * fw) if face in wrap_table else None
            ctx = dict(part=part, face=face, u=u, v=v, P=P, w=fw, h=fh)
            t, a = design.paint(ctx)
            t = np.clip(t * (1 + noise[y0:y1, x0:x1] * 0.10), 0, 1)
            tone[y0:y1, x0:x1] = t
            alpha[y0:y1, x0:x1] = a
    img = np.zeros((H, W, 4), np.float32)
    img[..., 0] = img[..., 1] = img[..., 2] = tone
    img[..., 3] = alpha
    return finish(img, name, S)


def band(v, a, b, soft=0.004):
    return smooth(a - soft, a + soft, v) * (1 - smooth(b - soft, b + soft, v))


def full(ctx, value):
    return np.full(ctx["u"].shape, value, np.float32)


def edge_shade(ctx, k=0.10):
    """Oscurece un poco los bordes de cada cara (da volumen)."""
    u, v = ctx["u"], ctx["v"]
    e = np.minimum(np.minimum(u, 1 - u), np.minimum(v, 1 - v))
    return 1 - k * (1 - smooth(0, 0.18, e))


def diamond(u, v, cu, cv, ru, rv):
    return np.abs(u - cu) / ru + np.abs(v - cv) / rv


class Design:
    kind = "shirt"
    cloth = 0.93
    leather = 0.28


# ---------- Camisas ----------
class AdventurerShirt(Design):
    def paint(self, c):
        u, v, part, face = c["u"], c["v"], c["part"], c["face"]
        t = full(c, self.cloth) * edge_shade(c)
        if part == "torso":
            if face in ("F", "B", "L", "R"):
                belt = band(v, 0.80, 0.92)
                t = t * (1 - belt) + self.leather * belt
            if face == "F":
                buckle = np.maximum(np.abs(u - 0.5) - 0.07, np.abs(v - 0.86) - 0.045)
                t = np.where(buckle < 0, 0.85, t)
                t = np.where(np.maximum(np.abs(u - 0.5) - 0.04, np.abs(v - 0.86) - 0.02) < 0, 0.3, t)
                vneck = v - (0.28 - np.abs(u - 0.5) * 1.3)
                t = np.where(vneck < 0, 0.62, t)
                t = np.where(np.abs(vneck) < 0.02, 0.35, t)
                t = np.where((np.abs(u - 0.5) < 0.006) & (v < 0.8), t * 0.85, t)
            return t, full(c, 1.0)
        lo, hand = ARM_SPLIT
        cuff = band(v, hand - 0.12, hand)
        t = t * (1 - cuff) + 0.42 * cuff
        t = np.where(np.abs(v - (hand - 0.12)) < 0.008, 0.25, t)
        t = np.where(v > hand, self.leather + 0.05, t)
        if face == "U":
            t = full(c, self.cloth)
        return t, full(c, 1.0)


class SwordsmanShirt(Design):
    def paint(self, c):
        u, v, part, face = c["u"], c["v"], c["part"], c["face"]
        t = full(c, self.cloth) * edge_shade(c)
        if part == "torso":
            if face in ("F", "B", "L", "R"):
                t = np.where(v < 0.2, 1.0, t)  # bufanda alta
                t = np.where(np.abs(v - 0.2) < 0.012, 0.55, t)
                belt = band(v, 0.82, 0.9)
                t = t * (1 - belt) + 0.22 * belt
            if face == "F":
                t = np.where((np.abs(u - 0.5) < 0.012) & (v > 0.2), 0.4, t)
                for bv in (0.36, 0.5, 0.64):
                    r = np.hypot(u - 0.56, v - bv)
                    t = np.where(r < 0.025, 0.85, t)
                    t = np.where(np.abs(r - 0.025) < 0.006, 0.3, t)
                k = (u - 0.15) - (v - 0.22) * 0.95
                strap = (np.abs(k) < 0.06) & (v > 0.2) & (v < 0.82)
                t = np.where(strap, 0.2, t)
                t = np.where(strap & (np.abs(k) > 0.045), 0.6, t)
                t = np.where(np.maximum(np.abs(u - 0.5) - 0.06, np.abs(v - 0.86) - 0.03) < 0, 0.9, t)
            if face == "B":
                k = (u - 0.85) + (v - 0.22) * 0.95
                t = np.where((np.abs(k) < 0.06) & (v > 0.2) & (v < 0.82), 0.2, t)
            if face == "U":
                t = full(c, 1.0)
            return t, full(c, 1.0)
        lo, hand = ARM_SPLIT
        t = np.where(v < 0.2, 0.99, t)  # hombrera clara
        t = np.where(np.abs(v - 0.2) < 0.01, 0.45, t)
        t = np.where(np.abs(v - lo) < 0.006, t * 0.8, t)
        cuff = band(v, hand - 0.09, hand)
        t = t * (1 - cuff) + 0.98 * cuff
        t = np.where(v > hand, 0.18, t)  # guante oscuro
        if face == "U":
            t = full(c, 0.99)
        return t, full(c, 1.0)


class MageShirt(Design):
    def paint(self, c):
        u, v, part, face = c["u"], c["v"], c["part"], c["face"]
        t = full(c, self.cloth) * edge_shade(c, 0.14)
        if part == "torso":
            if face in ("F", "B"):
                t = np.where(np.abs(u - 0.5) < 0.16, 0.6, t)  # panel central
                t = np.where(np.abs(np.abs(u - 0.5) - 0.16) < 0.012, 0.98, t)
                for k in range(5):
                    d = diamond(u, v, 0.5, 0.12 + k * 0.16, 0.07, 0.05)
                    t = np.where(d < 1, 0.98, t)
                    t = np.where(d < 0.45, 0.6, t)
            if face in ("F", "B", "L", "R"):
                sash = band(v, 0.76, 0.9)
                t = t * (1 - sash) + 0.45 * sash
                t = np.where((np.abs(v - 0.76) < 0.008) | (np.abs(v - 0.9) < 0.008), 0.98, t)
            if face == "F":
                collar = (v < 0.16) & (np.abs(u - 0.5) < 0.42)
                t = np.where(collar, 0.55, t)
                t = np.where((np.abs(v - 0.16) < 0.01) & (np.abs(u - 0.5) < 0.42), 0.98, t)
            return t, full(c, 1.0)
        lo, hand = ARM_SPLIT
        trim = band(v, hand - 0.17, hand)
        t = t * (1 - trim) + 0.5 * trim
        if c["P"] is not None:
            pattern = (np.abs(((c["P"] / 16.0) % 1) - 0.5) * 2 + np.abs((v - (hand - 0.085)) / 0.06)) < 0.9
            t = np.where(pattern & (trim > 0.5), 0.98, t)
        t = np.where(v > hand, 0.9 * self.cloth, t)
        if face == "U":
            t = full(c, self.cloth)
        return t, full(c, 1.0)


class RangerShirt(Design):
    def paint(self, c):
        u, v, part, face = c["u"], c["v"], c["part"], c["face"]
        shirt, vest = 0.97, 0.62
        if part == "torso":
            t = full(c, vest) * edge_shade(c, 0.15)
            if face == "F":
                half = 0.08 + v * 0.12
                t = np.where(np.abs(u - 0.5) < half, shirt, t)
                t = np.where(np.abs(np.abs(u - 0.5) - half) < 0.012, 0.3, t)
                for lv in (0.3, 0.45, 0.6):
                    t = np.where((np.abs(v - lv) < 0.008) & (np.abs(u - 0.5) < 0.08 + lv * 0.12), 0.35, t)
                for pu in (0.2, 0.8):
                    pk = (np.abs(u - pu) < 0.1) & (np.abs(v - 0.52) < 0.07)
                    t = np.where(pk, vest * 0.85, t)
                    t = np.where(pk & (np.abs(v - 0.46) < 0.01), 0.3, t)
            if face in ("F", "B", "L", "R"):
                t = np.where(v < 0.12, 0.75, t)  # capucha caída
                t = np.where(np.abs(v - 0.12) < 0.01, 0.3, t)
                belt = band(v, 0.82, 0.9)
                t = t * (1 - belt) + 0.26 * belt
            if face == "U":
                t = full(c, 0.75)
            return t, full(c, 1.0)
        lo, hand = ARM_SPLIT
        # manga remangada: tela hasta el codo, luego piel (transparente) y brazal de cuero
        t = full(c, shirt) * edge_shade(c)
        roll = band(v, lo - 0.07, lo + 0.01)
        t = t * (1 - roll) + 0.85 * roll
        t = np.where(np.abs(v - (lo - 0.07)) < 0.008, 0.6, t)
        a = np.where(v > lo + 0.01, 0.0, 1.0).astype(np.float32)
        bracer = band(v, hand - 0.2, hand) > 0.5
        t = np.where(bracer, 0.3, t)
        t = np.where(bracer & (np.abs(v - (hand - 0.1)) < 0.01), 0.6, t)
        a = np.maximum(a, bracer.astype(np.float32))
        if face == "U":
            t, a = full(c, shirt), full(c, 1.0)
        return t, a


class KnightShirt(Design):
    def paint(self, c):
        u, v, part, face = c["u"], c["v"], c["part"], c["face"]
        t = full(c, 0.8) * edge_shade(c, 0.12)
        if c["P"] is not None:  # acolchado en rombos (gambesón)
            a_ = (c["P"] + v * c["h"]) / 12.0
            b_ = (c["P"] - v * c["h"]) / 12.0
            q = (np.abs((a_ % 1) - 0.5) < 0.04) | (np.abs((b_ % 1) - 0.5) < 0.04)
            t = np.where(q, t * 0.78, t)
        if part == "torso":
            if face in ("F", "B"):
                tab = np.abs(u - 0.5) < 0.27  # sobreveste
                t = np.where(tab, 0.98, t)
                t = np.where(np.abs(np.abs(u - 0.5) - 0.27) < 0.014, 0.4, t)
                if face == "F":
                    d = diamond(u, v, 0.5, 0.42, 0.13, 0.17)
                    t = np.where(d < 1, 0.5, t)
                    t = np.where(d < 0.62, 0.98, t)
                    t = np.where(d < 0.3, 0.5, t)
            if face in ("F", "B", "L", "R"):
                belt = band(v, 0.8, 0.88)
                t = t * (1 - belt) + 0.25 * belt
            return t, full(c, 1.0)
        lo, hand = ARM_SPLIT
        t = np.where(v > hand - 0.16, 0.5, t)  # guantelete
        t = np.where(np.abs(v - (hand - 0.16)) < 0.01, 0.2, t)
        t = np.where(v > hand, 0.32, t)
        return t, full(c, 1.0)


class TravelerShirt(Design):
    def paint(self, c):
        u, v, part, face = c["u"], c["v"], c["part"], c["face"]
        t = full(c, 0.95) * edge_shade(c)
        if part == "torso":
            if face in ("F", "B", "L", "R"):
                t = np.where(v < 0.17, 0.55, t)  # pañuelo al cuello
                belt = band(v, 0.84, 0.9)
                t = t * (1 - belt) + 0.3 * belt
            if face == "F":
                tail = (np.abs(u - 0.36) < 0.08 - v * 0.05) & (v < 0.5)
                t = np.where(tail, 0.55, t)
                t = np.where((np.abs(u - 0.5) < 0.012) & (v > 0.17) & (v < 0.45), 0.5, t)
                strap = np.abs((u - 0.85) + (v - 0.15) * 0.85) < 0.035  # correa de la bolsa
                t = np.where(strap & (v > 0.15) & (v < 0.84), 0.3, t)
            return t, full(c, 1.0)
        lo, hand = ARM_SPLIT
        a = (v < lo * 0.62).astype(np.float32)  # manga corta
        t = np.where(np.abs(v - lo * 0.6) < 0.02, 0.8, t)
        if face == "U":
            a = full(c, 1.0)
        return t, a


# ---------- Pantalones ----------
class Pants(Design):
    kind = "pants"
    cloth = 0.9

    def legs(self, c, t):
        return t

    def paint(self, c):
        v, face = c["v"], c["face"]
        t = full(c, self.cloth) * edge_shade(c)
        if c["part"] == "torso":
            # solo la cintura (el torso de arriba lo tapa la camisa)
            if face in ("F", "B", "L", "R"):
                a = (v > TORSO_SPLIT - 0.02).astype(np.float32)
            else:
                a = full(c, 1.0 if face == "D" else 0.0)
            waist = band(v, 0.82, 0.9)
            return t * (1 - waist) + 0.3 * waist, a
        if face == "U":
            return t, full(c, 1.0)
        return self.legs(c, t), full(c, 1.0)


class AdventurerPants(Pants):
    def legs(self, c, t):
        u, v = c["u"], c["v"]
        lo, foot = LEG_SPLIT
        t = np.where(np.abs(v - lo) < 0.03, 0.6, t)  # rodilla
        for k in range(4):  # vendas en la espinilla
            wv = lo + 0.08 + k * 0.07
            t = np.where(np.abs(v - wv - (u - 0.5) * 0.05) < 0.012, 0.55, t)
        return t


class SwordsmanPants(Pants):
    cloth = 0.85

    def legs(self, c, t):
        u, v = c["u"], c["v"]
        lo, foot = LEG_SPLIT
        for k in range(3):  # correas
            wv = lo + 0.06 + k * 0.1
            t = np.where(np.abs(v - wv) < 0.018, 0.25, t)
            t = np.where(np.abs(v - wv) < 0.006, 0.7, t)
        if c["face"] in ("L", "R"):
            t = np.where(np.abs(u - 0.5) < 0.08, 0.98, t)  # franja lateral
        return t


class MagePants(Pants):
    def legs(self, c, t):
        u, v = c["u"], c["v"]
        lo, foot = LEG_SPLIT
        trim = band(v, lo - 0.2, lo - 0.12)  # bajo de la túnica
        t = t * (1 - trim) + 0.98 * trim
        if c["face"] == "F":
            t = np.where((np.abs(u - 0.5) < 0.06) & (v < lo - 0.2), 0.6, t)
        return t


class RangerPants(Pants):
    cloth = 0.8

    def legs(self, c, t):
        u, v = c["u"], c["v"]
        lo, foot = LEG_SPLIT
        if c["face"] in ("L", "R"):
            pk = (np.abs(u - 0.5) < 0.3) & (np.abs(v - 0.26) < 0.09)
            t = np.where(pk, 0.7, t)
            t = np.where(pk & (np.abs(v - 0.18) < 0.012), 0.3, t)
        for k in range(6):  # vendas
            wv = lo + 0.03 + k * 0.06
            t = np.where(np.abs(v - wv + (u - 0.5) * 0.06) < 0.01, 0.6, t)
        return t


class KnightPants(Pants):
    cloth = 0.78

    def legs(self, c, t):
        u, v = c["u"], c["v"]
        lo, foot = LEG_SPLIT
        if c["face"] == "F":
            guard = (v > 0.05) & (v < lo - 0.03) & (np.abs(u - 0.5) < 0.38)  # quijote
            t = np.where(guard, 0.98, t)
            t = np.where(guard & ((np.abs(v - 0.2) < 0.01) | (np.abs(v - 0.33) < 0.01)), 0.55, t)
        t = np.where(np.abs(v - lo) < 0.035, 0.98, t)
        return t


class TravelerPants(Pants):
    def legs(self, c, t):
        v = c["v"]
        lo, foot = LEG_SPLIT
        roll = band(v, foot - 0.12, foot - 0.04)  # bajos remangados
        t = t * (1 - roll) + 0.75 * roll
        t = np.where(np.abs(v - (foot - 0.12)) < 0.008, 0.5, t)
        return t


OUTFITS = {
    "Adventurer": (AdventurerShirt(), AdventurerPants()),
    "Swordsman": (SwordsmanShirt(), SwordsmanPants()),
    "Mage": (MageShirt(), MagePants()),
    "Ranger": (RangerShirt(), RangerPants()),
    "Knight": (KnightShirt(), KnightPants()),
    "Traveler": (TravelerShirt(), TravelerPants()),
}

if want("clothes"):
    for i, (oid, (shirt, pants)) in enumerate(OUTFITS.items()):
        build_template(f"Shirt_{oid}.png", shirt, seed=10 + i)
        build_template(f"Pants_{oid}.png", pants, seed=40 + i)

if want("debugtemplate"):
    # Plantilla de prueba: cada cara de un color, con una marca negra arriba a la izquierda
    img = lsart.blank(TH, TW)
    colors = {"F": C(230, 60, 60), "B": C(60, 90, 230), "L": C(60, 200, 90), "R": C(240, 220, 60),
              "U": C(255, 255, 255), "D": C(30, 30, 30)}
    for faces in (TORSO, RLIMB, LLIMB):
        for face, (fx, fy, fw, fh) in faces.items():
            img[fy : fy + fh, fx : fx + fw, :3] = colors[face]
            img[fy : fy + fh, fx : fx + fw, 3] = 1
            img[fy : fy + 12, fx : fx + 12, :3] = 0
    finish(img, "_debug_template.png")
