import 'dart:convert';
import 'dart:io';

import 'package:hoistra/core/api.dart';
import 'package:hoistra/core/db.dart';
import 'package:hoistra/core/desk.dart';
import 'package:hoistra/core/keys.dart';
import 'package:hoistra/core/models.dart';

/// A small server on this computer that behaves like the real one, and can be told to fail.
class FakeServer {
  late HttpServer s;
  final seen = <Rec>[]; // every action, as it came
  final files = <String, int>{};
  final calls = <String>[];
  Map<String, Map<String, Rec>> data = {'jobs': {}};
  Rec Function(Rec action)? answer;
  int cut = 0; // so many answers are lost after the work was done
  bool down = false, removed = false;
  int off = 0; // every call gets this answer: the phone part of the server is switched off
  int noFiles = 0; // files get this answer
  bool html = false; // every call gets a page of somebody else, with a 200
  String noSync = ''; // the answer to /sync is no, in these words
  Duration slowFiles = Duration.zero;
  int renewals = 0;
  String good = 'a0', refresh = 'r0';
  Duration wait = Duration.zero;

  String get url => 'http://127.0.0.1:${s.port}';

  Future<void> start([int port = 0]) async {
    s = await HttpServer.bind('127.0.0.1', port);
    s.listen(_go);
  }

  Future<void> _go(HttpRequest q) async {
    final p = q.uri.path.replaceFirst('/api/phone/v1', '');
    calls.add('${q.method} $p');
    var raw = await q.fold<List<int>>([], (a, b) => a..addAll(b));
    if (q.headers.value('content-encoding') == 'gzip') raw = gzip.decode(raw);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    Future<void> say(int code, Object body) async {
      q.response.statusCode = code;
      q.response.headers.contentType = ContentType.json;
      q.response.write(jsonEncode(body));
      await q.response.close();
    }

    if (down) return say(502, {});
    if (html) {
      q.response.write('<html><body>Hotel Wi-Fi: please sign in</body></html>');
      return q.response.close();
    }
    if (off > 0) return say(off, {'detail': 'Not Found'});
    if (p == '/auth/refresh') {
      renewals++;
      if ((jsonDecode(utf8.decode(raw)) as Map)['refresh'] != refresh) return say(401, {'message': 'Sign in again.'});
      good = 'a$renewals';
      refresh = 'r$renewals';
      return say(200, {'access': good, 'refresh': refresh, 'expires': 1800});
    }
    if (removed) return say(401, {'message': 'This phone was taken off your account. Sign in again or ask your manager.'});
    if (q.headers.value('authorization') != 'Bearer $good') return say(401, {'message': 'Sign in.'});
    if (q.method == 'PUT' && noFiles > 0) return say(noFiles, {'message': 'Not this one.'});
    if (q.method == 'PUT') {
      await Future<void>.delayed(slowFiles);
      files[p.split('/').last] = raw.length;
      return say(200, {'id': p.split('/').last});
    }
    if (p == '/actions') {
      final out = [];
      for (final a in recs((jsonDecode(utf8.decode(raw)) as Map)['actions'])) {
        final again = seen.any((x) => x['id'] == a['id']);
        if (!again) seen.add(a);
        out.add({'id': a['id'], ...(answer?.call(a) ?? {'ok': true, 'result': <String, dynamic>{}})});
        if (out.last['code'] == 'again') {
          seen.removeWhere((x) => x['id'] == a['id']);
          break;
        }
      }
      if (cut > 0) {
        cut--;
        final sock = await q.response.detachSocket(writeHeaders: false);
        sock.destroy();
        return;
      }
      return say(200, {'results': out});
    }
    if (p == '/pulse') return say(200, {'pulse': '${seen.length}'});
    if (p == '/sync' && noSync.isNotEmpty) return say(403, {'message': noSync});
    if (p == '/sync') {
      final have = rec((jsonDecode(utf8.decode(raw)) as Map)['have']);
      final kinds = <String, Object>{};
      data.forEach((k, m) {
        final old = rec(have[k]);
        final put = [for (final r in m.values) if (old[r['id']] != r['_m']) r], gone = [for (final i in old.keys) if (!m.containsKey(i)) i];
        if (put.isNotEmpty || gone.isNotEmpty) kinds[k] = {'put': put, 'gone': gone};
      });
      return say(200, {'me': {'id': 'me', 'name': 'Maya Torres', 'team': 't1'}, 'pulse': '${seen.length}', 'kinds': kinds});
    }
    return say(404, {'message': 'Not here.'});
  }

  Future<void> stop() => s.close(force: true);
}

Rec aJob(String id, {String status = 'approved', String priority = 'High', String kind = 'Adhoc', List<Rec>? steps}) => {
  'id': id, 'ref': 'WO-1', 'title': 'Pump leaks', 'status': status, 'priority': priority, 'kind': kind, 'who': {'k': 'user', 'id': 'me'}, 'full': true,
  'steps': steps ?? [
    {'id': 's1', 't': 'Shut the valve', 'k': 'tick', 'spec': <String, dynamic>{}, 'done': false},
    {'id': 's2', 't': 'Pressure', 'k': 'number', 'spec': {'min': 1, 'max': 3, 'unit': 'bar'}, 'done': false},
  ],
  'files': <Rec>[], 'messages': <Rec>[], 'timer': {'seconds': 0, 'since': '', 'by': ''}, '_m': 'v1',
};

Future<Desk> aDesk(FakeServer f, Directory dir, {Db? db, Tokens? tokens}) async {
  final d = Desk(
    db: db ?? Db.memory(),
    api: Api(base: f.url, device: 'd1', tokens: tokens ?? Tokens(f.good, f.refresh, DateTime.now().add(const Duration(minutes: 20)))),
    dir: Directory('${dir.path}/files'),
    me: Me({'id': 'me', 'name': 'Maya Torres'}),
  );
  await d.load();
  return d;
}
