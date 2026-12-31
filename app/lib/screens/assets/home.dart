import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../work/bits.dart';
import 'asset.dart';
import 'building.dart';
import 'certs.dart';
import 'form.dart';
import 'scan.dart';
import 'vendor.dart';

class AssetsHome extends ConsumerWidget {
  const AssetsHome({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, out = b.assets.where((a) => a.status == 'Out of service').toList(), n = b.assets.length;
    return Root('Assets', over: n == 0 ? null : '${w.many(n, 'asset')} in ${b.buildings.length == 1 ? b.buildings.first.name : '${b.buildings.length} buildings'}', right: [if (b.me.decides) IconTap(Ic.plus, 'Add an asset', () => open<void>(context, const AssetForm()))], body: [
      Padding(padding: side.copyWith(top: 6), child: Stack_([
        Btn.ink('Scan the code on the asset', () => open<void>(context, const ScanPage()), icon: Ic.qrCode),
        _Look('Name, tag or place', () => open<void>(context, const FindAsset())),
      ], gap: 10)),
      if (out.isNotEmpty) Section('Not working', Rows([for (final a in out.take(6)) AssetRow(a)]), n: out.length),
      Section('Buildings', Stack_([for (final x in b.buildings) BuildingCard(x)], gap: 10)),
      ValueListenableBuilder(valueListenable: seenAssets, builder: (c, L, _) {
        final A = [for (final i in L) ?b.asset(i)];
        return A.isEmpty ? const SizedBox.shrink() : Section('Looked at lately', Rows([for (final a in A.take(4)) AssetRow(a)]));
      }),
      Section('More', Rows([
        Line('Certificates', sub: 'What runs out, and when', left: const Tile(Ic.certificate, mood: Mood.warn), onTap: () => open<void>(context, const CertsPage())),
        Line('Vendors', sub: 'Who can work, and who is blocked', left: const Tile(Ic.storefront), onTap: () => open<void>(context, const VendorsPage())),
      ])),
    ]);
  }
}

/// Looks like a field, and opens the search page.
class _Look extends StatelessWidget {
  const _Look(this.say, this.onTap);
  final String say;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(button: true, label: 'Search: $say', excludeSemantics: true, onTap: onTap, child: Material(
    color: context.tone.surface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: context.tone.field)),
    child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(14), child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 52), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Row(children: [Icon(Ic.magnifyingGlass, size: 20, color: context.tone.muted), const SizedBox(width: 10), Text(say, style: context.body.on(context.tone.muted))])))),
  ));
}

class BuildingCard extends ConsumerWidget {
  const BuildingCard(this.x, {super.key});
  final Building x;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, n = b.jobs.where((j) => j.building == x.id && j.active).length;
    return Box(pad: EdgeInsets.zero, onTap: () => open<void>(context, BuildingPage(x.id)), child: Row(children: [
      Container(width: 112, height: 104, decoration: BoxDecoration(color: context.tone.sunk, borderRadius: const BorderRadius.horizontal(left: Radius.circular(18))), padding: const EdgeInsets.fromLTRB(8, 12, 8, 0), alignment: Alignment.bottomCenter, child: Drawing(buildingArt(str(x.m['use']), x.name), hot: n > 0)),
      const SizedBox(width: 14),
      Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(x.name, style: context.b), if (x.address.isNotEmpty) Text(x.address, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t4), const Gap(8),
        Wrap(spacing: 6, runSpacing: 6, children: [Pill(w.many(b.assets.where((a) => a.building == x.id).length, 'asset'), dot: false), if (n > 0) Pill('$n open', mood: Mood.accent, dot: false)]),
      ]))),
      Icon(Ic.caretRight, size: 18, color: context.tone.muted), const SizedBox(width: 12),
    ]));
  }
}

class FindAsset extends ConsumerStatefulWidget {
  const FindAsset({super.key, this.building = ''});
  final String building;
  @override
  ConsumerState<FindAsset> createState() => _FindAssetState();
}

class _FindAssetState extends ConsumerState<FindAsset> {
  final _c = TextEditingController();
  String _q = '', _cat = '';
  @override
  Widget build(BuildContext context) {
    final b = ref.b, all = b.assets.where((a) => widget.building.isEmpty || a.building == widget.building).toList(), cats = {for (final a in all) if (a.category.isNotEmpty) a.category}.toList()..sort();
    final L = all.where((a) => (_cat.isEmpty || a.category == _cat) && w.found('${a.name} ${a.tag} ${a.place} ${a.category} ${b.building(a.building)?.name ?? ''}', _q)).toList();
    return Page_('Find an asset', sub: b.building(widget.building)?.name, right: [IconTap(Ic.qrCode, 'Scan a code', () => open<void>(context, const ScanPage()))], body: const [], child: Column(children: [
      Padding(padding: side.copyWith(bottom: 10), child: SearchBar_(_c, 'Name, tag or place', (v) => setState(() => _q = v))),
      if (cats.length > 1) Padding(padding: const EdgeInsets.only(bottom: 8), child: Picks([Pick('All', _cat.isEmpty, () => setState(() => _cat = '')), for (final c in cats) Pick(c, _cat == c, () => setState(() => _cat = c))], run: true)),
      Expanded(child: L.isEmpty ? Empty(Ic.cube, 'No asset like that', text: 'Try the tag, or part of the name.', action: Btn('Scan its code', () => open<void>(context, const ScanPage()), icon: Ic.qrCode, small: true)) : ListView.builder(padding: const EdgeInsets.fromLTRB(20, 4, 20, 28), itemCount: L.length, itemBuilder: (c, i) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Rows([AssetRow(L[i], q: _q)])))),
    ]));
  }
}
