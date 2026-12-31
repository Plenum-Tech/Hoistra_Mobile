import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../camera.dart';
import '../files.dart';
import '../plan/bits.dart';
import '../plan/form.dart';
import '../tickets/new.dart';
import '../work/bits.dart';
import '../work/job.dart';
import 'certs.dart';
import 'form.dart';
import 'meters.dart';
import 'parts.dart';
import 'vendor.dart';

/// The assets opened last, for the list on the first page.
final seenAssets = ValueNotifier<List<String>>(const []);

const assetWords = {'Active': 'In use', 'Out of service': 'Not working', 'Inactive': 'Out of use'};
Mood assetMood(String s) => switch (s) { 'Active' => Mood.ok, 'Out of service' => Mood.risk, _ => Mood.plain };

class AssetRow extends ConsumerWidget {
  const AssetRow(this.a, {super.key, this.q = ''});
  final Asset a;
  final String q;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, n = b.jobs.where((j) => j.asset == a.id && j.active).length;
    return Tap(onTap: () => open<void>(context, AssetPage(a.id)), child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
      Thumb(drawingFor(a.name, a.category), size: 52, hot: n > 0), const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Hit(a.name, q), const Gap(1), Text([a.tag, b.building(a.building)?.name ?? '', a.place].where((x) => x.isNotEmpty).join(', '), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t4),
        if (n > 0 || a.status != 'Active') Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 6, runSpacing: 6, children: [if (a.status != 'Active') Pill(assetWords[a.status] ?? a.status, mood: assetMood(a.status)), if (n > 0) Pill('$n open', mood: Mood.accent, dot: false)])),
      ])),
      Icon(Ic.caretRight, size: 18, color: context.tone.muted),
    ])));
  }
}

/// One asset: is it working, what needs doing, and everything a person asks in front of it.
class AssetPage extends ConsumerStatefulWidget {
  const AssetPage(this.id, {super.key});
  final String id;
  @override
  ConsumerState<AssetPage> createState() => _AssetPageState();
}

class _AssetPageState extends ConsumerState<AssetPage> {
  final _load = GlobalKey<LoadedState>();
  String get id => widget.id;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => seenAssets.value = [id, ...seenAssets.value.where((x) => x != id)].take(8).toList());
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.b.asset(id);
    if (a == null) return LoadedPage('Asset', '/assets/$id', (c, r, _) => _page(c, Asset(r), r));
    return Loaded('/assets/$id', (c, r, _) => _page(c, a, r), key: _load, early: (c) => _page(c, a, null), none: (c, _) => _page(c, a, null, none: true));
  }

  Widget _page(BuildContext context, Asset a, Rec? r, {bool none = false}) {
    final b = ref.b, t = context.tone, bad = a.status == 'Out of service', since = rec(r?['since']), at = w.when(since['since']);
    final J = b.jobs.where((j) => j.asset == a.id && j.active).toList()..sort(byNeed), P = b.plans.where((p) => p.asset == a.id && p.job == null).toList();
    final more = [for (final x in recs(r?['jobs'])) Job(x)].where((x) => b.job(x.id) == null).toList(), past = recs(r?['past']), certs = recs(r?['certs']), docs = recs(r?['docs']), parts = recs(r?['parts']), meters = recs(r?['meters']), kids = recs(r?['kids']), up = rec(r?['up']), v = rec(r?['vendor']);
    final photo = docs.where((d) => FileRef(d).image).firstOrNull, papers = docs.where((d) => !FileRef(d).image).toList(), ends = w.when(r?['warranty']);
    final facts = [('Maker', str(r?['maker'])), ('Model', str(r?['model'])), ('Serial number', str(r?['serial'])), ('Installed', w.when(r?['installed']) == null ? '' : w.dayLong(w.when(r?['installed'])!)), ('Kind', a.category)].where((x) => x.$2.isNotEmpty).toList();
    void again() => _load.currentState?.load();
    return Page_(a.tag.isEmpty ? 'Asset' : a.tag, sub: b.building(a.building)?.name, right: [if (!b.me.viewer) IconTap(Ic.dotsThree, 'More', () => _more(context, a, r, again))], body: [
      Container(height: 176, color: t.sunk, padding: photo == null ? const EdgeInsets.fromLTRB(40, 20, 40, 8) : EdgeInsets.zero, child: photo == null ? Drawing(drawingFor(a.name, a.category), hot: J.isNotEmpty, label: a.name) : Tap(onTap: () => openFile(context, ref, FileRef(photo)), label: 'Photo of ${a.name}', child: FileImage_(str(photo['id']), str(photo['name'])))),
      Padding(padding: side.copyWith(top: 16), child: Stack_([
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(a.name, style: context.tq), if (a.place.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(a.place, style: context.body.on(t.ink2)))]),
        Box(onTap: b.me.viewer ? null : () => _status(context, a, again), child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Pill(assetWords[a.status] ?? a.status, mood: assetMood(a.status)), if (at != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Since ${w.near(at)} at ${w.hm(at)}${str(since['why']).isEmpty ? '' : '. ${since['why']}'}', style: context.t4))])),
          if (!b.me.viewer) Text('Change', style: context.link),
        ])),
        if (r?['underWarranty'] == true) Note('Under warranty${ends == null ? '' : ' until ${w.dayLong(ends)}'}', mood: Mood.warn, icon: Ic.certificate, text: 'A repair by someone else can end it. Call ${str(v['name']).isEmpty ? 'the maker' : v['name']} first.'),
        if (none) const Note('No signal', icon: Ic.cloudSlash, text: 'You see what is on this phone. The rest comes with signal.'),
      ])),
      Section('What needs doing', J.isEmpty && P.isEmpty && more.isEmpty ? Box(child: Text('Nothing open, nothing planned.', style: context.t3.on(t.ink2))) : Rows([for (final j in [...J, ...more]) JobRow(j, tag: StatusPill(j.status)), for (final p in P.take(4)) PlanRow(p)]), n: J.length + P.length + more.length),
      if (r == null && !none) const Padding(padding: EdgeInsets.fromLTRB(20, 24, 20, 0), child: BoneRows(3)),
      if (certs.isNotEmpty) Section('Certificates', Rows([for (final c in certs) CertLine(c)])),
      if (meters.isNotEmpty) Section('Readings', Rows([for (final m in meters) MeterLine(m)])),
      if (parts.isNotEmpty) Section('Parts that fit', Rows([for (final p in parts) PartLine(p, asset: a.id)])),
      if (facts.isNotEmpty) Section('On the name plate', Kv(facts)),
      if (papers.isNotEmpty) Section('Manuals and papers', Rows([for (final d in papers.take(12)) Line(str(d['title']).isEmpty ? str(d['name']) : str(d['title']), sub: str(d['kind']), left: Tile(FileRef(d).ext == 'pdf' ? Ic.filePdf : Ic.fileText), onTap: () => openFile(context, ref, FileRef(d)))])),
      if (v.isNotEmpty || up.isNotEmpty || kids.isNotEmpty) Section('Belongs to', Rows([
        if (v.isNotEmpty) Line(str(v['name']), sub: str(v['blocked']).isEmpty ? 'The usual vendor' : 'Blocked. ${v['blocked']}', left: Tile(Ic.storefront, mood: str(v['blocked']).isEmpty ? Mood.plain : Mood.risk), onTap: () => open<void>(context, VendorPage(str(v['id'])))),
        if (up.isNotEmpty) Line(str(up['name']), sub: 'This is part of it', left: const Tile(Ic.treeStructure), onTap: () => open<void>(context, AssetPage(str(up['id'])))),
        for (final k in kids) Line(str(k['name']), sub: '${k['tag']}, part of this one', left: const Tile(Ic.cube), onTap: () => open<void>(context, AssetPage(str(k['id'])))),
      ])),
      if (past.isNotEmpty) Section('What was done before', Rows([for (final x in past.take(6)) PastLine(x)]), n: past.length, link: past.length > 6 ? 'See all' : null, onLink: past.length > 6 ? () => open<void>(context, PastPage(a.name, past)) : null),
    ], bar: b.me.viewer ? null : ActionBar([Btn.main(bad ? 'Raise a ticket' : 'Something is wrong', () => open<void>(context, NewTicket(asset: a.id, building: a.building, place: a.place)), icon: Ic.warningCircle)]));
  }

  Future<void> _more(BuildContext context, Asset a, Rec? r, VoidCallback again) async {
    final b = ref.now, meters = recs(r?['meters']);
    void then(BuildContext c, void Function() go) { leave(c); go(); }
    await sheet<void>(context, a.name, (c) => Rows([
      Line('Change the state', sub: 'Now: ${w.low(assetWords[a.status] ?? a.status)}', left: const Tile(Ic.plug), onTap: () => then(c, () => _status(context, a, again))),
      if (meters.isNotEmpty) Line('Add a reading', left: const Tile(Ic.gauge), onTap: () => then(c, () => open<void>(context, AddReading(meters.first)))),
      Line('Add a photo', sub: 'So others know it when they see it', left: const Tile(Ic.camera), onTap: () => then(c, () async {
        final f = await takePhotos(context, title: a.name, most: 1);
        if (f.isEmpty) return;
        await ref.desk.act('asset.photo', {'id': a.id, 'file': f.first});
        if (context.mounted) toast(context, 'The photo is on the asset');
      })),
      if (!b.me.desk) Line(b.me.decides ? 'Add a planned task' : 'Suggest a planned task', left: const Tile(Ic.calendarPlus), onTap: () => then(c, () => open<void>(context, PlanForm(asset: a.id)))),
      if (b.me.decides && r != null) Line('Change the facts', sub: 'Name, tag, place, serial number', left: const Tile(Ic.pencilSimple), onTap: () => then(c, () async { await open<void>(context, AssetForm(asset: a, more: r)); again(); })),
    ]));
  }

  Future<void> _status(BuildContext context, Asset a, VoidCallback again) async {
    final b = ref.now, why = TextEditingController();
    final to = await sheet<String>(context, 'How is it now?', (c) => Rows([
      for (final (k, s, i, m) in [('Active', b.me.decides ? 'It works and is in use' : 'It works again', Ic.checkCircle, Mood.ok), ('Out of service', 'Broken, or stopped', Ic.warning, Mood.risk), if (b.me.decides) ('Inactive', 'Not used any more, for now', Ic.prohibit, Mood.plain)])
        Line(assetWords[k]!, sub: s, left: Tile(i, mood: m), arrow: a.status != k, end: a.status == k ? Pill('Now', mood: m, dot: false) : null, onTap: a.status == k ? null : () => leave(c, k)),
    ]), sub: '${a.name} is ${w.low(assetWords[a.status] ?? a.status)} now.');
    if (to == null || !context.mounted) return;
    final ok = await sheet<bool>(context, '${assetWords[to]}?', (_) => StatefulBuilder(builder: (c, set) => Stack_([
      if (to == 'Out of service') Picks([for (final x in const ['It broke down', 'It is not safe', 'Stopped for planned work']) Pick(x, why.text == x, () => set(() => why.text = x))]),
      Fld(to == 'Active' ? 'What was done?' : 'Why?', Inp(why, place: 'A few words')),
      if (to != 'Active') Text(to == 'Inactive' ? 'Its open jobs stay in the list until somebody closes them.' : 'The facility manager hears it at once.', style: context.t4),
      Btn.main('Set to ${w.low(assetWords[to]!)}', () { if (to != 'Active' && why.text.trim().isEmpty) return toast(c, 'Say why.', mood: Mood.warn); leave(c, true); }),
    ])), sub: a.name);
    if (ok != true) return;
    await ref.desk.act('asset.status', {'id': a.id, 'status': to, 'why': why.text.trim()});
    if (!context.mounted) return;
    toast(context, '${a.name}: ${w.low(assetWords[to]!)}');
    if (to == 'Out of service' && !ref.now.jobs.any((j) => j.asset == a.id && j.active) && await sure(context, 'Raise a ticket too?', 'Nobody has a job for it yet.', 'Raise a ticket', no: 'Not now') && context.mounted) await open<void>(context, NewTicket(asset: a.id, building: a.building, place: a.place, words: why.text.trim()));
    again();
  }
}

class PastLine extends ConsumerWidget {
  const PastLine(this.x, {super.key});
  final Rec x;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = w.when(x['at']);
    return Line(str(x['title']), sub: [if (at != null) w.dayLong(at), str(x['who']), if (str(x['note']).isNotEmpty) str(x['note'])].where((s) => s.isNotEmpty).join('. '), left: Tile(x['ppm'] == true ? Ic.repeat : Ic.wrench), onTap: () => open<void>(context, RecordPage(str(x['id']))));
  }
}

class PastPage extends StatefulWidget {
  const PastPage(this.name, this.past, {super.key});
  final String name;
  final List<Rec> past;
  @override
  State<PastPage> createState() => _PastPageState();
}

class _PastPageState extends State<PastPage> {
  int _at = 0;
  @override
  Widget build(BuildContext context) {
    final L = widget.past.where((x) => _at == 0 || (x['ppm'] == true) == (_at == 1)).toList(), years = {for (final x in L) (w.when(x['at']) ?? DateTime(2000)).year};
    return Page_('What was done', sub: widget.name, body: [
      Padding(padding: side.copyWith(top: 4), child: Seg(const ['All', 'PPM', 'Adhoc'], _at, (i) => setState(() => _at = i))),
      if (L.isEmpty) const Empty(Ic.clockCounterClockwise, 'Nothing here'),
      for (final y in years) Section('$y', Rows([for (final x in L) if ((w.when(x['at']) ?? DateTime(2000)).year == y) PastLine(x)])),
    ]);
  }
}
