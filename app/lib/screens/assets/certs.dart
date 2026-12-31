import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../files.dart';
import 'asset.dart';

(String, Mood) certSay(Rec c) {
  final e = w.when(c['expires']);
  if (e == null) return ('No end date', Mood.plain);
  final n = w.daysTo(e);
  return n < 0 ? ('Ran out ${w.dayLong(e)}', Mood.risk) : n <= 30 ? ('Ends in ${w.many(n, 'day')}', Mood.warn) : ('Ends ${w.dayLong(e)}', Mood.ok);
}

class CertLine extends StatelessWidget {
  const CertLine(this.c, {super.key, this.of = false});
  final Rec c;
  final bool of;
  @override
  Widget build(BuildContext context) {
    final (say, mood) = certSay(c);
    return Line(str(c['name']), sub: [if (of && str(c['assetName']).isNotEmpty) str(c['assetName']), say].join('. '), left: Tile(Ic.certificate, mood: mood), onTap: () => open<void>(context, CertView(c)));
  }
}

class CertsPage extends ConsumerWidget {
  const CertsPage({super.key, this.building = ''});
  final String building;
  @override
  Widget build(BuildContext context, WidgetRef ref) => LoadedPage('Certificates', '/certificates', (c, r, _) {
    final L = recs(r['certificates']);
    List<Rec> of(bool Function(int) t) => [for (final x in L) if (w.when(x['expires']) case final DateTime e when t(w.daysTo(e))) x];
    final out = of((n) => n < 0), soon = of((n) => n >= 0 && n <= 30), later = of((n) => n > 30), none = L.where((x) => w.when(x['expires']) == null).toList();
    return Page_('Certificates', sub: ref.b.building(building)?.name, body: [
      if (L.isEmpty) const Empty(Ic.certificate, 'No certificates here'),
      if (out.isNotEmpty) Section('Ran out', Rows([for (final x in out) CertLine(x, of: true)]), n: out.length),
      if (soon.isNotEmpty) Section('In the next 30 days', Rows([for (final x in soon) CertLine(x, of: true)]), n: soon.length),
      if (later.isNotEmpty) Section('Later', Rows([for (final x in later.take(80)) CertLine(x, of: true)]), n: later.length),
      if (none.isNotEmpty) Section('No end date', Rows([for (final x in none) CertLine(x, of: true)]), n: none.length),
    ]);
  }, q: building.isEmpty ? null : {'building': building});
}

class CertView extends ConsumerWidget {
  const CertView(this.c, {super.key});
  final Rec c;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, e = w.when(c['expires']), n = e == null ? null : w.daysTo(e), a = b.asset(str(c['asset'])); final (_, mood) = certSay(c); final i = w.when(c['issued']);
    final f = str(c['file']).isEmpty ? null : FileRef({'id': c['file'], 'name': str(c['fileName']).isEmpty ? 'certificate.pdf' : c['fileName'], 'title': c['name']}), plan = a == null ? null : b.plans.where((p) => p.asset == a.id && rec(p.m['cert'])['id'] == c['id']).firstOrNull;
    return Page_(str(c['name']), sub: a?.name, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(n == null ? 'No end date' : n < 0 ? 'Ran out' : w.many(n, 'day'), style: context.t1.copyWith(fontSize: 38, color: mood == Mood.ok || mood == Mood.plain ? null : mood == Mood.risk ? context.tone.risk : context.tone.warn)), if (e != null) Text(n! < 0 ? 'on ${w.dayLong(e)}' : 'left. Ends on ${w.dayLong(e)}', style: context.body.on(context.tone.ink2))]),
      Kv([if (str(c['no']).isNotEmpty) ('Number', str(c['no'])), if (str(c['by']).isNotEmpty) ('Given by', str(c['by'])), if (i != null) ('Given on', w.dayLong(i)), if (str(c['result']).isNotEmpty) ('Result', str(c['result']))]),
      if (f == null) const Note('No paper is attached', icon: Ic.fileText, text: 'Only its number and dates are on record.'),
      if (a != null) Rows([AssetRow(a)]),
      if (plan != null) Note('The work that renews it is planned', mood: Mood.ok, icon: Ic.repeat, text: plan.next == null ? plan.title : '${plan.title}, ${w.dayLong(plan.next!)}'),
    ], gap: 20))], bar: f == null ? null : ActionBar([Btn.main('Open the paper', () => openFile(context, ref, f), icon: Ic.filePdf)]));
  }
}
