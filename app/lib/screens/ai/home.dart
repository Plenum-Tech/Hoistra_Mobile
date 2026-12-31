import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../chat/bits.dart';
import '../me.dart';
import '../plan/plan.dart';
import '../work/job.dart';
import '../work/list.dart';
import 'ask.dart';

/// Ask Hoistra, with a short word on what matters now. The word comes from the records on this phone, so it is there without signal too.
class AiHome extends ConsumerWidget {
  const AiHome({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, me = b.me, on = aiOn(b), t = context.tone;
    void ask(String q) => open<void>(context, AskPage(first: q));
    final run = b.running, late_ = b.jobs.where((j) => j.active && j.status != 'await' && j.late && (me.decides || b.mine(j))).toList(), ends = [for (final p in b.plans) if (w.when(rec(p.m['cert'])['expires']) case final DateTime e when w.daysTo(e) <= 30) (p, e)]..sort((x, y) => x.$2.compareTo(y.$2)), cards = b.cards.where((c) => c.user == me.id && c.days != null && c.days! <= 30).toList(), next = todays(b).where((j) => j.id != run?.id).firstOrNull;
    final brief = <Widget>[
      if (run != null) Line('You are on ${w.low(run.title)}', sub: 'The timer is running', left: const Tile(Ic.timer, mood: Mood.ok), onTap: () => open<void>(context, JobPage(run.id))),
      if (late_.isNotEmpty) Line(late_.length == 1 ? '${late_.first.title} is late' : '${late_.length} jobs are late', sub: late_.length == 1 ? late_.first.dueSay : 'The oldest: ${late_.last.title}', left: const Tile(Ic.clockCountdown, mood: Mood.risk), onTap: () => open<void>(context, late_.length == 1 ? JobPage(late_.first.id) : const SearchPage())),
      if (next != null && run == null) Line('Next: ${next.title}', sub: next.dueSay, left: const Tile(Ic.clipboardText, mood: Mood.accent), onTap: () => open<void>(context, JobPage(next.id))),
      if (ends.isNotEmpty) Line('${str(rec(ends.first.$1.m['cert'])['name'])} ${w.daysTo(ends.first.$2) < 0 ? 'ran out' : 'ends'} ${w.near(ends.first.$2)}', sub: ends.first.$1.assetName, left: Tile(Ic.certificate, mood: w.daysTo(ends.first.$2) < 0 ? Mood.risk : Mood.warn), onTap: () => open<void>(context, PlanPage(ends.first.$1.id))),
      if (cards.isNotEmpty) Line('Your ${w.low(cards.first.name)} ${cards.first.days! < 0 ? 'ran out' : 'runs out'} ${w.near(cards.first.expires!)}', left: const Tile(Ic.identificationCard, mood: Mood.warn), onTap: () => open<void>(context, CardPage(cards.first.id))),
      if (run == null && late_.isEmpty && next == null && ends.isEmpty && cards.isEmpty) const Line('Nothing is late and nothing runs out soon', left: Tile(Ic.checkCircle, mood: Mood.ok), arrow: false),
    ];
    final Q = me.decides ? const ['Which jobs are late, and why?', 'Which certificates run out in the next 60 days?', 'Which assets break down most often?', 'How is each vendor doing this month?']
        : me.desk ? const ['What work is planned in my building this week?', 'When was this fault fixed before?', 'Who looks after the lifts?'] : [if (run != null && run.assetName.isNotEmpty) 'What was done on ${run.assetName} before?', if (next != null && next.assetName.isNotEmpty) 'What do I need to know about ${next.assetName}?', 'Which parts are running low?', 'What is planned in my buildings this week?'];
    return Root('Ask Hoistra', over: 'Answers from your own records', right: [if (on) IconTap(Ic.clockCounterClockwise, 'Past questions', () => open<void>(context, const PastQuestions()))], body: const [], child: Column(children: [
      Expanded(child: RefreshIndicator(color: t.accentBtn, backgroundColor: t.surface, onRefresh: () => ref.desk.sync(), child: ListView(padding: const EdgeInsets.only(bottom: 20), physics: const AlwaysScrollableScrollPhysics(), children: [
        Section('Right now', Rows(brief)),
        if (!on && b.server.isNotEmpty) Padding(padding: side.copyWith(top: 20), child: const Note('The AI is not connected here', icon: Ic.info, text: 'This server has no line to Hoistra’s AI yet. Everything above comes from your records and works without it.')),
        if (on) Section('You could ask', Rows([for (final q in Q) Line(q, left: const Tile(Ic.sparkle), onTap: () => ask(q))])),
        Padding(padding: side.copyWith(top: 20), child: Text('Hoistra reads only what you may see, and changes nothing by itself.', style: context.t5)),
      ]))),
      Composer('Ask about your buildings', (s, _, _) async => ask(s), add: false),
    ]));
  }
}

class PastQuestions extends ConsumerStatefulWidget {
  const PastQuestions({super.key});
  @override
  ConsumerState<PastQuestions> createState() => _PastQuestionsState();
}

class _PastQuestionsState extends ConsumerState<PastQuestions> {
  @override
  Widget build(BuildContext context) => LoadedPage('Past questions', '/questions', (c, r, _) {
    final L = recs(r['threads']);
    return Page_('Past questions', sub: 'Only you can see these', body: [
      if (L.isEmpty) Empty(Ic.sparkle, r['available'] == false ? 'Past questions do not load just now' : 'No questions yet', text: 'What you ask here stays here.') else Padding(padding: side.copyWith(top: 8), child: Rows([for (final x in L) Line(str(x['title']).isEmpty ? 'A question' : str(x['title']), sub: w.when(x['at']) == null ? null : w.cap(w.near(w.when(x['at'])!)), left: const Tile(Ic.sparkle), onTap: () => _open(c, x))])),
    ]);
  });

  Future<void> _open(BuildContext c, Rec x) async {
    try {
      final t = rec((await ref.desk.page('/questions/${x['id']}'))['thread']);
      if (!c.mounted) return;
      await open<void>(c, AskPage(session: str(x['id']), turns: [for (final q in recs(t['turns'])) Turn(str(q['question']))..answer = str(q['answer'])..done = true]));
    } on NoSignal catch (e) {
      if (c.mounted) toast(c, e.say, mood: Mood.warn);
    } on Refusal catch (e) {
      if (c.mounted) toast(c, e.say, mood: Mood.warn);
    }
  }
}
