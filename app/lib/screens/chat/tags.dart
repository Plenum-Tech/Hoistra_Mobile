import 'dart:async';

import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../work/bits.dart';
import '../work/job.dart';

/// A finished work order opens as its report, any other one as the job or the request it still is.
void openTagged(BuildContext context, Job j) => unawaited(open<void>(context, j.status == 'done' ? RecordPage(j.id) : JobPage(j.id)));
String openWords(Job j) => switch (j.status) { 'done' => 'Open the report', 'await' => 'Open the request', _ => 'Open the work order' };

/// The words of a message. A work order named with @ is a link; a number nobody knows stays as it was typed.
class Tagged extends ConsumerWidget {
  const Tagged(this.m, this.style, {super.key});
  final Msg m;
  final TextStyle style;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tags = tagsOf(ref.b, m);
    if (tags.isEmpty) return Text(m.text, style: style);
    final out = <InlineSpan>[];
    var at = 0;
    for (final x in tagMark.allMatches(m.text)) {
      final j = tags[x[1]];
      if (j == null) continue;
      out
        ..add(TextSpan(text: m.text.substring(at, x.start)))
        ..add(WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: Semantics(
          link: true, label: '${openWords(j)}, ${j.ref}, ${j.title}', excludeSemantics: true, onTap: () => openTagged(context, j),
          child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => openTagged(context, j), child: Text(x[0]!, textScaler: TextScaler.noScaling, style: style.heavy.copyWith(decoration: TextDecoration.underline, decorationColor: style.color))),
        )));
      at = x.end;
    }
    return Text.rich(TextSpan(children: [...out, TextSpan(text: m.text.substring(at))]), style: style);
  }
}

/// The work order under a message: what it is, how far it is, and the way to it.
class TagCard extends StatelessWidget {
  const TagCard(this.j, {super.key});
  final Job j;
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    return Padding(padding: const EdgeInsets.only(top: 6, bottom: 2), child: Material(color: t.surface, borderRadius: BorderRadius.circular(12), clipBehavior: Clip.antiAlias, child: InkWell(
      onTap: () => openTagged(context, j),
      child: Padding(padding: const EdgeInsets.all(10), child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Thumb(thumbOf(j), size: 40), const SizedBox(width: 10),
        Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(j.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t3.heavy.on(t.text)), Text(j.ref, style: context.t5),
          Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: StatusPill(j.status)),
          Text(openWords(j), style: context.t4.heavy.on(t.accentText)),
        ])),
      ])),
    )));
  }
}

/// What is being written after an @, up to where the cursor is. Null when no work order is being named.
String? naming(TextEditingValue v, Book b) {
  final end = v.selection.isValid ? v.selection.end : v.text.length;
  final s = RegExp(r'(?<![\w@])@([^@\n]{0,40})$').firstMatch(v.text.substring(0, end))?[1];
  if (s == null || s.startsWith(' ')) return null;
  final first = s.split(' ').first;
  return s.contains(' ') && tagFor(b, first) != null ? null : s;
}

/// The work orders that fit what is written after the @. The ones of this person come first, and older ones come from the server.
class TagPicker extends ConsumerStatefulWidget {
  const TagPicker(this.q, this.onPick, {super.key});
  final String q;
  final ValueChanged<Job> onPick;
  @override
  ConsumerState<TagPicker> createState() => _TagPickerState();
}

class _TagPickerState extends ConsumerState<TagPicker> {
  Timer? _t;
  List<Job> _old = const [];

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(TagPicker old) {
    super.didUpdateWidget(old);
    if (old.q != widget.q) _ask();
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _ask() {
    _t?.cancel();
    final q = widget.q.trim();
    if (q.length < 3) return;
    _t = Timer(const Duration(milliseconds: 350), () async {
      try {
        final r = await ref.desk.page('/find', {'q': q});
        if (mounted && q == widget.q.trim()) setState(() => _old = [for (final x in recs(r['jobs'])) Job(x)]);
      } on Exception {
        // without a signal the work orders on this phone are enough
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final b = ref.b, t = context.tone, q = widget.q.trim();
    bool fits(Job j) => q.isEmpty ? j.status != 'done' && j.status != 'rejected' : w.found('${j.ref} ${j.title} ${j.assetName} ${j.tag} ${placeOf(b, j)}', q);
    int rank(Job j) => (j.status == 'done' || j.status == 'rejected' ? 2 : 0) + (b.mine(j) ? 0 : 1);
    final near = b.jobs.where(fits).toList()..sort((x, y) => rank(x) != rank(y) ? rank(x) - rank(y) : byNeed(x, y));
    final L = {for (final j in [...near, ..._old.where(fits)]) j.id: j}.values.take(6).toList();
    if (L.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 8), constraints: const BoxConstraints(maxHeight: 232), clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: t.surface, border: Border.all(color: t.rule), borderRadius: BorderRadius.circular(16)),
      child: Material(type: MaterialType.transparency, child: ListView.separated(
        shrinkWrap: true, padding: EdgeInsets.zero, itemCount: L.length, separatorBuilder: (_, _) => Divider(height: 1, thickness: 1, color: t.divider),
        itemBuilder: (_, i) => Line(L[i].title, sub: [L[i].ref, placeOf(b, L[i])].where((s) => s.isNotEmpty).join(', '), one: true, left: Thumb(thumbOf(L[i]), size: 36), end: StatusPill(L[i].status), arrow: false, onTap: () => widget.onPick(L[i])),
      )),
    );
  }
}
