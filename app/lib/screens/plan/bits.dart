import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../work/bits.dart';
import 'plan.dart';

const everyWords = {'Weekly': 'Every week', 'Fortnightly': 'Every 2 weeks', 'Monthly': 'Every month', 'Two-monthly': 'Every 2 months', 'Quarterly': 'Every 3 months', 'Four-monthly': 'Every 4 months', '6-monthly': 'Every 6 months', 'Annual': 'Every year', 'Two-yearly': 'Every 2 years', 'Five-yearly': 'Every 5 years'};

String everySay(Plan p) {
  final u = p.m['use'] is Map ? rec(p.m['use']) : null, e = everyWords[p.every] ?? p.every;
  return u == null ? e : 'Every ${w.num_(u['every'])} ${str(u['unit'])}, or ${w.low(e)}';
}

(String, Mood) planSay(Plan p) {
  if (p.paused != null) return ('Paused', Mood.hold);
  final d = p.next;
  if (d == null) return ('No date yet', Mood.plain);
  final n = w.daysTo(d);
  return (n < 0 ? '${w.many(-n, 'day')} late' : n == 0 ? 'Today' : n == 1 ? 'Tomorrow' : n < 60 ? 'In $n days' : w.dayShort(d), n < 0 ? Mood.risk : n == 0 ? Mood.accent : Mood.plain);
}

String planWho(Book b, Plan p) => p.who.k.isEmpty ? 'Nobody yet' : b.nameOf(p.who);

class PlanRow extends ConsumerWidget {
  const PlanRow(this.p, {super.key, this.sub});
  final Plan p;
  final String? sub;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b; final (say, mood) = planSay(p); final ends = w.when(rec(p.m['cert'])['expires']);
    return Tap(onTap: () => open<void>(context, PlanPage(p.id)), child: Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Thumb(drawingFor(p.assetName, p.category)), const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(p.title, style: context.b), const Gap(2), Text(sub ?? '${b.building(p.building)?.name ?? ''}, ${planWho(b, p)}', style: context.t4), const Gap(8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          const Sort('PPM'), Pill(say, mood: mood, dot: mood == Mood.risk),
          if (p.job != null) const Pill('Job is out', mood: Mood.ok, dot: false),
          if (ends != null && w.daysTo(ends) < 30) Pill(w.daysTo(ends) < 0 ? 'Certificate ran out' : 'Certificate ends ${w.dayShort(ends)}', mood: w.daysTo(ends) < 0 ? Mood.risk : Mood.warn, dot: false),
        ]),
      ])),
    ])));
  }
}

class PlanRows extends StatelessWidget {
  const PlanRows(this.plans, {super.key, this.sub});
  final List<Plan> plans;
  final String? Function(Plan)? sub;
  @override
  Widget build(BuildContext context) => Long(plans, (L) => Rows([for (final p in L) PlanRow(p, key: ValueKey(p.id), sub: sub?.call(p))]));
}

/// One month: planned work, jobs, and certificates that run out. Tap a day to see it.
class Month extends ConsumerStatefulWidget {
  const Month({super.key, this.mine = false});
  final bool mine;
  @override
  ConsumerState<Month> createState() => _MonthState();
}

class _MonthState extends ConsumerState<Month> {
  late DateTime _m = DateTime(w.today.year, w.today.month), _d = w.today;
  @override
  Widget build(BuildContext context) {
    final b = ref.b, t = context.tone, me = b.me.id;
    bool same(DateTime? x, DateTime d) => x != null && w.dayOf(x) == d;
    final plans = [for (final p in b.plans) if (p.paused == null && p.job == null && (!widget.mine || p.who.k == 'user' && p.who.id == me || p.who.k == 'team' && (b.team(p.who.id)?.people.contains(me) ?? false))) p];
    final jobs = [for (final j in b.jobs) if (j.status != 'rejected' && j.due != null && (!widget.mine || b.mine(j) || b.myTeam(j))) j];
    final ends = <(String, DateTime, String)>{for (final p in b.plans) if (w.when(rec(p.m['cert'])['expires']) case final DateTime e) (str(rec(p.m['cert'])['name']), w.dayOf(e), p.assetName)}, cards = [for (final c in b.cards) if (c.user == me && c.expires != null) c];
    final first = _m.subtract(Duration(days: _m.weekday - 1)), weeks = ((DateTime(_m.year, _m.month + 1, 0).day + _m.weekday - 1) / 7).ceil();
    final P = plans.where((p) => same(p.next, _d)).toList(), J = jobs.where((j) => same(j.due, _d)).toList()..sort(byNeed), E = ends.where((e) => e.$2 == _d).toList(), K = cards.where((c) => same(c.expires, _d)).toList();
    Widget dot(Color c) => Container(width: 5, height: 5, margin: const EdgeInsets.symmetric(horizontal: 1), decoration: BoxDecoration(color: c, shape: BoxShape.circle));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: side, child: Box(pad: const EdgeInsets.fromLTRB(8, 6, 8, 12), child: Column(children: [
        Row(children: [IconTap(Ic.caretLeft, 'The month before', () => setState(() => _m = DateTime(_m.year, _m.month - 1))), Expanded(child: Text('${w.month(_m.month)} ${_m.year}', textAlign: TextAlign.center, style: context.b)), IconTap(Ic.caretRight, 'The next month', () => setState(() => _m = DateTime(_m.year, _m.month + 1)))]),
        Row(children: [for (final x in const ['M', 'T', 'W', 'T', 'F', 'S', 'S']) Expanded(child: Center(child: Text(x, style: context.t5)))]), const Gap(4),
        for (var i = 0; i < weeks; i++) Row(children: [for (var k = 0; k < 7; k++) () {
          final d = DateTime(first.year, first.month, first.day + i * 7 + k), out = d.month != _m.month, on = d == _d, now = d == w.today;
          final np = plans.where((p) => same(p.next, d)).length, nj = jobs.where((j) => same(j.due, d)).length, ne = ends.where((e) => e.$2 == d).length + cards.where((c) => same(c.expires, d)).length;
          return Expanded(child: out ? const SizedBox(height: 48) : Tap(
            onTap: () => setState(() => _d = d), radius: 12, selected: on, label: '${w.dayFull(d)}${np + nj + ne == 0 ? '' : ', ${np + nj + ne} things'}',
            child: Container(height: 48, decoration: BoxDecoration(color: on ? t.inkBtn : null, borderRadius: BorderRadius.circular(12), border: now && !on ? Border.all(color: t.accentBtn, width: 1.5) : null), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('${d.day}', style: context.t3.nums.on(on ? t.onInk : t.text)), const Gap(3), SizedBox(height: 5, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [if (np > 0) dot(on ? t.onInk : t.text), if (nj > 0) dot(t.accentBtn), if (ne > 0) dot(on ? t.onInk.withValues(alpha: .6) : t.hold)])),
            ])),
          ));
        }()]),
        const Gap(8), Wrap(spacing: 14, runSpacing: 4, alignment: WrapAlignment.center, children: [for (final (c, s) in [(t.text, 'Planned'), (t.accentBtn, 'Job'), (t.hold, 'Runs out')]) Row(mainAxisSize: MainAxisSize.min, children: [dot(c), const SizedBox(width: 4), Text(s, style: context.t5)])]),
      ]))),
      Section(_d == w.today ? 'Today' : w.dayFull(_d), P.isEmpty && J.isEmpty && E.isEmpty && K.isEmpty ? Box(child: Text(_d.isBefore(w.today) ? 'Nothing was planned.' : 'Nothing on this day.', style: context.t3.on(t.ink2))) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (P.isNotEmpty) PlanRows(P), if (P.isNotEmpty && J.isNotEmpty) const Gap(12), if (J.isNotEmpty) JobRows(J, tag: (j) => StatusPill(j.status)),
        if (E.isNotEmpty || K.isNotEmpty) Padding(padding: EdgeInsets.only(top: P.isEmpty && J.isEmpty ? 0 : 12), child: Rows([for (final e in E) Line('${e.$1.isEmpty ? 'A certificate' : e.$1} runs out', sub: e.$3, left: const Tile(Ic.certificate, mood: Mood.hold)), for (final c in K) Line('Your ${w.low(c.name)} runs out', left: const Tile(Ic.identificationCard, mood: Mood.hold))])),
      ])),
    ]);
  }
}
