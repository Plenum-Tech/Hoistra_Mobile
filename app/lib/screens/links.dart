import 'dart:convert';

import '../ui/frame.dart';
import 'assets/asset.dart';
import 'chat/talk.dart';
import 'manager/approve.dart';
import 'manager/ask.dart';
import 'manager/check.dart';
import 'manager/home.dart';
import 'me.dart';
import 'work/job.dart';

/// The page an alert is about. Null for an alert that is only news.
Widget? pageOf(Book b, Rec link) {
  final id = str(link['id']);
  switch (str(link['to'])) {
    case 'job' || 'check':
      final j = b.job(id);
      if (b.me.decides && j?.status == 'await') return ApprovePage(id);
      if (b.me.decides && j?.status == 'check') return CheckWork(id);
      return JobPage(id);
    case 'approve': // several planned jobs came up at once
      return b.me.decides ? const JobsPage('To approve') : null;
    case 'thread':
      return TalkPage(id);
    case 'ask':
      final q = b.asks.where((a) => a.id == id).firstOrNull;
      return b.me.decides ? AskAnswer(id) : q != null && q.job.isNotEmpty ? JobPage(q.job) : null;
    case 'card' || 'certs':
      return id.isEmpty ? const MyCards() : CardPage(id);
    case 'handover':
      final h = b.of('handovers')[id];
      return h == null ? null : HandoverPage(h);
    case 'asset':
      return AssetPage(id);
  }
  return null;
}

/// An alert that was tapped outside the app carries its link as "job:number", or as the server's own record.
Rec linkOf(String s) {
  if (s.startsWith('{')) {
    try {
      return rec(jsonDecode(s));
    } catch (_) {
      return const {};
    }
  }
  final i = s.indexOf(':');
  return i < 0 ? {'to': s} : {'to': s.substring(0, i), 'id': s.substring(i + 1)};
}
