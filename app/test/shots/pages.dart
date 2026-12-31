import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hoistra/screens/ai/ask.dart';
import 'package:hoistra/screens/assets/asset.dart';
import 'package:hoistra/screens/assets/building.dart';
import 'package:hoistra/screens/assets/certs.dart';
import 'package:hoistra/screens/assets/form.dart';
import 'package:hoistra/screens/assets/home.dart';
import 'package:hoistra/screens/assets/meters.dart';
import 'package:hoistra/screens/assets/parts.dart';
import 'package:hoistra/screens/assets/scan.dart';
import 'package:hoistra/screens/assets/vendor.dart';
import 'package:hoistra/screens/chat/home.dart';
import 'package:hoistra/screens/chat/talk.dart';
import 'package:hoistra/screens/files.dart';
import 'package:hoistra/screens/manager/approve.dart';
import 'package:hoistra/screens/manager/ask.dart';
import 'package:hoistra/screens/manager/check.dart';
import 'package:hoistra/screens/manager/home.dart';
import 'package:hoistra/screens/manager/team.dart';
import 'package:hoistra/screens/me.dart';
import 'package:hoistra/screens/plan/form.dart';
import 'package:hoistra/screens/plan/plan.dart';
import 'package:hoistra/screens/sending.dart';
import 'package:hoistra/screens/tabs.dart';
import 'package:hoistra/screens/tickets/new.dart';
import 'package:hoistra/screens/voice.dart';
import 'package:hoistra/screens/work/checks.dart' hide AskPage;
import 'package:hoistra/screens/work/finish.dart';
import 'package:hoistra/screens/work/hold.dart';
import 'package:hoistra/screens/work/job.dart';
import 'package:hoistra/screens/work/list.dart';
import 'package:hoistra/screens/work/round.dart';
import 'package:hoistra/screens/work/steps.dart';
import 'package:hoistra/ui/frame.dart';

typedef Go = Future<void> Function([int ms]);
typedef Shot = ({String name, Widget? page, double high, int wait, Future<void> Function(WidgetTester, Go)? then});

Shot shot(String name, Widget? page, {double high = 844, int wait = 900, Future<void> Function(WidgetTester, Go)? then}) => (name: name, page: page, high: high, wait: wait, then: then);

List<Shot> pagesFor(String who, Book b) {
  Future<void> Function(WidgetTester, Go) tab(int i) => (t, go) async { t.state<TabsState>(find.byType(Tabs)).go(i); await go(900); };
  final mine = b.jobs.where(b.mine).toList(), J = b.jobs.toList(), P = b.plans.toList(), A = b.assets.toList();
  Job? any(bool Function(Job) f) => mine.where(f).firstOrNull ?? J.where(f).firstOrNull;
  final ready = any((j) => j.status == 'approved' && j.steps.length > 2), run = any((j) => j.status == 'progress'), held = any((j) => j.status == 'hold'), check = any((j) => j.status == 'check'), wait = any((j) => j.status == 'await'), round = any(isRound);
  final a = A.where((x) => x.name.contains('Chiller')).firstOrNull ?? A.first;
  final kinds = <String, (Job, Step)>{for (final j in J) for (final s in j.steps) s.k: (j, s)};
  if (who == 'out') return const [];
  return [
    shot('tab0', null), shot('tab0long', null, high: 1700),
    shot('tab0plan', null, high: 1500, then: (t, go) async { await tab(0)(t, go); await t.tap(find.text('Planned')); }), shot('tab0cal', null, then: (t, go) async { await tab(0)(t, go); await t.tap(find.text('Calendar')); }),
    shot('tab1', null, high: 1400, then: tab(1)), shot('tab2', null, then: tab(2)), shot('tab3', null, then: tab(3)), shot('tab3people', null, then: (t, go) async { await tab(3)(t, go); await t.tap(find.text('People')); }), shot('tab3news', null, then: (t, go) async { await tab(3)(t, go); await t.tap(find.text('Updates')); await go(300); }), shot('tab4', null, high: 1300, then: tab(4)),
    shot('back0', null, then: tab(0)),
    if (ready != null) shot('job', JobPage(ready.id), high: 1500), if (ready != null) shot('checks', ChecksPage(ready.id)),
    if (run != null) shot('jobrun', JobPage(run.id), high: 1500), if (held != null) shot('jobheld', JobPage(held.id), high: 1200), if (check != null) shot('jobcheck', JobPage(check.id), high: 1200), if (wait != null) shot('jobwait', JobPage(wait.id), high: 1200),
    if (run != null) shot('steps', AllSteps(run.id)), for (final e in kinds.entries) shot('step-${e.key}', StepPage(e.value.$1.id, e.value.$2.id)),
    if (run != null) shot('hold', HoldPage(run.id, 'part')), if (run != null) shot('finish', FinishPage(run.id), high: 1000), if (round != null) shot('round', RoundPage(round.id), high: 1200), if (round != null) shot('stop', StopPage(round.id, round.steps.first.id), high: 1000),
    if (run != null) shot('files', JobFiles(run.id)), if (run != null) shot('parts', JobParts(run.id)), if (run != null) shot('talkjob', TalkPage.job(run.id)),
    shot('ticket', const NewTicket()), shot('ticketwords', const NewTicket(words: 'The big chiller on the roof makes a loud noise and trips'), then: (t, go) async { final f = find.text('Next'); if (f.evaluate().isNotEmpty) await t.tap(f.first); await go(600); }), shot('place', PlacePage(building: b.buildings.first.id)),
    if (P.isNotEmpty) shot('plan', PlanPage(P.first.id), high: 1700), if (P.isNotEmpty) shot('planmove', MovePlan(P.first.id)), shot('planform', const PlanForm(), high: 1300),
    shot('asset', AssetPage(a.id), high: 2000), shot('building', BuildingPage(b.buildings.first.id), high: 1400), if (b.buildings.first.levels.isNotEmpty) shot('floor', FloorPage(b.buildings.first.id, str(b.buildings.first.levels.first['id']))), shot('hours', HoursPage(b.buildings.last.id)), shot('find', const FindAsset()), shot('scan', const ScanPage()), shot('noscan', const NoScan()), shot('unknown', const UnknownCode('https://example.com/a/123')),
    shot('certs', const CertsPage(), high: 1200), shot('vendors', const VendorsPage()), shot('meters', MetersPage(b.buildings.first.id)), shot('assetform', const AssetForm(), high: 1400),
    if (b.talks.isNotEmpty) shot('talk', TalkPage(b.talks.first.id)), for (final x in b.talks.expand((t) => t.messages).expand((m) => m.tags).where((x) => x['status'] == 'done').take(1)) shot('report', RecordPage(str(x['id']))), shot('talknew', TalkPage.withPeople([b.people.firstWhere((p) => p.id != b.me.id).id])), shot('newtalk', const NewTalk()), shot('ask', const AskPage(first: 'What was done on the chiller before?')), shot('askact', const AskPage(first: 'Raise a job for the broken door')),
    shot('me', const MePage(), high: 1300), shot('month', const MyMonth()), shot('cards', const MyCards()), shot('settings', const SettingsPage(), high: 1100), shot('quiet', const QuietPage()), shot('pickday', const QuietPage(), then: (t, go) async { unawaited(pickDay(t.element(find.byType(QuietPage)))); await go(600); }), shot('picktime', const QuietPage(), then: (t, go) async { unawaited(showTimePicker(context: t.element(find.byType(QuietPage)), initialTime: const TimeOfDay(hour: 18, minute: 0))); await go(600); }), shot('sayit', const QuietPage(), then: (t, go) async { unawaited(listen_(t.element(find.byType(QuietPage)))); await go(900); }), shot('handover', const HandOver()), shot('leave', const LeavePage()), shot('devices', const Devices()), shot('sending', const SendingPage()), shot('search', const SearchPage()),
    if (b.me.decides) ...[if (wait != null) shot('approve', ApprovePage(wait.id), high: 1200), if (ready != null) shot('give', GivePage(ready.id), high: 1200), if (check != null) shot('checkwork', CheckWork(check.id), high: 1200), if (b.asks.isNotEmpty) shot('asked', AskAnswer(b.asks.first.id)), shot('jobs', const JobsPage('All'), high: 1200), shot('team', const TeamPage()), shot('person', PersonPage(b.people.firstWhere((p) => p.role == 'technician').id))],
  ];
}
