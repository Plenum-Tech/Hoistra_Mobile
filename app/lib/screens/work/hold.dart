import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../chat/talk.dart';
import '../files.dart';
import 'bits.dart';
import 'job.dart';

/// Why the work stops for now.
Future<void> holdSheet(BuildContext context, WidgetRef ref, Job j) async {
  final b = ref.now;
  final r = await sheet<String>(context, 'Why is it on hold?', (c) => Rows([
    for (final (k, i, t, s) in [
      ('part', Ic.box, 'Waiting for a part', ''), ('access', Ic.lockKey, 'Cannot get in', ''), ('permit', Ic.fileText, 'Waiting for a permit', ''), ('vendor', Ic.storefront, 'Waiting for a vendor', ''),
      ('unsafe', Ic.warning, 'It is not safe', '${w.cap(boss(b))} is told at once'), ('time', Ic.clockCountdown, 'Not allowed at this time', ''), ('other', Ic.dotsThree, 'Something else', ''),
    ]) Line(t, sub: s, left: Tile(i, mood: k == 'unsafe' ? Mood.risk : Mood.plain), onTap: () => leave(c, k)),
  ]), sub: 'The timer stops. Your answers are kept.');
  if (r == null || !context.mounted) return;
  if (r != 'unsafe') return open<void>(context, HoldPage(j.id, r));
  final a = await ref.desk.act('job.hold', {'id': j.id, 'reason': 'unsafe', 'note': ''});
  if (context.mounted) await open<void>(context, UnsafePage(j.id, a.id));
}

class HoldPage extends ConsumerStatefulWidget {
  const HoldPage(this.id, this.why, {super.key, this.part = ''});
  final String id, why, part;
  @override
  ConsumerState<HoldPage> createState() => _HoldPageState();
}

class _HoldPageState extends ConsumerState<HoldPage> {
  final _note = TextEditingController();
  final List<Rec> _files = [];
  late String _part = widget.part;
  int _day = 3; // which chip
  DateTime? _back;
  bool _order = true;
  String? _bad;

  static const _how = {
    'part': ('Waiting for a part', 'Anything about it?', 'For example: the old one is a different size'), 'access': ('Cannot get in', 'Who has the key?', 'For example: the tenant is away until 14:00'),
    'permit': ('Waiting for a permit', 'Which permit?', 'For example: hot work, from the front desk'), 'vendor': ('Waiting for a vendor', 'Which vendor, and for what?', 'For example: a new pressure switch'),
    'time': ('Not allowed at this time', 'When is it allowed?', 'For example: only after 18:00'), 'other': ('Something else', 'What is stopping you?', 'A few words are enough'),
  };

  @override
  Widget build(BuildContext context) {
    final b = ref.b, j = b.job(widget.id); final (title, ask, place) = _how[widget.why] ?? _how['other']!; final who = boss(b);
    if (j == null) return const Page_('On hold', body: []);
    final parts = {for (final p in j.parts) if (p['used'] != true) str(p['part']): p, for (final p in j.stock) str(p['id']): p};
    final days = <(String, DateTime?)>[('Later today', w.today), ('Tomorrow', w.tomorrow), (_day == 2 && _back != null ? w.dayShort(_back!) : 'Pick a date', _back), ('I do not know', null)];
    return Page_(title, sub: j.title, close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      if (widget.why == 'part') Fld('Which part?', Rows([
        for (final e in parts.entries) Opt(str(e.value['name']), _part == e.key, () => setState(() => _part = e.key), sub: '${e.value['stock']} in store'),
        Opt('Something not on the list', _part == 'other', () => setState(() => _part = 'other')),
      ])),
      Fld(ask, Inp(_note, lines: 3, place: place, bad: _bad != null, onChanged: (_) => setState(() => _bad = null)), error: _bad),
      Fld(widget.why == 'part' ? 'When does it come?' : 'When can you go on?', Picks([for (final (i, d) in days.indexed) Pick(d.$1, _day == i, () async {
        if (i != 2) return setState(() { _day = i; _back = d.$2; });
        final x = await pickDay(context, at: _back);
        if (x != null && mounted) setState(() { _day = 2; _back = x; });
      })]), hint: 'The job comes back to the top of your list that day.'),
      if (widget.why == 'part' || widget.why == 'vendor') Rows([Toggle(widget.why == 'part' ? 'Ask $who to order it' : 'Ask $who to call them', _order, (v) => setState(() => _order = v))]),
      Fld('A photo, if it helps', AddPhotos(_files, title: title, onChange: () => setState(() {}))),
    ], gap: 20))], bar: ActionBar([Btn.main('Put on hold', () async {
      final n = _note.text.trim(), name = _part == 'other' ? '' : str(parts[_part]?['name']);
      if (widget.why == 'other' && n.isEmpty || widget.why == 'part' && name.isEmpty && n.isEmpty) return setState(() => _bad = widget.why == 'part' ? 'Choose the part, or write which one.' : 'Write a few words, so $who knows.');
      final back = _day == 3 ? null : _day == 0 ? w.today : _back;
      await ref.desk.act('job.hold', {'id': j.id, 'reason': widget.why, 'note': n, 'part': name, 'files': _files, if (back != null) 'back': w.iso(back), if (_order && (widget.why == 'part' || widget.why == 'vendor')) 'ask': Desk.newId()});
      if (context.mounted) await swap<void>(context, HeldPage(j.id));
    }, icon: Ic.pause)]));
  }
}

class HeldPage extends ConsumerWidget {
  const HeldPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, j = b.job(id);
    final told = j != null && j.by.k == 'user' && j.by.id != b.me.id && b.person(j.by.id) != null ? j.by.id : '';
    return Moment(Ic.pause, 'On hold', '${j == null ? 'On hold' : holdSay(j)}. The timer stopped and ${boss(b)} can see why.', mood: Mood.hold, body: [Rows([
      Line('Time kept', left: const Tile(Ic.clock), end: Text(w.ticking(j?.seconds() ?? 0), style: context.b.nums)),
      if (told.isNotEmpty) Line('${w.first(b.name(told))} is told', sub: '“Visited, not fixed yet”', left: const Tile(Ic.bell)),
    ])], actions: [Btn.main('Go to the next job', () => home(context)), Btn.ghost('Continue after all', j == null ? null : () async { await ref.desk.act('job.resume', {'id': id}); if (context.mounted) leave(context); })]);
  }
}

/// Work stopped because it is not safe. The managers' phones ring; this page shows whether it is out yet.
class UnsafePage extends ConsumerWidget {
  const UnsafePage(this.id, this.act, {super.key});
  final String id, act;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, j = b.job(id), L = b.people.where((p) => p.decides && p.id != b.me.id).toList()..sort((x, y) => (x.role == 'facility_manager' ? 0 : 1).compareTo(y.role == 'facility_manager' ? 0 : 1));
    final waits = b.acts.any((a) => a.id == act && a.waits), first = L.firstOrNull;
    return Moment(Ic.warning, 'Step away first', waits ? 'The job has stopped on this phone. The alert to your manager goes out as soon as there is a signal.' : 'The job has stopped. Your managers were told at once, with your name and the place${j == null || j.place.isEmpty ? '' : ': ${j.place}'}.', mood: Mood.risk, body: [
      if (first != null) Rows([Line(first.name, sub: first.job, left: PersonFace(first.id))]),
      if (waits) const Note('No signal down here?', mood: Mood.warn, icon: Ic.wifiSlash, text: 'The alert waits until the signal is back. Phone instead.'),
    ], actions: [
      if (first != null && first.phone.isNotEmpty) Btn.main('Call ${w.first(first.name)} now', () => call(context, first.phone), icon: Ic.phoneCall),
      Btn('Say what is not safe', () => open<void>(context, TalkPage.job(id)), icon: Ic.chatCircleText),
      Btn.ghost('It is safe again', () async { await ref.desk.act('job.resume', {'id': id}); if (context.mounted) leave(context); }),
    ]);
  }
}
