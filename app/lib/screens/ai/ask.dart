import 'dart:async';

import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../assets/asset.dart';
import '../chat/bits.dart';
import '../chat/talk.dart';
import '../tickets/new.dart';
import '../work/bits.dart';
import '../work/list.dart';
import 'words.dart';

bool aiOn(Book b) => b.server['ai'] == true;

/// The person's words, tidied into a clear note. Null when the AI is not connected or takes too long: then the words stay as they were said.
Future<String?> tidied(WidgetRef ref, String words, Job j) async {
  if (!aiOn(ref.now) || !ref.now.online) return null;
  try {
    final r = await ref.desk.api.post('/tidy', {'words': words, 'job': j.id}).timeout(const Duration(seconds: 25));
    return str(r['text']).isEmpty ? null : str(r['text']);
  } on NoSignal {
    return null;
  } on Refusal {
    return null;
  } on TimeoutException {
    return null;
  }
}

/// A question about the step in front of the person.
Future<void> askStep(BuildContext context, WidgetRef ref, Job j, Step s) => open<void>(context, AskPage(about: 'Job ${j.ref}, ${j.title}. Asset ${j.assetName} (${j.tag}). Step: ${s.t}', hint: s.t, starts: ['How do I do this step?', 'What is normal here?', 'What was found here before?']));

class Turn {
  Turn(this.question);
  final String question;
  final List<String> steps = [];
  String draft = '', answer = '', bad = '';
  List<String> sources = [];
  bool done = false, offline = false, act = false;
}

/// Asking Hoistra: the question, what it looks at, and the answer from the records.
class AskPage extends ConsumerStatefulWidget {
  const AskPage({super.key, this.first = '', this.about = '', this.hint = '', this.starts = const [], this.session = '', this.turns = const []});
  final String first, about, hint, session;
  final List<String> starts;
  final List<Turn> turns;
  @override
  ConsumerState<AskPage> createState() => _AskPageState();
}

class _AskPageState extends ConsumerState<AskPage> {
  late final _session = widget.session.isEmpty ? 'cmms-phone-${Desk.newId()}' : widget.session;
  late final List<Turn> _turns = [...widget.turns];
  StreamSubscription<Rec>? _on;

  @override
  void initState() {
    super.initState();
    if (widget.first.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_ask(widget.first)));
  }

  @override
  void dispose() {
    unawaited(_on?.cancel());
    super.dispose();
  }

  Future<void> _ask(String q) async {
    final t = Turn(q);
    setState(() => _turns.add(t));
    if (wantsChange(q)) return setState(() { t.act = true; t.done = true; });
    if (!aiOn(ref.now)) return setState(() { t.bad = 'Hoistra’s AI is not connected to this server. Your records are all here, so search them, or ask a person.'; t.offline = t.done = true; });
    void end() { if (mounted && !t.done) setState(() { t.done = true; if (t.answer.isEmpty && t.bad.isEmpty) t.bad = 'No answer came. Ask again.'; }); }
    _on = ref.desk.api.lines('/ask', {'message': q, 'session': _session, 'about': widget.about}).listen((r) {
      if (!mounted) return;
      setState(() {
        switch (str(r['type'])) {
          case 'step': if (t.steps.isEmpty || t.steps.last != str(r['text'])) t.steps.add(str(r['text']));
          case 'draft': t.draft = str(r['text']);
          case 'answer': t..answer = str(r['text'])..sources = strs(r['sources'])..done = true;
          case 'gate': t..answer = str(r['text'])..act = true..done = true;
          case 'error': t..bad = str(r['text'])..offline = r['offline'] == true..done = true;
        }
      });
    }, onError: (Object e) {
      if (mounted) setState(() { t.bad = switch (e) { NoSignal n => n.say.startsWith('No signal') ? 'No signal. A question needs a connection.' : n.say, Refusal r => r.say, _ => 'No answer came. Ask again.' }; t.offline = e is NoSignal; t.done = true; });
    }, onDone: end);
  }

  @override
  Widget build(BuildContext context) {
    final busy = _turns.isNotEmpty && !_turns.last.done;
    return Page_('Ask Hoistra', sub: 'Answers from your own records', body: const [], child: _turns.isEmpty
        ? ListView(padding: const EdgeInsets.fromLTRB(20, 24, 20, 20), children: [
            const Align(alignment: Alignment.centerLeft, child: Mark(size: 44)), const Gap(16), Text(widget.hint.isEmpty ? 'What do you want to know?' : 'About this step', style: context.t1), if (widget.hint.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(widget.hint, style: context.body.on(context.tone.ink2))), const Gap(20),
            if (widget.starts.isNotEmpty) Rows([for (final s in widget.starts) Line(s, left: const Tile(Ic.sparkle), onTap: () => _ask(s))]),
          ])
        : ListView(reverse: true, padding: const EdgeInsets.fromLTRB(20, 16, 20, 20), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [for (final t in _turns.reversed) Padding(padding: const EdgeInsets.only(bottom: 20), child: TurnView(t, again: () => _ask(t.question)))]),
      foot: Composer('Ask about your buildings', (s, _, _) => _ask(s), add: false, busy: busy));
  }
}

class TurnView extends ConsumerWidget {
  const TurnView(this.t, {super.key, this.again});
  final Turn t;
  final VoidCallback? again;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.tone, b = ref.b, M = b.people.where((p) => p.decides && p.id != b.me.id).toList(), boss = M.where((p) => p.role == 'facility_manager').firstOrNull ?? M.firstOrNull, hits = t.answer.isEmpty ? const <Widget>[] : _found(b, t.answer);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(alignment: Alignment.centerRight, child: Container(constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8), padding: const EdgeInsets.fromLTRB(16, 11, 16, 11), decoration: BoxDecoration(color: c.inkBtn, borderRadius: BorderRadius.circular(18)), child: Text(t.question, style: context.body.on(c.onInk)))), const Gap(16),
      if (!t.done && t.draft.isEmpty) Semantics(liveRegion: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text('Looking in your records', style: context.t4.heavy), const Gap(8), Shaft([for (final (i, s) in (t.steps.isEmpty ? const ['One moment'] : t.steps.length > 6 ? t.steps.sublist(t.steps.length - 6) : t.steps).indexed) ShaftItem(s, done: i < (t.steps.length > 6 ? 6 : t.steps.length) - 1, now: i == (t.steps.isEmpty ? 0 : (t.steps.length > 6 ? 6 : t.steps.length) - 1))], ground: c.bg)])),
      if (t.draft.isNotEmpty && t.answer.isEmpty && t.bad.isEmpty) Md(t.draft),
      if (t.act) ...[
        Text(t.answer.isEmpty ? 'I do not change records myself. I can open the right page with your words filled in.' : t.answer, style: context.body), const Gap(14),
        Btn.ink('Raise a ticket with these words', () => open<void>(context, NewTicket(words: t.question)), icon: Ic.plus), if (boss != null) ...[const Gap(10), Btn('Write to ${w.first(boss.name)}', () => open<void>(context, TalkPage.withPeople([boss.id])), icon: Ic.chatCircleText)],
      ] else if (t.answer.isNotEmpty) ...[
        Md(t.answer),
        if (hits.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 14), child: Rows(hits)),
        if (t.sources.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('From', style: context.t5), for (final s in t.sources) Padding(padding: const EdgeInsets.only(top: 4), child: Row(children: [Icon(Ic.fileText, size: 16, color: c.muted), const SizedBox(width: 6), Expanded(child: Text(s, style: context.t4))]))])),
      ],
      if (t.bad.isNotEmpty) Note(t.offline ? 'Not connected' : 'No answer', mood: Mood.warn, icon: t.offline ? Ic.cloudSlash : Ic.warningCircle, text: t.bad, extra: Wrap(spacing: 8, runSpacing: 8, children: [if (again != null) Btn('Ask again', again, small: true), Btn('Search myself', () => open<void>(context, const SearchPage()), small: true, icon: Ic.magnifyingGlass)])),
    ]);
  }

  /// Jobs and assets named in the answer, ready to open.
  static List<Widget> _found(Book b, String s) => [
    for (final j in b.jobs) if (j.ref.length > 4 && s.contains(j.ref)) JobRow(j, tag: StatusPill(j.status)),
    for (final a in b.assets) if (a.tag.length > 3 && RegExp('(^|[^A-Za-z0-9])${RegExp.escape(a.tag)}([^A-Za-z0-9]|\$)').hasMatch(s)) AssetRow(a),
  ].take(4).toList();
}

final _change = RegExp(r'^(please |can you |could you )?(raise|create|make|add|open|book|schedule|assign|give|approve|reject|close|cancel|delete|order|change|move|update)\s+(a |an |the |this |that |it |my |me |new |wo-|job|ticket|work order)', caseSensitive: false);

/// Words that ask for something to be done, not for an answer.
bool wantsChange(String q) => _change.hasMatch(q.trim()) && !RegExp(r'\b(summary|list|table|report|chart|overview)\b', caseSensitive: false).hasMatch(q);
