import 'models.dart';
import 'words.dart';

/// Something the person did: its own number, what it is, and the moment of the press.
class Act {
  Act({required this.id, required this.kind, required this.at, required this.data, this.n = 0, this.state = 'wait', this.said = '', this.facts = const {}});
  final int n;
  final String id, kind;
  final DateTime at;
  final Rec data;
  final String state, said;
  final Rec facts;

  String get job => switch (kind) {
    'ask.create' => str(data['job']),
    _ when kind.startsWith('job.') || kind.startsWith('review.') || kind == 'ticket.same' => str(data['id']),
    _ => '',
  };
  bool get waits => state == 'wait';
  bool get refused => state == 'refused';

  Act copy({int? n, String? state, String? said, Rec? facts}) => Act(id: id, kind: kind, at: at, data: data, n: n ?? this.n, state: state ?? this.state, said: said ?? this.said, facts: facts ?? this.facts);

  /// In the list of what waits to be sent.
  String get words => switch (kind) {
    'job.start' => 'Started',
    'timer.stop' => 'Timer stopped',
    'job.take' => 'Taken by you',
    'job.cannot' => 'You said you cannot do it',
    'job.safe' => 'Made safe',
    'job.step' => 'A step',
    'job.steps' => 'New steps',
    'job.hold' => 'Put on hold',
    'job.resume' => 'Work goes on',
    'job.part' => 'A part used',
    'job.finish' => 'Finished',
    'job.cert' => 'Certificate',
    'job.help' => 'A call for help',
    'job.message' => 'A message',
    'job.question' => 'A question',
    'job.paper' => 'A paper',
    'job.approve' => 'Approved',
    'job.reject' => 'Rejected',
    'job.give' => 'Given to somebody',
    'job.due' => 'A new date',
    'review.agree' => 'Work agreed',
    'review.back' => 'Sent back',
    'ticket.create' => 'A new ticket',
    'ticket.same' => 'Added to a ticket',
    'message.send' => 'A message',
    'reading.add' => 'A reading',
    'asset.status' => 'Asset status',
    'asset.save' => 'An asset',
    'asset.photo' => 'Photo of an asset',
    'part.ask' || 'ask.create' => 'A question to your manager',
    'ask.answer' => 'Your answer',
    'plan.move' || 'plan.skip' || 'plan.pause' || 'plan.resume' || 'plan.save' || 'plan.now' => 'A planned task',
    'cert.send' => 'Your certificate',
    'leave.ask' => 'Leave',
    'handover.send' => 'Handover',
    _ => 'A change',
  };
}

/// Records by kind, then by id.
typedef Shelf = Map<String, Map<String, Rec>>;

/// What a step's answer means. The same rule as on the server, so the phone can say it without a signal.
String judge(String kind, Rec spec, Rec a) {
  final v = a['v'];
  if (v == null || v == '' || (v is List && v.isEmpty)) return a['na'] == true ? 'na' : 'open';
  switch (kind) {
    case 'number':
      final x = num.tryParse('$v');
      if (x == null) return 'open';
      final lo = num.tryParse('${spec['min']}'), hi = num.tryParse('${spec['max']}');
      return (lo != null && x < lo) || (hi != null && x > hi) ? 'flag' : 'ok';
    case 'yesno':
      return '$v'.toLowerCase() == '${spec['bad'] ?? 'no'}'.toLowerCase() ? 'flag' : 'ok';
    case 'pff' || 'stop':
      return const {'pass': 'ok', 'ok': 'ok', 'flag': 'flag', 'fail': 'fail', 'skip': 'na'}['$v'.toLowerCase()] ?? 'ok';
  }
  return 'ok';
}

/// Puts what this person did on top of what the server sent, so a press shows at once. Nothing here is
/// kept: when the server has answered, its own record takes the place of these.
void apply(Shelf s, Act a, String me, {String team = ''}) {
  final d = a.data, at = a.at.toUtc().toIso8601String();
  Map<String, Rec> kind(String k) => s.putIfAbsent(k, () => {});

  /// A copy to change: the server's own record stays as it came.
  Rec? open(String k, Object? id) {
    final r = kind(k)[str(id)];
    return r == null ? null : kind(k)[str(id)] = {...r};
  }

  void run(Rec j) => j['timer'] = {...rec(j['timer']), 'since': at, 'by': me};
  void rest(Rec j) {
    final t = Job(j);
    if (!t.running) return;
    j['timer'] = {'seconds': t.seconds(a.at), 'since': '', 'by': ''};
  }

  /// One timer at a time: starting here stops the others.
  void only(String id) {
    for (final k in kind('jobs').keys.toList()) {
      final j = kind('jobs')[k]!;
      if (k != id && str(rec(j['timer'])['since']).isNotEmpty) rest(open('jobs', k)!);
    }
  }

  List<Rec> refs(Object? files, String step) => [for (final f in recs(files)) {'id': f['id'], 'name': f['name'], 'title': f['title'] ?? '', 'kind': 'update', 'at': at, 'by': me, 'step': step}];
  void addFiles(Rec j, Object? files, [String step = '']) {
    final L = refs(files, step);
    if (L.isNotEmpty) j['files'] = [...recs(j['files']), ...L];
  }

  void say(Rec j, String text, [Object? files, bool share = false]) => j['messages'] = [...recs(j['messages']), {'id': a.id, 'by': me, 'at': at, 'text': text, 'files': recs(files), if (share) 'share': true, '_wait': a.waits}];

  final j = a.job.isEmpty ? null : open('jobs', a.job);
  if (j != null) j['_wait'] = a.waits || j['_wait'] == true;

  switch (a.kind) {
    case 'job.start' || 'job.resume' when j != null:
      j['status'] = 'progress';
      j.remove('hold');
      if (str(j['started']).isEmpty) j['started'] = at;
      if (str(rec(j['who'])['k']) != 'user') j['who'] = {'k': 'user', 'id': me};
      run(j);
      only(a.job);
    case 'timer.stop' when j != null:
      rest(j);
    case 'job.take' when j != null:
      j['who'] = {'k': 'user', 'id': me};
    case 'job.cannot' when j != null:
      rest(j);
      j['who'] = {'k': team.isEmpty ? '' : 'team', 'id': team};
      j['_left'] = true;
    case 'job.give' when j != null:
      j['who'] = {...rec(d['to']), if (str(d['name']).isNotEmpty) 'name': d['name']};
    case 'job.due' when j != null:
      final x = str(d['due']);
      j['due'] = x.length >= 10 ? x.substring(0, 10) : x;
      j.remove('dueT');
      j['dueAt'] = x.length >= 16 ? x.substring(11, 16) : '';
    case 'job.safe' when j != null:
      j['safe'] = {'by': me, 'at': at, 'did': d['did']};
      addFiles(j, d['files']);
    case 'job.step' when j != null:
      j['steps'] = [
        for (final x in recs(j['steps']))
          if (x['id'] == d['step'])
            () {
              final ans = rec(d['answer']), st = judge(str(x['k']), rec(x['spec']), ans);
              final y = {...x, 'done': st != 'open'}..remove('back');
              return st == 'open' ? (y..remove('answer')) : (y..['answer'] = {...ans, 'state': st, 'by': me, 'at': at});
            }()
          else
            x,
      ];
      addFiles(j, rec(d['answer'])['files'], str(d['step']));
    case 'job.steps' when j != null:
      j['steps'] = [...recs(j['steps']), for (final (i, x) in recs(d['steps']).indexed) {'id': '${a.id}:$i', 't': x['t'], 'k': x['k'] ?? 'tick', 'spec': x['spec'] ?? {}, 'done': false, '_wait': true}];
    case 'job.hold' when j != null:
      rest(j);
      j['status'] = 'hold';
      j['hold'] = {'reason': d['reason'], 'note': d['note'] ?? '', 'part': d['part'] ?? '', 'back': d['back'] ?? '', 'by': me, 'at': at};
      addFiles(j, d['files']);
    case 'job.part' when j != null:
      final id = str(d['part']), qty = d['qty'] ?? 1;
      final stock = recs(j['stock']).where((x) => x['id'] == id).firstOrNull;
      final had = recs(j['parts']).any((x) => x['part'] == id && x['used'] != true);
      j['parts'] = had
          ? [for (final x in recs(j['parts'])) x['part'] == id && x['used'] != true ? {...x, 'used': true, 'qty': qty} : x]
          : [...recs(j['parts']), {'part': id, 'name': stock?['name'] ?? d['name'] ?? 'Part', 'qty': qty, 'used': true, 'stock': stock?['stock'] ?? 0}];
      j['stock'] = [for (final x in recs(j['stock'])) x['id'] == id ? {...x, 'stock': (int_(x['stock']) - int_(qty)).clamp(0, 1 << 30)} : x];
    case 'job.finish' when j != null:
      rest(j);
      final job = Job(j), res = str(d['result']);
      j['finish'] = {'note': d['note'], 'said': d['said'] ?? '', 'seconds': d['seconds'] ?? 0, 'oneVisit': d['oneVisit'], 'result': res, 'by': me, 'at': at};
      if (res == 'fail') {
        j['status'] = 'hold';
        j['hold'] = {'reason': 'repair', 'note': d['note'], 'part': '', 'back': '', 'by': me, 'at': at};
      } else if (job.mustCheck) {
        j['status'] = 'check';
        j['review'] = {'state': 'waiting', 'by': me, 'at': at, 'note': '', 'waits': res == 'later' ? 'certificate' : ''};
      } else {
        j['status'] = 'done';
        j['done'] = at;
      }
      addFiles(j, d['photos']);
      addFiles(j, d['reports']);
    case 'job.cert' when j != null:
      if (j['review'] is Map) j['review'] = {...rec(j['review']), 'waits': ''};
      addFiles(j, [if (d['file'] is Map) d['file']]);
    case 'job.paper' when j != null:
      j['files'] = [...recs(j['files']), for (final f in refs(d['files'], '')) {...f, 'kind': 'wo:${d['kind'] ?? 'paper'}', 'title': d['name'] ?? ''}];
      if (d['kind'] == 'permit') {
        j['checks'] = [for (final c in recs(j['checks'])) c['key'] == 'permit' ? {'key': 'permit', 'state': 'ok', 'title': c['title'], 'head': '', 'text': d['name'] ?? 'Added'} : c];
      }
    case 'job.help' when j != null:
      j['help'] = {...strs(j['help']), ...strs(d['users'])}.toList();
      say(j, str(d['note']).isEmpty ? 'I need help here.' : str(d['note']));
    case 'job.message' when j != null:
      say(j, str(d['text']), d['files'], d['share'] == true);
    case 'job.question' when j != null:
      j['question'] = {'to': d['to'], 'text': d['text'], 'state': 'waiting', 'answer': '', 'by': me, 'at': at};
    case 'job.approve' when j != null:
      j['status'] = 'approved';
      if (d['who'] is Map) j['who'] = d['who'];
      if (str(d['priority']).isNotEmpty) j['priority'] = d['priority'];
    case 'job.reject' when j != null:
      j['status'] = 'rejected';
      j['why'] = d['why'];
    case 'review.agree' when j != null:
      j['status'] = 'done';
      j['done'] = at;
      if (j['review'] is Map) j['review'] = {...rec(j['review']), 'state': 'agreed', 'decidedBy': me};
    case 'review.back' when j != null:
      j['status'] = 'progress';
      j['review'] = {...rec(j['review']), 'state': 'back', 'decidedBy': me, 'note': d['note']};
      final again = strs(d['steps']);
      j['steps'] = [for (final x in recs(j['steps'])) again.contains(x['id']) ? ({...x, 'done': false, 'back': d['note']}..remove('answer')) : x];
    case 'ticket.same' when j != null:
      if (str(d['words']).isNotEmpty || recs(d['photos']).isNotEmpty) say(j, str(d['words']), d['photos']);
    case 'ticket.create':
      final as_ = kind('assets')[str(d['asset'])];
      kind('jobs')[str(d['id'])] = {
        'id': d['id'], 'ref': 'New', 'ticket': true, 'from': '', 'title': d['title'], 'status': 'await', 'priority': d['priority'] ?? 'Medium', 'kind': 'Adhoc',
        'building': d['building'] ?? as_?['building'] ?? '', 'asset': d['asset'] ?? '', 'assetName': as_?['name'] ?? '', 'tag': as_?['tag'] ?? '', 'category': as_?['category'] ?? '',
        'place': str(d['place']).isNotEmpty ? d['place'] : as_?['place'] ?? '', 'due': '', 'dueAt': '', 'who': {'k': '', 'id': ''}, 'vendor': '', 'vendorName': '',
        'raised': at, 'by': {'k': 'user', 'id': me, 'name': ''}, 'started': '', 'done': '', 'full': true, 'say': d['words'] ?? '', 'steps': const [], 'files': refs(d['photos'], ''), 'messages': const [], '_wait': a.waits,
      };
    case 'ask.create' || 'part.ask':
      final id = str(d['ask'] ?? d['id']).isEmpty ? a.id : str(d['ask'] ?? d['id']);
      kind('asks')[id] = {'id': id, 'kind': a.kind == 'part.ask' ? 'part' : d['kind'], 'check': d['check'] ?? '', 'text': d['text'] ?? d['note'] ?? '', 'data': d, 'job': d['job'] ?? '', 'plan': '', 'by': me, 'at': at, 'state': 'waiting', 'answer': ''};
    case 'ask.answer':
      final q = open('asks', d['id']);
      if (q != null) q.addAll({'state': d['yes'] == true ? 'yes' : 'no', 'answer': d['text'] ?? '', 'answeredBy': me, 'answeredAt': at});
    case 'message.send':
      final to = strs(d['people']);
      var id = str(d['thread']);
      id = id.isNotEmpty ? id : kind('threads').values.where((t) => {...strs(t['people'])}.containsAll(to) && strs(t['people']).length == to.length).map((t) => str(t['id'])).firstOrNull ?? 'new:${to.join(',')}';
      final t = open('threads', id) ?? (kind('threads')[id] = {'id': id, 'name': d['name'] ?? '', 'people': to, 'read': <String, dynamic>{}, 'new': 0, 'messages': const []});
      t['messages'] = [...recs(t['messages']), {'id': a.id, 'by': me, 'at': at, 'text': d['text'] ?? '', 'files': recs(d['files']), 'refs': recs(d['refs']), 'ticket': '', '_wait': a.waits}];
    case 'read.mark':
      final th = str(d['thread']);
      if (th.startsWith('job:')) {
        open('jobs', th.substring(4))?['new'] = 0;
      } else {
        open('threads', th)?['new'] = 0;
      }
    case 'alert.read':
      final ids = strs(d['ids']);
      for (final k in kind('alerts').keys.toList()) {
        if (d['all'] == true || ids.contains(k)) open('alerts', k)!['read'] = true;
      }
    case 'asset.status':
      open('assets', d['id'])?['status'] = d['status'];
    case 'asset.save':
      final id = str(d['id']).isEmpty ? a.id : str(d['id']);
      final old = open('assets', id) ?? (kind('assets')[id] = {'id': id, 'status': 'Active'});
      for (final k in ['name', 'tag', 'building', 'category']) {
        if (str(d[k]).isNotEmpty) old[k] = d[k];
      }
    case 'code.link':
      kind('codes')[str(d['code'])] = {'id': d['code'], 'kind': 'asset', 'target': d['id'], 'building': '', 'label': ''};
    case 'plan.move' || 'plan.pause':
      final p = open('plans', d['id']);
      if (p != null && a.kind == 'plan.move') p['next'] = d['to'];
      if (p != null && a.kind == 'plan.pause') p['paused'] = {'until': d['until'], 'why': d['why'], 'by': me};
    case 'plan.resume':
      open('plans', d['id'])?.remove('paused');
    case 'cert.send':
      kind('cards')[a.id] = {'id': a.id, 'user': me, 'name': d['name'], 'no': d['no'] ?? '', 'by': d['by'] ?? '', 'issued': d['issued'] ?? '', 'expires': d['expires'] ?? '', 'file': rec(d['file'])['id'] ?? '', 'check': 'waiting', 'why': ''};
    case 'cert.check':
      open('cards', d['id'])?['check'] = d['yes'] == true ? 'ok' : 'no';
    case 'status.set':
      open('people', me)?.addAll({'status': d['status'], 'until': d['until'] ?? ''});
    case 'person.photo':
      open('people', me)?['face'] = rec(d['file'])['id'] ?? '';
    case 'handover.seen':
      open('handovers', d['id'])?['seen'] = at;
    case 'handover.send':
      kind('handovers')[a.id] = {'id': a.id, 'from': me, 'to': d['to'], 'note': d['note'], 'items': d['items'], 'at': at, 'seen': ''};
  }
}

/// The start checks once more on the phone: only the hours can change by themselves while there is no signal.
List<Check> checksNow(Job j) {
  final w = j.windows, now = clock();
  if (w.isEmpty) return j.checks;
  bool open(Rec x) {
    final t = hm(now), a = str(x['from']), b = str(x['to']);
    return (x['days'] as List? ?? const [1, 2, 3, 4, 5, 6, 7]).contains(now.weekday) && (a.compareTo(b) < 0 ? t.compareTo(a) >= 0 && t.compareTo(b) < 0 : t.compareTo(a) >= 0 || t.compareTo(b) < 0);
  }

  final ok = w.any(open), x = w.first;
  return [
    for (final c in j.checks)
      if (c.key != 'hours' || c.text.startsWith('Allowed once'))
        c
      else if (ok)
        Check({'key': 'hours', 'state': 'ok', 'title': c.title, 'head': '', 'text': 'From ${x['from']} to ${x['to']}'})
      else
        Check({'key': 'hours', 'state': 'stop', 'title': c.title, 'head': 'Work is not allowed at this time', 'text': '${str(x['why']).isEmpty ? '' : '${x['why']}. '}This place allows it from ${x['from']} to ${x['to']} only.', 'ask': true, 'from': x['from'], 'to': x['to']}),
  ];
}
