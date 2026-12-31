import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../manager/ask.dart';
import '../work/list.dart';
import 'bits.dart';
import 'form.dart';
import 'plan.dart';

/// What is planned before anything breaks: as a list, or as a month.
class PlanHome extends ConsumerStatefulWidget {
  const PlanHome(this.top, {super.key, this.month = false});
  final Widget top;
  final bool month;
  @override
  ConsumerState<PlanHome> createState() => _PlanHomeState();
}

class _PlanHomeState extends ConsumerState<PlanHome> {
  String _in = '';
  bool _all = false;
  @override
  Widget build(BuildContext context) {
    final b = ref.b, me = b.me, mgr = me.decides || me.desk || me.viewer;
    bool mine(Plan p) => p.who.k == 'user' && p.who.id == me.id || p.who.k == 'team' && (b.team(p.who.id)?.people.contains(me.id) ?? false);
    final all = b.plans.where((p) => (_in.isEmpty || p.building == _in) && (mgr || _all || mine(p))).toList()..sort((x, y) => (x.next ?? DateTime(2100)).compareTo(y.next ?? DateTime(2100)));
    final on = all.where((p) => p.paused == null && p.job == null).toList(), out = all.where((p) => p.paused == null && p.job != null).toList(), late = on.where((p) => p.next != null && w.daysTo(p.next!) < 0).toList(), soon = on.where((p) => p.next != null && w.daysTo(p.next!) >= 0 && w.daysTo(p.next!) <= 14).toList(), then = on.where((p) => p.next == null || w.daysTo(p.next!) > 14).toList(), stop = all.where((p) => p.paused != null).toList();
    final Q = me.decides ? const <Ask>[] : b.asks.where((a) => a.open && a.kind == 'plan').toList(), anyMine = b.plans.any(mine);
    return Root('Maintenance', over: w.dayFull(w.today), top: widget.top, right: [IconTap(Ic.magnifyingGlass, 'Search', () => open<void>(context, const SearchPage()))],
      fab: me.decides || !me.desk && !me.viewer ? Fab(me.decides ? 'Planned task' : 'Suggest', Ic.plus, () => open<void>(context, const PlanForm()), say: me.decides ? 'Add a planned task' : 'Suggest a planned task') : null, body: [
      if (widget.month) Padding(padding: const EdgeInsets.only(top: 8), child: Month(mine: !mgr && !_all)) else ...[
        if (b.buildings.length > 1) Padding(padding: const EdgeInsets.only(top: 4), child: Picks([Pick('All buildings', _in.isEmpty, () => setState(() => _in = '')), for (final x in b.buildings) Pick(x.name, _in == x.id, () => setState(() => _in = x.id))], run: true)),
        if (Q.isNotEmpty) Section('Your suggestions', Rows([for (final q in Q) Line(str(q.data['title']).isEmpty ? q.text : str(q.data['title']), sub: 'Waiting for an answer', left: const Tile(Ic.repeat, mood: Mood.warn), onTap: () => open<void>(context, AskAnswer(q.id)))])),
        if (all.isEmpty) Empty(Ic.calendarCheck, mgr || anyMine ? 'Nothing planned here' : 'Nothing planned for you', text: me.decides ? 'Add a planned task, and its jobs appear by themselves.' : 'Planned work for you shows here two weeks before its day.', action: me.decides ? Btn.main('Add a planned task', () => open<void>(context, const PlanForm()), icon: Ic.plus, small: true) : null),
        if (late.isNotEmpty) Section('Late', PlanRows(late), n: late.length),
        if (soon.isNotEmpty) Section('Next 14 days', PlanRows(soon), n: soon.length),
        if (then.isNotEmpty) Section('Later', Long(then, (L) => Rows([for (final p in L) Line(p.title, sub: '${p.next == null ? 'No date yet' : w.dayLong(p.next!)}, ${planWho(b, p)}', left: Tile(p.renews ? Ic.certificate : Ic.repeat), onTap: () => open<void>(context, PlanPage(p.id)))])), n: then.length),
        if (out.isNotEmpty) Section('Already a job', Long(out, (L) => Rows([for (final p in L) Line(p.title, sub: '${p.next == null ? '' : '${w.dayLong(p.next!)}, '}${planWho(b, p)}', left: const Tile(Ic.clipboardText), onTap: () => open<void>(context, PlanPage(p.id)))])), n: out.length),
        if (stop.isNotEmpty) Section('Paused', Rows([for (final p in stop) Line(p.title, sub: str(p.paused!['why']), left: const Tile(Ic.pause, mood: Mood.hold), onTap: () => open<void>(context, PlanPage(p.id)))]), n: stop.length),
        if (!mgr && b.plans.any((p) => !mine(p))) Padding(padding: side.copyWith(top: 20), child: Btn(_all ? 'Only mine and my team’s' : 'See everything planned', () => setState(() => _all = !_all))),
      ],
    ]);
  }
}
