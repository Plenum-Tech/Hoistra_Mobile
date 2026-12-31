import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../plan/plan.dart';
import '../work/bits.dart';
import 'approve.dart';

const askWords = {'allow': 'Can this start?', 'part': 'Needs a part', 'vendor': 'Needs a vendor', 'time': 'Needs more time', 'give': 'Cannot do this job', 'plan': 'A planned task', 'leave': 'Asks for leave', 'other': 'A question'};
const askIcons = {'allow': Ic.handPalm, 'part': Ic.box, 'vendor': Ic.storefront, 'time': Ic.clock, 'give': Ic.userSwitch, 'plan': Ic.repeat, 'leave': Ic.sun, 'other': Ic.question};

class AskRow extends ConsumerWidget {
  const AskRow(this.a, {super.key});
  final Ask a;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, j = b.job(a.job);
    return Line('${w.first(b.name(a.by))}: ${w.low(askWords[a.kind] ?? 'a question')}', sub: j?.title ?? b.plan(a.plan)?.title ?? a.text, left: Tile(askIcons[a.kind] ?? Ic.question, mood: a.kind == 'allow' ? Mood.risk : Mood.warn), onTap: () => open<void>(context, AskAnswer(a.id)));
  }
}

/// A question from the team, and the answer: yes or no, with a few words.
class AskAnswer extends ConsumerStatefulWidget {
  const AskAnswer(this.id, {super.key});
  final String id;
  @override
  ConsumerState<AskAnswer> createState() => _AskAnswerState();
}

class _AskAnswerState extends ConsumerState<AskAnswer> {
  final _say = TextEditingController();
  String? _bad;
  @override
  Widget build(BuildContext context) {
    final b = ref.b, a = b.asks.where((x) => x.id == widget.id).firstOrNull;
    if (a == null) return const Page_('A question', body: [Empty(Ic.question, 'This question is not here any more')]);
    final j = b.job(a.job), p = b.plan(a.plan), who = w.first(b.name(a.by, you: false)), d = a.data, until = w.when(d['until']), to = w.when(d['to']), mine = a.by == b.me.id;
    final check = j?.checks.where((c) => c.key == a.check).firstOrNull;
    final (yes, no) = switch (a.kind) { 'allow' => ('Allow it once', 'Do not allow it'), 'part' => ('Yes, I order it', 'No'), 'vendor' => ('Yes, I call them', 'No'), 'time' => ('Yes, take the time', 'No'), 'plan' || 'leave' => ('Agree', 'Say no'), _ => ('Yes', 'No') };
    final facts = <(String, String)>[
      if (str(d['part']).isNotEmpty) ('Part', '${d['part']}${int_(d['qty']) > 0 ? ', ${d['qty']}' : ''}'), if (until != null) ('Until', w.dayFull(until)), if (w.when(d['back']) != null) ('Comes back', w.dayFull(w.when(d['back'])!)),
      if (a.kind == 'plan' && to != null) ('New date', w.dayFull(to)), if (w.when(d['was']) != null) ('Now planned for', w.dayFull(w.when(d['was'])!)),
    ];
    Future<void> answer(bool ok) async {
      final s = _say.text.trim();
      if (!ok && s.isEmpty) return setState(() => _bad = 'Say why not, so $who knows what to do.');
      if (ok && a.kind == 'allow' && s.isEmpty) return setState(() => _bad = 'Say why it may go on. The reason stays on the job with your name.');
      await ref.desk.decide('ask.answer', {'id': a.id, 'yes': ok, 'text': s});
      if (context.mounted) { leave(context); toast(context, '$who has your answer'); }
    }

    return Page_(askWords[a.kind] ?? 'A question', refresh: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [PersonFace(a.by), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(b.name(a.by), style: context.b), if (a.at != null) Text(w.stamp(a.at!), style: context.t4), const Gap(8), Text(a.text, style: context.body)]))]),
      if (check != null) Note(check.head, mood: Mood.risk, icon: Ic.warning, text: check.text),
      if (facts.isNotEmpty) Kv(facts),
      if (j != null) Section('The job', JobRows([j])),
      if (p != null) Rows([Line(p.title, sub: '${p.assetName}, ${p.every}', left: const Tile(Ic.repeat), onTap: () => open<void>(context, PlanPage(p.id)))]),
      if (a.kind == 'give' && j != null && j.active && b.me.decides) Btn('Give the job to somebody else', () => open<void>(context, GivePage(j.id)), icon: Ic.userSwitch),
      if (!a.open) Note(a.state == 'yes' ? 'Answered: yes' : 'Answered: no', mood: a.state == 'yes' ? Mood.ok : Mood.risk, text: a.answer)
      else if (mine && !b.me.decides) const Note('Waiting for an answer', mood: Mood.warn, icon: Ic.clock)
      else Fld('A few words for $who', Inp(_say, lines: 2, place: a.kind == 'allow' ? 'Why is it safe to go ahead?' : 'Only needed when you say no', bad: _bad != null, onChanged: (_) => setState(() => _bad = null)), error: _bad),
    ], gap: 20))], bar: !a.open || !b.me.decides ? null : ActionBar(row: true, [Btn(no, () => answer(false)), Expanded(child: Btn.main(yes, () => answer(true)))]));
  }
}
