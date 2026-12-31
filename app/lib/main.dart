import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;

import 'screens/links.dart';
import 'screens/local.dart';
import 'screens/start.dart';
import 'screens/tabs.dart';
import 'core/ring.dart';
import 'core/session.dart';
import 'ui/frame.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  runApp(const ProviderScope(child: HoistraApp()));
}

final nav = GlobalKey<NavigatorState>();
final _say = GlobalKey<ScaffoldMessengerState>();

class HoistraApp extends ConsumerStatefulWidget {
  const HoistraApp({super.key});
  @override
  ConsumerState<HoistraApp> createState() => _HoistraAppState();
}

class _HoistraAppState extends ConsumerState<HoistraApp> {
  StreamSubscription<Object?>? _notes;
  late final AppLifecycleListener _life;

  /// An alert that was tapped before the app was open or unlocked: opened as soon as the work is there.
  String _link = '';

  @override
  void initState() {
    super.initState();
    unawaited(readyAlerts((link) { _link = link; _follow(); }));
    unawaited(Ring.start(address: (t) => unawaited(ref.read(door.notifier).rings(t)), opened: (link) { _link = link; _follow(); }, news: () => unawaited(ref.read(door).desk?.look())));
    _life = AppLifecycleListener(onPause: () { final n = ref.read(book).toSend; if (n > 0) unawaited(remindToSend(n)); }, onResume: () => unawaited(allSent()));
    unawaited(openedBy().then((link) { if (link.isNotEmpty) { _link = link; _follow(); } }));
  }

  void _follow() {
    final d = ref.read(door), b = ref.read(book), n = nav.currentState;
    if (_link.isEmpty || d.desk == null || d.phase == Phase.locked || !b.loaded || n == null) return;
    final page = pageOf(b, linkOf(_link));
    _link = '';
    if (page == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(n.push<void>(MaterialPageRoute(builder: (_) => page))));
  }

  @override
  void dispose() {
    unawaited(_notes?.cancel());
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(door.select((d) => d.desk), (_, desk) {
      unawaited(_notes?.cancel());
      _notes = desk?.notes.listen((n) {
        final c = _say.currentContext;
        if (c != null && c.mounted) toast(c, n.say, mood: Mood.warn);
      });
      // Whoever comes in or leaves starts at the first page: nothing of the person before, and no sign-in page, stays on top.
      nav.currentState?.popUntil((r) => r.isFirst);
      _say.currentState?..clearSnackBars()..removeCurrentSnackBar();
    });
    ref.listen(book.select((b) => b.me), (_, me) {
      if (me.name.isNotEmpty) unawaited(ref.read(door.notifier).known(me));
    });
    ref.listen(door.select((d) => d.phase), (_, _) => _follow());
    ref.listen(book.select((b) => b.toSend > 0), (_, waits) { if (!waits) unawaited(allSent()); });
    ref.listen(book.select((b) => b.loaded), (_, _) => _follow());
    final (:theme, :size) = ref.watch(book.select((b) => (theme: str(b.me.settings['theme']), size: str(b.me.settings['size']))));
    final door_ = ref.watch(door);
    return MaterialApp(
      title: 'Hoistra', debugShowCheckedModeBanner: false, navigatorKey: nav, scaffoldMessengerKey: _say,
      theme: themeOf(Tone.light), darkTheme: themeOf(Tone.night), themeMode: switch (theme) { 'dark' => ThemeMode.dark, 'light' => ThemeMode.light, _ => ThemeMode.system },
      localizationsDelegates: GlobalMaterialLocalizations.delegates, supportedLocales: const [Locale('en', 'GB')],
      home: const Gate(),
      builder: (context, child) {
        // The phone's own text size counts, and the size chosen here goes on top of it, up to a point where buttons still fit.
        final m = MediaQuery.of(context), k = switch (size) { 'large' => 1.15, 'largest' => 1.3, _ => 1.0 };
        return MediaQuery(
          data: m.copyWith(textScaler: TextScaler.linear((m.textScaler.scale(16) / 16 * k).clamp(.85, 1.6))),
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: bars(context.tone),
            child: Stack(children: [
              child!,
              if (door_.old) const Positioned.fill(child: OldVersion()) else if (door_.phase == Phase.locked && door_.desk != null) const Positioned.fill(child: Locked()),
            ]),
          ),
        );
      },
    );
  }
}

/// What the first page is: signing in, the first day, or the work.
class Gate extends ConsumerWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(door), loaded = ref.watch(book.select((b) => b.loaded));
    final page = switch (d.phase) {
      Phase.boot => const Opening(key: ValueKey('boot')),
      Phase.out => d.people.isEmpty ? SignIn(key: const ValueKey('in'), said: d.said) : WhoIsIt(key: const ValueKey('who'), said: d.said),
      Phase.shut => const SafeShutPage(key: ValueKey('shut')),
      Phase.locked when d.desk == null => const Locked(key: ValueKey('locked')),
      _ when !(d.who?.ready ?? true) => const FirstDay(key: ValueKey('first')),
      _ when !loaded => const FirstLoad(key: ValueKey('load')),
      _ => Tabs(key: ValueKey('tabs:${d.who?.id}')),
    };
    // Without a key on the fade, the same page may come back while it still fades away.
    return AnimatedSwitcher(duration: const Duration(milliseconds: 220), transitionBuilder: (x, a) => FadeTransition(opacity: a, child: x), child: page);
  }
}

