import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoistra/core/db.dart';
import 'package:hoistra/core/desk.dart';
import 'package:hoistra/core/keys.dart';
import 'package:hoistra/core/session.dart';

import 'fake.dart';

/// Opening the phone, handing it on, and a safe that does not open.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // these tests talk to a real server on this computer
  late FakeServer f;
  late Directory dir;
  late MemorySafe safe;
  setUp(() async {
    f = FakeServer();
    await f.start();
    f.data['jobs']!['j1'] = aJob('j1');
    dir = await Directory.systemTemp.createTemp('session');
    safe = MemorySafe();
    safe.m.addAll({
      'people': '[{"id":"me","name":"Maya Torres","email":"m@x","server":"${f.url}","ready":true},{"id":"two","name":"Femi","email":"f@x","server":"${f.url}","ready":true}]',
      'current': 'me', 'device': 'd1', 'tok:me': Tokens(f.good, f.refresh, DateTime.now().add(const Duration(minutes: 20))).json,
    });
  });
  tearDown(() async {
    await f.stop();
    await dir.delete(recursive: true);
  });

  Future<ProviderContainer> start({Phase until = Phase.inside}) async {
    final c = ProviderContainer(overrides: [wiring.overrideWithValue(Wiring()..safe = safe..home = (() async => dir)..ticking = false..open = Db.open)]);
    c.listen(door, (_, _) {});
    final end = DateTime.now().add(const Duration(seconds: 5));
    while (c.read(door).phase != until && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(c.read(door).phase, until);
    return c;
  }

  Future<void> shut(ProviderContainer c) async {
    await c.read(door).desk?.close();
    c.dispose();
  }

  test('a safe that does not open for a moment costs no work', () async {
    f.down = true;
    var c = await start();
    final Desk d = c.read(door).desk!;
    await d.act('job.start', {'id': 'j1'});
    await shut(c);
    final key = safe.m['key:me'];
    safe.shut = true;
    c = await start(until: Phase.shut);
    expect(File('${dir.path}/people/me/work.db').existsSync(), true);
    safe.shut = false;
    await c.read(door.notifier).again();
    expect((c.read(door).phase, safe.m['key:me'], c.read(door).desk!.book.value.toSend), (Phase.inside, key, 1));
    await shut(c);
  });

  test('a store whose key is gone is put aside, not deleted', () async {
    f.down = true;
    var c = await start();
    await shut(c);
    safe.m.remove('key:me');
    c = await start();
    expect(File('${dir.path}/people/me/work.old').existsSync(), true);
    await shut(c);
  });

  test('handing the phone on is quick while a photo is on its way, and the first person does not open again by itself', () async {
    final c = await start();
    final Desk d = c.read(door).desk!;
    await d.sync();
    f.slowFiles = const Duration(seconds: 20);
    await d.addFile(File('${dir.path}/a.jpg')..writeAsBytesSync([1, 2, 3]));
    await d.sync();
    final t = Stopwatch()..start();
    final gone = c.read(door.notifier).change();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect((c.read(door).phase, safe.m['current']), (Phase.out, null));
    await gone;
    expect(t.elapsed, lessThan(const Duration(seconds: 2)));
    c.dispose();
  });
}
