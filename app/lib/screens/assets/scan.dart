import 'dart:async';

import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../plan/plan.dart';
import '../work/job.dart';
import 'asset.dart';
import 'building.dart';
import 'form.dart';

/// [also]: more assets with this same barcode, when a barcode from Hoistra's own records is on several.
typedef Found = ({String kind, String id, String building, String label, List<String> also});

/// What a code stands for, from the lists on this phone: a linked code, a barcode on an asset's record, an asset's own tag, or a web address that ends in one.
Found? resolve(Book b, String code) {
  final raw = code.trim(), tail = raw.replaceAll(RegExp(r'/+$'), '').split('/').last;
  for (final x in {raw, tail}) {
    final c = b.of('codes')[x];
    if (c != null) {
      final a = str(c['kind']) == 'asset' ? b.asset(str(c['target'])) : null;
      return (kind: str(c['kind']), id: str(c['target']), building: a?.building ?? str(c['building']), label: a?.name ?? str(c['label']), also: strs(c['also']));
    }
    final hits = b.assets.where((a) => a.tag.isNotEmpty && a.tag.toLowerCase() == x.toLowerCase()).take(2).toList();
    if (hits.length == 1) return (kind: 'asset', id: hits.first.id, building: hits.first.building, label: hits.first.name, also: const []);
    final byId = b.asset(x);
    if (byId != null) return (kind: 'asset', id: byId.id, building: byId.building, label: byId.name, also: const []);
  }
  return null;
}

/// Opens what was scanned. False when nobody knows the code.
Future<bool> openFound(BuildContext context, WidgetRef ref, String code) async {
  var f = resolve(ref.now, code);
  if (f == null) {
    try {
      final r = await ref.desk.page('/scan', {'code': code});
      if (str(r['id']).isNotEmpty) f = (kind: str(r['kind']), id: str(r['id']), building: str(r['building']), label: str(r['label']), also: strs(r['also']));
    } on NoSignal {
      f = null;
    } on Refusal {
      f = null;
    }
  }
  if (!context.mounted) return true;
  final page = f != null && f.also.isNotEmpty ? WhichAsset(f) : switch (f?.kind) {
    'asset' || 'stop' => AssetPage(f!.id),
    'job' => JobPage(f!.id),
    'plan' => PlanPage(f!.id),
    'building' => BuildingPage(f!.id),
    null => null,
    _ => f!.building.isEmpty ? null : BuildingPage(f.building),
  };
  if (page == null) return false;
  await swap<void>(context, page);
  return true;
}

/// One barcode on several assets, as after an import where a whole make shares one number: the person says which it is.
class WhichAsset extends ConsumerWidget {
  const WhichAsset(this.found, {super.key});
  final Found found;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Page_('Which one is it?', body: [
    Padding(padding: side.copyWith(top: 8), child: Stack_([
      Text('${1 + found.also.length} assets have this same code on record.', style: context.body.on(context.tone.ink2)),
      _sameCode(ref.b, found, (a) => swap<void>(context, AssetPage(a.id))),
    ])),
  ]);
}

Widget _sameCode(Book b, Found f, void Function(Asset a) pick) => Rows([for (final a in [for (final id in [f.id, ...f.also]) ?b.asset(id)]) Line(a.name, sub: [a.tag, b.building(a.building)?.name ?? '', a.place].where((x) => x.isNotEmpty).join(', '), left: const Tile(Ic.cube), onTap: () => pick(a))]);

/// The asset that was scanned, asked for when several share the code. Null when the person closes the question.
Future<Asset?> scannedAsset(BuildContext context, Book b, Found f) async => f.also.isEmpty ? b.asset(f.id) : sheet<Asset>(context, 'Which one is it?', (c) => _sameCode(b, f, (a) => leave(c, a)), sub: '${1 + f.also.length} assets have this same code on record.');

/// The camera, looking for a code. With [pick] it gives the code back; otherwise it opens what was scanned.
class ScanPage extends ConsumerStatefulWidget {
  const ScanPage({super.key, this.title = 'Scan the code on the asset', this.by = 'The code is missing or dirty', this.only, this.pick = false});
  final String title, by;

  /// Says why this code is not the right one, or null when it is.
  final String? Function(String code)? only;
  final bool pick;
  @override
  ConsumerState<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends ConsumerState<ScanPage> {
  final _c = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  final _tag = TextEditingController();
  bool _done = false;
  String? _no, _last;

  @override
  void dispose() {
    unawaited(_c.dispose());
    _tag.dispose();
    super.dispose();
  }

  Future<void> _got(String code) async {
    if (_done || code.trim().isEmpty || code == _last) return;
    _last = code;
    final no = widget.only?.call(code);
    if (no != null) {
      unawaited(HapticFeedback.heavyImpact());
      setState(() => _no = no);
      Timer(const Duration(seconds: 3), () { if (mounted) setState(() { _no = null; _last = null; }); });
      return;
    }
    _done = true;
    unawaited(HapticFeedback.mediumImpact());
    if (widget.pick || widget.only != null) return leave(context, code);
    if (await openFound(context, ref, code) || !mounted) return;
    unawaited(_c.stop());
    await swap<void>(context, UnknownCode(code));
  }

  @override
  Widget build(BuildContext context) {
    const pale = Color(0xFFC4C1B5);
    return AnnotatedRegion<SystemUiOverlayStyle>(value: bars(Tone.night), child: Scaffold(
      backgroundColor: const Color(0xFF100F0B),
      body: SafeArea(child: Column(children: [
        Row(children: [
          IconTap(Ic.x, 'Close the scanner', () => leave(context), color: Colors.white), const SizedBox(width: 4),
          Expanded(child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.b.on(Colors.white))),
          ValueListenableBuilder(valueListenable: _c, builder: (_, s, _) => s.torchState == TorchState.unavailable ? const SizedBox(width: 44) : IconTap(s.torchState == TorchState.on ? Ic.flashlightFill : Ic.flashlight, s.torchState == TorchState.on ? 'Turn the light off' : 'Turn the light on', () => _c.toggleTorch(), color: s.torchState == TorchState.on ? Tone.marker : Colors.white)),
        ]),
        Expanded(child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(child: MobileScanner(
            controller: _c, onDetect: (x) { final v = x.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull; if (v != null) unawaited(_got(v)); },
            errorBuilder: (c, e) => Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Ic.qrCode, size: 40, color: pale), const Gap(12),
              Text(e.errorCode == MobileScannerErrorCode.permissionDenied ? 'Hoistra may not use the camera. Switch it on in the settings of the phone, or type the tag.' : 'This phone gives no camera just now. Type the tag instead.', textAlign: TextAlign.center, style: context.body.on(pale)),
            ]))),
          )),
          IgnorePointer(child: CustomPaint(size: const Size(240, 240), painter: _Corners(_no == null ? Colors.white : const Color(0xFFFF8A65)))),
          if (_no != null) Positioned(left: 20, right: 20, bottom: 20, child: Semantics(liveRegion: true, child: Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xFF7A1D12), borderRadius: BorderRadius.circular(14)), child: Row(children: [const Icon(Ic.warningCircle, color: Colors.white), const SizedBox(width: 10), Expanded(child: Text(_no!, style: context.b.on(Colors.white)))])))),
        ])),
        Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 4), child: Text('Hold the code inside the corners. It works with no signal.', textAlign: TextAlign.center, style: context.t4.on(pale))),
        Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 12), child: Btn.ghost(widget.by, () { if (widget.pick || widget.only != null) { leave(context, ''); } else { swap<void>(context, const NoScan()); } }, color: Colors.white, small: false)),
      ])),
    ));
  }
}

class _Corners extends CustomPainter {
  const _Corners(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round, r = RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(22));
    for (final (x, y) in const [(0.0, 0.0), (1.0, 0.0), (0.0, 1.0), (1.0, 1.0)]) {
      canvas..save()..clipRect(Rect.fromCenter(center: Offset(x * s.width, y * s.height), width: 92, height: 92))..drawRRect(r, p)..restore();
    }
  }

  @override
  bool shouldRepaint(_Corners o) => o.color != color;
}

/// No code to scan: the tag, or the floor.
class NoScan extends ConsumerStatefulWidget {
  const NoScan({super.key});
  @override
  ConsumerState<NoScan> createState() => _NoScanState();
}

class _NoScanState extends ConsumerState<NoScan> {
  final _tag = TextEditingController();
  String? _bad;
  Future<void> _go() async {
    if (_tag.text.trim().isEmpty) return setState(() => _bad = 'Type the tag first.');
    if (!await openFound(context, ref, _tag.text.trim()) && mounted) setState(() => _bad = 'No asset has this tag. Check the letters and numbers.');
  }

  @override
  Widget build(BuildContext context) {
    final b = ref.b;
    return Page_('Find it another way', body: [
      Padding(padding: side.copyWith(top: 8), child: Fld('Type the tag', Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Inp(_tag, place: 'For example: ${b.assets.firstOrNull?.tag ?? 'CH-02'}', cap: TextCapitalization.characters, bad: _bad != null, onChanged: (_) => setState(() => _bad = null), onDone: (_) => _go())), const SizedBox(width: 10), ConstrainedBox(constraints: const BoxConstraints(minWidth: 96), child: Btn.ink('Open', _go))]), hint: 'It is printed next to the code.', error: _bad)),
      Section('Or pick the building', Rows([for (final x in b.buildings) Line(x.name, sub: 'Then the floor and the room', left: const Tile(Ic.stairs), onTap: () => swap<void>(context, BuildingPage(x.id)))])),
    ]);
  }
}

/// A code nobody has seen: link it to an asset, or add the asset.
class UnknownCode extends ConsumerWidget {
  const UnknownCode(this.code, {super.key});
  final String code;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b;
    return Moment(Ic.qrCode, 'This code is new', b.online ? 'No asset has it yet.${b.me.decides ? '' : ' A facility manager can link it.'}' : 'It is not in the list on this phone. With signal, Hoistra looks again.', mood: Mood.warn, body: [Center(child: Text(code.length > 60 ? '${code.substring(0, 60)}…' : code, textAlign: TextAlign.center, style: context.t4))], actions: [
      if (b.me.decides && b.online) Btn.main('Link it to an asset', () => swap<void>(context, LinkCode(code))),
      if (b.me.decides && b.online) Btn('Add a new asset', () => swap<void>(context, AssetForm(code: code))),
      if (!b.me.decides || !b.online) Btn.main('Scan again', () => swap<void>(context, const ScanPage())),
      Btn.ghost('Find it another way', () => swap<void>(context, const NoScan())),
    ]);
  }
}

class LinkCode extends ConsumerWidget {
  const LinkCode(this.code, {super.key});
  final String code;
  @override
  Widget build(BuildContext context, WidgetRef ref) => AssetPick('Which asset has it?', (a) async {
    await ref.desk.decide('code.link', {'id': a.id, 'code': code});
    unawaited(ref.desk.sync());
    if (context.mounted) { toast(context, 'The code opens ${a.name} from now on'); await swap<void>(context, AssetPage(a.id)); }
  });
}

/// Every asset, with a search. Used wherever one asset is chosen.
class AssetPick extends ConsumerStatefulWidget {
  const AssetPick(this.title, this.onPick, {super.key, this.at = ''});
  final String title, at;
  final Future<void> Function(Asset) onPick;
  @override
  ConsumerState<AssetPick> createState() => _AssetPickState();
}

class _AssetPickState extends ConsumerState<AssetPick> {
  final _q = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final b = ref.b, L = b.assets.where((a) => w.found('${a.name} ${a.tag} ${a.place} ${a.category} ${b.building(a.building)?.name ?? ''}', _q.text)).toList();
    return Page_(widget.title, close: true, body: const [], child: Column(children: [
      Padding(padding: side.copyWith(bottom: 8), child: Inp(_q, place: 'Name, tag or place', icon: Ic.magnifyingGlass, cap: TextCapitalization.none, onChanged: (_) => setState(() {}))),
      Expanded(child: L.isEmpty ? const Empty(Ic.cube, 'No asset like that') : ListView.builder(padding: const EdgeInsets.fromLTRB(20, 4, 20, 28), itemCount: L.length, itemBuilder: (c, i) {
        final a = L[i];
        return Padding(padding: const EdgeInsets.only(bottom: 8), child: Rows([Opt(a.name, a.id == widget.at, () => widget.onPick(a), sub: '${a.tag}, ${b.building(a.building)?.name ?? ''}${a.place.isEmpty ? '' : ', ${a.place}'}', left: Thumb(drawingFor(a.name, a.category), size: 44, hot: false))]));
      })),
    ]));
  }
}
