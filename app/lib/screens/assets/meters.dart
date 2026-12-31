import 'dart:math';

import '../../core/words.dart' as w;
import '../../ui/frame.dart';
import '../work/job.dart';
import '../work/steps.dart';

num? _num(Object? v) => v is num ? v : num.tryParse('${v ?? ''}');
bool _over(Rec m) { final R = recs(m['reads']); final a = _num(m['alert']), v = R.isEmpty ? null : _num(R.last['v']); return a != null && v != null && v > a; }

class MeterLine extends StatelessWidget {
  const MeterLine(this.m, {super.key});
  final Rec m;
  @override
  Widget build(BuildContext context) {
    final R = recs(m['reads']), last = R.lastOrNull, at = w.when(last?['at']);
    return Line(str(m['name']), sub: last == null ? 'No reading yet' : [if (at != null) w.cap(w.near(at)), if (_over(m)) 'over its level'].join(', '), left: Tile(Ic.gauge, mood: _over(m) ? Mood.risk : Mood.plain), end: last == null ? null : Text('${w.num_(last['v'])} ${m['unit']}', style: context.b.nums), onTap: () => open<void>(context, MeterPage(m)));
  }
}

class MetersPage extends StatelessWidget {
  const MetersPage(this.building, {super.key});
  final String building;
  @override
  Widget build(BuildContext context) => LoadedPage('Meters and readings', '/meters', (c, r, _) {
    final L = recs(r['meters']);
    return Page_('Meters and readings', body: [if (L.isEmpty) const Empty(Ic.gauge, 'No meters here') else Padding(padding: side.copyWith(top: 8), child: Rows([for (final m in L) MeterLine(m)]))]);
  }, q: {'building': building});
}

/// The last readings of one meter, as a line and as a list.
class MeterPage extends ConsumerStatefulWidget {
  const MeterPage(this.m, {super.key});
  final Rec m;
  @override
  ConsumerState<MeterPage> createState() => _MeterPageState();
}

class _MeterPageState extends ConsumerState<MeterPage> {
  late Rec m = widget.m;
  @override
  Widget build(BuildContext context) {
    final b = ref.b, R = recs(m['reads']), last = R.lastOrNull, unit = str(m['unit']), over = _over(m), at = w.when(last?['at']), a = b.asset(str(m['asset'])), alert = _num(m['alert']);
    final j = b.jobs.where((j) => j.active && j.asset == str(m['asset']) && j.asset.isNotEmpty).firstOrNull;
    return Page_(str(m['name']), sub: a?.name, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(last == null ? 'No reading yet' : '${w.num_(last['v'])} $unit', style: context.t1.nums.copyWith(fontSize: 38, color: over ? context.tone.risk : null)), if (at != null) Text('${w.cap(w.near(at))} at ${w.hm(at)}', style: context.body.on(context.tone.ink2))]),
      if (over) Note('Over its level of ${w.num_(alert)} $unit', mood: Mood.risk, icon: Ic.trendUp, text: j == null ? 'Nobody has a job for it yet.' : '${j.ref} is open for this asset.', extra: j == null ? null : Btn('Open the job', () => open<void>(context, JobPage(j.id)), small: true)),
      if (R.length > 1) Box(child: ReadLine(R, unit, alert)),
      if (R.isNotEmpty) Rows([for (final x in R.reversed.take(12)) Line('${w.num_(x['v'])} $unit', sub: w.when(x['at']) == null ? null : '${w.dayLong(w.when(x['at'])!)} at ${w.hm(w.when(x['at'])!)}', arrow: false)]),
    ], gap: 20))], bar: b.me.viewer ? null : ActionBar([Btn.main('Add a reading', () async { final v = await open<num>(context, AddReading(m)); if (v != null && mounted) setState(() => m = {...m, 'reads': [...R, {'v': v, 'at': DateTime.now().toUtc().toIso8601String()}]}); }, icon: Ic.plus)]));
  }
}

/// One line over time, with the level it must stay under.
class ReadLine extends StatelessWidget {
  const ReadLine(this.reads, this.unit, this.alert, {super.key});
  final List<Rec> reads;
  final String unit;
  final num? alert;
  @override
  Widget build(BuildContext context) {
    final R = reads.length > 20 ? reads.sublist(reads.length - 20) : reads, V = [for (final r in R) (_num(r['v']) ?? 0).toDouble()], from = w.when(R.first['at']), to = w.when(R.last['at']);
    return Semantics(
      label: 'The last ${R.length} readings, from ${w.num_(V.reduce(min))} to ${w.num_(V.reduce(max))} $unit${alert == null ? '' : '. The level is ${w.num_(alert)}'}',
      child: ExcludeSemantics(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(height: 132, child: CustomPaint(painter: _Line(V, alert?.toDouble(), context.tone))), const Gap(8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(from == null ? '' : w.dayShort(from), style: context.t5), Text(to == null ? '' : w.dayShort(to), style: context.t5)]),
        if (alert != null) Text('Dashed: the level, ${w.num_(alert)} $unit', textAlign: TextAlign.center, style: context.t5),
      ])),
    );
  }
}

class _Line extends CustomPainter {
  const _Line(this.v, this.alert, this.t);
  final List<double> v;
  final double? alert;
  final Tone t;
  @override
  void paint(Canvas canvas, Size s) {
    final all = [...v, ?alert];
    var lo = all.reduce(min), hi = all.reduce(max);
    if (hi - lo < 1e-9) { lo -= 1; hi += 1; }
    final pad = (hi - lo) * .12;
    lo -= pad; hi += pad;
    Offset at(int i) => Offset(6 + (s.width - 12) * i / max(1, v.length - 1), s.height - (v[i] - lo) / (hi - lo) * s.height);
    if (alert case final double a) {
      final y = s.height - (a - lo) / (hi - lo) * s.height, p = Paint()..color = t.risk..strokeWidth = 1.5;
      for (var x = 0.0; x < s.width; x += 9) { canvas.drawLine(Offset(x, y), Offset(min(x + 5, s.width), y), p); }
    }
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < v.length; i++) { path.lineTo(at(i).dx, at(i).dy); }
    canvas.drawPath(path, Paint()..color = t.text..style = PaintingStyle.stroke..strokeWidth = 2..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
    for (var i = 0; i < v.length; i++) {
      final last = i == v.length - 1, bad = alert != null && v[i] > alert!;
      if (!last && !bad) continue;
      canvas..drawCircle(at(i), 6, Paint()..color = t.surface)..drawCircle(at(i), 4.5, Paint()..color = bad ? t.risk : t.accentBtn);
    }
  }

  @override
  bool shouldRepaint(_Line o) => o.v != v || o.alert != alert || o.t != t;
}

class AddReading extends ConsumerStatefulWidget {
  const AddReading(this.m, {super.key});
  final Rec m;
  @override
  ConsumerState<AddReading> createState() => _AddReadingState();
}

class _AddReadingState extends ConsumerState<AddReading> {
  final _v = TextEditingController(), _note = TextEditingController();
  String? _bad;
  bool _sure = false;
  @override
  Widget build(BuildContext context) {
    final m = widget.m, last = recs(m['reads']).lastOrNull, at = w.when(last?['at']), unit = str(m['unit']), alert = _num(m['alert']), v = num.tryParse(_v.text.trim().replaceAll(',', '.'));
    return Page_('Add a reading', sub: str(m['name']), close: true, body: [Padding(padding: side.copyWith(top: 8), child: Stack_([
      if (last != null) Text('Last: ${w.num_(last['v'])} $unit${at == null ? '' : ', ${w.near(at)}'}', style: context.body.on(context.tone.ink2)),
      NumBox(_v, {'unit': unit, 'max': ?alert}, auto: true, onChanged: () => setState(() { _bad = null; _sure = false; })),
      if (_bad != null) Text(_bad!, style: context.t3.on(context.tone.risk)),
      Fld('Anything to add?', Inp(_note, place: 'You can leave this out')),
    ], gap: 20))], bar: ActionBar([Btn.main(_sure ? 'Yes, save it' : 'Save the reading', () async {
      if (v == null) return setState(() => _bad = 'Type the number on the meter.');
      final p = _num(last?['v']);
      if (!_sure && p != null && p > 0 && (v > p * 5 || v < p / 5)) return setState(() { _bad = 'That is far from the last one, ${w.num_(p)} $unit. Look again.'; _sure = true; });
      final a = await ref.desk.act('reading.add', {'meter': m['id'], 'value': v, 'note': _note.text.trim()}), done = await ref.desk.settled(a.id);
      if (!context.mounted || !isHere(context)) return;
      if (done.refused) {
        await ref.desk.letGo(done);
        if (mounted) setState(() => _bad = done.said);
        return;
      }
      leave(context, v);
      toast(context, str(done.facts['job']).isNotEmpty ? 'Over its level. A job is raised.' : 'Saved', mood: str(done.facts['job']).isNotEmpty ? Mood.warn : Mood.ok);
    })]));
  }
}
