import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';

import '../ui/frame.dart';
import 'files.dart';

/// Opens the camera inside the app. The answer: the photos, already saved on this phone and in the list to send.
Future<List<Rec>> takePhotos(BuildContext context, {required String title, int most = 10, bool papers = false}) async => await Navigator.of(context, rootNavigator: true).push<List<Rec>>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => CameraPage(title, most: most, papers: papers))) ?? const [];

class CameraPage extends ConsumerStatefulWidget {
  const CameraPage(this.title, {super.key, this.most = 10, this.papers = false});
  final String title;
  final int most;
  final bool papers;
  @override
  ConsumerState<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends ConsumerState<CameraPage> with WidgetsBindingObserver {
  CameraController? _c;
  String? _none;
  bool _light = false, _busy = false, _used = false;
  bool _opening = false, _away = false; // the question "may Hoistra use the camera?" also makes the app inactive for a moment, but not away
  File? _dark; // a photo nobody could read: asked about first
  final List<Rec> _took = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_c?.dispose());
    if (!_used) {
      for (final f in _took) {
        unawaited(_desk.dropFile(str(f['id'])));
      }
    }
    super.dispose();
  }

  late final Desk _desk = ref.desk;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _away = true;
    if (state == AppLifecycleState.inactive) {
      final c = _c;
      if (c == null) return;
      setState(() => _c = null);
      unawaited(c.dispose());
    } else if (state == AppLifecycleState.resumed && _c == null && (_none == null || _away)) {
      _away = false;
      setState(() => _none = null);
      unawaited(_open());
    }
  }

  Future<void> _open() async {
    _desk;
    if (_opening) return;
    _opening = true;
    try {
      final all = await availableCameras();
      final back = all.where((x) => x.lensDirection == CameraLensDirection.back).firstOrNull ?? all.firstOrNull;
      if (back == null) throw CameraException('none', '');
      final c = CameraController(back, ResolutionPreset.veryHigh, enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await c.initialize();
      if (!mounted) return unawaited(c.dispose());
      await c.setFlashMode(_light ? FlashMode.torch : FlashMode.off).catchError((_) => _light = false); // a phone without a light still takes photos
      if (!mounted) return unawaited(c.dispose());
      setState(() { _c = c; _none = null; });
    } on CameraException catch (e) {
      if (mounted) setState(() => _none = e.code.startsWith('CameraAccess') ? 'Hoistra may not use the camera. Switch it on in the settings of the phone.' : 'This phone gives no camera just now.');
    } on MissingPluginException {
      if (mounted) setState(() => _none = 'This phone gives no camera just now.');
    } finally {
      _opening = false;
    }
  }

  Future<void> _torch() async {
    setState(() => _light = !_light);
    try {
      await _c?.setFlashMode(_light ? FlashMode.torch : FlashMode.off);
    } on CameraException {
      if (mounted) setState(() => _light = false);
    }
  }

  Future<void> _shoot() async {
    final c = _c;
    if (c == null || _busy || c.value.isTakingPicture) return;
    setState(() => _busy = true);
    unawaited(HapticFeedback.mediumImpact());
    try {
      final f = File((await c.takePicture()).path);
      if (!_light && await tooDark(f)) {
        if (mounted) setState(() => _dark = f);
      } else {
        await _keep(f);
      }
    } on CameraException {
      if (mounted) toast(context, 'That photo did not work. Take it again.', mood: Mood.warn);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _keep(File f) async {
    final r = await _desk.addFile(f, title: widget.title, move: true);
    if (!mounted) return;
    setState(() { _took.add(r); _dark = null; });
    if (_took.length >= widget.most) _done();
  }

  Future<void> _gallery() async {
    final L = await fromPhone(ref, widget.title, most: widget.most - _took.length);
    if (mounted && L.isNotEmpty) setState(() => _took.addAll(L));
  }

  void _done() {
    _used = true;
    leave(context, _took);
  }

  @override
  Widget build(BuildContext context) {
    final c = _c, n = _took.length;
    const pale = Color(0xFFC4C1B5);
    if (_dark != null) {
      return _frame([
        _head('Too dark to use'),
        Expanded(child: Image.file(_dark!, fit: BoxFit.contain, width: double.infinity)),
        Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 12), child: Stack_([
          Text('Nobody could tell anything from this. Turn the light on and take it again.', style: context.body.on(pale)),
          Btn.main('Take it again, light on', () async { setState(() { _dark = null; _light = false; }); await _torch(); }, icon: Ic.flashlight),
          Btn.ghost('Use it anyway', () => _keep(_dark!), color: Colors.white, small: false),
        ])),
      ]);
    }
    return _frame([
      _head(widget.title),
      Expanded(child: ClipRect(child: _none != null
          ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Ic.camera, size: 40, color: pale), const Gap(12), Text(_none!, textAlign: TextAlign.center, style: context.body.on(pale)), const Gap(20), Btn('Choose from the phone', _gallery, icon: Ic.images)])))
          : c == null || !c.value.isInitialized
          ? const Center(child: Dots())
          : FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge, child: SizedBox(width: c.value.previewSize!.height, height: c.value.previewSize!.width, child: CameraPreview(c))))),
      if (n > 0) SizedBox(height: 76, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 10, 16, 0), children: [
        for (final f in _took.reversed) Padding(padding: const EdgeInsets.only(right: 8), child: SizedBox(width: 66, height: 66, child: Stack(children: [
          Positioned.fill(child: ClipRRect(borderRadius: BorderRadius.circular(10), child: FileImage_(str(f['id']), str(f['name']), small: true))),
          Positioned(top: 0, right: 0, child: Tap(onTap: () { setState(() => _took.remove(f)); unawaited(_desk.dropFile(str(f['id']))); }, label: 'Delete this photo', radius: 12, child: Container(width: 26, height: 26, decoration: const BoxDecoration(color: Color(0xB3000000), borderRadius: BorderRadius.only(bottomLeft: Radius.circular(10), topRight: Radius.circular(10))), child: const Icon(Ic.x, size: 14, color: Colors.white)))),
        ]))),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(24, 14, 24, 6), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        IconTap(Ic.images, 'Choose from the phone', _gallery, color: Colors.white, size: 28),
        Semantics(button: true, label: 'Take the photo', excludeSemantics: true, onTap: _shoot, child: GestureDetector(onTap: _shoot, child: AnimatedContainer(duration: const Duration(milliseconds: 90), width: 74, height: 74, padding: EdgeInsets.all(_busy ? 10 : 5), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: c == null ? .4 : 1), width: 4)), child: DecoratedBox(decoration: BoxDecoration(color: Colors.white.withValues(alpha: c == null ? .3 : 1), shape: BoxShape.circle))))),
        IconTap(_light ? Ic.flashlightFill : Ic.flashlight, _light ? 'Turn the light off' : 'Turn the light on', c == null ? null : _torch, color: _light ? Tone.marker : Colors.white, size: 28),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 10), child: n > 0 ? SizedBox(width: double.infinity, child: Btn.main('Use ${n == 1 ? '1 photo' : '$n photos'}', _done, icon: Ic.check)) : Text(widget.papers ? 'All four corners in the picture' : ref.watch(book.select((b) => b.running != null)) ? 'You stay in the job. The timer is running.' : 'Take as many as you need', style: context.t4.on(pale))),
    ]);
  }

  Widget _frame(List<Widget> x) => AnnotatedRegion<SystemUiOverlayStyle>(value: bars(Tone.night), child: Scaffold(backgroundColor: const Color(0xFF100F0B), body: SafeArea(child: Column(children: x))));
  Widget _head(String t) => Row(children: [IconTap(Ic.x, 'Close the camera', () => leave(context), color: Colors.white), const SizedBox(width: 4), Expanded(child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.b.on(Colors.white)))]);
}

/// Almost black: the mean brightness of a small copy of the photo.
Future<bool> tooDark(File f) async {
  try {
    final codec = await ui.instantiateImageCodec(await f.readAsBytes(), targetWidth: 32);
    final img = (await codec.getNextFrame()).image, b = await img.toByteData();
    img.dispose();
    if (b == null) return false;
    var sum = 0.0;
    for (var i = 0; i + 3 < b.lengthInBytes; i += 4) {
      sum += .3 * b.getUint8(i) + .59 * b.getUint8(i + 1) + .11 * b.getUint8(i + 2);
    }
    return sum / (b.lengthInBytes / 4) < 22;
  } catch (_) {
    return false;
  }
}
