import 'dart:async';

import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../assets/asset.dart';
import '../assets/scan.dart';
import '../me.dart';
import '../plan/bits.dart';
import '../tickets/new.dart';
import 'bits.dart';
import 'job.dart';

class Filter {
  Filter([Map<String, Set<String>>? on]) : on = on ?? {};
  final Map<String, Set<String>> on;
  bool get any => on.values.any((s) => s.isNotEmpty);
  bool hit(Book b, Job j) => [('p', j.priority), ('b', j.building), ('k', j.kind), ('s', j.status)].every((x) => (on[x.$1] ?? const {}).isEmpty || on[x.$1]!.contains(x.$2));
}

/// Mine today: what is due or late, what I am on, and what has no date.
List<Job> todays(Book b) => b.jobs.where((j) => b.mine(j) && (j.status == 'progress' || j.status == 'approved') && (j.status == 'progress' || j.due == null || w.daysTo(j.due!) <= 0)).toList()..sort(byNeed);

bool _doneOn(Book b, Job j, DateTime d) => (j.status == 'done' || j.status == 'check') && (b.mine(j) || j.finish?['by'] == b.me.id) && (w.when(j.finish?['at']) ?? j.done) != null && w.dayOf(w.when(j.finish?['at']) ?? j.done!) == d;

class MyJobs extends ConsumerStatefulWidget {
  const MyJobs(this.top, {super.key});
  final Widget top;
  @override
  ConsumerState<MyJobs> createState() => _MyJobsState();
}

class _MyJobsState extends ConsumerState<MyJobs> {
  DateTime _day = w.today;
  int _view = 0;
  Filter _f = Filter();

  @override
  Widget build(BuildContext context) {
    final b = ref.b, me = b.me.id, today = _day == w.today;
    List<Mood> dots(DateTime d) => [
      for (final j in b.jobs) if (b.mine(j) && j.active && j.due != null && w.dayOf(j.due!) == d) j.late ? Mood.risk : j.status == 'hold' ? Mood.hold : Mood.plain,
      for (final j in b.jobs) if (_doneOn(b, j, d)) Mood.ok,
      for (final p in b.plans) if (p.who.k == 'user' && p.who.id == me && p.job == null && p.paused == null && p.next != null && w.dayOf(p.next!) == d) Mood.accent,
    ];
    final shift = b.of('handovers').values.where((h) => h['to'] == me && str(h['seen']).isEmpty).firstOrNull;
    return Root(
      'Maintenance', over: w.dayFull(_day),
      right: [IconTap(Ic.magnifyingGlass, 'Search', () => open<void>(context, const SearchPage()))],
      top: Column(mainAxisSize: MainAxisSize.min, children: [widget.top, if (!_f.any) Week(_day, (d) => setState(() => _day = d), dots: dots)]),
      fab: Fab('Ticket', Ic.plus, () => open<void>(context, const NewTicket()), say: 'Raise a ticket'),
      body: [
        if (shift != null && !_f.any) Padding(padding: side.copyWith(bottom: 8), child: Rows([Line('${b.name(str(shift['from']))} handed the shift over to you', sub: 'Read it before you start', left: PersonFace(str(shift['from'])), onTap: () => open<void>(context, HandoverPage(shift)))])),
        if (_f.any) ..._filtered(b) else if (today) ..._today(b) else ..._other(b),
      ],
    );
  }

  Widget _tools() => Padding(padding: side.copyWith(top: 6), child: Picks([
    Pick('By time', _view == 0, () => setState(() => _view = 0)), Pick('By place', _view == 1, () => setState(() => _view = 1)), Pick('Filter', false, _filter, icon: Ic.funnelSimple),
  ]));

  Future<void> _filter() async {
    final b = ref.now, on = {for (final e in _f.on.entries) e.key: {...e.value}};
    final r = await sheet<Filter>(context, 'Show only some jobs', (c) => StatefulBuilder(builder: (c, set) {
      Widget part(String k, String label, List<(String, String)> L) => Fld(label, Picks([for (final (v, l) in L) Pick(l, on[k]?.contains(v) ?? false, () => set(() { final s = on[k] ??= {}; if (!s.remove(v)) s.add(v); }))]));
      return Stack_([
        part('p', 'Priority', [for (final p in rank.keys) (p, p)]),
        if (b.buildings.length > 1) part('b', 'Building', [for (final x in b.buildings) (x.id, x.name)]),
        part('k', 'Type', const [('PPM', 'PPM'), ('Adhoc', 'Adhoc')]),
        part('s', 'Status', const [('approved', 'Approved'), ('progress', 'In progress'), ('hold', 'On hold'), ('check', 'To check')]),
      ], gap: 20);
    }), sub: 'Pick as many as you like.', actions: (c) => [Btn.main('Show jobs', () => leave(c, Filter(on))), Btn.ghost('Clear', () => leave(c, Filter()))]);
    if (r != null) setState(() => _f = r);
  }

  List<Widget> _filtered(Book b) {
    final L = b.jobs.where((j) => b.mine(j) && !j.over && _f.hit(b, j)).toList()..sort(byNeed);
    String word(String k, String v) => k == 'b' ? b.building(v)?.name ?? v : k == 's' ? statusWords[v] ?? v : v;
    return [
      Padding(padding: side, child: Picks([for (final e in _f.on.entries) for (final v in e.value) Pick(word(e.key, v), true, _filter), Pick('Clear all', false, () => setState(() => _f = Filter()), icon: Ic.x)])),
      if (L.isEmpty) Empty(Ic.funnelSimple, 'No job of yours matches', text: 'Take one choice off and look again.', action: Btn('Change the filter', _filter, small: true)) else Section('What matches', JobRows(L), n: L.length),
    ];
  }

  List<Widget> _today(Book b) {
    final L = todays(b), hold = b.jobs.where((j) => b.mine(j) && j.status == 'hold').toList()..sort(byNeed), done = b.jobs.where((j) => _doneOn(b, j, w.today)).toList();
    final helps = b.jobs.where((j) => !b.mine(j) && j.help.contains(b.me.id) && j.active).toList()..sort(byNeed);
    final team = b.jobs.where((j) => b.myTeam(j) && j.status == 'approved').toList()..sort(byNeed);
    final n = L.length + done.length;
    final next = b.jobs.where((j) => b.mine(j) && j.active && j.due != null && w.daysTo(j.due!) > 0).toList()..sort(byNeed);
    return [
      if (done.isNotEmpty) Padding(padding: side.copyWith(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text('${done.length} of $n done today', style: context.t4), const Gap(8), Bar(done.length / n)])),
      _tools(),
      if (L.isEmpty)
        Padding(padding: side.copyWith(top: 12), child: Note(done.isEmpty ? 'Nothing for you today' : 'All done for today', mood: Mood.ok, text: next.isEmpty ? 'New jobs show up here by themselves.' : '${w.cap(w.near(next.first.due!))} starts with ${next.first.title}${b.building(next.first.building) == null ? '' : ' at ${b.building(next.first.building)!.name}'}.', extra: next.isEmpty ? null : Align(alignment: Alignment.centerLeft, child: Transform.translate(offset: const Offset(-14, 0), child: Btn.ghost('See that day', () => setState(() => _day = w.dayOf(next.first.due!)))))))
      else if (_view == 0) ...[
        Section(L.first.running ? 'You are on this now' : L.first.status == 'progress' ? 'You started this' : 'Next', NextCard(L.first)),
        if (L.length > 1) Section('Then', JobRows(L.skip(1).toList()), n: L.length - 1),
      ] else ..._places(b, L),
      if (helps.isNotEmpty) Section('Your help is asked for', JobRows(helps)),
      if (team.isNotEmpty) Section('Free for your team', JobRows(team.take(3).toList(), tag: (j) => Pill(j.dueSay, mood: j.late ? Mood.risk : Mood.plain, dot: false)), n: team.length),
      if (hold.isNotEmpty) Section('On hold', JobRows(hold), n: hold.length > 1 ? hold.length : null),
      if (done.isNotEmpty) Section('Done today', Rows([for (final j in done) Line(j.title, sub: j.status == 'check' ? 'Waits for a check' : 'Completed', left: const Tile(Ic.check, mood: Mood.ok), onTap: () => open<void>(context, JobPage(j.id)))]), n: done.length),
      Padding(padding: side.copyWith(top: 16), child: Rows([Line('Other open jobs', sub: 'In your buildings, so nobody does the same work twice', left: const Tile(Ic.buildings), onTap: () => open<void>(context, const OtherJobs()))])),
    ];
  }

  List<Widget> _places(Book b, List<Job> L) {
    final by = <String, List<Job>>{};
    for (final j in L) {
      (by[j.building] ??= []).add(j);
    }
    String floor(Job j) => j.place.isEmpty ? 'Somewhere in the building' : j.place.split(',').first;
    var first = true;
    return [
      for (final e in by.entries)
        Padding(padding: side.copyWith(top: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [SizedBox(width: 64, height: 52, child: Box(pad: const EdgeInsets.all(4), child: Drawing(buildingArt(str(b.building(e.key)?.m['use']), b.building(e.key)?.name ?? '')))), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(b.building(e.key)?.name ?? 'Building', style: context.b), Text(b.building(e.key)?.address ?? '', style: context.t4)]))]),
          const Gap(12),
          Shaft([
            for (final f in {for (final j in e.value) floor(j)}.toList()..sort((x, y) => _level(b, e.key, x).compareTo(_level(b, e.key, y))))
              () { final now = first; first = false; return ShaftItem(f, now: now, extra: JobRows(e.value.where((j) => floor(j) == f).toList(), sub: (j) => j.place.split(', ').skip(1).join(', '))); }(),
          ], ground: context.tone.bg),
        ])),
    ];
  }

  int _level(Book b, String building, String floor) => int_((b.building(building)?.levels ?? const []).where((l) => l['name'] == floor).firstOrNull?['level'] ?? 99);

  List<Widget> _other(Book b) {
    final me = b.me.id;
    final L = b.jobs.where((j) => b.mine(j) && j.active && j.due != null && w.dayOf(j.due!) == _day).toList()..sort(byNeed);
    final done = b.jobs.where((j) => _doneOn(b, j, _day)).toList();
    final plans = b.plans.where((p) => p.who.k == 'user' && p.who.id == me && p.job == null && p.paused == null && p.next != null && w.dayOf(p.next!) == _day).toList();
    if (L.isEmpty && done.isEmpty && plans.isEmpty) return [Empty(Ic.calendarCheck, _day.isBefore(w.today) ? 'Nothing was done that day' : 'Nothing planned', text: _day.isBefore(w.today) ? null : 'New jobs for this day show here.', action: _day.isBefore(w.today) ? null : Btn('See other open jobs', () => open<void>(context, const OtherJobs()), small: true))];
    return [
      if (L.isNotEmpty) Section(L.length == 1 ? 'One job' : '${L.length} jobs', JobRows(L)),
      if (plans.isNotEmpty) Section('Planned', PlanRows(plans), n: plans.length),
      if (done.isNotEmpty) Section('Done', Rows([for (final j in done) Line(j.title, sub: placeOf(b, j), left: const Tile(Ic.check, mood: Mood.ok), onTap: () => open<void>(context, JobPage(j.id)))])),
    ];
  }
}

/// The one job that comes next, large, with its button.
class NextCard extends ConsumerWidget {
  const NextCard(this.job, {super.key});
  final Job job;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = job, b = ref.b, t = context.tone;
    void see() => open<void>(context, JobPage(j.id));
    return Box(pad: EdgeInsets.zero, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Tap(onTap: see, label: j.title, child: Container(
        height: 168, color: t.sunk, child: Stack(children: [
          Positioned.fill(child: Padding(padding: const EdgeInsets.fromLTRB(40, 20, 40, 12), child: Drawing(thumbOf(j)))),
          Positioned(top: 12, left: 12, child: Row(children: [Pri(j.priority), const SizedBox(width: 6), Sort(j.kind)])),
          Positioned(top: 12, right: 12, child: Container(decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(99)), child: j.status == 'progress' ? const StatusPill('progress') : Pill(j.dueSay, mood: j.late ? Mood.risk : Mood.plain, dot: false))),
        ]),
      )),
      Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Tap(onTap: see, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(j.title, style: context.t2), const Gap(4), Text(placeOf(b, j), style: context.t3.on(t.ink2))])),
        const Gap(14),
        Btn.main(j.status == 'progress' || j.seconds() > 0 ? 'Continue' : 'Start', () => j.status == 'progress' && j.running ? carryOn(context, ref, j) : begin(context, ref, j), icon: j.running ? null : Ic.play),
      ])),
    ]));
  }
}

/// What everybody else is on, so nobody repeats work.
class OtherJobs extends ConsumerStatefulWidget {
  const OtherJobs({super.key});
  @override
  ConsumerState<OtherJobs> createState() => _OtherJobsState();
}

class _OtherJobsState extends ConsumerState<OtherJobs> {
  String _in = '';
  @override
  Widget build(BuildContext context) {
    final b = ref.b, L = b.jobs.where((j) => !j.over && !b.mine(j) && (_in.isEmpty || j.building == _in)).toList()..sort(byNeed);
    final team = L.where((j) => j.who.k == 'team' && j.status == 'approved').toList(), wait = L.where((j) => j.status == 'await').toList(), rest = L.where((j) => !team.contains(j) && !wait.contains(j)).toList();
    return Page_('Other open jobs', sub: 'So nobody repeats work', refresh: true, body: [
      if (b.buildings.length > 1) Padding(padding: const EdgeInsets.only(bottom: 4), child: Picks([Pick('All buildings', _in.isEmpty, () => setState(() => _in = '')), for (final x in b.buildings) Pick(x.name, _in == x.id, () => setState(() => _in = x.id))], run: true)),
      ?notAll(b),
      if (L.isEmpty) const Empty(Ic.checkCircle, 'No other open jobs', text: 'Everything here is done or with you.'),
      if (team.isNotEmpty) Section('For a team to take', JobRows(team), n: team.length),
      if (wait.isNotEmpty) Section('Waiting for approval', JobRows(wait, tag: (j) => j.raised == null ? null : Pill('Raised ${w.agoSay(j.raised!)}', dot: false)), n: wait.length),
      if (rest.isNotEmpty) Section('With somebody already', JobRows(rest, tag: (j) => Pill(j.late ? '${b.nameOf(j.who)}, ${w.low(j.dueSay)}' : j.status == 'check' ? '${b.nameOf(j.who)} finished it' : b.nameOf(j.who), mood: j.late ? Mood.risk : Mood.plain, dot: false)), n: rest.length),
    ]);
  }
}

/// Finds jobs and assets: first on the phone, then further back on the server.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});
  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _c = TextEditingController();
  Timer? _t;
  Rec _more = {};
  String _q = '';
  bool _asking = false;

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  void _on(String s) {
    setState(() { _q = s.trim(); _more = {}; });
    _t?.cancel();
    if (_q.length < 3) return;
    _t = Timer(const Duration(milliseconds: 350), () async {
      final q = _q;
      setState(() => _asking = true);
      try {
        final r = await ref.desk.page('/find', {'q': q});
        if (mounted && q == _q) setState(() => _more = r);
      } on Exception {
        // the phone's own records are shown anyway
      }
      if (mounted) setState(() => _asking = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = ref.b;
    final jobs = <String, Job>{}, assets = <String, Asset>{};
    if (_q.isNotEmpty) {
      for (final j in b.jobs) {
        if (w.found('${j.ref} ${j.title} ${j.assetName} ${j.tag} ${placeOf(b, j)}', _q)) jobs[j.id] = j;
      }
      for (final x in recs(_more['jobs'])) {
        jobs.putIfAbsent(str(x['id']), () => Job(x));
      }
      for (final a in b.assets) {
        if (w.found('${a.name} ${a.tag} ${a.place} ${a.category}', _q)) assets[a.id] = a;
      }
    }
    final J = jobs.values.toList()..sort((x, y) => (x.over ? 1 : 0).compareTo(y.over ? 1 : 0));
    return Scaffold(body: SafeArea(bottom: false, child: Column(children: [
      const TopBars(),
      Padding(padding: const EdgeInsets.fromLTRB(8, 6, 20, 8), child: Row(children: [IconTap(Ic.caretLeft, 'Back', () => leave(context)), const SizedBox(width: 4), Expanded(child: SearchBar_(_c, 'Number, title, asset or place', _on))])),
      Expanded(child: ListView(padding: const EdgeInsets.only(bottom: 32), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
        if (_q.isEmpty) Padding(padding: side.copyWith(top: 8), child: Stack_([
          Text('Search reads the number, title, asset and place. It also works without a signal.', style: context.t3.on(context.tone.ink2)),
          Btn('Scan a code instead', () => open<void>(context, const ScanPage()), icon: Ic.qrCode),
        ])) else if (J.isEmpty && assets.isEmpty) _asking ? const Padding(padding: EdgeInsets.all(20), child: BoneRows(2)) : Empty(Ic.magnifyingGlass, 'Nothing for “$_q”', text: b.online ? 'Try fewer letters, or the number on the asset.' : 'Without a signal, only the records on this phone are searched.', action: Btn('Raise a ticket for it', () => open<void>(context, NewTicket(words: _q)), icon: Ic.plus, small: true)),
        if (J.isNotEmpty) Section('Jobs', Rows([for (final j in J.take(20)) JobRow(j, title: Hit(j.title, _q), sub: '${j.ref}, ${placeOf(b, j)}', tag: StatusPill(j.status))]), n: J.length),
        if (assets.isNotEmpty) Section('Assets', Rows([for (final a in assets.values.take(20)) AssetRow(a, q: _q)]), n: assets.length),
      ])),
    ])));
  }
}
