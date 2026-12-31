import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../chat/talk.dart';
import '../me.dart';
import '../work/bits.dart';
import 'approve.dart';
import 'home.dart';

class TeamPage extends ConsumerWidget {
  const TeamPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, T = b.people.where((p) => p.id != b.me.id && (p.role == 'technician' || p.role == 'facility_manager')).toList()..sort((x, y) => x.name.compareTo(y.name)), on = T.where((p) => p.status == 'available' || p.status == 'busy').toList(), away = T.where((p) => !on.contains(p)).toList(), K = cardsToCheck(b);
    Widget row(Person p) {
      final n = onNow(b, p.id);
      return Line(p.name, sub: personSay(b, p), left: PersonFace(p.id, status: p.status), end: n != null ? const Pill('On a job', mood: Mood.ok) : p.status == 'available' && jobsToday(b, p.id) == 0 ? const Pill('Free', dot: false) : null, onTap: () => open<void>(context, PersonPage(p.id)));
    }

    return Page_('Your team', sub: '${on.length} of ${T.length} working now', refresh: true, body: [
      if (K.isNotEmpty) Section('Certificates to check', Rows([for (final c in K) Line('${c.name} from ${w.first(b.name(c.user))}', left: const Tile(Ic.identificationCard, mood: Mood.warn), onTap: () => open<void>(context, CardPage(c.id)))])),
      if (on.isNotEmpty) Section('Working now', Rows([for (final p in on) row(p)]), n: on.length),
      if (away.isNotEmpty) Section('Away', Rows([for (final p in away) Line(p.name, sub: p.status == 'leave' ? p.until == null ? 'On leave' : 'On leave, back ${w.near(p.until!)}' : 'Not working now', left: PersonFace(p.id, status: p.status), onTap: () => open<void>(context, PersonPage(p.id)))]), n: away.length),
    ]);
  }
}

class PersonPage extends ConsumerWidget {
  const PersonPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, p = b.person(id);
    if (p == null) return const Page_('Person', body: [Empty(Ic.user, 'This person is not here any more')]);
    final L = b.jobs.where((j) => j.who.k == 'user' && j.who.id == id && j.active).toList()..sort(byNeed), on = onNow(b, id), me = id == b.me.id;
    final (word, mood) = statusSay[p.status] ?? statusSay['available']!;
    return Page_(p.name, sub: p.job, refresh: true, right: [if (p.phone.isNotEmpty && !me) IconTap(Ic.phone, 'Call', () => call(context, p.phone))], body: [
      Padding(padding: side.copyWith(top: 8), child: Row(children: [PersonFace(id, size: 72), const SizedBox(width: 16), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Pill(word, mood: mood), const Gap(6), Text(on != null ? 'On “${on.title}” in ${b.building(on.building)?.name ?? 'a building'}' : p.trade.isEmpty ? (b.team(p.team)?.name ?? '') : p.trade, style: context.t3)]))])),
      Section('Open jobs', L.isEmpty ? Box(child: Text('Nothing open. A good moment to give a job.', style: context.t3.on(context.tone.ink2))) : JobRows(L), n: L.length),
      Loaded('/people/$id', (c, r, _) {
        final m = rec(r['month']), certs = recs(r['certs']);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Section('The last 30 days', Kv([('Jobs finished', '${int_(m['jobs'])}'), ('Time on them', w.length(int_(m['seconds']))), if (int_(m['jobs']) > 0) ('Fixed in one visit', '${int_(m['oneVisit'])} of ${int_(m['jobs'])}')])),
          if (certs.isNotEmpty) Section('Certificates', Rows([for (final x in certs) () { final e = w.when(x['expires']), d = e == null ? null : w.daysTo(e); return Line(str(x['name']), sub: x['check'] == 'waiting' ? 'Waits for a check' : e == null ? 'No end date' : '${d! < 0 ? 'Ran out on' : 'Valid to'} ${w.dayLong(e)}', left: Tile(Ic.identificationCard, mood: d != null && d < 0 ? Mood.risk : d != null && d < 60 ? Mood.warn : Mood.plain), arrow: false); }()])),
        ]);
      }, wait: const Padding(padding: EdgeInsets.all(20), child: BoneRows(2)), none: (_, _) => const SizedBox.shrink()),
    ], bar: me ? null : ActionBar(row: true, [Expanded(child: Btn('Message', () => open<void>(context, TalkPage.withPeople([id])), icon: Ic.chatCircleText)), if (b.me.decides) Expanded(child: Btn.main('Give a job', () => open<void>(context, const JobsPage('To approve')), icon: Ic.plus))]));
  }
}
