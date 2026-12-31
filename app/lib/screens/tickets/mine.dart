import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../work/bits.dart';
import '../work/job.dart';
import '../work/list.dart';
import 'new.dart';

/// Where a ticket is, in the words of the person who waits for it.
String rideSay(Book b, Job j) {
  final who = j.who.k == 'user' ? w.first(b.nameOf(j.who)) : j.who.k == 'vendor' ? b.nameOf(j.who) : 'Somebody';
  return switch (j.status) {
    'await' => 'Waiting for ${boss(b)}${j.raised == null ? '' : ', since ${w.near(j.raised!)} at ${w.hm(j.raised!)}'}',
    'approved' => '$who comes ${j.due == null ? 'soon' : w.daysTo(j.due!) < 0 ? 'soon, it is late' : w.daysTo(j.due!) == 0 ? 'today' : 'by ${w.near(j.due!)}'}',
    'progress' => '$who is on it now', 'hold' => 'Visited, not fixed yet', 'check' => 'Fixed. ${w.cap(boss(b))} checks it',
    'done' => 'Done${j.done == null ? '' : ' ${w.near(j.done!)}'}${j.who.k == 'user' ? ' by $who' : ''}', _ => 'Not going ahead. See why',
  };
}

/// For the front desk: what they reported, and what happened to it.
class MyTickets extends ConsumerWidget {
  const MyTickets(this.top, {super.key});
  final Widget top;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, me = b.me.id, L = b.jobs.where((j) => j.by.k == 'user' && j.by.id == me || strs(j.m['also']).contains(me)).toList()..sort((x, y) => (y.raised ?? DateTime(2000)).compareTo(x.raised ?? DateTime(2000)));
    bool asks(Job j) => j.question?['to'] == me && j.question?['state'] == 'waiting';
    final Q = L.where(asks).toList(), O = L.where((j) => !j.over && !asks(j)).toList(), D = L.where((j) => j.over && !asks(j)).toList();
    return Root('Maintenance', over: w.dayFull(w.today), top: top, right: [IconTap(Ic.magnifyingGlass, 'Search', () => open<void>(context, const SearchPage()))], fab: Fab('Raise', Ic.plus, () => open<void>(context, const NewTicket()), say: 'Raise a ticket'), body: [
      if (L.isEmpty) Empty(Ic.clipboardText, 'No tickets yet', text: 'Something broken, leaking or too warm? Take a photo and say what is wrong.', action: Btn.main('Raise a ticket', () => open<void>(context, const NewTicket()), icon: Ic.plus, small: true)),
      if (Q.isNotEmpty) Section('Waiting for your answer', Rows([for (final j in Q) Line(str(j.question!['text']), sub: '${b.name(str(j.question!['by']))}, about “${j.title}”', left: PersonFace(str(j.question!['by'])), onTap: () => open<void>(context, JobPage(j.id)))]), n: Q.length),
      if (O.isNotEmpty) Section('Open', JobRows(O, sub: (j) => rideSay(b, j), tag: (j) => StatusPill(j.status)), n: O.length),
      if (D.isNotEmpty) Section('Done', Rows([for (final j in D) Line(j.title, sub: rideSay(b, j), left: Tile(j.status == 'done' ? Ic.check : Ic.x, mood: j.status == 'done' ? Mood.ok : Mood.plain), onTap: () => open<void>(context, JobPage(j.id)))])),
      Padding(padding: side.copyWith(top: 24), child: Rows([Line('Other open jobs', sub: 'Look here before you raise the same thing', left: const Tile(Ic.clipboardText), onTap: () => open<void>(context, const OtherJobs()))])),
    ]);
  }
}
