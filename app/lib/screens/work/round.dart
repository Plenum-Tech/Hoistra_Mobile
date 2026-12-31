import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../assets/scan.dart';
import '../files.dart';
import 'finish.dart';
import 'hold.dart';
import 'job.dart';

/// A job made of stops: each stop has a place and a code on the wall.
bool isRound(Job j) => j.steps.isNotEmpty && j.steps.where((s) => s.k == 'stop').length * 2 >= j.steps.length;

String _floor(Step s) => str(s.spec['place']).split(',').first.trim();
String _spot(Step s) { final p = str(s.spec['place']).split(', '); return p.length > 1 ? p.skip(1).join(', ') : s.t; }

class RoundPage extends ConsumerWidget {
  const RoundPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, j = b.job(id);
    if (j == null) return const Page_('Round', body: [Empty(Ic.listChecks, 'This round is not here any more')]);
    final n = j.steps.length, k = j.stepsDone, now = j.nextStep, mine = b.mine(j) || j.help.contains(b.me.id), go = mine && j.status == 'progress';
    final others = {for (final s in j.steps) if (s.answer != null && s.answer!.by.isNotEmpty && s.answer!.by != b.me.id) s.answer!.by};
    final floors = {for (final s in j.steps) _floor(s)};
    return Page_(j.title, sub: '$k of $n stops', not: j.id, refresh: true, right: [if (j.status == 'progress') TimerPill(j)], body: [
      Padding(padding: side.copyWith(top: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Bar(k / n), const Gap(8),
        Text(k == n ? 'Every stop is answered.' : others.isEmpty ? 'In walking order. You can stop and go on later.' : '${others.map((x) => w.first(b.name(x))).join(' and ')} did ${j.steps.where((s) => others.contains(s.answer?.by)).length}. You go on from ${_floor(j.steps[now])}.', style: context.t4),
      ])),
      for (final f in floors) Padding(padding: side.copyWith(top: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(f.isEmpty ? 'Stops' : f, style: context.t4.heavy.on(context.tone.text)), const Gap(8),
        Shaft([for (final (i, s) in j.steps.indexed) if (_floor(s) == f) () {
          final v = str(s.answer?.v), bad = s.answer?.bad ?? false, skip = v == 'skip' || (s.answer?.na ?? false);
          return ShaftItem(_spot(s), done: s.done && !bad && !skip, bad: bad || skip, now: i == now && go,
              sub: [str(s.spec['code']), if (bad) 'failed${str(s.answer!.m['ticket']).isEmpty ? '' : ', ticket raised'}' else if (skip) 'not reached' else if (s.done && s.answer!.by.isNotEmpty && s.answer!.by != b.me.id) 'by ${w.first(b.name(s.answer!.by))}'].where((x) => x.isNotEmpty).join(', '),
              onTap: go ? () => open<void>(context, StopPage(j.id, s.id)) : null);
        }()], ground: context.tone.bg),
      ])),
    ], bar: !mine || !j.active ? null : ActionBar(row: true, go
        ? k == n ? [Expanded(child: Btn.main('Finish the round', () => open<void>(context, RoundEnd(j.id))))] : [Square(Ic.pause, 'Pause the round', () => holdSheet(context, ref, j)), Expanded(child: Btn.main('Scan the next stop', () => nextStop(context, ref, j), icon: Ic.qrCode))]
        : [Expanded(child: Btn.main(j.started == null ? 'Start the round' : 'Go on', () => begin(context, ref, j), icon: Ic.play))]));
  }
}

/// Scans the code of a stop. Any stop of the round may be scanned, not only the next one.
Future<void> nextStop(BuildContext context, WidgetRef ref, Job j) async {
  final s = j.steps[j.nextStep < 0 ? 0 : j.nextStep];
  final r = await open<String>(context, ScanPage(title: 'Next: ${_spot(s)}${_floor(s).isEmpty ? '' : ', ${_floor(s)}'}', by: 'The code is missing or dirty', only: (code) {
    final hit = j.steps.where((x) => str(x.spec['code']).toLowerCase() == code.toLowerCase()).firstOrNull;
    return hit == null ? 'This code is not on this round.' : null;
  }));
  if (r == null || !context.mounted) return;
  final hit = r.isEmpty ? s : j.steps.firstWhere((x) => str(x.spec['code']).toLowerCase() == r.toLowerCase());
  await open<void>(context, StopPage(j.id, hit.id, scanned: r.isNotEmpty));
}

/// One stop: all fine with one press, or what failed, or why it was not reached.
class StopPage extends ConsumerStatefulWidget {
  const StopPage(this.id, this.step, {super.key, this.scanned = false});
  final String id, step;
  final bool scanned;
  @override
  ConsumerState<StopPage> createState() => _StopPageState();
}

class _StopPageState extends ConsumerState<StopPage> {
  late String _at = widget.step;
  late bool _scanned = widget.scanned;
  int _mode = 0; // 0 look, 1 failed
  final _note = TextEditingController();
  List<Rec> _files = [];
  bool _ticket = true;
  String? _bad;

  Future<void> _save(Job j, Step s, Rec answer) async {
    await ref.desk.act('job.step', {'id': j.id, 'step': s.id, 'answer': {...answer, 'scanned': _scanned}});
    if (!mounted) return;
    final now = ref.now.job(j.id);
    if (now == null || now.nextStep < 0) return swap<void>(context, RoundEnd(j.id));
    final i = now.steps.indexWhere((x) => x.id == s.id), next = now.steps.skip(i + 1).where((x) => !x.done).firstOrNull ?? now.steps[now.nextStep];
    setState(() { _at = next.id; _scanned = false; _mode = 0; _note.clear(); _files = []; _bad = null; _ticket = true; });
  }

  @override
  Widget build(BuildContext context) {
    final j = ref.watch(book.select((b) => b.job(widget.id))), i = j?.steps.indexWhere((s) => s.id == _at) ?? -1, t = context.tone;
    if (j == null || i < 0) return const Page_('Stop', body: [Empty(Ic.listChecks, 'This stop is not on the round any more')]);
    final s = j.steps[i], n = j.steps.length, code = str(s.spec['code']);
    final last = j.steps.where((x) => !x.done && x.id != s.id).isEmpty;
    if (_mode == 1) {
      return Page_('What failed?', sub: '${_spot(s)}, ${_floor(s)}', close: true, not: j.id, back: () => setState(() => _mode = 0), body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
        AddPhotos(_files, title: s.t, onChange: () => setState(() => _bad = null), label: 'Add a photo'),
        Fld('What did you see?', Inp(_note, lines: 3, place: str(s.spec['fail']).isEmpty ? 'A few words' : 'For example: ${w.low(str(s.spec['fail']))}', bad: _bad != null, onChanged: (_) => setState(() => _bad = null)), error: _bad),
        Rows([Toggle('Raise a ticket for it', _ticket, (v) => setState(() => _ticket = v), sub: 'High, with your note and photo')]),
      ], gap: 20))], bar: ActionBar([Btn.main(last ? 'Save and end the round' : 'Save, go to the next stop', () async {
        final note = _note.text.trim();
        if (note.isEmpty && _files.isEmpty) return setState(() => _bad = 'Write a few words, or add a photo.');
        final id = _ticket ? Desk.newId() : '';
        if (_ticket) await ref.desk.act('ticket.create', {'id': id, 'title': '${s.t}: ${note.isEmpty ? 'failed its check' : w.low(note.split(RegExp(r'[.\n]')).first)}', 'words': note, 'building': j.building, if (j.asset.isNotEmpty) 'asset': j.asset, 'place': str(s.spec['place']), 'priority': 'High', 'photos': _files, 'job': j.id, 'step': s.id});
        await _save(j, s, {'v': 'fail', 'note': note, 'files': _files, if (id.isNotEmpty) 'ticket': id});
      })]));
    }
    return Scaffold(body: SafeArea(bottom: false, child: Column(children: [
      const TopBars(),
      Padding(padding: const EdgeInsets.fromLTRB(8, 2, 14, 2), child: Row(children: [
        IconTap(Ic.x, 'Close, the round is kept', () => leave(context)),
        Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${_spot(s)}, ${_floor(s)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.b), Text(code, style: context.t5)]))),
        TimerPill(j),
      ])),
      Padding(padding: side, child: Row(children: [Expanded(child: Text('Stop ${i + 1} of $n', style: context.t4.on(t.muted))), SizedBox(height: 44, child: Center(child: _scanned ? const Pill('Code scanned', mood: Mood.ok) : code.isEmpty ? null : Btn.ghost('Scan it', () async {
        final r = await open<String>(context, ScanPage(title: _spot(s), by: 'The code is missing or dirty', only: (c) => c.toLowerCase() == code.toLowerCase() ? null : 'That is a different stop.'));
        if (r != null && r.isNotEmpty && mounted) setState(() => _scanned = true);
      })))])),
      Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 0, 8), child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Rail(n, i, bad: {for (final (k, y) in j.steps.indexed) if (y.answer?.bad ?? false) k}), const SizedBox(width: 16),
        Expanded(child: LayoutBuilder(builder: (context, box) => SingleChildScrollView(padding: const EdgeInsets.only(right: 20), child: ConstrainedBox(constraints: BoxConstraints(minHeight: box.maxHeight), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Stack_([
            Text(s.t, style: context.tq),
            Rows([for (final x in (str(s.spec['help']).isEmpty ? str(s.spec['pass']) : str(s.spec['help'])).split(RegExp(r'[,.]\s*')).where((x) => x.trim().isNotEmpty)) Line(w.cap(x.trim()), left: const Tile(Ic.eye))]),
            if (s.done) Note('Answered already', text: 'A new answer takes its place.'),
          ]),
          Padding(padding: const EdgeInsets.only(top: 24), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Btn('A check failed', () => setState(() => _mode = 1), icon: Ic.warning), const Gap(4), Btn.ghost('Cannot reach it', () => _skip(j, s))])),
        ]))))),
      ]))),
      ActionBar([Btn.main(last ? 'All fine, end the round' : 'All fine, next stop', () => _save(j, s, {'v': 'pass'}), icon: Ic.check)]),
    ])));
  }

  Future<void> _skip(Job j, Step s) async {
    const L = ['The room is locked', 'Something is in the way', 'People are using the room'];
    var on = 0;
    final ok = await sheet<bool>(context, 'Why can you not reach it?', (c) => StatefulBuilder(builder: (c, set) => Stack_([Rows([for (final (i, x) in L.indexed) Opt(x, on == i, () => set(() => on = i))]), Btn.main('Go to the next stop', () => leave(c, true))])), sub: '${_spot(s)}, ${_floor(s)}. ${w.cap(boss(ref.now))} sees it with your reason.');
    if (ok == true && mounted) await _save(j, s, {'na': true, 'note': L[on]});
  }
}

class RoundEnd extends ConsumerWidget {
  const RoundEnd(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = ref.watch(book.select((b) => b.job(id)));
    if (j == null) return const Page_('Round', body: []);
    final bad = j.steps.where((s) => s.answer?.bad ?? false).length, no = j.steps.where((s) => s.answer?.na ?? false).length, n = j.steps.length;
    return Moment(Ic.checkFat, '${n - no} of $n done', no == 0 ? 'Every stop is done.' : '${no == 1 ? 'The one' : 'The ones'} you could not reach ${no == 1 ? 'is' : 'are'} on the record with your reason.', body: [Kv([('Fine', '${n - bad - no}'), ('Failed', '$bad'), ('Not reached', '$no')])], actions: [
      Btn.main('Finish the round', () => swap<void>(context, FinishPage(id))), Btn.ghost('Look at the list again', () => swap<void>(context, RoundPage(id))),
    ]);
  }
}
