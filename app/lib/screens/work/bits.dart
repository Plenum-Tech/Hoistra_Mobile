import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import 'job.dart';

const rank = {'Critical': 0, 'High': 1, 'Medium': 2, 'Low': 3};

/// What is on now comes first, then by the hour it is due, then by how urgent it is.
int byNeed(Job a, Job b) {
  int n(Job j) => j.running ? 0 : j.status == 'progress' ? 1 : 2;
  final x = n(a).compareTo(n(b));
  if (x != 0) return x;
  final d = _end(a).compareTo(_end(b));
  if (d != 0) return d;
  return (rank[a.priority] ?? 3).compareTo(rank[b.priority] ?? 3);
}

DateTime _end(Job j) => j.dueAt ?? (j.due == null ? DateTime(2100) : j.due!.add(const Duration(hours: 23, minutes: 59)));

const statusWords = {'await': 'Waiting for approval', 'approved': 'Approved', 'progress': 'In progress', 'hold': 'On hold', 'check': 'To check', 'done': 'Done', 'rejected': 'Rejected'};

class StatusPill extends StatelessWidget {
  const StatusPill(this.s, {super.key});
  final String s;
  @override
  Widget build(BuildContext context) => Pill(statusWords[s] ?? s, mood: switch (s) { 'await' => Mood.warn, 'progress' || 'done' => Mood.ok, 'hold' || 'check' => Mood.hold, 'rejected' => Mood.risk, _ => Mood.plain });
}

const holdWords = {'part': 'Waiting for a part', 'access': 'Cannot get in', 'permit': 'Waiting for a permit', 'time': 'Not allowed at this time', 'vendor': 'Waiting for a vendor', 'weather': 'Bad weather', 'unsafe': 'Not safe to go on', 'repair': 'The check failed, a repair comes first', 'notfixed': 'Not working yet', 'other': 'On hold'};

String holdSay(Job j) {
  final h = j.hold;
  if (h == null) return 'On hold';
  final s = holdWords[str(h['reason'])] ?? 'On hold', back = w.when(h['back']);
  return back == null ? s : '$s, back ${w.near(back)}';
}

String placeOf(Book b, Job j) => [b.building(j.building)?.name ?? '', j.place].where((x) => x.isNotEmpty).join(', ');

String thumbOf(Job j) => drawingFor('${j.assetName} ${j.title}', j.category);

/// A job in a list: what it is, where, and what is urgent about it.
class JobRow extends ConsumerWidget {
  const JobRow(this.job, {super.key, this.tag, this.sub, this.onTap, this.title});
  final Job job;
  final Widget? tag, title;
  final String? sub;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = job, place = sub ?? placeOf(ref.now, j);
    return Tap(
      onTap: onTap ?? () => open<void>(context, JobPage(j.id)),
      child: Padding(padding: const EdgeInsets.all(14), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Thumb(thumbOf(j)), const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          title ?? Text(j.title, style: context.b), const Gap(2),
          if (place.isNotEmpty) Text(place, style: context.t4), const Gap(8),
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Pri(j.priority), if (!ref.now.me.desk) Sort(j.kind),
            tag ?? switch (j.status) {
              'approved' => Pill(j.dueSay, mood: j.late ? Mood.risk : Mood.plain, dot: false),
              'hold' => Pill(holdSay(j), mood: Mood.hold),
              _ => StatusPill(j.status),
            },
            if (j.m['_wait'] == true) Icon(Ic.cloudArrowUp, size: 18, color: context.tone.muted, semanticLabel: 'Waiting to be sent'),
          ]),
        ])),
      ])),
    );
  }
}

class JobRows extends StatelessWidget {
  const JobRows(this.jobs, {super.key, this.tag, this.sub});
  final List<Job> jobs;
  final Widget? Function(Job)? tag;
  final String? Function(Job)? sub;
  @override
  Widget build(BuildContext context) => Long(jobs, (L) => Rows([for (final j in L) JobRow(j, key: ValueKey(j.id), tag: tag?.call(j), sub: sub?.call(j))]));
}

/// Monday to Sunday, with a dot for each thing on that day.
class Week extends StatelessWidget {
  const Week(this.day, this.onDay, {super.key, required this.dots});
  final DateTime day;
  final ValueChanged<DateTime> onDay;
  final List<Mood> Function(DateTime) dots;
  @override
  Widget build(BuildContext context) {
    final t = context.tone, now = w.today, mon = day.subtract(Duration(days: day.weekday - 1));
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: Row(children: [
        for (var i = 0; i < 7; i++)
          () {
            final d = DateTime(mon.year, mon.month, mon.day + i), on = d == day, is_ = d == now, L = dots(d).take(3).toList();
            return Expanded(child: Tap(
              onTap: () => onDay(d), radius: 14, selected: on, label: '${w.dayFull(d)}, ${L.isEmpty ? 'nothing' : w.many(dots(d).length, 'job')}',
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 1), padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(color: on ? t.inkBtn : null, borderRadius: BorderRadius.circular(14)),
                child: Column(children: [
                  Text(w.wd(d), style: context.t5.copyWith(fontSize: 12, color: on ? t.onInk : is_ ? t.accentText : t.muted)), const Gap(1),
                  Text('${d.day}', style: context.b.nums.on(on ? t.onInk : is_ ? t.accentText : t.text)), const Gap(4),
                  SizedBox(height: 5, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final m in L) Container(width: 5, height: 5, margin: const EdgeInsets.symmetric(horizontal: 1), decoration: BoxDecoration(color: on && m == Mood.plain ? t.onInk : m == Mood.plain ? t.ink2 : t.pair(m).$1, shape: BoxShape.circle))])),
                ]),
              ),
            ));
          }(),
      ])),
    );
  }
}

/// A search field in the place of a page heading.
class SearchBar_ extends StatelessWidget {
  const SearchBar_(this.c, this.place, this.onChanged, {super.key, this.auto = true});
  final TextEditingController c;
  final String place;
  final ValueChanged<String> onChanged;
  final bool auto;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (_, _) => Inp(c, place: place, icon: Ic.magnifyingGlass, auto: auto, onChanged: onChanged, cap: TextCapitalization.none, action: TextInputAction.search, label: place, end: c.text.isEmpty ? null : IconTap(Ic.xCircleFill, 'Clear', () { c.clear(); onChanged(''); }, size: 20, color: context.tone.muted)),
  );
}

/// The words with what was looked for picked out.
class Hit extends StatelessWidget {
  const Hit(this.text, this.q, {super.key, this.style});
  final String text, q;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) {
    final s = style ?? context.b, i = q.trim().isEmpty ? -1 : text.toLowerCase().indexOf(q.trim().toLowerCase());
    if (i < 0) return Text(text, style: s);
    final e = i + q.trim().length;
    return Text.rich(TextSpan(text: text.substring(0, i), children: [TextSpan(text: text.substring(i, e), style: TextStyle(backgroundColor: Tone.marker.withValues(alpha: context.tone.dark ? .35 : .55))), TextSpan(text: text.substring(e))]), style: s);
  }
}

/// Says so when a large company has more open jobs than a phone gets: a list must not look whole when it is not.
Widget? notAll(Book b) => b.me.openJobs == 0 ? null : Padding(
  padding: side.copyWith(top: 12),
  child: Note('Not every open job is in this list', icon: Ic.info, text: 'Your buildings have ${b.me.openJobs} open jobs. The ones that are due first are on this phone. Search finds the others.'),
);
