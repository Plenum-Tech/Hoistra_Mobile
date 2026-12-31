import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../ai/ask.dart';
import '../camera.dart';
import '../files.dart';
import '../voice.dart';
import 'bits.dart';
import 'job.dart';
import 'list.dart';

/// Finishing in three short pages: the proof, what was done, and the last questions. A job that renews a certificate adds its result.
class FinishPage extends ConsumerStatefulWidget {
  const FinishPage(this.id, {super.key});
  final String id;
  @override
  ConsumerState<FinishPage> createState() => _FinishPageState();
}

class _FinishPageState extends ConsumerState<FinishPage> {
  int _at = 0;
  final List<Rec> _photos = [], _reports = [], _paper = [];
  final _note = TextEditingController(), _no = TextEditingController(), _failed = TextEditingController();
  String _said = '', _hoursWhy = '';
  bool _tidied = false;
  int? _works, _res; // 0 yes, 1 not yet; and passed, to follow, failed
  bool? _one;
  int? _seconds;
  DateTime? _expires, _by;
  String _from = '';
  String? _bad, _badNo, _badDay;

  int _pages(Job j) => j.cert != null ? 4 : 3;
  List<FileRef> _had(Job j) => [for (final f in j.files) if (f.image && !j.isSignature(f) && f.by == ref.now.me.id && !f.kind.startsWith('wo:') && (f.step.isNotEmpty || j.started != null && f.at != null && !f.at!.isBefore(j.started!))) f];

  @override
  Widget build(BuildContext context) {
    final b = ref.b, j = b.job(widget.id), t = context.tone;
    if (j == null) return const Page_('Finish the job', body: []);
    final n = _pages(j), last = _at == n - 1;
    return Page_(
      'Finish the job', sub: '${_at + 1} of $n', not: j.id, right: [TimerPill(j)], back: () => _at == 0 ? leave(context) : setState(() { _at--; _bad = null; }),
      body: [
        Padding(padding: side, child: ExcludeSemantics(child: Row(children: [for (var i = 0; i < n; i++) Expanded(child: Container(height: 4, margin: EdgeInsets.only(right: i < n - 1 ? 6 : 0), decoration: BoxDecoration(color: i <= _at ? t.text : t.divider, borderRadius: BorderRadius.circular(9))))]))),
        Padding(padding: side.copyWith(top: 20), child: switch (_at) { 0 => _proof(j), 1 => _what(j), 2 => _last(j), _ => _result(j) }),
      ],
      bar: ActionBar([Btn.main(!last ? 'Next' : j.cert != null && _res == 2 ? 'Finish and raise the ticket' : 'Finish', () => _next(j))]),
    );
  }

  Future<void> _next(Job j) async {
    setState(() { _bad = _badNo = _badDay = null; });
    switch (_at) {
      case 0 when _photos.isEmpty && _had(j).isEmpty && _reports.isEmpty: return setState(() => _bad = 'Add at least one photo or paper first.');
      case 1 when _note.text.trim().isEmpty: return setState(() => _bad = 'Say what you did, or tap a saved line.');
      case 2:
        if (_works == null) return setState(() => _bad = 'Say if it is working.');
        if (_works == 1) return open<void>(context, NotWorking(j.id, _note.text.trim(), [..._photos, ..._reports]));
      case 3:
        if (_res == null) return setState(() => _bad = 'Choose the result.');
        if (_res == 0) {
          if (_no.text.trim().isEmpty) _badNo = 'Type the certificate number.';
          if (_expires == null || w.daysTo(_expires!) <= 0) _badDay = 'Choose the day it runs out. It must be after today.';
          if (_badNo != null || _badDay != null) return setState(() {});
        }
        if (_res == 2 && _failed.text.trim().isEmpty) return setState(() => _bad = 'Say what failed.');
    }
    if (_at < _pages(j) - 1) {
      FocusScope.of(context).unfocus();
      return setState(() => _at++);
    }
    final d = ref.desk, cert = j.cert != null, one = _one ?? (j.hold == null && !_heldBefore(j));
    final data = <String, dynamic>{
      'id': j.id, 'note': _note.text.trim(), if (_said.isNotEmpty) 'said': _said, 'photos': _photos, 'reports': _reports, 'seconds': _seconds ?? j.seconds(), if (_hoursWhy.isNotEmpty) 'why': _hoursWhy, 'oneVisit': one,
      if (cert) 'result': const ['pass', 'later', 'fail'][_res!],
      if (cert && _res == 0) 'cert': {'no': _no.text.trim(), 'expires': w.iso(_expires!), if (_paper.isNotEmpty) 'file': _paper.first},
      if (cert && _res == 1) 'cert': {'from': _from, if (_by != null) 'by': w.iso(_by!)},
      if (cert && _res == 2) ...{'failed': _failed.text.trim(), 'ticket': Desk.newId()},
    };
    final a = await d.act('job.finish', data), r = await d.settled(a.id, most: const Duration(seconds: 4));
    if (!mounted || !isHere(context)) return;
    if (r.refused) {
      await d.letGo(r);
      if (!mounted) return;
      return setState(() => _bad = r.said);
    }
    Navigator.of(context).popUntil((x) => x.isFirst);
    await open<void>(context, DonePage(j.id, cert ? _res! : 0, stopped: str(r.facts['stopped'])));
  }

  bool _heldBefore(Job j) => j.messages.any((m) => m.text.startsWith('On hold'));

  Widget _proof(Job j) {
    final had = _had(j), n = had.length + _photos.length;
    return Stack_([
      Stack_([Text('Show the work', style: context.tq), Text(n == 0 ? 'At least one photo or paper shows what was done.' : 'You have ${w.many(n, 'photo')} already. Add one of the finished work, if you like.', style: context.body.on(context.tone.ink2))], gap: 6),
      if (had.isNotEmpty) Photos(had),
      AddPhotos(_photos, title: 'After the work', onChange: () => setState(() => _bad = null)),
      if (_bad != null) Text(_bad!, style: context.t4.mid.on(context.tone.risk)),
      Rows([Line(_reports.isEmpty ? 'Add an inspection report' : '${w.many(_reports.length, 'page')} of the report added', sub: _reports.isEmpty ? 'Only if you have one: a photo of each page' : 'Tap to add one more', left: Tile(Ic.fileText, mood: _reports.isEmpty ? Mood.plain : Mood.ok), onTap: () async { final f = await takePhotos(context, title: 'Inspection report', papers: true); if (mounted) setState(() { _reports.addAll(f); _bad = null; }); })]),
    ], gap: 20);
  }

  Widget _what(Job j) {
    final own = strs(ref.now.me.settings['lines']), lines = own.isNotEmpty ? own : const ['Tested, works', 'Changed the part', 'Cleaned it', 'Left the area clean', 'Needs another look'];
    return Stack_([
      Stack_([Text(_said.isNotEmpty ? 'Read it before it is saved' : 'What did you do?', style: context.tq), Text(_said.isEmpty ? 'Say it, type it, or tap a saved line.' : _tidied ? 'Hoistra tidied your words. Change anything that is wrong.' : 'Change anything that is wrong.', style: context.body.on(context.tone.ink2))], gap: 6),
      Btn.ink(_said.isEmpty ? 'Say it' : 'Say it again', () async {
        final s = await listen_(context);
        if (s == null || s.trim().isEmpty || !mounted) return;
        final tidy = await tidied(ref, s, j);
        if (mounted) setState(() { _said = s; _tidied = tidy != null; _note.text = tidy ?? '${w.cap(s.trim())}${RegExp(r'[.!?]$').hasMatch(s.trim()) ? '' : '.'}'; _bad = null; });
      }, icon: Ic.microphoneFill),
      Inp(_note, lines: 5, place: 'Or type here', label: 'What you did', bad: _bad != null, onChanged: (_) { if (_bad != null) setState(() => _bad = null); }),
      if (_bad != null) Text(_bad!, style: context.t4.mid.on(context.tone.risk)),
      if (_tidied) Box(pad: const EdgeInsets.all(14), child: Stack_([Text('Your own words', style: context.t4.heavy), Text(_said, style: context.t4)], gap: 4)),
      Fld('Your saved lines', Picks([for (final x in lines) Pick(x, false, () => setState(() { final s = _note.text.trim(); _note.text = s.isEmpty ? '$x.' : '$s $x.'; _bad = null; }))])),
    ], gap: 20);
  }

  Widget _last(Job j) {
    final s = _seconds ?? j.seconds(), came = _heldBefore(j);
    return Stack_([
      Text('Three last questions', style: context.tq),
      Fld('Does it work now?', Rows([Opt('Yes', _works == 0, () => setState(() { _works = 0; _bad = null; })), Opt('No, not yet', _works == 1, () => setState(() { _works = 1; _bad = null; }), sub: 'The job goes on hold, with a date to come back')]), error: _bad),
      Fld('Was it fixed in one visit?', Rows([Opt('Yes', _one ?? !came, () => setState(() => _one = true)), Opt('No, somebody came back', !(_one ?? !came), () => setState(() => _one = false))])),
      Fld('Is the time right?', Rows([Line(w.length(s), sub: _seconds == null ? 'From the timer' : 'The timer said ${w.length(j.seconds())}', left: const Tile(Ic.timer), arrow: false, end: Text('Change', style: context.link), onTap: () => _hours(j))])),
    ], gap: 20);
  }

  Future<void> _hours(Job j) async {
    final m = ((_seconds ?? j.seconds()) / 60).round();
    var h = m ~/ 60, min = m % 60, why = _hoursWhy.isEmpty ? 'I forgot to pause' : _hoursWhy;
    final ok = await sheet<bool>(context, 'Correct the time', (c) => StatefulBuilder(builder: (c, set) => Stack_([
      Row(children: [
        Expanded(child: Fld('Hours', Stepper_('$h', () => set(() => h = h > 0 ? h - 1 : 0), () => set(() => h = h < 23 ? h + 1 : 23), 'hour'))), const SizedBox(width: 12),
        Expanded(child: Fld('Minutes', Stepper_(w.two(min), () => set(() => min = (min - 5) < 0 ? 0 : min - 5), () => set(() => min = min + 5 > 59 ? 59 : min + 5), '5 minutes'))),
      ]),
      Fld('Why?', Picks([for (final x in const ['I forgot to pause', 'Lunch break', 'I worked before Start', 'Another reason']) Pick(x, why == x, () => set(() => why = x))])),
      Btn.main('Save the time', () => h * 60 + min < 1 ? toast(c, 'At least one minute.', mood: Mood.warn) : leave(c, true)),
    ], gap: 20)), sub: 'The timer said ${w.length(j.seconds())}. Both numbers are kept.');
    if (ok == true) setState(() { _seconds = (h * 60 + min) * 60; _hoursWhy = why; });
  }

  Widget _result(Job j) {
    final c = j.cert ?? const {}, ends = w.when(c['expires']);
    return Stack_([
      Stack_([Text('The result', style: context.tq), if (str(c['name']).isNotEmpty) Text(str(c['name']), style: context.body.on(context.tone.ink2))], gap: 6),
      Rows([
        Opt('Passed', _res == 0, () => setState(() { _res = 0; _bad = null; }), sub: 'You have the new certificate'),
        Opt('Passed, certificate to follow', _res == 1, () => setState(() { _res = 1; _bad = null; }), sub: 'The tester sends it later'),
        Opt('Failed', _res == 2, () => setState(() { _res = 2; _bad = null; }), sub: 'Something must be repaired first'),
      ]),
      if (_res == 0) ...[
        AddPhotos(_paper, title: 'Certificate', label: 'Photo of the certificate', many: false, onChange: () => setState(() {})),
        Fld('Certificate number', Inp(_no, cap: TextCapitalization.characters, bad: _badNo != null), error: _badNo, hint: 'As it stands on the paper'),
        Fld('Runs out on', PickField(_expires == null ? 'Choose the day' : w.dayLong(_expires!), () async { final d = await pickDay(context, first: w.tomorrow, last: DateTime(w.today.year + 11), at: _expires ?? DateTime(w.today.year + 1, w.today.month, w.today.day)); if (d != null && mounted) setState(() { _expires = d; _badDay = null; }); }, icon: Ic.calendarDots, empty: _expires == null, bad: _badDay != null), error: _badDay),
      ],
      if (_res == 1) ...[
        Note(ends == null ? 'There is no certificate in date' : 'The old certificate runs out on ${w.dayLong(ends)}', mood: Mood.warn, icon: Ic.clockCountdown, text: 'Until the new one is here, this job waits at “To check”.'),
        Fld('Who sends it?', Picks([for (final x in {if (j.vendorName.isNotEmpty) j.vendorName, w.cap(boss(ref.now)), 'Someone else'}) Pick(x, _from == x, () => setState(() => _from = x))])),
        Fld('By when?', PickField(_by == null ? 'Choose a day' : w.dayFull(_by!), () async { final d = await pickDay(context, at: _by); if (d != null && mounted) setState(() => _by = d); }, icon: Ic.calendarDots, empty: _by == null)),
      ],
      if (_res == 2) ...[
        Fld('What failed?', Inp(_failed, lines: 3, place: 'For example: no start on the standby supply', bad: _bad != null)),
        Note('A repair ticket goes to ${boss(ref.now)} now', mood: Mood.risk, icon: Ic.warning, text: 'High priority, with your note and photos. The old certificate stays as it is.'),
      ],
      if (_bad != null) Text(_bad!, style: context.t4.mid.on(context.tone.risk)),
    ], gap: 20);
  }
}

/// Minus, a number, plus.
class Stepper_ extends StatelessWidget {
  const Stepper_(this.v, this.less, this.more, this.word, {super.key});
  final String v, word;
  final VoidCallback less, more;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: context.tone.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: context.tone.field)),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [IconTap(Ic.minus, '$word less', less), Text(v, style: context.t2.nums), IconTap(Ic.plus, '$word more', more)]),
  );
}

/// The work is done but the thing does not work yet: on hold, with a day to come back.
class NotWorking extends ConsumerStatefulWidget {
  const NotWorking(this.id, this.note, this.files, {super.key});
  final String id, note;
  final List<Rec> files;
  @override
  ConsumerState<NotWorking> createState() => _NotWorkingState();
}

class _NotWorkingState extends ConsumerState<NotWorking> {
  int _need = 0, _day = 1;
  DateTime? _back = w.tomorrow;
  final _what = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final b = ref.b, j = b.job(widget.id), days = <(String, DateTime?)>[('Today', w.today), ('Tomorrow', w.tomorrow), (_day == 2 && _back != null ? w.dayShort(_back!) : 'Pick a date', _back)];
    return Page_('Not working yet', sub: j?.title, close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      const Note('This job stays open', mood: Mood.hold, text: 'It goes on hold, so everybody sees that it is not working yet.'),
      Fld('What is still needed?', Rows([for (final (i, x) in const ['A part', 'A vendor', 'More time'].indexed) Opt(x, _need == i, () => setState(() => _need = i))])),
      Inp(_what, place: _need == 0 ? 'Which part?' : _need == 1 ? 'Which vendor, and for what?' : 'A few words, if it helps'),
      Fld('When do you come back?', Picks([for (final (i, d) in days.indexed) Pick(d.$1, _day == i, () async {
        if (i != 2) return setState(() { _day = i; _back = d.$2; });
        final x = await pickDay(context, at: _back);
        if (x != null && mounted) setState(() { _day = 2; _back = x; });
      })])),
    ], gap: 20))], bar: ActionBar([Btn.main('Put on hold and set the date', () async {
      final what = _what.text.trim();
      await ref.desk.act('job.hold', {'id': widget.id, 'reason': const ['part', 'vendor', 'notfixed'][_need], 'note': [widget.note, if (what.isNotEmpty) what].join(' '), if (_need == 0) 'part': what, 'files': widget.files, if (_back != null) 'back': w.iso(_back!), if (_need < 2) 'ask': Desk.newId()});
      if (!context.mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      await open<void>(context, Moment(Ic.pause, 'On hold', 'You come back ${_back == null ? 'later' : w.near(_back!)}. Your work and time are kept.', mood: Mood.hold, actions: [Builder(builder: (c) => Btn.main('Back to My jobs', () => home(c)))]));
    }, icon: Ic.pause)]));
  }
}

/// Done: what happens now, and the next job.
class DonePage extends ConsumerWidget {
  const DonePage(this.id, this.result, {super.key, this.stopped = ''});
  final String id, stopped;
  final int result;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, j = b.job(id), next = todays(b).where((x) => x.id != id).firstOrNull, who = w.cap(boss(b)), f = j?.finish;
    final (icon, mood, title, text) = stopped.isNotEmpty
        ? (Ic.userSwitch, Mood.warn, 'Your work is kept', stopped)
        : result == 2
        ? (Ic.warning, Mood.risk, 'The check did not pass', '$who has the repair ticket now. The job waits until the repair is done.')
        : result == 1
        ? (Ic.clock, Mood.hold, 'Done, certificate to follow', 'The job waits for the paper. Add it here when it comes.')
        : j?.status == 'check'
        ? (Ic.checkFat, Mood.ok, 'Good work', '$who checks it, then it is closed.')
        : (Ic.checkFat, Mood.ok, 'Good work', 'The job is closed and everyone who waits for it is told.');
    return Moment(icon, title, b.online ? text : '$text It is sent when the signal is back.', mood: mood, body: [
      if (f != null) Kv([('Time', w.length(int_(f['seconds']))), if (f['oneVisit'] == true) ('Fixed in one visit', 'Yes')]),
      if (next != null) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Head('Next'), Rows([JobRow(next)])]),
    ], actions: [if (next != null) Btn.main('Open the next job', () => swap<void>(context, JobPage(next.id))), next == null ? Btn.main('Back to My jobs', () => home(context)) : Btn.ghost('Back to My jobs', () => home(context))]);
  }
}

/// The certificate that was to follow.
class CertPage extends ConsumerStatefulWidget {
  const CertPage(this.id, {super.key});
  final String id;
  @override
  ConsumerState<CertPage> createState() => _CertPageState();
}

class _CertPageState extends ConsumerState<CertPage> {
  final List<Rec> _paper = [];
  final _no = TextEditingController();
  DateTime? _expires;
  String? _a, _b;
  @override
  Widget build(BuildContext context) => Page_('Add the certificate', sub: ref.b.job(widget.id)?.title, close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
    AddPhotos(_paper, title: 'Certificate', label: 'Photo of the certificate', many: false, onChange: () => setState(() {})),
    Fld('Certificate number', Inp(_no, cap: TextCapitalization.characters, bad: _a != null), error: _a),
    Fld('Runs out on', PickField(_expires == null ? 'Choose the day' : w.dayLong(_expires!), () async { final d = await pickDay(context, first: w.tomorrow, last: DateTime(w.today.year + 11), at: _expires ?? DateTime(w.today.year + 1, w.today.month, w.today.day)); if (d != null && mounted) setState(() => _expires = d); }, icon: Ic.calendarDots, empty: _expires == null, bad: _b != null), error: _b),
  ], gap: 20))], bar: ActionBar([Btn.main('Add it to the job', () async {
    setState(() { _a = _no.text.trim().isEmpty ? 'Type the certificate number.' : null; _b = _expires == null ? 'Choose the day it runs out.' : null; });
    if (_a != null || _b != null) return;
    await ref.desk.act('job.cert', {'id': widget.id, 'no': _no.text.trim(), 'expires': w.iso(_expires!), if (_paper.isNotEmpty) 'file': _paper.first});
    if (context.mounted) { leave(context); toast(context, 'The certificate is on the job. ${w.cap(boss(ref.now))} can check the work now.'); }
  })]));
}
