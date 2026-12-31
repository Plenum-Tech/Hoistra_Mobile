import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The colours of Hoistra on the web, for light and dark. Screens use these names and never a number.
@immutable
class Tone extends ThemeExtension<Tone> {
  const Tone({
    required this.bg, required this.surface, required this.sunk, required this.divider, required this.rule, required this.text, required this.ink2, required this.muted, required this.field,
    required this.accent, required this.accentBtn, required this.accentPress, required this.accentText, required this.accentSoft, required this.accentLine,
    required this.ok, required this.okBg, required this.warn, required this.warnBg, required this.risk, required this.riskBg, required this.hold, required this.holdBg,
    required this.inkBtn, required this.onInk, required this.scrim, required this.drawLine, required this.drawFill, required this.drawShade, required this.drawGround, required this.dark,
  });

  final Color bg, surface, sunk, divider, rule, text, ink2, muted, field;
  final Color accent, accentBtn, accentPress, accentText, accentSoft, accentLine;
  final Color ok, okBg, warn, warnBg, risk, riskBg, hold, holdBg;
  final Color inkBtn, onInk, scrim, drawLine, drawFill, drawShade, drawGround;
  final bool dark;

  static const marker = Color(0xFFFFD400);

  static const light = Tone(
    bg: Color(0xFFFEFDFB), surface: Color(0xFFFFFFFF), sunk: Color(0xFFF4F2EC), divider: Color(0xFFE7E4DB), rule: Color(0xFFD9D5C9), text: Color(0xFF1A1A18), ink2: Color(0xFF5C5A54), muted: Color(0xFF6E6B63), field: Color(0xFF96928A),
    accent: Color(0xFFFF5A1F), accentBtn: Color(0xFFD04208), accentPress: Color(0xFFB53A07), accentText: Color(0xFFC23A05), accentSoft: Color(0xFFFFEDE6), accentLine: Color(0xFFFFB59A),
    ok: Color(0xFF15703A), okBg: Color(0xFFE6F5EB), warn: Color(0xFF7D5712), warnBg: Color(0xFFFDF3DC), risk: Color(0xFFC23A05), riskBg: Color(0xFFFFEDE6), hold: Color(0xFF5C5783), holdBg: Color(0xFFEEEDF7),
    inkBtn: Color(0xFF1A1A18), onInk: Color(0xFFFAFAF7), scrim: Color(0x751A1A18), drawLine: Color(0xFF3B3A35), drawFill: Color(0xFFFFFFFF), drawShade: Color(0xFFF1EEE6), drawGround: Color(0xFFD9D5C9), dark: false,
  );

  static const night = Tone(
    bg: Color(0xFF16150F), surface: Color(0xFF201E17), sunk: Color(0xFF2A2820), divider: Color(0xFF37342A), rule: Color(0xFF4A4537), text: Color(0xFFF2F1EC), ink2: Color(0xFFC4C1B5), muted: Color(0xFFA8A599), field: Color(0xFF8A877B),
    accent: Color(0xFFFF6A33), accentBtn: Color(0xFFD04208), accentPress: Color(0xFFB53A07), accentText: Color(0xFFFF8A5C), accentSoft: Color(0xFF38200F), accentLine: Color(0xFF7C3A1C),
    ok: Color(0xFF62C98C), okBg: Color(0xFF16301F), warn: Color(0xFFE3B457), warnBg: Color(0xFF33280F), risk: Color(0xFFFF8A5C), riskBg: Color(0xFF38200F), hold: Color(0xFFB5AFE0), holdBg: Color(0xFF2A2840),
    inkBtn: Color(0xFFF2F1EC), onInk: Color(0xFF1A1A18), scrim: Color(0x9E000000), drawLine: Color(0xFFD8D5CA), drawFill: Color(0xFF2A2820), drawShade: Color(0xFF37342A), drawGround: Color(0xFF4A4537), dark: true,
  );

  /// A thin line around a card, and in light also a soft shadow under it.
  List<BoxShadow> get shadow => dark
      ? const [BoxShadow(color: Color(0x12F7F6F1), spreadRadius: 1)]
      : const [BoxShadow(color: Color(0x122E1A10), spreadRadius: 1), BoxShadow(color: Color(0x0D2E1A10), offset: Offset(0, 1), blurRadius: 2)];

  (Color, Color) pair(Mood m) => switch (m) {
    Mood.ok => (ok, okBg),
    Mood.warn => (warn, warnBg),
    Mood.risk => (risk, riskBg),
    Mood.hold => (hold, holdBg),
    Mood.accent => (accentText, accentSoft),
    Mood.plain => (ink2, sunk),
  };

  @override
  Tone copyWith() => this;
  @override
  Tone lerp(Tone? other, double t) => other == null || t < .5 ? this : other;
}

enum Mood { plain, ok, warn, risk, hold, accent }

extension Tones on BuildContext {
  Tone get tone => Theme.of(this).extension<Tone>()!;
  TextStyle get t1 => _t(28, 600, 1.15, -.022);
  TextStyle get tq => _t(24, 600, 1.22, -.018);
  TextStyle get t2 => _t(20, 600, 1.25, -.012);
  TextStyle get body => _t(16, 400, 1.45);
  TextStyle get b => _t(16, 600, 1.3);
  TextStyle get t3 => _t(15, 400, 1.42);
  TextStyle get t4 => _t(14, 400, 1.35, 0, tone.ink2);
  TextStyle get t5 => _t(13, 400, 1.35, 0, tone.muted);
  TextStyle get link => _t(14, 600, 1.35, 0, tone.accentText);

  TextStyle _t(double s, int w, double h, [double sp = 0, Color? c]) => TextStyle(fontFamily: 'Inter', fontSize: s, fontWeight: FontWeight(w), height: h, letterSpacing: s * sp, color: c ?? tone.text, leadingDistribution: TextLeadingDistribution.even);
}

extension More on TextStyle {
  TextStyle get mut => copyWith(color: null);
  TextStyle on(Color c) => copyWith(color: c);
  TextStyle get heavy => copyWith(fontWeight: FontWeight.w600);
  TextStyle get mid => copyWith(fontWeight: FontWeight.w500);
  TextStyle get nums => copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}

ThemeData themeOf(Tone t) {
  final base = ThemeData(brightness: t.dark ? Brightness.dark : Brightness.light, fontFamily: 'Inter', useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: t.bg,
    canvasColor: t.bg,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    extensions: [t],
    colorScheme: ColorScheme.fromSeed(seedColor: t.accent, brightness: base.brightness).copyWith(primary: t.accentBtn, onPrimary: Colors.white, surface: t.surface, onSurface: t.text, onSurfaceVariant: t.ink2, surfaceTint: Colors.transparent, surfaceContainerLow: t.surface, surfaceContainer: t.surface, surfaceContainerHigh: t.dark ? t.surface : t.bg, surfaceContainerHighest: t.sunk, primaryContainer: t.accentSoft, onPrimaryContainer: t.accentText, tertiaryContainer: t.accentSoft, onTertiaryContainer: t.accentText, outline: t.field, outlineVariant: t.divider, error: t.risk),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: t.accentText)), // only the date and time pickers have such buttons
    textSelectionTheme: TextSelectionThemeData(cursorColor: t.accentText, selectionColor: t.accentLine.withValues(alpha: .5), selectionHandleColor: t.accentBtn),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: PredictiveBackPageTransitionsBuilder()}),
  );
}

SystemUiOverlayStyle bars(Tone t) => SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: t.dark ? Brightness.light : Brightness.dark,
  statusBarBrightness: t.dark ? Brightness.dark : Brightness.light,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarContrastEnforced: false, // Android would put its own pale strip under a dark page
  systemNavigationBarIconBrightness: t.dark ? Brightness.light : Brightness.dark,
);

/// Space at the sides of every page.
const side = EdgeInsets.symmetric(horizontal: 20);
const ease = Cubic(.2, .8, .2, 1);
