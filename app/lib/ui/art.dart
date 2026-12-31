import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../core/words.dart';
import 'drawings.dart';
import 'theme.dart';

/// Which drawing stands for this machine. The words come from the asset's name and category.
String drawingFor(String name, [String category = '']) {
  final w = ' ${plain('$name $category')} ';
  bool any(List<String> L) => L.any(w.contains);
  if (any(['chiller', 'cooling tower', 'condens'])) return 'chiller';
  if (any(['air handling', 'ahu', 'ventilat', ' fan ', 'fcu', 'fan coil', 'vrf', 'hvac', 'air con'])) return 'ahu';
  if (any(['lift', 'elevator', 'escalator', 'hoist'])) return 'lift';
  if (any(['boiler', 'heating', 'water heater', 'calorifier', 'gas meter', 'gas ', 'heat'])) return 'boiler';
  if (any(['extinguisher', 'hose reel'])) return 'extinguisher';
  if (any(['booster', 'sprinkler', 'fire pump'])) return 'booster';
  if (any(['pump'])) return 'pump';
  if (any(['softener', 'tank', 'filter', 'treatment'])) return 'softener';
  if (any(['gate', 'barrier', 'shutter', 'dock'])) return 'gate';
  if (any(['door', 'access control'])) return 'door';
  if (any(['tap', 'sink', 'toilet', 'basin', 'shower', 'plumb', 'drain', 'water'])) return 'tap';
  if (any(['light', 'lamp', 'lumin'])) return 'light';
  if (any(['fridge', 'freezer', 'cold room', 'kitchen'])) return 'fridge';
  return 'panel';
}

/// A shed, a mill or an office block: from the use on record, and from the name when it says so.
String buildingArt(String use, String name) => switch (plain('$use $name')) {
  final u when ['industr', 'depot', 'warehouse', 'logistic', 'storage', 'data cent'].any(u.contains) => 'coldbrook',
  final u when [' mill', 'factory', 'resid', 'mixed', 'apartment'].any(u.contains) => 'harrow',
  _ => 'copperfield',
};

/// A machine or building as a plain elevation, with one part picked out in orange.
class Drawing extends StatelessWidget {
  const Drawing(this.kind, {super.key, this.hot = true, this.label});
  final String kind;
  final bool hot;
  final String? label;

  static final _made = <String, String>{};

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return LayoutBuilder(builder: (context, box) {
      final scale = [if (box.hasBoundedWidth) box.maxWidth / 160, if (box.hasBoundedHeight) box.maxHeight / 110].fold<double>(99, (a, b) => a < b ? a : b);
      final k = scale == 99 || scale <= 0 ? 1.0 : (scale * 20).round() / 20; // lines keep their width on every size
      final svg = _made.putIfAbsent('$kind|$hot|${t.dark}|$k', () => _svg(t, k <= 0 ? 1 : k));
      return SvgPicture.string(svg, fit: BoxFit.contain, semanticsLabel: label, excludeFromSemantics: label == null);
    });
  }

  String _svg(Tone t, double k) {
    String h(Color c) => '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';
    String w(double px) => (px / k).toStringAsFixed(2);
    final line = 'stroke="${h(t.drawLine)}" stroke-width="${w(1.4)}" stroke-linejoin="round"';
    final hot2 = 'stroke="${h(t.accent)}" stroke-width="${w(2)}" stroke-linecap="round" stroke-linejoin="round"';
    final m = {
      '{l}': 'fill="none" $line stroke-linecap="round"',
      '{b}': 'fill="${h(t.drawFill)}" $line',
      '{s}': 'fill="${h(t.drawShade)}" $line',
      '{t}': 'fill="none" stroke="${h(t.drawLine)}" stroke-width="${w(.8)}" stroke-opacity=".55"',
      '{h}': 'fill="${h(t.accentSoft)}" $hot2',
      '{hl}': 'fill="none" $hot2',
      '{g}': 'fill="none" stroke="${h(t.drawGround)}" stroke-width="${w(1.6)}"',
      '{ho}': 'fill="${h(t.accent)}"',
    };
    final d = drawings[kind] ?? drawings['panel']!;
    var s = hot ? d.$1 : d.$2;
    m.forEach((a, b) => s = s.replaceAll(a, b));
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 160 110">$s</svg>';
  }
}

/// A drawing on its own soft square, as on job and asset rows.
class Thumb extends StatelessWidget {
  const Thumb(this.kind, {super.key, this.size = 64, this.hot = true});
  final String kind;
  final double size;
  final bool hot;
  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size, clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(color: context.tone.sunk, borderRadius: BorderRadius.circular(size > 48 ? 12 : 10)),
    alignment: Alignment.center,
    child: Drawing(kind, hot: hot),
  );
}

/// The Hoistra mark: a lift car.
class Mark extends StatelessWidget {
  const Mark({super.key, this.size = 28, this.color, this.fill});
  final double size;
  final Color? color, fill;
  @override
  Widget build(BuildContext context) {
    final t = context.tone, c = color ?? t.accent;
    return ExcludeSemantics(
      child: Container(
        width: size, height: size, alignment: Alignment.center,
        decoration: BoxDecoration(color: fill ?? t.surface, border: Border.all(color: c, width: size / 15), borderRadius: BorderRadius.circular(size * .285)),
        child: Container(width: size * .32, height: size * .32, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
      ),
    );
  }
}
