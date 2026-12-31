import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoistra/core/api.dart';
import 'package:hoistra/core/db.dart';
import 'package:hoistra/core/desk.dart';
import 'package:hoistra/core/effects.dart';
import 'package:hoistra/core/keys.dart';
import 'package:hoistra/core/models.dart';
import 'package:hoistra/core/words.dart';
import 'package:hoistra/screens/assets/scan.dart';
import 'package:hoistra/screens/chat/tags.dart';

import 'fake.dart';

void main() {
  late FakeServer f;
  late Directory dir;
  setUp(() async {
    f = FakeServer();
    await f.start();
    f.data['jobs']!['j1'] = aJob('j1');
    dir = await Directory.systemTemp.createTemp('desk');
  });
  tearDown(() async {
    await f.stop();
    await dir.delete(recursive: true);
  });

  group('a work order named with @', () {
    Msg say(String s, [List<Rec> tags = const []]) => Msg({'id': 'm', 'by': 'u', 'at': '2026-12-31T10:00:00Z', 'text': s, 'tags': tags});

    test('is found on the phone before the message was sent, and by the server after', () async {
      final d = await aDesk(f, dir);
      f.data['jobs']!['j1'] = {...aJob('j1'), 'ref': 'WO-000015'};
      f.data['jobs']!['abcdef12'] = {...aJob('abcdef12'), 'ref': 'Job 7/£'};
      await d.sync();
      final b = d.book.value;
      expect([for (final e in tagsOf(b, say('See @WO-000015, then @wo-000015. Mail me@WO-000015 or @WO-9.')).entries) '${e.key} ${e.value.id}'], ['WO-000015 j1', 'wo-000015 j1']);
      final old = {'t': 'WO-9', 'id': 'gone', 'ref': 'WO-9', 'title': 'Old one', 'status': 'done', 'kind': 'PPM'};
      expect(tagsOf(b, say('@WO-9', [old]))['WO-9']!.title, 'Old one', reason: 'a job that is not on the phone any more');
      expect(tagName(b, b.job('j1')!), 'WO-000015');
      expect(tagName(b, b.job('abcdef12')!), 'WO-ABCDEF', reason: 'a number with odd signs cannot be read back');
      expect(tagFor(b, 'wo-abcdef')!.id, 'abcdef12');
      await d.close();
    });

    test('is looked for only while it is being written', () async {
      final d = await aDesk(f, dir);
      f.data['jobs']!['j1'] = {...aJob('j1'), 'ref': 'WO-000015'};
      await d.sync();
      String? at(String s, [int? end]) => naming(TextEditingValue(text: s, selection: TextSelection.collapsed(offset: end ?? s.length)), d.book.value);
      expect(at('Look at @'), '');
      expect(at('Look at @fan be'), 'fan be');
      expect(at('Look at @WO-000015'), 'WO-000015');
      expect(at('Look at @WO-000015 please'), null, reason: 'it is finished');
      expect(at('me@work'), null);
      expect(at('5 @ 3'), null);
      expect(at('@fan and more', 4), 'fan');
      await d.close();
    });
  });

  group('without signal', () {
    test('a press shows at once, waits, and is sent once when the signal comes back', () async {
      final d = await aDesk(f, dir);
      await d.sync();
      f.down = true;
      await d.act('job.start', {'id': 'j1'});
      await d.act('job.step', {'id': 'j1', 'step': 's1', 'answer': {'v': true}});
      await d.act('job.step', {'id': 'j1', 'step': 's2', 'answer': {'v': '4.2', 'note': 'High'}});
      await d.sync();
      var j = d.book.value.job('j1')!;
      expect(j.status, 'progress');
      expect(j.running, true);
      expect(j.stepsDone, 2);
      expect(j.steps[1].answer!.state, 'flag');
      expect(d.book.value.online, false);
      expect(d.book.value.toSend, 3);
      expect(f.seen, isEmpty);
      f.down = false;
      await d.look();
      expect([for (final a in f.seen) a['kind']], ['job.start', 'job.step', 'job.step']);
      expect(d.book.value.toSend, 0);
      expect(d.book.value.online, true);
      await d.close();
    });

    test('an answer lost on the way back leads to a second send with the same number, saved once', () async {
      final d = await aDesk(f, dir);
      await d.sync();
      f.cut = 2;
      await d.act('job.message', {'id': 'j1', 'text': 'On my way'});
      await d.sync();
      await d.sync();
      await d.sync();
      expect(f.calls.where((c) => c == 'POST /actions').length, 3);
      expect(f.seen.length, 1);
      expect(d.book.value.toSend, 0);
      await d.close();
    });

    test('the work is still there after the app was closed', () async {
      final file = File('${dir.path}/work.db');
      var d = await aDesk(f, dir, db: Db.open(file, 'secret'));
      await d.sync();
      f.down = true;
      await d.act('job.start', {'id': 'j1'});
      final photo = File('${dir.path}/a.jpg')..writeAsBytesSync([1, 2, 3]);
      final ref = await d.addFile(photo);
      await d.sync();
      await d.close();
      final raw = String.fromCharCodes(file.readAsBytesSync().take(4000));
      expect(raw.contains('SQLite format'), false, reason: 'the store on the phone is locked');
      f.down = false;
      d = await aDesk(f, dir, db: Db.open(file, 'secret'));
      expect(d.book.value.loaded, true);
      expect(d.book.value.job('j1')!.status, 'progress');
      expect(d.book.value.toSend, 2);
      await d.sendNow();
      expect(f.files[ref['id']], 3);
      expect(d.book.value.toSend, 0);
      await d.close();
    });

    test('a photo waits while the server cannot take files, and goes later; only a no to the photo itself is a refusal', () async {
      final d = await aDesk(f, dir);
      await d.sync();
      await d.addFile(File('${dir.path}/a.jpg')..writeAsBytesSync([1, 2, 3]));
      for (final no in [423, 405, 429]) {
        f.noFiles = no;
        await d.sendNow();
        expect(d.book.value.files.single.state, 'wait', reason: 'after $no');
      }
      f.noFiles = 0;
      await d.sendNow();
      expect((d.book.value.files.single.state, f.files.length), ('sent', 1));
      f.noFiles = 422;
      final b = await d.addFile(File('${dir.path}/b.jpg')..writeAsBytesSync([1, 2, 3]));
      await d.sendNow();
      expect((d.book.value.files.last.state, d.book.value.toLook, d.book.value.toSend), ('refused', 1, 0));
      f.noFiles = 0;
      await d.retryFile(str(b['id']));
      expect((d.book.value.files.last.state, d.book.value.toLook), ('sent', 0));
      await d.close();
    });

    test('words and ticks go before photos', () async {
      final d = await aDesk(f, dir);
      await d.sync();
      f.down = true;
      final ref = await d.addFile(File('${dir.path}/a.jpg')..writeAsBytesSync([1, 2, 3]));
      await d.act('job.step', {'id': 'j1', 'step': 's1', 'answer': {'v': true, 'files': [ref]}});
      await d.sync();
      f.down = false;
      f.calls.clear();
      await d.sendNow();
      expect(f.calls.indexOf('POST /actions'), lessThan(f.calls.indexWhere((c) => c.startsWith('PUT'))));
      await d.close();
    });

    test('a decision says no at once and leaves nothing behind', () async {
      final d = await aDesk(f, dir);
      await d.sync();
      f.down = true;
      await expectLater(d.decide('job.approve', {'id': 'j1'}), throwsA(isA<NoSignal>()));
      expect(d.book.value.toSend, 0);
      expect(d.book.value.acts, isEmpty);
      await d.close();
    });
  });

  group('what the server says', () {
    test('a refusal goes to the list with its reason, and its change is taken back', () async {
      f.answer = (a) => {'ok': false, 'code': 'closed', 'message': 'WO-1 is already finished.'};
      final d = await aDesk(f, dir);
      await d.sync();
      final a = await d.act('job.start', {'id': 'j1'});
      final r = await d.settled(a.id);
      expect(r.refused, true);
      expect(r.said, 'WO-1 is already finished.');
      await d.sync();
      expect(d.book.value.job('j1')!.status, 'approved');
      expect(d.book.value.refused.length, 1);
      f.answer = null;
      await d.retry(d.book.value.refused.first);
      await d.sync();
      expect(d.book.value.refused, isEmpty);
      expect(f.seen.length, 2);
      await d.close();
    });

    test('a slow photo holds up neither new work, nor a decision, nor the handover of the phone', () async {
      final d = await aDesk(f, dir);
      await d.sync();
      f.slowFiles = const Duration(seconds: 20);
      await d.addFile(File('${dir.path}/a.jpg')..writeAsBytesSync([1, 2, 3]));
      await d.sync();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(f.calls.where((c) => c.startsWith('PUT')).length, 1, reason: 'the photo is on its way');
      final t = Stopwatch()..start();
      await d.act('job.start', {'id': 'j1'});
      await d.sync();
      await d.decide('job.approve', {'id': 'j1'});
      expect([for (final a in f.seen) a['kind']], ['job.start', 'job.approve']);
      await d.close();
      expect(t.elapsed, lessThan(const Duration(seconds: 3)));
    });

    test('one photo the server cannot store does not stop the next, and the phone does not send it over and over', () async {
      final d = await aDesk(f, dir);
      await d.sync();
      f.noFiles = 503;
      for (final n in ['a', 'b']) {
        await d.addFile(File('${dir.path}/$n.jpg')..writeAsBytesSync([1, 2, 3]));
      }
      await d.sync();
      await d.uploads;
      int puts() => f.calls.where((c) => c.startsWith('PUT')).length;
      expect((puts(), d.book.value.online, d.book.value.toSend), (2, true, 2));
      for (var i = 0; i < 4; i++) {
        await d.look();
        await d.sync();
        await d.uploads;
      }
      expect(puts(), 2, reason: 'it waits a while first');
      f.noFiles = 0;
      await d.sendNow();
      expect(d.book.value.toSend, 0);
      await d.close();
    });

    test('an action that fails by itself each time is put aside, and the rest goes; a database that is away puts nothing aside', () async {
      var code = 'again';
      f.answer = (a) => a['kind'] == 'job.start' ? {'ok': false, 'code': code, 'message': 'Later.'} : {'ok': true, 'result': <String, dynamic>{}};
      final d = await aDesk(f, dir);
      await d.sync();
      await d.act('job.start', {'id': 'j1'});
      await d.act('job.message', {'id': 'j1', 'text': 'x'});
      for (var i = 0; i < 12; i++) {
        await d.sync();
      }
      expect((d.book.value.toSend, d.book.value.toLook), (2, 0));
      code = 'fault';
      for (var i = 0; i < 6; i++) {
        await d.sync();
      }
      expect((d.book.value.toSend, d.book.value.toLook), (0, 1));
      await d.close();
    });

    test('a decision whose answer got lost keeps its number when it is pressed again', () async {
      final d = await aDesk(f, dir);
      await d.sync();
      f.cut = 1;
      await expectLater(d.decide('plan.save', {'title': 'Clean the filters'}), throwsA(isA<NoSignal>()));
      await d.decide('plan.save', {'title': 'Clean the filters'});
      expect(f.seen.where((a) => a['kind'] == 'plan.save').length, 1);
      await d.decide('plan.save', {'title': 'Clean the filters'});
      expect(f.seen.where((a) => a['kind'] == 'plan.save').length, 2, reason: 'after an answer, the same words are a new wish');
      await d.close();
    });

    test('a page of somebody else with a 200 is no answer: nothing counts as sent or loaded', () async {
      f.html = true;
      final d = await aDesk(f, dir);
      await d.act('job.start', {'id': 'j1'});
      await d.addFile(File('${dir.path}/a.jpg')..writeAsBytesSync([1, 2, 3]));
      await d.sendNow();
      expect((d.book.value.loaded, d.book.value.online, d.book.value.toSend), (false, false, 2));
      expect(f.calls.length, lessThan(6));
      f.html = false;
      await d.sendNow();
      expect((d.book.value.loaded, d.book.value.online, d.book.value.toSend), (true, true, 0));
      await d.close();
    });

    test('a no to the first load is said in words, and goes away', () async {
      f.noSync = 'Your account is not in a company yet.';
      final d = await aDesk(f, dir);
      await d.sync();
      expect((d.book.value.loaded, d.book.value.no), (false, 'Your account is not in a company yet.'));
      f.noSync = '';
      await d.sync();
      expect((d.book.value.loaded, d.book.value.no), (true, null));
      await d.close();
    });

    test('a fault on the server keeps the order: nothing after it is sent first', () async {
      var bad = true;
      f.answer = (a) => a['kind'] == 'job.start' && bad ? {'ok': false, 'code': 'again', 'message': 'Later.'} : {'ok': true, 'result': <String, dynamic>{}};
      final d = await aDesk(f, dir);
      await d.sync();
      await d.act('job.start', {'id': 'j1'});
      await d.act('job.message', {'id': 'j1', 'text': 'x'});
      await d.sync();
      expect(f.seen, isEmpty);
      expect(d.book.value.toSend, 2);
      bad = false;
      await d.sync();
      expect([for (final a in f.seen) a['kind']], ['job.start', 'job.message']);
      await d.close();
    });

    test('the server\'s record takes the place of the phone\'s own change', () async {
      final d = await aDesk(f, dir);
      await d.sync();
      f.answer = (a) {
        f.data['jobs']!['j1'] = aJob('j1', status: 'progress')..addAll({'who': {'k': 'user', 'id': 'femi'}, '_m': 'v2'});
        return {'ok': true, 'result': {'stopped': 'Femi has this job now. Your photos, note and time are kept on it.'}};
      };
      final notes = <String>[];
      d.notes.listen((n) => notes.add(n.say));
      await d.act('job.start', {'id': 'j1'});
      await d.sync();
      expect(d.book.value.job('j1')!.who.id, 'femi');
      expect(d.book.value.acts, isEmpty);
      expect(notes.single, startsWith('Femi has this job now'));
      f.data['jobs']!.clear();
      await d.sync();
      expect(d.book.value.job('j1'), null);
      await d.close();
    });
  });

  group('sign-in', () {
    test('ten calls at once renew the keys one time only', () async {
      final kept = <Tokens?>[];
      final api = Api(base: f.url, device: 'd1', tokens: Tokens('old', 'r0', DateTime.now().subtract(const Duration(minutes: 1))), onTokens: (t) async => kept.add(t));
      await Future.wait([for (var i = 0; i < 10; i++) api.get('/pulse')]);
      expect(f.renewals, 1);
      expect(kept.single!.refresh, 'r1');
    });

    test('when it has ended the work stays, and goes out after the password', () async {
      final d = await aDesk(f, dir, tokens: Tokens('old', 'wrong', DateTime.now().add(const Duration(minutes: 9))));
      Ended? e;
      d.onEnded = (x) => e = x;
      await d.act('job.message', {'id': 'j1', 'text': 'x'});
      await d.sync();
      expect(e!.removed, false);
      expect(d.book.value.ended, isNotNull);
      expect(d.book.value.toSend, 1);
      d.api.tokens = Tokens(f.good, f.refresh, DateTime.now().add(const Duration(minutes: 9)));
      await d.back();
      expect(f.seen.length, 1);
      expect(d.book.value.ended, null);
      await d.close();
    });

    test('a phone taken off the account is told so', () async {
      f.removed = true;
      final d = await aDesk(f, dir);
      Ended? e;
      d.onEnded = (x) => e = x;
      await d.sync();
      expect(e!.removed, true);
      await d.close();
    });

    test('the phone part switched off on the server for a while ends no sign-in and loses no work', () async {
      final d = await aDesk(f, dir, tokens: Tokens('old', 'r0', DateTime.now().subtract(const Duration(minutes: 1))));
      for (final off in [404, 405, 200]) {
        f.off = off;
        await d.act('job.message', {'id': 'j1', 'text': 'x$off'});
        await d.sync();
        expect(d.book.value.ended, null, reason: 'after $off');
      }
      d.api.tokens = Tokens(f.good, f.refresh, DateTime.now().add(const Duration(minutes: 9)));
      f.off = 405;
      await d.sync();
      expect(d.book.value.toSend, 3);
      f.off = 0;
      await d.sync();
      expect((f.seen.length, d.book.value.toSend), (3, 0));
      await d.close();
    });

    test('no signal while renewing is not the end of the sign-in', () async {
      final d = await aDesk(f, dir, tokens: Tokens('old', 'r0', DateTime.now().subtract(const Duration(minutes: 1))));
      f.down = true;
      await d.sync();
      expect(d.book.value.ended, null);
      expect(d.book.value.online, false);
      await d.close();
    });
  });

  group('changes shown at once', () {
    Shelf shelf(Rec j) => {'jobs': {'j1': j}};
    Act act(String k, Rec d, [DateTime? at]) => Act(id: 'a-$k', kind: k, at: at ?? DateTime.now(), data: {'id': 'j1', ...d});

    test('only one timer runs, and a hold stops it', () {
      final s = shelf(aJob('j1'))..['jobs']!['j2'] = aJob('j2');
      final t = DateTime.now().subtract(const Duration(minutes: 10));
      apply(s, act('job.start', {}, t), 'me');
      apply(s, Act(id: 'b', kind: 'job.start', at: t.add(const Duration(minutes: 4)), data: {'id': 'j2'}), 'me');
      expect(Job(s['jobs']!['j1']!).running, false);
      expect(Job(s['jobs']!['j1']!).seconds(), 240);
      apply(s, Act(id: 'c', kind: 'job.hold', at: t.add(const Duration(minutes: 9)), data: {'id': 'j2', 'reason': 'part', 'part': 'Seal'}), 'me');
      final j2 = Job(s['jobs']!['j2']!);
      expect((j2.status, j2.running, j2.seconds()), ('hold', false, 300));
    });

    test('finish: most jobs are done, critical ones and those with a certificate wait for a check, a failed one is on hold', () {
      String end(Rec j, [Rec d = const {}]) {
        final s = shelf(j);
        apply(s, act('job.finish', {'note': 'Done', ...d}), 'me');
        return Job(s['jobs']!['j1']!).status;
      }

      expect(end(aJob('j1')), 'done');
      expect(end(aJob('j1', priority: 'Critical')), 'check');
      expect(end(aJob('j1', kind: 'PPM')), 'done');
      expect(end(aJob('j1', kind: 'PPM')..['cert'] = {'name': 'Lift certificate'}), 'check');
      expect(end(aJob('j1', kind: 'PPM')..['cert'] = {'name': 'Lift certificate'}, {'result': 'fail'}), 'hold');
    });

    test('the record from the server is never changed itself', () {
      final j = aJob('j1');
      final Shelf s = {'jobs': {'j1': j}};
      apply(s, act('job.step', {'step': 's1', 'answer': {'v': true}}), 'me');
      expect(Job(s['jobs']!['j1']!).stepsDone, 1);
      expect(Job(j).stepsDone, 0);
    });

    test('step answers mean the same as on the server', () {
      expect(judge('number', {'min': 1, 'max': 3}, {'v': '3.1'}), 'flag');
      expect(judge('number', {'min': 1}, {'v': 1}), 'ok');
      expect(judge('yesno', {'bad': 'yes'}, {'v': 'yes'}), 'flag');
      expect(judge('yesno', {}, {'v': 'no'}), 'flag');
      expect(judge('pff', {}, {'v': 'fail'}), 'fail');
      expect(judge('stop', {}, {'v': 'skip'}), 'na');
      expect(judge('tick', {}, {}), 'open');
    });
  });

  test('a scanned code: linked, a barcode on the record, one on two assets, a tag, a web address', () {
    final b = Book(me: Me({'id': 'me'}), shelf: {
      'assets': {for (final (id, name, tag) in [('a1', 'Chiller 1', 'CH-01'), ('a2', 'Chiller 2', 'CH-02')]) id: {'id': id, 'name': name, 'tag': tag, 'building': 'b1'}},
      'codes': {'QR-9': {'id': 'QR-9', 'kind': 'asset', 'target': 'a2'}, '5012345': {'id': '5012345', 'kind': 'asset', 'target': 'a1'}, '777': {'id': '777', 'kind': 'asset', 'target': 'a1', 'also': ['a2']}},
    });
    expect((resolve(b, 'QR-9')!.id, resolve(b, 'https://tag.example/QR-9/')!.id, resolve(b, 'ch-02')!.id), ('a2', 'a2', 'a2'));
    expect(resolve(b, '5012345')!.id, 'a1');
    expect(resolve(b, '5012345')!.also, isEmpty);
    expect(resolve(b, '777')!.also, ['a2']);
    expect(resolve(b, 'nobody'), null);
  });

  test('dates in words', () {
    clock = () => DateTime(2026, 12, 29, 10, 30);
    addTearDown(() => clock = DateTime.now);
    expect(dueWords(DateTime(2026, 12, 29), DateTime(2026, 12, 29, 14)), 'By 14:00 today');
    expect(dueWords(DateTime(2026, 12, 29), DateTime(2026, 12, 29, 9, 50)), '40 min late');
    expect(dueWords(DateTime(2026, 12, 29), DateTime(2026, 12, 29, 9), DateTime(2026, 12, 29, 14, 30)), 'By 09:00 today'); // a building in a country where it is still early
    expect(isLate(DateTime(2026, 12, 29), DateTime(2026, 12, 29, 9), DateTime(2026, 12, 29, 14, 30)), false);
    expect(dueWords(DateTime(2026, 12, 27), null), '2 days late');
    expect(dueWords(DateTime(2026, 12, 30), null), 'By tomorrow');
    expect(dueWords(DateTime(2026, 12, 29), null), 'Today');
    expect(dueWords(DateTime(2027, 1, 18), null), 'By 18 Jan 2027');
    expect(length(3900), '1 h 05 min');
  });

  // Android drops what it thinks nobody uses, and shows no error. Both of these were missing once, and only the finished app showed it.
  test('an alert the phone makes by itself can be shown', () {
    const main = 'android/app/src/main';
    final icon = RegExp(r"AndroidInitializationSettings\('(\w+)'\)").firstMatch(File('lib/screens/local.dart').readAsStringSync())!.group(1);
    expect(File('$main/res/drawable/$icon.xml').existsSync(), true);
    expect(File('$main/res/raw/keep.xml').readAsStringSync(), contains('@drawable/$icon"'));
    final said = File('$main/AndroidManifest.xml').readAsStringSync();
    for (final x in ['ScheduledNotificationReceiver', 'ScheduledNotificationBootReceiver', 'permission.POST_NOTIFICATIONS', 'permission.RECEIVE_BOOT_COMPLETED']) {
      expect(said, contains('$x"'));
    }
  });
}
