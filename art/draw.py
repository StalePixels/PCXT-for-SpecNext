#!/usr/bin/env python3
"""IBM PC XT (5160) card, 258x108, drawn pixel by pixel. Writes card.png."""
import os
from PIL import Image

W, H = 258, 108
WALL, FLOOR = (36, 36, 109), (0, 0, 72)
# Case plastic, light to dark.
P = [(255, 255, 255), (255, 255, 218), (218, 218, 182), (182, 182, 145),
     (145, 145, 109), (109, 109, 72), (72, 72, 36)]
K0, K1, K2, K3, K4 = (0, 0, 0), (36, 36, 36), (72, 72, 72), (109, 109, 109), (145, 145, 145)
INK, SILVER = (36, 36, 72), (218, 218, 218)

im = Image.new('RGB', (W, H), WALL)
px = im.load()

def dot(x, y, c):
    if 0 <= x < W and 0 <= y < H:
        px[x, y] = c

def box(x0, y0, x1, y1, c):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            dot(x, y, c)

def insets(r):
    return {0: [], 1: [1], 2: [2, 1], 3: [3, 1, 1], 4: [4, 2, 1, 1]}[r]

def rbox(x0, y0, x1, y1, c, r=2):
    cut = insets(r)
    for y in range(y0, y1 + 1):
        d = min(y - y0, y1 - y)
        i = cut[d] if d < len(cut) else 0
        box(x0 + i, y, x1 - i, y, c)

def art(x, y, rows, c):
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch != '.':
                dot(x + i, y + j, c)

BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
def dith(x, y, a, b, t):
    """b where the level t (0 to 1) beats the 4x4 threshold, else a."""
    return b if t * 16 > BAYER[y % 4][x % 4] + .5 else a

FONT = {
    'C': ['.###.', '#...#', '#....', '#....', '#....', '#...#', '.###.'],
    ':': ['.....', '.##..', '.##..', '.....', '.##..', '.##..', '.....'],
    '\\': ['#....', '#....', '.#...', '..#..', '...#.', '....#', '....#'],
    '>': ['#....', '.#...', '..#..', '...#.', '..#..', '.#...', '#....'],
    'v': ['.....', '.....', '#...#', '#...#', '#...#', '.#.#.', '..#..'],
    'e': ['.....', '.....', '.###.', '#...#', '#####', '#....', '.###.'],
    'r': ['.....', '.....', '#.##.', '##..#', '#....', '#....', '#....'],
    'F': ['#####', '#....', '#....', '####.', '#....', '#....', '#....'],
    'D': ['####.', '#...#', '#...#', '#...#', '#...#', '#...#', '####.'],
    'O': ['.###.', '#...#', '#...#', '#...#', '#...#', '#...#', '.###.'],
    'S': ['.####', '#....', '#....', '.###.', '....#', '....#', '####.'],
    '_': ['.....', '.....', '.....', '.....', '.....', '#####', '#####'],
}

def background():
    box(0, 82, W - 1, H - 1, FLOOR)
    # Soft shadow, densest next to the machine.
    for y in range(82, 95):
        for x in range(W):
            d = max(0, (abs(x - 129) - 66) / 40) + abs(y - 90) / 14
            if d < 1:
                dot(x, y, dith(x, y, FLOOR, (0, 0, 0), 1 - d))

def system_unit():
    x0, x1, y0, y1 = 65, 192, 53, 78
    # Lid, seen from slightly above. It narrows to the back.
    for y in range(48, 53):
        i = (53 - y) * 2
        for x in range(x0 + i, x1 - i + 1):
            # The monitor's shadow falls on the lid.
            t = 1 if 90 <= x <= 170 else max(0, 1 - (min(abs(x - 90), abs(x - 170))) / 7)
            dot(x, y, dith(x, y, P[3], P[5], t))
    rbox(x0, y0, x1, y1, P[2], 2)
    box(x0 + 2, y0, x1 - 2, y0, P[0])
    box(x0 + 1, y0 + 1, x1 - 1, y0 + 1, P[1])
    box(x0, y0 + 2, x0, y1 - 2, P[1])
    box(x1, y0 + 2, x1, y1 - 2, P[4])
    box(x1 - 1, y0 + 2, x1 - 1, y1 - 1, P[3])
    box(x0 + 1, y1 - 1, x1 - 1, y1 - 1, P[4])
    box(x0 + 2, y1, x1 - 2, y1, P[5])
    # Name plate.
    box(71, 57, 88, 65, P[4])
    box(70, 56, 87, 64, SILVER)
    box(72, 63, 82, 63, K4)
    art(72, 57, ['###.###..#...#', '.#..#..#.##.##', '.#..###..#.#.#', '.#..#..#.#...#', '###.###..#...#'], INK)
    # Vents.
    for x in range(70, 107, 3):
        box(x, 67, x, 73, K1)
        box(x + 1, 67, x + 1, 73, P[1])
        dot(x, 74, P[1])
    # Drive opening: shaded frame, black drives.
    ox0, oy0, ox1, oy1 = 111, 55, 188, 74
    box(ox0, oy0, ox1, oy1, P[4])
    box(ox0, oy0, ox1, oy0, P[5])
    box(ox0, oy1, ox1, oy1, P[1])
    box(ox1, oy0, ox1, oy1, P[1])
    box(ox0 + 1, oy0 + 1, ox1 - 2, oy1 - 1, K0)
    floppy(113, 57)
    hard_disk(151, 57)

def floppy(x, y):
    box(x, y, x + 36, y + 15, K1)
    box(x, y, x + 36, y, K2)
    box(x, y + 15, x + 36, y + 15, K0)
    # Disk slot, with the lever door in its middle.
    box(x + 2, y + 6, x + 34, y + 6, K3)
    box(x + 2, y + 7, x + 34, y + 7, K0)
    box(x + 13, y + 2, x + 23, y + 5, K0)
    box(x + 13, y + 6, x + 23, y + 11, K2)
    box(x + 13, y + 6, x + 23, y + 6, K4)
    box(x + 13, y + 12, x + 23, y + 12, K0)
    box(x + 4, y + 11, x + 6, y + 12, (145, 0, 0))

def hard_disk(x, y):
    box(x, y, x + 34, y + 15, K1)
    box(x, y, x + 34, y, K2)
    box(x, y, x, y + 15, K2)
    box(x, y + 15, x + 34, y + 15, K0)
    box(x + 3, y + 3, x + 31, y + 3, K0)
    box(x + 3, y + 4, x + 31, y + 4, K2)
    # Activity light, on, with its glow.
    box(x + 3, y + 9, x + 8, y + 13, (72, 0, 0))
    box(x + 4, y + 10, x + 7, y + 12, (255, 0, 0))
    box(x + 5, y + 10, x + 6, y + 11, (255, 145, 109))

def monitor():
    x0, x1, y0, y1 = 90, 167, 5, 49
    # Feet.
    box(97, 50, 107, 51, K1)
    box(150, 50, 160, 51, K1)
    # Top of the case.
    for y in range(2, 5):
        i = (5 - y) * 2 + 1
        box(x0 + i, y, x1 - i, y, P[3] if y == 2 else P[2])
    rbox(x0, y0, x1, y1, P[2], 3)
    box(x0 + 3, y0, x1 - 3, y0, P[0])
    box(x0 + 1, y0 + 1, x1 - 1, y0 + 1, P[1])
    box(x0 + 1, y0 + 2, x0 + 1, y1 - 2, P[1])
    box(x0, y0 + 3, x0, y1 - 3, P[1])
    box(x1, y0 + 3, x1, y1 - 3, P[4])
    box(x1 - 1, y0 + 2, x1 - 1, y1 - 2, P[3])
    box(x0 + 1, y1 - 1, x1 - 1, y1 - 1, P[3])
    box(x0 + 3, y1, x1 - 3, y1, P[5])
    # Recess: dark at the top and left, lit at the bottom and right.
    rbox(95, 9, 162, 46, P[1], 2)
    rbox(95, 9, 161, 45, P[5], 2)
    rbox(96, 10, 161, 45, P[3], 2)
    box(97, 10, 160, 10, P[4])
    dot(95, 44, P[4])
    dot(96, 45, P[4])
    # Glass.
    rbox(97, 11, 147, 44, P[4], 3)
    rbox(98, 12, 146, 43, (0, 36, 36), 3)
    for y in range(13, 43):
        for x in range(100, 145):
            d = ((x - 122) / 26) ** 2 + ((y - 27.5) / 17) ** 2
            dot(x, y, dith(x, y, (0, 72, 36), (0, 36, 36), min(1, d)))
    # Reflection of a window in the glass, top right.
    for x, y in ((139, 13), (140, 13), (141, 13), (142, 13), (143, 14), (144, 15)):
        dot(x, y, (109, 182, 145))
    # Control panel: groove, plate, two knobs.
    box(149, 11, 149, 44, P[5])
    box(150, 11, 161, 44, P[2])
    box(151, 13, 161, 19, SILVER)
    box(151, 20, 161, 20, P[4])
    art(152, 14, ['#.##..#.#', '#.#.#.###', '#.##..###', '#.#.#.#.#', '#.##..#.#'], INK)
    for y in (29, 37):
        rbox(154, y, 159, y + 5, K1, 1)
        box(155, y + 1, 156, y + 2, K4)
        box(155, y + 6, 160, y + 6, P[4])

def screen_text():
    lines = ['C:\\>ver', 'FreeDOS', 'C:\\>_']
    on = {(102 + 6 * n + i, 15 + 9 * l + j)
          for l, s in enumerate(lines) for n, ch in enumerate(s)
          for j, row in enumerate(FONT[ch]) for i, c in enumerate(row) if c == '#'}
    for x, y in on:
        for a, b in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if (a, b) not in on:
                dot(a, b, (0, 109, 36))
    for x, y in on:
        dot(x, y, (72, 255, 109))

def keyboard():
    y0, y1 = 77, 94
    # The unit's face darkens where the keyboard stands before it.
    box(66, y0 - 2, 191, y0 - 2, P[3])
    box(65, y0 - 1, 192, y0 - 1, P[5])
    for y in range(y0, y1 + 1):
        i = (y1 - y) // 3
        a, b = 60 + i, 197 - i
        box(a, y, b, y, P[2])
        dot(a, y, P[1])
        dot(b, y, P[4])
    box(66, y0, 191, y0, P[0])
    box(61, 93, 196, 93, P[3])
    box(61, 94, 196, 94, P[5])
    # Function keys, main block and number pad, each in a dark well.
    for a, b in ((67, 78), (81, 157), (160, 190)):
        box(a, 79, b, 91, K2)
    light, dark = (P[1], P[2]), (P[3], P[4])

    def key(x, y, w, c, tall=True):
        box(x, y, x + w - 1, y, c[0])
        if tall:
            box(x, y + 1, x + w - 1, y + 1, c[1])

    for r, y in enumerate((79, 82, 85, 88)):
        key(68, y, 4, dark)
        key(73, y, 5, dark)
        x = 82
        w = (4, 6, 8, 5)[r]
        key(x, y, w, dark)
        x += w + 1
        while x + 4 <= 148:
            key(x, y, 4, light)
            x += 5
        # Enter, backspace and the lock keys at the right of the letters.
        if 157 - x > 7:
            half = (157 - x) // 2
            key(x, y, half, dark)
            x += half + 1
        key(x, y, 157 - x, dark)
        for n, x in enumerate((161, 167, 173, 179, 185)):
            key(x, y, 5, dark if n in (0, 4) or r == 0 else light)
    # Space bar row.
    key(68, 91, 4, dark, False)
    key(73, 91, 5, dark, False)
    key(82, 91, 11, dark, False)
    key(94, 91, 50, light, False)
    key(145, 91, 12, dark, False)
    key(161, 91, 5, dark, False)
    key(167, 91, 17, light, False)
    key(185, 91, 5, dark, False)

background()
system_unit()
monitor()
screen_text()
keyboard()
im.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'card.png'))
