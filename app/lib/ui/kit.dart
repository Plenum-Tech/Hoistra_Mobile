import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/words.dart' as w;
import 'art.dart';
import 'icons.dart';
import 'theme.dart';

export 'art.dart';
export 'icons.dart';
export 'theme.dart';

/// Anything that can be pressed. Shows the press, and has a name for a screen reader.
class Tap extends StatelessWidget {
  const Tap({super.key, required this.child, this.onTap, this.onHold, this.radius = 0, this.label, this.color, this.selected});
  final Widget child;
  final VoidCallback? onTap, onHold;
  final double radius;
  final String? label;
  final Color? color;
  final bool? selected;
  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null, label: label, selected: selected, excludeSemantics: label != null, onTap: label != null ? onTap : null,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(onTap: onTap, onLongPress: onHold, borderRadius: BorderRadius.circular(radius), highlightColor: color ?? context.tone.sunk.withValues(alpha: context.tone.dark ? .7 : .9), child: child),
    ),
  );
}

class IconTap extends StatelessWidget {
  const IconTap(this.icon, this.label, this.onTap, {super.key, this.badge = 0, this.color, this.size = 24});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final int badge;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap, radius: 12, label: badge > 0 ? '$label, $badge new' : label,
    child: SizedBox(width: 44, height: 44, child: Stack(alignment: Alignment.center, children: [
      Icon(icon, size: size, color: (color ?? context.tone.text).withValues(alpha: onTap == null ? .35 : 1)),
      if (badge > 0) Positioned(top: 5, right: 4, child: Badge_(badge)),
    ])),
  );
}

class Badge_ extends StatelessWidget {
  const Badge_(this.n, {super.key});
  final int n;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 18, minHeight: 18), padding: const EdgeInsets.symmetric(horizontal: 5),
    decoration: BoxDecoration(color: context.tone.accentBtn, borderRadius: BorderRadius.circular(99)),
    child: Center(widthFactor: 1, heightFactor: 1, child: Text(n > 99 ? '99+' : '$n', textScaler: TextScaler.noScaling, style: const TextStyle(fontFamily: 'Inter', fontSize: 12, height: 1, fontWeight: FontWeight.w600, color: Colors.white))),
  );
}

enum BtnKind { main, ink, plain, ghost }

/// A button. While its work runs it waits and cannot be pressed twice; a refusal from the server is shown in words.
class Btn extends StatefulWidget {
  const Btn(this.label, this.onTap, {super.key, this.kind = BtnKind.plain, this.icon, this.small = false, this.enabled = true, this.color});
  const Btn.main(this.label, this.onTap, {super.key, this.icon, this.small = false, this.enabled = true}) : kind = BtnKind.main, color = null;
  const Btn.ink(this.label, this.onTap, {super.key, this.icon, this.small = false, this.enabled = true}) : kind = BtnKind.ink, color = null;
  const Btn.ghost(this.label, this.onTap, {super.key, this.icon, this.small = true, this.enabled = true, this.color}) : kind = BtnKind.ghost;
  final String label;
  final FutureOr<void> Function()? onTap;
  final BtnKind kind;
  final IconData? icon;
  final bool small, enabled;
  final Color? color;
  @override
  State<Btn> createState() => _BtnState();
}

class _BtnState extends State<Btn> {
  bool _busy = false;

  Future<void> _go() async {
    if (_busy) return;
    final r = widget.onTap!();
    if (r is! Future) return;
    setState(() => _busy = true);
    try {
      await r;
    } on NoSignal catch (e) {
      if (mounted) toast(context, e.say, mood: Mood.warn);
    } on Refusal catch (e) {
      if (mounted) toast(context, e.say, mood: Mood.warn);
    } on Ended catch (e) {
      if (mounted) toast(context, e.say, mood: Mood.warn);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tone, on = widget.enabled && widget.onTap != null;
    final (bg, fg, line, press) = switch (widget.kind) {
      BtnKind.main => (t.accentBtn, Colors.white, t.accentBtn, t.accentPress),
      BtnKind.ink => (t.inkBtn, t.onInk, t.inkBtn, t.inkBtn.withValues(alpha: .8)),
      BtnKind.plain => (t.surface, t.text, t.rule, t.sunk),
      BtnKind.ghost => (Colors.transparent, widget.color ?? t.accentText, Colors.transparent, t.accentSoft),
    };
    return Semantics(
      button: true, enabled: on, label: widget.label, excludeSemantics: true, onTap: on ? _go : null,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 120), opacity: on ? 1 : .5,
        child: Material(
          color: bg, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: line)),
          child: InkWell(
            onTap: on ? _go : null, highlightColor: press, borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: widget.small ? 44 : 52),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.small ? 14 : 18, vertical: widget.small ? 6 : 8),
                // While it works, three dots stand where the words were, so nothing moves.
                child: Stack(alignment: Alignment.center, children: [
                  Opacity(opacity: _busy ? 0 : 1, child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (widget.icon != null) Padding(padding: const EdgeInsets.only(right: 8), child: Icon(widget.icon, size: 20, color: fg)),
                    Flexible(child: Text(widget.label, textAlign: TextAlign.center, style: context.b.copyWith(color: fg, fontSize: widget.small ? 15 : 16, height: 1.2))),
                  ])),
                  if (_busy) Dots(color: fg),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A square button with only an icon, next to a wide one.
class Square extends StatelessWidget {
  const Square(this.icon, this.label, this.onTap, {super.key});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
    color: context.tone.surface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: context.tone.rule)),
    child: Tap(onTap: onTap, radius: 12, label: label, child: SizedBox(width: 52, height: 52, child: Icon(icon, size: 22, color: context.tone.text))),
  );
}

/// Three dots that say: working.
class Dots extends StatefulWidget {
  const Dots({super.key, this.color, this.size = 6});
  final Color? color;
  final double size;
  @override
  State<Dots> createState() => _DotsState();
}

class _DotsState extends State<Dots> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < 3; i++)
        Padding(
          padding: EdgeInsets.only(right: i < 2 ? widget.size * .7 : 0),
          child: Opacity(opacity: .3 + .7 * _wave((_c.value - i * .14) % 1), child: Container(width: widget.size, height: widget.size, decoration: BoxDecoration(color: widget.color ?? context.tone.accent, shape: BoxShape.circle))),
        ),
    ]),
  );
  static double _wave(double x) => x > .7 ? 0 : 1 - ((x - .35).abs() / .35);
}

/// A white card.
class Box extends StatelessWidget {
  const Box({super.key, required this.child, this.pad = const EdgeInsets.all(16), this.mood, this.onTap});
  final Widget child;
  final EdgeInsets pad;
  final Mood? mood;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Container(
      width: double.infinity, clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: mood == null ? t.surface : t.pair(mood!).$2, borderRadius: BorderRadius.circular(14), boxShadow: mood == null ? t.shadow : null),
      child: onTap == null ? Padding(padding: pad, child: child) : Tap(onTap: onTap, child: Padding(padding: pad, child: child)),
    );
  }
}

/// Rows in one card with a thin line between them.
class Rows extends StatelessWidget {
  const Rows(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Box(
    pad: EdgeInsets.zero,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < children.length; i++) ...[if (i > 0) Divider(height: 1, thickness: 1, color: context.tone.divider), children[i]],
    ]),
  );
}

class Line extends StatelessWidget {
  const Line(this.title, {super.key, this.sub, this.left, this.end, this.onTap, this.arrow = true, this.top = false, this.one = false, this.titleStyle, this.below});
  final String title;
  final String? sub;

  /// Under the title, in place of plain words.
  final Widget? below;
  final Widget? left, end;
  final VoidCallback? onTap;
  final bool arrow, top, one;
  final TextStyle? titleStyle;
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: top ? 13 : 10),
        child: Row(crossAxisAlignment: top ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
          if (left != null) Padding(padding: const EdgeInsets.only(right: 12), child: left),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: titleStyle ?? context.b, maxLines: one ? 1 : null, overflow: one ? TextOverflow.ellipsis : null),
            if (sub != null && sub!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub!, style: context.t4, maxLines: one ? 1 : null, overflow: one ? TextOverflow.ellipsis : null)),
            if (below != null) Padding(padding: const EdgeInsets.only(top: 2), child: below),
          ])),
          if (end != null) Padding(padding: const EdgeInsets.only(left: 12), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 160), child: DefaultTextStyle(style: context.t4, textAlign: TextAlign.right, child: end!))),
          if (onTap != null && arrow) Padding(padding: const EdgeInsets.only(left: 8), child: Icon(Ic.caretRight, size: 16, color: t.field)),
        ]),
      ),
    );
    return onTap == null ? MergeSemantics(child: row) : Tap(onTap: onTap, child: row);
  }
}

/// An icon on its own soft square.
class Tile extends StatelessWidget {
  const Tile(this.icon, {super.key, this.mood = Mood.plain, this.size = 40});
  final IconData icon;
  final Mood mood;
  final double size;
  @override
  Widget build(BuildContext context) {
    final (fg, bg) = context.tone.pair(mood);
    return Container(width: size, height: size, alignment: Alignment.center, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)), child: Icon(icon, size: size * .5, color: fg));
  }
}

class Head extends StatelessWidget {
  const Head(this.title, {super.key, this.n, this.link, this.onLink});
  final String title;
  final int? n;
  final String? link;
  final VoidCallback? onLink;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(children: [
        Expanded(child: Semantics(header: true, child: Text.rich(TextSpan(text: title, children: [if (n != null) TextSpan(text: '  $n', style: context.b.mid.on(context.tone.muted))]), style: context.b))),
        if (link != null) Tap(onTap: onLink, radius: 8, child: Container(constraints: const BoxConstraints(minHeight: 44, minWidth: 44), alignment: Alignment.centerRight, padding: const EdgeInsets.only(left: 8), child: Text(link!, style: context.link))),
      ]),
    ),
  );
}

/// A part of a page: a heading and what is under it.
class Section extends StatelessWidget {
  const Section(this.title, this.child, {super.key, this.n, this.link, this.onLink, this.flush = false});
  final String title;
  final Widget child;
  final int? n;
  final String? link;
  final VoidCallback? onLink;

  /// For a section inside something that has the page's side space already.
  final bool flush;
  @override
  Widget build(BuildContext context) => Padding(padding: flush ? EdgeInsets.zero : side.copyWith(top: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Head(title, n: n, link: link, onLink: onLink), child]));
}

class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.mood = Mood.plain, this.dot = true});
  final String label;
  final Mood mood;
  final bool dot;
  @override
  Widget build(BuildContext context) {
    final (fg, bg) = context.tone.pair(mood);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) Container(width: 6, height: 6, margin: const EdgeInsets.only(right: 5), decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t5.mid.copyWith(color: fg, height: 1.3))),
      ]),
    );
  }
}

/// How urgent a job is, with a sign as well as a colour.
class Pri extends StatelessWidget {
  const Pri(this.p, {super.key});
  final String p;
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final (icon, fg, bg) = switch (p) {
      'Critical' => (Ic.warningOctagon, Colors.white, const Color(0xFFC23A05)),
      'High' => (Ic.arrowUp, t.risk, t.riskBg),
      'Medium' => (Ic.equals, t.warn, t.warnBg),
      _ => (Ic.arrowDown, t.ink2, t.sunk),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(7)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 14, color: fg), const SizedBox(width: 4), Text(p.isEmpty ? 'Low' : p, style: context.t5.heavy.copyWith(color: fg, height: 1.3))]),
    );
  }
}

/// The sort of work order: PPM comes from a plan, Adhoc is everything else.
class Sort extends StatelessWidget {
  const Sort(this.k, {super.key});
  final String k;
  @override
  Widget build(BuildContext context) {
    final ppm = k == 'PPM';
    final t = context.tone, fg = ppm ? t.onInk : t.ink2;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2), decoration: BoxDecoration(color: ppm ? t.inkBtn : t.surface, border: Border.all(color: ppm ? t.inkBtn : t.rule), borderRadius: BorderRadius.circular(7)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(ppm ? Ic.repeat : Ic.lightning, size: 14, color: fg), const SizedBox(width: 4), Text(k, style: context.t5.heavy.copyWith(color: fg, height: 1.3))]),
    );
  }
}

/// A message from the app inside a page.
class Note extends StatelessWidget {
  const Note(this.title, {super.key, this.text, this.mood = Mood.plain, this.icon, this.extra});
  final String title;
  final String? text;
  final Mood mood;
  final IconData? icon;
  final Widget? extra;
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final (fg, bg) = t.pair(mood);
    return Container(
      width: double.infinity, padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon ?? switch (mood) { Mood.ok => Ic.checkCircle, Mood.risk || Mood.warn => Ic.warningCircle, Mood.hold => Ic.pauseCircle, _ => Ic.info }, size: 22, color: mood == Mood.plain ? t.ink2 : fg),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title.isNotEmpty) Text(title, style: context.t3.heavy.on(mood == Mood.plain ? t.text : fg)),
          if (text != null && text!.isNotEmpty) Padding(padding: EdgeInsets.only(top: title.isEmpty ? 0 : 3), child: Text(text!, style: context.t3.on(t.ink2))),
          if (extra != null) Padding(padding: const EdgeInsets.only(top: 10), child: extra),
        ])),
      ]),
    );
  }
}

/// Facts in two columns. The third value makes one wide.
class Facts extends StatelessWidget {
  const Facts(this.items, {super.key});
  final List<(String, String, bool)> items;
  @override
  Widget build(BuildContext context) {
    final t = context.tone, rows = <List<(String, String, bool)>>[];
    for (final x in items) {
      if (x.$3 || rows.isEmpty || rows.last.length == 2 || rows.last.first.$3) {
        rows.add([x]);
      } else {
        rows.last.add(x);
      }
    }
    Widget cell((String, String, bool) x) => MergeSemantics(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(x.$1, style: context.t5), const SizedBox(height: 2), Text(x.$2, style: context.t3.heavy.copyWith(height: 1.3))])));
    return Box(pad: EdgeInsets.zero, child: Column(children: [
      for (final (i, r) in rows.indexed) ...[
        if (i > 0) Divider(height: 1, thickness: 1, color: t.divider),
        if (r.length == 1) SizedBox(width: double.infinity, child: cell(r.first)) else IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: cell(r[0])), VerticalDivider(width: 1, thickness: 1, color: t.divider), Expanded(child: cell(r[1]))])),
      ],
    ]));
  }
}

class Kv extends StatelessWidget {
  const Kv(this.items, {super.key});
  final List<(String, String)> items;
  @override
  Widget build(BuildContext context) => Rows([
    for (final (k, v) in items)
      MergeSemantics(child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Expanded(flex: 4, child: Text(k, style: context.t3.on(context.tone.ink2))), const SizedBox(width: 16), Expanded(flex: 6, child: Text(v, style: context.b.nums)),
      ])))),
  ]);
}

class Pick extends StatelessWidget {
  const Pick(this.label, this.on, this.onTap, {super.key, this.icon});
  final String label;
  final bool on;
  final VoidCallback? onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final t = context.tone, fg = on ? t.accentText : t.text;
    return Semantics(
      selected: on, button: true,
      child: Material(
        color: on ? t.accentSoft : t.surface, shape: StadiumBorder(side: BorderSide(color: on ? t.accentText : t.rule)),
        child: InkWell(
          onTap: onTap, customBorder: const StadiumBorder(), highlightColor: t.sunk,
          child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) Padding(padding: const EdgeInsets.only(right: 7), child: Icon(icon, size: 18, color: on ? fg : t.ink2)),
            Flexible(child: Text(label, style: context.t3.copyWith(color: fg, fontWeight: on ? FontWeight.w600 : FontWeight.w500, height: 1.2))),
          ]))),
        ),
      ),
    );
  }
}

/// Choices next to each other; with [run] they slide sideways instead of going to a new line.
class Picks extends StatelessWidget {
  const Picks(this.children, {super.key, this.run = false});
  final List<Widget> children;
  final bool run;
  @override
  Widget build(BuildContext context) => run
      ? SingleChildScrollView(scrollDirection: Axis.horizontal, padding: side, child: Row(children: [for (final (i, c) in children.indexed) Padding(padding: EdgeInsets.only(left: i == 0 ? 0 : 8), child: c)]))
      : Wrap(spacing: 8, runSpacing: 8, children: children);
}

/// One choice of several, or one of many that can be on together. [big] gives each its own card.
class Opt extends StatelessWidget {
  const Opt(this.label, this.on, this.onTap, {super.key, this.sub, this.many = false, this.icon, this.mood = Mood.plain, this.left, this.big = false});
  final String label;
  final String? sub;
  final bool on, many, big;
  final VoidCallback? onTap;
  final IconData? icon;
  final Mood mood;
  final Widget? left;
  @override
  Widget build(BuildContext context) {
    final t = context.tone, good = big && mood == Mood.ok, c = good ? t.ok : t.accentBtn, line = good ? t.ok : t.accentText;
    final dot = AnimatedContainer(
      duration: const Duration(milliseconds: 140), width: 22, height: 22, alignment: Alignment.center,
      decoration: BoxDecoration(color: on ? c : t.surface, borderRadius: BorderRadius.circular(many ? 7 : 11), border: Border.all(color: on ? c : t.field, width: 2)),
      child: !on ? null : many ? const Icon(Ic.check, size: 14, color: Colors.white) : Container(width: 8, height: 8, decoration: BoxDecoration(color: t.surface, shape: BoxShape.circle)),
    );
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: big ? 64 : 56),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Row(children: [
        if (left != null || icon != null) Padding(padding: const EdgeInsets.only(right: 12), child: left ?? Tile(icon!, mood: mood)),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(label, style: context.b.copyWith(fontWeight: on ? FontWeight.w600 : FontWeight.w500)), if (sub != null && sub!.isNotEmpty) Text(sub!, style: context.t4)])),
        const SizedBox(width: 12), dot,
      ])),
    );
    return Semantics(
      checked: many ? on : null, selected: many ? null : on, inMutuallyExclusiveGroup: !many,
      child: big
          ? Container(
              decoration: BoxDecoration(color: on ? (good ? t.okBg : t.accentSoft) : t.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? line : t.rule, width: on ? 2 : 1)),
              margin: EdgeInsets.all(on ? 0 : 1), child: Tap(onTap: onTap, radius: 14, child: row),
            )
          : ColoredBox(color: on ? t.accentSoft : Colors.transparent, child: Tap(onTap: onTap, child: row)),
    );
  }
}

/// Cards of big choices under each other.
class Opts extends StatelessWidget {
  const Opts(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, c) in children.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 10), child: c)]);
}

class Toggle extends StatelessWidget {
  const Toggle(this.label, this.on, this.onTap, {super.key, this.sub});
  final String label;
  final String? sub;
  final bool on;
  final ValueChanged<bool>? onTap;
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Semantics(
      toggled: on,
      child: Tap(
        onTap: onTap == null ? null : () => onTap!(!on),
        child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 56), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: context.b.mid), if (sub != null) Text(sub!, style: context.t4)])),
          const SizedBox(width: 12),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180), curve: ease, width: 50, height: 30, padding: const EdgeInsets.all(3), alignment: on ? Alignment.centerRight : Alignment.centerLeft,
            decoration: BoxDecoration(color: on ? t.accentBtn : t.field, borderRadius: BorderRadius.circular(99)),
            child: Container(width: 24, height: 24, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 3, offset: Offset(0, 1))])),
          ),
        ]))),
      ),
    );
  }
}

/// A field with its name above, and help or what is wrong under it.
class Fld extends StatelessWidget {
  const Fld(this.label, this.child, {super.key, this.hint, this.error});
  final String label;
  final Widget child;
  final String? hint, error;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Text(label, style: context.t3.heavy), const SizedBox(height: 6), child,
    if (error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(error!, style: context.t4.mid.on(context.tone.risk))) else if (hint != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(hint!, style: context.t5)),
  ]);
}

class Inp extends StatelessWidget {
  const Inp(this.c, {super.key, this.label, this.place, this.lines = 1, this.type, this.bad = false, this.secret = false, this.icon, this.end, this.onChanged, this.onDone, this.focus, this.auto = false, this.hints, this.cap = TextCapitalization.sentences, this.unit, this.digits = false, this.big = false, this.action});
  final TextEditingController c;
  final String? label, place, unit;
  final int lines;
  final TextInputType? type;
  final bool bad, secret, auto, digits, big;
  final IconData? icon;
  final Widget? end;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onDone;
  final FocusNode? focus;
  final Iterable<String>? hints;
  final TextCapitalization cap;
  final TextInputAction? action;
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c, width: w));
    return Semantics(
      label: label,
      child: TextField(
        controller: c, focusNode: focus, autofocus: auto, obscureText: secret, autofillHints: hints, minLines: secret ? 1 : lines, maxLines: secret ? 1 : lines > 1 ? lines + 5 : 1,
        keyboardType: digits ? const TextInputType.numberWithOptions(decimal: true, signed: true) : type ?? (lines > 1 ? TextInputType.multiline : null),
        inputFormatters: digits ? [TextInputFormatter.withFunction((a, b) => RegExp(r'^-?\d*[.,]?\d*$').hasMatch(b.text) ? b.copyWith(text: b.text.replaceAll(',', '.')) : a)] : null,
        textCapitalization: secret || type == TextInputType.emailAddress ? TextCapitalization.none : cap, autocorrect: !secret && type != TextInputType.emailAddress, enableSuggestions: !secret,
        onChanged: onChanged, onSubmitted: onDone, textInputAction: action ?? (lines > 1 ? TextInputAction.newline : TextInputAction.done), style: big ? context.t1.nums : context.body,
        decoration: InputDecoration(
          filled: true, fillColor: t.surface, hintText: place, hintStyle: (big ? context.t1 : context.body).on(big ? t.rule : t.muted), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14), isDense: true,
          prefixIcon: icon == null ? null : Icon(icon, size: 20, color: t.muted), suffixIcon: end, suffixText: unit, suffixStyle: context.b.on(t.ink2),
          enabledBorder: b(bad ? t.risk : t.field, bad ? 2 : 1), focusedBorder: b(bad ? t.risk : t.accentText, 2), border: b(t.field),
        ),
      ),
    );
  }
}

/// Looks like a field, opens a choice.
class PickField extends StatelessWidget {
  const PickField(this.value, this.onTap, {super.key, this.icon, this.empty = false, this.bad = false});
  final String value;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool empty, bad;
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Material(
      color: t.surface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: bad ? t.risk : t.field, width: bad ? 2 : 1)),
      child: Tap(onTap: onTap, radius: 12, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 52), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Row(children: [
        if (icon != null) Padding(padding: const EdgeInsets.only(right: 10), child: Icon(icon, size: 20, color: t.muted)),
        Expanded(child: Text(value, style: context.body.copyWith(color: empty ? t.muted : t.text, height: 1.3))),
        Icon(Ic.caretRight, size: 16, color: t.field),
      ])))),
    );
  }
}

/// Two or three views of the same page.
class Seg extends StatelessWidget {
  const Seg(this.items, this.at, this.onTap, {super.key, this.badges = const {}});
  final List<String> items;
  final int at;
  final ValueChanged<int> onTap;
  final Map<int, int> badges;
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Container(
      padding: const EdgeInsets.all(3), decoration: BoxDecoration(color: t.sunk, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        for (final (i, x) in items.indexed)
          Expanded(
            child: Semantics(
              selected: i == at, button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque, onTap: () => onTap(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160), constraints: const BoxConstraints(minHeight: 44), alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(color: i == at ? t.surface : Colors.transparent, borderRadius: BorderRadius.circular(10), boxShadow: i == at ? t.shadow : null),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Flexible(child: Text(x, textAlign: TextAlign.center, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: items.length > 2 ? 1.15 : 1.4), maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t3.copyWith(height: 1.15, fontWeight: i == at ? FontWeight.w600 : FontWeight.w500, color: i == at ? t.text : t.ink2))),
                    if ((badges[i] ?? 0) > 0) Padding(padding: const EdgeInsets.only(left: 6), child: Badge_(badges[i]!)),
                  ]),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// A person: their photo, or their letters on a colour of their own.
class Face extends StatelessWidget {
  const Face(this.name, {super.key, this.id = '', this.size = 40, this.status, this.photo});
  final String name, id;
  final double size;
  final String? status;
  final Widget? photo;
  static const _colors = [Color(0xFFC23A05), Color(0xFF5C5783), Color(0xFF15703A), Color(0xFF7D5712), Color(0xFF5C5A54)];
  @override
  Widget build(BuildContext context) {
    final t = context.tone, c = _colors[(id.isEmpty ? name : id).codeUnits.fold(0, (a, b) => (a * 31 + b) & 0xffff) % 5];
    return ExcludeSemantics(
      child: SizedBox(width: size, height: size, child: Stack(clipBehavior: Clip.none, children: [
        Container(width: size, height: size, alignment: Alignment.center, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: c, shape: BoxShape.circle), child: photo ?? Text(w.initials(name), textScaler: TextScaler.noScaling, style: TextStyle(fontFamily: 'Inter', color: Colors.white, fontWeight: FontWeight.w600, fontSize: size * .35, height: 1))),
        if (status != null) Positioned(right: -1, bottom: -1, child: Container(width: math.max(9, size * .3), height: math.max(9, size * .3), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: t.surface, width: 2), color: switch (status) { 'available' => t.dark ? t.ok : const Color(0xFF15703A), 'busy' => const Color(0xFFC98A1B), _ => t.field }))),
      ])),
    );
  }
}

/// The doors of a lift open on a result.
class Doors extends StatefulWidget {
  const Doors(this.icon, {super.key, this.mood = Mood.ok});
  final IconData icon;
  final Mood mood;
  @override
  State<Doors> createState() => _DoorsState();
}

class _DoorsState extends State<Doors> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  bool _set = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_set) return;
    _set = true;
    MediaQuery.disableAnimationsOf(context) ? _c.value = 1 : Future.delayed(const Duration(milliseconds: 120), () => mounted ? _c.forward() : null);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final (fg, bg) = t.pair(widget.mood);
    return ExcludeSemantics(
      child: Container(
        width: 120, height: 120, clipBehavior: Clip.antiAlias, foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(28), border: Border.all(color: t.accent, width: 5)), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(28)),
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) {
            final k = .5 - .32 * ease.transform(_c.value);
            return Stack(alignment: Alignment.center, children: [
              Icon(widget.icon, size: 60, color: fg),
              for (final left in [true, false])
                Align(alignment: left ? Alignment.centerLeft : Alignment.centerRight, child: Container(width: 120 * k, decoration: BoxDecoration(color: t.surface, border: Border(left: left ? BorderSide.none : BorderSide(color: t.accent, width: 3), right: left ? BorderSide(color: t.accent, width: 3) : BorderSide.none)))),
            ]);
          },
        ),
      ),
    );
  }
}

/// A grey shape in the place of something that still loads.
class Bone extends StatefulWidget {
  const Bone(this.width, this.height, {super.key, this.radius = 8});
  final double? width;
  final double height, radius;
  @override
  State<Bone> createState() => _BoneState();
}

class _BoneState extends State<Bone> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) => Container(
      width: widget.width, height: widget.height,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(widget.radius), gradient: LinearGradient(begin: Alignment(-3 + 4 * _c.value, 0), end: Alignment(-1 + 4 * _c.value, 0), colors: [context.tone.sunk, context.tone.divider, context.tone.sunk])),
    ),
  );
}

class BoneRows extends StatelessWidget {
  const BoneRows(this.n, {super.key, this.thumb = 64});
  final int n;
  final double thumb;
  @override
  Widget build(BuildContext context) => Rows([
    for (var i = 0; i < n; i++)
      Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Bone(thumb, thumb, radius: 12), const SizedBox(width: 14), const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(height: 4), Bone(200, 16), SizedBox(height: 8), Bone(140, 14)]))])),
  ]);
}

/// A thin bar that fills.
class Bar extends StatelessWidget {
  const Bar(this.part, {super.key, this.color});
  final double part;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
    height: 8, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: context.tone.divider, borderRadius: BorderRadius.circular(99)), alignment: Alignment.centerLeft,
    child: FractionallySizedBox(widthFactor: part.clamp(0, 1).toDouble(), child: Container(decoration: BoxDecoration(color: color ?? context.tone.accent, borderRadius: BorderRadius.circular(99)))),
  );
}

/// Steps on a lift shaft: done, now, still to come.
class ShaftItem {
  const ShaftItem(this.title, {this.sub, this.done = false, this.now = false, this.bad = false, this.onTap, this.end, this.extra});
  final String title;
  final String? sub;
  final bool done, now, bad;
  final VoidCallback? onTap;
  final Widget? end, extra;
}

class Shaft extends StatelessWidget {
  const Shaft(this.items, {super.key, this.ground});
  final List<ShaftItem> items;
  final Color? ground;
  @override
  Widget build(BuildContext context) {
    final t = context.tone, bg = ground ?? t.surface;
    return Column(children: [
      for (final (i, x) in items.indexed)
        Stack(children: [ // the line takes its height from the words beside it, which may hold photos
          if (items.length > 1)
            Positioned(left: 13, width: 2, top: i == 0 ? 14 : 0, bottom: i == items.length - 1 ? null : 0, height: i == items.length - 1 ? 14 : null, child: ColoredBox(color: x.done || x.bad ? t.text : t.rule)),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 28, height: 28, alignment: Alignment.center, color: bg, child: x.now
                ? const Mark(size: 24)
                : Container(
                    width: x.done || x.bad ? 20 : 14, height: x.done || x.bad ? 20 : 14, alignment: Alignment.center,
                    decoration: BoxDecoration(color: x.bad ? t.risk : x.done ? t.text : bg, borderRadius: BorderRadius.circular(x.done || x.bad ? 6 : 5), border: Border.all(color: x.bad ? t.risk : x.done ? t.text : t.field, width: 2)),
                    child: x.done || x.bad ? Icon(x.bad ? Ic.warning : Ic.check, size: 12, color: t.bg) : null,
                  )),
            const SizedBox(width: 12),
            Expanded(child: Tap(
              onTap: x.onTap, radius: 8,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48), padding: const EdgeInsets.only(top: 3, bottom: 14),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(x.title, style: context.b.copyWith(height: 1.35, color: x.done || x.now || x.bad ? null : t.text)), if (x.sub != null && x.sub!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(x.sub!, style: context.t4.copyWith(color: x.bad ? t.risk : null))), ?x.extra])),
                  if (x.end != null) Padding(padding: const EdgeInsets.only(left: 8), child: x.end),
                ]),
              ),
            )),
          ]),
        ]),
    ]);
  }
}

/// The same shaft, standing beside one question.
class Rail extends StatelessWidget {
  const Rail(this.n, this.at, {super.key, this.bad = const {}});
  final int n, at;
  final Set<int> bad;
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return ExcludeSemantics(child: SizedBox(width: 28, child: LayoutBuilder(builder: (_, box) {
      final h = box.maxHeight - 28, gap = n > 1 ? h / (n - 1) : 0.0;
      return Stack(children: [
        Positioned(left: 13, top: 12, bottom: 12, child: Container(width: 2, color: t.rule)),
        AnimatedPositioned(duration: const Duration(milliseconds: 420), curve: ease, left: 13, top: 12, height: at * gap, child: Container(width: 2, color: t.text)),
        for (var i = 0; i < n; i++)
          if (i != at) Positioned(left: 8, top: 8 + i * gap, child: Container(width: 12, height: 12, decoration: BoxDecoration(color: bad.contains(i) ? t.risk : i < at ? t.text : t.bg, borderRadius: BorderRadius.circular(4), border: Border.all(color: bad.contains(i) ? t.risk : i < at ? t.text : t.field, width: 2)))),
        AnimatedPositioned(duration: const Duration(milliseconds: 420), curve: ease, left: 0, top: at * gap, child: Mark(fill: t.bg)),
      ]);
    })));
  }
}

/// A short message at the bottom. With [undo] the last step can be taken back.
void toast(BuildContext context, String text, {String? action, FutureOr<void> Function()? onAction, Mood mood = Mood.ok, Duration? stay}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.clearSnackBars();
  m.showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating, elevation: 0, backgroundColor: const Color(0xFF1A1A18), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: context.tone.dark ? const BorderSide(color: Color(0xFF4A4537)) : BorderSide.none),
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12), padding: const EdgeInsets.fromLTRB(16, 6, 6, 6), duration: stay ?? Duration(seconds: action != null ? 8 : text.length > 70 ? 6 : 4), persist: false,
    content: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(children: [
        Icon(mood == Mood.ok ? Ic.checkCircleFill : Ic.warningCircle, size: 20, color: mood == Mood.ok ? const Color(0xFF7FD3A0) : const Color(0xFFFFB59A)), const SizedBox(width: 10),
        Expanded(child: Text(text, style: context.t3.mid.copyWith(color: const Color(0xFFFAFAF7), height: 1.35))),
        if (action != null) Tap(onTap: () { m.hideCurrentSnackBar(); onAction?.call(); }, radius: 10, color: const Color(0x33FFFFFF), child: Container(constraints: const BoxConstraints(minHeight: 44, minWidth: 44), alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(action, style: context.t3.heavy.copyWith(color: const Color(0xFFFFB59A))))) else const SizedBox(width: 8),
      ]),
    ),
  ));
}

/// The buttons that stay at the bottom of a page.
class ActionBar extends StatelessWidget {
  const ActionBar(this.children, {super.key, this.note, this.line = true, this.row = false});
  final List<Widget> children;
  final Widget? note;
  final bool line, row;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: line ? context.tone.bg : null, border: line ? Border(top: BorderSide(color: context.tone.divider)) : null),
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
    child: SafeArea(top: false, minimum: const EdgeInsets.only(bottom: 4), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (note != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: DefaultTextStyle(style: context.t5, textAlign: TextAlign.center, child: note!)),
      if (row) Row(children: [for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(width: 10), c]]) else for (final (i, c) in children.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 8), child: c),
    ])),
  );
}

/// A sheet from the bottom, for one choice or a few words. What it returns goes back to the page.
Future<T?> sheet<T>(BuildContext context, String title, Widget Function(BuildContext) body, {String? sub, List<Widget> Function(BuildContext)? actions}) => showModalBottomSheet<T>(
  context: context, isScrollControlled: true, useSafeArea: true, backgroundColor: context.tone.bg, barrierColor: context.tone.scrim, elevation: 0,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
  builder: (c) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
    child: SheetFrame(title, sub: sub, body: body(c), actions: actions?.call(c)),
  ),
);

class SheetFrame extends StatelessWidget {
  const SheetFrame(this.title, {super.key, this.sub, required this.body, this.actions, this.note});
  final String title;
  final String? sub;
  final Widget body;
  final List<Widget>? actions;
  final Widget? note;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(top: 8), decoration: BoxDecoration(color: context.tone.rule, borderRadius: BorderRadius.circular(9)))),
    Padding(padding: const EdgeInsets.fromLTRB(20, 10, 12, 8), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Padding(padding: const EdgeInsets.only(top: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Semantics(header: true, child: Text(title, style: context.t2)), if (sub != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(sub!, style: context.t3.on(context.tone.ink2)))]))),
      IconTap(Ic.x, 'Close', () => leave(context)),
    ])),
    Flexible(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 20), child: body)),
    if (actions != null && actions!.isNotEmpty) ActionBar(actions!, note: note) else SizedBox(height: MediaQuery.paddingOf(context).bottom),
  ]);
}

/// Asks before something that cannot be taken back.
Future<bool> sure(BuildContext context, String title, String text, String yes, {String no = 'Go back'}) async =>
    await sheet<bool>(context, title, (c) => Text(text, style: c.body.on(c.tone.ink2)), actions: (c) => [Btn.main(yes, () => leave(c, true)), Btn.ghost(no, () => leave(c, false))]) ?? false;

/// Closes this page or sheet, and only this one. A person who has left it meanwhile stays where they are: nothing else is closed in its place.
void leave<T>(BuildContext c, [T? v]) {
  if (isHere(c)) Navigator.of(c).pop<T>(v);
}

/// This page is the one in front.
bool isHere(BuildContext c) => c.mounted && (ModalRoute.of(c)?.isCurrent ?? true);

/// Space between the parts of a page.
class Gap extends StatelessWidget {
  const Gap(this.h, {super.key});
  final double h;
  @override
  Widget build(BuildContext context) => SizedBox(height: h, width: h);
}

/// Things under each other with the same space between.
class Stack_ extends StatelessWidget {
  const Stack_(this.children, {super.key, this.gap = 16, this.start = false});
  final List<Widget> children;
  final double gap;
  final bool start;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: start ? CrossAxisAlignment.start : CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [for (final (i, c) in children.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : gap), child: c)]);
}

/// Nothing here, and what to do about it.
class Empty extends StatelessWidget {
  const Empty(this.icon, this.title, {super.key, this.text, this.action});
  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 48),
    child: Column(children: [
      Tile(icon, size: 56), const Gap(16), Text(title, textAlign: TextAlign.center, style: context.t2),
      if (text != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(text!, textAlign: TextAlign.center, style: context.t3.on(context.tone.ink2))),
      if (action != null) Padding(padding: const EdgeInsets.only(top: 20), child: action),
    ]),
  );
}

/// The bars of a voice note.
class Wave extends StatelessWidget {
  const Wave({super.key, this.n = 26, this.color, this.part = 1});
  final int n;
  final Color? color;
  final double part;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: SizedBox(height: 28, child: Row(mainAxisSize: MainAxisSize.min, children: [
    for (var i = 0; i < n; i++) Container(width: 3, height: 5.0 + ((i * 7 + (i % 3) * 5) % 20), margin: const EdgeInsets.only(right: 2), decoration: BoxDecoration(color: (color ?? context.tone.text).withValues(alpha: i / n <= part ? .75 : .3), borderRadius: BorderRadius.circular(9))),
  ])));
}
