import '../core/effects.dart';
import '../core/words.dart' as w;
import '../ui/frame.dart';
import 'work/job.dart';

const _quietKinds = {'read.mark', 'alert.read', 'settings.set'};

/// What waits on this phone, what could not be saved and why, and what still works without signal.
class SendingPage extends ConsumerWidget {
  const SendingPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, L = b.waiting.where((a) => !_quietKinds.contains(a.kind)).toList(), files = b.filesWaiting, bad = b.refused, badFiles = b.filesRefused, n = L.length + files.length;
    String on(Act a) {
      final j = b.job(a.job);
      return [if (j != null) j.title else if (a.kind == 'ticket.create') str(a.data['title']), w.stamp(a.at)].where((x) => x.isNotEmpty).join(', ');
    }

    return Page_('Sending', refresh: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      if (n == 0 && bad.isEmpty && badFiles.isEmpty) Note('Everything is sent', mood: Mood.ok, text: b.updated == null ? null : 'Last checked ${w.agoSay(b.updated!)}.')
      else if (n > 0) Text(b.online ? '${w.many(n, 'thing')} on the way' : '${w.many(n, 'thing')}, saved on this phone', style: context.t2),
      if (n > 0 && !b.online) Text('They go by themselves when the signal is back. You can close the app.', style: context.body.on(context.tone.ink2)),
      if (n > 0 && b.readOnly) const Note('Saving is switched off on the server for now', mood: Mood.warn, text: 'Your work waits here and is sent when it is switched on again.'),
      if (bad.isNotEmpty) Section('Could not be saved', Column(children: [for (final a in bad) Padding(padding: const EdgeInsets.only(bottom: 10), child: Clash(a))]), n: bad.length),
      if (badFiles.isNotEmpty) Section('Photos that did not go', Rows([for (final f in badFiles) Line(f.name, sub: f.said, left: const Tile(Ic.image, mood: Mood.risk), arrow: false, below: Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 8, runSpacing: 8, children: [
        if (f.state == 'refused') Btn('Try again', () => ref.desk.retryFile(f.id), small: true, icon: Ic.arrowsClockwise),
        Btn.ghost('Remove', () async { if (f.state == 'lost' || await sure(context, 'Remove this photo?', 'Hoistra does not have it. It is gone from this phone too.', 'Remove it')) await ref.desk.dropFile(f.id); }, small: true),
      ])))]), n: badFiles.length),
      if (L.isNotEmpty) Section('Waiting to send', Rows([for (final a in L) Line(a.words, sub: on(a), left: const Tile(Ic.clock), onTap: b.job(a.job) == null ? null : () => open<void>(context, JobPage(a.job)))]), n: L.length),
      if (files.isNotEmpty) Section('Photos and papers', Rows([for (final f in files) Line(f.name, sub: w.size(f.bytes), left: SizedBox(width: 44, height: 44, child: ClipRRect(borderRadius: BorderRadius.circular(10), child: f.name.endsWith('.pdf') ? const Tile(Ic.filePdf) : FileImage_(f.id, f.name, small: true))))]), n: files.length),
      if (!b.online) const Section('What still works', Kv([('Your jobs, steps and photos', 'Yes'), ('New tickets and messages', 'Sent later'), ('Assets and manuals you opened', 'Yes'), ('Approving, giving out', 'Needs signal'), ('Ask Hoistra', 'Needs signal')])),
    ], gap: 20))], bar: n == 0 ? null : ActionBar([Btn('Send now', () async { await ref.desk.sendNow(); if (context.mounted && !ref.now.online) toast(context, 'Still no signal. Nothing is lost.', mood: Mood.warn); }, icon: Ic.cloudArrowUp)]));
  }
}

/// One thing the server did not take: what the person did, what happened meanwhile, and what to do now.
class Clash extends ConsumerWidget {
  const Clash(this.a, {super.key});
  final Act a;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = ref.b.job(a.job), words = [str(a.data['note']), str(a.data['text']), str(a.data['words']), str(rec(a.data['answer'])['note'])].where((x) => x.isNotEmpty).firstOrNull;
    return Box(mood: Mood.risk, child: Stack_([
      Text(a.words, style: context.b),
      Text(a.said.isEmpty ? 'The server could not take this.' : a.said, style: context.body),
      Text([if (j != null) j.title, w.stamp(a.at)].join(', '), style: context.t4),
      if (words != null) Container(width: double.infinity, padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: context.tone.surface, borderRadius: BorderRadius.circular(10)), child: Text(words, style: context.t3)),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (j != null) Btn('Open the job', () => open<void>(context, JobPage(j.id)), small: true),
        Btn('Try again', () => ref.desk.retry(a), small: true, icon: Ic.arrowsClockwise),
        Btn.ghost('Let it go', () async { if (await sure(context, 'Let this go?', 'What you did here is removed from this phone. The server does not have it.', 'Let it go')) await ref.desk.letGo(a); }, small: true),
      ]),
    ], gap: 10));
  }
}
