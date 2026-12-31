import '../ui/frame.dart';
import 'ai/home.dart';
import 'assets/home.dart';
import 'chat/home.dart';
import 'maintenance.dart';
import 'me.dart';

/// The five modules, with Ask in the middle. The first one is what this person starts the day with.
class Tabs extends ConsumerStatefulWidget {
  const Tabs({super.key});
  @override
  ConsumerState<Tabs> createState() => TabsState();
}

class TabsState extends ConsumerState<Tabs> {
  int at = 0;
  final _seen = {0};

  void go(int i) => setState(() { at = i; _seen.add(i); });

  @override
  Widget build(BuildContext context) {
    final b = ref.b, me = b.me, t = context.tone;
    final fresh = b.talks.fold<int>(0, (n, x) => n + x.fresh) + b.jobs.fold<int>(0, (n, j) => n + j.fresh) + (me.desk ? b.alerts.where((a) => !a.read && a.kind != 'message').length : 0);
    Widget icon(IconData i, bool on) => Icon(i, size: 24, color: on ? t.accentText : t.ink2);
    final T = <(String, Widget Function(bool), int)>[
      ('Maintenance', (on) => icon(Ic.wrench, on), waiting(b)),
      ('Assets', (on) => icon(Ic.cube, on), 0),
      ('ASK', (on) => Mark(size: 24, color: on ? t.accentText : t.ink2), 0),
      ('Messages', (on) => icon(Ic.chatsCircle, on), fresh),
      ('Profile', (on) => Container(padding: const EdgeInsets.all(1), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 1.5, color: on ? t.accentText : Colors.transparent)), child: PersonFace(me.id, size: 21, status: b.person(me.id)?.status ?? 'available')), 0),
    ];
    Widget page(int i) => switch (i) { 0 => const Maintenance(), 1 => const AssetsHome(), 2 => const AiHome(), 3 => const ChatHome(), _ => const MePage() };
    return PopScope(
      canPop: at == 0, onPopInvokedWithResult: (did, _) { if (!did) go(0); },
      child: Scaffold(
        body: Column(children: [
          Expanded(child: IndexedStack(index: at, children: [for (var i = 0; i < 5; i++) _seen.contains(i) ? TickerMode(enabled: i == at, child: page(i)) : const SizedBox.shrink()])),
          const RunBar(),
        ]),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(color: t.surface, border: Border(top: BorderSide(color: t.divider))),
          // The longest word gets the most room, and Ask stays in the middle: 6 + 4 on its left, 5 + 5 on its right.
          child: SafeArea(top: false, child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1, child: Row(children: [
            for (final (i, x) in T.indexed)
              Expanded(flex: const [6, 4, 4, 5, 5][i], child: Semantics(
                selected: i == at, button: true, label: x.$3 > 0 ? '${x.$1}, ${x.$3} new' : x.$1, excludeSemantics: true, onTap: () => go(i),
                child: InkResponse(
                  onTap: () => go(i), highlightShape: BoxShape.rectangle, containedInkWell: true, highlightColor: t.sunk,
                  child: Padding(padding: const EdgeInsets.only(top: 7, bottom: 6), child: Column(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(height: 26, width: 48, child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                      x.$2(i == at),
                      if (x.$3 > 0) Positioned(top: -4, right: 0, child: Badge_(x.$3)),
                    ])),
                    const Gap(2),
                    Text(x.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t5.copyWith(fontSize: 12, color: i == at ? t.accentText : t.ink2, fontWeight: i == at ? FontWeight.w600 : FontWeight.w500)),
                  ])),
                ),
              )),
          ]))),
        ),
      ),
    );
  }
}
