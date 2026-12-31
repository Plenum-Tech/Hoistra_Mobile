import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../files.dart';
import '../work/bits.dart';
import '../work/finish.dart';
import '../work/job.dart';
import '../work/link.dart';
import '../work/steps.dart';

/// Finished work, on one page: photos, note, time and answers. Agree, or send it back with the reason.
class CheckWork extends ConsumerWidget {
  const CheckWork(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, j = b.job(id);
    if (j == null) return const Page_('Check the work', body: [Empty(Ic.checkCircle, 'This job is not here any more')]);
    if (j.status != 'check' && isHere(context)) return Page_('Check the work', body: [Empty(Ic.checkCircle, 'This was checked already', text: 'It is ${w.low(statusWords[j.status] ?? '')} now.', action: Btn('Open the job', () => swap<void>(context, JobPage(j.id)), small: true))]);
    final f = j.finish ?? const {}, at = w.when(f['at']), cert = rec(f['cert']), flags = j.steps.where((s) => s.answer?.bad ?? false).toList(), skipped = j.steps.where((s) => s.answer?.na ?? false).length, waits = j.review?['waits'] == 'certificate', failed = f['result'] == 'fail';
    final by = str(f['by']).isEmpty ? b.nameOf(j.who) : b.name(str(f['by'])), photos = [for (final x in j.files) if (x.image && x.step.isEmpty && x.kind != 'request' && (j.started == null || x.at == null || !x.at!.isBefore(j.started!))) x], first = w.first(by);
    return Page_(j.ref, sub: 'Check the work', not: j.id, refresh: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [Pri(j.priority), Sort(j.kind), const StatusPill('check')]), const Gap(10),
        Text(j.title, style: context.tq), const Gap(8),
        Row(children: [PersonFace(str(f['by']), size: 28), const SizedBox(width: 8), Expanded(child: Text(at == null ? by : '$by, ${w.near(at)} at ${w.hm(at)}', style: context.t3.on(context.tone.ink2)))]),
      ]),
      if (waits) Note('The certificate is still to come', mood: Mood.warn, icon: Ic.certificate, text: 'You can agree the work when the paper is here.${str(cert['from']).isEmpty ? '' : ' ${cert['from']} sends it${w.when(cert['by']) == null ? '' : ' by ${w.dayShort(w.when(cert['by'])!)}'}.'}', extra: Btn('Add it myself', () => open<void>(context, CertPage(j.id)), small: true)),
      if (failed) Note('The check did not pass', mood: Mood.risk, icon: Ic.warning, text: str(f['failed'])),
      if (photos.isNotEmpty) Photos(photos) else const Note('No photos of the finished work', mood: Mood.warn, icon: Ic.camera),
      if (str(f['note']).isNotEmpty) Text(str(f['note']), style: context.body),
      Kv([
        if (j.steps.isNotEmpty) ('Steps', '${j.steps.length - skipped} answered${skipped > 0 ? ', $skipped not applicable' : ''}'),
        ('Time', '${w.length(int_(f['seconds']))}${int_(f['timerSeconds']) > 0 && (int_(f['timerSeconds']) - int_(f['seconds'])).abs() > 120 ? ', timer said ${w.length(int_(f['timerSeconds']))}' : ''}'),
        if (str(f['why']).isNotEmpty) ('Time changed because', str(f['why'])),
        ('Fixed in one visit', f['oneVisit'] == true ? 'Yes' : 'No'),
        if (str(cert['no']).isNotEmpty) ('New certificate', '${cert['no']}${w.when(cert['expires']) == null ? '' : ', to ${w.dayLong(w.when(cert['expires'])!)}'}'),
        for (final p in j.parts.where((p) => p['used'] == true)) (str(p['name']), '${p['qty']} used'),
      ]),
      for (final s in flags) Note('${s.answer!.v == 'fail' ? 'Failed' : 'Flagged'}: ${s.t}', mood: Mood.warn, icon: Ic.flag, text: answerSay(s), extra: s.answer!.files.isEmpty ? null : Photos(s.answer!.files, across: 3)),
      if (j.steps.isNotEmpty) Rows([Line('See all answers', left: const Tile(Ic.listChecks), onTap: () => open<void>(context, AllSteps(j.id)))]),
    ], gap: 20))], bar: ActionBar(row: true, [
      Btn('Send back', () => _back(context, ref, j, first)),
      Expanded(child: Btn.main(failed ? 'Agree the result' : 'Agree, close the job', waits ? null : () async {
        final r = await ref.desk.decide('review.agree', {'id': j.id});
        if (context.mounted) await swap<void>(context, _Agreed(j, r));
      }, enabled: !waits)),
    ]));
  }

  Future<void> _back(BuildContext context, WidgetRef ref, Job j, String first) async {
    const L = {'The photo is not clear': 'Please add a sharper photo of the finished work.', 'It still does not work': 'It stopped again. Please go back and look.', 'Something is missing': 'Please finish what is missing.'};
    final say = TextEditingController(), redo = <String>{};
    String? bad;
    final ok = await sheet<bool>(context, 'Send it back', (c) => StatefulBuilder(builder: (c, set) => Stack_([
      Picks([for (final e in L.entries) Pick(e.key, say.text == e.value, () => set(() { say.text = e.value; bad = null; }))]),
      Fld('What should $first do?', Inp(say, lines: 3, place: 'Say what is missing', bad: bad != null, onChanged: (_) => set(() => bad = null)), error: bad),
      if (j.steps.isNotEmpty) Fld('Which steps must be done again?', Rows([for (final s in j.steps) Opt(s.t, redo.contains(s.id), () => set(() => redo.contains(s.id) ? redo.remove(s.id) : redo.add(s.id)), many: true)]), hint: 'None, if the steps are fine.'),
      Btn.main('Send it back', () async {
        if (say.text.trim().isEmpty) return set(() => bad = 'Say what is missing.');
        await ref.desk.decide('review.back', {'id': j.id, 'note': say.text.trim(), if (redo.isNotEmpty) 'steps': redo.toList()});
        if (c.mounted) leave(c, true);
      }, icon: Ic.arrowUUpLeft),
    ])), sub: j.out ? '$first reads your reason when they open the link again. The answers are kept.' : 'It returns to the same person, with your reason. The answers are kept.');
    if (ok != true || !context.mounted) return;
    final c = Navigator.of(context, rootNavigator: true).context;
    leave(context);
    if (!j.out) return toast(c, 'Sent back to $first');
    await linkSheet(c, j, title: 'Sent back. Tell $first');
  }
}

class _Agreed extends ConsumerWidget {
  const _Agreed(this.j, this.r);
  final Job j;
  final Rec r;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, f = j.finish ?? const {}, cert = rec(f['cert']);
    return Moment(Ic.checkFat, 'Completed', b.me.readOnly ? 'Agreed.' : 'Hoistra has the new facts now.', body: [Rows([
      if (str(cert['no']).isNotEmpty) Line('New certificate', sub: '${cert['no']}${w.when(cert['expires']) == null ? '' : ', to ${w.dayLong(w.when(cert['expires'])!)}'}', left: const Tile(Ic.certificate, mood: Mood.ok)),
      if (j.assetName.isNotEmpty) Line(j.assetName, sub: 'This job is in its history', left: const Tile(Ic.cube, mood: Mood.ok)),
      if (int_(f['seconds']) > 0) Line('${w.first(b.nameOf(j.who))}, ${w.length(int_(f['seconds']))}', sub: 'The hours are on the job', left: const Tile(Ic.timer, mood: Mood.ok)),
      if (j.by.k == 'user' && j.by.id != b.me.id) Line(b.name(j.by.id), sub: 'Told, with the note and photos', left: const Tile(Ic.bell, mood: Mood.ok)),
    ])], actions: [Btn.main('Back to Needs you', () => home(context)), Btn.ghost('See the report', () => swap<void>(context, RecordPage(j.id)))]);
  }
}
