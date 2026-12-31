import 'package:flutter/services.dart';

import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../assets/asset.dart';
import '../assets/building.dart';
import '../assets/parts.dart';
import '../assets/vendor.dart';
import '../chat/tags.dart';
import '../chat/talk.dart';
import '../files.dart';
import '../manager/approve.dart';
import '../manager/check.dart';
import '../plan/plan.dart';
import '../tickets/new.dart';
import 'bits.dart';
import 'checks.dart';
import 'finish.dart';
import 'hold.dart';
import 'link.dart';
import 'round.dart';
import 'steps.dart';

/// The manager's name when there is one, so messages can say who.
String boss(Book b) {
  final L = b.people.where((p) => p.decides && p.id != b.me.id).toList();
  final near = L.where((p) => p.role == 'facility_manager').toList();
  return near.length == 1 ? w.first(near.first.name) : L.length == 1 ? w.first(L.first.name) : 'your manager';
}

/// Where the work on a job goes on: the next open step, the finish, or nothing for a job without steps.
Widget? workPage(Job j) => j.steps.isEmpty ? null : isRound(j) ? RoundPage(j.id) : j.nextStep < 0 ? FinishPage(j.id) : StepPage(j.id, j.steps[j.nextStep].id);

/// Goes on with a job where the person left it.
Future<void> carryOn(BuildContext context, WidgetRef ref, Job j) => open<void>(context, workPage(j) ?? JobPage(j.id));

/// Start or Continue: one timer at a time, and the checks come first when the work has not begun.
Future<void> begin(BuildContext context, WidgetRef ref, Job j) async {
  final on = ref.now.running;
  if (on != null && on.id != j.id) {
    final ok = await sheet<bool>(context, 'Pause the job you are on?', (c) => Rows([
      Line(on.title, sub: 'Pauses at ${w.ticking(on.seconds())}', left: const Tile(Ic.pause, mood: Mood.hold)),
      Line(j.title, sub: 'Starts now', left: const Tile(Ic.play, mood: Mood.accent)),
    ]), sub: 'Only one timer runs at a time, so your hours stay right.', actions: (c) => [Btn.main('Pause and start', () => leave(c, true)), Btn.ghost('Stay on it', () => leave(c, false))]);
    if (ok != true || !context.mounted) return;
  }
  if (j.started == null) return open<void>(context, ChecksPage(j.id));
  await ref.desk.act(j.status == 'hold' ? 'job.resume' : 'job.start', {'id': j.id});
  if (context.mounted) await carryOn(context, ref, ref.now.job(j.id) ?? j);
}

/// One job. Jobs that are not on the phone (closed long ago) come from the server.
class JobPage extends ConsumerWidget {
  const JobPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = ref.watch(book.select((b) => b.job(id)));
    if (j != null && j.full) return _JobView(j);
    return Loaded('/jobs/$id', (c, r, _) => _JobView(Job(r)), wait: const Page_('', body: [Bone(double.infinity, 168, radius: 0), Padding(padding: EdgeInsets.all(20), child: BoneRows(3, thumb: 40))]),
        none: (c, e) => j != null ? _JobView(j) : Page_('Job', body: [Empty(e is Refusal ? Ic.magnifyingGlass : Ic.cloudSlash, e is Refusal ? 'This job is not here any more' : 'This job needs signal', text: e is Refusal ? e.say : 'It is not saved on this phone. It opens when you are connected.')]));
  }
}

const _icons = {'certificate': Ic.certificate, 'shield-check': Ic.shieldCheck, 'clock': Ic.clock, 'clock-counter-clockwise': Ic.clockCounterClockwise, 'lock-key': Ic.lockKey, 'trend-up': Ic.trendUp, 'fire-extinguisher': Ic.fireExtinguisher};

class _JobView extends ConsumerWidget {
  const _JobView(this.j);
  final Job j;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = ref.b, t = context.tone, me = b.me.id, mine = b.mine(j) || j.help.contains(me), boss_ = w.cap(boss(b));
    final asset = b.asset(j.asset), rv = j.review, photos = [for (final f in j.files) if (f.image && f.step.isEmpty && !f.kind.startsWith('wo:') && (j.raised == null || f.at == null || f.at!.difference(j.raised!).inMinutes < 30)) f];
    final near = !mine || j.over ? <Job>[] : b.jobs.where((x) => x.id != j.id && (b.mine(x) || b.myTeam(x)) && x.status == 'approved' && x.building == j.building && x.place.split(',').first == j.place.split(',').first && j.place.isNotEmpty && (x.due == null || w.daysTo(x.due!) <= 14)).toList();
    final due = switch (j.status) {
      'done' => j.done == null ? 'Completed' : 'Completed ${w.near(j.done!)} at ${w.hm(j.done!)}',
      'check' => j.finish == null ? 'Finished, waits for a check' : 'Finished ${w.near(w.when(j.finish!['at'])!)} at ${w.hm(w.when(j.finish!['at'])!)}',
      'rejected' => 'Rejected',
      _ => j.dueSay,
    };
    return Page_(
      j.ref, refresh: true, not: j.id,
      right: [if (!b.me.desk) IconTap(Ic.dotsThree, 'More', () => _more(context, ref))],
      bar: ActionBar(_buttons(context, ref, b, mine), row: true),
      body: [
        Container(height: 160, color: t.sunk, padding: const EdgeInsets.fromLTRB(40, 16, 40, 8), child: Drawing(thumbOf(j))),
        Padding(padding: side.copyWith(top: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [Pri(j.priority), if (!b.me.desk) Sort(j.kind), StatusPill(j.status), if (j.status == 'progress' && mine) TimerPill(j)]),
          const Gap(12), Semantics(header: true, child: Text(j.title, style: context.tq)), const Gap(4),
          Text(due, style: j.late ? context.b.on(t.risk) : context.body.on(t.ink2)),
          if (j.status == 'hold') Padding(padding: const EdgeInsets.only(top: 12), child: Note(holdWords[str(j.hold?['reason'])] ?? 'On hold', mood: Mood.hold, text: [
            if (str(j.hold?['part']).isNotEmpty) '${j.hold!['part']}.', if (str(j.hold?['note']).isNotEmpty) str(j.hold!['note']), if (w.when(j.hold?['back']) != null) 'It comes back to the top of the list on ${w.dayShort(w.when(j.hold!['back'])!)}.' else 'The timer has stopped.',
          ].join(' '))),
          if (j.status == 'rejected' && j.why.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Note('Why it was rejected', text: j.why)),
          if (rv?['state'] == 'back' && j.active) Padding(padding: const EdgeInsets.only(top: 12), child: Note('${b.name(str(rv!['decidedBy']))} sent this back', mood: Mood.warn, icon: Ic.arrowUUpLeft, text: str(rv['note']))),
          if (rv?['state'] == 'waiting' && rv?['waits'] == 'certificate') Padding(padding: const EdgeInsets.only(top: 12), child: Note('The certificate is still to come', mood: Mood.warn, icon: Ic.certificate, text: 'The work can be agreed when the paper is here.', extra: Align(alignment: Alignment.centerLeft, child: Transform.translate(offset: const Offset(-14, 0), child: Btn.ghost('Add the certificate', () => open<void>(context, CertPage(j.id))))))),
          if (j.safe != null && !j.over) Padding(padding: const EdgeInsets.only(top: 12), child: Note('Made safe', mood: Mood.ok, icon: Ic.shieldCheck, text: str(j.safe!['did']))),
          if (j.question?['state'] == 'waiting') Padding(padding: const EdgeInsets.only(top: 12), child: Note(j.question!['to'] == me ? '${b.name(str(j.question!['by']))} asks you' : 'Asked, waiting for an answer', mood: Mood.warn, icon: Ic.question, text: str(j.question!['text']))),
        ])),
        if (j.brief.isNotEmpty && !b.me.desk) Padding(padding: side.copyWith(top: 20), child: _Brief(j)),
        Padding(padding: side.copyWith(top: 20), child: Rows([
          asset == null && j.assetName.isEmpty
              ? Line('Asset not known', sub: b.me.decides ? 'You can add it on the web' : 'Your manager can add it', left: const Tile(Ic.cube))
              : Line(j.assetName, sub: j.tag, left: const Tile(Ic.cube), onTap: j.asset.isEmpty ? null : () => open<void>(context, AssetPage(j.asset))),
          Line(b.building(j.building)?.name ?? 'Building', sub: j.place, left: const Tile(Ic.mapPin), onTap: b.building(j.building) == null ? null : () => open<void>(context, BuildingPage(j.building))),
          _raiser(context, b),
          Line(b.nameOf(j.who) == 'Nobody yet' && j.vendor.isNotEmpty ? j.vendorName : b.nameOf(j.who), sub: switch (j.who.k) { _ when j.status == 'await' && (j.who.k.isNotEmpty || j.vendor.isNotEmpty) => 'Gets it once approved', 'team' => 'Any of them can take it', '' when j.vendor.isNotEmpty => 'Has this job', '' => j.status == 'await' ? 'Chosen when it is approved' : '$boss_ picks a person', _ => 'Has this job' },
              left: j.who.k == 'user' ? PersonFace(j.who.id) : Tile(j.who.k == 'team' ? Ic.usersThree : j.who.k == 'vendor' || j.vendor.isNotEmpty ? Ic.storefront : Ic.user),
              onTap: j.who.k == 'user' && j.who.id != me ? () => open<void>(context, TalkPage.withPeople([j.who.id])) : (j.who.k == 'vendor' || j.who.k.isEmpty && j.vendor.isNotEmpty) && b.me.decides ? () => open<void>(context, VendorPage(j.who.k == 'vendor' ? j.who.id : j.vendor)) : null),
          for (final h in j.help) Line(b.name(h), sub: 'Helps on this job', left: PersonFace(h)),
        ])),
        if (j.out && b.me.decides && (j.active || j.link != null)) Section('For ${j.vendorName}', VendorLink(j)),
        if (j.say.isNotEmpty || photos.isNotEmpty) Section('What was reported', Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [if (j.say.isNotEmpty) Text(j.say, style: context.body), if (photos.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Photos(photos))])),
        if (j.steps.isNotEmpty) Section('Steps', Rows([Line(isRound(j) ? '${j.steps.length} stops, in walking order' : str(j.sop?['name']).isEmpty ? 'What to do' : str(j.sop?['name']), left: const Tile(Ic.listChecks),
            sub: j.stepsDone == j.steps.length ? 'All answered' : j.started == null ? 'Read them before you start' : '${j.stepsDone} of ${j.steps.length} ${isRound(j) ? 'done' : 'answered'}', onTap: () => open<void>(context, isRound(j) && j.active && j.started != null ? RoundPage(j.id) : AllSteps(j.id)))]), n: j.steps.length),
        if (near.isNotEmpty) Section('Do more on this visit', JobRows(near.take(3).toList())),
        if (j.finish != null) Section('What was done', _Finish(j)) else if (str(j.closing['note']).isNotEmpty) Section('What was done', Text(str(j.closing['note']), style: context.body)),
        if (!b.me.desk) Section('Parts, files and messages', Rows([
          Line('Parts', sub: _parts(), left: const Tile(Ic.box), onTap: () => open<void>(context, JobParts(j.id))),
          Line('Files', sub: _files(), left: const Tile(Ic.paperclip), onTap: () => open<void>(context, JobFiles(j.id))),
          Line('Messages', sub: j.messages.isEmpty ? 'None yet' : '${b.name(j.messages.last.by)}: ${j.messages.last.text.isEmpty ? 'a photo' : j.messages.last.text}', one: true, left: const Tile(Ic.chatCircleText), end: j.fresh > 0 ? Badge_(j.fresh) : null, onTap: () => open<void>(context, TalkPage.job(j.id))),
          if (j.past.isNotEmpty) Line('Past jobs on this asset', sub: 'Newest: ${str(j.past.first['title'])}', one: true, left: const Tile(Ic.clockCounterClockwise), onTap: () => open<void>(context, PastJobs(j.assetName, j.past))),
        ])) else Section('Messages', Rows([Line(j.messages.isEmpty ? 'Write to ${boss(b)}' : '${b.name(j.messages.last.by)}: ${j.messages.last.text.isEmpty ? 'a photo' : j.messages.last.text}', one: true, left: const Tile(Ic.chatCircleText), end: j.fresh > 0 ? Badge_(j.fresh) : null, onTap: () => open<void>(context, TalkPage.job(j.id)))])),
      ],
    );
  }

  String _parts() {
    final used = j.parts.where((p) => p['used'] == true).toList(), need = j.parts.where((p) => p['used'] != true).toList();
    if (used.isNotEmpty) return used.map((p) => '${p['name']}, ${p['qty']} used').join('. ');
    if (need.isNotEmpty) return need.map((p) => '${p['name']}, ${p['stock']} in store').join('. ');
    return j.stock.isEmpty ? 'None needed' : '${w.many(j.stock.length, 'part')} fit this asset';
  }

  String _files() {
    final permit = j.checks.where((c) => c.key == 'permit' && c.stop).firstOrNull;
    if (permit != null) return permit.head;
    final n = j.files.length + j.docs.length;
    return n == 0 ? 'None yet' : w.many(n, 'photo or paper', 'photos and papers');
  }

  Widget _raiser(BuildContext context, Book b) {
    final when = j.raised == null ? '' : ' ${w.near(j.raised!)} at ${w.hm(j.raised!)}';
    return switch (j.by.k) {
      'plan' => Line('A planned task', sub: 'Raised by itself$when', left: const Tile(Ic.repeat), onTap: b.plan(j.by.id) == null ? null : () => open<void>(context, PlanPage(j.by.id))),
      'meter' => Line('A reading over its alert level', sub: 'Raised by itself$when', left: const Tile(Ic.gauge)),
      'tenant' => Line(j.by.name.isEmpty ? 'A person in the building' : j.by.name, sub: ['Sent from the code on the wall$when', if (j.contact.isNotEmpty) j.contact].join('. '), left: const Tile(Ic.users), end: j.contact.isEmpty ? null : Icon(j.contact.contains('@') ? Ic.envelopeSimple : Ic.phone, size: 20, color: context.tone.accentText), arrow: false, onTap: j.contact.isEmpty ? null : () => reach(context, j.contact)),
      'user' => Line(j.by.id == b.me.id ? 'You' : b.person(j.by.id)?.name ?? (j.by.name.isEmpty ? 'Someone' : j.by.name), sub: 'Raised it$when', left: PersonFace(j.by.id), onTap: j.by.id == b.me.id || b.person(j.by.id) == null ? null : () => open<void>(context, TalkPage.withPeople([j.by.id]))),
      _ => Line(j.by.name.isEmpty ? 'Raised on the web' : j.by.name, sub: 'Raised it$when', left: const Tile(Ic.user)),
    };
  }

  /// The one or two things this person can do next with this job.
  List<Widget> _buttons(BuildContext context, WidgetRef ref, Book b, bool mine) {
    final chat = Square(Ic.chatCircleText, 'Messages on this job', () => open<void>(context, TalkPage.job(j.id)));
    Widget grow(Widget x) => Expanded(child: x);
    void talk() => open<void>(context, TalkPage.job(j.id));
    if (b.me.viewer) return [grow(Btn('You can read this job', null, icon: Ic.eye, enabled: false))];
    if (b.me.desk && !mine) {
      if (j.status == 'done') return [grow(Btn('It is still not fixed', () => open<void>(context, NewTicket(again: j)), icon: Ic.arrowUUpLeft))];
      if (j.status == 'rejected') return [grow(Btn('Raise it again', () => open<void>(context, NewTicket(again: j)), icon: Ic.plus))];
      return [grow(Btn(j.question?['to'] == b.me.id && j.question?['state'] == 'waiting' ? 'Answer' : 'Add a message', talk, icon: Ic.chatCircleText))];
    }
    switch (j.status) {
      case 'await':
        if (b.me.decides) return [Btn('Reject', () => rejectSheet(context, ref, j)), grow(Btn.main('Approve', () => open<void>(context, ApprovePage(j.id))))];
        if (j.priority == 'Critical' && mine && j.safe == null) return [grow(Btn.main('Start now, to make it safe', () => makeSafe(context, ref, j)))];
        return [grow(Btn('Waiting for ${boss(b)}', talk, icon: Ic.clock))];
      case 'check':
        if (b.me.decides) return [grow(Btn.main('Check the work', () => open<void>(context, CheckWork(j.id))))];
        return [grow(Btn('Waiting for ${boss(b)} to check', talk, icon: Ic.clock))];
      case 'done':
        return [grow(Btn('See the report', () => open<void>(context, RecordPage(j.id)), icon: Ic.fileText)), if (j.asset.isNotEmpty) Btn('Again', () => open<void>(context, NewTicket(again: j)))];
      case 'rejected':
        return [grow(Btn('Raise it again', () => open<void>(context, NewTicket(again: j)), icon: Ic.plus))];
    }
    if (mine) {
      if (j.status == 'progress' && j.running) {
        final go = j.steps.isEmpty || j.nextStep < 0;
        return [Btn('On hold', () => holdSheet(context, ref, j), icon: Ic.pause), grow(Btn.main(go ? 'Finish' : 'Continue', () => go ? open<void>(context, FinishPage(j.id)) : carryOn(context, ref, j)))];
      }
      return [chat, grow(Btn.main(j.started == null ? 'Start' : 'Continue', () => begin(context, ref, j), icon: Ic.play))];
    }
    if (b.myTeam(j) || j.who.k.isEmpty && j.vendor.isEmpty && !b.me.decides) return [chat, grow(Btn.main('Take this job', () => take(context, ref, j), icon: Ic.handTap))];
    if (b.me.decides && j.out && j.link == null) return [chat, grow(Btn.main('Send the link', () => linkSheet(context, j), icon: Ic.paperPlaneTilt))];
    if (b.me.decides) return [chat, grow(Btn('Give it to someone else', () => open<void>(context, GivePage(j.id)), icon: Ic.userSwitch))];
    return [grow(Btn(j.who.k == 'user' ? 'Message ${w.first(b.nameOf(j.who))}' : 'Write about this job', talk, icon: Ic.chatCircleText))];
  }

  Future<void> _more(BuildContext context, WidgetRef ref) async {
    final b = ref.now, mine = b.mine(j);
    void then(BuildContext c, void Function() go) { leave(c); go(); }
    await sheet<void>(context, j.ref, (c) => Rows([
      Line('Ask a question', sub: 'Everyone on the job can read it', left: const Tile(Ic.chatCircleText), onTap: () => then(c, () => open<void>(context, TalkPage.job(j.id)))),
      if (j.active && (b.me.decides || mine)) Line('Give it to someone else', left: const Tile(Ic.userSwitch), onTap: () => then(c, () => open<void>(context, GivePage(j.id)))),
      if (j.active && b.me.decides) Line('Change the date', sub: j.dueSay, left: const Tile(Ic.calendarDots), onTap: () => then(c, () => newDate(context, ref, j))),
      if (j.active && (mine || b.me.decides)) Line('Ask someone to help', sub: 'Each person logs their own hours', left: const Tile(Ic.userPlus), onTap: () => then(c, () => helpSheet(context, ref, j))),
      if (j.active && mine) Line('Cannot take it', sub: 'Goes back to ${boss(b)} with your reason', left: const Tile(Ic.handPalm), onTap: () => then(c, () => open<void>(context, CannotPage(j.id)))),
      if (j.active && (mine || b.me.decides)) Line('Add steps', sub: 'By hand, or from a saved list', left: const Tile(Ic.listChecks), onTap: () => then(c, () => open<void>(context, AddSteps(j.id)))),
      if (j.active && (mine || b.me.decides)) Line('Raise a ticket from this job', sub: 'Something else you saw', left: const Tile(Ic.plus), onTap: () => then(c, () => open<void>(context, NewTicket(from: j)))),
      if (j.active && b.me.decides && j.started == null) Line('Reject it', sub: 'It is not needed', left: const Tile(Ic.xCircle, mood: Mood.risk), onTap: () => then(c, () => rejectSheet(context, ref, j))),
      Line('Copy the number', sub: j.ref, left: const Tile(Ic.copy), arrow: false, onTap: () => then(c, () async { await Clipboard.setData(ClipboardData(text: '${j.ref} ${j.title}')); if (context.mounted) toast(context, 'Copied'); })),
    ]));
  }
}

/// Takes a job of the team. With Undo, in case it was the wrong one.
Future<void> take(BuildContext context, WidgetRef ref, Job j) async {
  final d = ref.desk, a = await d.act('job.take', {'id': j.id}), r = await d.settled(a.id);
  if (!context.mounted) return;
  if (r.refused) {
    await d.letGo(r);
    if (context.mounted) toast(context, r.said, mood: Mood.warn);
  } else {
    toast(context, 'It is yours. The team can see that.');
  }
}

Future<void> helpSheet(BuildContext context, WidgetRef ref, Job j) async {
  final b = ref.now, on = <String>{}, note = TextEditingController();
  final L = b.people.where((p) => p.id != b.me.id && p.role != 'viewer' && p.role != 'staff' && !j.help.contains(p.id) && p.id != j.who.id).toList()..sort((x, y) => (x.status == 'available' ? 0 : 1).compareTo(y.status == 'available' ? 0 : 1));
  final ok = await sheet<bool>(context, 'Who can help?', (c) => StatefulBuilder(builder: (c, set) => Stack_([
    Rows([for (final p in L) Opt(p.name, on.contains(p.id), () => set(() => on.contains(p.id) ? on.remove(p.id) : on.add(p.id)), many: true, sub: [p.job, switch (p.status) { 'busy' => 'busy now', 'off' => 'not working now', _ => 'free now' }].where((x) => x.isNotEmpty).join(', '), left: PersonFace(p.id, status: p.status))]),
    Fld('What do you need?', Inp(note, place: 'For example: a second person to hold the cover', lines: 2)),
    Btn.main('Ask them to join', () => on.isEmpty ? toast(c, 'Choose a person first.', mood: Mood.warn) : leave(c, true)),
  ])), sub: 'People who are free now come first.');
  if (ok != true) return;
  await ref.desk.act('job.help', {'id': j.id, 'users': on.toList(), 'note': note.text.trim()});
  if (context.mounted) toast(context, '${on.map((x) => w.first(b.name(x))).join(' and ')} can see this job now.');
}

Future<void> newDate(BuildContext context, WidgetRef ref, Job j) async {
  final d = await pickDay(context, first: w.today, at: j.due);
  if (d == null || !context.mounted) return;
  final why = TextEditingController();
  await sheet<void>(context, 'New date: ${w.dayFull(d)}', (c) => Stack_([
    Fld('Why? (optional)', Inp(why, place: 'For example: the tenant asked for it')),
    Btn.main('Set the date', () async { await ref.desk.decide('job.due', {'id': j.id, 'due': w.iso(d), 'why': why.text.trim()}); if (c.mounted) leave(c); if (context.mounted) toast(context, 'The date is changed. ${j.out ? '${j.vendorName} sees it in the link' : 'Everyone on the job is told'}.'); }),
  ]));
}

/// One day from the phone's own calendar.
Future<DateTime?> pickDay(BuildContext context, {DateTime? first, DateTime? last, DateTime? at}) {
  final f = first ?? w.today, l = last ?? DateTime(w.today.year + 3, 12, 31), i = at == null || at.isBefore(f) ? f : at.isAfter(l) ? l : at;
  return showDatePicker(context: context, firstDate: f, lastDate: l, initialDate: i, helpText: '', confirmText: 'Choose', cancelText: 'Close');
}

/// Gives the job back, with the reason.
class CannotPage extends ConsumerStatefulWidget {
  const CannotPage(this.id, {super.key});
  final String id;
  @override
  ConsumerState<CannotPage> createState() => _CannotPageState();
}

class _CannotPageState extends ConsumerState<CannotPage> {
  static const _whys = ['I am on another job', 'It is not my trade', 'I cannot get there in time', 'I need a tool or a second person', 'Another reason'];
  int _on = 0;
  final _note = TextEditingController();
  String? _bad;
  @override
  Widget build(BuildContext context) {
    final b = ref.b, j = b.job(widget.id), who = boss(b);
    return Page_('Cannot take it', sub: j?.title, close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Text('The job goes back to $who, who gives it to someone else.', style: context.body.on(context.tone.ink2)),
      Rows([for (final (i, x) in _whys.indexed) Opt(x, _on == i, () => setState(() => _on = i))]),
      Fld('Anything $who should know', Inp(_note, lines: 3, place: 'For example: free again at 14:00', bad: _bad != null), error: _bad),
    ], gap: 20))], bar: ActionBar([Btn.main('Send it back', () async {
      final n = _note.text.trim();
      if (_on == 4 && n.isEmpty) return setState(() => _bad = 'Write a few words, so $who knows.');
      await ref.desk.act('job.cannot', {'id': widget.id, 'why': [if (_on < 4) '${_whys[_on]}.', if (n.isNotEmpty) n].join(' '), 'ask': Desk.newId()});
      if (context.mounted) await swap<void>(context, Moment(Ic.arrowUUpLeft, '${w.cap(who)} has it back', 'It is off your list.', mood: Mood.hold, actions: [Builder(builder: (c) => Btn.main('Back to My jobs', () => home(c)))]));
    })]));
  }
}

/// A critical job before it is approved: the person may make the place safe, and the managers hear at once.
Future<void> makeSafe(BuildContext context, WidgetRef ref, Job j) async {
  final b = ref.now, who = boss(b), on = <int>{0}, say = TextEditingController(), files = <Rec>[];
  const L = ['Switched it off and locked it', 'Kept people away', 'Put up a sign'];
  final ok = await sheet<bool>(context, j.status == 'await' ? 'Start now, to make it safe?' : 'What did you make safe?', (c) => StatefulBuilder(builder: (c, set) => Stack_([
    if (j.status == 'await') Note('${w.cap(who)} is told at once', mood: Mood.risk, icon: Ic.bellRinging, text: 'The repair itself still waits for approval.'),
    Rows([for (final (i, x) in L.indexed) Opt(x, on.contains(i), () => set(() => on.contains(i) ? on.remove(i) : on.add(i)), many: true)]),
    Inp(say, place: 'Anything else you did', lines: 2),
    AddPhotos(files, title: 'Made safe', onChange: () => set(() {})),
    Btn.main('It is safe now', () => on.isEmpty && say.text.trim().isEmpty ? toast(c, 'Say what you did.', mood: Mood.warn) : leave(c, true)),
  ])), sub: j.status == 'await' ? '${w.cap(who)} has not approved this yet. For a Critical job you can start, only to make it safe.' : null);
  if (ok != true) return;
  await ref.desk.act('job.safe', {'id': j.id, 'did': [for (final i in on.toList()..sort()) L[i], if (say.text.trim().isNotEmpty) say.text.trim()].join('. '), 'files': files});
  if (context.mounted) await open<void>(context, Moment(Ic.shieldCheck, 'Made safe', '${w.cap(who)} is told. The repair starts when it is approved.', actions: [Builder(builder: (c) => Btn.main('Back to the job', () => leave(c)))]));
}

class _Brief extends ConsumerWidget {
  const _Brief(this.j);
  final Job j;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = context.tone;
    return Container(
      clipBehavior: Clip.antiAlias, decoration: BoxDecoration(color: t.accentSoft, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 4), child: Row(children: [const Mark(size: 20), const SizedBox(width: 8), Text('Worth knowing', style: context.t3.heavy.on(t.accentText))])),
        for (final x in j.brief)
          Tap(
            onTap: switch (str(x['to'])) { 'job' => () => open<void>(context, JobPage(str(x['id']))), 'asset' => () => open<void>(context, AssetPage(str(x['id']))), 'building' => () => open<void>(context, BuildingPage(str(x['id']))), _ => null }, color: t.accentLine.withValues(alpha: .4),
            child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 48), child: Padding(padding: const EdgeInsets.fromLTRB(14, 8, 14, 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(_icons[str(x['i'])] ?? Ic.info, size: 20, color: t.accentText), const SizedBox(width: 10), Expanded(child: Text(str(x['t']), style: context.t3)),
              if (const ['job', 'asset', 'building'].contains(x['to'])) Padding(padding: const EdgeInsets.only(left: 8, top: 2), child: Icon(Ic.caretRight, size: 16, color: t.accentText)),
            ]))),
          ),
      ]),
    );
  }
}

class _Finish extends ConsumerWidget {
  const _Finish(this.j);
  final Job j;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = j.finish!, after = [for (final x in j.files) if (x.image && (x.step.isNotEmpty || j.raised != null && x.at != null && x.at!.difference(j.raised!).inMinutes >= 30)) x];
    return Stack_([
      Text(str(f['note']), style: context.body),
      if (after.isNotEmpty) Photos(after),
      Facts([('Time', w.length(int_(f['seconds'])), false), ('By', ref.now.name(str(f['by'])), false), if (f['oneVisit'] != null) ('Fixed in one visit', f['oneVisit'] == true ? 'Yes' : 'No', false)]),
    ], gap: 12);
  }
}

/// The report of a finished work order, step by step.
class RecordPage extends ConsumerWidget {
  const RecordPage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final here = ref.watch(book.select((b) => b.job(id)));
    Widget page(Job j) {
      final b = ref.b;
      return Page_('Work order report', sub: j.ref, body: [
        Padding(padding: side.copyWith(top: 8), child: Stack_([
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [Sort(j.kind), StatusPill(j.status)]), Text(j.title, style: context.tq),
          Facts([
            ('Asset', j.assetName.isEmpty ? 'Not known' : j.assetName, true), ('Place', placeOf(b, j), true),
            if (j.raised != null) ('Raised', '${w.dayShort(j.raised!)}, ${w.hm(j.raised!)}', false), if (j.started != null) ('Started', '${w.dayShort(j.started!)}, ${w.hm(j.started!)}', false),
            if (j.done != null) ('Completed', '${w.dayShort(j.done!)}, ${w.hm(j.done!)}', false), if (j.finish != null) ('Time', w.length(int_(j.finish!['seconds'])), false),
            ('Done by', j.finish != null ? b.name(str(j.finish!['by']), you: false) : str(j.closing['by']).isNotEmpty ? str(j.closing['by']) : j.who.k.isEmpty ? 'Not on record' : b.nameOf(j.who), false), if (j.review?['state'] == 'agreed') ('Checked by', b.name(str(j.review!['decidedBy']), you: false), false),
          ]),
        ])),
        if (j.finish != null) Section('What was done', _Finish(j)) else if (j.done != null) Section('What was done', Text(str(j.closing['note']).isEmpty ? 'Nobody wrote what was done.' : str(j.closing['note']), style: context.body)),
        if (j.steps.isNotEmpty) Section('Steps', StepList(j), n: j.steps.length),
        if (j.parts.any((p) => p['used'] == true)) Section('Parts used', Kv([for (final p in j.parts) if (p['used'] == true) (str(p['name']), '${p['qty']}')])),
        if (j.files.isNotEmpty) Padding(padding: side.copyWith(top: 20), child: Rows([Line('Files', sub: w.many(j.files.length, 'file'), left: const Tile(Ic.paperclip), onTap: () => open<void>(context, JobFiles(j.id)))])),
        if (j.messages.isNotEmpty) Section('What was said', Rows([for (final m in j.messages) Line(b.name(m.by), below: m.text.isEmpty ? null : Tagged(m, context.t4), left: PersonFace(m.by), end: Text(w.stamp(m.at)), top: true)])),
      ]);
    }

    return here != null && here.full ? page(here) : Loaded('/jobs/$id', (c, r, _) => page(Job(r)), page: 'Work order report');
  }
}

/// What was done on this asset before, by anyone.
class PastJobs extends StatelessWidget {
  const PastJobs(this.name, this.jobs, {super.key});
  final String name;
  final List<Rec> jobs;
  @override
  Widget build(BuildContext context) => Page_('Past jobs', sub: name, body: [Padding(padding: side.copyWith(top: 8), child: jobs.isEmpty ? const Empty(Ic.clockCounterClockwise, 'No past jobs yet') : Rows([
    for (final x in jobs) Line(str(x['title']), sub: [if (w.when(x['at']) != null) w.dayShort(w.when(x['at'])!), str(x['who']), str(x['note'])].where((s) => s.isNotEmpty).join('. '), left: Tile(x['ppm'] == true ? Ic.repeat : Ic.wrench), top: true, onTap: str(x['id']).isEmpty ? null : () => open<void>(context, JobPage(str(x['id'])))),
  ]))]);
}
