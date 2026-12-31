import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../work/bits.dart';
import 'asset.dart';

(String, Mood) stockSay(Rec p) {
  final n = int_(p['stock']), unit = str(p['unit']);
  final u = unit.isEmpty || unit.toLowerCase() == 'each' || unit.toLowerCase() == 'pcs' ? '' : ' $unit';
  return n <= 0 ? ('None in store', Mood.risk) : n <= int_(p['min']) ? ('$n$u in store, running low', Mood.warn) : ('$n$u in store', Mood.ok);
}

class PartLine extends StatelessWidget {
  const PartLine(this.p, {super.key, this.asset = '', this.job = ''});
  final Rec p;
  final String asset, job;
  @override
  Widget build(BuildContext context) {
    final (say, mood) = stockSay(p);
    return Line(str(p['name']), sub: [say, if (str(p['store']).isNotEmpty) str(p['store'])].join('. '), left: Tile(Ic.box, mood: mood == Mood.ok ? Mood.plain : mood), onTap: () => open<void>(context, PartPage(p, asset: asset.isEmpty ? str(p['asset']) : asset, job: job)));
  }
}

/// One part: how many are left, where it lies, and taking or asking for it.
class PartPage extends ConsumerWidget {
  const PartPage(this.p, {super.key, this.asset = '', this.job = ''});
  final Rec p;
  final String asset, job;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b; final (say, mood) = stockSay(p); final a = b.asset(asset), n = int_(p['stock']);
    final J = b.jobs.where((j) => (j.asset == asset || j.id == job) && j.active && (b.mine(j) || b.me.decides)).toList()..sort(byNeed);
    return Page_('Part', sub: str(p['no']), body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Pill(say, mood: mood), const Gap(10), Text(str(p['name']), style: context.tq)]),
      Kv([('In store', '$n ${str(p['unit'])}'.trim()), if (int_(p['min']) > 0) ('Order at', '${p['min']}'), if (str(p['store']).isNotEmpty) ('Where', str(p['store'])), if (str(p['no']).isNotEmpty) ('Number', str(p['no']))]),
      if (a != null) Rows([AssetRow(a)]),
    ], gap: 20))], bar: b.me.viewer || b.me.desk ? null : ActionBar([
      if (J.isNotEmpty && n > 0) Btn.main('Take one for a job', () => takePart(context, ref, p, J), icon: Ic.minus),
      if (n <= int_(p['min']) || J.isEmpty) Btn('Ask for this part', () => askPart(context, ref, p, asset), icon: Ic.handPalm),
    ]));
  }
}

Future<void> takePart(BuildContext context, WidgetRef ref, Rec p, List<Job> J) async {
  var j = J.first, n = 1;
  final most = int_(p['stock']);
  final ok = await sheet<bool>(context, 'Take from the store', (_) => StatefulBuilder(builder: (c, set) => Stack_([
    if (J.length > 1) Rows([for (final x in J.take(6)) Opt(x.title, x.id == j.id, () => set(() => j = x), sub: x.ref)]) else Text('For ${j.title}', style: context.body),
    Fld('How many?', Row(children: [SizedBox(width: 56, child: Square(Ic.minus, 'One less', () { if (n > 1) set(() => n--); })), Expanded(child: Text('$n', textAlign: TextAlign.center, style: context.t1.nums)), SizedBox(width: 56, child: Square(Ic.plus, 'One more', () { if (n < most) set(() => n++); }))])),
    Btn.main('Take $n', () => leave(c, true)),
  ])), sub: '${p['name']}. $most in store.');
  if (ok != true) return;
  await ref.desk.act('job.part', {'id': j.id, 'part': p['id'], 'qty': n, 'name': p['name']});
  if (context.mounted) toast(context, 'Taken for ${j.ref}');
}

Future<void> askPart(BuildContext context, WidgetRef ref, Rec p, String asset) async {
  final note = TextEditingController();
  var n = 1;
  final ok = await sheet<bool>(context, 'Ask for this part', (_) => StatefulBuilder(builder: (c, set) => Stack_([
    Fld('How many?', Picks([for (final x in const [1, 2, 4, 10]) Pick('$x', n == x, () => set(() => n = x))])),
    Fld('What for?', Inp(note, place: 'You can leave this out')),
    Btn.main('Send', () => leave(c, true), icon: Ic.paperPlaneTilt),
  ])), sub: str(p['name']));
  if (ok != true) return;
  await ref.desk.act('part.ask', {'part': p['id'], 'asset': asset, 'qty': n, 'note': note.text.trim(), 'ask': Desk.newId()});
  if (context.mounted) toast(context, 'Sent. You hear when there is an answer.');
}

/// The parts of one job: taken, still needed, and what fits the asset.
class JobParts extends ConsumerWidget {
  const JobParts(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, j = b.job(id);
    if (j == null) return const Page_('Parts', body: [Empty(Ic.box, 'This job is closed')]);
    final used = j.parts.where((p) => p['used'] == true).toList(), need = j.parts.where((p) => p['used'] != true).toList(), mine = !b.me.viewer && !b.me.desk;
    return Page_('Parts', sub: j.ref, not: id, body: [
      if (used.isNotEmpty) Section('Taken for this job', Rows([for (final p in used) Line(str(p['name']), left: const Tile(Ic.check, mood: Mood.ok), arrow: false, end: Text('${w.num_(p['qty'] ?? 1)} ×', style: context.b.nums))])),
      if (need.isNotEmpty) Section('Needed', Rows([for (final p in need) Line(str(p['name']), sub: '${w.num_(p['qty'] ?? 1)} needed. ${stockSay(p).$1}', left: Tile(Ic.box, mood: stockSay(p).$2), arrow: false, end: mine && j.active && int_(p['stock']) > 0 ? Btn.ghost('Take', () => takePart(context, ref, {...p, 'id': p['part']}, [j]), small: true) : null)])),
      if (j.stock.isNotEmpty) Section('Fits ${j.assetName}', Rows([for (final p in j.stock) PartLine(p, asset: j.asset, job: j.id)])),
      if (used.isEmpty && need.isEmpty && j.stock.isEmpty) Empty(Ic.box, 'No parts are listed', text: 'Need one? Put the job on hold and say which part it waits for.'),
    ]);
  }
}
