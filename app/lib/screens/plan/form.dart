import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../assets/pick.dart';
import '../work/job.dart';
import '../work/steps.dart';
import 'bits.dart';

/// Adding or changing a planned task. A manager saves it; everybody else sends it as a suggestion.
class PlanForm extends ConsumerStatefulWidget {
  const PlanForm({super.key, this.plan, this.asset = ''});
  final Plan? plan;
  final String asset;
  @override
  ConsumerState<PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends ConsumerState<PlanForm> {
  late final Plan? _p = widget.plan;
  late final _title = TextEditingController(text: _p?.title ?? ''), _why = TextEditingController();
  late String _asset = _p?.asset ?? widget.asset, _every = _p?.every ?? 'Quarterly';
  late DateTime? _first = _p?.next;
  late Rec? _who = _p == null || _p.who.k.isEmpty ? null : {'k': _p.who.k, 'id': _p.who.id, 'name': ''};
  late int _early = _p?.m['early'] == null ? 14 : _p!.early;
  List<Rec>? _steps;
  Map<String, String> _bad = {};

  @override
  Widget build(BuildContext context) {
    final b = ref.b, a = b.asset(_asset), mgr = b.me.decides, who = boss(b);
    return Page_(_p == null ? (mgr ? 'Add a planned task' : 'Suggest a planned task') : (mgr ? 'Change the plan' : 'Suggest a change'), close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      if (!mgr) Note('${w.cap(who)} decides', text: 'Fill in what you know. It becomes a planned task when $who agrees.'),
      Fld('What is the job?', Inp(_title, place: 'For example: clean the filters', bad: _bad['title'] != null, onChanged: (_) => setState(() => _bad = {})), error: _bad['title']),
      Fld('On which asset?', Rows([Line(a?.name ?? 'Choose the asset', sub: a == null ? null : '${a.tag}${a.place.isEmpty ? '' : ', ${a.place}'}', left: a == null ? const Tile(Ic.cube) : Thumb(drawingFor(a.name, a.category), size: 44), onTap: () async { final x = await open<String>(context, PickAsset(at: _asset)); if (x != null && mounted) setState(() { _asset = x; _bad = {}; }); })]), error: _bad['asset']),
      Fld('How often?', Picks([for (final e in everyWords.entries) Pick(e.value, _every == e.key, () => setState(() => _every = e.key))])),
      Fld(_p == null ? 'First date' : 'Next date', PickField(_first == null ? 'Choose the day' : w.dayFull(_first!), () async { final d = await pickDay(context, at: _first); if (d != null && mounted) setState(() { _first = d; _bad = {}; }); }, icon: Ic.calendarDots, empty: _first == null, bad: _bad['first'] != null), error: _bad['first']),
      Fld('Who does it?', Rows([Line(_who == null ? 'Choose somebody' : str(_who!['name']).isEmpty ? b.nameOf(Who(_who!)).isEmpty ? _p?.who.name ?? '' : b.nameOf(_who!['k'] == 'vendor' && _p != null ? _p.who : Who(_who!)) : str(_who!['name']), sub: _who == null ? 'Without a name, each job waits for a manager' : null, left: Tile(switch (_who?['k']) { 'team' => Ic.usersThree, 'vendor' => Ic.storefront, _ => Ic.user }), onTap: () async { final x = await open<Rec>(context, PickWho(at: _who)); if (x != null && mounted) setState(() => _who = x); })])),
      Fld('Steps', Rows([Line(_steps != null ? w.many(_steps!.length, 'step') : (_p?.steps ?? 0) > 0 ? '${w.many(_p!.steps, 'step')}, as they are' : 'Take a saved list', sub: _steps != null || (_p?.steps ?? 0) > 0 ? 'Tap to take another list' : 'Written on the web, under Maintenance', left: const Tile(Ic.listChecks), onTap: () async { final x = await open<List<Rec>>(context, const PickSteps()); if (x != null && mounted) setState(() => _steps = x); })])),
      Fld('When does its job appear?', Picks([for (final n in const [0, 3, 7, 14, 30]) Pick(n == 0 ? 'On the day' : '$n days before', _early == n, () => setState(() => _early = n))])),
      if (!mgr) Fld('Why is it needed?', Inp(_why, lines: 2, place: 'For example: the filters were black twice this year')),
    ], gap: 20))], bar: ActionBar([Btn.main(mgr ? 'Save' : 'Send to $who', () async {
      final bad = {if (_title.text.trim().isEmpty) 'title': 'Say what the job is.', if (_asset.isEmpty) 'asset': 'Choose the asset.', if (_first == null) 'first': 'Choose the first date.'};
      if (bad.isNotEmpty) return setState(() => _bad = bad);
      final data = {if (_p != null) 'id': _p.id, 'title': _title.text.trim(), 'asset': _asset, 'every': _every, 'first': w.iso(_first!), if (_who != null) 'who': {'k': _who!['k'], 'id': _who!['id']}, 'early': _early, 'steps': ?_steps, if (!mgr) 'why': _why.text.trim(), if (!mgr) 'ask': Desk.newId()};
      if (mgr) { await ref.desk.decide('plan.save', data); } else { await ref.desk.act('plan.save', data); }
      if (context.mounted) { leave(context); toast(context, mgr ? _p == null ? 'Added. Its jobs appear by themselves.' : 'Saved' : '${w.cap(who)} has your suggestion'); }
    }, icon: mgr ? null : Ic.paperPlaneTilt)]));
  }
}

/// A person, a team or a vendor for planned work.
class PickWho extends ConsumerWidget {
  const PickWho({super.key, this.at});
  final Rec? at;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b;
    void done(String k, String id, String name) => leave(context, {'k': k, 'id': id, 'name': name});
    return Page_('Who does it?', close: true, body: [
      if (b.teams.isNotEmpty) Section('Teams', Rows([for (final x in b.teams) Opt(x.name, at?['id'] == x.id, () => done('team', x.id, x.name), sub: 'The first who takes it has it', left: const Tile(Ic.usersThree))])),
      Section('People', Rows([for (final p in b.people.where((p) => p.role == 'technician' || p.role == 'facility_manager')) Opt(p.name, at?['id'] == p.id, () => done('user', p.id, p.name), sub: p.job, left: PersonFace(p.id))])),
      if (b.me.decides) Section('Vendors', Loaded('/vendors', (c, r, _) => Rows([for (final v in recs(r['vendors'])) Opt(str(v['name']), at?['id'] == v['id'], () => v['blocked'] == '' || v['blocked'] == null ? done('vendor', str(v['id']), str(v['name'])) : toast(c, '${v['name']} is blocked: ${w.low(str(v['blocked']))}', mood: Mood.warn), sub: [str(v['trade']), if (str(v['blocked']).isNotEmpty) 'Blocked'].where((x) => x.isNotEmpty).join(', '), left: const Tile(Ic.storefront))]), wait: const BoneRows(3))),
    ]);
  }
}
