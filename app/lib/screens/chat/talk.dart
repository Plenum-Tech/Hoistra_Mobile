import 'dart:async';

import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../manager/team.dart';
import '../work/bits.dart';
import '../work/job.dart';
import 'bits.dart';

/// One conversation: of a job, or between people.
class TalkPage extends ConsumerStatefulWidget {
  const TalkPage(this.thread, {super.key}) : people = const [], job = '', name = '';
  const TalkPage.withPeople(this.people, {super.key, this.name = ''}) : thread = '', job = '';
  const TalkPage.job(this.job, {super.key}) : thread = '', people = const [], name = '';
  final String thread, job, name;
  final List<String> people;
  @override
  ConsumerState<TalkPage> createState() => _TalkPageState();
}

class _TalkPageState extends ConsumerState<TalkPage> {
  /// A group that this page began: the server keeps it under this number.
  late final _made = widget.people.length > 1 || widget.name.isNotEmpty ? Desk.newId() : '';

  /// The vendor of this job reads what is written. It begins with yes when they wrote last, so an answer reaches them.
  bool? _too;

  Talk? _find(Book b) {
    if (widget.job.isNotEmpty) return null;
    if (widget.thread.isNotEmpty) return b.talks.where((t) => t.id == widget.thread).firstOrNull;
    final to = widget.people.toSet();
    return b.talks.where((t) => _made.isNotEmpty ? t.id == _made : t.name.isEmpty && t.people.length == to.length && to.containsAll(t.people)).firstOrNull;
  }

  void _read(int fresh, String key) {
    if (fresh > 0 && !key.startsWith('new:')) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) unawaited(ref.desk.act('read.mark', {'thread': key})); });
  }

  @override
  Widget build(BuildContext context) => widget.job.isNotEmpty ? _job(context) : _people(context);

  Widget _none(IconData i, String title, String text) => Center(child: SingleChildScrollView(child: Empty(i, title, text: text)));

  Widget _job(BuildContext context) {
    final b = ref.b, j = b.job(widget.job);
    if (j == null) {
      return LoadedPage('Messages', '/jobs/${widget.job}', (c, r, _) { final x = Job(r); return Page_(x.title, sub: x.ref, body: const [], child: x.messages.isEmpty ? _none(Ic.chatCircleText, 'No messages', 'Nobody wrote to this job.') : Talk_(x.messages, group: true, job: x.id)); });
    }
    _read(j.fresh, 'job:${j.id}');
    final mine = b.mine(j) && !b.me.decides, out = b.me.decides && j.link != null, too = out && (_too ??= b.guests.containsKey(j.messages.lastOrNull?.by));
    return Page_(j.title, sub: b.me.desk ? 'Your ticket, ${j.ref}' : j.ref, not: j.id, body: const [], end: 0, right: [IconTap(Ic.info, 'Who is in it', () => _who(context, {if (j.who.k == 'user') j.who.id, if (j.by.k == 'user') j.by.id, ...b.people.where((p) => p.decides).map((p) => p.id)}.toList(), 'These people see what is written here. It stays with the job, also after it is closed.'))], child: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: Rows([Line(j.assetName.isEmpty ? j.title : j.assetName, sub: placeOf(b, j), left: Thumb(thumbOf(j), size: 40), end: StatusPill(j.status), onTap: () => open<void>(context, JobPage(j.id)))])),
      Expanded(child: j.messages.isEmpty ? _none(Ic.chatCircleText, 'No messages yet', 'What you write here stays with the job, also after it is closed. Type @ to name another work order.') : Talk_(j.messages, group: true, job: j.id)),
    ]), foot: b.me.viewer || !j.active ? null : Composer(!out ? 'Write to this job' : too ? 'Write to ${j.vendorName}' : 'Write to your own people', (s, f, r) => ref.desk.act('job.message', {'id': j.id, if (too) 'share': true, 'text': [s, for (final x in r) if (b.asset(str(x['id'])) case final a?) '${a.name} (${a.tag})'].where((x) => x.isNotEmpty).join('. '), 'files': f}),
      top: !out ? null : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Picks([Pick('Only your people', !too, () => setState(() => _too = false)), Pick('${j.vendorName} too', too, () => setState(() => _too = true))]),
        if (too) Padding(padding: const EdgeInsets.only(top: 6), child: Text('They see it when they open the link.', style: context.t5)),
      ]),
      quick: mine ? (j.status == 'progress' ? const ['I am on it now', 'It is running again', 'I need a part'] : const ['I am on my way', 'I come later today', 'I cannot get in']) : const []));
  }

  Widget _people(BuildContext context) {
    final b = ref.b, t = _find(b), P = t?.people ?? widget.people, one = P.length == 1 ? b.person(P.first) : null, name = (t?.name ?? widget.name).isNotEmpty ? t?.name ?? widget.name : [for (final p in P) P.length == 1 ? b.name(p) : w.first(b.name(p))].join(', ');
    if (t != null) _read(t.fresh, t.id);
    final L = t?.messages ?? const <Msg>[], read = one == null ? null : w.when(t?.readBy[one.id]);
    return Page_(name, sub: one == null ? w.many(P.length + 1, 'person', '${P.length + 1} people') : [one.job, if (one.status == 'busy') 'Busy${one.until == null ? '' : ' until ${w.hm(one.until!)}'}' else if (one.status == 'leave' || one.status == 'off') 'Off work'].where((x) => x.isNotEmpty).join('. '), body: const [], right: [
      if (one != null && one.phone.isNotEmpty) IconTap(Ic.phone, 'Call ${w.first(one.name)}', () => call(context, one.phone)),
      IconTap(Ic.info, 'About this conversation', () => one != null ? open<void>(context, PersonPage(one.id)) : _who(context, P, 'Only these people can read it.')),
    ], child: L.isEmpty ? _none(Ic.chatsCircle, 'Say hello', 'Only the people here can read this. Type @ to name a work order. Any message can become a ticket.') : Talk_(L, group: P.length > 1, readBy: read), foot: b.me.viewer ? null : Composer('Message ${P.length > 1 ? 'everyone' : w.first(b.name(P.firstOrNull ?? ''))}', (s, f, r) {
      final id = t != null && !t.id.startsWith('new:') ? t.id : _made;
      return ref.desk.act('message.send', {'people': P, 'text': s, 'files': f, 'refs': r, if (id.isNotEmpty) 'thread': id, if (widget.name.isNotEmpty) 'name': widget.name});
    }));
  }

  void _who(BuildContext context, List<String> ids, String say) => sheet<void>(context, 'Who can read this', (c) => Rows([for (final p in {...ids, ref.now.me.id}) Line(p == ref.now.me.id ? '${ref.now.me.name}, you' : ref.now.name(p), sub: ref.now.person(p)?.job, left: PersonFace(p), arrow: p != ref.now.me.id, onTap: p == ref.now.me.id ? null : () { leave(c); open<void>(context, TalkPage.withPeople([p])); })]), sub: say);
}
