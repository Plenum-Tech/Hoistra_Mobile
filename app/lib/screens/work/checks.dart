import 'dart:async';

import '../../core/effects.dart';
import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../assets/asset.dart';
import '../assets/vendor.dart';
import '../chat/talk.dart';
import '../files.dart';
import '../local.dart';
import '../manager/approve.dart';
import '../me.dart';
import 'hold.dart';
import 'job.dart';

/// The eight checks before a job starts. A stop must be put right; a warning is read and the work can begin.
class ChecksPage extends ConsumerStatefulWidget {
  const ChecksPage(this.id, {super.key});
  final String id;
  @override
  ConsumerState<ChecksPage> createState() => _ChecksPageState();
}

class _ChecksPageState extends ConsumerState<ChecksPage> {
  int _n = 0;
  Timer? _t;
  bool _starting = false;
  List<Check>? _server; // the server's own answer, when it knows more than this phone

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) return setState(() => _n = 8);
      _t = Timer.periodic(const Duration(milliseconds: 130), (t) {
        if (_n >= 8) {
          t.cancel();
          if (_worst(_checks()) == null) unawaited(_start());
          return;
        }
        setState(() => _n++);
      });
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  List<Check> _checks() {
    final j = ref.now.job(widget.id);
    return _server ?? (j == null ? const [] : checksNow(j));
  }

  static Check? _worst(List<Check> L) => L.where((c) => c.stop).firstOrNull ?? L.where((c) => c.warn).firstOrNull;

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    final d = ref.desk, a = await d.act('job.start', {'id': widget.id}), r = await d.settled(a.id);
    if (!mounted || !isHere(context)) return; // left meanwhile: a no from the server then waits under “could not be saved”
    if (r.refused) {
      await d.letGo(r);
      if (!mounted) return;
      final again = recs(r.facts['checks']);
      setState(() { _starting = false; if (again.isNotEmpty) _server = [for (final x in again) Check(x)]; });
      if (again.isEmpty) {
        await swap<void>(context, Moment(Ic.users, 'This job did not start', r.said, mood: Mood.warn, actions: [Builder(builder: (c) => Btn.main('Back', () => leave(c)))]));
      }
      return;
    }
    final j = ref.now.job(widget.id);
    if (j == null) return leave(context);
    toast(context, 'Started. The timer is running.');
    // The work opens in the place of this page; a job without steps goes on where it was opened.
    final next = workPage(j);
    if (next == null) return leave(context);
    await swap<void>(context, next);
  }

  @override
  Widget build(BuildContext context) {
    final b = ref.b, j = b.job(widget.id), t = context.tone;
    if (j == null) return const Page_('Before you start', close: true, body: [Empty(Ic.magnifyingGlass, 'This job is not here any more')]);
    final L = _checks(), bad = _worst(L);
    if (_n < 8 || (bad == null && L.isNotEmpty)) {
      return Page_('Before you start', sub: j.title, close: true, body: [
        Padding(padding: side.copyWith(top: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_n < 8 ? 'Checking 8 things' : _starting ? 'Ready. Starting' : 'Everything is ready', style: context.tq), const Gap(20),
          Shaft([for (final (i, c) in L.indexed) ShaftItem(c.title, done: i < _n, now: i == _n, sub: i < _n && c.state == 'ok' ? c.text : null)], ground: t.bg),
        ])),
      ], bar: _n >= 8 && !_starting ? ActionBar([Btn.main('Start the job', _start, icon: Ic.play)]) : null);
    }
    if (bad == null) return Page_('Before you start', sub: j.title, close: true, body: const [Empty(Ic.checkCircle, 'Ready')], bar: ActionBar([Btn.main('Start the job', _start, icon: Ic.play)]));
    final ask = b.asks.where((a) => a.job == j.id && a.kind == 'allow' && a.check == bad.key).toList()..sort((x, y) => (y.at ?? w.today).compareTo(x.at ?? w.today));
    final asked = ask.firstOrNull; final (mood, icon) = (bad.stop ? Mood.risk : Mood.warn, _icon(bad.key));
    return Page_('Before you start', sub: j.title, close: true, body: [
      Padding(padding: side.copyWith(top: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Tile(icon, mood: mood, size: 56), const Gap(16),
        Text(bad.stop ? 'This job cannot start yet' : 'You can start, but read this', style: context.t4.heavy.on(bad.stop ? t.risk : t.warn)), const Gap(4),
        Semantics(header: true, child: Text(bad.head, style: context.tq)), const Gap(8), Text(bad.text, style: context.body.on(t.ink2)), const Gap(20),
        if (asked != null && asked.open) Padding(padding: const EdgeInsets.only(bottom: 16), child: Note('${w.cap(boss(b))} has been asked', icon: Ic.clock, text: 'An alert brings you back when the answer is here.')),
        if (asked != null && asked.state == 'no') Padding(padding: const EdgeInsets.only(bottom: 16), child: Note('${b.name(str(asked.m['answeredBy']))} said no', mood: Mood.risk, text: asked.answer)),
        ..._facts(context, b, j, bad),
        const Gap(12),
        Rows([Line('The other 7 checks', sub: L.where((c) => c.key != bad.key && c.state != 'ok').isEmpty ? 'All fine. See them' : 'See all of them', left: const Tile(Ic.check, mood: Mood.ok), onTap: () => open<void>(context, AllChecks(L, j.title)))]),
      ])),
    ], bar: ActionBar(_acts(context, b, j, bad, asked?.open ?? false), row: !bad.stop));
  }

  static IconData _icon(String k) => switch (k) { 'vendor' => Ic.storefront, 'person' => Ic.identificationCard, 'permit' => Ic.fileText, 'asset' => Ic.prohibit, 'parts' => Ic.box, 'warranty' => Ic.shieldCheck, 'others' => Ic.users, _ => Ic.clockCountdown };

  List<Widget> _facts(BuildContext context, Book b, Job j, Check c) => switch (c.key) {
    'permit' => [Rows([Line('Take a photo of the ${w.low(str(c.m['permit']).isEmpty ? 'permit' : str(c.m['permit']))}', left: const Tile(Ic.camera, mood: Mood.accent), onTap: () async {
      if (await addPaper(context, ref, j, 'permit', str(c.m['permit'])) && mounted) setState(() => _server = null);
    })])],
    'person' => [Rows([Line('I have a new card', sub: 'Take a photo and send it for checking', left: const Tile(Ic.camera), onTap: () => open<void>(context, NewCard(name: str(c.m['certificate']))))])],
    'asset' => [Rows([Line(j.assetName, sub: 'Not in use', left: const Tile(Ic.cube), onTap: () => open<void>(context, AssetPage(j.asset)))])],
    'warranty' || 'vendor' when str(c.m['vendor']).isNotEmpty => [Rows([Line('See the vendor', sub: 'Phone number, contract and certificates', left: const Tile(Ic.storefront, mood: Mood.accent), onTap: () => open<void>(context, VendorPage(str(c.m['vendor']))))])],
    'others' when str(c.m['person']).isNotEmpty => [Rows([Line(b.name(str(c.m['person'])), sub: b.person(str(c.m['person']))?.job ?? '', left: PersonFace(str(c.m['person'])), onTap: () => open<void>(context, TalkPage.withPeople([str(c.m['person'])])))])],
    _ => const [],
  };

  List<Widget> _acts(BuildContext context, Book b, Job j, Check c, bool asked) {
    Widget grow(Widget x) => Expanded(child: x);
    if (c.warn) {
      return switch (c.key) {
        'parts' => [grow(Btn('On hold', () => open<void>(context, HoldPage(j.id, 'part', part: str(c.m['part']))), icon: Ic.pause)), grow(Btn.main('Start anyway', _start))],
        'others' => [grow(Btn('Message', () => open<void>(context, TalkPage.withPeople([str(c.m['person'])])))), grow(Btn.main('Start anyway', _start))],
        _ => [grow(Btn.main('Start the job', _start, icon: Ic.play))],
      };
    }
    final ask = Btn(b.me.decides ? 'Allow it once, with a reason' : 'Ask ${boss(b)} to allow it', asked ? null : () => open<void>(context, b.me.decides ? AllowPage(j.id, c) : AskPage(j.id, c)), enabled: !asked);
    return switch (c.key) {
      'person' => [Btn.main('Give it to someone else', () => open<void>(context, GivePage(j.id)))],
      'hours' => [
        Btn.main('Remind me at ${c.m['from']}', () async {
          final h = str(c.m['from']).split(':').map(int.parse).toList(), now = w.clock();
          var at = DateTime(now.year, now.month, now.day, h[0], h[1]);
          if (at.isBefore(now)) at = at.add(const Duration(days: 1));
          final ok = await remindAt(at, 'You can start now', j.title, 'job:${j.id}');
          if (context.mounted) { leave(context); toast(context, ok ? 'You will be reminded ${w.near(at)} at ${w.hm(at)}' : 'Alerts are off, so there is no reminder. Switch them on in the settings.', mood: ok ? Mood.ok : Mood.warn); }
        }, icon: Ic.bell), ask,
      ],
      'asset' => [
        if (!b.me.decides) Btn.main('Not needed, tell ${boss(b)}', () async {
          await ref.desk.act('ask.create', {'id': Desk.newId(), 'job': j.id, 'kind': 'other', 'text': '${j.assetName} is out of use, so this job is not needed now.'});
          if (context.mounted) await swap<void>(context, Moment(Ic.checkFat, '${w.cap(boss(b))} will decide', 'You said the job is not needed.', mood: Mood.hold, actions: [Builder(builder: (c) => Btn.main('Back to My jobs', () => home(c)))]));
        }),
        ask,
      ],
      'vendor' when b.me.decides => [Btn.main('Choose another vendor', () => open<void>(context, GivePage(j.id))), ask],
      'permit' => [Btn('Ask ${boss(b)} for it', () => open<void>(context, AskPage(j.id, c)), icon: Ic.chatCircleText)],
      _ => [if (c.ask) ask else Btn('Write to ${boss(b)}', () => open<void>(context, TalkPage.job(j.id)), icon: Ic.chatCircleText)],
    };
  }
}

class AllChecks extends StatelessWidget {
  const AllChecks(this.checks, this.title, {super.key});
  final List<Check> checks;
  final String title;
  @override
  Widget build(BuildContext context) => Page_('The 8 checks', sub: title, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
    Rows([for (final c in checks) Line(c.title, sub: c.state == 'ok' ? c.text : c.head, left: Tile(c.state == 'ok' ? Ic.check : Ic.warning, mood: c.stop ? Mood.risk : c.warn ? Mood.warn : Mood.ok))]),
    Text('Without a signal, the checks use what is saved on this phone. They run again when the signal is back.', style: context.t4),
  ]))]);
}

/// A question to the manager when a check stops the job.
class AskPage extends ConsumerStatefulWidget {
  const AskPage(this.id, this.check, {super.key});
  final String id;
  final Check check;
  @override
  ConsumerState<AskPage> createState() => _AskPageState();
}

class _AskPageState extends ConsumerState<AskPage> {
  late final _allow = widget.check.ask;
  late final _quick = switch (widget.check.key) {
    'hours' => const ['The building is empty today', 'It cannot wait', 'I am already here'],
    'permit' => const ['I am on site now', 'The front desk does not have it'],
    'asset' => const ['It is back in use', 'It still needs this work'],
    _ => const ['It cannot wait', 'I am on site now'],
  };
  late final _c = TextEditingController(text: '${_quick.first}. ${_ask()}');
  int _on = 0;
  String? _bad;

  String _ask() => switch (widget.check.key) { 'hours' => 'Can I start now?', 'permit' => 'Can you send me the ${w.low(str(widget.check.m['permit']).isEmpty ? 'permit' : str(widget.check.m['permit']))}?', 'asset' => 'Can I do this job?', _ => 'Can I start?' };

  @override
  Widget build(BuildContext context) {
    final b = ref.b, who = boss(b), L = b.people.where((p) => p.decides && p.id != b.me.id).toList()..sort((x, y) => (x.role == 'facility_manager' ? 0 : 1).compareTo(y.role == 'facility_manager' ? 0 : 1));
    return Page_('Ask $who', sub: b.job(widget.id)?.title, close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      if (L.isNotEmpty) Rows([Line(L.first.name, sub: L.first.job, left: PersonFace(L.first.id))]),
      Picks([for (final (i, x) in _quick.indexed) Pick(x, _on == i, () => setState(() { _on = i; _c.text = '$x. ${_ask()}'; }))]),
      Fld('Message', Inp(_c, lines: 3, bad: _bad != null, place: 'Write to $who'), error: _bad),
    ], gap: 20))], bar: ActionBar([Btn.main('Send', () async {
      if (_c.text.trim().isEmpty) return setState(() => _bad = 'Write what you need.');
      final id = Desk.newId();
      await ref.desk.act('ask.create', {'id': id, 'job': widget.id, 'kind': _allow ? 'allow' : 'other', if (_allow) 'check': widget.check.key, 'text': _c.text.trim()});
      if (context.mounted) await swap<void>(context, Asked(id));
    }, icon: Ic.paperPlaneTilt)]));
  }
}

/// Waits for the answer. It changes by itself when the manager has decided.
class Asked extends ConsumerWidget {
  const Asked(this.ask, {super.key});
  final String ask;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, a = b.asks.where((x) => x.id == ask).firstOrNull, who = a == null || str(a.m['answeredBy']).isEmpty ? w.cap(boss(b)) : w.first(b.name(str(a.m['answeredBy'])));
    if (a?.state == 'yes') {
      return Moment(Ic.thumbsUp, a!.kind == 'allow' ? '$who allowed it' : '$who said yes', a.kind == 'allow' ? 'The reason stays on the job, next to the name and the time.' : 'The answer is on the job.', body: [if (a.answer.isNotEmpty) Box(child: Text(a.answer, style: context.body))], actions: [
        Btn.main(a.kind == 'allow' ? 'Start the job' : 'Open the job', () => swap<void>(context, a.kind == 'allow' ? ChecksPage(a.job) : JobPage(a.job)), icon: a.kind == 'allow' ? Ic.play : null),
      ]);
    }
    if (a?.state == 'no') return Moment(Ic.handPalm, '$who said no', a!.answer, mood: Mood.risk, actions: [Btn.main('Back to My jobs', () => home(context))]);
    return Moment(Ic.clock, '$who has been asked', b.online ? 'You can leave this page. An alert brings you back when $who answers.' : 'The question goes out when the signal is back.', art: Column(children: [Tile(Ic.paperPlaneTilt, mood: Mood.accent, size: 72), const Gap(20), const Dots(size: 8)]), actions: [Btn('Back to My jobs', () => home(context))]);
  }
}

/// A manager lets one job go on although a check stops it. The reason and the name stay on the job.
class AllowPage extends ConsumerStatefulWidget {
  const AllowPage(this.id, this.check, {super.key});
  final String id;
  final Check check;
  @override
  ConsumerState<AllowPage> createState() => _AllowPageState();
}

class _AllowPageState extends ConsumerState<AllowPage> {
  final _c = TextEditingController();
  String? _bad;
  @override
  Widget build(BuildContext context) => Page_('Allow it once', sub: ref.b.job(widget.id)?.title, close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
    Note(widget.check.head, mood: Mood.risk, icon: Ic.warning, text: 'Your name, the time and your reason stay on this job and in the audit trail.'),
    Fld('Why is it safe to go ahead?', Inp(_c, lines: 3, place: 'For example: new registration seen, number 88214', bad: _bad != null), error: _bad, hint: 'At least 10 letters. Everyone on the job can read it.'),
    Text('Only for this job. The rule stays for everything else.', style: context.t4),
  ], gap: 20))], bar: ActionBar([Btn.main('Allow this job', () async {
    if (_c.text.trim().length < 10) return setState(() => _bad = 'Write why it is safe, in at least 10 letters.');
    final id = Desk.newId(), d = ref.desk;
    await d.decide('ask.create', {'id': id, 'job': widget.id, 'kind': 'allow', 'check': widget.check.key, 'text': _c.text.trim()});
    await d.decide('ask.answer', {'id': id, 'yes': true, 'text': _c.text.trim()});
    await d.sync();
    if (context.mounted) { leave(context, true); toast(context, 'Allowed for this job'); }
  })]));
}
