#!/usr/bin/env python3
"""Draws the Resolve icon and writes every file Android and the stores need.

Run from the project root, on a Mac (it uses `sips` to make the PNGs):

    python3 tool/app_icon.py

The icon is the Growth Rings in their simplest form: a core, one healed ring
that bends around a scar, and today's ring, still being drawn.
"""

import math
import os
import subprocess
import tempfile

TAU = 2 * math.pi
RES = 'android/app/src/main/res'

# Android's adaptive icon space: 108 units, of which the middle 72 are visible.
CENTRE = 54.4
SCAR_ANGLE = math.radians(-128)
SCAR_RADIUS = 6
SCAR_WIDTH = .70

CORE, HEALED, TODAY, HEAD, SCAR = (
    '#10B981', '#34D399', '#8AF3CB', '#EAFFF6', '#FF6B7D')


def point(r, angle, extra=0):
    """A point on the ring of radius r, waves and scar included."""
    out = r * (1 + 1.15 * (.034 * math.sin(2 * angle + .7 + r * .02)
                           + .022 * math.sin(3 * angle + 2.3 - r * .03)))
    if r > SCAR_RADIUS:
        away = (angle - SCAR_ANGLE + math.pi) % TAU - math.pi
        out += (2.6 * math.exp(-(away / SCAR_WIDTH) ** 2)
                * math.exp(-(r - SCAR_RADIUS) / 60))
    shift = 1 - min(1, r / 28)
    return (CENTRE - 1.68 * shift + math.cos(angle) * (out + extra),
            CENTRE + 1.40 * shift + math.sin(angle) * (out + extra))


def number(v):
    return f'{v:.2f}'.rstrip('0').rstrip('.')


def curve(points, closed=True):
    """A smooth line through the points, as cubic Béziers."""
    n = len(points)

    def at(i):
        return points[i % n] if closed else points[max(0, min(n - 1, i))]

    out = ['M' + ','.join(map(number, points[0]))]
    for i in range(n if closed else n - 1):
        a, b, c, d = at(i - 1), at(i), at(i + 1), at(i + 2)
        out.append('C' + ' '.join(','.join(map(number, p)) for p in (
            (b[0] + (c[0] - a[0]) / 6, b[1] + (c[1] - a[1]) / 6),
            (c[0] - (d[0] - b[0]) / 6, c[1] - (d[1] - b[1]) / 6),
            c)))
    return ''.join(out) + ('Z' if closed else '')


def ring(r):
    return curve([point(r, i * TAU / 40) for i in range(40)])


def scar():
    inner, outer = [], []
    for i in range(19):
        u = -math.cos(math.pi * i / 18)
        angle = SCAR_ANGLE + u * .92
        half = 1.8 * math.sqrt(max(0, 1 - abs(u) ** 2.4))
        inner.append(point(6.2, angle, 3.4 - half))
        outer.append(point(6.2, angle, 3.4 + half))
    return curve(inner + outer[::-1][1:-1])


def dot(centre, r):
    x, y, r2 = number(centre[0] - r), number(centre[1]), number(2 * r)
    r = number(r)
    return f'M{x},{y}a{r},{r} 0 1,0 {r2},0a{r},{r} 0 1,0 -{r2},0Z'


def shapes():
    """(path, colour, stroke width or None to fill), back to front."""
    top, sweep = -TAU / 4, TAU * .76
    today = curve([point(26.6, top + sweep * i / 30) for i in range(31)], False)
    return [
        (ring(6), CORE, None),
        (scar(), SCAR, None),
        (ring(15.6), HEALED, 5),
        (today, TODAY, 5),
        (dot(point(26.6, top + sweep), 5), HEAD, None),
    ]


def vector_paths(one_colour):
    out = []
    for path, colour, width in shapes():
        fill = '#FFFFFF' if one_colour else colour
        if width:
            out.append(f'    <path android:pathData="{path}"\n'
                       f'        android:strokeColor="{fill}" '
                       f'android:strokeWidth="{width}"\n'
                       '        android:strokeLineCap="round" '
                       'android:strokeLineJoin="round"/>')
        else:
            faint = one_colour and colour == SCAR
            alpha = ' android:fillAlpha="0.5"' if faint else ''
            out.append(f'    <path android:pathData="{path}"\n'
                       f'        android:fillColor="{fill}"{alpha}/>')
    return '\n'.join(out)


def vector(note, size, viewport, one_colour, shift=None):
    body = vector_paths(one_colour)
    if shift:
        body = (f'  <group android:translateX="{shift[0]}" '
                f'android:translateY="{shift[1]}">\n{body}\n  </group>')
    return (f'<!-- {note} Drawn by tool/app_icon.py. -->\n'
            '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
            f'    android:width="{size}dp" android:height="{size}dp"\n'
            f'    android:viewportWidth="{viewport}" '
            f'android:viewportHeight="{viewport}">\n{body}\n</vector>\n')


def svg(pixels, corner):
    body = ''.join(
        f'<path d="{path}" fill="none" stroke="{colour}" stroke-width="{width}"'
        ' stroke-linecap="round" stroke-linejoin="round"/>' if width else
        f'<path d="{path}" fill="{colour}"/>'
        for path, colour, width in shapes())
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{pixels}" '
            f'height="{pixels}" viewBox="18 18 72 72">'
            f'<rect x="18" y="18" width="72" height="72" rx="{corner}"/>'
            f'{body}</svg>')


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)


def png(path, pixels, corner=0):
    with tempfile.TemporaryDirectory() as folder:
        source = os.path.join(folder, 'icon.svg')
        write(source, svg(pixels, corner))
        subprocess.run(['sips', '-s', 'format', 'png', source, '--out', path],
                       check=True, capture_output=True)


def main():
    write(f'{RES}/drawable/ic_launcher_foreground.xml',
          vector('The app icon.', 108, 108, False))
    write(f'{RES}/drawable/ic_launcher_monochrome.xml',
          vector("The app icon for Android's themed icons.", 108, 108, True))
    write(f'{RES}/drawable/ic_notification.xml',
          vector('Android tints this one flat colour.', 24, 62, True,
                 (-23.2, -23.4)))
    write(f'{RES}/mipmap-anydpi-v26/ic_launcher.xml', '''\
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@drawable/ic_launcher_foreground"/>
    <monochrome android:drawable="@drawable/ic_launcher_monochrome"/>
</adaptive-icon>
''')
    # Android 7 has no adaptive icons.
    for density, pixels in (('mdpi', 48), ('hdpi', 72), ('xhdpi', 96),
                            ('xxhdpi', 144), ('xxxhdpi', 192)):
        png(f'{RES}/mipmap-{density}/ic_launcher.png', pixels, corner=16)
    # For store pages and the README. Square, because stores round it.
    png('assets/app-icon-1024.png', 1024)


if __name__ == '__main__':
    main()
