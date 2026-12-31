import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../work/bits.dart';
import 'certs.dart';

class VendorsPage extends StatefulWidget {
  const VendorsPage({super.key});
  @override
  State<VendorsPage> createState() => _VendorsPageState();
}

class _VendorsPageState extends State<VendorsPage> {
  final _q = TextEditingController();
  @override
  Widget build(BuildContext context) => LoadedPage('Vendors', '/vendors', (c, r, _) {
    final all = recs(r['vendors']), L = all.where((v) => w.found('${v['name']} ${v['trade']}', _q.text)).toList()..sort((x, y) => str(x['name']).compareTo(str(y['name']))), bad = L.where((v) => str(v['blocked']).isNotEmpty).toList();
    Widget line(Rec v) => Line(str(v['name']), sub: str(v['blocked']).isEmpty ? str(v['trade']) : str(v['blocked']), left: Tile(Ic.storefront, mood: str(v['blocked']).isEmpty ? Mood.plain : Mood.risk), onTap: () => open<void>(c, VendorPage(str(v['id']))));
    return Page_('Vendors', body: [
      if (all.length > 6) Padding(padding: side.copyWith(top: 4), child: SearchBar_(_q, 'Name or trade', (_) => setState(() {}), auto: false)),
      if (L.isEmpty) const Empty(Ic.storefront, 'No vendors here'),
      if (bad.isNotEmpty) Section('Cannot start any job', Rows([for (final v in bad) line(v)]), n: bad.length),
      if (L.length > bad.length) Section('Can work', Rows([for (final v in L) if (str(v['blocked']).isEmpty) line(v)]), n: L.length - bad.length),
    ]);
  });
}

class VendorPage extends ConsumerWidget {
  const VendorPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) => LoadedPage('Vendor', '/vendors/$id', (c, v, _) {
    final b = ref.b, no = str(v['blocked']), certs = recs(v['certs']), J = [for (final x in recs(v['jobs'])) Job(x)], K = recs(v['contracts']), phone = str(v['phone']), B = [for (final x in v['buildings'] is List ? v['buildings'] as List : const []) ?b.building(str(x))?.name];
    return Page_('Vendor', sub: str(v['trade']), body: [
      Padding(padding: side.copyWith(top: 8), child: Stack_([
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Pill(no.isEmpty ? 'Can work' : 'Blocked', mood: no.isEmpty ? Mood.ok : Mood.risk), const Gap(10), Text(str(v['name']), style: context.tq)]),
        if (no.isNotEmpty) Note('Cannot start any job', mood: Mood.risk, icon: Ic.prohibit, text: '$no. The block goes when a valid paper is in.'),
        if (str(v['contact']).isNotEmpty || B.isNotEmpty || v['score'] != null) Kv([if (str(v['contact']).isNotEmpty) ('Contact', str(v['contact'])), if (v['score'] != null) ('Score', w.num_(v['score'])), if (B.isNotEmpty) ('Works in', B.join(', ')), if (str(v['email']).isNotEmpty) ('Email', str(v['email']))]),
      ], gap: 20)),
      Section('Papers', certs.isEmpty ? Box(child: Text('No papers are on record.', style: context.t3.on(context.tone.ink2))) : Rows([for (final x in certs) CertLine(x)])),
      if (K.isNotEmpty) Section('Contracts', Rows([for (final k in K) Line(str(k['name']).isEmpty ? 'Contract' : str(k['name']), sub: w.when(k['end']) == null ? null : '${w.daysTo(w.when(k['end'])!) < 0 ? 'Ended' : 'Ends'} ${w.dayLong(w.when(k['end'])!)}', left: const Tile(Ic.signature), arrow: false)])),
      if (J.isNotEmpty) Section('Open jobs', JobRows(J, tag: (j) => StatusPill(j.status)), n: J.length),
    ], bar: phone.isEmpty ? null : ActionBar([Btn.main('Call ${str(v['contact']).isEmpty ? v['name'] : w.first(str(v['contact']))}', () => call(c, phone), icon: Ic.phone)]));
  });
}
