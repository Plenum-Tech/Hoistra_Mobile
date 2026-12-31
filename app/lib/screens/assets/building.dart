import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../tickets/new.dart';
import '../work/bits.dart';
import '../work/link.dart';
import 'asset.dart';
import 'certs.dart';
import 'home.dart';
import 'meters.dart';
import 'scan.dart';

const dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

String hoursSay(List<Rec> L) => L.isEmpty ? 'Any time' : [for (final h in L) '${h['from']} to ${h['to']}${daysSay(h['days']).isEmpty ? '' : ', ${daysSay(h['days'])}'}'].join('. ');
String daysSay(Object? v) {
  final d = [for (final x in v is List ? v : const []) int_(x)]..sort();
  if (d.length == 7 || d.isEmpty) return '';
  if (d.join() == '12345') return 'weekdays';
  if (d.join() == '67') return 'weekends';
  return [for (final x in d) dayNames[x - 1].substring(0, 3)].join(', ');
}

/// A building as a cut through its floors.
class BuildingPage extends ConsumerWidget {
  const BuildingPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, x = b.building(id), t = context.tone;
    if (x == null) return const Page_('Building', body: [Empty(Ic.buildings, 'This building is not in your list', text: 'Your account opens other buildings.')]);
    final A = b.assets.where((a) => a.building == id).toList(), J = b.jobs.where((j) => j.building == id && j.active).toList()..sort(byNeed), free = A.where((a) => a.floor.isEmpty).length;
    final L = [...x.levels]..sort((p, q) => (num.tryParse('${q['level']}') ?? 0).compareTo(num.tryParse('${p['level']}') ?? 0));
    Widget floor(String key, String name, int n, {String? sub, bool low = false}) {
      final open_ = J.where((j) => key.isEmpty ? (b.asset(j.asset)?.floor ?? '').isEmpty && j.asset.isNotEmpty : b.asset(j.asset)?.floor == key).length;
      return Material(color: low ? t.sunk : t.surface, child: InkWell(onTap: () => open<void>(context, FloorPage(id, key)), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(name, style: context.b), Text([w.many(n, 'asset'), ?sub].join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t4)])),
        if (open_ > 0) Pill('$open_ open', mood: Mood.accent, dot: false), const SizedBox(width: 6), Icon(Ic.caretRight, size: 18, color: t.muted),
      ]))));
    }

    return Page_(x.name, sub: x.address, refresh: true, right: [IconTap(Ic.magnifyingGlass, 'Find an asset here', () => open<void>(context, FindAsset(building: id))), IconTap(Ic.qrCode, 'Scan a code', () => open<void>(context, const ScanPage()))], body: [
      Padding(padding: side.copyWith(top: 4), child: Container(height: 168, decoration: BoxDecoration(color: t.sunk, borderRadius: BorderRadius.circular(18)), padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), alignment: Alignment.bottomCenter, child: Drawing(buildingArt(str(x.m['use']), x.name), label: x.name))),
      if (L.isNotEmpty || free > 0) Section('Choose a floor', Column(children: [
        ClipRRect(borderRadius: BorderRadius.circular(14), child: DecoratedBox(position: DecorationPosition.foreground, decoration: BoxDecoration(border: Border.all(color: t.divider), borderRadius: BorderRadius.circular(14)), child: Column(children: [
          for (final (i, f) in L.indexed) ...[if (i > 0) Divider(height: 1, color: t.divider), floor(str(f['id']), str(f['name']), A.where((a) => a.floor == str(f['id'])).length, sub: recs(f['spaces']).map((s) => str(s['name'])).take(2).join(', ').isEmpty ? null : recs(f['spaces']).map((s) => str(s['name'])).take(2).join(', '), low: (num.tryParse('${f['level']}') ?? 0) < 0)],
          if (free > 0) ...[if (L.isNotEmpty) Divider(height: 1, color: t.divider), floor('', 'No floor on record', free)],
        ]))),
      ])),
      if (A.isEmpty) Padding(padding: side.copyWith(top: 20), child: const Box(child: Text('No assets are on record here yet.'))),
      Section('Also here', Rows([
        Line('Open jobs', left: const Tile(Ic.clipboardText, mood: Mood.accent), end: Text('${J.length}', style: context.b.nums), onTap: () => open<void>(context, BuildingJobs(id))),
        Line('Certificates', sub: 'What runs out, and when', left: const Tile(Ic.certificate, mood: Mood.warn), onTap: () => open<void>(context, CertsPage(building: id))),
        Line('Meters and readings', left: const Tile(Ic.gauge), onTap: () => open<void>(context, MetersPage(id))),
        Line('When work is allowed', sub: hoursSay(recs(x.m['hours'])), left: const Tile(Ic.clock), onTap: () => open<void>(context, HoursPage(id))),
        if (b.me.decides) Line('Codes for the walls', sub: 'People scan one and tell you what is wrong', left: const Tile(Ic.qrCode), onTap: () => codesSheet(context, x)),
      ])),
      if (!b.me.viewer) Padding(padding: side.copyWith(top: 20), child: Btn('Raise a ticket here', () => open<void>(context, NewTicket(building: id)), icon: Ic.plus)),
    ]);
  }
}

class FloorPage extends ConsumerStatefulWidget {
  const FloorPage(this.building, this.floor, {super.key});
  final String building, floor;
  @override
  ConsumerState<FloorPage> createState() => _FloorPageState();
}

class _FloorPageState extends ConsumerState<FloorPage> {
  String _space = '';
  @override
  Widget build(BuildContext context) {
    final b = ref.b, x = b.building(widget.building), f = x?.levels.where((l) => l['id'] == widget.floor).firstOrNull, S = recs(f?['spaces']);
    final A = b.assets.where((a) => a.building == widget.building && a.floor == widget.floor && (_space.isEmpty || a.space == _space)).toList(), ids = {for (final a in A) a.id};
    final J = b.jobs.where((j) => j.active && ids.contains(j.asset)).toList()..sort(byNeed);
    return Page_(f == null ? 'No floor on record' : str(f['name']), sub: x?.name, body: [
      if (S.length > 1) Padding(padding: const EdgeInsets.only(top: 4), child: Picks([Pick('The whole floor', _space.isEmpty, () => setState(() => _space = '')), for (final s in S) Pick(str(s['name']), _space == s['id'], () => setState(() => _space = str(s['id'])))], run: true)),
      if (A.isEmpty) const Empty(Ic.cube, 'No assets here'),
      if (A.isNotEmpty) Section('Assets', Long(A, (L) => Rows([for (final a in L) AssetRow(a)]), key: ValueKey(_space)), n: A.length),
      if (J.isNotEmpty) Section('Open jobs', JobRows(J, tag: (j) => StatusPill(j.status)), n: J.length),
    ]);
  }
}

class BuildingJobs extends ConsumerWidget {
  const BuildingJobs(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, J = b.jobs.where((j) => j.building == id && j.active).toList()..sort(byNeed);
    return Page_('Open jobs', sub: b.building(id)?.name, refresh: true, body: [if (J.isEmpty) const Empty(Ic.checkCircle, 'Nothing open here') else Padding(padding: side.copyWith(top: 8), child: JobRows(J, tag: (j) => StatusPill(j.status)))]);
  }
}

/// When work is allowed: the building's own hours. The Start button follows them.
class HoursPage extends ConsumerWidget {
  const HoursPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, x = b.building(id), H = recs(x?.m['hours']);
    return Page_('When work is allowed', sub: x?.name, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      if (H.isEmpty) const Note('Any time', mood: Mood.ok, icon: Ic.clock, text: 'No hours are set for this building.')
      else for (final h in H) Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${h['from']} to ${h['to']}', style: context.t2.nums), const Gap(2), Text(daysSay(h['days']).isEmpty ? 'Every day' : w.cap(daysSay(h['days'])), style: context.t4), if (str(h['why']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(str(h['why']), style: context.t3))])),
      Text('Outside these hours the Start button asks first. The hours are in the building’s own time.', style: context.t4),
    ]))], bar: b.me.decides ? ActionBar([Btn.main(H.isEmpty ? 'Set hours' : 'Change the hours', () => _change(context, ref, x!), icon: Ic.pencilSimple)]) : null);
  }

  Future<void> _change(BuildContext context, WidgetRef ref, Building x) async {
    final h = recs(x.m['hours']).firstOrNull ?? const {}, days = {for (final d in h['days'] is List ? h['days'] as List : [1, 2, 3, 4, 5]) int_(d)}, why = TextEditingController(text: str(h['why']));
    var from = str(h['from']).isEmpty ? '08:00' : str(h['from']), to = str(h['to']).isEmpty ? '18:00' : str(h['to']);
    Future<String?> time(BuildContext c, String at) async {
      final r = await showTimePicker(context: c, initialTime: TimeOfDay(hour: int.parse(at.substring(0, 2)), minute: int.parse(at.substring(3))), builder: (c, k) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: k!));
      return r == null ? null : '${w.two(r.hour)}:${w.two(r.minute)}';
    }

    Future<void> save(BuildContext c, Rec d) async {
      await ref.desk.decide('hours.set', {'building': x.id, 'target': x.id, ...d});
      await ref.desk.sync();
      if (c.mounted) leave(c, true);
    }

    final ok = await sheet<bool>(context, 'When is work allowed?', (_) => StatefulBuilder(builder: (c, set) => Stack_([
      Row(children: [Expanded(child: Fld('From', PickField(from, () async { final r = await time(c, from); if (r != null) set(() => from = r); }, icon: Ic.clock))), const SizedBox(width: 12), Expanded(child: Fld('To', PickField(to, () async { final r = await time(c, to); if (r != null) set(() => to = r); }, icon: Ic.clock)))]),
      Fld('On which days?', Picks([for (var i = 1; i <= 7; i++) Pick(dayNames[i - 1].substring(0, 3), days.contains(i), () => set(() => days.contains(i) ? days.remove(i) : days.add(i)))])),
      Fld('Why?', Inp(why, place: 'For example: quiet hours for the flats')),
      Btn.main('Save', () async { if (from == to || days.isEmpty) return toast(c, days.isEmpty ? 'Choose at least one day.' : 'The two times are the same.', mood: Mood.warn); await save(c, {'from': from, 'to': to, 'days': days.toList()..sort(), 'why': why.text.trim()}); }),
      if (h.isNotEmpty) Btn.ghost('Allow work at any time', () => save(c, {'any': true})),
    ])), sub: x.name);
    if (ok == true && context.mounted) toast(context, 'Saved. The Start button follows it.');
  }
}
