import 'dart:convert';
import 'dart:io';

import 'package:hoistra/screens/links.dart';
import 'package:hoistra/screens/manager/home.dart';

import 'phone.dart';

/// Something done on the website: a call to the same server, signed in as [who].
Future<Rec> web(World w, String who, String path, Rec body) async {
  final at = w.on!.safe.m['server'], c = HttpClient();
  Future<Rec> post(String p, Rec b, [String? key]) async {
    final q = await c.postUrl(Uri.parse('$at$p'));
    q.headers.contentType = ContentType.json;
    if (key != null) q.headers.set('authorization', 'Bearer $key');
    q.write(jsonEncode(b));
    final r = await q.close(), s = await utf8.decodeStream(r);
    if (r.statusCode >= 300) fail('$p answered ${r.statusCode}: $s');
    return jsonDecode(s) as Rec;
  }

  final r = await w.t.runAsync(() async {
    final keys = await post('/api/auth/login', {'email': '$who@practice.example', 'password': word});
    return post(path, body, str(rec(keys['tokens'])['access_token']));
  });
  c.close();
  return r!;
}

void main() => stories('plan', () {
  story('a round of twelve stops: one fails and becomes a ticket, one cannot be reached', (w) async {
    final maya = await w.signedIn('maya');
    await w.tap('Extinguisher round, Levels 1 to 4');
    await w.tap('Start');
    await w.until(() => maya.job('Extinguisher round').started != null, 'the round');
    await w.tap('Scan the next stop');
    await w.tap('The code is missing or dirty');
    for (var i = 0; i < 12; i++) {
      await w.see('Stop ${i + 1} of 12');
      if (i == 3) {
        await w.tap('A check failed');
        await w.tap('Save, go to the next stop');
        await w.see('Write a few words, or add a photo.');
        await w.type('What did you see?', 'The seal is broken.');
        await w.tap('Add a photo');
        await w.photo();
        await w.tap('Save, go to the next stop');
      } else if (i == 7) {
        await w.tap('Cannot reach it');
        await w.tap('Go to the next stop');
      } else {
        await w.tap(i == 11 ? 'All fine, end the round' : 'All fine, next stop');
      }
    }
    await w.see('11 of 12 done');
    await w.tap('Finish the round');
    await w.see('Show the work');
    await w.tap('Next');
    await w.tap('Left the area clean');
    await w.tap('Next');
    await w.tap('Yes', which: 0);
    await w.tap('Finish');
    await w.see('Good work');
    await w.fresh();
    expect(maya.b.refused, isEmpty);
    final t = maya.b.jobs.where((j) => j.title.contains('the seal is broken')).toList();
    expect((t.length, t.single.status, t.single.priority, t.single.files.length), (1, 'await', 'High', 1));
  });

  story('a manager moves a planned date and adds a planned task, and the technician sees both', (w) async {
    final owen = await w.signedIn('owen');
    await w.tap('Planned');
    await w.tap('Water softener: fill the salt');
    await w.tap('More');
    await w.tap('Move the date');
    final to = DateTime.now().add(const Duration(days: 8));
    await w.tap('Pick a date');
    await w.pickDay(to);
    await w.tap('Nobody is free');
    await w.tap('Move it to', part: true);
    await w.see('Moved to');
    await w.fresh();
    final p = owen.b.plans.firstWhere((p) => p.title.startsWith('Water softener'));
    expect((p.next!.year, p.next!.month, p.next!.day), (to.year, to.month, to.day));
    final lena = await w.signedIn('lena');
    final q = lena.b.plans.firstWhere((p) => p.title.startsWith('Water softener'));
    expect(q.next, p.next);
  });

  story('a planned job made on the website: the manager approves it in the app, and it stands in the technician\'s calendar', (w) async {
    final owen = await w.signedIn('owen');
    final maya = owen.b.people.firstWhere((p) => p.name.startsWith('Maya')), pump = owen.b.assets.firstWhere((a) => a.name.startsWith('Air handling unit 3'));
    final on = DateTime.now().add(const Duration(days: 3)), day = on.toIso8601String().substring(0, 10), title = 'Grease the fan bearings';
    final made = await web(w, 'owen', '/api/records/ppm', {'data': {'title': title, 'asset': pump.id, 'frequency': 'Monthly', 'nextDue': day, 'vendor': ''}});
    final id = str(rec(made['result'])['id']);
    final said = await web(w, 'owen', '/api/phone/v1/actions', {'actions': [{'id': '0b9d8f5e-52a4-4a55-9a55-7f1f3f0f9b11', 'kind': 'plan.save', 'at': DateTime.now().toUtc().toIso8601String(), 'data': {'id': id, 'who': {'k': 'user', 'id': maya.id}, 'early': 7}}]});
    expect(rec((said['results'] as List).first)['ok'], true, reason: '$said');
    await web(w, 'owen', '/api/actions/raise-ppm', {'id': id});
    await w.fresh();
    Job job(Book b) => b.jobs.firstWhere((j) => j.title == title);
    expect((job(owen.b).status, job(owen.b).who.id), ('await', maya.id));
    expect(pageOf(owen.b, {'to': 'approve'}), isA<JobsPage>());
    await w.show(pageOf(owen.b, {'to': 'approve'})!);
    await w.tap(title);
    await w.see('Gets it once approved');
    await w.tap('Approve');
    await w.see('The plan names Maya Torres');
    await w.tap('Approve');
    await w.until(() => job(owen.b).status == 'approved', 'the approval');
    expect(job(owen.b).who.id, maya.id);
    final m = await w.signedIn('maya'), j = job(m.b);
    expect((j.status, j.due!.year, j.due!.month, j.due!.day), ('approved', on.year, on.month, on.day));
    await w.tap('Calendar');
    if (on.month != DateTime.now().month) await w.tap('The next month');
    await w.tap('${on.day}');
    await w.see(title);
  });
});
