import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../assets/asset.dart';
import '../assets/parts.dart';
import '../manager/approve.dart';
import '../work/job.dart';
import '../work/steps.dart';
import 'bits.dart';
import 'form.dart';

/// One planned task: its next date, who does it, the steps, and how it went before.
class PlanPage extends ConsumerWidget {
  const PlanPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.b.plan(id);
    if (p == null) return LoadedPage('Planned task', '/plans/$id', (c, r, _) => _page(c, ref, Plan(r), r));
    return Loaded('/plans/$id', (c, r, _) => _page(c, ref, p, r), early: (c) => _page(c, ref, p, null), none: (c, _) => _page(c, ref, p, null));
  }

  Widget _page(BuildContext context, WidgetRef ref, Plan p, Rec? more) {
    final b = ref.b; final (say, mood) = planSay(p); final cert = rec(p.m['cert']), ends = w.when(cert['expires']), j = p.job, live = j == null ? null : b.job(str(j['id'])), moved = rec(p.m['moved']);
    final past = recs(more?['past']), on = rec(more?['onTime']), steps = recs(more?['list']), parts = recs(more?['parts']), canDo = p.who.k == 'user' && p.who.id == b.me.id;
    return Page_('Planned task', sub: p.assetName, refresh: true, right: [if (!b.me.desk && !b.me.viewer) IconTap(Ic.dotsThree, 'More', () => _more(context, ref, p))], body: [
      Container(height: 152, color: context.tone.sunk, padding: const EdgeInsets.fromLTRB(40, 16, 40, 8), child: Drawing(drawingFor(p.assetName, p.category))),
      Padding(padding: side.copyWith(top: 16), child: Stack_([
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Wrap(spacing: 8, runSpacing: 8, children: [const Sort('PPM'), Pill(say, mood: mood)]), const Gap(10), Text(p.title, style: context.tq)]),
        if (p.paused != null) Note('Paused', mood: Mood.hold, text: [str(p.paused!['why']), if (w.when(p.paused!['until']) != null) 'Until ${w.dayFull(w.when(p.paused!['until'])!)}.' else 'No jobs appear until it is switched on again.'].where((x) => x.isNotEmpty).join('. '), extra: b.me.decides ? Btn('Switch it on again', () async { await ref.desk.decide('plan.resume', {'id': p.id}); if (context.mounted) toast(context, 'Jobs appear again'); }, small: true) : null),
        if (ends != null) Note('${str(cert['name']).isEmpty ? 'The certificate' : cert['name']} ${w.daysTo(ends) < 0 ? 'ran out' : 'ends'} on ${w.dayLong(ends)}', icon: Ic.certificate, mood: w.daysTo(ends) < 0 ? Mood.risk : p.next != null && p.next!.isAfter(ends) ? Mood.risk : w.daysTo(ends) < 45 ? Mood.warn : Mood.ok, text: w.daysTo(ends) < 0 ? 'There is no certificate in date.' : p.next == null ? null : p.next!.isAfter(ends) ? 'The visit is after that day. Move it earlier.' : 'The visit falls before that day.'),
        if (moved.isNotEmpty) Note('${moved['kind'] == 'skip' ? 'The last visit was skipped' : 'Moved'} by ${b.name(str(moved['by']))}', text: [str(moved['why']), if (w.when(moved['was']) != null) 'It was ${w.dayLong(w.when(moved['was'])!)}'].where((x) => x.isNotEmpty).join('. ')),
        Facts([('Next date', p.next == null ? 'None yet' : w.dayLong(p.next!), false), ('Repeats', everySay(p), false), ('Who does it', planWho(b, p), false), ('Its job appears', p.early == 0 ? 'On the day, for approval' : '${w.many(p.early, 'day')} before, for approval', false)]),
        Rows([
          if (j != null) Line('The job is out', sub: '${j['ref']}${live == null ? '' : live.who.k.isEmpty ? ', nobody has it yet' : ', with ${b.nameOf(live.who)}'}', left: const Tile(Ic.clipboardText, mood: Mood.ok), onTap: () => open<void>(context, JobPage(str(j['id'])))),
          Line(p.assetName, sub: '${p.tag}${b.building(p.building) == null ? '' : ', ${b.building(p.building)!.name}'}', left: const Tile(Ic.cube), onTap: p.asset.isEmpty ? null : () => open<void>(context, AssetPage(p.asset))),
          if (p.hours.isNotEmpty) Line('Hours planned', left: const Tile(Ic.clock), arrow: false, end: Text(p.hours, style: context.b)),
        ]),
      ], gap: 20)),
      if (steps.isNotEmpty) Section('Steps', Shaft([for (final s in steps) ShaftItem(str(s['t']), sub: str(rec(s['spec'])['help']).isEmpty ? stepKinds[str(s['k'])] : str(rec(s['spec'])['help']))], ground: context.tone.bg), n: steps.length),
      if (more != null && steps.isEmpty) Section('Steps', Box(child: Text('No steps yet. ${b.me.decides ? 'Add them under More, Change the plan.' : ''}', style: context.t3.on(context.tone.ink2)))),
      if (parts.isNotEmpty) Section('Parts it uses', Rows([for (final x in parts) PartLine(x)])),
      if (past.isNotEmpty) Section('Past visits', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (int_(on['of']) > 1) Padding(padding: const EdgeInsets.only(bottom: 12), child: Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${on['ok']} of ${on['of']} on time', style: context.t2), const Gap(10),
          ExcludeSemantics(child: Row(children: [for (final x in past.take(16).toList().reversed) Expanded(child: Container(height: 28, margin: const EdgeInsets.only(right: 4), decoration: BoxDecoration(color: int_(x['late']) > 0 ? context.tone.accentBtn : context.tone.text, borderRadius: BorderRadius.circular(5))))])), const Gap(6),
          Text(past.any((x) => int_(x['late']) > 0) ? 'Orange was late. The newest is on the right.' : 'Never late.', style: context.t5),
        ]))),
        Rows([for (final x in past.take(8)) Line(w.when(x['at']) == null ? str(x['ref']) : w.dayLong(w.when(x['at'])!), sub: [int_(x['late']) > 0 ? '${w.many(int_(x['late']), 'day')} late' : 'On time', str(x['who']), str(x['note'])].where((s) => s.isNotEmpty).join('. '), left: Tile(int_(x['late']) > 0 ? Ic.clock : Ic.check, mood: int_(x['late']) > 0 ? Mood.warn : Mood.ok), onTap: str(x['job']).isEmpty ? null : () => open<void>(context, RecordPage(str(x['job']))))]),
      ])),
    ], bar: p.paused != null ? null : ActionBar([
      if (live != null && (canDo || b.mine(live))) Btn.main(live.started == null ? 'Open the job' : 'Continue', () => open<void>(context, JobPage(live.id)))
      else if (b.me.decides && j == null) Btn.main('Do it now', () => doNow(context, ref, p), icon: Ic.play)
      else if (b.me.decides) Btn('New date', () => open<void>(context, MovePlan(p.id)), icon: Ic.calendarPlus)
      else if (!b.me.viewer && !b.me.desk) Btn('Suggest a change', () => open<void>(context, PlanForm(plan: p)), icon: Ic.pencilSimple),
    ].whereType<Widget>().toList()));
  }

  Future<void> _more(BuildContext context, WidgetRef ref, Plan p) async {
    final b = ref.now;
    void then(BuildContext c, void Function() go) { leave(c); go(); }
    await sheet<void>(context, p.title, (c) => Rows(b.me.decides ? [
      if (p.job == null && p.paused == null) Line('Do it now', sub: 'Raises the job today', left: const Tile(Ic.play), onTap: () => then(c, () => doNow(context, ref, p))),
      Line('Move the date', sub: 'New date and a reason', left: const Tile(Ic.calendarPlus), onTap: () => then(c, () => open<void>(context, MovePlan(p.id)))),
      p.renews ? const Line('Skip this one', sub: 'Not possible: it renews a certificate', left: Tile(Ic.lockKey)) : Line('Skip this one', sub: 'Counts as missed', left: const Tile(Ic.skipForward), onTap: () => then(c, () => _skip(context, ref, p))),
      p.paused == null ? Line('Pause', sub: 'While the asset is out of use', left: const Tile(Ic.pause), onTap: () => then(c, () => _pause(context, ref, p))) : Line('Switch it on again', left: const Tile(Ic.play), onTap: () => then(c, () => ref.desk.decide('plan.resume', {'id': p.id}))),
      Line('Change the plan', sub: 'Repeat, person or steps', left: const Tile(Ic.pencilSimple), onTap: () => then(c, () => open<void>(context, PlanForm(plan: p)))),
    ] : [Line('Suggest a change', sub: '${w.cap(boss(b))} decides', left: const Tile(Ic.pencilSimple), onTap: () => then(c, () => open<void>(context, PlanForm(plan: p))))]));
  }

  Future<void> _skip(BuildContext context, WidgetRef ref, Plan p) async {
    const L = ['The asset is being replaced', 'Done under another job', 'The building is closed'];
    final why = TextEditingController();
    final ok = await sheet<bool>(context, 'Skip this visit?', (c) => Stack_([
      Picks([for (final x in L) Pick(x, false, () => why.text = x)]), Fld('Why?', Inp(why, place: 'A few words')),
      Btn.main('Skip this visit', () async { if (why.text.trim().isEmpty) return toast(c, 'Say why it is skipped.', mood: Mood.warn); await ref.desk.decide('plan.skip', {'id': p.id, 'why': why.text.trim()}); if (c.mounted) leave(c, true); }),
    ]), sub: 'It counts as missed, and the on-time figure goes down.');
    if (ok == true && context.mounted) toast(context, 'Skipped. The next date is set.');
  }

  Future<void> _pause(BuildContext context, WidgetRef ref, Plan p) async {
    final why = TextEditingController();
    final ok = await sheet<bool>(context, 'Pause this planned task?', (c) => Stack_([
      if (p.renews) const Note('This work renews a certificate', mood: Mood.warn, icon: Ic.certificate, text: 'The certificate still runs out on its own date.'),
      Fld('Why?', Inp(why, place: 'For example: the machine is out of use')),
      Btn.main('Pause', () async { await ref.desk.decide('plan.pause', {'id': p.id, 'why': why.text.trim()}); if (c.mounted) leave(c, true); }, icon: Ic.pause),
    ]), sub: 'No jobs appear while it is paused.');
    if (ok == true && context.mounted) toast(context, 'Paused');
  }
}

Future<void> doNow(BuildContext context, WidgetRef ref, Plan p) async {
  final r = await ref.desk.decide('plan.now', {'id': p.id, 'why': ''}), id = str(r['job']);
  await ref.desk.sync();
  if (!context.mounted) return;
  final j = ref.now.job(id), nobody = j != null && j.status == 'await';
  await open<void>(context, Moment(Ic.play, nobody ? 'The job needs somebody' : 'The job is raised', nobody ? 'The plan names nobody who can take it now. Choose who does it.' : '${j == null ? planWho(ref.now, p) : ref.now.nameOf(j.who)} can see it now. The next date still counts from the plan, so the year does not shift.', mood: nobody ? Mood.warn : Mood.ok, actions: [
    Builder(builder: (c) => nobody ? Btn.main('Choose who does it', () => swap<void>(c, ApprovePage(id))) : Btn.main('Open the job', () => swap<void>(c, JobPage(id)))), Builder(builder: (c) => Btn.ghost('Close', () => leave(c))),
  ]));
}

class MovePlan extends ConsumerStatefulWidget {
  const MovePlan(this.id, {super.key});
  final String id;
  @override
  ConsumerState<MovePlan> createState() => _MovePlanState();
}

class _MovePlanState extends ConsumerState<MovePlan> {
  DateTime? _to;
  final _why = TextEditingController();
  String? _bad, _late;
  @override
  Widget build(BuildContext context) {
    final p = ref.b.plan(widget.id);
    if (p == null) return const Page_('New date', body: []);
    final was = p.next ?? w.today, from = was.isBefore(w.today) ? w.today : was, ends = p.renews ? w.when(rec(p.m['cert'])['expires']) : null, days = [for (final n in [1, 7, 14]) from.add(Duration(days: n))].where((d) => ends == null || !d.isAfter(ends)).toList();
    final over = _to != null && ends != null && _to!.isAfter(ends);
    return Page_('New date', sub: p.title, close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Fld('When?', Picks([for (final d in days) Pick(w.dayShort(d), _to == d, () => setState(() { _to = d; _late = null; })), Pick(_to != null && !days.contains(_to) ? w.dayShort(_to!) : 'Pick a date', _to != null && !days.contains(_to), () async { final d = await pickDay(context, at: _to ?? from); if (d != null && mounted) setState(() { _to = d; _late = null; }); })]), hint: 'Now planned for ${w.dayFull(was)}.'),
      if (ends != null && !over && _late == null) Text('The certificate ends on ${w.dayLong(ends)}. That is the last day you can choose.', style: context.t4),
      if (over || _late != null) Note('${_to == null ? 'That day' : w.dayLong(_to!)} is too late', mood: Mood.risk, icon: Ic.handPalm, text: _late ?? 'The certificate runs out on ${w.dayLong(ends!)}. After that it may not be used.'),
      Fld('Why?', Stack_([Picks([for (final x in const ['Waiting for a part', 'The space is in use', 'Nobody is free', 'The vendor cannot come']) Pick(x, _why.text == x, () => setState(() { _why.text = x; _bad = null; }))]), Inp(_why, place: 'Or in your own words', bad: _bad != null, onChanged: (_) => setState(() => _bad = null))], gap: 10), error: _bad),
    ], gap: 20))], bar: ActionBar([Btn.main(_to == null ? 'Choose a date' : 'Move it to ${w.dayShort(_to!)}', _to == null || over ? null : () async {
      if (_why.text.trim().isEmpty) return setState(() => _bad = 'Say why it moves.');
      try {
        await ref.desk.decide('plan.move', {'id': p.id, 'to': w.iso(_to!), 'why': _why.text.trim()});
      } on Refusal catch (e) {
        if (e.body['code'] == 'cert') return setState(() => _late = e.say);
        rethrow;
      }
      if (context.mounted) { leave(context); toast(context, 'Moved to ${w.dayFull(_to!)}'); }
    }, enabled: _to != null && !over)]));
  }
}
