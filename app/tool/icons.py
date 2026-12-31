import json, re, sys
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.svgLib.path import parse_path
src, ttf, dart = sys.argv[1:4]
D = json.load(open(src))
names = sorted({k.split(':')[-1] for k in D})
UP = 1024
order, cmap, glyphs, metrics = ['.notdef'], {}, {'.notdef': TTGlyphPen(None).glyph()}, {'.notdef': (UP, 0)}
code = 0xE000
lines = []
def camel(n):
    p = n.split('-'); return p[0] + ''.join(x.capitalize() for x in p[1:])
RES = {'package': 'box', 'stop': 'stopSign', 'play': 'play'}
for n in names:
    for pre, suf in (('', ''), ('f:', 'Fill')):
        svg = D.get(pre + n) or D.get('r:' + n)
        if not svg: continue
        g = TTGlyphPen(None)
        # 256 box, y down -> 1024 em, y up, sitting on the em box
        t = TransformPen(Cu2QuPen(g, 1.0, reverse_direction=False), (4, 0, 0, -4, 0, 1024))
        for d in re.findall(r' d="([^"]+)"', svg): parse_path(d, t)
        gn = f'{n}{suf}'
        order.append(gn); cmap[code] = gn; glyphs[gn] = g.glyph(); metrics[gn] = (UP, 0)
        lines.append(f"  static const {RES.get(n, camel(n))}{suf} = IconData(0x{code:x}, fontFamily: 'HoistraIcons');")
        code += 1
fb = FontBuilder(UP, isTTF=True)
fb.setupGlyphOrder(order); fb.setupCharacterMap(cmap); fb.setupGlyf(glyphs)
gl = fb.font['glyf']
fb.setupHorizontalMetrics({k: (UP, getattr(gl[k], 'xMin', 0) or 0) for k in order})
fb.setupHorizontalHeader(ascent=UP, descent=0)
fb.setupNameTable({'familyName': 'HoistraIcons', 'styleName': 'Regular'})
fb.setupOS2(sTypoAscender=UP, sTypoDescender=0, sTypoLineGap=0, usWinAscent=UP, usWinDescent=0)
fb.setupPost(); fb.save(ttf)
open(dart, 'w').write("""// Made from the demo's icon set (Phosphor Icons, MIT licence). Do not edit by hand.
import 'package:flutter/widgets.dart';

/// The app's icons. Each has a line form and a filled one.
abstract final class Ic {
""" + '\n'.join(lines) + '\n}\n')
print(len(order) - 1, 'icons')
