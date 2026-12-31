import 'dart:async';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';

import '../core/words.dart' as w;
import '../ui/frame.dart';
import 'camera.dart';

/// Photos in two columns. One tap makes a photo large.
class Photos extends StatelessWidget {
  const Photos(this.files, {super.key, this.across = 2});
  final List<FileRef> files;
  final int across;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final wide = (box.maxWidth - 10 * (across - 1)) / across;
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final f in files) SizedBox(width: files.length == 1 && across == 2 ? box.maxWidth : wide, child: PhotoTile(f, wide: files.length == 1 && across == 2)),
    ]);
  });
}

class PhotoTile extends StatelessWidget {
  const PhotoTile(this.f, {super.key, this.wide = false, this.onRemove});
  final FileRef f;
  final bool wide;
  final VoidCallback? onRemove;
  @override
  Widget build(BuildContext context) {
    final t = context.tone, say = [if (f.title.isNotEmpty) f.title, if (f.at != null) w.stamp(f.at!)].join(', ');
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: wide ? 16 / 9 : 4 / 3,
        child: Stack(fit: StackFit.expand, children: [
          if (f.image) FileImage_(f.id, f.name) else Container(color: t.sunk, child: Icon(f.video ? Ic.videoCamera : f.sound ? Ic.speakerHigh : Ic.fileText, color: t.ink2, size: 28)),
          if (say.isNotEmpty) Align(alignment: Alignment.bottomLeft, child: Container(width: double.infinity, padding: const EdgeInsets.fromLTRB(10, 14, 10, 7), decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0xB3000000)])), child: Text(say, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t5.mid.on(Colors.white)))),
          Consumer(builder: (context, ref, _) => Tap(onTap: () => openFile(context, ref, f), label: 'Photo${say.isEmpty ? '' : ', $say'}', color: Colors.black26, child: const SizedBox.expand())),
          if (onRemove != null) Positioned(top: 4, right: 4, child: Material(color: const Color(0x99000000), shape: const CircleBorder(), child: Tap(onTap: onRemove, radius: 20, label: 'Remove the photo', child: const SizedBox(width: 40, height: 40, child: Icon(Ic.trash, size: 18, color: Colors.white))))),
        ]),
      ),
    );
  }
}

/// Photos that are being gathered for one answer, with a tile that opens the camera.
class AddPhotos extends ConsumerWidget {
  const AddPhotos(this.files, {super.key, required this.title, required this.onChange, this.label, this.many = true});
  final List<Rec> files;
  final String title;
  final String? label;
  final VoidCallback onChange;
  final bool many;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tone;
    Future<void> add() async {
      files.addAll(await takePhotos(context, title: title));
      onChange();
    }

    final tile = Material(
      color: t.surface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: t.field)),
      child: Tap(onTap: add, radius: 12, child: Center(child: Padding(padding: const EdgeInsets.all(8), child: files.isEmpty
          ? Row(mainAxisSize: MainAxisSize.min, children: [Icon(Ic.camera, size: 22, color: t.accentText), const SizedBox(width: 8), Flexible(child: Text(label ?? 'Take a photo', style: context.b.on(t.accentText)))])
          : Column(mainAxisSize: MainAxisSize.min, children: [Icon(Ic.camera, size: 22, color: t.accentText), const Gap(4), Text('Add more', style: context.t4.heavy.on(t.accentText))])))),
    );
    if (files.isEmpty) return SizedBox(height: 72, child: tile);
    return LayoutBuilder(builder: (context, box) {
      final wide = (box.maxWidth - 10) / 2;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final f in files.toList()) SizedBox(width: wide, child: PhotoTile(FileRef(f), onRemove: () { files.remove(f); unawaited(ref.desk.dropFile(str(f['id']))); onChange(); })),
        if (many) SizedBox(width: wide, height: wide * 3 / 4, child: tile),
      ]);
    });
  }
}

/// Shows a photo or a PDF inside the app, and hands other papers to the phone.
Future<void> openFile(BuildContext context, WidgetRef ref, FileRef f) async {
  if (f.image) return open<void>(context, PhotoView(f));
  if (f.ext == 'pdf') return open<void>(context, PdfPage(f));
  try {
    final file = await ref.desk.file(f.id, f.name);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, name: f.name)]));
  } on NoSignal catch (e) {
    if (context.mounted) toast(context, e.say, mood: Mood.warn);
  } on Refusal catch (e) {
    if (context.mounted) toast(context, e.say, mood: Mood.warn);
  }
}

class PhotoView extends ConsumerWidget {
  const PhotoView(this.f, {super.key});
  final FileRef f;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    backgroundColor: const Color(0xFF100F0B),
    body: SafeArea(child: Column(children: [
      Row(children: [IconTap(Ic.x, 'Close the photo', () => leave(context), color: Colors.white), const SizedBox(width: 4), Expanded(child: Text(f.title.isEmpty ? 'Photo' : f.title, style: context.b.on(Colors.white)))]),
      Expanded(child: InteractiveViewer(maxScale: 6, child: Theme(data: themeOf(Tone.night), child: FileImage_(f.id, f.name, fit: BoxFit.contain)))),
      Padding(padding: const EdgeInsets.all(16), child: Text([if (f.by.isNotEmpty) ref.now.name(f.by), if (f.at != null) '${w.near(f.at!)} at ${w.hm(f.at!)}', 'Move two fingers apart to see more'].join('. '), textAlign: TextAlign.center, style: context.t4.on(const Color(0xFFC4C1B5)))),
    ])),
  );
}

class PdfPage extends ConsumerStatefulWidget {
  const PdfPage(this.f, {super.key});
  final FileRef f;
  @override
  ConsumerState<PdfPage> createState() => _PdfPageState();
}

class _PdfPageState extends ConsumerState<PdfPage> {
  File? _file;
  String? _bad;
  @override
  void initState() {
    super.initState();
    unawaited(_get());
  }

  Future<void> _get() async {
    setState(() => _bad = null);
    try {
      final f = await ref.desk.file(widget.f.id, widget.f.name);
      if (mounted) setState(() => _file = f);
    } on NoSignal catch (e) {
      if (mounted) setState(() => _bad = e.say);
    } on Refusal catch (e) {
      if (mounted) setState(() => _bad = e.say);
    }
  }

  @override
  Widget build(BuildContext context) => Page_(
    widget.f.title.isEmpty ? widget.f.name : widget.f.title, body: const [],
    right: [if (_file != null) IconTap(Ic.shareNetwork, 'Send it', () => SharePlus.instance.share(ShareParams(files: [XFile(_file!.path, name: widget.f.name)])))],
    child: _bad != null ? Empty(Ic.cloudSlash, 'This paper does not open', text: _bad, action: Btn('Try again', _get, small: true)) : _file == null ? const Center(child: Dots()) : PdfViewer.file(_file!.path, params: PdfViewerParams(backgroundColor: context.tone.sunk)),
  );
}

/// Papers and photos of one job, and the ones of its asset.
class JobFiles extends ConsumerWidget {
  const JobFiles(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = ref.watch(book.select((b) => b.job(id)));
    if (j == null || !j.full) return Loaded('/jobs/$id', (c, r, _) => _page(c, ref, Job(r)), page: 'Files');
    return _page(context, ref, j);
  }

  Widget _page(BuildContext context, WidgetRef ref, Job j) {
    final permit = j.checks.where((c) => c.key == 'permit' && c.stop).firstOrNull;
    final pics = j.files.where((f) => f.image && !f.kind.startsWith('wo:')).toList(), papers = j.files.where((f) => !f.image || f.kind.startsWith('wo:')).toList();
    Line line(FileRef f) => Line(f.title.isEmpty ? f.name : f.title, sub: [if (f.by.isNotEmpty) ref.now.name(f.by), if (f.at != null) w.stamp(f.at!)].join(', '), left: Tile(f.ext == 'pdf' ? Ic.filePdf : f.image ? Ic.image : Ic.fileText, mood: f.ext == 'pdf' ? Mood.accent : Mood.plain), onTap: () => openFile(context, ref, f));
    return Page_('Files', sub: j.ref, not: j.id, body: [
      Padding(padding: side.copyWith(top: 8), child: Stack_([
        if (permit != null) Note(permit.head, mood: Mood.risk, icon: Ic.fileText, text: 'The job cannot start without it.', extra: Align(alignment: Alignment.centerLeft, child: Transform.translate(offset: const Offset(-14, 0), child: Btn.ghost('Add it now', () => addPaper(context, ref, j, 'permit', str(permit.m['permit'])))))),
        if (papers.isNotEmpty) Rows([for (final f in papers) line(f)]),
        if (j.docs.isNotEmpty) Rows([for (final f in j.docs) line(f)]),
        if (papers.isEmpty && pics.isEmpty && j.docs.isEmpty) const Empty(Ic.paperclip, 'No photos or papers yet'),
      ])),
      if (pics.isNotEmpty) Section('Photos', Photos(pics), n: pics.length),
      if (j.active && !ref.now.me.viewer) Padding(padding: side.copyWith(top: 20), child: Btn('Add a photo or paper', () => addPaper(context, ref, j, '', ''), icon: Ic.plus)),
    ]);
  }
}

/// Puts a photo or a paper on a job. A permit also clears its start check.
Future<bool> addPaper(BuildContext context, WidgetRef ref, Job j, String kind, String name) async {
  final f = await takePhotos(context, title: name.isEmpty ? 'Photo' : name, papers: true);
  if (f.isEmpty) return false;
  if (kind == 'permit') {
    await ref.desk.act('job.paper', {'id': j.id, 'files': f, 'kind': 'permit', 'name': name.isEmpty ? 'Permit' : name});
  } else {
    await ref.desk.act('job.message', {'id': j.id, 'text': '', 'files': f});
  }
  if (context.mounted) toast(context, kind == 'permit' ? '${name.isEmpty ? 'The permit' : name} is on the job' : 'Added to the job');
  return true;
}

/// Photos from the phone's own gallery, or a paper from its files.
Future<List<Rec>> fromPhone(WidgetRef ref, String title, {int most = 10}) async {
  final got = await ImagePicker().pickMultiImage(maxWidth: 2400, maxHeight: 2400, imageQuality: 85, limit: most < 2 ? null : most);
  return [for (final x in got.take(most)) await ref.desk.addFile(File(x.path), title: title)];
}
