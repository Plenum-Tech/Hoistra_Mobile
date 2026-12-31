import '../ui/frame.dart';
import 'manager/home.dart';
import 'plan/home.dart';
import 'tickets/mine.dart';
import 'work/list.dart';

/// How many things wait for this person's answer: the number on the tab.
int waiting(Book b) => b.me.decides ? needsYou(b).length : b.me.desk ? b.jobs.where((j) => j.question?['to'] == b.me.id && j.question?['state'] == 'waiting').length : 0;

/// All work on one page, in three views: what waits for this person, what is planned, and the calendar.
class Maintenance extends ConsumerStatefulWidget {
  const Maintenance({super.key});
  @override
  ConsumerState<Maintenance> createState() => _MaintenanceState();
}

class _MaintenanceState extends ConsumerState<Maintenance> {
  int _at = 0;
  bool _plans = false;

  void _go(int i) => setState(() { _at = i; _plans = _plans || i > 0; });

  @override
  Widget build(BuildContext context) {
    final b = ref.b, me = b.me, here = TickerMode.valuesOf(context).enabled;
    final top = Padding(padding: side.copyWith(bottom: 6), child: Seg([me.decides ? 'Needs you' : me.desk ? 'My tickets' : 'My jobs', 'Planned', 'Calendar'], _at, _go, badges: {if (_at > 0) 0: waiting(b)}));
    return PopScope(
      canPop: _at == 0, onPopInvokedWithResult: (did, _) { if (!did && here) _go(0); },
      child: IndexedStack(index: _at == 0 ? 0 : 1, children: [
        me.decides ? NeedsYou(top) : me.desk ? MyTickets(top) : MyJobs(top),
        _plans ? PlanHome(top, month: _at == 2) : const SizedBox.shrink(),
      ]),
    );
  }
}
