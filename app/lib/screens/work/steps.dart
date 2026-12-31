import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../ai/ask.dart';
import '../files.dart';
import 'finish.dart';
import 'hold.dart';
import 'job.dart';
import 'round.dart';

const stepKinds = {'tick': 'Tick when done', 'yesno': 'Yes or no', 'number': 'A number', 'pff': 'Pass, flag or fail', 'choice': 'Choose one', 'photo': 'Photo', 'signature': 'Signature', 'stop': 'A stop on the way'};

/// What was answered, in a few words.
String answerSay(Step s) {
  final a = s.answer;
  if (a == null) return '';
  if (a.na) return 'Not applicable${a.note.isEmpty ? '' : ': ${a.note}'}';
  final v = w.str_(a.v);
  final say = switch (s.k) {
    'tick' => 'Done',
    'yesno' => w.cap(v),
    'number' => () {
      final x = num.tryParse(v), lo = num.tryParse('${s.spec['min']}'), hi = num.tryParse('${s.spec['max']}'), u = str(s.spec['unit']);
      final word = x == null || (lo == null && hi == null) ? '' : hi != null && x > hi ? ', above normal' : lo != null && x < lo ? ', below normal' : ', normal';
      return '${w.num_(v)}${u.isEmpty ? '' : ' $u'}$word';
    }(),
    'pff' || 'stop' => switch (v) { 'pass' || 'ok' => 'Pass', 'flag' => 'Flag', 'fail' => 'Fail', _ => 'Not reached' },
    'photo' => w.many(a.files.length, 'photo'),
    'signature' => 'Signed',
    _ => v,
  };
  return a.note.isEmpty ? say : '$say. ${a.note}';
}

/// All steps of a job on the lift shaft, with what was answered.
class StepList extends ConsumerWidget {
  const StepList(this.j, {super.key, this.go = false});
  final Job j;
  final bool go;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = j.nextStep;
    return Shaft([for (final (i, s) in j.steps.indexed) ShaftItem(
      s.t, done: s.done && !(s.answer?.bad ?? false), bad: s.answer?.bad ?? false, now: go && i == now,
      sub: s.back.isNotEmpty ? 'Sent back: ${s.back}' : s.done ? answerSay(s) : stepKinds[s.k],
      onTap: go ? () => open<void>(context, StepPage(j.id, s.id)) : null,
      extra: s.answer == null || s.answer!.files.isEmpty || s.k == 'signature' ? null : Photos(s.answer!.files, across: 3),
    )], ground: context.tone.bg);
  }
}

class AllSteps extends ConsumerWidget {
  const AllSteps(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, j = b.job(id);
    if (j == null) return Loaded('/jobs/$id', (c, r, _) => _page(c, ref, Job(r), false), page: 'All steps');
    return _page(context, ref, j, j.status == 'progress' && (b.mine(j) || j.help.contains(b.me.id)));
  }

  Widget _page(BuildContext context, WidgetRef ref, Job j, bool go) => Page_(
    'All steps', sub: '${j.stepsDone} of ${j.steps.length} answered', not: j.id, body: [Padding(padding: side.copyWith(top: 12), child: StepList(j, go: go))],
    bar: !go ? null : ActionBar(row: true, [Btn('Finish', () => finishOr(context, ref, j)), Expanded(child: Btn.main('Continue', () => carryOn(context, ref, j)))]),
  );
}

/// To the finish, or a list of what is still open.
Future<void> finishOr(BuildContext context, WidgetRef ref, Job j) async {
  final openOnes = j.steps.where((s) => !s.done).toList();
  if (openOnes.isEmpty) return open<void>(context, FinishPage(j.id));
  final n = openOnes.length;
  final go = await sheet<bool>(context, n == 1 ? 'One step is still open' : '$n steps are still open', (c) => Rows([for (final s in openOnes.take(8)) Line(s.t, sub: stepKinds[s.k], left: const Tile(Ic.listChecks))]), sub: 'This job finishes when ${n == 1 ? 'it is' : 'they are'} answered.', actions: (c) => [Btn.main(n == 1 ? 'Answer it now' : 'Answer them now', () => leave(c, true))]);
  if (go == true && context.mounted) await open<void>(context, isRound(j) ? RoundPage(j.id) : StepPage(j.id, openOnes.first.id));
}

/// One question at a time, with the shaft beside it.
class StepPage extends ConsumerStatefulWidget {
  const StepPage(this.id, this.step, {super.key});
  final String id, step;
  @override
  ConsumerState<StepPage> createState() => _StepPageState();
}

class _Draft {
  Object? v;
  List<Rec> files = [];
  final note = TextEditingController(), number = TextEditingController();
  final pad = GlobalKey<SignPadState>();
  bool signed = false;
}

class _StepPageState extends ConsumerState<StepPage> {
  late String _at = widget.step;
  final Map<String, _Draft> _d = {};
  bool _why = false; // a Flag or Fail: what is wrong with it
  String? _bad;

  _Draft _draft(Step s) => _d.putIfAbsent(s.id, () {
    final x = _Draft(), a = s.answer;
    if (a != null && !a.na) {
      x.v = a.v;
      x.note.text = a.note;
      x.files = [for (final f in a.files) f.m];
      if (s.k == 'number') x.number.text = w.num_(a.v);
      x.signed = s.k == 'signature';
    }
    return x;
  });

  void _go(String id) => setState(() { _at = id; _why = false; _bad = null; });

  Future<void> _save(Job j, Step s, Rec answer) async {
    FocusScope.of(context).unfocus();
    await HapticFeedback.selectionClick();
    await ref.desk.act('job.step', {'id': j.id, 'step': s.id, 'answer': answer});
    if (!mounted) return;
    final now = ref.now.job(j.id);
    if (now == null) return leave(context);
    final i = now.steps.indexWhere((x) => x.id == s.id);
    final next = now.steps.skip(i + 1).where((x) => !x.done).firstOrNull ?? now.steps.where((x) => !x.done).firstOrNull;
    if (next != null) return _go(next.id);
    await open<void>(context, FinishPage(j.id));
  }

  Future<void> _next(Job j, Step s) async {
    final x = _draft(s), note = x.note.text.trim();
    String? bad;
    var v = x.v;
    switch (s.k) {
      case 'tick' when v == null: bad = 'Tick this first.';
      case 'yesno' || 'choice' when v == null: bad = 'Choose one answer.';
      case 'pff' || 'stop' when v == null: bad = 'Choose Pass, Flag or Fail.';
      case 'number':
        v = num.tryParse(x.number.text);
        if (v == null) bad = 'Type the number you read.';
      case 'photo':
        if (x.files.isEmpty) bad = 'Take at least one photo.';
        v = [for (final f in x.files) f['id']];
      case 'signature':
        if (!x.signed && !(x.pad.currentState?.any ?? false)) bad = 'Sign with your finger first.';
        v = 'signed';
    }
    if (bad != null) return setState(() => _bad = bad);
    if ((s.k == 'pff' || s.k == 'stop') && v != 'pass') {
      if (!_why) return setState(() { _why = true; _bad = null; });
      if (note.isEmpty && x.files.isEmpty) return setState(() => _bad = 'Write a few words, or add a photo.');
      final ticket = await _ticket(j, s, note, x.files, v == 'fail');
      if (ticket == null || !mounted) return;
      return _save(j, s, {'v': v, if (note.isNotEmpty) 'note': note, if (x.files.isNotEmpty) 'files': x.files, if (ticket.isNotEmpty) 'ticket': ticket});
    }
    if (s.k == 'signature' && !x.signed) {
      final f = await x.pad.currentState!.save();
      if (!mounted) return;
      x.files = [await ref.desk.addFile(f, name: 'signature.png', title: 'Signature', move: true)];
      x.signed = true;
    }
    if (mounted) await _save(j, s, {'v': v, if (note.isNotEmpty) 'note': note, if (x.files.isNotEmpty) 'files': x.files});
  }

  /// A fault found on the way becomes its own ticket, filled in already. Empty: no ticket; null: closed without a choice.
  Future<String?> _ticket(Job j, Step s, String note, List<Rec> files, bool fail) async {
    final what = note.isEmpty ? s.t : note.split(RegExp(r'[.\n]')).first.trim(), name = j.assetName.isEmpty ? j.title : j.assetName, title = '$name: ${w.low(what)}';
    final r = await sheet<bool>(context, 'Raise a ticket for this?', (c) => Rows([
      Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 64, height: 64, child: ClipRRect(borderRadius: BorderRadius.circular(12), child: files.isEmpty ? Thumb(drawingFor(name, j.category)) : FileImage_(str(files.first['id']), str(files.first['name']), small: true))), const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: c.b), const Gap(2), Text(j.place, style: c.t4), const Gap(8), Wrap(spacing: 6, runSpacing: 6, children: [Pri(fail ? 'High' : 'Medium'), Pill(files.isEmpty ? 'Your note' : 'Your note and photo', dot: false)])])),
      ])),
    ]), sub: 'It is filled in already. You carry on with this job.', actions: (c) => [Btn.main('Raise the ticket', () => leave(c, true)), Btn.ghost('Not now', () => leave(c, false))]);
    if (r == null) return null;
    if (!r) return '';
    final id = Desk.newId();
    await ref.desk.act('ticket.create', {'id': id, 'title': title.length > 190 ? title.substring(0, 190) : title, 'words': note.isEmpty ? s.t : note, 'building': j.building, if (j.asset.isNotEmpty) 'asset': j.asset, 'place': j.place, 'priority': fail ? 'High' : 'Medium', 'photos': files, 'job': j.id, 'step': s.id});
    if (mounted) toast(context, 'Ticket raised. Go on with this job.');
    return id;
  }

  Future<void> _na(Job j, Step s) async {
    const L = ['This asset does not have it', 'Done on another job today', 'Cannot be reached safely', 'Another reason'];
    var on = 0;
    final say = TextEditingController();
    final ok = await sheet<bool>(context, 'Why does this step not fit?', (c) => StatefulBuilder(builder: (c, set) => Stack_([
      Rows([for (final (i, x) in L.indexed) Opt(x, on == i, () => set(() => on = i))]),
      if (on == 3) Inp(say, place: 'A few words', auto: true),
      Btn.main('Mark not applicable', () => on == 3 && say.text.trim().isEmpty ? toast(c, 'Write a few words.', mood: Mood.warn) : leave(c, true)),
    ])), sub: 'It counts as answered. ${w.cap(boss(ref.now))} can see your reason.');
    if (ok == true && mounted) await _save(j, s, {'na': true, 'note': on == 3 ? say.text.trim() : L[on]});
  }

  @override
  Widget build(BuildContext context) {
    final j = ref.watch(book.select((b) => b.job(widget.id))), t = context.tone;
    final i = j?.steps.indexWhere((s) => s.id == _at) ?? -1;
    if (j == null || i < 0) return const Page_('Step', close: true, body: [Empty(Ic.listChecks, 'This step is not on the job any more', text: 'Your answers are kept.')]);
    final s = j.steps[i], x = _draft(s), n = j.steps.length, wait = s.m['_wait'] == true;
    final bad = {for (final (k, y) in j.steps.indexed) if (y.answer?.bad ?? false) k};
    return Scaffold(body: SafeArea(bottom: false, child: Column(children: [
      const TopBars(),
      Padding(padding: const EdgeInsets.fromLTRB(8, 2, 14, 2), child: Row(children: [
        IconTap(Ic.x, 'Close, your answers are kept', () => leave(context)),
        Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(j.assetName.isEmpty ? j.title : j.assetName, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.b), Text(j.ref, style: context.t5)]))),
        TimerPill(j),
      ])),
      Padding(padding: side, child: Row(children: [
        Expanded(child: Text('Step ${i + 1} of $n', style: context.t4.on(t.muted))),
        Tap(onTap: () => swap<void>(context, AllSteps(j.id)), radius: 8, child: Container(constraints: const BoxConstraints(minHeight: 44), alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 6), child: Text('All steps', style: context.link))),
      ])),
      Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 0, 8), child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Rail(n, i, bad: bad), const SizedBox(width: 16),
        Expanded(child: AnimatedSwitcher(duration: const Duration(milliseconds: 180), layoutBuilder: (a, b) => Stack(alignment: Alignment.topLeft, children: [...b, ?a]), child: LayoutBuilder(key: ValueKey('$_at$_why'), builder: (context, box) => SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, padding: const EdgeInsets.only(right: 20, bottom: 12),
          child: ConstrainedBox(constraints: BoxConstraints(minHeight: box.maxHeight - 12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Stack_([
              Semantics(header: true, child: Text(_why ? 'What is wrong with it?' : s.t, style: context.tq)),
              if (s.back.isNotEmpty) Note('Sent back', mood: Mood.warn, icon: Ic.arrowUUpLeft, text: s.back),
              if (_why) Text('A photo and a few words, so the next person knows.', style: context.t3.on(t.ink2)) else if (s.help.isNotEmpty) Text(s.help, style: context.t3.on(t.ink2)),
              if (_why) ..._whyBody(s, x) else _body(j, s, x),
              if (_bad != null) Semantics(liveRegion: true, child: Text(_bad!, style: context.t4.mid.on(t.risk))),
              if (wait) Note('This step is new', text: 'It can be answered after it is sent to the server.', icon: Ic.cloudArrowUp),
            ]),
            if (!_why && !wait) Padding(padding: const EdgeInsets.only(top: 24), child: Picks([Pick('Not applicable', false, () => _na(j, s), icon: Ic.minus), Pick('Ask Hoistra', false, () => askStep(context, ref, j, s), icon: Ic.sparkle)])),
          ])),
        )))),
      ]))),
      ActionBar(row: true, [
        _why ? Square(Ic.caretLeft, 'Back to the answer', () => setState(() => _why = false)) : Square(Ic.pause, 'On hold', () => holdSheet(context, ref, j)),
        Expanded(child: Btn.main(_why ? 'Save and go on' : j.steps.where((y) => !y.done && y.id != s.id).isEmpty ? 'Finish the steps' : 'Next step', wait ? null : () => _next(j, s), enabled: !wait)),
      ]),
    ])));
  }

  List<Widget> _whyBody(Step s, _Draft x) => [
    AddPhotos(x.files, title: s.t, onChange: () => setState(() => _bad = null), label: 'Add a photo'),
    Inp(x.note, lines: 3, place: 'Say what you see', label: 'What is wrong', onChanged: (_) => setState(() => _bad = null)),
    Picks([for (final q in const ['It is loose', 'It is noisy', 'It leaks', 'A part is missing']) Pick(q, false, () => setState(() { x.note.text = x.note.text.trim().isEmpty ? '$q.' : '${x.note.text.trim()} $q.'; _bad = null; }))]),
  ];

  Widget _body(Job j, Step s, _Draft x) {
    final p = s.spec;
    String say(String k, [String or = '']) => str(p[k]).isEmpty ? or : str(p[k]);
    void set(Object? v) => setState(() { x.v = v; _bad = null; });
    switch (s.k) {
      case 'yesno':
        final bad = say('bad', 'no').toLowerCase();
        return Opts([for (final v in const ['yes', 'no']) Opt(w.cap(v), x.v == v, () => set(v), sub: say(v), big: true, icon: v == bad ? Ic.warning : Ic.check, mood: v == bad ? Mood.warn : Mood.ok)]);
      case 'number':
        return NumBox(x.number, p, onChanged: () => setState(() => _bad = null));
      case 'pff' || 'stop':
        return Opts([
          Opt('Pass', x.v == 'pass', () => set('pass'), sub: say('pass', 'Works as it should'), big: true, icon: Ic.check, mood: Mood.ok),
          if (s.k == 'pff') Opt('Flag', x.v == 'flag', () => set('flag'), sub: say('flag', 'Works, but needs attention soon'), big: true, icon: Ic.flag, mood: Mood.warn),
          Opt('Fail', x.v == 'fail', () => set('fail'), sub: say('fail', 'Not safe, or not working'), big: true, icon: Ic.x, mood: Mood.risk),
        ]);
      case 'choice':
        return Opts([for (final o in strs(p['options'])) Opt(o, x.v == o, () => set(o), big: true)]);
      case 'photo':
        return Stack_([
          AddPhotos(x.files, title: s.t, onChange: () => setState(() => _bad = null)),
          if (x.files.isNotEmpty) Note('${w.many(x.files.length, 'photo')} saved on this phone', mood: Mood.ok, text: 'Sent by itself when there is a signal.'),
        ]);
      case 'signature':
        return x.signed && x.files.isNotEmpty
            ? Stack_([Container(height: 200, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: context.tone.rule)), padding: const EdgeInsets.all(12), child: FileImage_(str(x.files.first['id']), str(x.files.first['name']), fit: BoxFit.contain)), Align(alignment: Alignment.centerLeft, child: Btn.ghost('Sign again', () => setState(() { x.signed = false; x.files = []; })))])
            : SignPad(key: x.pad, name: '${ref.now.me.name}, ${w.dayLong(w.today)}');
      default:
        return Opts([Opt(say('label', 'Done'), x.v != null, () => set(x.v == null ? 'done' : null), sub: say('note'), big: true, many: true)]);
    }
  }
}

/// A number with its normal range, and at once whether it is normal.
class NumBox extends StatelessWidget {
  const NumBox(this.c, this.spec, {super.key, required this.onChanged, this.auto = false});
  final TextEditingController c;
  final Rec spec;
  final VoidCallback onChanged;
  final bool auto;
  @override
  Widget build(BuildContext context) {
    final t = context.tone, v = num.tryParse(c.text), lo = num.tryParse('${spec['min']}'), hi = num.tryParse('${spec['max']}'), u = str(spec['unit']);
    final a = lo ?? 0, z = hi ?? (lo == null ? 100 : lo * 2), room = (z - a) == 0 ? 1 : (z - a);
    final from = (lo ?? 0) == 0 ? 0 : a - room * 1.2, to = z + room * 1.2;
    double at(num x) => ((x - from) / (to - from)).clamp(.02, .98).toDouble();
    String gap(num d) => w.num_((d * 100).round() / 100);
    return Stack_([
      Semantics(label: str(spec['label']), child: Inp(c, digits: true, big: true, place: '0', unit: u, auto: auto, onChanged: (_) => onChanged())),
      if (lo != null || hi != null) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LayoutBuilder(builder: (_, box) => SizedBox(height: 18, child: Stack(clipBehavior: Clip.none, children: [
          Positioned(top: 4, left: 0, right: 0, child: Container(height: 10, decoration: BoxDecoration(color: t.divider, borderRadius: BorderRadius.circular(9)))),
          Positioned(top: 4, left: box.maxWidth * (lo == null ? 0 : at(lo)), width: box.maxWidth * ((hi == null ? 1 : at(hi)) - (lo == null ? 0 : at(lo))), child: Container(height: 10, decoration: BoxDecoration(color: t.ok.withValues(alpha: .55), borderRadius: BorderRadius.circular(9)))),
          if (v != null) AnimatedPositioned(duration: const Duration(milliseconds: 260), curve: ease, left: box.maxWidth * at(v) - 3, top: -1, child: Container(width: 6, height: 20, decoration: BoxDecoration(color: t.text, borderRadius: BorderRadius.circular(4), border: Border.all(color: t.bg, width: 1)))),
        ]))),
        const Gap(6),
        Text(lo != null && hi != null ? 'Normal: ${w.num_(lo)} to ${w.num_(hi)} $u' : hi != null ? 'Normal: up to ${w.num_(hi)} $u' : 'Normal: ${w.num_(lo)} $u or more', textAlign: TextAlign.center, style: context.t5),
      ]),
      if (v != null && (lo != null || hi != null)) Semantics(liveRegion: true, child: hi != null && v > hi
          ? Note('${gap(v - hi)} $u above normal', mood: Mood.risk, text: str(spec['high']))
          : lo != null && v < lo
          ? Note('${gap(lo - v)} $u below normal', mood: Mood.warn, text: str(spec['low']))
          : const Note('Normal', mood: Mood.ok)),
    ], gap: 14);
  }
}

/// A place to sign with a finger.
class SignPad extends StatefulWidget {
  const SignPad({super.key, required this.name});
  final String name;
  @override
  State<SignPad> createState() => SignPadState();
}

class SignPadState extends State<SignPad> {
  final List<List<Offset>> _lines = [];
  final _paper = GlobalKey();
  bool get any => _lines.fold(0, (n, l) => n + l.length) > 8;

  Future<File> save() async {
    final b = _paper.currentContext!.findRenderObject()! as RenderRepaintBoundary, img = await b.toImage(pixelRatio: 2), d = await img.toByteData(format: ui.ImageByteFormat.png);
    final f = File('${(await getTemporaryDirectory()).path}/signature-${DateTime.now().microsecondsSinceEpoch}.png');
    return f.writeAsBytes(d!.buffer.asUint8List());
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Semantics(
      label: 'Sign here with your finger',
      child: Container(
        height: 200, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), boxShadow: context.tone.shadow),
        child: RawGestureDetector(
          gestures: {_Now: GestureRecognizerFactoryWithHandlers<_Now>(_Now.new, (g) => g
            ..onStart = ((d) => setState(() => _lines.add([d.localPosition])))
            ..onUpdate = ((d) => setState(() => _lines.last.add(d.localPosition))))},
          child: RepaintBoundary(key: _paper, child: CustomPaint(painter: _Ink(_lines, widget.name), child: const SizedBox.expand())),
        ),
      ),
    ),
    const Gap(4),
    Align(alignment: Alignment.centerLeft, child: Btn.ghost('Clear and sign again', _lines.isEmpty ? null : () => setState(_lines.clear), enabled: _lines.isNotEmpty)),
  ]);
}

/// Takes the finger at once, so the page does not scroll under a signature.
class _Now extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _Ink extends CustomPainter {
  _Ink(this.lines, this.name);
  final List<List<Offset>> lines;
  final String name;
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..color = Colors.white);
    c.drawLine(Offset(16, s.height - 40), Offset(s.width - 16, s.height - 40), Paint()..color = const Color(0xFFD9D5C9));
    (TextPainter(text: TextSpan(text: name, style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: Color(0xFF6E6B63))), textDirection: TextDirection.ltr)..layout(maxWidth: s.width - 32)).paint(c, Offset(16, s.height - 30));
    final p = Paint()..color = const Color(0xFF1A1A18)..strokeWidth = 3..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    for (final l in lines) {
      if (l.length == 1) {
        c.drawCircle(l.first, 1.5, Paint()..color = p.color);
        continue;
      }
      final path = Path()..moveTo(l.first.dx, l.first.dy);
      for (var i = 1; i < l.length; i++) {
        final m = Offset((l[i - 1].dx + l[i].dx) / 2, (l[i - 1].dy + l[i].dy) / 2);
        path.quadraticBezierTo(l[i - 1].dx, l[i - 1].dy, m.dx, m.dy);
      }
      c.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_Ink old) => true;
}

/// Steps written on the phone, or taken from a saved list.
class AddSteps extends ConsumerStatefulWidget {
  const AddSteps(this.id, {super.key});
  final String id;
  @override
  ConsumerState<AddSteps> createState() => _AddStepsState();
}

class _AddStepsState extends ConsumerState<AddSteps> {
  final List<(TextEditingController, String, Rec)> _L = [(TextEditingController(), 'tick', {})];
  String? _bad;

  Future<void> _saved() async {
    final got = await open<List<Rec>>(context, const PickSteps());
    if (got == null || !mounted) return;
    setState(() {
      _L.removeWhere((x) => x.$1.text.trim().isEmpty);
      _L.addAll([for (final s in got) (TextEditingController(text: str(s['t'])), str(s['k']), rec(s['spec']))]);
    });
  }

  @override
  Widget build(BuildContext context) => Page_('Add steps', sub: ref.b.job(widget.id)?.title, close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
    for (final (i, x) in _L.indexed)
      Box(pad: const EdgeInsets.fromLTRB(14, 12, 6, 12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Inp(x.$1, place: 'What must be done', label: 'Step ${i + 1}'), const Gap(8),
          Picks([for (final k in const ['tick', 'yesno', 'number', 'pff', 'photo']) Pick(stepKinds[k]!, x.$2 == k, () => setState(() => _L[i] = (x.$1, k, k == x.$2 ? x.$3 : {})))]),
        ])),
        IconTap(Ic.trash, 'Remove this step', () => setState(() => _L.removeAt(i)), size: 20, color: context.tone.muted),
      ])),
    if (_bad != null) Text(_bad!, style: context.t4.mid.on(context.tone.risk)),
    Btn('One more step', () => setState(() => _L.add((TextEditingController(), 'tick', {}))), icon: Ic.plus),
    Btn('Take a saved list', _saved, icon: Ic.listChecks),
  ]))], bar: ActionBar([Btn.main('Add to the job', () async {
    final steps = [for (final x in _L) if (x.$1.text.trim().isNotEmpty) {'t': x.$1.text.trim(), 'k': x.$2, 'spec': x.$3}];
    if (steps.isEmpty) return setState(() => _bad = 'Write at least one step.');
    await ref.desk.act('job.steps', {'id': widget.id, 'steps': steps});
    if (context.mounted) { leave(context); toast(context, '${w.many(steps.length, 'step')} added'); }
  })]));
}

/// The saved step lists of the company (SOPs). Picking one shows its steps first.
class PickSteps extends ConsumerWidget {
  const PickSteps({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => LoadedPage('Saved step lists', '/sops', (c, r, _) => Page_('Saved step lists', close: true, body: [Padding(padding: side.copyWith(top: 8), child: recs(r['sops']).isEmpty ? const Empty(Ic.listChecks, 'No saved lists yet', text: 'They are written on the web, under Maintenance.') : Rows([
    for (final s in recs(r['sops'])) Line(str(s['name']), sub: w.many(int_(s['steps']), 'step'), left: const Tile(Ic.listChecks), onTap: () async {
      final x = await open<List<Rec>>(c, SopPage(str(s['id']), pick: true));
      if (x != null && c.mounted) leave(c, x);
    }),
  ]))]));
}

class SopPage extends StatelessWidget {
  const SopPage(this.id, {super.key, this.pick = false});
  final String id;
  final bool pick;
  @override
  Widget build(BuildContext context) => LoadedPage('Steps', '/sops/$id', (c, r, _) => Page_(str(r['name']), sub: w.many(recs(r['steps']).length, 'step'), body: [
    if (str(r['about']).isNotEmpty) Padding(padding: side.copyWith(top: 8), child: Text(str(r['about']), style: c.body.on(c.tone.ink2))),
    Padding(padding: side.copyWith(top: 16), child: Shaft([for (final s in recs(r['steps'])) ShaftItem(str(s['t']), sub: str(rec(s['spec'])['help']).isEmpty ? stepKinds[str(s['k'])] : str(rec(s['spec'])['help']))], ground: c.tone.bg)),
  ], bar: pick ? ActionBar([Btn.main('Use these steps', () => leave(c, recs(r['steps'])))]) : null));
}
