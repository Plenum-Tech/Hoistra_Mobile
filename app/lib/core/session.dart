import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'db.dart';
import 'desk.dart';
import 'env.dart';
import 'keys.dart';
import 'models.dart';
import 'words.dart' as w;

enum Phase { boot, out, locked, inside, shut }

/// Somebody who signed in on this phone.
extension type Profile(Rec m) {
  String get id => str(m['id']);
  String get name => str(m['name']);
  String get email => str(m['email']);
  String get job => str(m['job']);
  String get server => str(m['server']);

  /// Opens with a face or finger.
  bool get look => m['look'] == true;

  /// Has answered the two questions of the first day (face, alerts).
  bool get ready => m['ready'] == true;
}

@immutable
class Door {
  const Door({this.phase = Phase.boot, this.people = const [], this.desk, this.who, this.said, this.old = false});
  final Phase phase;
  final List<Profile> people;
  final Desk? desk;
  final Profile? who;

  /// Why the person was brought back to the sign-in page.
  final String? said;

  /// This version of the app is not accepted any more.
  final bool old;

  Door to({Phase? phase, List<Profile>? people, Desk? desk, Profile? who, String? said, bool? old, bool leave = false}) =>
      Door(phase: phase ?? this.phase, people: people ?? this.people, desk: leave ? null : desk ?? this.desk, who: leave ? null : who ?? this.who, said: said, old: old ?? this.old);
}

/// Tests put their own safe, folder and server here.
class Wiring {
  Safe safe = PhoneSafe();
  Future<Directory> Function() home = getApplicationSupportDirectory;
  Db Function(File, String) open = Db.open;
  Api Function(String base, String device, Tokens? t, Future<void> Function(Tokens?) on) api = (base, device, t, on) => Api(base: base, device: device, tokens: t, onTokens: on);
  Future<bool> Function(String why) look = _look;
  bool ticking = true;

  static Future<bool> _look(String why) async {
    try {
      return await LocalAuthentication().authenticate(localizedReason: why, persistAcrossBackgrounding: true);
    } catch (_) {
      return false;
    }
  }
}

final wiring = Provider<Wiring>((_) => Wiring());
final door = NotifierProvider<Session, Door>(Session.new);

/// Today's records and this person's work. Screens watch this.
final book = NotifierProvider<BookOf, Book>(BookOf.new);

class BookOf extends Notifier<Book> {
  @override
  Book build() {
    final desk = ref.watch(door.select((d) => d.desk));
    if (desk == null) return Book(me: Me(const {}), shelf: const {});
    void on() => state = desk.book.value;
    desk.book.addListener(on);
    ref.onDispose(() => desk.book.removeListener(on));
    return desk.book.value;
  }
}

class Session extends Notifier<Door> with WidgetsBindingObserver {
  Timer? _beat;
  StreamSubscription<Object?>? _net;
  DateTime? _left;

  Wiring get _w => ref.read(wiring);

  @override
  Door build() {
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(this);
      _beat?.cancel();
      _net?.cancel();
    });
    unawaited(Future.microtask(_boot));
    return const Door();
  }

  /// The phone's safe did not open. Nothing is lost by waiting, so nothing is given up: the page offers to try again.
  Future<void> _boot() async {
    try {
      await _begin();
    } on SafeShut {
      state = state.to(phase: Phase.shut);
    }
  }

  Future<void> again() async {
    state = state.to(phase: Phase.boot);
    await _boot();
  }

  /// The person gave up on the safe: the keys go, and with them everything on this phone that was not sent.
  Future<void> startOver() async {
    try {
      await _w.safe.empty();
      final all = Directory(p.join((await _w.home()).path, 'people'));
      if (await all.exists()) await all.delete(recursive: true);
    } catch (_) {
      // what is left cannot be read without its key
    }
    state = const Door(phase: Phase.out);
  }

  Future<void> _begin() async {
    final people = await _people();
    state = state.to(people: people);
    final last = await _w.safe.read('current');
    final who = people.where((x) => x.id == last).firstOrNull;
    if (who == null) {
      state = state.to(phase: Phase.out);
    } else if (who.look) {
      state = state.to(phase: Phase.locked, who: who);
      await unlock();
    } else {
      await open(who);
    }
  }

  Future<List<Profile>> _people() async {
    final all = await _w.safe.read('people');
    try {
      return [for (final x in recs(jsonDecode(all ?? '[]'))) Profile(x)];
    } catch (_) {
      return [];
    }
  }

  Future<void> _savePeople(List<Profile> L) async {
    await _w.safe.write('people', jsonEncode([for (final x in L) x.m]));
    state = state.to(people: L, said: state.said);
  }

  Future<void> _change(String id, Rec more) async {
    final L = [for (final x in state.people) x.id == id ? Profile({...x.m, ...more}) : x];
    await _savePeople(L);
    if (state.who?.id == id) state = state.to(who: L.firstWhere((x) => x.id == id));
  }

  Future<String> device() async {
    final d = await _w.safe.read('device');
    if (d != null) return d;
    final n = Desk.newId();
    await _w.safe.write('device', n);
    return n;
  }

  /// The practice app can be pointed at another computer on the same Wi-Fi.
  Future<String> server() async => (Env.dev ? await _w.safe.read('server') : null) ?? Env.server;
  Future<void> setServer(String url) => _w.safe.write('server', url.trim().replaceAll(RegExp(r'/+$'), ''));

  Future<Directory> _home(String id) async => Directory(p.join((await _w.home()).path, 'people', id));

  Future<Desk> _desk(Profile who, Tokens? t) async {
    final home = await _home(who.id);
    await home.create(recursive: true);
    var key = await _w.safe.read('key:${who.id}');
    if (key == null) {
      // A store without its key cannot be opened, so a new one starts. The old one is put aside.
      final old = File(p.join(home.path, 'work.db'));
      if (await old.exists()) await old.rename(p.join(home.path, 'work.old'));
      key = newKey();
      await _w.safe.write('key:${who.id}', key);
    }
    final api = _w.api(who.server.isEmpty ? await server() : who.server, await device(), t, (x) async => x == null ? _w.safe.remove('tok:${who.id}') : _w.safe.write('tok:${who.id}', x.json));
    final desk = Desk(db: _w.open(File(p.join(home.path, 'work.db')), key), api: api, dir: Directory(p.join(home.path, 'files')), me: Me({'id': who.id, 'name': who.name, 'email': who.email, 'job': who.job}));
    await desk.load();
    desk.onEnded = (e) {
      if (e.removed) unawaited(forget(who.id, said: 'This phone was taken off your account. Your work on it has been removed. Ask your manager if this is a mistake.'));
    };
    return desk;
  }

  /// Opens a person's work from the phone. This needs no signal.
  Future<void> open(Profile who) async {
    final Desk desk;
    try {
      desk = await _desk(who, Tokens.of(await _w.safe.read('tok:${who.id}')));
    } on SafeShut {
      state = state.to(phase: Phase.shut);
      return;
    }
    await _w.safe.write('current', who.id);
    state = state.to(phase: Phase.inside, desk: desk, who: who);
    _start(desk);
  }

  void _start(Desk desk) {
    unawaited(desk.sync());
    unawaited(_hello(desk));
    if (!_w.ticking) return;
    _beat?.cancel();
    var n = 0;
    _beat = Timer.periodic(const Duration(seconds: 4), (_) {
      n++;
      final b = desk.book.value;
      // Every 8 seconds with signal; every 20 without, or at once when the phone says a line is back.
      if (n % (b.online ? 2 : 5) == 0) unawaited(desk.look());
    });
    _net?.cancel();
    _net = Connectivity().onConnectivityChanged.listen((r) {
      if (!r.contains(ConnectivityResult.none)) unawaited(desk.look());
    });
  }

  Future<void> _hello(Desk desk) async {
    try {
      final r = await desk.api.hello();
      desk.server = r;
      if (_older(Env.version, str(r['min']))) state = state.to(old: true);
      final info = await _phone();
      await desk.api.post('/devices', {'id': desk.api.device, ...info, 'version': Env.version, 'push': await _w.safe.read('push') ?? ''});
    } on Exception {
      // said again the next time the app opens
    }
  }

  /// This phone's address for alerts. The server hears it at once, and again each time the app opens.
  Future<void> rings(String address) async {
    if (await _w.safe.read('push') == address) return;
    await _w.safe.write('push', address);
    final d = state.desk;
    if (d != null) await _hello(d);
  }

  static Future<Rec> _phone() async {
    try {
      if (Platform.isAndroid) {
        final a = await DeviceInfoPlugin().androidInfo;
        return {'platform': 'android', 'model': '${a.manufacturer} ${a.model}'};
      }
      if (Platform.isIOS) return {'platform': 'ios', 'model': (await DeviceInfoPlugin().iosInfo).utsname.machine};
    } catch (_) {}
    return {'platform': Platform.operatingSystem, 'model': ''};
  }

  static bool _older(String a, String b) {
    List<int> n(String s) => [for (final x in s.split('.')) int.tryParse(x) ?? 0];
    final x = n(a), y = n(b);
    for (var i = 0; i < 3; i++) {
      final p = i < x.length ? x[i] : 0, q = i < y.length ? y[i] : 0;
      if (p != q) return p < q;
    }
    return false;
  }

  /// Signs in with the same account as on the web. Throws NoSignal or Refusal with words to show.
  Future<void> signIn(String email, String password) async {
    final String base, phone;
    try {
      base = await server();
      phone = await device();
    } on SafeShut {
      throw const Refusal(0, 'This phone’s safe for keys does not open just now. Restart the phone, then try again.');
    }
    final api = _w.api(base, phone, null, (_) async {});
    try {
      final r = await api.login(email.trim(), password);
      final t = Api.tokensOf(r), u = rec(r['user']);
      final id = str(u['id']).isNotEmpty ? str(u['id']) : _sub(t.access);
      if (id.isEmpty) throw const Refusal(404, '');
      await _w.safe.write('tok:$id', t.json);
      final old = state.people.where((x) => x.id == id).firstOrNull;
      final who = Profile({...?old?.m, 'id': id, 'name': str(u['full_name'] ?? u['name']), 'email': str(u['email']).isEmpty ? email.trim() : u['email'], 'server': base});
      await _savePeople([who, for (final x in state.people) if (x.id != id) x]);
      if (state.desk != null && state.who?.id == id) {
        // The sign-in had ended in the middle of the work: go on where the person was.
        state.desk!.api.tokens = t;
        await state.desk!.back();
        return;
      }
      await _leave();
      await open(who);
    } on Refusal catch (e) {
      // Another page answers at this address, or a server without its phone part.
      if ((e.status == 404 || e.status == 405) && str(e.body['message']).isEmpty) throw Refusal(e.status, 'The phone app is not switched on at this address yet. Ask your manager.');
      rethrow;
    } finally {
      api.close();
    }
  }

  static String _sub(String jwt) {
    try {
      return str((jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(jwt.split('.')[1])))) as Map)['sub']);
    } catch (_) {
      return '';
    }
  }

  /// Opens with a face or finger. A person on a shared phone is picked from the list first.
  Future<bool> unlock([Profile? who]) async {
    final x = who ?? state.who;
    if (x == null) return false;
    if (!await _w.look('Open your work in Hoistra')) return false;
    if (state.desk != null && state.who?.id == x.id) {
      state = state.to(phase: Phase.inside);
      unawaited(state.desk!.look());
    } else {
      await _leave();
      await open(x);
    }
    return true;
  }

  Future<bool> setLook(bool on) async {
    final x = state.who;
    if (x == null || (on && !await _w.look('Open Hoistra with your face or finger'))) return false;
    await _change(x.id, {'look': on});
    return true;
  }

  Future<void> firstDayDone() => _change(state.who!.id, {'ready': true});

  /// The signed-in person's name and job, so the list of people on a shared phone reads well.
  Future<void> known(Me me) async {
    final x = state.who;
    if (x != null && x.id == me.id && (x.name != me.name || x.job != me.job)) await _change(x.id, {'name': me.name, 'job': me.job});
  }

  Future<void> _leave([Phase? to]) async {
    _beat?.cancel();
    unawaited(_net?.cancel());
    final d = state.desk;
    if (d == null) return;
    state = state.to(phase: to, leave: true);
    await d.close();
  }

  /// Another person takes the phone. The first one's work stays here, closed.
  Future<void> change() async {
    await _w.safe.remove('current'); // first: when the app is closed right now, it must not open this person's work for the next one
    await _leave(Phase.out);
    state = state.to(phase: Phase.out);
  }

  /// Signs out and removes this person's work from the phone. The page asks first when something still waits to be sent.
  Future<void> signOut() async {
    final d = state.desk, x = state.who;
    if (x == null) return;
    try {
      if (d != null) await d.api.post('/auth/logout', {'refresh': d.api.tokens?.refresh ?? '', 'device': d.api.device}).timeout(const Duration(seconds: 6));
    } on Exception {
      // without signal the keys are still removed here
    }
    await forget(x.id);
  }

  Future<void> forget(String id, {String? said}) async {
    if (state.who?.id == id) await _leave(Phase.out);
    for (final k in ['tok', 'key']) {
      await _w.safe.remove('$k:$id');
    }
    if (await _w.safe.read('current') == id) await _w.safe.remove('current');
    final home = await _home(id);
    try {
      if (await home.exists()) await home.delete(recursive: true);
    } on FileSystemException {
      // the key is gone, so what is left cannot be read
    }
    await _savePeople([for (final x in state.people) if (x.id != id) x]);
    state = state.to(phase: Phase.out, said: said);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _life(state);

  void _life(AppLifecycleState s) {
    final d = state.desk;
    if (s == AppLifecycleState.paused) {
      _left = w.clock();
      if (d != null && d.book.value.toSend > 0) unawaited(d.sync());
    } else if (s == AppLifecycleState.resumed) {
      final away = _left == null ? Duration.zero : w.clock().difference(_left!);
      _left = null;
      if (state.phase == Phase.inside && (state.who?.look ?? false) && away > const Duration(minutes: 5)) {
        state = state.to(phase: Phase.locked);
        unawaited(unlock());
      } else if (d != null) {
        unawaited(d.look());
      }
    }
  }
}
