import 'dart:async';

import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../links.dart';
import '../me.dart';
import '../work/bits.dart';
import 'talk.dart';

class ChatHome extends ConsumerStatefulWidget {
  const ChatHome({super.key});
  @override
  ConsumerState<ChatHome> createState() => _ChatHomeState();
}

class _ChatHomeState extends ConsumerState<ChatHome> {
  int _at = 0;
  static String last(Book b, List<Msg> L) => L.isEmpty ? '' : '${L.last.by == b.me.id ? 'You: ' : ''}${L.last.text.isNotEmpty ? L.last.text : L.last.files.isNotEmpty ? 'A photo' : 'A job or an asset'}';

  @override
  Widget build(BuildContext context) {
    final b = ref.b, me = b.me, jobs = b.jobs.where((j) => j.messages.isNotEmpty || j.fresh > 0).toList(), talks = b.talks.where((t) => t.messages.isNotEmpty).toList(), A = b.alerts;
    DateTime of(List<Msg> L) => L.isEmpty ? DateTime(2000) : L.last.at;
    jobs.sort((x, y) => of(y.messages).compareTo(of(x.messages)));
    talks.sort((x, y) => of(y.messages).compareTo(of(x.messages)));
    final nj = jobs.fold(0, (n, j) => n + j.fresh), np = talks.fold(0, (n, t) => n + t.fresh), na = A.where((a) => !a.read && a.kind != 'message').length;
    Widget end(DateTime at, int n) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [Text(w.stamp(at), style: context.t5), if (n > 0) ...[const Gap(4), Badge_(n)]]);
    Widget job(Job j) => Line(j.title, sub: last(b, j.messages), one: true, left: Thumb(thumbOf(j), size: 44, hot: j.fresh > 0), end: end(of(j.messages), j.fresh), arrow: false, onTap: () => open<void>(context, TalkPage.job(j.id)));
    return Root('Messages', over: nj + np > 0 ? w.many(nj + np, 'new message') : na > 0 ? w.many(na, 'new update') : 'Nothing new', right: [IconTap(Ic.notePencil, 'Write a message', () => open<void>(context, const NewTalk()))], top: Padding(padding: side.copyWith(bottom: 4), child: Seg(const ['Jobs', 'People', 'Updates'], _at, (i) => setState(() => _at = i), badges: {0: nj, 1: np, 2: na})), body: switch (_at) {
      0 => [
        if (jobs.isEmpty) Empty(Ic.chatCircleText, 'No messages on jobs yet', text: 'What is written on a job shows here.'),
        if (jobs.any((j) => j.fresh > 0)) Section('New', Rows([for (final j in jobs.where((j) => j.fresh > 0)) job(j)])),
        if (jobs.any((j) => j.fresh == 0)) Section(nj > 0 ? 'Earlier' : me.desk ? 'Your tickets' : 'Jobs', Rows([for (final j in jobs.where((j) => j.fresh == 0).take(30)) job(j)])),
      ],
      1 => [
        if (talks.isNotEmpty) Section('Conversations', Rows([for (final t in talks) () { final one = t.people.length == 1 ? t.people.first : ''; return Line(t.name.isNotEmpty ? t.name : [for (final p in t.people) one.isEmpty ? w.first(b.name(p)) : b.name(p)].join(', '), sub: last(b, t.messages), one: true, left: one.isEmpty ? const Tile(Ic.usersThree) : PersonFace(one), end: end(of(t.messages), t.fresh), arrow: false, onTap: () => open<void>(context, TalkPage(t.id))); }()])),
        if (b.teams.isNotEmpty) Section('Teams', Rows([for (final t in b.teams) Line(t.name, sub: w.many(t.people.length, 'person', 'people'), left: const Tile(Ic.usersThree), onTap: () => open<void>(context, toTeam(b, t)))])),
        Section('People', Rows([for (final p in people(b)) Line(p.name, sub: p.job, left: PersonFace(p.id), onTap: () => open<void>(context, TalkPage.withPeople([p.id])))])),
      ],
      _ => updates(context, ref, A.where((a) => a.kind != 'message').toList()),
    });
  }
}

List<Person> people(Book b) => b.people.where((p) => p.id != b.me.id).toList()..sort((x, y) => x.name.compareTo(y.name));

/// A team's own conversation: the one that exists, or a new one under the team's name.
Widget toTeam(Book b, Team t) {
  final old = b.talks.where((x) => x.name == t.name).firstOrNull;
  return old != null ? TalkPage(old.id) : TalkPage.withPeople([for (final p in t.people) if (p != b.me.id) p], name: t.name);
}

const _icons = {'ticket': Ic.clipboardText, 'job': Ic.wrench, 'ask': Ic.question, 'chat': Ic.chatsCircle, 'handover': Ic.arrowsLeftRight, 'asset': Ic.cube, 'part': Ic.box, 'check': Ic.sealCheck};

List<Widget> updates(BuildContext context, WidgetRef ref, List<AlertRec> A) {
  final now = [for (final a in A) if (w.daysTo(a.at) == 0) a], old = [for (final a in A) if (w.daysTo(a.at) != 0) a];
  Widget line(AlertRec a) => Line(a.title, sub: a.body, left: Tile(a.critical ? Ic.warningOctagon : a.link['to'] == 'certs' ? Ic.identificationCard : _icons[a.kind] ?? Ic.bell, mood: a.critical ? Mood.risk : a.read ? Mood.plain : Mood.accent), end: Text(w.stamp(a.at), style: context.t5), top: true, arrow: false, titleStyle: a.read ? context.body : null, onTap: () {
    if (!a.read) unawaited(ref.desk.act('alert.read', {'ids': [a.id]}));
    final p = pageOf(ref.now, a.link);
    if (p != null) open<void>(context, p);
  });
  return [
    if (A.isEmpty) const Empty(Ic.bell, 'Nothing new', text: 'New jobs, answers and reminders show here.'),
    if (now.isNotEmpty) Section('Today', Rows([for (final a in now) line(a)])),
    if (old.isNotEmpty) Section('Before', Rows([for (final a in old.take(50)) line(a)])),
    if (A.any((a) => !a.read)) Padding(padding: side.copyWith(top: 16), child: Btn('Mark all as read', () => ref.desk.act('alert.read', {'all': true}), icon: Ic.check)),
    Padding(padding: side.copyWith(top: 12), child: Btn.ghost('When this phone rings', () => open<void>(context, const QuietPage()), icon: Ic.bellRinging)),
  ];
}

class NewTalk extends ConsumerStatefulWidget {
  const NewTalk({super.key});
  @override
  ConsumerState<NewTalk> createState() => _NewTalkState();
}

class _NewTalkState extends ConsumerState<NewTalk> {
  final _q = TextEditingController();
  final Set<String> _to = {};
  @override
  Widget build(BuildContext context) {
    final b = ref.b, P = people(b).where((p) => w.found('${p.name} ${p.job}', _q.text)).toList(), T = b.teams.where((t) => w.found(t.name, _q.text)).toList();
    return Page_('New message', sub: _to.isEmpty ? 'To one person or several' : [for (final x in _to) w.first(b.name(x))].join(', '), close: true, body: [
      Padding(padding: side.copyWith(top: 6), child: SearchBar_(_q, 'Name or team', (_) => setState(() {}), auto: false)),
      if (T.isNotEmpty) Section('Teams', Rows([for (final t in T) Line(t.name, left: const Tile(Ic.usersThree), onTap: () => swap<void>(context, toTeam(b, t)))])),
      if (P.isNotEmpty) Section('People', Rows([for (final p in P) Opt(p.name, _to.contains(p.id), () => setState(() => _to.contains(p.id) ? _to.remove(p.id) : _to.add(p.id)), many: true, sub: p.job, left: PersonFace(p.id))])),
      if (P.isEmpty && T.isEmpty) const Empty(Ic.users, 'Nobody by that name', text: 'New people are added in Hoistra on the web.'),
    ], bar: ActionBar([Btn.main(_to.isEmpty ? 'Choose who' : 'Write to ${_to.length == 1 ? w.first(b.name(_to.first)) : '${_to.length} people'}', _to.isEmpty ? null : () => swap<void>(context, TalkPage.withPeople(_to.toList())), enabled: _to.isNotEmpty)]));
  }
}
