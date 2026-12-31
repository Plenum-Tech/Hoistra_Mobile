import '../../ui/frame.dart';

/// Hoistra's answers are written in Markdown. This shows the few forms they use; a table becomes one card for each row, so nothing scrolls sideways.
class Md extends StatelessWidget {
  const Md(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final L = text.replaceAll('\r', '').split('\n'), out = <Widget>[];
    for (var i = 0; i < L.length; i++) {
      final s = L[i].trim();
      if (s.isEmpty || RegExp(r'^-{3,}$').hasMatch(s)) continue;
      if (s.startsWith('|') && i + 1 < L.length && RegExp(r'^\|?[\s:|-]+\|?$').hasMatch(L[i + 1].trim())) {
        final head = _cells(s);
        i += 2;
        while (i < L.length && L[i].trim().startsWith('|')) {
          final c = _cells(L[i].trim());
          out.add(Box(pad: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(_rich(c.firstOrNull ?? '', context.b)),
            for (var k = 1; k < c.length; k++) if (c[k].isNotEmpty) Padding(padding: const EdgeInsets.only(top: 5), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 2, child: Text(k < head.length ? _plain(head[k]) : '', style: context.t4)), Expanded(flex: 3, child: Text.rich(_rich(c[k], context.t3)))])),
          ])));
          i++;
        }
        i--;
        continue;
      }
      final h = RegExp(r'^#{1,4}\s+(.*)').firstMatch(s), dot = RegExp(r'^[-*•]\s+(.*)').firstMatch(s), num_ = RegExp(r'^(\d+)[.)]\s+(.*)').firstMatch(s);
      if (h != null) {
        out.add(Semantics(header: true, child: Text(_plain(h[1]!), style: context.t2)));
      } else if (dot != null || num_ != null) {
        final deep = L[i].length - L[i].trimLeft().length >= 2;
        out.add(Padding(padding: EdgeInsets.only(left: deep ? 18 : 0), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 22, child: num_ != null ? Text('${num_[1]}.', style: context.body.nums) : Padding(padding: const EdgeInsets.only(top: 9, left: 4), child: Align(alignment: Alignment.topLeft, child: Container(width: 6, height: 6, decoration: BoxDecoration(color: context.tone.accentBtn, shape: BoxShape.circle))))),
          Expanded(child: Text.rich(_rich(dot?[1] ?? num_![2]!, context.body))),
        ])));
      } else {
        out.add(Text.rich(_rich(s.replaceFirst(RegExp(r'^>\s*'), ''), context.body)));
      }
    }
    return SelectionArea(child: Stack_(out, gap: 10));
  }

  static List<String> _cells(String s) => [for (final c in s.replaceAll(RegExp(r'^\||\|$'), '').split('|')) c.trim()];
  static String _plain(String s) => s.replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m[1]!).replaceAll(RegExp(r'[*`]'), '');
  static TextSpan _rich(String s, TextStyle style) {
    final x = s.replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m[1]!).replaceAll('`', ''), P = x.split('**');
    return TextSpan(style: style, children: [for (var i = 0; i < P.length; i++) TextSpan(text: P[i].replaceAll(RegExp(r'(?<![\w*])\*(?=\S)|(?<=\S)\*(?![\w*])'), ''), style: i.isOdd && i < P.length - 1 ? const TextStyle(fontWeight: FontWeight.w600) : null)]);
  }
}
