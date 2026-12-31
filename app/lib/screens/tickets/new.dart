import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../assets/scan.dart';
import '../files.dart';
import '../manager/approve.dart';
import '../voice.dart';
import '../work/bits.dart';
import '../work/job.dart';
import 'guess.dart';

const priorities = [('Critical', 'Somebody could be hurt, or the building cannot run', Ic.warningOctagon, Mood.risk), ('High', 'It gets worse, or many people notice', Ic.arrowUp, Mood.risk), ('Medium', 'It can wait a day or two', Ic.equals, Mood.warn), ('Low', 'Small, no hurry', Ic.arrowDown, Mood.plain)];

/// The building this person is most likely in.
String hereNow(Book b) {
  final me = b.me, on = b.running;
  if (on != null) return on.building;
  final named = b.buildings.where((x) => me.job.contains(x.name)).firstOrNull;
  if (named != null) return named.id;
  if (b.buildings.length == 1) return b.buildings.first.id;
  final L = b.jobs.where((j) => j.by.k == 'user' && j.by.id == me.id || b.mine(j) && j.status == 'progress').toList()..sort((x, y) => (y.raised ?? DateTime(2000)).compareTo(x.raised ?? DateTime(2000)));
  return L.firstOrNull?.building ?? b.jobs.where(b.mine).firstOrNull?.building ?? b.buildings.firstOrNull?.id ?? '';
}

/// A new ticket in two short pages: a photo and a few words, then the lines Hoistra filled in.
class NewTicket extends ConsumerStatefulWidget {
  const NewTicket({super.key, this.words = '', this.again, this.from, this.asset = '', this.building = '', this.place = ''});
  final String words, asset, building, place;

  /// The same fault as on this finished job.
  final Job? again;

  /// Seen while working on this job.
  final Job? from;
  @override
  ConsumerState<NewTicket> createState() => _NewTicketState();
}

class _NewTicketState extends ConsumerState<NewTicket> {
  final _id = Desk.newId();
  late final _words = TextEditingController(text: widget.words);
  final _title = TextEditingController(), _access = TextEditingController();
  final List<Rec> _photos = [];
  String _said = '', _asset = '', _building = '', _floor = '', _place = '', _pr = 'Medium', _why = '';
  bool _second = false, _fixedAsset = false, _fixedPlace = false, _fixedPr = false, _sent = false;
  String? _bad;

  @override
  void initState() {
    super.initState();
    final b = ref.now, j = widget.again, f = widget.from;
    _asset = widget.asset.isNotEmpty ? widget.asset : j?.asset ?? '';
    _fixedAsset = _asset.isNotEmpty;
    final a = b.asset(_asset);
    _building = a?.building ?? (widget.building.isNotEmpty ? widget.building : j?.building ?? f?.building ?? hereNow(b));
    _place = a?.place ?? (widget.place.isNotEmpty ? widget.place : j?.place ?? '');
    _floor = a?.floor ?? '';
    _fixedPlace = _place.isNotEmpty;
  }

  Future<bool> _leave() async {
    if (_sent || _words.text.trim() == widget.words && _photos.isEmpty) return true;
    final ok = await sure(context, 'Leave this ticket?', 'What you wrote and the photos are not kept.', 'Leave it');
    if (ok) {
      for (final f in _photos) {
        await ref.desk.dropFile(str(f['id']));
      }
    }
    return ok;
  }

  void _fill() {
    final b = ref.now, g = guess(b, _words.text, _building);
    if (!_fixedAsset) _asset = g.asset;
    if (!_fixedPr) { _pr = widget.again != null && rank[widget.again!.priority]! < rank[g.priority]! ? widget.again!.priority : g.priority; _why = g.why; }
    final a = b.asset(_asset);
    if (!_fixedPlace && a != null) { _place = a.place; _floor = a.floor; }
    if (_title.text.trim().isEmpty) _title.text = widget.again == null ? g.title : '${widget.again!.title}, again';
  }

  /// An open job on the same asset, or in the same place with the same words.
  Job? _same(Book b) {
    final T = w.plain(_title.text).split(RegExp(r'[^a-z0-9]+')).where((x) => x.length > 3).toSet();
    final L = b.jobs.where((j) => !j.over && j.status != 'check' && j.id != widget.from?.id && j.kind != 'PPM').toList();
    return L.where((j) => _asset.isNotEmpty && j.asset == _asset).firstOrNull ?? L.where((j) => _asset.isEmpty && j.building == _building && j.place.isNotEmpty && _place.isNotEmpty && j.place.split(',').first == _place.split(',').first && w.plain(j.title).split(RegExp(r'[^a-z0-9]+')).where(T.contains).length >= 2).firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final b = ref.b;
    return Page_(
      widget.again != null ? 'It is not fixed' : _second ? 'Check your ticket' : 'Raise a ticket', close: !_second, onBack: _second ? null : _leave, back: _second ? () => setState(() => _second = false) : null,
      body: [Padding(padding: side.copyWith(top: 8), child: _second ? _lines(b) : _start(b))],
      bar: ActionBar([_second ? Btn.main('Send the ticket', _send, icon: Ic.paperPlaneTilt) : Btn.main('Next', () {
        if (_words.text.trim().isEmpty) return setState(() => _bad = 'Say or type what is wrong first.');
        FocusScope.of(context).unfocus();
        setState(() { _bad = null; _fill(); _second = true; });
      })]),
    );
  }

  Widget _start(Book b) {
    final a = b.asset(_asset), old = widget.again;
    return Stack_([
      Stack_([Text(old == null ? 'What is wrong?' : 'What happens now?', style: context.tq), Text(old == null ? 'A photo and a few words. Hoistra fills in the rest, and you check it.' : 'A new ticket is raised and linked to the old one, so nobody starts from zero.', style: context.body.on(context.tone.ink2))], gap: 6),
      if (old != null) Rows([Line(old.title, sub: old.ref, left: const Tile(Ic.linkSimple), arrow: false)])
      else if (a != null) Rows([Line(a.name, sub: a.place, left: Thumb(drawingFor(a.name, a.category), size: 44), arrow: false, end: _fixedAsset && widget.asset.isEmpty ? IconTap(Ic.x, 'Another asset', () => setState(() { _asset = ''; _fixedAsset = _fixedPlace = false; })) : null)])
      else if (_fixedPlace && _place.isNotEmpty) Rows([Line(b.building(_building)?.name ?? '', sub: _place, left: const Tile(Ic.mapPin), arrow: false)]),
      AddPhotos(_photos, title: 'What is wrong', onChange: () => setState(() {}), label: 'Add a photo'),
      Fld('What is wrong', Inp(_words, lines: 4, place: b.me.desk ? 'For example: the lights in the kitchen do not come on' : 'For example: water under the pumps', bad: _bad != null, onChanged: (_) => setState(() => _bad = null)), error: _bad),
      Row(children: [
        Expanded(child: Btn('Say it', () async {
          final s = await listen_(context, hint: 'Say what you see and where you are.');
          if (s != null && s.trim().isNotEmpty && mounted) setState(() { _said = s; _words.text = [_words.text.trim(), s].where((x) => x.isNotEmpty).join(' '); _bad = null; });
        }, icon: Ic.microphone)), const SizedBox(width: 10),
        Expanded(child: Btn('Scan it', _scan, icon: Ic.qrCode)),
      ]),
    ], gap: 20);
  }

  Future<void> _scan() async {
    final r = await open<String>(context, const ScanPage(title: 'Scan the asset or the place', by: 'There is no code here', pick: true));
    if (r == null || r.isEmpty || !mounted) return;
    final b = ref.now, hit = resolve(b, r);
    if (hit == null) return toast(context, 'This code is not known yet. Say where you are instead.', mood: Mood.warn);
    final a = hit.kind == 'asset' || hit.kind == 'stop' ? await scannedAsset(context, b, hit) : null;
    if (!mounted || a == null && hit.also.isNotEmpty) return;
    setState(() {
      if (a != null) { _asset = a.id; _building = a.building; _place = a.place; _floor = a.floor; _fixedAsset = _fixedPlace = true; } else { _building = hit.building.isEmpty ? _building : hit.building; _place = hit.label; _fixedPlace = true; }
    });
  }

  Widget _lines(Book b) {
    final a = b.asset(_asset), p = priorities.firstWhere((x) => x.$1 == _pr);
    return Stack_([
      Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: context.tone.accentSoft, borderRadius: BorderRadius.circular(16)), child: Row(children: [Mark(size: 22, color: context.tone.accentText), const SizedBox(width: 10), Expanded(child: Text('Filled in from your words. Tap a line to change it.', style: context.t3))])),
      Fld('Title', Inp(_title, lines: _title.text.length > 34 ? 2 : 1, place: 'A few words', bad: _bad != null, onChanged: (_) => setState(() => _bad = null)), error: _bad),
      Rows([
        Line(b.building(_building)?.name ?? 'Choose the building', sub: _place.isEmpty ? 'Which floor or room?' : _place, left: const Tile(Ic.mapPin), onTap: () => _where(b)),
        Line(a?.name ?? 'Asset not known', sub: a?.tag ?? '${w.cap(boss(b))} can add it', left: a == null ? const Tile(Ic.cube) : Thumb(drawingFor(a.name, a.category), size: 44), onTap: () => _which(b)),
        Line(_pr, sub: _why.isEmpty ? p.$2 : _why, left: Tile(p.$3, mood: p.$4), onTap: _howBad),
      ]),
      if (_photos.isNotEmpty) AddPhotos(_photos, title: 'What is wrong', onChange: () => setState(() {})),
      if (b.me.desk) Fld('Can we go in when nobody is there?', Inp(_access, place: 'For example: yes, the key is at the front desk'), hint: 'Leave it empty if you do not know.'),
      if (_pr == 'Critical') Note('Is somebody in danger now?', mood: Mood.risk, icon: Ic.warningOctagon, text: 'Call the emergency number first. Then send this.'),
    ], gap: 20);
  }

  Future<void> _howBad() async {
    final r = await sheet<String>(context, 'How bad is it?', (c) => Rows([for (final x in priorities) Line(x.$1, sub: x.$2, left: Tile(x.$3, mood: x.$4), arrow: false, end: _pr == x.$1 ? Text('Now', style: c.t4.heavy.on(c.tone.ok)) : null, onTap: () => leave(c, x.$1))]));
    if (r != null && mounted) setState(() { _pr = r; _why = ''; _fixedPr = true; });
  }

  Future<void> _where(Book b) async {
    final r = await open<({String building, String floor, String place})>(context, PlacePage(building: _building));
    if (r == null || !mounted) return;
    setState(() { if (r.building != _building || b.asset(_asset) != null && b.asset(_asset)!.floor != r.floor) { _asset = ''; _fixedAsset = false; } _building = r.building; _floor = r.floor; _place = r.place; _fixedPlace = true; });
  }

  Future<void> _which(Book b) async {
    final L = b.assets.where((a) => a.building == _building).toList()..sort((x, y) { int n(Asset a) => a.id == _asset ? 0 : _place.isNotEmpty && a.place.split(',').first == _place.split(',').first ? 1 : 2; final c = n(x).compareTo(n(y)); return c != 0 ? c : x.name.compareTo(y.name); });
    final find = TextEditingController();
    final r = await sheet<String>(context, 'Which one is it?', (c) => StatefulBuilder(builder: (c, set) {
      final S = [for (final a in L) if (w.found('${a.name} ${a.tag} ${a.place}', find.text)) a];
      return Stack_([
        if (L.length > 8) SearchBar_(find, 'Name, number or place', (_) => set(() {})),
        Rows([Line('I do not know', sub: '${w.cap(boss(b))} can add it', left: const Tile(Ic.question), arrow: false, onTap: () => leave(c, '')), for (final a in S.take(30)) Line(a.name, sub: '${a.tag}${a.place.isEmpty ? '' : ', ${a.place}'}', left: Thumb(drawingFor(a.name, a.category), size: 44), arrow: false, end: a.id == _asset ? Icon(Ic.check, color: c.tone.ok) : null, onTap: () => leave(c, a.id))]),
      ]);
    }), sub: b.building(_building)?.name);
    if (r == null || !mounted) return;
    setState(() { _asset = r; _fixedAsset = true; final a = b.asset(r); if (a != null) { _place = a.place; _floor = a.floor; _fixedPlace = true; } });
  }

  Future<void> _send() async {
    final b = ref.now, title = _title.text.trim();
    if (title.isEmpty) return setState(() => _bad = 'Give it a title.');
    if (_building.isEmpty) return _where(b);
    final same = widget.again == null ? _same(b) : null;
    if (same != null) {
      final r = await sheet<bool>(context, 'Is it this one?', (c) => Stack_([
        Rows([JobRow(same, tag: StatusPill(same.status), sub: [if (same.by.k == 'user') 'Raised by ${same.by.id == b.me.id ? 'you' : b.name(same.by.id)}', if (same.raised != null) w.agoSay(same.raised!)].join(', '))]),
        if (same.files.where((f) => f.image).firstOrNull case final FileRef f) SizedBox(height: 160, child: PhotoTile(f, wide: true)),
      ]), sub: 'There is an open job on it already.', actions: (c) => [Btn.main('Yes, add mine to it', () => leave(c, true)), Btn('No, send mine too', () => leave(c, false))]);
      if (r == null || !mounted) return;
      if (r) {
        await ref.desk.act('ticket.same', {'id': same.id, 'title': title, 'words': _words.text.trim(), 'photos': _photos});
        _sent = true;
        if (mounted) await swap<void>(context, Moment(Ic.bell, 'You follow this job', 'Your words${_photos.isEmpty ? '' : ' and photos'} are on it. You hear when it is done.', actions: [Builder(builder: (c) => Btn.main('Open the job', () => swap<void>(c, JobPage(same.id)))), Builder(builder: (c) => Btn.ghost('Close', () => home(c)))]));
        return;
      }
    }
    final old = widget.again;
    await ref.desk.act('ticket.create', {
      'id': _id, 'title': title, 'words': [_words.text.trim(), if (old != null) 'Again: ${old.ref}, ${old.title}.'].join('\n'), if (_said.isNotEmpty) 'said': _said, if (_asset.isNotEmpty) 'asset': _asset, 'building': _building, 'place': _place, if (_floor.isNotEmpty) 'floor': _floor, 'priority': _pr, 'photos': _photos,
      if (_access.text.trim().isNotEmpty) 'access': _access.text.trim(), if (widget.from != null || old != null) 'job': (widget.from ?? old)!.id,
    });
    _sent = true;
    if (mounted) await swap<void>(context, SentPage(_id));
  }
}

/// Building, then floor, then room: the building drawn as its floors, the top one first.
class PlacePage extends ConsumerStatefulWidget {
  const PlacePage({super.key, required this.building});
  final String building;
  @override
  ConsumerState<PlacePage> createState() => _PlacePageState();
}

class _PlacePageState extends ConsumerState<PlacePage> {
  late String _b = widget.building;
  String _f = '';
  final _say = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final b = ref.b, x = b.building(_b), L = [...?x?.levels]..sort((p, q) => num_(q).compareTo(num_(p)));
    void done(String floor, String place) => leave(context, (building: _b, floor: floor, place: place));
    return Page_('Where is it?', close: true, body: [
      if (b.buildings.length > 1) Picks([for (final y in b.buildings) Pick(y.name, _b == y.id, () => setState(() { _b = y.id; _f = ''; }))], run: true),
      Padding(padding: side.copyWith(top: 16), child: Stack_([
        if (L.isEmpty) const Note('The floors of this building are not on record yet', text: 'Write the place below.')
        else Rows([for (final f in L) ...[
          Line(str(f['name']), sub: recs(f['spaces']).map((s) => str(s['name'])).take(3).join(', '), left: const Tile(Ic.stairs), arrow: false, end: Icon(_f == f['id'] ? Ic.minus : Ic.plus, size: 18, color: context.tone.muted), onTap: () => setState(() => _f = _f == f['id'] ? '' : str(f['id']))),
          if (_f == f['id']) Padding(padding: const EdgeInsets.fromLTRB(14, 4, 14, 14), child: Picks([Pick('Only the floor', false, () => done(str(f['id']), str(f['name']))), for (final s in recs(f['spaces'])) Pick(str(s['name']), false, () => done(str(f['id']), '${f['name']}, ${s['name']}'))])),
        ]]),
        Fld('Or say it in words', Inp(_say, place: 'For example: behind the bins, back yard', onDone: (_) { if (_say.text.trim().isNotEmpty) done('', _say.text.trim()); })),
        Btn('Use these words', () => _say.text.trim().isEmpty ? toast(context, 'Write where it is first.', mood: Mood.warn) : done('', _say.text.trim())),
      ], gap: 20)),
    ]);
  }

  static num num_(Rec f) => num.tryParse('${f['level']}') ?? 0;
}

class SentPage extends ConsumerWidget {
  const SentPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, mgr = b.me.decides, who = w.cap(boss(b)), waits = b.acts.any((a) => a.kind == 'ticket.create' && a.data['id'] == id && a.waits) && !b.online;
    return Moment(Ic.paperPlaneTilt, waits ? 'Your ticket is saved' : 'Your ticket is ${mgr ? 'saved' : 'sent'}', waits ? 'It is sent by itself when the signal is back.' : mgr ? 'Give it to somebody now, or later from Needs you.' : '$who approves it and picks who comes. You hear at every step.', body: [
      Shaft([ShaftItem(waits ? 'Saved on this phone' : 'Sent', sub: 'Just now', done: !waits, now: waits), ShaftItem(mgr ? 'You approve it' : '$who approves it', now: !waits), const ShaftItem('Somebody comes'), const ShaftItem('Done', sub: 'With a photo and a note')], ground: context.tone.bg),
    ], actions: [
      if (mgr && !waits) Btn.main('Give it to somebody', () => swap<void>(context, ApprovePage(id))) else Btn.main('Follow this ticket', () => swap<void>(context, JobPage(id))), Btn.ghost('Close', () => home(context)),
    ]);
  }
}
