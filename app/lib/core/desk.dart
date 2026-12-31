import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show BooleanExpressionOperators, OrderingTerm, Value;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import 'api.dart';
import 'db.dart';
import 'effects.dart';
import 'models.dart';
import 'words.dart';

const kinds = ['jobs', 'plans', 'asks', 'alerts', 'threads', 'handovers', 'cards'];
const whole = ['assets', 'codes', 'people', 'buildings', 'teams'];

/// What the screens read: the server's records with this person's own work on top.
@immutable
class Book {
  const Book({required this.me, required this.shelf, this.acts = const [], this.files = const [], this.online = true, this.busy = false, this.loaded = false, this.updated, this.ended, this.no, this.server = const {}, this.guests = const {}});
  final Me me;
  final Shelf shelf;
  final List<Act> acts;
  final List<FileRow> files;

  /// The last call reached the server.
  final bool online;
  final bool busy;

  /// The first full answer has come, now or on an earlier day.
  final bool loaded;
  final DateTime? updated;

  /// The sign-in has ended; the work stays here until the password is typed again.
  final String? ended;

  /// Why the server does not give this person anything new, in its own words.
  final String? no;
  final Rec server;

  /// People who worked through a vendor's link: number and name.
  final Map<String, String> guests;

  Map<String, Rec> of(String kind) => shelf[kind] ?? const {};
  Iterable<Job> get jobs => of('jobs').values.map(Job.new);
  Job? job(String id) => of('jobs')[id] == null ? null : Job(of('jobs')[id]!);
  Iterable<Plan> get plans => of('plans').values.map(Plan.new);
  Plan? plan(String id) => of('plans')[id] == null ? null : Plan(of('plans')[id]!);
  Iterable<Asset> get assets => of('assets').values.map(Asset.new);
  Asset? asset(String id) => of('assets')[id] == null ? null : Asset(of('assets')[id]!);
  Iterable<Building> get buildings => of('buildings').values.map(Building.new);
  Building? building(String id) => of('buildings')[id] == null ? null : Building(of('buildings')[id]!);
  Iterable<Person> get people => of('people').values.map(Person.new);
  Person? person(String id) => of('people')[id] == null ? null : Person(of('people')[id]!);
  Iterable<Team> get teams => of('teams').values.map(Team.new);
  Team? team(String id) => of('teams')[id] == null ? null : Team(of('teams')[id]!);
  Iterable<Ask> get asks => of('asks').values.map(Ask.new);
  Iterable<Talk> get talks => of('threads').values.map(Talk.new);
  Iterable<Card> get cards => of('cards').values.map(Card.new);
  List<AlertRec> get alerts => of('alerts').values.map(AlertRec.new).toList()..sort((a, b) => b.at.compareTo(a.at));

  /// A person's name, "You" for the person who holds the phone.
  String name(String id, {bool you = true}) => id == me.id && you ? 'You' : person(id)?.name ?? guests[id] ?? (id == me.id ? me.name : 'Someone');
  String nameOf(Who w) => switch (w.k) {
    'user' => w.id == me.id ? 'You' : person(w.id)?.name ?? (w.name.isEmpty ? 'Someone' : w.name),
    'team' => team(w.id)?.name ?? (w.name.isEmpty ? 'The team' : w.name),
    '' => w.name.isEmpty ? 'Nobody yet' : w.name,
    _ => w.name.isEmpty ? 'A vendor' : w.name,
  };

  /// Is this job in my hands: mine, or my team's and free to take?
  bool mine(Job j) => j.who.k == 'user' && j.who.id == me.id;
  bool myTeam(Job j) => j.who.k == 'team' && (team(j.who.id)?.people.contains(me.id) ?? j.who.id == me.team);

  /// The job whose timer runs now.
  Job? get running => jobs.where((j) => j.running && str(j.timer['by']) == me.id).firstOrNull;

  List<Act> get waiting => [for (final a in acts) if (a.waits) a];
  List<Act> get refused => [for (final a in acts) if (a.refused) a];
  List<FileRow> get filesWaiting => [for (final f in files) if (f.state == 'wait') f];
  int get toSend => waiting.length + filesWaiting.length;

  /// Photos and papers that did not reach Hoistra and will not go by themselves.
  List<FileRow> get filesRefused => [for (final f in files) if (f.state == 'refused' || f.state == 'lost') f];

  /// What could not be saved and needs a look.
  int get toLook => refused.length + filesRefused.length;
  bool get readOnly => me.readOnly;
}

/// @WO-000015 in a message names a work order. The server reads it the same way.
final tagMark = RegExp(r'(?<![\w@])@([A-Za-z0-9](?:[\w./#-]*[A-Za-z0-9])?)');

/// The number made from the record's own id, for a work order without a plain number of its own.
String _short(Job j) => '${j.ticket ? 'T' : 'WO'}-${j.id.length < 6 ? j.id : j.id.substring(0, 6)}'.toUpperCase();
bool _is(Job j, String name) => j.ref.toUpperCase() == name.toUpperCase();

/// The work order with this number, of those on the phone.
Job? tagFor(Book b, String name) => b.jobs.where((j) => _is(j, name)).firstOrNull ?? b.jobs.where((j) => _short(j) == name.toUpperCase()).firstOrNull;

/// What to write after the @ for this work order: its number, or the short one when the number has odd signs or belongs to two of them.
String tagName(Book b, Job j) => tagMark.firstMatch('@${j.ref}')?[0] == '@${j.ref}' && !b.jobs.any((x) => x.id != j.id && _is(x, j.ref)) ? j.ref : _short(j);

/// The work orders a message names: what was typed, and the job as it stands now. The server finds them; a message that still waits is read here.
Map<String, Job> tagsOf(Book b, Msg m) {
  if (!m.text.contains('@')) return const {};
  final sent = {for (final x in m.tags) str(x['t']): Job(x)};
  Job? one(String t) => sent[t] == null ? tagFor(b, t) : b.job(sent[t]!.id) ?? sent[t];
  return {for (final x in tagMark.allMatches(m.text)) x[1]!: ?one(x[1]!)};
}

/// One person's work on this phone: the store, the list to send, and the updater.
class Desk {
  Desk({required this.db, required this.api, required this.dir, required Me me}) : _me = me {
    book = ValueNotifier(Book(me: me, shelf: const {}));
  }

  final Db db;
  final Api api;

  /// The folder for this person's photos and papers.
  final Directory dir;
  Me _me;
  late final ValueNotifier<Book> book;
  void Function(Ended)? onEnded;

  final Shelf _base = {};
  final Map<String, String> _marks = {}; // whole lists: kind -> sign of the version we hold
  List<Act> _acts = [];
  List<FileRow> _files = [];
  bool _online = true, _loaded = false, _closed = false;
  int _busy = 0;
  DateTime? _updated;
  String? _ended, _no;
  Rec _server = {};
  String _pulse = '';
  final Map<String, String> _guests = {};
  void _meet(Rec job) => rec(job['guests']).forEach((k, v) => _guests[k] = str(v));

  Future<void> load() async {
    for (final r in await db.select(db.records).get()) {
      if (r.kind == 'page') continue;
      (_base[r.kind] ??= {})[r.id] = (jsonDecode(r.data) as Map).cast<String, dynamic>()..['_m'] = r.mark;
    }
    for (final k in whole) {
      final m = await db.get('mark:$k');
      if (m != null) _marks[k] = m;
    }
    final me = await db.get('me');
    if (me != null) {
      _me = Me((jsonDecode(me) as Map).cast<String, dynamic>());
      _loaded = true;
    }
    _updated = when(await db.get('updated'));
    _acts = [for (final a in await (db.select(db.outbox)..orderBy([(t) => OrderingTerm.asc(t.n)])).get()) _act(a)];
    _files = await db.select(db.files).get();
    _emit();
  }

  static Act _act(ActRow r) => Act(n: r.n, id: r.id, kind: r.kind, at: DateTime.parse(r.at), data: (jsonDecode(r.data) as Map).cast<String, dynamic>(), state: r.state, said: r.said, facts: r.facts.isEmpty ? {} : (jsonDecode(r.facts) as Map).cast<String, dynamic>());

  void _emit() {
    if (_closed) return;
    final Shelf view = {for (final e in _base.entries) e.key: {...e.value}};
    (_base['jobs'] ?? const <String, Rec>{}).values.forEach(_meet);
    var me = _me;
    for (final a in _acts) {
      if (a.refused) continue;
      apply(view, a, _me.id, team: _me.team);
      if (a.kind == 'settings.set') me = Me({...me.m, 'settings': {...me.settings, ...rec(a.data['data'])}});
    }
    book.value = Book(me: me, shelf: view, acts: _acts, files: _files, online: _online, busy: _busy > 0, loaded: _loaded, updated: _updated, ended: _ended, no: _no, server: _server, guests: _guests);
  }

  // ---------------------------------------------------------------- doing things

  /// Saves what the person did on the phone, shows it at once, and sends it as soon as there is signal.
  Future<Act> act(String kind, Rec data, {String? id, DateTime? at}) async {
    final a = Act(id: id ?? newId(), kind: kind, at: at ?? DateTime.now(), data: data);
    final n = await db.into(db.outbox).insert(OutboxCompanion.insert(id: a.id, kind: kind, at: a.at.toUtc().toIso8601String(), data: jsonEncode(data)));
    final saved = a.copy(n: n);
    _acts = [..._acts, saved];
    _emit();
    unawaited(sync());
    return saved;
  }

  /// Waits a little for the server's word on something just done. Without signal it comes back still waiting.
  Future<Act> settled(String id, {Duration most = const Duration(seconds: 6)}) async {
    Act? now() => _acts.where((a) => a.id == id).firstOrNull;
    final end = DateTime.now().add(most);
    while (DateTime.now().isBefore(end)) {
      final a = now();
      if (a == null || !a.waits) return a ?? Act(id: id, kind: '', at: DateTime.now(), data: {}, state: 'done');
      if (!_online && !_syncing) return a;
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    return now() ?? Act(id: id, kind: '', at: DateTime.now(), data: {}, state: 'done');
  }

  /// A decision whose answer got lost on the way. The same one pressed again keeps its number, so the server does not do it twice.
  ({String what, String id})? _lost;

  /// For decisions that need the server's yes first: approve, give, answer. Nothing is kept when there is no signal.
  Future<Rec> decide(String kind, Rec data, {String? id}) async {
    if (_acts.any((a) => a.waits)) await sync();
    final same = '$kind ${jsonEncode(data)}';
    final a = Act(id: id ?? (_lost?.what == same ? _lost!.id : newId()), kind: kind, at: DateTime.now(), data: data, state: 'done');
    final Rec r;
    try {
      r = await api.post('/actions', {'sentAt': DateTime.now().toUtc().toIso8601String(), 'actions': [_wire(a)]});
      _seen(true);
    } on NoSignal {
      _lost = (what: same, id: a.id);
      _seen(false);
      throw const NoSignal('No signal. This needs an answer from the server, so try again when you are connected.');
    } on Ended catch (e) {
      _end(e);
      rethrow;
    }
    final x = recs(r['results']).firstOrNull ?? {'code': 'again', 'message': 'The server does not answer just now. Try again.'};
    _lost = null;
    if (x['ok'] != true) {
      if (x['code'] == 'again' || x['code'] == 'fault') throw NoSignal(str(x['message']));
      unawaited(sync());
      throw Refusal(409, _why(x), x);
    }
    final n = await db.into(db.outbox).insert(OutboxCompanion.insert(id: a.id, kind: kind, at: a.at.toUtc().toIso8601String(), data: jsonEncode(data), state: const Value('done')));
    _acts = [..._acts, a.copy(n: n)];
    _emit();
    unawaited(sync());
    return rec(x['result']);
  }

  static Rec _wire(Act a) => {'id': a.id, 'kind': a.kind, 'at': a.at.toUtc().toIso8601String(), 'data': a.data};
  static String _why(Rec x) {
    final m = str(x['message']);
    return m.isNotEmpty ? m : rec(x['errors']).values.map(str).join(' ');
  }

  /// Something the server refused: send it once more, as a new action.
  Future<void> retry(Act a) async {
    final b = Act(id: newId(), kind: a.kind, at: a.at, data: a.data);
    final n = await db.transaction(() async {
      await (db.delete(db.outbox)..where((t) => t.id.equals(a.id))).go();
      return db.into(db.outbox).insert(OutboxCompanion.insert(id: b.id, kind: b.kind, at: b.at.toUtc().toIso8601String(), data: jsonEncode(b.data)));
    });
    _acts = [for (final x in _acts) if (x.id != a.id) x, b.copy(n: n)];
    _emit();
    unawaited(sync());
  }

  /// The same for a photo or paper the server did not take.
  Future<void> retryFile(String id) async {
    await (db.update(db.files)..where((t) => t.id.equals(id))).write(const FilesCompanion(state: Value('wait'), said: Value('')));
    _files = [for (final x in _files) x.id == id ? x.copyWith(state: 'wait', said: '') : x];
    _emit();
    await sendNow();
  }

  /// The person has read why it was refused and lets it go.
  Future<void> letGo(Act a) async {
    await _drop(a);
    _emit();
  }

  Future<void> _drop(Act a) async {
    await (db.delete(db.outbox)..where((t) => t.id.equals(a.id))).go();
    _acts = [for (final x in _acts) if (x.id != a.id) x];
  }

  // ---------------------------------------------------------------- photos and papers

  /// Takes a photo or paper into this person's folder and puts it in the list to send. The answer goes into an action's data.
  Future<Rec> addFile(File from, {String? name, String title = '', bool move = false}) async {
    final id = newId(), ext = p.extension(name ?? from.path).toLowerCase();
    final to = File(p.join(dir.path, '$id${ext.isEmpty ? '.jpg' : ext}'));
    await dir.create(recursive: true);
    if (move) {
      try {
        await from.rename(to.path);
      } on FileSystemException {
        await from.copy(to.path);
        await from.delete();
      }
    } else {
      await from.copy(to.path);
    }
    final now = DateTime.now();
    final n = name ?? 'photo-${iso(now)}-${two(now.hour)}${two(now.minute)}${two(now.second)}${ext.isEmpty ? '.jpg' : ext}';
    final row = FileRow(id: id, name: n, path: p.basename(to.path), bytes: await to.length(), state: 'wait', said: '', at: now.toUtc().toIso8601String());
    await db.into(db.files).insert(row);
    _files = [..._files, row];
    _emit();
    return {'id': id, 'name': n, if (title.isNotEmpty) 'title': title};
  }

  /// A photo the person took and then did not use.
  Future<void> dropFile(String id) async {
    final f = _files.where((x) => x.id == id).firstOrNull;
    if (f == null || f.state == 'copy') return;
    await (db.delete(db.files)..where((t) => t.id.equals(id))).go();
    _files = [for (final x in _files) if (x.id != id) x];
    final on = File(p.join(dir.path, f.path));
    if (await on.exists()) await on.delete();
    _emit();
  }

  /// The file on this phone, if it is here.
  File? local(String id) {
    final f = _files.where((x) => x.id == id).firstOrNull;
    return f == null ? null : File(p.join(dir.path, f.path));
  }

  final Map<String, Future<File>> _getting = {};

  /// The file, from this phone or from the server. What was opened once opens again without signal.
  Future<File> file(String id, String name, {bool keep = false}) {
    final here = local(id);
    if (here != null && here.existsSync()) {
      if (keep) unawaited(_keep(id));
      return Future.value(here);
    }
    return _getting[id] ??= () async {
      final to = File(p.join(dir.path, '$id${p.extension(name).toLowerCase()}'));
      try {
        await api.getFile(id, to);
        _seen(true);
      } on NoSignal {
        _seen(false);
        throw const NoSignal('This is not on the phone yet. It opens when you are connected.');
      }
      final row = FileRow(id: id, name: name, path: p.basename(to.path), bytes: await to.length(), state: keep ? 'kept' : 'copy', said: '', at: DateTime.now().toUtc().toIso8601String());
      await db.into(db.files).insertOnConflictUpdate(row);
      _files = [for (final x in _files) if (x.id != id) x, row];
      _emit();
      return to;
    }().whenComplete(() => _getting.remove(id));
  }

  Future<void> _keep(String id) async {
    await (db.update(db.files)..where((t) => t.id.equals(id) & t.state.isIn(['copy', 'sent']))).write(const FilesCompanion(state: Value('kept')));
    _files = await db.select(db.files).get();
    _emit();
  }

  /// Frees space: copies that can be fetched again. Photos not yet sent and papers marked to keep stay.
  Future<int> tidy({Duration older = Duration.zero}) async {
    var n = 0;
    final limit = DateTime.now().subtract(older);
    for (final f in _files.where((x) => (x.state == 'copy' || x.state == 'sent') && DateTime.parse(x.at).isBefore(limit)).toList()) {
      final on = File(p.join(dir.path, f.path));
      if (await on.exists()) await on.delete();
      await (db.delete(db.files)..where((t) => t.id.equals(f.id))).go();
      n += f.bytes;
    }
    _files = await db.select(db.files).get();
    _emit();
    return n;
  }

  // ---------------------------------------------------------------- keeping in step

  bool _syncing = false, _again = false;
  Future<void>? _run;

  /// Sends what waits, then asks what is new. Calls that come while it works lead to one more round.
  Future<void> sync() {
    if (_closed || _ended != null) return Future.value();
    if (_syncing) {
      _again = true;
      return _run!;
    }
    _syncing = true;
    return _run = _round().whenComplete(() {
      _syncing = false;
      if (_again) {
        _again = false;
        if (_online) unawaited(sync());
      }
    });
  }

  /// The person pressed the button: photos that wait for a better moment go now too.
  Future<void> sendNow() async {
    _notBefore = null;
    await sync();
    await uploads;
  }

  Future<void> _round() async {
    _busy++;
    try {
      await _push();
      final done = {for (final a in _acts) if (a.state == 'done') a.id};
      await _pull();
      if (done.isNotEmpty) {
        await (db.delete(db.outbox)..where((t) => t.id.isIn(done))).go();
        _acts = [for (final a in _acts) if (!done.contains(a.id)) a];
      }
      _no = null;
      _emit();
      _startFiles();
      _seen(true);
    } on NoSignal {
      _seen(false);
    } on Ended catch (e) {
      _end(e);
    } on Refusal catch (e) {
      _seen(true);
      _no = (e.status == 404 || e.status == 405) && str(e.body['message']).isEmpty ? 'Hoistra is not switched on for phones just now. Your work is saved on this phone.' : e.say;
    } finally {
      _busy--;
      _emit();
    }
  }

  Future<void> _push() async {
    while (true) {
      final L = _acts.where((a) => a.waits).take(50).toList();
      if (L.isEmpty) return;
      final r = await api.post('/actions', {'sentAt': DateTime.now().toUtc().toIso8601String(), 'actions': [for (final a in L) _wire(a)]});
      var stop = false, moved = false;
      for (final x in recs(r['results'])) {
        final a = _acts.where((y) => y.id == x['id']).firstOrNull;
        if (a == null) continue;
        final code = str(x['code']);
        // A fault that comes back each time is this action's own. It is put aside, so that all the work behind it can go.
        final stuck = x['ok'] != true && code == 'fault' && (_faults[a.id] = (_faults[a.id] ?? 0) + 1) >= 5;
        if (x['ok'] != true && !stuck && (code == 'again' || code == 'fault' || code == 'readonly')) {
          stop = true;
          break;
        }
        moved = true;
        final ok = x['ok'] == true, res = rec(x['result']);
        final facts = ok ? res : {'code': code, ...rec(x['facts']), if (x['errors'] is Map) 'errors': x['errors']};
        final said = ok ? str(res['stopped'] ?? res['warn']) : _why(x);
        final b = a.copy(state: ok ? 'done' : 'refused', said: said, facts: facts);
        await (db.update(db.outbox)..where((t) => t.id.equals(a.id))).write(OutboxCompanion(state: Value(b.state), said: Value(said), facts: Value(jsonEncode(facts))));
        _acts = [for (final y in _acts) y.id == a.id ? b : y];
        if (ok && said.isNotEmpty) _notes.add((job: a.job, say: said));
      }
      _emit();
      if (stop) return;
      if (!moved) throw const NoSignal('The server does not answer just now. Your work is saved on this phone.');
    }
  }

  final Map<String, int> _faults = {};

  /// Things the server wants the person to know about work that was accepted: given to somebody else, a check that changed.
  final _notes = StreamController<({String job, String say})>.broadcast();
  Stream<({String job, String say})> get notes => _notes.stream;

  Future<void> _pull() async {
    final have = <String, Object>{
      for (final k in kinds) k: {for (final e in (_base[k] ?? const <String, Rec>{}).entries) e.key: str(e.value['_m'])},
      for (final k in whole) if (_marks[k] != null) k: _marks[k]!,
    };
    final r = await api.post('/sync', {'have': have});
    if (_closed) return;
    if (r['kinds'] is! Map || r['me'] is! Map) throw const NoSignal('The server does not answer just now. Your work is saved on this phone.');
    final got = rec(r['kinds']);
    await db.transaction(() async {
      for (final e in got.entries) {
        final v = rec(e.value);
        if (v['all'] is List) {
          await (db.delete(db.records)..where((t) => t.kind.equals(e.key))).go();
          await db.batch((b) => b.insertAll(db.records, [for (final x in recs(v['all'])) RecRow(kind: e.key, id: str(x['id']), mark: '', data: jsonEncode(x))]));
          await db.put('mark:${e.key}', str(v['mark']));
        } else {
          final gone = strs(v['gone']);
          if (gone.isNotEmpty) await (db.delete(db.records)..where((t) => t.kind.equals(e.key) & t.id.isIn(gone))).go();
          await db.batch((b) => b.insertAllOnConflictUpdate(db.records, [for (final x in recs(v['put'])) RecRow(kind: e.key, id: str(x['id']), mark: str(x['_m']), data: jsonEncode(x))]));
        }
      }
      if (r['me'] is Map) await db.put('me', jsonEncode(r['me']));
      await db.put('updated', DateTime.now().toUtc().toIso8601String());
    });
    for (final e in got.entries) {
      final v = rec(e.value);
      if (v['all'] is List) {
        _base[e.key] = {for (final x in recs(v['all'])) str(x['id']): x};
        _marks[e.key] = str(v['mark']);
      } else {
        final m = _base[e.key] ??= {};
        strs(v['gone']).forEach(m.remove);
        for (final x in recs(v['put'])) {
          m[str(x['id'])] = x;
        }
      }
    }
    if (r['me'] is Map) _me = Me(rec(r['me']));
    _pulse = str(r['pulse']);
    _updated = DateTime.now();
    _loaded = true;
  }

  // Photos go beside the rest and never in front of it: a tick or a yes must not wait until ten photos are through a slow line.
  Future<void>? _up;
  DateTime? _notBefore; // after a photo failed: a full round of photos at every look would eat the person's data
  int _bad = 0;

  /// The photos on their way now.
  Future<void> get uploads => _up ?? Future.value();

  bool get _filesDue => _files.any((f) => f.state == 'wait') && (_notBefore == null || DateTime.now().isAfter(_notBefore!));

  void _startFiles() {
    if (_up != null || _closed || _ended != null || !_filesDue) return;
    _up = _sendFiles().whenComplete(() => _up = null);
  }

  Future<void> _sendFiles() async {
    final tried = <String>{};
    var failed = false;
    try {
      while (!_closed && _ended == null) {
        // Words first: the action that names a photo tells the server what the photo is for.
        final early = {for (final a in _acts) if (a.waits) jsonEncode(a.data)};
        final f = _files.where((x) => x.state == 'wait' && !tried.contains(x.id) && !early.any((s) => s.contains(x.id))).firstOrNull;
        if (f == null) break;
        tried.add(f.id);
        final on = File(p.join(dir.path, f.path));
        var state = 'sent', said = '';
        if (!await on.exists()) {
          state = 'lost';
          said = 'The photo is not on this phone any more.';
        } else {
          try {
            await api.putFile(f.id, f.name, on);
          } on Refusal catch (e) {
            // A no to this file (too big, a wrong kind, not yours) is for the person. Any other no is about the server just now: the file waits.
            if (!const {400, 403, 409, 413, 415, 422}.contains(e.status)) {
              failed = true;
              continue;
            }
            state = 'refused';
            said = e.say;
          } on NoSignal catch (e) {
            failed = true;
            if (e.status == 500 || e.status == 503) continue; // the server is there and could not take this one: the next may go
            _seen(false);
            break;
          }
        }
        if (_closed || !_files.any((x) => x.id == f.id)) return;
        await (db.update(db.files)..where((t) => t.id.equals(f.id))).write(FilesCompanion(state: Value(state), said: Value(said)));
        _files = [for (final x in _files) x.id == f.id ? x.copyWith(state: state, said: said) : x];
        _emit();
      }
      _bad = failed ? _bad + 1 : 0;
      _notBefore = failed ? DateTime.now().add(Duration(seconds: 15 << (_bad > 6 ? 5 : _bad - 1))) : null; // 15 seconds, then 30, up to 8 minutes
    } on Ended catch (e) {
      _end(e);
    }
  }

  /// A light look, often: has anything changed for me?
  Future<void> look() async {
    if (_closed || _ended != null || _syncing) return;
    try {
      final r = await api.get('/pulse');
      final was = _online;
      _seen(true);
      if (str(r['pulse']) != _pulse || !was || _acts.any((a) => a.waits) || (_up == null && _filesDue)) await sync();
    } on NoSignal {
      _seen(false);
    } on Ended catch (e) {
      _end(e);
    } on Refusal {
      // the next look tries again
    }
  }

  void _seen(bool on) {
    if (_online == on) return;
    _online = on;
    _emit();
  }

  void _end(Ended e) {
    _ended = e.say;
    _emit();
    onEnded?.call(e);
  }

  /// The person typed the password again.
  Future<void> back() async {
    _ended = null;
    _online = true;
    _emit();
    await sync();
  }

  set server(Rec r) {
    _server = r;
    _emit();
  }

  // ---------------------------------------------------------------- one page at a time

  /// A page the phone does not hold by itself (an asset, a vendor, a closed job). The last copy is kept for days without signal.
  Future<Rec?> kept(String path) async {
    final r = await (db.select(db.records)..where((t) => t.kind.equals('page') & t.id.equals(path))).getSingleOrNull();
    if (r == null) return null;
    final x = (jsonDecode(r.data) as Map).cast<String, dynamic>();
    _meet(x);
    return x;
  }

  Future<Rec> page(String path, [Map<String, Object?>? q]) async {
    try {
      final r = await api.get(path, q);
      _seen(true);
      _meet(r);
      final key = q == null || q.isEmpty ? path : '$path?${q.entries.map((e) => '${e.key}=${e.value}').join('&')}';
      await db.into(db.records).insertOnConflictUpdate(RecRow(kind: 'page', id: key, mark: DateTime.now().toUtc().toIso8601String(), data: jsonEncode(r)));
      return r;
    } on NoSignal {
      _seen(false);
      rethrow;
    } on Ended catch (e) {
      _end(e);
      rethrow;
    }
  }

  /// Another person takes the phone, or this one leaves. What was on its way is broken off: it is still here and goes the next time.
  Future<void> close() async {
    _closed = true;
    api.close();
    try {
      await _run;
      await _up;
    } catch (_) {}
    await _notes.close();
    await db.close();
  }

  static String newId() => const Uuid().v4();
}
