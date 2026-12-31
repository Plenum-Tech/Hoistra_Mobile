import '../../core/desk.dart';
import '../../core/words.dart' as w;

/// What the words of a ticket say about the asset, the hurry and the title. Rules on the phone, so it works without a signal; the person checks it.
({String asset, String priority, String why, String title}) guess(Book b, String words, String building) {
  final s = w.plain(words);
  bool has(String re) => RegExp(re).hasMatch(s);
  final (p, why) = has(r'\bgas\b|smoke|burning|\bfire\b(?! door)|hurt|trapped|shock|spark|injur|electrocut')
      ? ('Critical', 'Somebody could be hurt')
      : has(r'flood|leak|water|bigger|worse|stuck|no (power|heating|cooling|water)|too (hot|warm|cold)|cannot open|does not open|stopped')
      ? ('High', 'It can get worse, or many people notice')
      : has(r'drip|small|flicker|scratch|paint|squeak|loose')
      ? ('Low', 'Small, no hurry')
      : ('Medium', 'It can wait a day or two');

  var best = '', top = 0.0;
  final mine = s.split(RegExp(r'[^a-z0-9]+')).where((x) => x.length > 2 && !_plain.contains(x)).map(_stem).toSet(), floor = RegExp(r'\b(?:level|floor)\s*(b?\d+)|\b(b\d)\b').firstMatch(s);
  for (final a in b.assets.where((a) => a.building == building)) {
    final name = w.plain(a.name).split(RegExp(r'[^a-z0-9]+')).where((x) => x.length > 2 || int.tryParse(x) != null).map(_stem).toSet(), place = w.plain(a.place);
    var n = 0.0;
    for (final x in name) {
      if (mine.contains(x)) n += int.tryParse(x) != null ? .5 : 2;
    }
    for (final e in _means.entries) {
      if (RegExp(e.key).hasMatch(s) && RegExp(e.value).hasMatch('${w.plain(a.name)} ${w.plain(a.category)}')) n += 1.5;
    }
    if (n == 0) continue;
    if (floor != null) n += place.contains('level ${floor[1] ?? floor[2]}') ? 1.5 : -1;
    for (final x in place.split(RegExp(r'[^a-z0-9]+')).where((x) => x.length > 3 && x != 'level').map(_stem)) {
      if (mine.contains(x)) n += 1;
    }
    if (n > top) (top, best) = (n, a.id);
  }
  return (asset: top >= 1.5 ? best : '', priority: p, why: why, title: titleOf(words));
}

String _stem(String x) => x.length > 4 && x.endsWith('s') ? x.substring(0, x.length - 1) : x;
const _plain = {'the', 'and', 'there', 'with', 'from', 'does', 'not', 'are', 'its', 'our', 'was', 'has', 'have', 'since', 'this', 'that', 'under', 'level', 'floor', 'very', 'too', 'out', 'again', 'house'};

/// Words people use, and the kind of asset they mean.
const _means = {
  r'\blights?\b|lamp|dark|bulb': r'light', r'\blift\b|elevator': r'lift', r'\btap\b|sink|drip': r'\btap\b|plumb', r'pump|water on the|flood|puddle': r'pump', r'\bgate\b': r'gate', r'\bdoor\b': r'door',
  r'too (hot|warm)|stuffy|no cooling|\bwarm\b': r'cool|chiller|hvac|fan coil', r'too cold|no heating|radiator': r'boiler|heating', r'socket|breaker|\bpower\b|fuse': r'electric|board', r'\bfridge\b|freezer': r'fridge', r'\bgas\b': r'gas', r'draught|\bfan\b|noisy air|vent': r'hvac|fan|air',
};

String titleOf(String words) {
  var s = words.trim().split(RegExp(r'[.!?\n]')).first.trim().replaceFirst(RegExp(r'^(there is|there are|the|a|an|our|my)\s+', caseSensitive: false), '');
  if (s.length > 60) {
    final cut = s.split(RegExp(r',? and it |, | because | since ', caseSensitive: false)).first;
    s = cut.length >= 12 ? cut : s;
  }
  if (s.length > 80) s = s.substring(0, 80).replaceFirst(RegExp(r'\s\S*$'), '');
  return w.cap(s);
}
