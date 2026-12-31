import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api.dart';
import '../core/desk.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../core/words.dart' as w;
import '../screens/sending.dart';
import '../screens/start.dart';
import '../screens/work/job.dart';
import 'kit.dart';

export 'package:flutter_riverpod/flutter_riverpod.dart';
export 'package:material_ui/material_ui.dart' hide Card, GlobalMaterialLocalizations, Step, StepState, Thumb;

export '../core/api.dart';
export '../core/desk.dart';
export '../core/models.dart';
export '../core/session.dart' show book, door;
export 'kit.dart';

/// Opens a page over this one.
Future<T?> open<T>(BuildContext c, Widget page) => Navigator.of(c).push<T>(MaterialPageRoute(builder: (_) => page));

/// Opens a page in the place of this one. Nothing opens when the person has left this one meanwhile.
Future<T?> swap<T>(BuildContext c, Widget page) async => !isHere(c) ? null : Navigator.of(c).pushReplacement<T, void>(MaterialPageRoute(builder: (_) => page));

/// Rings a number with the phone's own app.
Future<void> call(BuildContext c, String phone) async {
  final ok = await launchUrl(Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^0-9+]'), ''))).catchError((_) => false);
  if (!ok && c.mounted) toast(c, 'This phone cannot make calls. The number is $phone.', mood: Mood.warn);
}

/// Back to the tabs.
void home(BuildContext c) => Navigator.of(c).popUntil((r) => r.isFirst);

extension Reads on WidgetRef {
  Desk get desk => read(door).desk!;
  Book get b => watch(book);
  Book get now => read(book);
}

/// Bars that belong to every page: no signal, a sign-in that ended, something that needs a look.
class TopBars extends ConsumerWidget {
  const TopBars({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (:online, :send, :look, :no, :ended, :only) = ref.watch(book.select((b) => (online: b.online, send: b.toSend, look: b.toLook, no: b.no, ended: b.ended != null, only: b.readOnly)));
    final t = context.tone;
    Widget bar(IconData i, String say, String? act, VoidCallback go, {bool hot = false}) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Material(
      color: hot ? t.riskBg : t.text,
      child: InkWell(
        onTap: go,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(padding: const EdgeInsets.fromLTRB(20, 6, 20, 6), child: Row(children: [
            Icon(i, size: 18, color: hot ? t.risk : t.bg), const SizedBox(width: 8),
            Expanded(child: Text(say, style: context.t4.mid.on(hot ? t.risk : t.bg))),
            if (act != null) Text(act, style: context.t4.heavy.copyWith(color: hot ? t.risk : t.bg, decoration: TextDecoration.underline, decorationColor: hot ? t.risk : t.bg)),
          ])),
        ),
      ),
    ));
    void see() => open<void>(context, const SendingPage());
    if (ended) return bar(Ic.lockKey, 'Please sign in again to send your work.', 'Sign in', () => signInAgain(context, ref), hot: true);
    if (look > 0) return bar(Ic.warningCircle, '${w.many(look, 'thing')} could not be saved', 'See why', see, hot: true);
    if (no != null) return bar(Ic.warningCircle, no, null, () => ref.desk.sync(), hot: true);
    if (!online) return bar(Ic.cloudSlash, 'No signal. ${send > 0 ? '$send waiting to send' : 'Your work is saved here'}', 'See', see);
    if (only && send > 0) return bar(Ic.clock, 'Saving is switched off for now. $send wait here', 'See', see);
    return const SizedBox.shrink();
  }
}

/// Counts the seconds of a running job on the screen.
class Ticking extends StatefulWidget {
  const Ticking(this.job, this.builder, {super.key});
  final Job job;
  final Widget Function(BuildContext, String) builder;
  @override
  State<Ticking> createState() => _TickingState();
}

class _TickingState extends State<Ticking> {
  Timer? _t;
  @override
  void initState() {
    super.initState();
    if (widget.job.running) _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void didUpdateWidget(Ticking old) {
    super.didUpdateWidget(old);
    if (widget.job.running && _t == null) {
      _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    } else if (!widget.job.running) {
      _t?.cancel();
      _t = null;
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, w.ticking(widget.job.seconds()));
}

class TimerPill extends StatelessWidget {
  const TimerPill(this.job, {super.key});
  final Job job;
  @override
  Widget build(BuildContext context) => Ticking(job, (c, s) => Semantics(
    label: job.running ? 'Time on this job' : 'Timer stopped',
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: job.running ? c.tone.okBg : c.tone.sunk, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, margin: const EdgeInsets.only(right: 6), decoration: BoxDecoration(color: job.running ? c.tone.ok : c.tone.field, shape: BoxShape.circle)),
        Text(s, style: c.t4.heavy.nums.on(job.running ? c.tone.ok : c.tone.ink2)),
      ]),
    ),
  ));
}

/// The job whose timer runs, on every page that is not about that job.
class RunBar extends ConsumerWidget {
  const RunBar({super.key, this.not = ''});
  final String not;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = ref.watch(book.select((b) => b.running));
    if (j == null || j.id == not) return const SizedBox.shrink();
    final t = context.tone;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8), decoration: BoxDecoration(color: t.inkBtn, borderRadius: BorderRadius.circular(14)),
      child: Tap(
        onTap: () => open<void>(context, JobPage(j.id)), radius: 14, color: t.onInk.withValues(alpha: .1),
        child: Padding(padding: const EdgeInsets.fromLTRB(14, 8, 8, 8), child: Row(children: [
          Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFF62C98C), shape: BoxShape.circle)), const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(j.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t3.heavy.on(t.onInk)),
            Ticking(j, (c, s) => Text('$s on this job', style: c.t5.nums.on(t.onInk.withValues(alpha: .75)))),
          ])),
          Tap(onTap: () => carryOn(context, ref, j), radius: 10, color: t.onInk.withValues(alpha: .1), child: Container(constraints: const BoxConstraints(minHeight: 44), alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 12), child: Text('Continue', style: context.t3.heavy.on(t.onInk)))),
        ])),
      ),
    );
  }
}

/// A person's photo when there is one on the phone or the server, else their letters.
class PersonFace extends ConsumerWidget {
  const PersonFace(this.id, {super.key, this.size = 40, this.status});
  final String id;
  final double size;
  final String? status;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(book.select((b) => (name: b.name(id, you: false), face: b.person(id)?.face ?? '', status: b.person(id)?.status)));
    return Face(p.name, id: id, size: size, status: status, photo: p.face.isEmpty ? null : FileImage_(p.face, 'face.jpg', fit: BoxFit.cover, small: true, none: Text(w.initials(p.name), textScaler: TextScaler.noScaling, style: TextStyle(fontFamily: 'Inter', color: Colors.white, fontWeight: FontWeight.w600, fontSize: size * .36))));
  }
}

/// A photo by its number: from this phone when it is here, else from the server.
class FileImage_ extends ConsumerStatefulWidget {
  const FileImage_(this.id, this.name, {super.key, this.fit = BoxFit.cover, this.none, this.small = false});
  final String id, name;
  final BoxFit fit;
  final Widget? none;
  final bool small;
  @override
  ConsumerState<FileImage_> createState() => _FileImageState();
}

class _FileImageState extends ConsumerState<FileImage_> {
  Object? _bad;
  dynamic _file;

  @override
  void initState() {
    super.initState();
    unawaited(_get());
  }

  @override
  void didUpdateWidget(FileImage_ old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      _file = null;
      _bad = null;
      unawaited(_get());
    }
  }

  Future<void> _get() async {
    try {
      final f = await ref.desk.file(widget.id, widget.name);
      if (mounted) setState(() => _file = f);
    } catch (e) {
      if (mounted) setState(() => _bad = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    if (_file != null) {
      return Image.file(_file, fit: widget.fit, width: double.infinity, height: double.infinity, gaplessPlayback: true, cacheWidth: widget.small ? 200 : null, errorBuilder: (_, _, _) => widget.none ?? Center(child: Icon(Ic.image, color: t.muted)));
    }
    if (widget.none != null) return widget.none!;
    if (_bad == null) return const Bone(double.infinity, double.infinity, radius: 0);
    return Tap(
      onTap: () { setState(() => _bad = null); unawaited(_get()); },
      child: Container(color: t.sunk, alignment: Alignment.center, padding: const EdgeInsets.all(8), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(_bad is NoSignal ? Ic.cloudSlash : Ic.clock, color: t.muted, size: 22), const Gap(4),
        Text(_bad is NoSignal ? 'Needs signal' : 'Still on its way', textAlign: TextAlign.center, style: context.t5),
      ])),
    );
  }
}

/// A page with a bar on top, and buttons that stay at the bottom.
class Page_ extends ConsumerWidget {
  const Page_(this.title, {super.key, this.sub, required this.body, this.close = false, this.back, this.right = const [], this.bar, this.foot, this.not = '', this.refresh = false, this.gap = 0, this.child, this.controller, this.onBack, this.bars = true, this.end = 28});
  final String title;
  final String? sub;

  /// Parts under each other. Use [child] instead for a page that scrolls by itself.
  final List<Widget> body;
  final Widget? child;
  final bool close, refresh, bars;
  final VoidCallback? back;
  final List<Widget> right;
  final Widget? bar, foot;
  final String not;
  final double gap, end;
  final ScrollController? controller;

  /// Asks before the page closes, when something would be lost.
  final Future<bool> Function()? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tone, can = Navigator.of(context).canPop();
    Future<void> goBack() async {
      if (onBack != null && !await onBack!()) return;
      if (context.mounted) back != null ? back!() : leave(context);
    }

    final list = child ?? ListView(controller: controller, padding: EdgeInsets.only(top: 4, bottom: end), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: body);
    final page = Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          if (bars) const TopBars(),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(padding: EdgeInsets.fromLTRB(can || back != null ? 8 : 20, 2, 12, 2), child: Row(children: [
              if (can || back != null) IconTap(close ? Ic.x : Ic.caretLeft, close ? 'Close' : 'Back', goBack),
              Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (title.isNotEmpty) Semantics(header: true, child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.b)),
                if (sub != null && sub!.isNotEmpty) Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t5),
              ]))),
              ...right,
            ])),
          ),
          Expanded(child: refresh ? RefreshIndicator(color: t.accentBtn, backgroundColor: t.surface, onRefresh: () => ref.desk.sync(), child: list) : list),
          if (bars) RunBar(not: not),
          ?foot,
          ?bar,
          if (bar == null && foot == null) SizedBox(height: MediaQuery.paddingOf(context).bottom),
        ]),
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(value: bars_(t), child: onBack == null ? page : PopScope(canPop: false, onPopInvokedWithResult: (did, _) { if (!did) unawaited(goBack()); }, child: page));
  }
}

SystemUiOverlayStyle bars_(Tone t) => bars(t);

/// The first page of a tab, with a big heading.
class Root extends ConsumerWidget {
  const Root(this.title, {super.key, this.over, this.right = const [], required this.body, this.fab, this.child, this.top});
  final String title;
  final String? over;
  final List<Widget> right;
  final List<Widget> body;
  final Widget? fab, child, top;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tone;
    return Scaffold(
      floatingActionButton: fab,
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          const TopBars(),
          Padding(padding: const EdgeInsets.fromLTRB(20, 8, 12, 6), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [if (over != null) Text(over!, style: context.t5), Semantics(header: true, child: Text(title, style: context.t1))])),
            ...right,
          ])),
          ?top,
          Expanded(child: child ?? RefreshIndicator(
            color: t.accentBtn, backgroundColor: t.surface, onRefresh: () => ref.desk.sync(),
            child: ListView(padding: EdgeInsets.only(top: 4, bottom: fab == null ? 28 : 96), physics: const AlwaysScrollableScrollPhysics(), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: body),
          )),
        ]),
      ),
    );
  }
}

class Fab extends StatelessWidget {
  const Fab(this.label, this.icon, this.onTap, {super.key, this.say});
  final String label;
  final String? say;
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final t = context.tone, big = MediaQuery.textScalerOf(context).scale(10) > 13; // with large text the words would cover the page
    return Semantics(
      button: true, label: say ?? label, excludeSemantics: true, onTap: onTap,
      child: Material(
        color: t.inkBtn, shape: const StadiumBorder(), elevation: t.dark ? 0 : 4, shadowColor: const Color(0x662E1A10),
        child: InkWell(onTap: onTap, customBorder: const StadiumBorder(), child: Padding(padding: big ? const EdgeInsets.all(17) : const EdgeInsets.fromLTRB(16, 14, 20, 14), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 22, color: t.onInk), if (!big) ...[const SizedBox(width: 8), Text(label, style: context.b.on(t.onInk))]]))),
      ),
    );
  }
}

/// The result of something: a picture, what happened, and what comes next.
class Moment extends StatelessWidget {
  const Moment(this.icon, this.title, this.text, {super.key, this.mood = Mood.ok, this.body = const [], this.actions = const [], this.art});
  final IconData icon;
  final String title, text;
  final Mood mood;
  final List<Widget> body, actions;
  final Widget? art;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(children: [
        const TopBars(),
        Expanded(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: Column(children: [
          art ?? Doors(icon, mood: mood), const Gap(24),
          Semantics(header: true, liveRegion: true, child: Text(title, textAlign: TextAlign.center, style: context.t1)), const Gap(8),
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 320), child: Text(text, textAlign: TextAlign.center, style: context.body.on(context.tone.ink2))),
          if (body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 24), child: Stack_(body)),
        ])))),
        if (actions.isNotEmpty) ActionBar(actions, line: false),
      ]),
    ),
  );
}

/// The lift that moves while something loads.
class LiftArt extends StatefulWidget {
  const LiftArt({super.key, this.part});

  /// How far it is, from 0 to 1; without it the lift goes up and down.
  final double? part;
  @override
  State<LiftArt> createState() => _LiftArtState();
}

class _LiftArtState extends State<LiftArt> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.part == null && !MediaQuery.disableAnimationsOf(context) && !_c.isAnimating) _c.repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return ExcludeSemantics(child: SizedBox(width: 120, height: 200, child: AnimatedBuilder(animation: _c, builder: (_, _) {
      final at = widget.part ?? Curves.easeInOut.transform(_c.value);
      return Stack(children: [
        for (var i = 0; i < 5; i++) Positioned(left: 0, right: 0, top: 20 + i * 40, child: Container(height: 1.5, color: t.rule)),
        Positioned(left: 59, top: 0, width: 2, height: 150 - 140 * at, child: ColoredBox(color: t.field)),
        AnimatedPositioned(duration: widget.part == null ? Duration.zero : const Duration(milliseconds: 500), curve: ease, left: 34, top: 146 - 140 * at, child: const Mark(size: 52)),
      ]);
    })));
  }
}

/// A page the phone does not hold by itself: shows the last copy at once, then the fresh one.
class Loaded extends ConsumerStatefulWidget {
  const Loaded(this.path, this.builder, {super.key, this.q, this.wait, this.early, this.none, this.page});
  final String path;
  final Map<String, Object?>? q;
  final Widget Function(BuildContext, Rec, bool fresh) builder;
  final Widget? wait;

  /// Instead of [wait], when the page can already show what is on the phone. It is drawn in the same place as the loaded page, so a menu
  /// that was opened before the rest arrived still works afterwards.
  final Widget Function(BuildContext)? early;

  /// Its title, when [builder] makes a whole page: then waiting, no signal and not found stand in a page too, with a way back.
  final String? page;

  /// Shown when there is neither a copy nor a signal. The default says so in words.
  final Widget Function(BuildContext, Object)? none;
  @override
  ConsumerState<Loaded> createState() => LoadedState();
}

class LoadedState extends ConsumerState<Loaded> {
  Rec? _r;
  bool _fresh = false;
  Object? _bad;

  String get _key => widget.q == null || widget.q!.isEmpty ? widget.path : '${widget.path}?${widget.q!.entries.map((e) => '${e.key}=${e.value}').join('&')}';

  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  @override
  void didUpdateWidget(Loaded oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path || '${oldWidget.q}' != '${widget.q}') {
      _r = null;
      _fresh = false;
      unawaited(load());
    }
  }

  Future<void> load() async {
    final key = _key, d = ref.desk;
    setState(() => _bad = null);
    if (_r == null) {
      final k = await d.kept(key);
      if (mounted && key == _key && _r == null && k != null) setState(() => _r = k);
    }
    try {
      final r = await d.page(widget.path, widget.q);
      if (mounted && key == _key) setState(() { _r = r; _fresh = true; });
    } catch (e) {
      if (mounted && key == _key) setState(() => _bad = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Anything saved or any news from the server makes this page look again.
    ref.listen(book.select((b) => b.updated), (_, _) { if (_fresh || _bad != null) unawaited(load()); });
    if (_r != null && _bad is! Refusal) return widget.builder(context, _r!, _fresh);
    Widget around(Widget x) => widget.page == null ? x : Page_(widget.page!, body: [x]);
    if (_bad != null) {
      if (widget.none != null) return widget.none!(context, _bad!);
      final gone = _bad is Refusal;
      return around(Empty(gone ? Ic.magnifyingGlass : Ic.cloudSlash, gone ? 'Not here any more' : 'This page needs signal', text: gone ? (_bad as Refusal).say : 'It opens when you are connected. After that it stays on this phone.', action: gone ? null : Btn('Try again', load, small: true)));
    }
    return widget.early?.call(context) ?? widget.wait ?? around(const Padding(padding: EdgeInsets.all(20), child: BoneRows(4)));
  }
}

/// A long list, a part at a time: a phone draws sixty rows at once, not two thousand.
class Long<T> extends StatefulWidget {
  const Long(this.all, this.show, {super.key});
  final List<T> all;
  final Widget Function(List<T>) show;
  static const step = 60;
  @override
  State<Long<T>> createState() => _LongState<T>();
}

class _LongState<T> extends State<Long<T>> {
  int _n = Long.step;
  @override
  Widget build(BuildContext context) {
    final left = widget.all.length - _n;
    return left <= 0 ? widget.show(widget.all) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      widget.show(widget.all.sublist(0, _n)), const Gap(10),
      Btn('Show ${left > Long.step ? Long.step : left} more of $left', () => setState(() => _n += Long.step)),
    ]);
  }
}

/// The same as [Loaded], with the page around it.
class LoadedPage extends StatelessWidget {
  const LoadedPage(this.title, this.path, this.builder, {super.key, this.q, this.sub});
  final String title, path;
  final String? sub;
  final Map<String, Object?>? q;
  final Widget Function(BuildContext, Rec, bool) builder;
  @override
  Widget build(BuildContext context) => Loaded(path, builder, q: q, wait: Page_(title, sub: sub, body: const [Padding(padding: EdgeInsets.all(20), child: BoneRows(4))]), none: (c, e) => Page_(title, sub: sub, body: [Empty(e is Refusal ? Ic.magnifyingGlass : Ic.cloudSlash, e is Refusal ? 'Not here any more' : 'This page needs signal', text: e is Refusal ? e.say : 'It opens when you are connected. After that it stays on this phone.')]));
}
