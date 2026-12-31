import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/words.dart' as w;
import '../../ui/frame.dart';

/// This server's own address, as the phone reaches it.
String _server(WidgetRef ref) => ref.read(door).who?.server ?? '';

/// A vendor has no account and no app. They get an address that opens this one job in their browser.
/// Gives true when it went out one way or another.
Future<bool> linkSheet(BuildContext context, Job j, {String? title}) async =>
    await sheet<bool>(context, title ?? (j.link == null ? 'Send it to ${j.vendorName}' : 'The link for ${j.vendorName}'), (_) => _Send(j.id), sub: 'It opens this one job in their browser. They need no app and no account.') ?? false;

class _Send extends ConsumerStatefulWidget {
  const _Send(this.id);
  final String id;
  @override
  ConsumerState<_Send> createState() => _SendState();
}

class _SendState extends ConsumerState<_Send> {
  bool _photos = true;
  Rec? _v;

  @override
  void initState() {
    super.initState();
    _look();
  }

  /// The vendor's number and email, from the last copy and then from the server.
  Future<void> _look() async {
    final d = ref.desk, path = '/vendors/${ref.now.job(widget.id)?.vendor}';
    for (final get in [d.kept, d.page]) {
      try {
        final r = await get(path);
        if (mounted && r != null) setState(() => _v = r);
      } catch (_) {
        // without them the link can still be copied
      }
    }
    if (mounted) setState(() => _v ??= const {});
  }

  /// The message with the address in it. The link is made the first time.
  Future<String?> _words({bool bare = false}) async {
    final d = ref.desk;
    if (ref.now.job(widget.id)?.link == null) await d.decide('job.link', {'id': widget.id, 'photos': _photos});
    for (var i = 0; i < 4 && mounted && ref.now.job(widget.id)?.link == null; i++) {
      await d.sync();
    }
    if (!mounted) return null;
    final b = ref.now, j = b.job(widget.id), at = '${_server(ref)}${str(j?.link?['path'])}';
    if (j?.link == null) throw const NoSignal('The link is made, but it did not arrive here yet. Try again in a minute.');
    return bare ? at : '${b.me.company.isEmpty ? 'A job for you' : '${b.me.company} has a job for you'}: ${j!.title}, ${b.building(j.building)?.name ?? j.place}${j.due == null ? '' : ', by ${w.dayLong(j.due!)}'}. Open it here: $at';
  }

  Future<void> _out(String kind) async {
    final s = await _words(bare: kind == 'copy');
    if (s == null || !mounted) return;
    switch (kind) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: s));
      case 'share':
        await SharePlus.instance.share(ShareParams(text: s));
      default:
        // Both kinds of phone read the words after "?&body=".
        final to = kind == 'sms' ? 'sms:${str(_v?['phone']).replaceAll(RegExp(r'[^0-9+]'), '')}?&body=${Uri.encodeComponent(s)}' : 'mailto:${str(_v?['email'])}?subject=${Uri.encodeComponent(ref.now.job(widget.id)?.title ?? 'A job')}&body=${Uri.encodeComponent(s)}';
        final ok = await launchUrl(Uri.parse(to)).catchError((_) => false);
        if (!mounted) return;
        if (!ok) return toast(context, kind == 'sms' ? 'This phone cannot send texts. Copy the link instead.' : 'This phone has no email app. Copy the link instead.', mood: Mood.warn);
    }
    if (!mounted) return;
    final c = Navigator.of(context, rootNavigator: true).context;
    leave(context, true);
    if (kind == 'copy' && c.mounted) toast(c, 'The link is copied');
  }

  Future<void> _end() async {
    final j = ref.now.job(widget.id);
    if (!await sure(context, 'Close the link?', 'It stops working at once. ${j?.vendorName ?? 'The vendor'} keeps the job, and you can make a new link.', 'Close it') || !mounted) return;
    await ref.desk.decide('job.unlink', {'id': widget.id});
    await ref.desk.sync();
    if (!mounted) return;
    final c = Navigator.of(context, rootNavigator: true).context;
    leave(context, false);
    if (c.mounted) toast(c, 'The link does not work any more');
  }

  @override
  Widget build(BuildContext context) {
    final j = ref.b.job(widget.id), v = _v, l = j?.link;
    if (j == null) return const SizedBox();
    if (v == null) return const BoneRows(2, thumb: 40);
    final phone = str(v['phone']), email = str(v['email']), who = str(v['contact']).isEmpty ? '' : w.first(str(v['contact']));
    final ways = [
      if (phone.isNotEmpty) ('Text ${who.isEmpty ? phone : who}', Ic.chatCircleText, 'sms'), if (email.isNotEmpty) ('Email ${who.isEmpty ? email : who}', Ic.envelopeSimple, 'mail'),
      ('Copy the link', Ic.copy, 'copy'), ('Send it another way', Ic.shareNetwork, 'share'),
    ];
    return Stack_([
      if (l != null) Text(linkSay(j), style: context.body.on(context.tone.ink2)),
      if (l == null && j.files.any((f) => f.image && f.step.isEmpty && !f.kind.startsWith('wo:'))) Rows([Toggle('Show them the photos of the problem', _photos, (x) => setState(() => _photos = x))]),
      Stack_([for (final (i, x) in ways.indexed) i == 0 ? Btn.main(x.$1, () => _out(x.$3), icon: x.$2) : Btn(x.$1, () => _out(x.$3), icon: x.$2)], gap: 10),
      if (l != null) Btn.ghost('Close this link', _end),
    ], gap: 20);
  }
}

/// How the link stands: opened, and by whom.
String linkSay(Job j) {
  final l = j.link!, seen = w.when(l['opened']), made = w.when(l['at']), who = str(l['who']);
  if (seen != null) return '${who.isEmpty ? 'Opened' : '$who opened it'} ${w.near(seen)} at ${w.hm(seen)}.';
  return 'Made ${made == null ? '' : '${w.near(made)} at ${w.hm(made)}'}. Not opened yet.';
}

/// The vendor's part of a job, for the manager who gave it to them.
class VendorLink extends StatelessWidget {
  const VendorLink(this.j, {super.key});
  final Job j;
  @override
  Widget build(BuildContext context) => Rows([
    if (j.link == null) Line('Send them the job', sub: '${j.vendorName} has not got it from you yet', left: const Tile(Ic.paperPlaneTilt, mood: Mood.accent), onTap: () => linkSheet(context, j))
    else Line(w.when(j.link!['opened']) == null ? 'They have not opened it yet' : 'They work through the link', sub: linkSay(j), left: Tile(Ic.linkSimple, mood: w.when(j.link!['opened']) == null ? Mood.warn : Mood.ok), onTap: () => linkSheet(context, j)),
  ]);
}

/// Cards with a code for each place, to print. Whoever scans one can say what is wrong there.
Future<void> codesSheet(BuildContext context, Building x) => sheet<void>(context, 'Codes for the walls', (_) => Consumer(builder: (c, ref, _) {
  Future<String> page() async => '${_server(ref)}${str((await ref.desk.decide('codes.make', {'building': x.id, 'server': _server(ref)}))['path'])}';
  return Stack_([
    Text('One card for the building and one for each of its places. People scan it with their camera, write what is wrong, and it comes to you as a ticket. They need no app and no account.', style: c.body.on(c.tone.ink2)),
    Stack_([
      Btn.main('Send the page to my computer', () async { final s = await page(); await SharePlus.instance.share(ShareParams(text: s)); }, icon: Ic.shareNetwork),
      Btn('Open it here', () async { final s = await page(); if (!await launchUrl(Uri.parse(s), mode: LaunchMode.externalApplication).catchError((_) => false) && c.mounted) toast(c, 'This phone has no browser.', mood: Mood.warn); }, icon: Ic.arrowSquareOut),
    ], gap: 10),
    Text('The page to print opens for one day. The codes on the walls keep working.', style: c.t4),
  ], gap: 20);
}), sub: x.name);

/// Reaches somebody who left a number or an address with their ticket.
Future<void> reach(BuildContext c, String to) async {
  if (to.contains('@')) {
    if (!await launchUrl(Uri(scheme: 'mailto', path: to.trim())).catchError((_) => false) && c.mounted) toast(c, 'This phone has no email app. The address is $to.', mood: Mood.warn);
  } else if (to.replaceAll(RegExp(r'[^0-9]'), '').length > 5) {
    await call(c, to);
  } else {
    toast(c, to);
  }
}
