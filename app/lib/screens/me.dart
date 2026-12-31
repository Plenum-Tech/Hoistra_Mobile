import 'package:timezone/data/latest_10y.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import '../core/env.dart';
import '../core/session.dart' show wiring;
import '../core/words.dart' as w;
import '../ui/frame.dart';
import 'camera.dart';
import 'files.dart';
import 'local.dart';
import 'manager/team.dart';
import 'sending.dart';
import 'work/bits.dart';
import 'work/job.dart';
import 'work/list.dart';

const statusSay = {'available': ('Available', Mood.ok), 'busy': ('Busy', Mood.warn), 'leave': ('On leave', Mood.hold), 'off': ('Off work', Mood.plain)};

/// The person who holds the phone.
class MePage extends ConsumerWidget {
  const MePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, me = b.me, p = b.person(me.id), st = p?.status ?? 'available'; final (word, mood) = statusSay[st] ?? statusSay['available']!; final works = !me.desk && !me.viewer;
    final cards = b.cards.where((c) => c.user == me.id).toList(), out = cards.where((c) => c.check != 'no' && (c.days ?? 1) < 0).toList(), waits = cards.where((c) => c.check == 'waiting').length;
    final hand = b.of('handovers').values.where((h) => h['to'] == me.id && str(h['seen']).isEmpty).toList();
    return Root('Profile', right: [IconTap(Ic.gearSix, 'Settings', () => open<void>(context, const SettingsPage()))], body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Row(children: [
        Tap(onTap: () => open<void>(context, const NamePage()), radius: 40, label: 'Change your photo', child: PersonFace(me.id, size: 72)), const SizedBox(width: 16),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(me.name, style: context.tq), if (me.job.isNotEmpty) Text(me.job, style: context.body.on(context.tone.ink2)), if (me.company.isNotEmpty) Text(me.company, style: context.t4)])),
      ]),
      if (works) Box(onTap: () => statusSheet(context, ref), pad: const EdgeInsets.all(14), child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Pill(word, mood: mood), const Gap(6), Text(switch (st) { 'busy' => 'Your team sees that you are busy', 'leave' => p?.until == null ? 'Your team sees that you are away' : 'Back ${w.near(p!.until!)}', 'off' => 'Nobody expects you now', _ => 'You can be given work' }, style: context.t4)])),
        Text('Change', style: context.link),
      ])),
      for (final h in hand) Note('${w.first(b.name(str(h['from'])))} handed over to you', mood: Mood.accent, icon: Ic.arrowsLeftRight, text: str(h['note']).isEmpty ? null : str(h['note']), extra: Btn('Read it', () => open<void>(context, HandoverPage(h)), small: true)),
      for (final c in out) Note('Your ${w.low(c.name)} ran out${c.expires == null ? '' : ' on ${w.dayLong(c.expires!)}'}', mood: Mood.risk, icon: Ic.identificationCard, text: 'Jobs that need it cannot start until a new one is in.', extra: Btn('Send the new one', () => open<void>(context, NewCard(name: c.name)), small: true)),
      Section('About you', Rows([
        if (works) Line('My work', sub: 'What you finished, and the time', left: const Tile(Ic.timer), onTap: () => open<void>(context, const MyMonth())),
        if (works) Line('My certificates', sub: cards.isEmpty ? 'None yet' : [w.many(cards.length, 'certificate'), if (out.isNotEmpty) '${out.length} ran out', if (waits > 0) '$waits being checked'].join(', '), left: Tile(Ic.certificate, mood: out.isNotEmpty ? Mood.risk : Mood.plain), onTap: () => open<void>(context, const MyCards())),
        if (me.decides) Line('My team', sub: 'Who is in, and who can take a job', left: const Tile(Ic.usersThree), onTap: () => open<void>(context, const TeamPage())),
        Line('Name and photo', left: const Tile(Ic.user), onTap: () => open<void>(context, const NamePage())),
      ]), flush: true),
      Section('This app', Rows([
        Line('Settings', sub: 'Alerts, text size, dark screen', left: const Tile(Ic.gearSix), onTap: () => open<void>(context, const SettingsPage())),
        Line('This phone', sub: b.toLook > 0 ? '${b.toLook} could not be saved' : b.toSend > 0 ? '${b.toSend} waiting to send' : 'Everything is sent', left: Tile(Ic.deviceMobile, mood: b.toSend > 0 ? Mood.warn : Mood.plain), onTap: () => open<void>(context, const PhonePage())),
      ]), flush: true),
      if (works) Btn('Hand over the shift', () => open<void>(context, const HandOver()), icon: Ic.arrowsLeftRight),
      Btn('Somebody else uses this phone', () async { if (await sure(context, 'Give the phone to somebody else?', 'Your work stays on this phone, closed. ${b.toSend == 1 ? 'One thing is not sent yet: it goes the next time you open your work.' : b.toSend > 1 ? '${b.toSend} things are not sent yet: they go the next time you open your work.' : 'Everything is sent.'}', 'Close my work')) await ref.read(door.notifier).change(); }, icon: Ic.userSwitch),
    ], gap: 20))]);
  }
}

Future<void> statusSheet(BuildContext context, WidgetRef ref) async {
  final now = ref.now.person(ref.now.me.id)?.status ?? 'available';
  final r = await sheet<String>(context, 'What should your team see?', (c) => Rows([for (final (k, a, s, i, m) in [
    ('available', 'Available', 'You can be given work', Ic.check, Mood.ok), ('busy', 'Busy', 'You are in the middle of something', Ic.timer, Mood.warn), ('leave', 'On leave', 'Pick the days', Ic.sun, Mood.plain), ('off', 'Off work', 'Nobody expects you until you change it', Ic.moonStars, Mood.hold),
  ]) Line(a, sub: s, left: Tile(i, mood: m), arrow: k == 'leave', end: k == now ? Text('Now', style: c.t4.heavy.on(c.tone.ok)) : null, onTap: () => leave(c, k))]));
  if (r == null || !context.mounted) return;
  if (r == 'leave') return open<void>(context, const LeavePage());
  final run = ref.now.running;
  await ref.desk.act('status.set', {'status': r});
  if (context.mounted) toast(context, r == 'off' && run != null ? 'You are off work. The timer on ${run.title} stopped.' : 'Your team sees: ${w.low(statusSay[r]!.$1)}');
}

class LeavePage extends ConsumerStatefulWidget {
  const LeavePage({super.key});
  @override
  ConsumerState<LeavePage> createState() => _LeavePageState();
}

class _LeavePageState extends ConsumerState<LeavePage> {
  DateTime _a = w.tomorrow, _z = w.tomorrow;
  final _note = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final b = ref.b, who = boss(b), mine = b.jobs.where((j) => b.mine(j) && j.active && j.due != null && !j.due!.isBefore(_a) && !j.due!.isAfter(_z)).toList()..sort(byNeed);
    return Page_('On leave', close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Row(children: [
        Expanded(child: Fld('First day', PickField(w.dayShort(_a), () async { final d = await pickDay(context, at: _a); if (d != null && mounted) setState(() { _a = d; if (_z.isBefore(d)) _z = d; }); }, icon: Ic.calendarDots))), const SizedBox(width: 12),
        Expanded(child: Fld('Last day', PickField(w.dayShort(_z), () async { final d = await pickDay(context, first: _a, at: _z); if (d != null && mounted) setState(() => _z = d); }, icon: Ic.calendarDots))),
      ]),
      if (mine.isEmpty) const Note('No jobs of yours are due on those days', mood: Mood.ok)
      else ...[Note('${mine.length == 1 ? 'One job is' : '${mine.length} jobs are'} due on those days', mood: Mood.warn, icon: Ic.calendarDots, text: '${w.cap(who)} sees ${mine.length == 1 ? 'it and can give it' : 'them and can give them'} to somebody else.'), JobRows(mine)],
      Fld('Anything to add?', Inp(_note, lines: 2, place: 'Only if you like')),
    ], gap: 20))], bar: ActionBar([Btn.main(b.me.decides ? 'Save' : 'Send to $who', () async {
      await ref.desk.act('leave.ask', {'from': w.iso(_a), 'to': w.iso(_z), 'note': _note.text.trim(), 'ask': Desk.newId()});
      if (context.mounted) { leave(context); toast(context, '${w.cap(who)} has your request. You hear the answer here.'); }
    }, icon: Ic.paperPlaneTilt)]));
  }
}

class NamePage extends ConsumerWidget {
  const NamePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, me = b.me;
    Future<void> put(List<Rec> f) async {
      if (f.isEmpty) return;
      await ref.desk.act('person.photo', {'file': f.last});
      if (context.mounted) toast(context, 'Your new photo is saved');
    }

    return Page_('Name and photo', body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Center(child: PersonFace(me.id, size: 112)),
      Row(children: [
        Expanded(child: Btn('Take a photo', () async => put(await takePhotos(context, title: 'Your photo', most: 1)), icon: Ic.camera)), const SizedBox(width: 10),
        Expanded(child: Btn('From this phone', () async => put(await fromPhone(ref, 'Your photo', most: 1)), icon: Ic.images)),
      ]),
      Kv([('Name', me.name), ('Email', me.email), if (me.phone.isNotEmpty) ('Phone', me.phone), if (me.job.isNotEmpty) ('Job', me.job), if (me.team.isNotEmpty) ('Team', b.team(me.team)?.name ?? '')]),
      Text('Name, phone and team are changed on the web, by an administrator.', style: context.t4),
    ], gap: 20))]);
  }
}

/// What I finished, by week, from the finishes on the phone.
class MyMonth extends StatefulWidget {
  const MyMonth({super.key});
  @override
  State<MyMonth> createState() => _MyMonthState();
}

class _MyMonthState extends State<MyMonth> {
  int _back = 0;
  @override
  Widget build(BuildContext context) => LoadedPage('My work', '/month', (c, r, _) {
    final mon = w.today.subtract(Duration(days: w.today.weekday - 1 + 7 * _back));
    final L = [for (final x in recs(r['done'])) if (w.when(x['at']) case final DateTime d) if (!w.dayOf(d).isBefore(mon) && w.dayOf(d).isBefore(mon.add(const Duration(days: 7)))) (x, d)];
    final secs = [for (var i = 0; i < 7; i++) L.where((x) => x.$2.weekday == i + 1).fold(0, (n, x) => n + int_(x.$1['seconds']))], all = secs.fold(0, (a, b) => a + b), top = secs.fold(1, (a, b) => a > b ? a : b), one = L.where((x) => x.$1['oneVisit'] == true).length;
    return Page_('My work', sub: 'You and your managers see this', body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Seg(const ['This week', 'Last week', '2 weeks ago'], _back, (i) => setState(() => _back = i)),
      Box(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(all == 0 ? 'No time yet' : w.length(all), style: c.t1), Text('on finished jobs', style: c.t4), const Gap(16),
        SizedBox(height: 76 + 2 * MediaQuery.textScalerOf(c).scale(18), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [for (var i = 0; i < 7; i++) Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (secs[i] > 0) Text((secs[i] / 3600).toStringAsFixed(1), style: c.t5.nums), const Gap(4),
          Container(height: 4 + 60 * secs[i] / top, margin: const EdgeInsets.symmetric(horizontal: 6), decoration: BoxDecoration(color: secs[i] == 0 ? c.tone.divider : _back == 0 && i == w.today.weekday - 1 ? c.tone.accentBtn : c.tone.text, borderRadius: BorderRadius.circular(4))), const Gap(6),
          Text(const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][i], style: c.t5),
        ]))])),
      ])),
      Kv([('Jobs finished', '${L.length}'), if (L.isNotEmpty) ('Fixed in one visit', '$one of ${L.length}')]),
      if (L.isEmpty) const Empty(Ic.clipboardText, 'Nothing finished in this week', text: 'A job counts here when you finish it on the phone.')
      else Section('Finished', Rows([for (final (x, d) in L) Line(str(x['title']), sub: '${w.dayShort(d)}, ${w.length(int_(x['seconds']))}${str(x['why']).isEmpty ? '' : ' (${w.low(str(x['why']))})'}', left: const Tile(Ic.check, mood: Mood.ok), onTap: () => open<void>(c, JobPage(str(x['job']))))])),
    ], gap: 20))]);
  });
}

// ------------------------------------------------------------------ certificates of a person
(String, Mood) cardSay(Card c) {
  if (c.check == 'waiting') return ('Being checked', Mood.warn);
  if (c.check == 'no') return ('Sent back', Mood.risk);
  final d = c.days;
  if (d == null) return ('No end date', Mood.ok);
  if (d < 0) return ('Ran out', Mood.risk);
  return (d > 700 ? '${(d / 365).round()} years' : w.many(d, 'day'), d <= 90 ? Mood.warn : Mood.ok);
}

class MyCards extends ConsumerWidget {
  const MyCards({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final L = ref.b.cards.where((c) => c.user == ref.b.me.id).toList()..sort((a, b) => (a.days ?? 99999).compareTo(b.days ?? 99999));
    return Page_('My certificates', sub: 'You and your managers see these', body: [Padding(padding: side.copyWith(top: 8), child: L.isEmpty
        ? const Empty(Ic.identificationCard, 'No certificates yet', text: 'Add a photo of each card you work with: gas, working at height, safe isolation. The start checks look at them.')
        : Stack_([Rows([for (final c in L) () { final (say, m) = cardSay(c); return Line(c.name, sub: c.expires == null ? c.no : '${(c.days ?? 0) < 0 ? 'Ran out on' : 'Valid to'} ${w.dayLong(c.expires!)}', left: Tile(Ic.identificationCard, mood: m == Mood.ok ? Mood.plain : m), end: Text(say, style: context.t4.heavy.on(m == Mood.risk ? context.tone.risk : m == Mood.warn ? context.tone.warn : context.tone.text)), onTap: () => open<void>(context, CardPage(c.id))); }()]), Text('Send the new one before the old one runs out. The old one counts until then.', style: context.t4)]))],
        bar: ActionBar([Btn('Add one', () => open<void>(context, const NewCard()), icon: Ic.plus)]));
  }
}

class CardPage extends ConsumerWidget {
  const CardPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, c = b.cards.where((x) => x.id == id).firstOrNull;
    if (c == null) return const Page_('Certificate', body: [Empty(Ic.identificationCard, 'This certificate is not here any more')]);
    final (say, mood) = cardSay(c); final mine = c.user == b.me.id;
    return Page_(c.name, sub: mine ? null : b.name(c.user), body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      if (c.check == 'no') Note('It came back', mood: Mood.risk, icon: Ic.camera, text: c.why) else if (c.check == 'waiting') Note(mine ? '${w.cap(boss(b))} looks at it' : 'Waits for a check', mood: Mood.warn, icon: Ic.clock, text: mine ? 'Jobs that need it can start as soon as it is agreed.' : null),
      if (c.file.isNotEmpty) SizedBox(height: 220, child: ClipRRect(borderRadius: BorderRadius.circular(14), child: Stack(fit: StackFit.expand, children: [FileImage_(c.file, 'card.jpg', fit: BoxFit.cover), Tap(onTap: () => openFile(context, ref, FileRef({'id': c.file, 'name': 'card.jpg', 'title': c.name})), label: 'Open the photo', child: const SizedBox.expand())]))),
      Kv([if (c.no.isNotEmpty) ('Number', c.no), if (c.by.isNotEmpty) ('Issued by', c.by), if (c.issued != null) ('Issued on', w.dayLong(c.issued!)), if (c.expires != null) ('Valid to', w.dayLong(c.expires!)), ('Now', say)]),
      if (mood == Mood.risk && mine && c.check != 'no') const Note('Jobs that need it cannot start', mood: Mood.risk, icon: Ic.handPalm, text: 'Send the new one, and they can start again as soon as it is agreed.'),
    ], gap: 20))], bar: ActionBar([if (mine) (mood == Mood.ok ? Btn.new : Btn.main)('Send the new one', () => open<void>(context, NewCard(name: c.name)), icon: Ic.camera) else if (c.check == 'waiting' && b.me.decides) ...[
      Btn.main('Agree', () async { await ref.desk.decide('cert.check', {'id': c.id, 'yes': true}); if (context.mounted) { leave(context); toast(context, '${w.first(b.name(c.user))} is told'); } }, icon: Ic.check),
      Btn('Send it back', () => _back(context, ref, c)),
    ]]));
  }

  Future<void> _back(BuildContext context, WidgetRef ref, Card c) async {
    final say = TextEditingController();
    const L = ['The photo cannot be read', 'The date does not match', 'It is another certificate'];
    final who = w.first(ref.now.name(c.user));
    final ok = await sheet<bool>(context, 'What is wrong with it?', (x) => Stack_([Inp(say, lines: 2, place: 'A few words for $who', auto: true), Picks([for (final s in L) Pick(s, false, () => say.text = s)]), Btn.main('Send it back', () async { if (say.text.trim().isEmpty) return toast(x, 'Say what is wrong.', mood: Mood.warn); await ref.desk.decide('cert.check', {'id': c.id, 'yes': false, 'why': say.text.trim()}); if (x.mounted) leave(x, true); })]));
    if (ok == true && context.mounted) { leave(context); toast(context, '$who is told'); }
  }
}

/// A photo of the card, then its number and dates.
class NewCard extends ConsumerStatefulWidget {
  const NewCard({super.key, this.name = ''});
  final String name;
  @override
  ConsumerState<NewCard> createState() => _NewCardState();
}

class _NewCardState extends ConsumerState<NewCard> {
  late final _name = TextEditingController(text: widget.name);
  final _no = TextEditingController(), _by = TextEditingController();
  final List<Rec> _file = [];
  DateTime? _to;
  String? _badFile, _badName;
  @override
  Widget build(BuildContext context) {
    final had = {for (final c in ref.b.cards) if (c.user == ref.b.me.id) c.name}, who = boss(ref.b);
    return Page_(widget.name.isEmpty ? 'Add a certificate' : 'The new one', sub: widget.name, close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Fld('Photo of the card', AddPhotos(_file, title: 'Certificate', label: 'All four corners in the picture', many: false, onChange: () => setState(() => _badFile = null)), error: _badFile),
      if (widget.name.isEmpty) Fld('Which one is it?', Stack_([Inp(_name, place: 'For example: Gas card', bad: _badName != null, onChanged: (_) => setState(() => _badName = null)), if (had.isNotEmpty) Picks([for (final n in had) Pick(n, _name.text == n, () => setState(() => _name.text = n))])], gap: 10), error: _badName),
      Fld('Card number', Inp(_no, cap: TextCapitalization.characters)),
      Fld('Issued by', Inp(_by, place: 'Only if it is on the card')),
      Fld('Valid to', PickField(_to == null ? 'Choose the day' : w.dayLong(_to!), () async { final d = await pickDay(context, last: DateTime(w.today.year + 21), at: _to ?? DateTime(w.today.year + 1, w.today.month, w.today.day)); if (d != null && mounted) setState(() => _to = d); }, icon: Ic.calendarDots, empty: _to == null), hint: 'Leave it empty when the card has no end date.'),
    ], gap: 20))], bar: ActionBar([Btn.main(ref.b.me.decides ? 'Save' : 'Send to $who', () async {
      setState(() { _badFile = _file.isEmpty ? 'Take a photo of the card first.' : null; _badName = _name.text.trim().isEmpty ? 'Say which certificate it is.' : null; });
      if (_badFile != null || _badName != null) return;
      await ref.desk.act('cert.send', {'name': _name.text.trim(), 'no': _no.text.trim(), 'by': _by.text.trim(), if (_to != null) 'expires': w.iso(_to!), 'file': _file.first});
      if (context.mounted) { leave(context); toast(context, ref.now.me.decides ? 'Saved' : '${w.cap(who)} looks at it. You hear when it is agreed.'); }
    }, icon: Ic.paperPlaneTilt)]));
  }
}

// ------------------------------------------------------------------ handing over
class HandOver extends ConsumerStatefulWidget {
  const HandOver({super.key});
  @override
  ConsumerState<HandOver> createState() => _HandOverState();
}

class _HandOverState extends ConsumerState<HandOver> {
  final _note = TextEditingController();
  String _to = '';
  final Set<String> _give = {}, _off = {};
  String? _bad;
  @override
  Widget build(BuildContext context) {
    final b = ref.b, open_ = todays(b), hold = b.jobs.where((j) => b.mine(j) && j.status == 'hold').toList(), all = [...open_, ...hold];
    final P = b.people.where((p) => p.id != b.me.id && (p.role == 'technician' || p.role == 'facility_manager') && p.status != 'leave').toList()..sort((x, y) => (x.team == b.me.team ? 0 : 1).compareTo(y.team == b.me.team ? 0 : 1));
    return Page_('Hand over the shift', sub: 'Filled in from your day', close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Fld('Who takes over?', Rows([for (final p in P.take(8)) Opt(p.name, _to == p.id, () => setState(() { _to = p.id; _bad = null; }), sub: p.job, left: PersonFace(p.id, size: 36))]), error: _bad),
      if (all.isEmpty) const Note('Nothing of yours is left open today', mood: Mood.ok, text: 'Only your note goes across.')
      else Fld('Still open', Column(children: [for (final j in all) Padding(padding: const EdgeInsets.only(bottom: 10), child: Box(pad: EdgeInsets.zero, child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 4), child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(j.title, style: context.b), Text(j.hold == null ? placeOf(b, j) : holdSay(j), style: context.t4)]))])),
        Toggle('Mention it', !_off.contains(j.id), (v) => setState(() { v ? _off.remove(j.id) : _off.add(j.id); if (!v) _give.remove(j.id); })),
        if (!_off.contains(j.id)) Toggle('Give the job away too', _give.contains(j.id), (v) => setState(() => v ? _give.add(j.id) : _give.remove(j.id)), sub: 'Else it stays with you'),
      ])))]), hint: null),
      Fld('Anything the next person should know?', Inp(_note, lines: 4, place: 'For example: the ladder is in the plant room')),
    ], gap: 20))], bar: ActionBar([Btn.main('Hand over', () async {
      final items = [for (final j in all) if (!_off.contains(j.id)) {'id': j.id, 'give': _give.contains(j.id), 'note': j.hold == null ? '' : holdSay(j)}];
      if (_to.isEmpty) return setState(() => _bad = 'Choose who takes over.');
      if (items.isEmpty && _note.text.trim().isEmpty) return toast(context, 'Say what the next person needs to know.', mood: Mood.warn);
      final name = w.first(ref.now.name(_to)), run = ref.now.running;
      await ref.desk.act('handover.send', {'to': _to, 'note': _note.text.trim(), 'items': items});
      if (!context.mounted) return;
      await swap<void>(context, Moment(Ic.arrowsLeftRight, '$name has your handover', '${_give.isEmpty ? 'Your jobs stay with you.' : '${w.many(_give.length, 'job')} moved to $name.'}${run == null ? '' : ' Your timer stopped.'} You hear when it is read.', actions: [
        Builder(builder: (c) => Btn.main('End my shift', () async { await ref.desk.act('status.set', {'status': 'off'}); if (c.mounted) home(c); }, icon: Ic.moonStars)), Builder(builder: (c) => Btn.ghost('Stay available', () => home(c))),
      ]));
    }, icon: Ic.arrowsLeftRight)]));
  }
}

class HandoverPage extends ConsumerWidget {
  const HandoverPage(this.h, {super.key});
  final Rec h;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, now = b.of('handovers')[str(h['id'])] ?? h, mine = h['to'] == b.me.id, from = b.name(str(h['from']), you: false), items = recs(h['items']), seen = str(now['seen']).isNotEmpty;
    return Page_('Handover', sub: mine ? 'From $from' : 'To ${b.name(str(h['to']))}', body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Row(children: [PersonFace(str(h['from'])), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(from, style: context.b), Text(w.when(h['at']) == null ? '' : w.stamp(w.when(h['at'])!), style: context.t4)]))]),
      if (str(h['note']).isNotEmpty) Box(child: Text(str(h['note']), style: context.body)),
      if (items.isNotEmpty) Section(mine ? 'The jobs' : 'Jobs you mentioned', Rows([for (final x in items) () {
        final j = b.job(str(x['id']));
        return j == null ? Line('A job', sub: str(x['note']), left: const Tile(Ic.clipboardText), onTap: () => open<void>(context, JobPage(str(x['id'])))) : JobRow(j, sub: [if (x['give'] == true) mine ? 'Yours now' : 'Given away', str(x['note'])].where((s) => s.isNotEmpty).join('. '));
      }()])),
      if (!mine) Note(seen ? '${w.first(b.name(str(h['to'])))} has read it' : 'Not read yet', mood: seen ? Mood.ok : Mood.plain),
    ], gap: 20))], bar: !mine || seen ? null : ActionBar([Btn.main('I have read it', () async { await ref.desk.act('handover.seen', {'id': h['id']}); if (context.mounted) { leave(context); toast(context, '${w.first(from)} sees that you have read it'); } }, icon: Ic.check)]));
  }
}

// ------------------------------------------------------------------ settings
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.b.me.settings, theme = str(s['theme']), size = str(s['size']), q = rec(s['quiet']), look = ref.watch(door.select((d) => d.who?.look ?? false));
    Future<void> set(Rec x) => ref.desk.act('settings.set', {'data': x});
    return Page_('Settings', body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Rows([
        Line('Alerts and quiet hours', sub: q['on'] == true ? 'Quiet from ${q['from']} to ${q['to']}' : 'No quiet hours', left: const Tile(Ic.bell), onTap: () => open<void>(context, const QuietPage())),
        Line('Your saved lines', sub: 'For the note at the end of a job', left: const Tile(Ic.chatCircleText), onTap: () => open<void>(context, const LinesPage())),
      ]),
      Fld('Text size', Rows([for (final (k, a, f) in [('', 'Standard', 1.0), ('large', 'Large', 1.15), ('largest', 'Largest', 1.3)]) Opt(a, size == k, () => set({'size': k}), mood: Mood.plain, sub: f == 1 ? 'As this phone is set' : null)])),
      Fld('Screen', Rows([for (final (k, a) in [('', 'As this phone is set'), ('light', 'Light'), ('dark', 'Dark')]) Opt(a, theme == k, () => set({'theme': k}))])),
      Rows([Toggle('Open with face or finger', look, (v) async {
        final ok = await ref.read(door.notifier).setLook(v);
        if (!ok && context.mounted) toast(context, 'This phone could not do it. Set up a face, finger or code in the settings of the phone first.', mood: Mood.warn);
      }, sub: 'Asked again after 5 minutes away')]),
      Rows([Line('Location', sub: 'This app never asks where you are', left: const Tile(Ic.mapPin), arrow: false, end: Text('Never used', style: context.t4))]),
    ], gap: 20))]);
  }
}

/// The building time zone that agrees with this phone's clock now, so the server knows when quiet hours begin.
String zoneOf(Book b) {
  zones.initializeTimeZones();
  final L = [for (final x in b.buildings) str(x.m['zone'])].where((z) => z.isNotEmpty).toSet(), here = DateTime.now().timeZoneOffset;
  for (final z in L) {
    try {
      if (tz.TZDateTime.now(tz.getLocation(z)).timeZoneOffset == here) return z;
    } catch (_) {}
  }
  return L.firstOrNull ?? 'Europe/London';
}

class QuietPage extends ConsumerWidget {
  const QuietPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, q = rec(b.me.settings['quiet']), on = q['on'] == true, from = str(q['from']).isEmpty ? '18:00' : str(q['from']), to = str(q['to']).isEmpty ? '07:00' : str(q['to']);
    Future<void> set(Rec x) => ref.desk.act('settings.set', {'data': {'quiet': {'on': on, 'from': from, 'to': to, 'zone': zoneOf(ref.now), ...x}}});
    Future<void> pick(String k, String now) async {
      final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(now.substring(0, 2)), minute: int.parse(now.substring(3, 5))), builder: (c, x) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: x!));
      if (t != null) await set({k: '${w.two(t.hour)}:${w.two(t.minute)}'});
    }

    return Page_('Alerts and quiet hours', body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Rows([
        Toggle('Quiet hours', on, (v) => set({'on': v}), sub: 'The phone stays silent. The alerts are in your list.'),
        if (on) Line('From', left: const Tile(Ic.moonStars), end: Text(from, style: context.b.nums), onTap: () => pick('from', from)),
        if (on) Line('To', left: const Tile(Ic.sun), end: Text(to, style: context.b.nums), onTap: () => pick('to', to)),
      ]),
      Section('What reaches you', const Kv([('Critical jobs', 'At once, day and night'), ('New and moved jobs', 'At once in your hours'), ('Messages to you', 'At once in your hours'), ('Your certificates', 'Before they run out')]), flush: true),
      Text('Critical jobs cannot be switched off here. The lock screen never shows names or what was written.', style: context.t4),
    ], gap: 20))], bar: ActionBar([Btn('Try one now', () async {
      final ok = await showNow(42, 'This is how an alert looks', 'Tap it to open Hoistra', 'home');
      if (!ok && context.mounted) toast(context, 'Hoistra may not show alerts. Switch it on in the settings of the phone.', mood: Mood.warn);
    }, icon: Ic.bellRinging)]));
  }
}

class LinesPage extends ConsumerStatefulWidget {
  const LinesPage({super.key});
  @override
  ConsumerState<LinesPage> createState() => _LinesPageState();
}

class _LinesPageState extends ConsumerState<LinesPage> {
  final _new = TextEditingController();
  @override
  Widget build(BuildContext context) {
    final L = strs(ref.b.me.settings['lines']);
    Future<void> set(List<String> x) => ref.desk.act('settings.set', {'data': {'lines': x}});
    Future<void> add() async { final s = _new.text.trim(); if (s.isEmpty || L.contains(s)) return; await set([...L, s]); _new.clear(); }
    return Page_('Your saved lines', body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Text('One tap puts a line into the note when you finish a job.', style: context.body.on(context.tone.ink2)),
      if (L.isNotEmpty) Rows([for (final s in L) Line(s, arrow: false, end: IconTap(Ic.trash, 'Remove', () => set([for (final x in L) if (x != s) x]), size: 20, color: context.tone.muted))]),
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Expanded(child: Fld('A new line', Inp(_new, place: 'For example: tested under load', onDone: (_) => add()))), const SizedBox(width: 10), Btn('Add', add)]),
    ], gap: 20))]);
  }
}

// ------------------------------------------------------------------ this phone
class PhonePage extends ConsumerWidget {
  const PhonePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, all = b.files.fold(0, (n, f) => n + f.bytes), can = b.files.where((f) => f.state == 'copy' || f.state == 'sent').fold(0, (n, f) => n + f.bytes), kept = b.files.where((f) => f.state == 'kept').length, n = b.toSend;
    return Page_('This phone', body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Box(child: Stack_([
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [Text(w.size(all), style: context.t1), const SizedBox(width: 8), Flexible(child: Text('of photos and papers', style: context.t4))]),
        if (kept > 0) Text('${w.many(kept, 'paper')} kept to open without signal', style: context.t4),
        if (can > 0) Btn('Free ${w.size(can)}', () async { if (await sure(context, 'Free ${w.size(can)}?', 'Photos already sent and papers you opened are removed from this phone. They stay in Hoistra and open again with signal.', 'Free the space')) { final x = await ref.desk.tidy(); if (context.mounted) toast(context, '${w.size(x)} freed'); } }, small: true),
      ], gap: 10)),
      Rows([
        Line(b.toLook > 0 ? '${b.toLook} could not be saved' : n > 0 ? '$n waiting to send' : 'Everything is sent', sub: b.updated == null ? null : 'Last checked ${w.agoSay(b.updated!)}', left: Tile(n > 0 ? Ic.cloudArrowUp : Ic.cloudCheck, mood: n > 0 ? Mood.warn : Mood.ok), onTap: () => open<void>(context, const SendingPage())),
        Line('Your phones', sub: 'Take a lost phone off your account', left: const Tile(Ic.deviceMobile), onTap: () => open<void>(context, const Devices())),
        const Line('Version', left: Tile(Ic.info), arrow: false, end: Text(Env.version)),
      ]),
      if (Env.dev) const Note('Practice app', text: 'It talks to a practice server with invented records.'),
      Btn('Sign out', () => signOutSheet(context, ref), icon: Ic.signOut),
    ], gap: 20))]);
  }
}

Future<void> signOutSheet(BuildContext context, WidgetRef ref) async {
  final b = ref.now, me = b.me, wait = b.toSend, bad = b.toLook, n = wait + bad;
  final ok = await sheet<bool>(context, n > 0 ? '${w.many(n, 'thing')} ${n == 1 ? 'is' : 'are'} not in Hoistra yet' : 'Sign out?', (c) => n > 0
      ? Note('If you sign out now, they are lost', mood: Mood.risk, icon: Ic.cloudSlash, text: [if (wait > 0) '$wait still ${wait == 1 ? 'waits' : 'wait'} to be sent and ${wait == 1 ? 'goes' : 'go'} by themselves when the signal is back.'.replaceAll('goes by themselves', 'goes by itself'), if (bad > 0) '$bad could not be saved. Look at them first.'].join(' '))
      : Rows([Line(me.name, sub: me.job, left: PersonFace(me.id))]),
      sub: n > 0 ? null : 'Your jobs are removed from this phone. They stay in Hoistra.',
      actions: (c) => n > 0
          ? [Btn.main('Stay signed in', () => leave(c, false)), if (bad > 0) Btn('See what could not be saved', () { leave(c, false); open<void>(context, const SendingPage()); }), Btn.ghost('Sign out and lose them', () => leave(c, true), color: c.tone.risk)]
          : [Btn.main('Sign out', () => leave(c, true)), Btn.ghost('Stay', () => leave(c, false))]);
  if (ok == true) await ref.read(door.notifier).signOut();
}

class Devices extends ConsumerStatefulWidget {
  const Devices({super.key});
  @override
  ConsumerState<Devices> createState() => _DevicesState();
}

class _DevicesState extends ConsumerState<Devices> {
  final _k = GlobalKey<LoadedState>();
  String _this = '';
  @override
  void initState() {
    super.initState();
    ref.read(wiring).safe.read('device').then((x) { if (mounted) setState(() => _this = x ?? ''); });
  }

  @override
  Widget build(BuildContext context) {
    final b = ref.b;
    return Page_('Your phones', body: [Loaded('/devices', key: _k, (c, r, _) => Padding(padding: side.copyWith(top: 8), child: Stack_([
      Rows([for (final d in recs(r['devices'])) Line(str(d['model']).isEmpty ? 'A phone' : str(d['model']), sub: [if (d['user'] != b.me.id) b.name(str(d['user'])), d['id'] == _this ? 'This phone' : w.when(d['seen']) == null ? '' : 'Last used ${w.agoSay(w.when(d['seen'])!)}'].where((x) => x.isNotEmpty).join(', '), left: const Tile(Ic.deviceMobile), arrow: false, end: d['id'] == _this ? null : Btn('Remove', () async {
        if (!await sure(c, 'Take this phone off the account?', 'The next time it has signal, the app on it empties itself. Work that was not sent from it is lost.', 'Take it off')) return;
        await ref.desk.api.delete('/devices/${d['id']}');
        await _k.currentState?.load();
      }, small: true))]),
      Text('Use this when a phone is lost or stolen.', style: c.t4),
    ])))]);
  }
}
