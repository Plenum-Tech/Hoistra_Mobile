import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../work/bits.dart';
import '../work/job.dart';
import '../work/link.dart';
import '../work/steps.dart';

const _near = {
  'Cooling': ['cooling', 'hvac'], 'Plumbing': ['plumbing', 'water'], 'Electrical': ['electrical', 'lighting', 'access'], 'Heating': ['heating', 'gas', 'hvac'], 'Gas': ['gas', 'heating'], 'Fire': ['fire safety'], 'Lifts': ['lifts'],
};

bool fits(Person p, Job j) {
  final c = j.category.toLowerCase(), t = p.trade.toLowerCase();
  if (t.isEmpty || c.isEmpty) return false;
  return c.contains(t) || t.contains(c) || _near.entries.any((e) => t.contains(e.key.toLowerCase()) && e.value.contains(c));
}

int jobsToday(Book b, String id) => b.jobs.where((j) => j.who.k == 'user' && j.who.id == id && (j.status == 'progress' || j.status == 'approved' && j.due != null && w.daysTo(j.due!) <= 0)).length;

/// Where a person is now, from the job whose timer runs.
Job? onNow(Book b, String id) => b.jobs.where((j) => j.running && str(j.timer['by']) == id).firstOrNull;

String personSay(Book b, Person p) {
  final n = jobsToday(b, p.id), on = onNow(b, p.id), st = switch (p.status) { 'leave' => 'on leave', 'off' => 'not working now', 'busy' => 'busy now', _ => '' };
  return [if (p.trade.isNotEmpty) p.trade, if (st.isNotEmpty) st else if (on != null) 'at ${b.building(on.building)?.name ?? 'a job'} now', n == 0 ? 'no jobs today' : '${w.many(n, 'job')} today'].join(', ');
}

/// Who suits this job, best first, from facts: the trade, who is in, who is in that building, how full the day is.
List<Person> ranked(Book b, Job j) {
  double score(Person p) => (fits(p, j) ? 4 : 0) + switch (p.status) { 'available' => 2, 'busy' => .5, _ => -6 } + (onNow(b, p.id)?.building == j.building ? 1 : 0) - jobsToday(b, p.id) * .4;
  final L = b.people.where((p) => p.role == 'technician' || p.role == 'facility_manager' && p.trade.isNotEmpty).toList();
  final S = {for (final p in L) p.id: score(p)};
  return L..sort((x, y) => S[y.id]!.compareTo(S[x.id]!));
}

String whyHim(Book b, Job j, Person p) {
  final on = onNow(b, p.id), n = jobsToday(b, p.id);
  return [
    if (fits(p, j)) '${w.first(p.name)} works on ${w.low(p.trade)}',
    if (on != null && on.building == j.building) 'is in ${b.building(j.building)?.name ?? 'the building'} now',
    n == 0 ? 'has no jobs today' : 'has ${w.many(n, 'job')} today',
  ].join(', ').replaceFirstMapped(RegExp(', (?!.*, )'), (_) => ' and ') + (j.category.isEmpty || ranked(b, j).any((x) => fits(x, j)) ? '' : '. Nobody on your list works on ${w.low(j.category)}');
}

/// Approving a ticket or a job: who does it, and by when.
class ApprovePage extends ConsumerStatefulWidget {
  const ApprovePage(this.id, {super.key, this.give = false});
  final String id;

  /// The job is approved already and goes to somebody else.
  final bool give;
  @override
  ConsumerState<ApprovePage> createState() => _ApprovePageState();
}

/// The same page, for a job that somebody has already.
class GivePage extends StatelessWidget {
  const GivePage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => ApprovePage(id, give: true);
}

class _ApprovePageState extends ConsumerState<ApprovePage> {
  int? _kind; // 0 person, 1 team, 2 vendor
  String _who = '', _name = '';
  bool _blocked = false;
  int _due = -1;
  DateTime? _on;
  String? _pr;
  List<Rec>? _steps;
  final _why = TextEditingController(), _note = TextEditingController();
  String? _bad, _badWhy;
  Job? _was;

  @override
  Widget build(BuildContext context) {
    final b = ref.b, t = context.tone, here = isHere(context);
    if (here) _was = b.job(widget.id);
    final j = _was; // on its way out the page keeps what it showed
    if (j == null) return const Page_('Approve', body: [Empty(Ic.clipboardText, 'This job is not here any more')]);
    if (!widget.give && here && j.status != 'await') return Page_('Approve', body: [Empty(Ic.checkCircle, 'This was decided already', text: 'It is ${w.low(statusWords[j.status] ?? j.status)} now.', action: Btn('Open the job', () => swap<void>(context, JobPage(j.id)), small: true))]);
    final P = [for (final p in ranked(b, j)) if (!widget.give || !(j.who.k == 'user' && j.who.id == p.id)) p], top = P.where((p) => p.status == 'available' || p.status == 'busy').firstOrNull;
    // A planned job comes with the person, team or vendor its plan names. That is the choice to begin with.
    final named = !widget.give && (j.who.k == 'user' || j.who.k == 'team') && j.who.id.isNotEmpty;
    final vendor0 = j.who.k == 'vendor' ? j.who.id : j.vendor, kind = _kind ?? (named ? (j.who.k == 'team' ? 1 : 0) : !widget.give && vendor0.isNotEmpty ? 2 : 0);
    if (_who.isEmpty && _kind == null) {
      if (named) { _who = j.who.id; _name = b.nameOf(j.who); } else if (kind == 2) { _who = vendor0; _name = j.vendorName.isEmpty ? j.who.name : j.vendorName; } else if (top != null) { _who = top.id; _name = top.name; }
    }
    final pr = _pr ?? j.priority, late = j.due != null && w.daysTo(j.due!) < 0;
    final days = <(String, DateTime)>[('Today', w.today), ('Tomorrow', w.tomorrow), if (j.due != null && w.daysTo(j.due!) > 1) (w.dayShort(j.due!), j.due!) else ('This week', w.today.add(Duration(days: (5 - w.today.weekday).clamp(2, 5))))];
    final dueAt = _due < 0 ? (widget.give && !late && j.due != null ? j.due! : j.due != null && !late ? j.due! : w.today.add(Duration(days: switch (pr) { 'Critical' => 0, 'High' => 1, _ => 3 }))) : _due < days.length ? days[_due].$2 : _on!;
    void pick(String id, String name, {bool blocked = false}) => setState(() { _kind = kind; _who = id; _name = name; _blocked = blocked; _bad = null; });

    return Page_(widget.give ? 'Give it to someone else' : 'Approve and give', close: true, not: j.id, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Rows([JobRow(j, tag: Pill(widget.give ? 'With ${b.nameOf(j.who)}' : j.dueSay, dot: false, mood: late ? Mood.risk : Mood.plain))]),
      Seg(const ['Technician', 'Team', 'Vendor'], kind, (i) => setState(() {
        _kind = i; _blocked = false; _bad = null;
        final team = b.teams.firstOrNull;
        final (who, name) = i == 0 ? (top?.id ?? '', top?.name ?? '') : i == 1 ? (team?.id ?? '', team?.name ?? '') : (vendor0, j.vendorName);
        _who = who; _name = name;
      })),
      if (named && kind == (j.who.k == 'team' ? 1 : 0)) Note(j.by.k == 'plan' ? 'The plan names ${b.nameOf(j.who)}' : '${b.nameOf(j.who)} is named on it already', icon: Ic.repeat, text: 'Approve it as it is, or choose someone else.')
      else if (kind == 0 && top != null) Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: t.accentSoft, borderRadius: BorderRadius.circular(16)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Mark(size: 22, color: t.accentText), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Suggested: ${top.name}', style: context.b), const Gap(2), Text('${w.cap(whyHim(b, j, top))}.', style: context.t3)]))])),
      if (kind == 0) Rows([for (final p in P) Opt(p.name, _who == p.id, () => pick(p.id, p.name), sub: personSay(b, p), left: PersonFace(p.id, size: 40, status: p.status))])
      else if (kind == 1) b.teams.isEmpty ? const Note('There is no team yet', text: 'Teams are made on the web, under People.') : Stack_([Rows([for (final x in b.teams) Opt(x.name, _who == x.id, () => pick(x.id, x.name), sub: x.people.map((p) => w.first(b.name(p))).join(', '), left: const Tile(Ic.usersThree))]), Text('The first person to tap “Take this job” has it. The others see who took it.', style: context.t4)], gap: 10)
      else Loaded('/vendors', (c, r, _) => _vendors(c, b, j, recs(r['vendors']), pick), wait: const BoneRows(3)),
      if (_bad != null) Text(_bad!, style: context.t4.mid.on(t.risk)),
      if (kind == 2 && _blocked) Fld('$_name is blocked. Why is it needed anyway?', Inp(_why, lines: 2, place: 'For example: only they can open this machine', bad: _badWhy != null, onChanged: (_) => setState(() => _badWhy = null)), error: _badWhy, hint: 'Your name and this reason stay on the job.'),
      Fld('By when?', Picks([for (final (i, d) in days.indexed) Pick(d.$1, _due == i || _due < 0 && w.dayOf(d.$2) == w.dayOf(dueAt), () => setState(() => _due = i)), Pick(_due == days.length ? w.dayShort(_on!) : 'Pick a date', _due == days.length, () async { final d = await pickDay(context, at: dueAt); if (d != null && mounted) setState(() { _on = d; _due = days.length; }); })]), hint: 'By the end of ${w.dayFull(dueAt)}.'),
      if (!widget.give) Fld('How urgent?', Picks([for (final x in rank.keys) Pick(x, pr == x, () => setState(() => _pr = x))])),
      if (!widget.give && j.steps.isEmpty) Rows([Line(_steps == null ? 'Add steps' : w.many(_steps!.length, 'step'), sub: _steps == null ? 'From a saved list. Else Hoistra adds its own for this kind of asset.' : 'From a saved list', left: const Tile(Ic.listChecks), onTap: () async { final x = await open<List<Rec>>(context, const PickSteps()); if (x != null && mounted) setState(() => _steps = x); })]),
      Fld(widget.give ? 'Why? They can read it' : 'A note for them', Inp(_note, lines: 2, place: widget.give ? 'For example: Maya is at Harrow Mill today' : 'Only if it helps')),
    ], gap: 20))], bar: ActionBar([Btn.main(widget.give ? 'Give it to ${_name.isEmpty ? 'them' : kind == 0 ? w.first(_name) : _name}' : 'Approve', () => _save(j, kind, dueAt, pr))]));
  }

  Widget _vendors(BuildContext c, Book b, Job j, List<Rec> L, void Function(String, String, {bool blocked}) pick) {
    final cat = j.category.toLowerCase();
    int n(Rec v) => (v['id'] == j.vendor ? -8 : 0) + (str(v['blocked']).isNotEmpty ? 4 : 0) + (strs(v['buildings']).contains(j.building) ? -2 : 0) + (cat.isNotEmpty && (str(v['trade']).toLowerCase().contains(cat) || cat.contains(str(v['trade']).toLowerCase())) ? -3 : 0);
    final S = [...L]..sort((x, y) => n(x).compareTo(n(y)));
    if (S.isEmpty) return const Note('There is no vendor on record yet');
    return Stack_([
      Rows([for (final v in S.take(12)) Opt(str(v['name']), _who == v['id'], () => pick(str(v['id']), str(v['name']), blocked: str(v['blocked']).isNotEmpty), sub: [if (str(v['blocked']).isNotEmpty) 'Blocked' else if (v['id'] == j.vendor) 'Looks after this asset', str(v['trade']), if (v['score'] != null) 'score ${w.num_(v['score'])}'].where((x) => x.isNotEmpty).join(', '), left: Tile(str(v['blocked']).isNotEmpty ? Ic.prohibit : Ic.storefront, mood: str(v['blocked']).isNotEmpty ? Mood.risk : Mood.plain))]),
      Text('A vendor does not have this app. You send them a link to the job next.', style: c.t4),
    ], gap: 10);
  }

  Future<void> _save(Job j, int kind, DateTime due, String pr) async {
    setState(() { _bad = _who.isEmpty ? 'Choose who does it.' : null; _badWhy = kind == 2 && _blocked && _why.text.trim().isEmpty ? 'Say why.' : null; });
    if (_bad != null || _badWhy != null) return;
    final to = {'k': const ['user', 'team', 'vendor'][kind], 'id': _who}, id = Desk.newId(), d = ref.desk, first = kind == 0 ? w.first(_name) : _name;
    final Rec r;
    try {
      if (widget.give) {
        r = await d.decide('job.give', {'id': j.id, 'to': to, 'note': _note.text.trim(), 'why': _why.text.trim(), 'due': w.iso(due)}, id: id);
      } else {
        r = await d.decide('job.approve', {'id': j.id, 'who': to, 'why': _why.text.trim(), 'note': _note.text.trim(), 'priority': pr, 'due': w.iso(due), if (_steps != null) 'steps': _steps}, id: id);
      }
    } on Refusal catch (e) {
      if (e.body['code'] == 'blocked') return setState(() { _blocked = true; _badWhy = e.say; });
      rethrow;
    }
    if (!mounted) return;
    final c = Navigator.of(context, rootNavigator: true).context, to_ = str(r['id']).isEmpty ? j.id : str(r['id']); // a ticket becomes a job with a number of its own
    leave(context);
    Job? now;
    for (var i = 0; kind == 2 && i < 4 && now == null; i++) {
      await d.sync();
      final x = d.book.value.job(to_);
      if (x != null && x.out) now = x;
    }
    if (now != null && c.mounted && await linkSheet(c, now, title: widget.give ? 'Now send it to $first' : 'Approved. Now send it to $first')) return;
    if (c.mounted) undoable(c, d, id, widget.give ? '$first has it now' : 'Approved. $first has it now');
  }
}

/// A line that says what was decided, with a few seconds to take it back.
void undoable(BuildContext context, Desk d, String id, String say) {
  final c = Navigator.of(context, rootNavigator: true).context;
  toast(c, say, stay: const Duration(seconds: 8), action: 'Undo', onAction: () async {
    try {
      await d.decide('job.undo', {'request': id});
      if (c.mounted) toast(c, 'Undone. It waits for you again.');
    } on Refusal catch (e) {
      if (c.mounted) toast(c, e.say, mood: Mood.warn);
    } on NoSignal catch (e) {
      if (c.mounted) toast(c, e.say, mood: Mood.warn);
    }
  });
}

/// No, with the words the person who raised it will read.
Future<void> rejectSheet(BuildContext context, WidgetRef ref, Job j) async {
  const L = {'Already on another job': 'We are already on this one, under another number.', 'Not ours to fix': 'This belongs to the building owner. I have told them.', 'Part of a bigger project': 'This is part of a bigger project, so we will not repair it now.', 'It works again': 'It works again. Raise it again if it comes back.'};
  final say = TextEditingController(), id = Desk.newId();
  String? bad;
  final ok = await sheet<bool>(context, 'Why not?', (c) => StatefulBuilder(builder: (c, set) => Stack_([
    Picks([for (final e in L.entries) Pick(e.key, say.text == e.value, () => set(() { say.text = e.value; bad = null; }))]),
    Fld('What should they hear?', Inp(say, lines: 3, place: 'A short reason, in plain words', bad: bad != null, onChanged: (_) => set(() => bad = null)), error: bad),
    Btn.main('Reject and tell them', () async {
      if (say.text.trim().isEmpty) return set(() => bad = 'Write what they should hear.');
      await ref.desk.decide('job.reject', {'id': j.id, 'why': say.text.trim()}, id: id);
      if (c.mounted) leave(c, true);
    }),
  ])), sub: j.by.k == 'tenant' ? 'They read this on the page they sent it from.' : 'They get this message, and can raise it again.');
  if (ok == true && context.mounted) undoable(context, ref.desk, id, 'Rejected. They have your reason');
}

/// A question to the person who raised it. The ticket stays with the manager.
Future<void> askSheet(BuildContext context, WidgetRef ref, Job j) async {
  final b = ref.now, who = j.by.k == 'user' ? w.first(b.name(j.by.id, you: false)) : '', say = TextEditingController();
  if (j.by.k != 'user' || j.by.id == b.me.id) return toast(context, 'Nobody in Hoistra raised this one. Write on the job instead.', mood: Mood.warn);
  final ok = await sheet<bool>(context, 'Ask $who', (c) => Stack_([
    Picks([for (final q in const ['Can you send a photo?', 'When did it start?', 'Is it safe to leave it?', 'Where exactly is it?']) Pick(q, false, () => say.text = q)]),
    Inp(say, lines: 2, place: 'Write your question', auto: true),
    Btn.main('Send', () async { if (say.text.trim().isEmpty) return toast(c, 'Write a question first.', mood: Mood.warn); await ref.desk.decide('job.question', {'id': j.id, 'text': say.text.trim(), 'to': j.by.id}); if (c.mounted) leave(c, true); }, icon: Ic.paperPlaneTilt),
  ]), sub: 'The ticket stays with you while you wait.');
  if (ok == true && context.mounted) toast(context, '$who is asked. You hear the answer here.');
}
