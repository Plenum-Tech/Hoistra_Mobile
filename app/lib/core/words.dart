/// Dates, times and lengths in the words a person uses.
library;

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// Tests set this, so that screens show the same words every time.
DateTime Function() clock = DateTime.now;

DateTime? when(Object? v) {
  if (v is DateTime) return v;
  if (v is! String || v.isEmpty) return null;
  final d = DateTime.tryParse(v);
  return d == null ? null : (v.length <= 10 ? DateTime(d.year, d.month, d.day) : d.toLocal());
}

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime get today => dayOf(clock());
/// By the calendar: a day is 23 or 25 hours long when the clocks change.
DateTime get tomorrow => DateTime(today.year, today.month, today.day + 1);
int daysTo(DateTime d) => DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(today.year, today.month, today.day)).inDays;

String two(int n) => n.toString().padLeft(2, '0');
String iso(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
String hm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
String month(int m) => _months[m - 1];
String mon(int m) => _months[m - 1].substring(0, 3);
String weekday(DateTime d) => _days[d.weekday - 1];
String wd(DateTime d) => _days[d.weekday - 1].substring(0, 3);

/// "31 December", with the year when it is not this one.
String dayLong(DateTime d) => '${d.day} ${month(d.month)}${d.year == clock().year ? '' : ' ${d.year}'}';
String dayShort(DateTime d) => '${d.day} ${mon(d.month)}${d.year == clock().year ? '' : ' ${d.year}'}';
String dayFull(DateTime d) => '${weekday(d)} ${d.day} ${month(d.month)}';

/// "today", "tomorrow", "Friday 2 January".
String near(DateTime d) => switch (daysTo(d)) {
  0 => 'today',
  1 => 'tomorrow',
  -1 => 'yesterday',
  final n when n > 1 && n < 7 => weekday(d),
  _ => dayShort(d),
};

/// "By 14:00 today", "2 days late". [at] is the hour on the wall of the building; [real] is that same moment on this phone, which may be in another country.
String dueWords(DateTime? day, DateTime? at, [DateTime? real]) {
  if (day == null && at == null) return 'No date';
  final d = at ?? day!;
  final n = daysTo(d), end = real ?? at, over = end != null && end.isBefore(clock());
  if (over && n == 0) return switch (ago(end)) { 'now' => 'Late now', final x => '$x late' };
  if (n < 0 && (over || end == null)) return n == -1 ? '1 day late' : '${-n} days late';
  if (at != null) return n == 0 ? 'By ${hm(at)} today' : 'By ${hm(at)} ${near(at)}';
  return n == 0 ? 'Today' : 'By ${near(d)}';
}

bool isLate(DateTime? day, DateTime? at, [DateTime? real]) => (real ?? at)?.isBefore(clock()) ?? (day != null && daysTo(day) < 0);

String ago(DateTime d) {
  final m = clock().difference(d).inMinutes;
  if (m < 1) return 'now';
  if (m < 60) return '$m min';
  if (m < 60 * 24) return '${m ~/ 60} h';
  return '${m ~/ (60 * 24)} d';
}

/// "just now", "5 min ago", "2 d ago".
String agoSay(DateTime d) => switch (ago(d)) { 'now' => 'just now', final x => '$x ago' };

/// For lists of messages and alerts: "14:05", "Yesterday", "Mon", "3 Dec".
String stamp(DateTime d) => switch (daysTo(d)) {
  0 => hm(d),
  -1 => 'Yesterday',
  final n when n < 0 && n > -7 => wd(d),
  _ => dayShort(d),
};

/// "40 min", "1 h 05 min".
String length(int seconds) {
  final m = (seconds / 60).round().clamp(1, 100000);
  return m < 60 ? '$m min' : '${m ~/ 60} h ${two(m % 60)} min';
}

/// "0:14:09" on a running timer.
String ticking(int s) => '${s ~/ 3600}:${two(s ~/ 60 % 60)}:${two(s % 60)}';

String first(String name) => name.split(RegExp(r',? ')).first;
String initials(String name) {
  final p = name.split(',').first.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
  if (p.isEmpty) return '?';
  return (p.first[0] + (p.length > 1 ? p.last[0] : '')).toUpperCase();
}

String many(int n, String one, [String? more]) => '$n ${n == 1 ? one : more ?? '${one}s'}';
String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
String low(String s) => s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

/// 20.0 is shown as 20, and 20.55 as 20.55.
String num_(Object? v) {
  final x = v is num ? v : num.tryParse('${v ?? ''}');
  if (x == null) return '${v ?? ''}';
  return x == x.roundToDouble() ? x.toInt().toString() : x.toString();
}

String size(int bytes) => bytes < 1024 * 1024 ? '${(bytes / 1024).ceil()} KB' : bytes < 1024 * 1024 * 1024 ? '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB' : '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(1)} GB';

/// Words compared without capitals, accents or signs, for search on the phone.
String plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();
bool found(String words, String query) {
  final w = plain(words);
  return plain(query).split(' ').every((q) => w.contains(q));
}

String str_(Object? v) => v == null ? '' : '$v';
