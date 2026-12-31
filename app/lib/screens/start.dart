import 'dart:async';

import 'package:local_auth/local_auth.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/env.dart';
import '../core/session.dart';
import '../core/words.dart' as w;
import '../ui/frame.dart';
import 'alerts_on.dart';

class Opening extends StatelessWidget {
  const Opening({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const LiftArt(), const Gap(24), Text('Hoistra', style: context.t1), const Gap(6), Text('Opening your work', style: context.body.on(context.tone.ink2))])),
  );
}

/// Signing in, with the same account as on the web.
class SignIn extends ConsumerStatefulWidget {
  const SignIn({super.key, this.said, this.email = '', this.back = false, this.again = false});
  final String? said;
  final String email;
  final bool back, again;
  @override
  ConsumerState<SignIn> createState() => _SignInState();
}

class _SignInState extends ConsumerState<SignIn> {
  late final _mail = TextEditingController(text: widget.email);
  final _pass = TextEditingController(), _to = FocusNode();
  bool _show = false;
  String? _bad, _badMail, _badPass;
  String _server = '';

  @override
  void initState() {
    super.initState();
    if (Env.dev) unawaited(ref.read(door.notifier).server().then((s) { if (mounted) setState(() => _server = s); }));
  }

  @override
  void dispose() {
    _mail.dispose();
    _pass.dispose();
    _to.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final m = _mail.text.trim();
    setState(() {
      _bad = null;
      _badMail = m.contains('@') ? null : 'Type your whole email address.';
      _badPass = _pass.text.isEmpty ? 'Type your password.' : null;
    });
    if (_badMail != null || _badPass != null) return;
    FocusScope.of(context).unfocus();
    try {
      await ref.read(door.notifier).signIn(m, _pass.text);
      if (mounted && widget.again) leave(context, true);
    } on NoSignal catch (e) {
      if (mounted) setState(() => _bad = e.say.startsWith('No signal') ? 'No answer from Hoistra. Check your signal, then try again.' : e.say);
    } on Refusal catch (e) {
      if (mounted) setState(() => _bad = e.say);
    }
  }

  Future<void> _where() async {
    final c = TextEditingController(text: _server);
    String? bad;
    await sheet<void>(context, 'Practice server', (c2) => StatefulBuilder(builder: (c2, set) => Stack_([
      Fld('Address', Inp(c, type: TextInputType.url, cap: TextCapitalization.none, place: 'http://192.168.1.20:8730', bad: bad != null), hint: 'On a real phone: the address of the computer on the same Wi-Fi.', error: bad),
      Btn.main('Use this address', () async {
        final u = c.text.trim();
        if (!Env.allowed(u)) return set(() => bad = 'Type an address that starts with http:// or https://.');
        await ref.read(door.notifier).setServer(u);
        if (mounted) setState(() => _server = u);
        if (c2.mounted) leave(c2);
      }),
    ])), sub: 'Only in this test version of the app.');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Scaffold(
      body: SafeArea(child: AutofillGroup(child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
        SizedBox(height: 44, child: widget.back || widget.again ? Align(alignment: Alignment.centerLeft, child: Transform.translate(offset: const Offset(-10, 0), child: IconTap(widget.again ? Ic.x : Ic.caretLeft, widget.again ? 'Close' : 'Back', () => leave(context)))) : null),
        const Gap(12), const Align(alignment: Alignment.centerLeft, child: Mark(size: 52)), const Gap(24),
        Text(widget.again ? 'Sign in again' : 'Sign in to Hoistra', style: context.t1), const Gap(6),
        Text(widget.again ? 'Your work is saved on this phone. It is sent as soon as you are in.' : 'Use the same account as on the web.', style: context.body.on(t.ink2)),
        const Gap(24),
        if (_bad != null || widget.said != null) Padding(padding: const EdgeInsets.only(bottom: 16), child: Semantics(liveRegion: true, child: Note(_bad ?? widget.said!, mood: Mood.risk))),
        Fld('Email', Inp(_mail, type: TextInputType.emailAddress, hints: const [AutofillHints.username], bad: _badMail != null, action: TextInputAction.next, onDone: (_) => _to.requestFocus(), label: 'Email'), error: _badMail),
        const Gap(16),
        Fld('Password', Inp(_pass, focus: _to, secret: !_show, cap: TextCapitalization.none, hints: const [AutofillHints.password], bad: _badPass != null, onDone: (_) => _go(), label: 'Password', end: IconTap(Ic.eye, _show ? 'Hide the password' : 'Show the password', () => setState(() => _show = !_show), color: _show ? t.accentText : t.muted)), error: _badPass),
        const Gap(24),
        Btn.main('Sign in', _go), const Gap(4),
        Btn.ghost('Trouble signing in?', () => open<void>(context, const SignInHelp())),
        if (Env.dev) ...[const Gap(24), Rows([Line('Practice server', sub: _server, left: const Tile(Ic.plug), onTap: _where)])],
      ]))),
    );
  }
}

/// The sign-in ended in the middle of the work: the password once more, and everything goes on.
Future<void> signInAgain(BuildContext context, WidgetRef ref) => open<void>(context, SignIn(email: ref.now.me.email, again: true));

class SignInHelp extends StatelessWidget {
  const SignInHelp({super.key});
  @override
  Widget build(BuildContext context) => Page_('Trouble signing in', body: [
    Padding(padding: side.copyWith(top: 8), child: Stack_([
      const Rows([
        Line('Forgot your password?', sub: 'Open Hoistra on the web and choose “Forgot password”. The new password works here too.', left: Tile(Ic.password), top: true),
        Line('No account yet?', sub: 'Your facility manager or administrator adds you. You get an email with a link.', left: Tile(Ic.userPlus), top: true),
        Line('Too many tries?', sub: 'Wait five minutes, then try once more.', left: Tile(Ic.clock), top: true),
      ]),
      Btn('Write to support', () async {
        if (!await launchUrl(Uri(scheme: 'mailto', path: 'support@hoistra.ai', query: 'subject=${Uri.encodeComponent('I cannot sign in on my phone')}')) && context.mounted) toast(context, 'This phone has no email app.', mood: Mood.warn);
      }, icon: Ic.envelopeSimple),
    ])),
  ]);
}

/// A phone that several people use: each picks their own name.
class WhoIsIt extends ConsumerWidget {
  const WhoIsIt({super.key, this.said});
  final String? said;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final L = ref.watch(door.select((d) => d.people)), s = ref.read(door.notifier);
    Future<void> pick(Profile p) async {
      if (p.look && await s.unlock(p)) return;
      if (context.mounted) await open<void>(context, SignIn(email: p.email, back: true));
      if (context.mounted) home(context);
    }

    return Scaffold(
      body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(20, 56, 20, 24), children: [
        const Align(alignment: Alignment.centerLeft, child: Mark(size: 52)), const Gap(24),
        Text('Who is using this phone?', style: context.t1), const Gap(6),
        Text('Each person sees only their own work.', style: context.body.on(context.tone.ink2)), const Gap(20),
        if (said != null) Padding(padding: const EdgeInsets.only(bottom: 16), child: Note(said!, mood: Mood.warn)),
        Rows([
          for (final p in L) Line(p.name.isEmpty ? p.email : p.name, sub: p.job.isEmpty ? p.email : p.job, left: Face(p.name.isEmpty ? p.email : p.name, id: p.id), end: p.look ? Icon(Ic.fingerprintSimple, size: 20, color: context.tone.muted) : null, onTap: () => pick(p)),
          Line('Someone else', sub: 'Sign in with your own account', left: const Tile(Ic.userPlus), onTap: () => open<void>(context, const SignIn(back: true))),
        ]),
      ])),
    );
  }
}

class Locked extends ConsumerWidget {
  const Locked({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(door), s = ref.read(door.notifier);
    return Scaffold(
      body: SafeArea(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
        const Spacer(), const Mark(size: 64), const Gap(24),
        Text('Hello ${w.first(d.who?.name ?? '')}', style: context.t1), const Gap(6), Text('Your work is locked', style: context.body.on(context.tone.ink2)),
        const Spacer(),
        SizedBox(width: double.infinity, child: Btn.main('Open it', s.unlock, icon: Ic.fingerprintSimple)), const Gap(6),
        Btn.ghost('Use the password instead', s.change),
      ]))),
    );
  }
}

/// The place where the phone keeps the keys does not open. The work is still there, so this page never throws it away by itself.
class SafeShutPage extends ConsumerWidget {
  const SafeShutPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.read(door.notifier);
    return Moment(Ic.lockKey, 'Your phone does not open its safe', 'Hoistra keeps the key to your work there. Your work is still on this phone. Restart the phone, then try again.', mood: Mood.warn, actions: [
      Btn.main('Try again', s.again),
      Btn.ghost('Start again without it', () async { if (await sure(context, 'Start again?', 'Work on this phone that was not sent is lost. Everything that was sent stays in Hoistra.', 'Start again')) await s.startOver(); }, color: context.tone.risk),
    ]);
  }
}

class OldVersion extends StatelessWidget {
  const OldVersion({super.key});
  @override
  Widget build(BuildContext context) => Moment(Ic.arrowsClockwise, 'Hoistra needs an update', 'This version is too old to send your work safely. What you did is kept on the phone and is sent after the update.', mood: Mood.warn, actions: [
    if (Env.live) Btn.main('Get the update', () => launchUrl(Uri.parse('https://play.google.com/store/apps/details?id=ai.hoistra.app'), mode: LaunchMode.externalApplication))
    else Text('This is a test version. Ask the person who gave it to you for the new one, and put it over this one: do not remove the app first.', textAlign: TextAlign.center, style: context.body),
  ]);
}

/// Two questions on the first day: a look instead of the password, and alerts.
class FirstDay extends ConsumerStatefulWidget {
  const FirstDay({super.key});
  @override
  ConsumerState<FirstDay> createState() => _FirstDayState();
}

class _FirstDayState extends ConsumerState<FirstDay> {
  int _at = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_can());
  }

  Future<void> _can() async {
    var ok = false;
    try {
      ok = await LocalAuthentication().isDeviceSupported();
    } catch (_) {}
    if (mounted && !ok && _at == 0) setState(() => _at = 1);
  }

  Future<void> _next() async {
    if (_at == 0) return setState(() => _at = 1);
    await ref.read(door.notifier).firstDayDone();
  }

  @override
  Widget build(BuildContext context) {
    final name = w.first(ref.watch(door).who?.name ?? ''), t = context.tone;
    Widget page(IconData i, String title, String text, List<(IconData, String, String)> L, String yes, Future<void> Function() go) => Scaffold(
      body: SafeArea(bottom: false, child: Column(children: [
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 56, 20, 20), children: [
          Align(alignment: Alignment.centerLeft, child: Tile(i, mood: Mood.accent, size: 64)), const Gap(24), Text(title, style: context.t1), const Gap(6), Text(text, style: context.body.on(t.ink2)), const Gap(20),
          Rows([for (final (a, b, c) in L) Line(b, sub: c, left: Tile(a), top: true)]),
        ])),
        ActionBar([Btn.main(yes, go), Btn.ghost('Not now', _next)]),
      ])),
    );
    return _at == 0
        ? page(Ic.fingerprintSimple, 'Open it with a look', '${name.isEmpty ? '' : '$name, use '}${name.isEmpty ? 'Use ' : ''}your face or finger instead of the password.', const [
            (Ic.lockKey, 'It locks after 5 minutes away', 'Nobody else opens your work.'), (Ic.deviceMobile, 'It stays on this phone', 'Hoistra never sees your face or finger.'),
          ], 'Switch it on', () async { if (await ref.read(door.notifier).setLook(true)) await _next(); })
        : page(Ic.bell, 'Only when you have something to do', 'Hoistra tells you about your own work and nothing else.', const [
            (Ic.clipboardText, 'A new job, or one that changed', 'Critical jobs also ring at night.'), (Ic.chatCircleText, 'An answer you wait for', 'So you do not have to look again and again.'), (Ic.moon, 'Quiet when you are off', 'You choose the hours.'),
          ], 'Switch alerts on', () async { await alertsOn(); await _next(); });
  }
}

/// The first full load: the phone gets everything it needs to work without a signal.
class FirstLoad extends ConsumerWidget {
  const FirstLoad({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, no = b.no, off = !b.online && !b.busy || no != null;
    return Scaffold(body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(28), child: Column(children: [
      LiftArt(part: off ? 0 : null), const Gap(24),
      Text(no != null ? 'Hoistra does not open yet' : off ? 'No signal yet' : 'Getting your week ready', textAlign: TextAlign.center, style: context.t1), const Gap(8),
      Text(no ?? (off ? 'The first time, Hoistra needs a signal. After that your work is on the phone.' : 'Your jobs, buildings and assets come onto the phone, so they open without a signal.'), textAlign: TextAlign.center, style: context.body.on(context.tone.ink2)),
      if (off) Padding(padding: const EdgeInsets.only(top: 24), child: Btn.main('Try again', ref.desk.sync)),
      if (off) Padding(padding: const EdgeInsets.only(top: 6), child: Btn.ghost('Sign out', ref.read(door.notifier).signOut)),
    ])))));
  }
}
