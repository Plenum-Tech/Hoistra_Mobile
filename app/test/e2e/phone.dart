// Whole days of work, tapped through the real app against a real practice server. Not a part of the normal tests:
//   practice/e2e.sh            all of them, each file with a server and a database of its own, removed afterwards
//   practice/e2e.sh signal     one of them
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoistra/core/db.dart';
import 'package:hoistra/core/keys.dart';
import 'package:hoistra/core/session.dart';
import 'package:hoistra/main.dart';
import 'package:hoistra/ui/frame.dart';

export 'package:flutter_test/flutter_test.dart';
export 'package:hoistra/ui/frame.dart';

/// The server of this file of stories. The script gives each file its own: SERVERS="day=8741 signal=8742".
String _at = '';
void stories(String file, void Function() tell) {
  _at = [for (final x in (Platform.environment['SERVERS'] ?? '').split(' ')) if (x.startsWith('$file=')) 'http://127.0.0.1:${x.split('=').last}'].firstOrNull ?? '';
  tell();
}

const word = 'practice-1234';

/// The way from the phone to the server. It can be cut, or lose the answer after the server has done the work.
class Line_ {
  Line_(this.to);
  final Uri to;
  late HttpServer _s;
  final _c = HttpClient();
  bool cut = false;

  /// A slow signal: what is asked for under this address gets its answer when the story says so.
  (String, Completer<void>)? slow;

  /// So many answers to things that change something are lost on the way back.
  int lose = 0;

  /// What reached the server and changed something.
  final List<String> sent = [];
  String get url => 'http://127.0.0.1:${_s.port}${to.path}';

  Future<void> start() async {
    _s = await HttpServer.bind('127.0.0.1', 0);
    _s.listen((q) async {
      try {
        if (cut) return await _drop(q);
        if (slow case (final under, final go) when q.uri.path.contains(under)) await go.future;
        final body = <int>[];
        await for (final x in q) {
          body.addAll(x);
        }
        final r = await _c.openUrl(q.method, to.replace(path: q.uri.path, query: q.uri.hasQuery ? q.uri.query : null));
        r.followRedirects = false;
        q.headers.forEach((k, v) { if (!const {'host', 'content-length', 'connection', 'transfer-encoding', 'accept-encoding'}.contains(k)) r.headers.set(k, v); });
        r.contentLength = body.length;
        r.add(body);
        final a = await r.close(), out = await a.fold<BytesBuilder>(BytesBuilder(copy: false), (b, x) => b..add(x));
        final act = q.uri.path.endsWith('/actions') || q.uri.path.contains('/files');
        if (act && q.method != 'GET') sent.add('${q.method} ${q.uri.path.split('/v1').last} ${a.statusCode}');
        if (cut || act && q.method != 'GET' && lose > 0) {
          if (lose > 0) lose--;
          return await _drop(q);
        }
        q.response.statusCode = a.statusCode;
        a.headers.forEach((k, v) { if (!const {'content-length', 'connection', 'transfer-encoding', 'content-encoding'}.contains(k)) q.response.headers.set(k, v); });
        q.response.add(out.takeBytes());
        await q.response.close();
      } on Exception {
        // the phone hung up
      }
    });
  }

  Future<void> _drop(HttpRequest q) async => (await q.response.detachSocket(writeHeaders: false)).destroy();
  Future<void> stop() async {
    _c.close(force: true);
    await _s.close(force: true);
  }
}

class MemorySafe implements Safe {
  final m = <String, String>{};
  @override
  Future<String?> read(String k) async => m[k];
  @override
  Future<void> write(String k, String v) async => m[k] = v;
  @override
  Future<void> remove(String k) async => m.remove(k);
  @override
  Future<void> empty() async => m.clear();
}

/// A camera that always sees the same clean coil.
class PretendCamera extends CameraPlatform {
  PretendCamera(this.dir);
  final Directory dir;
  int shots = 0;
  bool dark = false;

  /// The phone's question "may Hoistra use the camera?", while nobody has answered it. A second try in that time is refused, as on Android.
  Completer<void>? asks;
  int _opens = 0;
  final _ready = StreamController<CameraInitializedEvent>.broadcast();
  @override
  Future<List<CameraDescription>> availableCameras() async => const [CameraDescription(name: 'back', lensDirection: CameraLensDirection.back, sensorOrientation: 90)];
  @override
  Future<int> createCameraWithSettings(CameraDescription d, MediaSettings s) async {
    if (asks == null) return 1;
    if (_opens++ > 0) throw CameraException('CameraPermissionsRequestOngoing', 'Another request is ongoing');
    await asks!.future;
    return 1;
  }

  @override
  Future<void> initializeCamera(int id, {ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown}) async => scheduleMicrotask(() => _ready.add(CameraInitializedEvent(id, 1600, 1200, ExposureMode.auto, true, FocusMode.auto, true)));
  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int id) => _ready.stream;
  @override
  Stream<CameraErrorEvent> onCameraError(int id) => StreamController<CameraErrorEvent>.broadcast().stream;
  @override
  Stream<CameraClosingEvent> onCameraClosing(int id) => const Stream.empty();
  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() => const Stream.empty();
  @override
  Future<void> setFlashMode(int id, FlashMode m) async {}
  @override
  Future<void> dispose(int id) async {}
  @override
  Widget buildPreview(int id) => const ColoredBox(color: Color(0xFFB8B09A));
  @override
  Future<XFile> takePicture(int id) async {
    final rec = ui.PictureRecorder(), c = Canvas(rec);
    c.drawRect(const Rect.fromLTWH(0, 0, 640, 480), Paint()..color = dark ? const Color(0xFF050505) : const Color(0xFFB8B09A));
    for (var x = 0; x < 640; x += 16) {
      c.drawRect(Rect.fromLTWH(x.toDouble(), 0, 6, 480), Paint()..color = dark ? const Color(0xFF080808) : const Color(0xFF6E8F84));
    }
    final d = await (await rec.endRecording().toImage(640, 480)).toByteData(format: ui.ImageByteFormat.png);
    final f = File('${dir.path}/shot-${++shots}.png')..writeAsBytesSync(d!.buffer.asUint8List());
    return XFile(f.path);
  }
}

/// One phone: its own safe, folder and line. It can be switched off and on again.
class Phone {
  Phone._(this.w, this.name, this.dir, this.line);
  final World w;
  final String name;
  final Directory dir;
  final Line_ line;
  final safe = MemorySafe();
  ProviderContainer? box;
  Book get b => box!.read(book);

  /// The files that are still on this phone.
  List<String> get left => [for (final f in dir.listSync(recursive: true)) if (f is File) f.path];
  Job job(String title) => b.jobs.firstWhere((j) => j.title.startsWith(title), orElse: () => fail('$name has no job "$title", only: ${b.jobs.map((j) => j.title).join('; ')}'));
}

/// What is on the pages now. A list that was built but not drawn yet cannot be read: it counts as not there.
List<Element> at(Finder f) {
  try {
    return f.evaluate().toList();
  } on TypeError {
    return const [];
  }
}

class World {
  World(this.t, this.root);
  final WidgetTester t;
  final Directory root;
  final List<Phone> _all = [];
  late final PretendCamera camera;
  Phone? on;

  /// Lets the app and the server work for a moment.
  Future<void> go([int ms = 300]) async {
    for (var i = 0; i < ms; i += 50) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 8)));
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> until(bool Function() ok, String what, {int seconds = 14}) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (!ok()) {
      if (DateTime.now().isAfter(end)) fail('Waited for: $what\non ${on?.name}, the page says:\n${page()}');
      await go(100);
    }
  }

  /// A new phone, switched on, that shows the sign-in page.
  Future<Phone> phone(String name) async {
    final line = Line_(Uri.parse(_at));
    await t.runAsync(line.start);
    final p = Phone._(this, name, Directory('${root.path}/$name')..createSync(), line)..safe.m['server'] = line.url;
    _all.add(p);
    await start(p);
    return p;
  }

  /// A phone that somebody has signed in on, past the two questions of the first day.
  Future<Phone> signedIn(String who, {String? as}) async {
    final p = await phone(as ?? who);
    await signIn(who);
    await firstDay();
    return p;
  }

  Future<void> signIn(String who) async {
    await see('Sign in to Hoistra');
    await type('Email', '$who@practice.example');
    await type('Password', word);
    await tap('Sign in');
  }

  Future<void> firstDay() async {
    await until(() => sees('Not now'), 'the first question');
    while (sees('Not now')) {
      await tap('Not now');
    }
    await until(() => sees('Maintenance'), 'the five modules');
  }

  /// Switches a phone on, as after it was off: only what is stored on it is left.
  Future<void> start(Phone p) async {
    await _off();
    final wires = Wiring()..safe = p.safe..home = (() async => p.dir)..open = Db.open..ticking = false..look = ((_) async => true);
    p.box = ProviderContainer(overrides: [wiring.overrideWithValue(wires)]);
    on = p;
    await t.pumpWidget(UncontrolledProviderScope(container: p.box!, child: const HoistraApp()));
    await go(400);
  }

  Future<void> _off() async {
    final p = on;
    on = null;
    await t.pumpWidget(const SizedBox());
    await go(100);
    if (p?.box != null) {
      final d = p!.box!.read(door).desk;
      var done = d == null;
      unawaited(d?.close().whenComplete(() => done = true));
      for (var i = 0; i < 100 && !done; i++) {
        await go(100);
      }
      p.box!.dispose();
      p.box = null;
    }
  }

  /// The other phone is taken in the hand. The first one is switched off meanwhile and keeps what is stored on it.
  Future<void> use(Phone p) async {
    if (on == p) return;
    await start(p);
    await until(() => p.box!.read(door).phase != Phase.boot, 'the app to open');
    await fresh();
  }

  /// Asks the server once for what is new, as the app does by itself every few seconds.
  Future<void> fresh() async {
    final d = on?.box?.read(door).desk;
    if (d == null) return;
    var done = false;
    unawaited(d.sync().whenComplete(() => done = true));
    await until(() => done, 'the server to answer');
    await go(200);
  }

  // ---- what a person sees and does

  static String _say(Widget w) => w is Text ? w.data ?? w.textSpan?.toPlainText() ?? '' : w is EditableText ? '[${w.controller.text}]' : '';
  Iterable<String> _words() => at(find.byWidgetPredicate((w) => w is Text || w is EditableText)).map((e) => _say(e.widget)).where((x) => x.trim().isNotEmpty);
  String page() => _words().join(' | ');

  Finder text(String s, {bool part = false}) => find.byWidgetPredicate((w) => w is Text && (part ? _say(w).contains(s) : _say(w) == s));
  Finder _named(String s) => find.byWidgetPredicate((w) => w is Semantics && (w.properties.label == s || (w.properties.label ?? '').startsWith('$s, ') && (w.properties.label ?? '').endsWith(' new')));

  bool sees(String s) => at(text(s, part: true)).isNotEmpty || at(_named(s)).isNotEmpty;

  Future<void> see(String s, {int seconds = 14}) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (true) {
      if (sees(s)) return;
      if (await _look(() => text(s, part: true))) return;
      if (DateTime.now().isAfter(end)) fail('Nobody can see "$s" on ${on?.name}. The page says:\n${page()}');
      await go(150);
    }
  }

  void gone(String s) { if (sees(s)) fail('"$s" should not be on the page of ${on?.name}. It says:\n${page()}'); }

  /// Scrolls the page on top down and back up, looking for something that is not built yet.
  Future<bool> _look(Finder Function() f) async {
    final S = at(find.byWidgetPredicate((w) => w is Scrollable && (w.axisDirection == AxisDirection.down || w.axisDirection == AxisDirection.up)).hitTestable());
    if (S.isEmpty) return false;
    final p = Scrollable.maybeOf(_inside(S.last))?.position ?? (S.last as StatefulElement).state as Object;
    final pos = p is ScrollPosition ? p : (p as ScrollableState).position;
    final was = pos.pixels;
    for (var y = pos.minScrollExtent; ; y += 500) {
      pos.jumpTo(y.clamp(pos.minScrollExtent, pos.maxScrollExtent));
      await t.pump(const Duration(milliseconds: 20));
      if (at(f()).isNotEmpty) return true;
      if (y >= pos.maxScrollExtent) break;
    }
    pos.jumpTo(was.clamp(pos.minScrollExtent, pos.maxScrollExtent));
    await t.pump();
    return false;
  }

  static BuildContext _inside(Element e) {
    BuildContext? c;
    void go(Element x) { c ??= x; }
    e.visitChildren(go);
    return c ?? e;
  }

  /// Presses what carries these words, or this name for people who cannot see it. The topmost page wins.
  Future<void> tap(String s, {bool part = false, int which = -1, int seconds = 14}) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    Finder all() {
      final a = text(s, part: part);
      return at(a).isNotEmpty ? a : _named(s);
    }
    while (true) {
      var f = all();
      if (at(f).isEmpty) await _look(all);
      f = all();
      if (at(f).isNotEmpty) {
        final one = which < 0 ? f.last : f.at(which);
        if (at(one.hitTestable()).isEmpty) {
          await Scrollable.ensureVisible(at(one).first, alignment: .5);
          await t.pump(const Duration(milliseconds: 20));
        }
        final hit = one.hitTestable();
        if (at(hit).isNotEmpty) {
          await t.tap(hit);
          await go(350);
          return;
        }
      }
      if (DateTime.now().isAfter(end)) fail('Nobody can press "$s" on ${on?.name}. The page says:\n${page()}');
      await go(150);
    }
  }

  /// Types into the field with this label, name or example text.
  Future<void> type(String field, String s) async {
    Finder f() {
      final by = find.byWidgetPredicate((w) => w is TextField && (w.decoration?.hintText == field || w.decoration?.labelText == field));
      if (at(by).isNotEmpty) return by;
      final named = find.descendant(of: _named(field), matching: find.byType(TextField));
      if (at(named).isNotEmpty) return named;
      return find.descendant(of: find.byWidgetPredicate((w) => w is Fld && w.label == field), matching: find.byType(TextField));
    }
    if (at(f()).isEmpty) await _look(f);
    if (at(f()).isEmpty) fail('There is no field "$field" on ${on?.name}. The page says:\n${page()}');
    await t.ensureVisible(f().last);
    await t.enterText(f().last, s);
    await go(150);
  }

  /// Takes [n] photos with the camera that is open and goes on with them.
  Future<void> photo([int n = 1]) async {
    for (var i = 0; i < n; i++) {
      await until(() => at(_named('Take the photo')).isNotEmpty, 'the camera');
      await go(200);
      await t.tap(_named('Take the photo').last);
      await until(() => sees(i == 0 ? 'Use 1 photo' : 'Use ${i + 1} photos'), 'photo ${i + 1}');
    }
    await tap(n == 1 ? 'Use 1 photo' : 'Use $n photos');
  }

  Future<void> sign() async {
    final pads = find.byWidgetPredicate((w) => w.runtimeType.toString() == 'SignPad');
    await until(() => at(pads).isNotEmpty, 'the place to sign');
    final pad = pads.last;
    await t.ensureVisible(pad);
    await t.pump();
    final c = t.getCenter(pad), g = await t.startGesture(c - const Offset(80, 0));
    for (var i = 0; i < 16; i++) {
      await g.moveBy(Offset(10, i.isEven ? 14 : -14));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await go(200);
  }

  /// Chooses a day in the calendar that is open.
  Future<void> pickDay(DateTime d) async {
    const M = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    for (var i = 0; i < 14 && !sees('${M[d.month - 1]} ${d.year}'); i++) {
      final next = find.byTooltip('Next month');
      if (at(next).isEmpty) break;
      await t.tap(next);
      await go(300);
    }
    await tap('${d.day}');
    for (final x in ['Choose']) {
      if (at(text(x)).isNotEmpty) return tap(x);
    }
  }

  Future<void> back() async {
    await nav.currentState!.maybePop();
    await go(350);
  }

  /// Goes to a page without the way to it.
  Future<void> show(Widget page) async {
    unawaited(nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => page)));
    await go(400);
  }

  Future<void> home() async {
    nav.currentState!.popUntil((r) => r.isFirst);
    await go(350);
  }

  /// A picture of what the phone shows, for looking at a fault.
  Future<void> shot(String n) async {
    final d = Platform.environment['OUT'];
    if (d == null) return;
    final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer, size = t.view.physicalSize;
    await t.runAsync(() async {
      final img = await layer.toImage(Offset.zero & size, pixelRatio: 1.5), b = await img.toByteData(format: ui.ImageByteFormat.png);
      File('$d/$n.png')..createSync(recursive: true)..writeAsBytesSync(b!.buffer.asUint8List());
    });
  }
}

/// One story. Any fault of a page on the way fails it, also one that nobody looked at.
void story(String name, Future<void> Function(World w) tell) {
  testWidgets(name, timeout: const Timeout(Duration(minutes: 5)), (t) async {
    expect(_at, isNotEmpty, reason: 'Run these with practice/e2e.sh');
    HttpOverrides.global = null;
    final faults = <String>[], old = FlutterError.onError;
    FlutterError.onError = (d) => faults.add('${d.exceptionAsString().split('\n').take(3).join(' ')}${d.context == null ? '' : ' (${d.context})'} ${RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch('$d')?.group(0) ?? d.stack.toString().split('\n').take(14).join(' ')}');
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    t.view.padding = const FakeViewPadding(top: 44, bottom: 20);
    addTearDown(t.view.reset);
    final root = Directory.systemTemp.createTempSync('hoistra-e2e'), tmp = Directory('${root.path}/tmp')..createSync();
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
    for (final c in ['dev.fluttercommunity.plus/connectivity_status', 'dev.fluttercommunity.plus/connectivity', 'dexterous.com/flutter/local_notifications', 'dev.fluttercommunity.plus/device_info', 'dev.steenbakker.mobile_scanner/scanner/method', 'dev.steenbakker.mobile_scanner/scanner/event', 'dev.steenbakker.mobile_scanner/scanner/deviceOrientation']) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(c), (_) async => null);
    }
    await t.runAsync(() async {
      for (final (f, a) in [('Inter', 'assets/fonts/Inter.ttf'), ('HoistraIcons', 'assets/fonts/HoistraIcons.ttf')]) {
        await (FontLoader(f)..addFont(Future.value(ByteData.view(File(a).readAsBytesSync().buffer)))).load();
      }
    });
    final w = World(t, root);
    CameraPlatform.instance = w.camera = PretendCamera(tmp);
    try {
      await tell(w);
    } catch (_) {
      if (w.on != null) await w.shot('fault-${name.split(' ').take(6).join('-').replaceAll(RegExp('[^a-zA-Z0-9-]'), '')}');
      for (final f in faults.toSet()) { debugPrint('FAULT $f'); }
      rethrow;
    } finally {
      await w._off();
      await t.runAsync(() async { for (final p in w._all) { await p.line.stop(); } });
      debugDefaultTargetPlatformOverride = null;
      await t.pump(const Duration(seconds: 40)); // the connections that wait for more work
      FlutterError.onError = old;
      root.deleteSync(recursive: true);
    }
    expect(faults.toSet().toList(), isEmpty, reason: 'faults on the pages');
  });
}
