import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../me.dart';
import '../tickets/new.dart';
import '../work/bits.dart';
import '../work/job.dart';
import '../work/list.dart';
import 'approve.dart';
import 'ask.dart';
import 'team.dart';

List<Job> _of(Book b, String s) => b.jobs.where((j) => j.status == s).toList()..sort((x, y) { final a = (rank[x.priority] ?? 3).compareTo(rank[y.priority] ?? 3); return a != 0 ? a : (x.raised ?? DateTime(2000)).compareTo(y.raised ?? DateTime(2000)); });
List<Job> toApprove(Book b) => _of(b, 'await');
List<Job> toCheck(Book b) => _of(b, 'check')..sort((x, y) => (x.review?['waits'] == 'certificate' ? 1 : 0).compareTo(y.review?['waits'] == 'certificate' ? 1 : 0));
List<Job> lateOnes(Book b) => b.jobs.where((j) => j.active && j.late && j.status != 'hold').toList()..sort((x, y) => x.due!.compareTo(y.due!));
List<Ask> questions(Book b) => b.asks.where((a) => a.open && a.by != b.me.id).toList()..sort((x, y) { final a = (x.kind == 'allow' ? 0 : 1).compareTo(y.kind == 'allow' ? 0 : 1); return a != 0 ? a : (x.at ?? DateTime(2000)).compareTo(y.at ?? DateTime(2000)); });
List<Card> cardsToCheck(Book b) => b.cards.where((c) => c.user != b.me.id && c.check == 'waiting').toList();

/// Everything that waits for this manager: the number on the first tab.
List<Object?> needsYou(Book b) => [...questions(b), ...toApprove(b), ...toCheck(b).where((j) => j.review?['waits'] != 'certificate'), ...cardsToCheck(b)];

String finishedBy(Book b, Job j) {
  final at = w.when(j.finish?['at']);
  return '${b.nameOf(j.who)} finished it${at == null ? '' : ' ${w.near(at)} at ${w.hm(at)}'}';
}

class NeedsYou extends ConsumerWidget {
  const NeedsYou(this.top, {super.key});
  final Widget top;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, t = context.tone, Q = questions(b), A = toApprove(b), C = toCheck(b), L = lateOnes(b), H = _of(b, 'hold'), K = cardsToCheck(b), urgent = Q.where((q) => q.kind == 'allow').isNotEmpty;
    final top = urgent || A.isEmpty ? null : A.first, rest = A.where((j) => j != top).toList();
    final hand = b.of('handovers').values.where((h) => h['to'] == b.me.id && str(h['seen']).isEmpty).toList();
    Widget cell(int n, String l, Color c, VoidCallback go) => Expanded(child: Tap(onTap: go, label: '$n, $l', child: Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Column(children: [Text('$n', style: context.t1.nums.on(n == 0 ? t.muted : c)), const Gap(2), Text(l, textAlign: TextAlign.center, style: context.t5)]))));
    void go(Widget x) => open<void>(context, x);
    return Root('Maintenance', over: w.dayFull(w.today), top: this.top, right: [IconTap(Ic.magnifyingGlass, 'Search', () => go(const SearchPage()))], fab: Fab('Raise', Ic.plus, () => go(const NewTicket()), say: 'Raise a ticket'), body: [
      Padding(padding: side, child: Box(pad: EdgeInsets.zero, child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        cell(A.length, 'To approve', t.risk, () => go(const JobsPage('To approve'))), VerticalDivider(width: 1, color: t.divider), cell(C.length, 'To check', t.warn, () => go(const JobsPage('To check'))), VerticalDivider(width: 1, color: t.divider),
        cell(L.length, 'Late', t.risk, () => go(const JobsPage('Late'))), VerticalDivider(width: 1, color: t.divider), cell(H.length, 'On hold', t.hold, () => go(const JobsPage('On hold'))),
      ])))),
      for (final h in hand) Padding(padding: side.copyWith(top: 12), child: Note('${w.first(b.name(str(h['from'])))} handed over to you', mood: Mood.accent, icon: Ic.arrowsLeftRight, text: str(h['note']), extra: Btn('Read it', () => go(HandoverPage(h)), small: true))),
      if (Q.isNotEmpty) Section(urgent ? 'Somebody cannot start' : 'Questions for you', Rows([for (final q in Q) AskRow(q)]), n: Q.length),
      if (top != null) Section('Do this first', _Top(top)),
      if (C.isNotEmpty) Section('Finished, check it', JobRows(C, sub: (j) => finishedBy(b, j), tag: (j) => j.review?['waits'] == 'certificate' ? const Pill('Certificate to follow', mood: Mood.hold) : null), n: C.length),
      if (K.isNotEmpty) Section('Certificates to check', Rows([for (final c in K) Line('${c.name} from ${w.first(b.name(c.user))}', sub: c.expires == null ? c.no : 'Valid to ${w.dayLong(c.expires!)}', left: PersonFace(c.user), onTap: () => go(CardPage(c.id)))]), n: K.length),
      if (rest.isNotEmpty) Section('To approve', JobRows(rest, tag: (j) => j.raised == null ? null : Pill('Raised ${w.agoSay(j.raised!)}', dot: false)), n: rest.length),
      if (Q.isEmpty && A.isEmpty && C.isEmpty && K.isEmpty) const Padding(padding: EdgeInsets.fromLTRB(20, 16, 20, 0), child: Note('Nothing waits for you', mood: Mood.ok, text: 'New tickets show here the moment they arrive.')),
      if (L.isNotEmpty) Section('Late', JobRows(L.take(4).toList(), sub: (j) => j.who.k.isEmpty ? 'Nobody has it' : '${b.nameOf(j.who)} has it'), n: L.length, link: L.length > 4 ? 'All' : null, onLink: () => go(const JobsPage('Late'))),
      if (H.isNotEmpty) Section('On hold', JobRows(H.take(4).toList()), n: H.length, link: H.length > 4 ? 'All' : null, onLink: () => go(const JobsPage('On hold'))),
      Padding(padding: side.copyWith(top: 24), child: Rows([
        Line('All open jobs', left: const Tile(Ic.clipboardText), end: Text('${b.me.openJobs > 0 ? b.me.openJobs : b.jobs.where((j) => !j.over).length}', style: context.b.nums), onTap: () => go(const JobsPage('All'))),
        Line('Your team', sub: () { final T = b.people.where((p) => p.role == 'technician').toList(), on = T.where((p) => p.status == 'available' || p.status == 'busy').length; return '$on of ${T.length} working now'; }(), left: const Tile(Ic.usersThree), onTap: () => go(const TeamPage())),
      ])),
    ]);
  }
}

/// The most urgent ticket, large, with its three answers.
class _Top extends ConsumerWidget {
  const _Top(this.j);
  final Job j;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, t = context.tone, photo = j.files.where((f) => f.image).firstOrNull;
    void see() => open<void>(context, JobPage(j.id));
    return Box(pad: EdgeInsets.zero, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Tap(onTap: see, label: j.title, child: Container(height: 160, color: t.sunk, child: Stack(fit: StackFit.expand, children: [
        if (photo != null) FileImage_(photo.id, photo.name) else Padding(padding: const EdgeInsets.fromLTRB(40, 20, 40, 12), child: Drawing(thumbOf(j))),
        Positioned(top: 12, left: 12, child: Row(children: [Pri(j.priority), const SizedBox(width: 6), Sort(j.kind)])),
      ]))),
      Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Tap(onTap: see, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(j.title, style: context.t2), const Gap(4), Text(placeOf(b, j), style: context.t3.on(t.ink2)), if (j.say.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(j.say, maxLines: 3, overflow: TextOverflow.ellipsis, style: context.t4)), if (j.raised != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Raised ${w.agoSay(j.raised!)}${j.by.k == 'user' ? ' by ${b.name(j.by.id)}' : ''}', style: context.t5))])),
        const Gap(14),
        Row(children: [if (j.by.k == 'user' && j.by.id != b.me.id) ...[Btn('Ask', () => askSheet(context, ref, j)), const SizedBox(width: 10)], Expanded(child: Btn.main('Approve', () => open<void>(context, ApprovePage(j.id))))]),
      ])),
    ]));
  }
}

/// One list of the manager's jobs, with a switch to the others.
class JobsPage extends ConsumerStatefulWidget {
  const JobsPage(this.at, {super.key});
  final String at;
  @override
  ConsumerState<JobsPage> createState() => _JobsPageState();
}

class _JobsPageState extends ConsumerState<JobsPage> {
  late String _at = widget.at;
  String _in = '', _sort = '';
  @override
  Widget build(BuildContext context) {
    final b = ref.b, all = b.jobs.where((j) => !j.over).toList()..sort(byNeed);
    final m = <String, List<Job>>{'All': all, 'To approve': toApprove(b), 'To check': toCheck(b), 'Late': lateOnes(b), 'On hold': _of(b, 'hold')};
    final L = [for (final j in m[_at]!) if ((_in.isEmpty || j.building == _in) && (_sort.isEmpty || j.kind == _sort)) j];
    const none = {'All': ('No open jobs', 'New ones show here the moment they arrive.'), 'To approve': ('No ticket waits for you', 'New ones show here the moment they arrive.'), 'To check': ('Nothing to check', 'Critical jobs and new certificates come here when the work is finished.'), 'Late': ('Nothing is late', 'Every job is inside its date.'), 'On hold': ('Nothing is on hold', 'Jobs that wait for a part or a visit show here.')};
    return Page_(_at == 'All' ? 'All open jobs' : _at, sub: switch (_at) { 'To approve' => 'Most urgent first', 'To check' => 'Critical jobs and new certificates', 'Late' => 'Oldest first', 'On hold' => 'What each one waits for', _ => null }, refresh: true, right: [IconTap(Ic.magnifyingGlass, 'Search', () => open<void>(context, const SearchPage()))], body: [
      Picks([for (final k in m.keys) Pick('$k, ${m[k]!.length}', _at == k, () => setState(() => _at = k))], run: true),
      ?notAll(b),
      Padding(padding: const EdgeInsets.only(top: 8), child: Picks([for (final k in const ['PPM', 'Adhoc']) Pick(k, _sort == k, () => setState(() => _sort = _sort == k ? '' : k)), if (b.buildings.length > 1) ...[Pick('All buildings', _in.isEmpty, () => setState(() => _in = '')), for (final x in b.buildings) Pick(x.name, _in == x.id, () => setState(() => _in = x.id))]], run: true)),
      if (L.isEmpty && m[_at]!.isNotEmpty) const Empty(Ic.funnelSimple, 'No job matches', text: 'Choose another type or building to see the rest.')
      else if (L.isEmpty) Empty(Ic.checkCircle, none[_at]!.$1, text: none[_at]!.$2)
      else if (_at == 'To approve') Padding(padding: side.copyWith(top: 16), child: Long(L, key: const ValueKey('To approve'), (L) => Stack_([for (final j in L) _card(j, tag: j.raised == null ? null : Pill('Raised ${w.agoSay(j.raised!)}', dot: false), [Btn('Reject', () => rejectSheet(context, ref, j), small: true), if (j.by.k == 'user' && j.by.id != b.me.id) Btn('Ask', () => askSheet(context, ref, j), small: true), Expanded(child: Btn.main('Approve', () => open<void>(context, ApprovePage(j.id)), small: true))])], gap: 12)))
      else if (_at == 'Late') Padding(padding: side.copyWith(top: 16), child: Long(L, key: const ValueKey('Late'), (L) => Stack_([for (final j in L) _card(j, sub: j.who.k.isEmpty ? 'Nobody has it' : '${b.nameOf(j.who)} has it', [Btn('New date', () => newDate(context, ref, j), small: true), Expanded(child: Btn('Give it to someone else', () => open<void>(context, GivePage(j.id)), small: true))])], gap: 12)))
      else Padding(padding: side.copyWith(top: 16), child: JobRows(L, sub: (j) => _at == 'To check' ? finishedBy(b, j) : _at == 'All' ? '${b.building(j.building)?.name ?? ''}, ${j.who.k.isEmpty ? 'nobody yet' : b.nameOf(j.who)}' : null, tag: _at == 'All' ? (j) => j.late ? Pill(j.dueSay, mood: Mood.risk, dot: false) : StatusPill(j.status) : null)),
    ]);
  }

  Widget _card(Job j, List<Widget> buttons, {Widget? tag, String? sub}) => Box(pad: EdgeInsets.zero, child: Column(children: [JobRow(j, tag: tag, sub: sub), Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: Row(children: [for (final (i, x) in buttons.indexed) ...[if (i > 0) const SizedBox(width: 8), x]]))]));
}
