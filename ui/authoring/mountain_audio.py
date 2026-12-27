"""Bake in-game mountain racing Foley. Run via ui/authoring/rebuild audio.

The source files and edit times are independent of the engine. The scene
only needs the exported WAVs and sound_bank.gd.
"""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from scipy.io import wavfile

from foley_edit import RATE, FILES, Hit as H, Layer as L, bed, event, verify_pcm

UI = Path(__file__).resolve().parents[1]
# Edited separately by mixtape.py from the original studio recording.
ACCENTS = ("ratchet", "afterburn", "strike", "slam", "rebound", "aircut", "split")
BODIES = ("tin", "skiff", "cart", "latex", "chair")
# First ground contact and settling in vehicles/puppet.gd and game animation.
CONTACT = (.70, .54, .63, .58, .48)
SETTLE = (.98, .75, .86, .85, .82)


def continuous():
    # Stereo locations. Keep birds and drips sparse within a long loop.
    yield "alpine", bed(11.21,
        L("place", .34, 11.89, 0, 75, 8300), L("air", .34, 8.57, -8, 55, 430, -.19),
        L("woods", .90, 6.65, -16, 680, 5300, .35, 2, 3.31), level=-19.3)
    yield "grove", bed(13.07,
        L("woods", .86, 13.44, 0, 370, 9600),
        L("place", .60, 11.57, -3.2, 90, 3400, -.21),
        L("place", 24.25, 31.88, -14, 430, 7700, .55, 2, 1.54), level=-19.8)
    yield "tarmac", bed(6.34,
        L("rolling", .4, 7.36, 0, 76, 4400),
        L("concrete", 1.52, 7.64, -9, 165, 5600, -.12),
        L("rolling", 10.03, 15.39, -14, 1200, 7900, .38, 1, 3.76), level=-18.4)
    yield "gravel", bed(6.82,
        L("rolling", 8.67, 15.62, 0, 64, 8300),
        L("rolling", 16.55, 23.39, -4, 210, 7900, -.27),
        L("rolling", .81, 7.28, -2.5, 65, 610, .27, 1, 1.41))
    yield "timber", bed(4.81,
        L("ground", 9.08, 15.38, -2.5, 53, 1800), L("deck", 1.44, 9.8, 0, 85, 4100, -.26),
        L("rolling", .72, 6.53, -6, 81, 4100, .18, 1, 2.34), level=-18.2)
    yield "spray", bed(6.08,
        L("ground", 16.62, 23.62, 0, 200, 9900),
        L("woods", 17.70, 24.77, -4, 340, 9200, .31),
        L("sodaFresh", 5.55, 10.68, -12, 1750, 10300, -.52, 1, 2.34), level=-18.7)
    # The outer snow shelf and its two short ice patches can be crossed
    # without moving onto the adjacent planks. Each needs its own contact.
    yield "powder", bed(6.03,
        L("crust", 3.22, 9.91, 0, 82, 6540),
        L("crust", 1.93, 6.83, -6, 73, 1270, .18, 1, 1.89),
        L("air", .68, 8.17, -10, 260, 4400, -.26), stereo=False, level=-18.2)
    yield "ice", bed(4.71,
        L("crust", 10.68, 17.83, 0, 256, 7920),
        L("rolling", .98, 5.86, -3, 72, 731, -.13),
        L("crust", 13.08, 17.74, -8, 450, 4320, .24, 1, 2.28), stereo=False, level=-19.1)
    yield "scrub", bed(3.44,
        L("slide", .58, 3.49, -4, 184, 2850),
        L("rolling", 1.13, 6.6, 0, 180, 6400),
        L("concrete", 17.47, 20.92, -6, 230, 6100, 0, 1, 1.22), stereo=False, level=-18.8)
    # Axle load and freehub remain independent of surface and wind.
    yield "load", bed(9.17,
        L("hubs", 3.39, 8.29, -4, 45, 1950, -.17, 2),
        L("rolling", .51, 7.56, 0, 65, 670, .07),
        L("concrete", 1.56, 7.66, -10, 140, 2340, .09, 2, 2.17),
        L("hubs", .41, 2.91, -11, 91, 2400, .33, 3, 1.86), level=-17.6)
    yield "coast", bed(5.63,
        L("hubs", 10.06, 16.64, 0, 129, 5800),
        L("rolling", .68, 6.71, -2, 73, 550), stereo=False, level=-18.8)
    yield "wind", bed(8.43,
        L("air", .11, 8.62, 0, 104, 7100),
        L("place", 1.03, 11.56, -9, 250, 8000, -.32, 1, 1.23),
        L("boostair", 6.44, 15.29, -15, 420, 8800, .34), level=-19.6)
    yield "pressure", bed(7.81,
        L("air", 9.29, 17.62, 0, 40, 490),
        L("air", .51, 8.17, -7, 130, 1490, -.18, 1, 3.12), level=-17.1)
    yield "collar", bed(5.37,
        L("air", 18.19, 24.69, 0, 151, 6100, .18),
        L("snap", .18, 5.47, -12, 300, 2800, -.48), level=-21.2)
    yield "surge", bed(8.61,
        L("boostair", 6.15, 15.71, -4, 205, 4100, .10),
        L("air", 9.45, 17.78, 0, 78, 640, -.04),
        L("hubs", 5.4, 8.04, -8, 115, 1790, .36, 4, 4.51), level=-18.6)
    yield "falls", bed(5.89,
        L("place", 32.21, 39.72, 0, 74, 8800),
        L("woods", 17.7, 24.47, -10, 90, 5200), stereo=False, level=-18.3)
    yield "rill", bed(6.81,
        L("place", 24.39, 31.74, -2, 210, 9500, -.25),
        L("woods", 17.10, 24.73, 0, 280, 8800, .24),
        L("place", 32.48, 39.73, -9, 88, 4100), level=-19.4)
    # Point sources for the five cars. Their positions come from ui/audio.gd.
    yield "tin", bed(4.52,
        L("bodies", 7.47, 13.22, -4, 103, 2500), L("hubs", .22, 2.95, 0, 90, 1800, 0, 2),
        L("bodies", .34, 5.31, -9, 520, 2800), stereo=False, level=-18.6)
    yield "skiff", bed(5.23,
        L("bodies", 14.33, 20.72, 0, 86, 3600),
        L("deck", 3.13, 8.63, -7, 102, 3200), stereo=False, level=-17.9)
    yield "cart", bed(4.68,
        L("bodies", .14, 5.55, -1.9, 187, 5700), L("hubs", 3.49, 8.2, 0, 81, 1100),
        L("rolling", 10.42, 14.77, -9, 362, 5100), stereo=False, level=-19.4)
    yield "latex", bed(3.78,
        L("bodies", 21.34, 24.99, 0, 85, 3100),
        L("snap", .39, 5.39, -5, 320, 3500), L("place", 25.3, 31.25, -11, 150, 2640),
        stereo=False, level=-19.7)
    yield "chair", bed(4.96,
        L("hubs", 17.59, 23.86, -2, 81, 7700), L("hubs", 10.38, 16.55, 0, 122, 2200),
        L("bodies", .83, 5.12, -8, 530, 3800), stereo=False, level=-18.8)


# Three isolated takes of each accent, shared by the UI and on-course sound.
def kick(i, gain, speed=1., at=0.):
    t = (0., 1.55, 3.)[i]
    return H("kit", t, t+.38, at, gain, speed, 47, 1800, decay=.121)


def rim(i, gain, speed=1., at=0.):
    t = (4.46, 5.46, 6.96)[i]
    return H("kit", t, t+.22, at, gain, speed, 166, 8200)


def scratch(i, gain, speed=1., at=0.):
    t = (3.30, 4.02, 4.72)[i]
    return H("vinyl", t, t+.34, at, gain, speed, 260, 7900, decay=.21)


# Individual cut points are source times. H arguments after the source range
# are delay, level in dB, playback ratio, low cut, high cut and pan.
def buttons():
    for i in range(3):
        tick = (.64, 1.91, 3.15)[i]
        switch = (.25, 1.45, 2.58)[i]
        cap = (13.12, 14.67, 17.3)[i]
        tab = (6.52, 7.2, 8.29)[i]
        yield "select", event(.147, rim(i, -1, 1.11+.025*i),
            H("switches", switch-.085, switch+.14, .004, -6, .88+i*.032, 190, 7400),
            H("vinyl", 1.33, 1.49, .015, -9, .85+.054*i, 90, 2100), level=-17.3)
        yield "cap_pick", event(.224,
            H("switches", cap-.053, cap+.25, 0., 0, (.88, .94, .84)[i], 350, 7130),
            H("rattle", tab-.043, tab+.12, .005, (-6, -3, -4.5)[i], 1.27, 110, 4300),
            H("kit", 14.42+i, 14.71+i, .008, -5, 1.14, 1180, 10000),
            H("clock", tick-.043, tick+.10, .022, -10, 1.2, 470, 7500), level=-16.3)
        yield "star_pick", event(.48, scratch(i, -7, 1.48, .014),
            H("clock", (5.25, 8.38, 5.25)[i], (6.1, 9.26, 6.1)[i], 0., -4., (.85, .91, .98)[i], 330, 5700, decay=.143),
            H("switches", cap-.054, cap+.27, (.033, .066, .047)[i], 0, 1.04, 140, 7060),
            H("switches", 20.28+i*.045, 20.72, .02, -8, 1.18, 634, 7000, decay=.137),
            stereo=True, level=-15.8)
        spray = (0., 3.07, 18.68)[i]
        yield "fizz_open", event(.847,
            H("rattle", 22.63, 22.96, 0., -2, 1.13-.05*i, 182, 7000),
            H("sodaFresh", spray, spray+.86, .021, 0, 1.12-.08*i, 140, 7300, decay=.37),
            H("sodaFresh", 5.54+.95*i, 6.52+.95*i, .083, -9, 1.13, 900, 8150, .27, False, .258),
            H("sodaFresh", 11.33, 11.64, .046, -7, .62+.05*i, 50, 1400, -.19),
            stereo=True, level=-14.4)
    yield "pull_tab", event(.32, H("switches", 7.14, 7.31),
                            H("switches", 7.34, 7.64, .063, -3, .94),
                            H("sodaFresh", 5.6, 5.93, .071, -13, 1.27, snap=False), level=-16.4)
    yield "citrus", event(.623, H("wet", 19.67, 20.5, 0., 0, 1.4, 170, 8300),
                          H("bodies", 22.1, 22.59, .03, -7, 1.12, 100, 1600, -.18),
                          H("wet", 24.59, 24.99, .082, -12, 1.12, 270, 3800, .18),
                          stereo=True, level=-15.9)
    yield "prize", event(.87, rim(1, -3, .95), scratch(0, -3, 1.24, .03),
                         H("switches", 20.13, 21.1, .19, -4, 1.13, 570, 7500, -.19),
                         H("clock", 8.36, 9.37, .266, -6, 1.21, 430, 7400, .16),
                         stereo=True, level=-15.)
    # Leave space for the first count at 200 ms.
    yield "start", event(.21, H("vinyl", 2.02, 2.38, 0, -1, 1.59, 230, 7900),
                         H("switches", 6.54, 6.94, .002, -3, .92), level=-15.)
    yield "count", event(.275, rim(0, 0, .83), kick(2, -5, 1.28),
                         H("kit", 13.96, 14.35, .009, -9, 1.06, 850, 9600), level=-14.8)
    yield "go", event(.73, kick(1, -2), H("kit", 8.95, 9.62, .003, -2, 1.01, 110, 9300),
                      H("kit", 17.46, 18.88, .009, -7, 1.11, 610, 10300, .18),
                      H("tension", 18.06, 18.56, .023, -7, .88, 74, 1670),
                      H("breeze", 18.42, 19.08, .021, -8, .77), stereo=True, level=-12.8)
    yield "line", event(1.52, kick(0, -2), H("kit", 11.95, 12.61, 0., -3, .93),
                        H("vinyl", 10.61, 12.48, .042, -4, 1.25, 230, 8100, -.13),
                        H("kit", 10.41, 10.89, .32, -7, 1.12, 140, 7300, .13),
                        H("kit", 17.43, 18.98, .434, -6, .85, 670, 11000, .21),
                        H("breeze", 1.36, 3.52, .007, -9, 1.59, 58, 4700, .25, False, .56),
                        stereo=True, level=-13.8)
    yield "applause", event(2.43, H("appla", 3.15, 5.86, hi=6900, snap=False), stereo=True, level=-15.2)
    yield "cheer", event(4.31, H("finish", 7.06, 12.47, hi=7100), stereo=True, level=-14.7)


# Material accents play on a hard suspension compression and at car select.
def flex(body, i, at=0., gain=0., pan=0.):
    if body=="tin":
        a = (2.79, 4.57)[i]
        return H("rattle", a, a+.47, at, gain, (.77, .84)[i], 70, 5100, pan)
    if body=="skiff":
        a = (14.49, 19.09)[i]
        return H("bodies", a, a+.53, at, gain, (1.11, .86)[i], 110, 5800, pan)
    if body=="cart":
        a = (1.21, 4.02)[i]
        return H("bodies", a, a+.32, at, gain, (.78, 1.08)[i], 160, 6800, pan)
    if body=="latex":
        a = (21.94, 23.62)[i]
        return H("bodies", a, a+.37, at, gain, (1.14, .95)[i], 123, 4300, pan)
    a = (21.36, 22.64)[i]
    return H("rattle", a, a+.46, at, gain, (.86, .74)[i], 170, 5200, pan)


def frame_cues():
    for idx,body in enumerate(BODIES):
        for i in range(2):
            strike = (19.35, 20.35)[i]
            detail = {
                "tin": H("rattle", 3.9, 4.23, .042, -9, .63+i*.18, 340, 4900),
                "skiff": H("deck", 1.11+2*i, 1.32+2*i, .013, -3, 1.3, 120, 5100),
                "cart": H("snap", 18.29, 18.73, .022, -4, 1.42-i*.3, 185, 6400),
                "latex": H("snap", 1.8+i, 2.27+i, .062, -7, .84+i*.35, 320, 4600),
                "chair": H("hubs", 18.1+i, 18.6+i, .004, -7, 1.27, 250, 6700),
            }[body]
            yield f"flex_{body}{i}", event(.478, flex(body, i), detail,
                H("rubber", strike, strike+.285, .009, -7, .86, 90, 1870), level=-16.5)
        ground = CONTACT[idx]
        settle = SETTLE[idx]
        debris = {
            "tin": H("rattle", 3.86, 5.31, .18, -5, .82, 120, 4800, .28),
            "skiff": H("deck", 5.15, 6.52, .159, -6, .84, 59, 3700, -.26),
            "cart": H("tension", 2.74, 3.7, .042, -4, .82, 130, 5800, .33),
            "latex": H("wet", 12.15, 13.56, .164, -3, .93, 159, 7700, -.36),
            "chair": H("snap", 21.74, 22.8, .087, -4, .89, 93, 6700, .25),
        }[body]
        yield "retire_"+body, event(2.35 if idx==1 else 2.04,
            H("impacts", 12.04, 13.18, 0, -1, .87, 43, 2800),
            flex(body, 1, .028, -4, -.22), debris,
            H("breeze", 9.32, 9.91, .12, -8, .74, 92, 2300, -.22),
            H("impacts", 6.15, 6.96, ground, 0, .9+.03*idx, 49, 4600, .22),
            H("rubber", 19.83, 20.15, settle, -5, .78, 68, 2300, -.15),
            flex(body, 0, settle+.05, -8, -.35),
            H("rolling", 17.44+.94*idx, 18.26+.94*idx, settle+.055, -19,
              .92+.08*idx, 390, 4130, .32, False, decay=.137),
            stereo=True, level=-12.8)


# Air passing close to the listener is presented at the centre of the
# gesture. The game starts a pass 119 ms before the actual crossing.
SWISH = (18.70, 21.22, 22.57)
LEAF = (12.76, 15.47, 12.7)
SPLASH = (6.27, 8.26, 12.47)
RUBBER = (19.4, 19.9, 20.4)


def slip(i, delay=0., gain=0., rate=1., high=5100, pan=0.):
    t = SWISH[i]
    return H("breeze", t-.103, t+.395, delay, gain, rate, 49, high, pan, False, .275)


def road():
    for i, speed in enumerate((.92, 1.02, 1.09)):
        fly = (.99, 6.66, 11.59)[i]
        leaf = LEAF[i]
        sand = (16.74, 19.18, 21.85)[i]
        roll = RUBBER[i]
        water = SPLASH[i]
        yield "pass", event(.791, slip(i, .012, -4, .91*speed),
            H("flypast", fly-.143, fly+1.1, 0., 0, 1.14*speed, 55, 6900, 0, False, .42),
            level=-12.4)
        yield "draft", event(.694, slip(2-i, .003, 0, .78*speed, 3400),
            H("breeze", 1.85, 2.92, .01, -6, 1.3*speed, 80, 5100, 0, False, .36),
            H("hubs", 10.86+i, 11.46+i, .057, -13, 1.33, 80, 3860, 0, False, .139),
            level=-14.1)
        yield "fly", event(.689, slip(i, 0., -2, .72*speed, 3400),
            H("air", 10.7+1.7*i, 11.42+1.7*i, 0., -4, .87, 46, 810, 0, False, .292),
            H("air", 1.3+i, 2.13+i, .081, -7, 1.21, 177, 5500, 0, False, .32),
            level=-15.4)
        yield "trunk", event(.353, slip(i, 0, 0, .76, 2600),
                              H("breeze", 9.42, 9.77, .04, -10, speed, 123, 5700), level=-15.1)
        yield "branch", event(.401,
            H("breeze", leaf-.142, leaf+.40, 0, 0, speed*1.27, 140, 8400, 0, False, .208),
            slip(2-i, .023, -4, 1.28*speed), level=-15.3)
        yield "brush", event(.372, slip(2-i, 0., 0, speed*1.21, 7200),
            H("air", 18.68+i, 19.14+i, .026, -5, speed*1.2, 520, 8500, 0, False, .17),
            level=-15.2)
        yield "leaves", event(.49, slip(i, .008, -6, .96*speed),
            H("breeze", leaf-.12, leaf+.46, 0, -2, speed, 312, 8550, 0, False, .23),
            H("snap", .31+1.32*i, .81+1.32*i, .068, -7, 1.34*speed, 412, 7200, 0, False, .14),
            level=-15.2)
        yield "seam", event(.273, H("rubber", roll-.04, roll+.18, 0, 0, speed),
            H("deck", 1.12+i, 1.39+i, .047, -4, 1.37*speed, 128, 4330, -.3, True, .056),
            stereo=True, level=-15.)
        pop = (7.83, 9.33, 12.8)[i]
        yield "lip", event(.448,
            H("concrete", pop, pop+.225, 0., 0, .86*speed, 150, 7600),
            H("rubber", roll-.054, roll+.19, 0., -2, .82*speed),
            H("deck", 2.16+1.9*i, 2.41+1.9*i, .024, -9, speed*1.21, 104, 2700, decay=.073),
            H("hubs", .73+.47*i, 1.19+.47*i, .009, -10, 1.28, 138, 2200, decay=.103),
            level=-13.2)
        yield "stones", event(.485, H("rolling", sand, sand+.671, 0., 0, 1.36*speed, 178, 6840, 0, False, .164),
            H("snap", 18.37, 18.98, .03+.012*i, -6, 1.1*speed, 190, 6700, decay=.156),
            level=-16.)
        yield "spritz", event(.419, H("wet", water-.059, water+.53, 0., 0, 1.28*speed, 413, 8860),
            H("ground", 17.4+i, 18.+i, .014, -4, 1.07*speed, 320, 8100, 0, False, .13),
            level=-15.5)
        at = (.36, 3.04, 12.64)[i]
        slide = (16.24, 17.52, 19.37)[i]
        yield "scuff", event(.277,
            H("concrete", slide, slide+.46, 0, -3, 1.44*speed, 230, 6100, decay=.142),
            H("rubber", at-.043, at+.39, 0., 0, 1.13*speed, 130, 6900, decay=.158),
            H("slide", .65+i*.27, .96+i*.27, .015, -9., speed, 313, 3900, 0, False, .12),
            level=-15.7)
    yield "bridge", event(.464,
        H("deck", .97, 1.46, 0, 0, 1.71, 67, 5800, -.23),
        H("deck", 3.12, 3.68, .061, -3, 1.33, 75, 4710, .27, True, .139),
        H("bodies", 14.43, 15., .091, -8, 1.02, 183, 5180, 0, True, .159),
        stereo=True, level=-13.2)
    yield "loam", event(.462, H("rolling", 18.34, 19.09, 0., 0, 1.32, 157, 5300, 0, False, .21),
                        H("wet", 21.30, 21.76, .021, -4., 1.31, 220, 7100), level=-16.)
    yield "sheet", event(.76, H("wet", 12.2, 13.44, 0., -1., 1.28),
                         H("ground", 19.76, 20.69, .03, -3, 1.21, 170, 9600, 0, False, .37),
                         level=-14.)
    yield "portal", event(.798,
        H("breeze", 9.38, 10.04, 0., -2, .66, 42, 2600, -.33),
        H("breeze", 18.53, 19.12, .07, -6., .78, 96, 4300, .37),
        H("flypast", 16.96, 18.24, .005, -11, 1.64, 49, 1190, 0, False, .17),
        stereo=True, level=-14.2)
    yield "gate", event(.933, slip(2, 0., -3, .64, 2580, -.25),
                        H("impacts", 3.08, 3.91, .054, -5, .93, 43, 610, .16),
                        H("hubs", 10.28, 11.41, .074, -13, .79, 136, 3500, -.38, False, .16),
                        stereo=True, level=-14.2)
    yield "vent", event(.573,
                        H("boostair", .219, .63, .016, 0., .84, 142, 7900, .25),
                        H("boostair", 22.014, 22.144, 0., -8., .86, 185, 5380, -.3),
                        stereo=True, level=-16.5)


# Cushioned initial contact, followed by the unloaded second axle.
THUD = (0.255, 3.159, 6.207, 8.952, 12.10, 15.101)


def thump(idx, at=0., gain=0., speed=1., high=3200, pan=0.):
    t = THUD[idx]
    return H("impacts", t-.053, t+.42, at, gain, speed, 43, high, pan)


def impacts():
    for i, speed in enumerate((.88, 1.04, .96)):
        strike = RUBBER[i]
        skid = (3.04, .34, 13.82)[i]
        wet = SPLASH[i]
        grain = 17.29+1.96*i
        flat = (9.606, 13.074, 14.836)[i]
        yield "land_asphalt", event(.447, kick(i, -5, .95*speed),
            H("concrete", flat, flat+.35, .004, -1.5, .83*speed, 134, 7490),
            thump((0, 1, 4)[i], 0, 0, speed, 1300),
            H("rubber", strike-.06, strike+.29, .006, -3.5, .93*speed, 68, 4600),
            thump((1, 0, 1)[i], (.047, .059, .069)[i], -4, 1.24*speed, 1700),
            H("rubber", skid, skid+.275, .035, -9, 1.25, 421, 4950, decay=.079),
            level=-10.6)
        yield "land_dirt", event(.533, kick(i, -5, .86*speed),
            H("concrete", flat, flat+.35, .015, -6, .77*speed, 180, 3400),
            thump((2, 3, 2)[i], 0, 0, speed),
            H("rolling", grain, grain+.62, .002, (-5, -3, -8)[i], .94*speed, 129, 5400, 0, False, (.13, .18, .105)[i]),
            thump((3, 2, 0)[i], .046+.012*i, -4.5, 1.14*speed, 3010),
            H("rubber", 14.8+.21*i, 15.28+.21*i, .074, -10., 1.2, 165, 6800, 0, False, .097),
            level=-10.7)
        clump = (20.11, 22.23, 24.41)[i]
        yield "snow_hit", event(.689, kick(i, -7, .82*speed),
            H("crust", clump, clump+1.09, 0., 0., speed*1.11, 56, 7600),
            thump((3, 2, 3)[i], .009, -6.6, speed*.77, 418),
            H("crust", 5.36+.82*i, 6.12+.82*i, .021, -3, .92, 260, 7600, 0, False, .147),
            H("crust", 13.92, 14.74, .083, -11, 1.12*speed, 810, 7340, 0, False, .176),
            level=-12.4)
        yield "wall", event(.632, kick(i, -4, .79*speed), thump((4, 5, 3)[i], 0, 0, speed*.92, 2460),
            H("snap", 21.88+.06*i, 22.47, .007, -3, speed*.94, 142, 5600),
            H("rattle", 4.54, 5.18, .024+.007*i, -9, speed*.75, 112, 4930),
            H("slide", .86+.26*i, 1.43+.26*i, .015, -13, .93, 243, 3800, 0, False, .193),
            level=-11.4)
        yield "hit", event(.405, rim(i, -5, .64*speed, .007), thump((5, 3, 0)[i], 0., 0., 1.1*speed, 3910),
            H("rattle", (8.24, 9.13, 9.81)[i], (8.52, 9.5, 10.17)[i], .004, -3.7, speed*.8, 123, 5700),
            H("bodies", 1.47+i, 1.93+i, .013+i*.006, -8, .89*speed, 89, 6470, 0, False, .106),
            level=-11.9)
        yield "splash", event(.447, H("wet", wet-.083, wet+.65, 0., 0, 1.19*speed, 134, 8860, decay=.21),
            H("wet", 19.67, 20.31, .016+.006*i, -7, speed*1.26, 163, 4800),
            level=-13.9)


def equipment():
    for i, speed in enumerate((1., .94, 1.06)):
        valve = (0., 2.971, .005)[i]
        t = (18.15, 20.042, 18.145)[i]
        click = (7.19, 7.40, 9.81)[i]
        shot = (17.05, 18.77, 20.61)[i]
        bubble = (24.68, 25.4, 27.39)[i]
        rope = (6.59, 8.44, 10.23)[i]
        yield "boost", event(.56, kick(i, 0, .94*speed),
            H("vinyl", 11.18, 11.99, .015, -4., 1.24*speed, 144, 7200),
            H("boostair", valve, valve+.43, 0., -4, 1.15*speed, 127, 6650),
            H("tension", t-.047, t+.27, .014, -1, .89*speed, 57, 2360),
            H("boostair", 8.+1.1*i, 8.74+1.1*i, .018, -1., .94*speed, 75, 4800, 0, False, .265),
            level=-12.7)
        yield "drift_release", event(.452, scratch(i, -2, .96*speed),
            H("boostair", valve+.179, valve+.61, .008, -4., .91*speed, 200, 7450),
            H("rubber", .32, .72, 0., -5, speed*1.1, 85, 4400, decay=.148),
            H("breeze", 6.35, 6.79, .008, -4, .83*speed, 63, 3040),
            level=-13.8)
        yield "sling", event(.238,
            H("snap", 15.55, 16.13, 0., -2, 1.34*speed, 201, 7110),
            H("rattle", 18.75+i*.265, 18.96+i*.265, .013, -4, 1.22*speed, 147, 6900),
            H("tension", rope-.041, rope+.32, .017, -5, 1.36*speed, 304, 8130),
            level=-14.3)
        yield "whip", event(.457, H("breeze", 6.319, 6.89, 0, -3., speed*1.17, 130, 7300),
            H("snap", 12.32+i*.65, 12.95+i*.65, .003, -8, 1.4*speed, 280, 7100, 0, False, .19),
            H("tension", rope-.067, rope+.29, .095+.008*i, -1, .98*speed, 440, 8300),
            H("tension", 13.29, 13.61, .164, -8, 1.14*speed, 240, 5800),
            level=-13.5)
        yield "soda", event(.27,
            H("sodaFresh", shot-.063, shot+.31, 0, -2., speed*1.31, 255, 6550, decay=.126),
            H("bodies", 22.58+.42*i, 22.98+.42*i, .016, -6., speed*1.4, 136, 5940, decay=.094),
            H("switches", click-.05, click+.147, .006, -9., speed*1.31, 320, 5100),
            level=-14.8)
        yield "bubble", event(.164,
            H("wet", bubble-.105, bubble+.175, .003, -4., speed*1.18, 171, 3100, decay=.073),
            H("wet", 8.19, 8.48, .012, -5., speed*1.38, 348, 5400, decay=.064),
            H("snap", 1.76+i, 2.04+i, 0, -12, 1.42, 304, 4900, 0, False, .073),
            level=-16.1)
        # The two reports and two pieces of recoiling wood share one voice.
        apart = (.061, .072, .081)[i]
        yield "burst", event(.606,
            H("tension", t-.054, t+.371, 0., 0., .84*speed, 42, 7850),
            H("snap", 15.55, 16.03, .004, -4., .80*speed, 126, 6490),
            H("tension", 20.01, 20.49, apart, -2., .97*speed, 52, 6710),
            H("impacts", 18.61, 19.12, apart+.026, -8., .76*speed),
            H("boostair", 10.+i, 10.63+i, .022, -11., .88, 76, 3500, 0, False, .129),
            level=-11.1)
    yield "jam", event(.454, H("tension", 1.19, 1.79, 0., 0., 1.31, 165, 5800),
                       H("rattle", 22.65, 22.99, .072, -5, .78),
                       H("hubs", 4.21, 4.76, .081, -5, .7, 54, 1790, 0, False, .12),
                       level=-13.4)
    yield "block", event(.564, thump(1, 0, -3, 1.13),
                         H("tension", 13.68, 14.31, .007, -2, .87, 220, 5900),
                         H("rattle", 3.9, 4.32, .047, -9, .64, 219, 4970),
                         level=-13.)
    yield "mist", event(.948, H("boostair", 3.16, 3.54, 0, -3, .68, 103, 5130),
                        H("boostair", 8.06, 9.19, .008, -2, 1.09, 177, 6540, 0, False, .364),
                        H("air", 9.6, 10.73, .003, -8, 1.04, 101, 925, 0, False, .26),
                        level=-15.4)
    yield "soda_open", event(.493, H("switches", 7.32, 7.79, 0., -2., 1.21),
                             H("sodaFresh", .046, .73, .028, -3, 1.16, 132, 7650, decay=.177),
                             H("sodaFresh", 14.11, 14.44, .014, -7., .93, 132, 3580),
                             level=-14.5)
    yield "dash", event(.81, scratch(1, -5, .87), kick(1, -4), H("tension", 12.16, 12.71, 0., -3., 1.24, 158, 6100),
                        H("flypast", .70, 2.03, .015, -4., 1.52, 66, 5100, 0, False, .365),
                        H("hubs", 11.3, 12.68, .04, -8., 1.48, 151, 6300, 0, False, .317),
                        level=-12.5)


def declaration(loops, groups):
    rows = [
        'extends RefCounted', '',
        '## Preloaded PCM. Generated by ui/authoring/mountain_audio.py.',
        'const LOOPS := {',
    ]
    def clip(key):
        return f'\t"{key}": preload("res://ui/sounds/{key}.wav"),'
    rows += [clip(key) for key in loops]
    rows += ['}', 'const CUES := {']
    rows += [clip(key) for key in ACCENTS]
    rows += [clip(key) for family in groups.values() for key in family]
    rows += ['}', 'const VARIANTS := {']
    rows += [f'\t"{key}": {json.dumps(family)},'
             for key, family in groups.items() if len(family) > 1]
    rows += ['}', '']
    return "\n".join(rows)


def build():
    sounds = dict(continuous())
    loops = list(sounds)
    groups = {}
    for render in (buttons, frame_cues, road, impacts, equipment):
        for family, samples in render():
            variants = groups.setdefault(family, [])
            key = family if not variants else f"{family}_{len(variants)+1}"
            if key in sounds:
                raise ValueError(f"Collision at {key}")
            sounds[key] = samples
            variants.append(key)
    if len({hashlib.sha256(x.tobytes()).digest() for x in sounds.values()}) != len(sounds):
        raise ValueError("Duplicated PCM")
    if any(len(v) not in (1, 3) for v in groups.values()):
        raise ValueError("Incomplete set of variations")
    return sounds, loops, groups


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Compare with exported PCM, without writes")
    parser.add_argument("names", nargs="*", help="Rebuild only these cues and their alternatives")
    args = parser.parse_args()
    sounds, loops, groups = build()
    if set(args.names) - sounds.keys():
        parser.error("Unknown cue names: " + str(sorted(set(args.names) - sounds.keys())))
    target = UI / "sounds"
    gd = UI / "sound_bank.gd"
    manifest = declaration(loops, groups)
    requested = {name for k in args.names for name in groups.get(k, [k])}
    if not args.check:
        target.mkdir(exist_ok=True)
    for key, data in sounds.items():
        if requested and key not in requested:
            continue
        path = target / (key + ".wav")
        if args.check:
            rate, actual = wavfile.read(path)
            verify_pcm(key, actual, key in loops)
            if rate != RATE or not np.array_equal(data, actual):
                raise ValueError(f"Different capture for {key}")
        else:
            wavfile.write(path, RATE, data)
    if not requested:
        if args.check:
            if gd.read_text() != manifest or (set(sounds) | set(ACCENTS)) != {p.stem for p in target.glob("*.wav")}:
                raise ValueError("Asset declarations and PCM are out of sync")
        else:
            gd.write_text(manifest)
    print(f"{len(FILES)} takes, {len(loops)} loops, {len(groups)} events, "
          f"{sum(len(v)>1 for v in groups.values())} x 3 alternatives, "
          f"{len(sounds)} distinct files, {sum(d.nbytes for d in sounds.values())} PCM bytes")


if __name__ == "__main__":
    main()
