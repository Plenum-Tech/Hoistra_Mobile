import 'package:flutter/services.dart';

import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../assets/asset.dart';
import '../camera.dart';
import '../files.dart';
import '../tickets/new.dart';
import '../voice.dart';
import '../work/bits.dart';
import '../work/job.dart';
import 'tags.dart';

/// Messages under each other, the newest at the bottom.
class Talk_ extends ConsumerWidget {
  const Talk_(this.messages, {super.key, this.group = false, this.readBy, this.job = '', this.controller});
  final List<Msg> messages;

  /// Shows who wrote each message.
  final bool group;

  /// When the other person last read this.
  final DateTime? readBy;
  final String job;
  final ScrollController? controller;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.b.me.id, L = messages.reversed.toList();
    final lastMine = L.where((m) => m.by == me).firstOrNull;
    return ListView.builder(
      reverse: true, controller: controller, padding: const EdgeInsets.fromLTRB(16, 16, 16, 12), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, itemCount: L.length,
      itemBuilder: (c, i) {
        final m = L[i], before = i + 1 < L.length ? L[i + 1] : null, day = before == null || w.dayOf(before.at) != w.dayOf(m.at), same = !day && before.by == m.by && m.at.difference(before.at).inMinutes < 5;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (day) Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text(w.cap(w.near(m.at)), textAlign: TextAlign.center, style: context.t5)),
          Padding(padding: EdgeInsets.only(top: same ? 3 : 10), child: Bubble(m, name: group && !same, onTap: () => useMessage(context, ref, m, job))),
          if (m.id == lastMine?.id) Padding(padding: const EdgeInsets.only(top: 3, right: 4), child: Text(m.waiting ? 'Waiting for signal' : readBy != null && !readBy!.isBefore(m.at) ? 'Read' : 'Sent', textAlign: TextAlign.right, style: context.t5)),
        ]);
      },
    );
  }
}

class Bubble extends ConsumerWidget {
  const Bubble(this.m, {super.key, this.name = false, this.onTap});
  final Msg m;
  final bool name;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, t = context.tone, mine = m.by == b.me.id, ink = mine ? t.onInk : t.text, pics = m.files.where((f) => f.image).toList(), papers = m.files.where((f) => !f.image).toList();
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
        child: Material(
          color: mine ? t.inkBtn : t.sunk, borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onLongPress: onTap, onTap: onTap, borderRadius: BorderRadius.circular(18),
            child: Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 9), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (name && !mine) Padding(padding: const EdgeInsets.only(bottom: 2), child: Text(b.name(m.by), style: context.t4.heavy.on(ink))),
              if (pics.isNotEmpty) Padding(padding: EdgeInsets.only(bottom: m.text.isEmpty ? 4 : 8, top: 2), child: SizedBox(width: 240, child: Photos(pics))),
              for (final f in papers) Tap(onTap: () => openFile(context, ref, f), child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(f.ext == 'pdf' ? Ic.filePdf : f.sound ? Ic.speakerHigh : Ic.fileText, size: 20, color: ink), const SizedBox(width: 8), Flexible(child: Text(f.title.isEmpty ? f.name : f.title, style: context.t3.heavy.on(ink)))]))),
              if (m.text.isNotEmpty) Tagged(m, context.body.on(ink)),
              for (final j in {for (final j in tagsOf(b, m).values) j.id: j}.values.take(3)) TagCard(j),
              for (final r in m.refs) RefCard(r),
              if (m.ticket.isNotEmpty) Tap(onTap: () => open<void>(context, JobPage(m.ticket)), child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Ic.clipboardText, size: 18, color: ink), const SizedBox(width: 6), Text('A ticket was made from this', style: context.t4.heavy.on(ink))]))),
              const Gap(3), Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: Text(m.share && !b.guests.containsKey(m.by) ? '${w.hm(m.at)}, the vendor reads this' : w.hm(m.at), style: context.t5.nums.on(ink.withValues(alpha: .72)))), if (m.waiting) Padding(padding: const EdgeInsets.only(left: 5), child: Icon(Ic.cloudArrowUp, size: 14, color: ink.withValues(alpha: .72)))]),
            ])),
          ),
        ),
      ),
    );
  }
}

/// A job or an asset that was sent in a message.
class RefCard extends ConsumerWidget {
  const RefCard(this.r, {super.key});
  final Rec r;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, id = str(r['id']), j = r['k'] == 'job' ? b.job(id) : null, a = r['k'] == 'asset' ? b.asset(id) : null, t = context.tone;
    if (j != null) return TagCard(j);
    return Padding(padding: const EdgeInsets.only(top: 6, bottom: 2), child: Material(color: t.surface, borderRadius: BorderRadius.circular(12), child: InkWell(
      borderRadius: BorderRadius.circular(12), onTap: () => open<void>(context, r['k'] == 'asset' ? AssetPage(id) : JobPage(id)),
      child: Padding(padding: const EdgeInsets.all(10), child: Row(mainAxisSize: MainAxisSize.min, children: [
        Thumb(a != null ? drawingFor(a.name, a.category) : 'panel', size: 40, hot: false), const SizedBox(width: 10),
        Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(a?.name ?? (r['k'] == 'asset' ? 'An asset' : 'A work order'), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t3.heavy.on(t.text)), Text(a?.tag ?? 'Tap to open', style: context.t5)])),
      ])),
    )));
  }
}

/// What one message can become.
Future<void> useMessage(BuildContext context, WidgetRef ref, Msg m, String job) async {
  final b = ref.now;
  void then(BuildContext c, void Function() go) { leave(c); go(); }
  await sheet<void>(context, 'Use this message', (c) => Stack_([
    if (m.text.isNotEmpty) Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: context.tone.sunk, borderRadius: BorderRadius.circular(16)), child: Text(m.text, maxLines: 5, overflow: TextOverflow.ellipsis, style: context.body)),
    Rows([
      if (!b.me.viewer) Line('Make a ticket from it', left: const Tile(Ic.plus, mood: Mood.accent), onTap: () => then(c, () => open<void>(context, NewTicket(words: m.text, building: b.job(job)?.building ?? '')))),
      if (!b.me.viewer && !b.me.desk) Line('Add it to a job', left: const Tile(Ic.paperclip), onTap: () => then(c, () => _toJob(context, ref, m))),
      if (m.text.isNotEmpty) Line('Copy the text', left: const Tile(Ic.copy), arrow: false, onTap: () => then(c, () async { await Clipboard.setData(ClipboardData(text: m.text)); if (context.mounted) toast(context, 'Copied'); })),
    ]),
  ]));
}

Future<void> _toJob(BuildContext context, WidgetRef ref, Msg m) async {
  final id = await pickRef(context, ref, 'job');
  if (id == null) return;
  await ref.desk.act('job.message', {'id': id, 'text': '${ref.now.name(m.by, you: false)}: ${m.text}', 'files': [for (final f in m.files) f.m]});
  if (context.mounted) toast(context, 'Added to ${ref.now.job(id)?.ref ?? 'the job'}');
}

Future<String?> pickRef(BuildContext context, WidgetRef ref, String kind) {
  final b = ref.now;
  if (kind == 'job') {
    final L = b.jobs.where((j) => j.active).toList()..sort((x, y) { final a = b.mine(x) ? 0 : 1, c = b.mine(y) ? 0 : 1; return a != c ? a - c : byNeed(x, y); });
    return sheet<String>(context, 'Which job?', (c) => Rows([for (final j in L.take(12)) Line(j.title, sub: j.ref, left: Thumb(thumbOf(j), size: 44), arrow: false, onTap: () => leave(c, j.id))]));
  }
  final ids = {...seenAssets.value, for (final j in b.jobs.where(b.mine)) j.asset, for (final a in b.assets.take(8)) a.id};
  return sheet<String>(context, 'Which asset?', (c) => Rows([for (final a in [for (final i in ids) ?b.asset(i)].take(10)) Line(a.name, sub: '${a.tag}${a.place.isEmpty ? '' : ', ${a.place}'}', left: Thumb(drawingFor(a.name, a.category), size: 44, hot: false), arrow: false, onTap: () => leave(c, a.id))]));
}

typedef Sent = Future<void> Function(String text, List<Rec> files, List<Rec> refs);

/// The line at the bottom where a person writes, speaks, or adds a photo.
class Composer extends ConsumerStatefulWidget {
  const Composer(this.place, this.onSend, {super.key, this.top, this.quick = const [], this.add = true, this.busy = false, this.focus});
  final String place;
  final Sent onSend;

  /// Something above the line, for example who will read it.
  final Widget? top;
  final List<String> quick;
  final bool add, busy;
  final FocusNode? focus;
  @override
  ConsumerState<Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<Composer> {
  final _c = TextEditingController();
  final List<Rec> _refs = [];
  late final _own = FocusNode();
  FocusNode get _f => widget.focus ?? _own;
  @override
  void dispose() {
    _c.dispose();
    _own.dispose();
    super.dispose();
  }

  Future<void> _go([List<Rec> files = const []]) async {
    final s = _c.text.trim(), r = [..._refs];
    if (s.isEmpty && files.isEmpty && r.isEmpty || widget.busy) return;
    _c.clear();
    setState(_refs.clear);
    await widget.onSend(s, files, r);
  }

  /// Puts the number of the work order in place of what was written after the @.
  void _tag(Job j) {
    final v = _c.value, end = v.selection.isValid ? v.selection.end : v.text.length, from = v.text.substring(0, end).lastIndexOf('@'), after = v.text.substring(end), s = '@${tagName(ref.now, j)} ';
    _c.value = TextEditingValue(text: v.text.substring(0, from) + s + after.trimLeft(), selection: TextSelection.collapsed(offset: from + s.length));
    _f.requestFocus();
  }

  /// Begins a tag where the cursor is.
  void _at() {
    final v = _c.value, end = v.selection.isValid ? v.selection.end : v.text.length, before = v.text.substring(0, end), s = before.isEmpty || before.endsWith(' ') || before.endsWith('\n') ? '@' : ' @';
    _c.value = TextEditingValue(text: before + s + v.text.substring(end), selection: TextSelection.collapsed(offset: end + s.length));
    _f.requestFocus();
  }

  Future<void> _add() async {
    final k = await sheet<String>(context, 'Add to the message', (c) => Rows([
      Line('Take a photo', left: const Tile(Ic.camera, mood: Mood.accent), onTap: () => leave(c, 'photo')), Line('Choose from this phone', left: const Tile(Ic.images), onTap: () => leave(c, 'gallery')),
      Line('A work order', sub: 'Or type @ and its number or name', left: const Tile(Ic.clipboardText), onTap: () => leave(c, 'job')), Line('An asset', left: const Tile(Ic.cube), onTap: () => leave(c, 'asset')),
    ]));
    if (k == null || !mounted) return;
    if (k == 'job') return _at();
    if (k == 'photo' || k == 'gallery') {
      final f = k == 'photo' ? await takePhotos(context, title: 'Photo') : await fromPhone(ref, 'Photo');
      if (f.isNotEmpty) await _go(f);
      return;
    }
    final id = await pickRef(context, ref, k);
    if (id != null && mounted) setState(() => _refs.add({'k': k, 'id': id}));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Container(
      decoration: BoxDecoration(color: t.bg, border: Border(top: BorderSide(color: t.divider))),
      padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + (MediaQuery.viewInsetsOf(context).bottom > 0 ? 0 : MediaQuery.paddingOf(context).bottom)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.top != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: widget.top),
        if (widget.quick.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [for (final q in widget.quick) Padding(padding: const EdgeInsets.only(right: 8), child: Pick(q, false, () { _c.text = q; _c.selection = TextSelection.collapsed(offset: q.length); }))]))),
        if (widget.add) ListenableBuilder(listenable: _c, builder: (_, _) { final q = naming(_c.value, ref.b); return q == null ? const SizedBox.shrink() : TagPicker(q, _tag); }),
        if (_refs.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [for (final r in _refs) Flexible(child: Padding(padding: const EdgeInsets.only(right: 8), child: RefCard(r))), IconTap(Ic.x, 'Take it off', () => setState(_refs.clear), size: 18)])),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (widget.add) Padding(padding: const EdgeInsets.only(right: 4, bottom: 4), child: IconTap(Ic.plus, 'Add a photo, a work order or an asset', _add)),
          Expanded(child: TextField(
            controller: _c, focusNode: _f, minLines: 1, maxLines: 5, textCapitalization: TextCapitalization.sentences, style: context.body, cursorColor: t.accentBtn,
            decoration: InputDecoration(
              hintText: widget.place, hintStyle: context.body.on(t.muted), filled: true, fillColor: t.surface, isDense: true, contentPadding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
              suffixIcon: IconTap(Ic.microphone, 'Say it', () async { final s = await listen_(context); if (s != null && s.trim().isNotEmpty) _c.text = '${_c.text} ${w.cap(s.trim())}'.trim(); }, size: 20),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: t.field)), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: t.accentBtn, width: 2)),
            ),
          )),
          const SizedBox(width: 8),
          ListenableBuilder(listenable: _c, builder: (_, _) {
            final can = (_c.text.trim().isNotEmpty || _refs.isNotEmpty) && !widget.busy;
            return Semantics(button: true, enabled: can, label: 'Send', excludeSemantics: true, onTap: can ? _go : null, child: Material(color: can ? t.accentBtn : t.sunk, shape: const CircleBorder(), child: InkWell(customBorder: const CircleBorder(), onTap: can ? _go : null, child: SizedBox(width: 48, height: 48, child: Icon(Ic.paperPlaneTiltFill, size: 21, color: can ? Colors.white : t.muted)))));
          }),
        ]),
      ]),
    );
  }
}
