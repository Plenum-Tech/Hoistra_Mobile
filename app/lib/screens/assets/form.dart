import 'dart:async';

import '../../ui/frame.dart';
import '../files.dart';
import 'asset.dart';
import 'scan.dart';

/// A new asset, or the facts of one: for facility managers.
class AssetForm extends ConsumerStatefulWidget {
  const AssetForm({super.key, this.asset, this.more, this.code = ''});
  final Asset? asset;
  final Rec? more;
  final String code;
  @override
  ConsumerState<AssetForm> createState() => _AssetFormState();
}

class _AssetFormState extends ConsumerState<AssetForm> {
  late final Asset? _a = widget.asset;
  late final _f = {
    'name': TextEditingController(text: _a?.name), 'tag': TextEditingController(text: _a?.tag), 'manufacturer': TextEditingController(text: str(widget.more?['maker'])),
    'model': TextEditingController(text: str(widget.more?['model'])), 'serial': TextEditingController(text: str(widget.more?['serial'])),
  };
  late String _building = _a?.building ?? (ref.read(book).buildings.length == 1 ? ref.read(book).buildings.first.id : ''), _cat = _a?.category ?? '', _place = _a?.place.split(', ').last ?? '', _code = widget.code;
  late final String _was = _place;
  final List<Rec> _photo = [];
  Map<String, String> _bad = {};

  @override
  void dispose() {
    for (final c in _f.values) { c.dispose(); }
    super.dispose();
  }

  Future<void> _save() async {
    final bad = {if (_f['name']!.text.trim().isEmpty) 'name': 'Give it a name.', if (_building.isEmpty) 'building': 'Choose the building.'};
    if (bad.isNotEmpty) return setState(() => _bad = bad);
    final r = await ref.desk.decide('asset.save', {
      if (_a != null) 'id': _a.id,
      // Without the asset's full page the three facts of its name plate are not known here, so they are not sent: empty would erase them.
      for (final e in _f.entries) if (_a == null || widget.more != null || !const {'manufacturer', 'model', 'serial'}.contains(e.key)) e.key: e.value.text.trim(),
      'category': _cat, 'building': _building, if (_a == null || _place != _was || _building != _a.building) 'location': _place,
       if (_photo.isNotEmpty) 'photo': _photo.first, if (_code.isNotEmpty) 'code': _code});
    await ref.desk.sync();
    if (!mounted) return;
    toast(context, _a == null ? 'Added. Everybody can find it now.' : 'Saved');
    if (_a == null) { await swap<void>(context, AssetPage(str(r['id']))); } else { leave(context); }
  }

  @override
  Widget build(BuildContext context) {
    final b = ref.b, x = b.building(_building), cats = {for (final a in b.assets) if (a.category.isNotEmpty) a.category}.toList()..sort(), rooms = {for (final l in x?.levels ?? const <Rec>[]) for (final s in recs(l['spaces'])) str(s['name'])}.toList();
    Widget field(String k, String label, String place, {TextCapitalization cap = TextCapitalization.sentences}) => Fld(label, Inp(_f[k]!, place: place, bad: _bad[k] != null, cap: cap, onChanged: (_) { if (_bad.isNotEmpty) setState(() => _bad = {}); }), error: _bad[k]);
    return Page_(_a == null ? 'Add an asset' : 'Change the facts', sub: _a?.name, close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      if (_a == null) AddPhotos(_photo, title: 'The new asset', onChange: () => setState(() {}), label: 'Take a photo of it', many: false),
      field('name', 'Name', 'For example: Chiller 2'),
      field('tag', 'Tag', 'For example: CH-02', cap: TextCapitalization.characters),
      if (cats.isNotEmpty) Fld('Kind', Picks([for (final c in cats) Pick(c, _cat == c, () => setState(() => _cat = _cat == c ? '' : c))])),
      Fld('Building', Picks([for (final y in b.buildings) Pick(y.name, _building == y.id, () => setState(() { _building = y.id; _place = ''; _bad = {}; }))]), error: _bad['building']),
      if (rooms.isNotEmpty) Fld('Room', Picks([for (final s in rooms) Pick(s, _place == s, () => setState(() => _place = _place == s ? '' : s))])),
      field('manufacturer', 'Maker', 'On the name plate'), field('model', 'Model', 'On the name plate'), field('serial', 'Serial number', 'On the name plate', cap: TextCapitalization.characters),
      Fld('Code', Rows([Line(_code.isEmpty ? 'Scan the code on it' : 'A code is linked', sub: _code.isEmpty ? 'So that a scan opens this asset' : _code, left: Tile(Ic.qrCode, mood: _code.isEmpty ? Mood.plain : Mood.ok), onTap: () async {
        final r = await open<String>(context, const ScanPage(title: 'Scan the code on the asset', by: 'There is no code here', pick: true));
        if (r == null || r.isEmpty || !mounted) return;
        final hit = resolve(ref.now, r);
        if (hit != null && ![hit.id, ...hit.also].contains(_a?.id)) return toast(this.context, 'This code is on ${hit.label} already.', mood: Mood.warn);
        setState(() => _code = r);
      })])),
    ], gap: 20))], bar: ActionBar([Btn.main(_a == null ? 'Add the asset' : 'Save', _save)]));
  }
}
