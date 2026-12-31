// Pictures of the real pages with the practice server's data, at phone size. Not a part of the normal tests:
//   OUT=/some/folder flutter test test/shots/maya.dart test/shots/owen.dart …     (ONLY=name,name  DARK=1  SIZE=1.6  PER=8 pages on a sheet)
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoistra/core/db.dart';
import 'package:hoistra/core/keys.dart';
import 'package:hoistra/core/session.dart';
import 'package:hoistra/main.dart';
import 'package:hoistra/ui/frame.dart';

import 'pages.dart';

final _e = Platform.environment;
final out = _e['OUT'] ?? '/tmp/shots', only = _e['ONLY'] ?? '', dark = _e['DARK'] == '1', server = _e['AT'] ?? 'http://127.0.0.1:8730', scale = _e['SIZE'] ?? '1', per = int.parse(_e['PER'] ?? '4');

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

Future<void> fonts() async {
  for (final (f, a) in [('Inter', 'assets/fonts/Inter.ttf'), ('HoistraIcons', 'assets/fonts/HoistraIcons.ttf')]) {
    final b = File(a).readAsBytesSync();
    await (FontLoader(f)..addFont(Future.value(ByteData.view(b.buffer)))).load();
  }
}

/// Part [i] of [n] of one person's pages.
void take(String who, {int i = 0, int n = 1}) {
  testWidgets('pictures for $who', timeout: const Timeout(Duration(minutes: 8)), (t) async {
    HttpOverrides.global = null;
    final say = debugPrint, errors = <String>[];
    var name = 'start';
    final old = FlutterError.onError;
    FlutterError.onError = (d) => errors.add('$name: ${d.exceptionAsString().split('\n').take(3).join(' ')}${d.context == null ? '' : ' (${d.context})'}');
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    t.view.padding = const FakeViewPadding(top: 44, bottom: 20);
    t.platformDispatcher.platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light;
    t.platformDispatcher.textScaleFactorTestValue = double.parse(scale);
    addTearDown(t.view.reset);
    for (final c in ['plugins.flutter.io/path_provider', 'dev.fluttercommunity.plus/connectivity_status', 'dev.fluttercommunity.plus/connectivity', 'dexterous.com/flutter/local_notifications', 'dev.fluttercommunity.plus/device_info', 'dev.steenbakker.mobile_scanner/scanner/method', 'dev.steenbakker.mobile_scanner/scanner/event', 'dev.steenbakker.mobile_scanner/scanner/deviceOrientation']) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(c), (_) async => null);
    }
    final home = Directory.systemTemp.createTempSync('shots');
    await t.runAsync(fonts);
    final wires = Wiring()..safe = (MemorySafe()..m['server'] = server)..home = (() async => home)..open = ((_, _) => Db.memory())..ticking = false..look = ((_) async => true);
    final box = ProviderContainer(overrides: [wiring.overrideWithValue(wires)]);

    Future<void> go([int ms = 400]) async {
      for (var i = 0; i < ms; i += 50) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    await t.pumpWidget(UncontrolledProviderScope(container: box, child: const HoistraApp()));
    await go(300);
    final pics = <String>[];
    Future<void> shoot(String n) async {
      final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer, size = t.view.physicalSize;
      await t.runAsync(() async {
        final img = await layer.toImage(Offset.zero & size, pixelRatio: 1.5), d = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$n.png')..createSync(recursive: true)..writeAsBytesSync(d!.buffer.asUint8List());
        img.dispose();
      });
      pics.add(n);
    }

    if (who == 'out') await shoot('signin');
    var err = '';
    unawaited(box.read(door.notifier).signIn('${who == 'out' ? 'maya' : who}@practice.example', 'practice-1234').catchError((Object e) { err = '$e ${e is Refusal ? e.say : ''}'; }));
    for (var i = 0; i < 40 && !box.read(book).loaded && err.isEmpty; i++) { await go(200); }
    if (err.isNotEmpty) fail(err);
    if (who == 'out') await shoot('firstday');
    await box.read(door.notifier).firstDayDone();
    await go(900);
    final wanted = only.split(',').where((x) => x.isNotEmpty).toSet();
    final all = [for (final p in pagesFor(who, box.read(book))) if (wanted.isEmpty || wanted.any((x) => p.name.startsWith(x))) p];
    for (final p in all.skip(all.length * i ~/ n).take(all.length * (i + 1) ~/ n - all.length * i ~/ n)) {
      name = p.name;
      t.view.physicalSize = Size(390, p.high);
      if (p.page != null) unawaited(nav.currentState!.push<void>(MaterialPageRoute(builder: (_) => p.page!)));
      await go(p.wait);
      if (p.then != null) { await p.then!(t, go); await go(500); }
      await shoot('$who-${p.name}');
      nav.currentState!.popUntil((r) => r.isFirst);
      await go(400);
    }
    // Several pages beside each other, so that a person looks at fewer files.
    await t.runAsync(() async {
      const w = 390.0, gap = 14.0;
      for (var j = 0; j < pics.length; j += per) {
        final L = [for (final n in pics.skip(j).take(per)) (await (await ui.instantiateImageCodec(File('$out/$n.png').readAsBytesSync(), targetWidth: w.toInt() * 3 ~/ 2)).getNextFrame()).image];
        final high = L.map((x) => x.height / 1.5).reduce((a, b) => a > b ? a : b), rec = ui.PictureRecorder(), c = Canvas(rec)..scale(1.5);
        c.drawRect(Rect.fromLTWH(0, 0, (w + gap) * L.length, high), Paint()..color = const Color(0xFF8A8A8A));
        for (final (k, x) in L.indexed) { c.drawImageRect(x, Rect.fromLTWH(0, 0, x.width.toDouble(), x.height.toDouble()), Rect.fromLTWH(k * (w + gap), 0, w, x.height / 1.5), Paint()..filterQuality = FilterQuality.medium); }
        final img = await rec.endRecording().toImage(((w + gap) * L.length * 1.5).round(), (high * 1.5).round()), d = await img.toByteData(format: ui.ImageByteFormat.png);
        final f = '$out/sheet-$who$i${only.isEmpty ? '' : '-${only.replaceAll(',', '_')}'}-${j ~/ per}.png';
        File(f).writeAsBytesSync(d!.buffer.asUint8List());
        say('SHEET $f: ${pics.skip(j).take(per).join(', ')}');
      }
    });
    for (final e in errors.toSet()) { say('BAD $e'); }
    say('${pics.length} pictures, ${errors.toSet().length} faults');
    debugDefaultTargetPlatformOverride = null;
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async => box.dispose());
    await go(200);
    await t.pump(const Duration(seconds: 20)); // the connections that wait for more work
    home.deleteSync(recursive: true);
    FlutterError.onError = old;
  });
}
