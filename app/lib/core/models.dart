/// The records as the server sends them. Each type is a thin set of names over the stored map, so a
/// newer server can add a field without breaking an older app.
library;

import 'words.dart';

typedef Rec = Map<String, dynamic>;

String str(Object? v) => v == null ? '' : '$v';
int int_(Object? v) => v is num ? v.round() : int.tryParse(str(v)) ?? 0;
List<Rec> recs(Object? v) => v is List ? [for (final x in v) if (x is Map) x.cast<String, dynamic>()] : const [];
List<String> strs(Object? v) => v is List ? [for (final x in v) str(x)] : const [];
Rec rec(Object? v) => v is Map ? v.cast<String, dynamic>() : const {};

/// Somebody or something: a person, a team, a vendor, a plan.
extension type Who(Rec m) {
  String get k => str(m['k']);
  String get id => str(m['id']);
  String get name => str(m['name']);
}

extension type FileRef(Rec m) {
  String get id => str(m['id']);
  String get name => str(m['name']);
  String get title => str(m['title']);
  String get kind => str(m['kind']);
  String get by => str(m['by']);
  String get step => str(m['step']);
  DateTime? get at => when(m['at']);
  String get ext => name.contains('.') ? name.split('.').last.toLowerCase() : '';
  bool get image => const {'jpg', 'jpeg', 'png', 'webp', 'heic', 'gif'}.contains(ext);
  bool get video => const {'mp4', 'mov'}.contains(ext);
  bool get sound => const {'m4a', 'aac'}.contains(ext);
}

extension type Answer(Rec m) {
  Object? get v => m['v'];
  String get note => str(m['note']);
  bool get na => m['na'] == true;
  String get state => str(m['state']);
  String get by => str(m['by']);
  DateTime? get at => when(m['at']);
  List<FileRef> get files => [for (final f in recs(m['files'])) FileRef(f)];
  bool get bad => state == 'flag' || state == 'fail';
}

extension type Step(Rec m) {
  String get id => str(m['id']);
  String get t => str(m['t']);
  String get k => str(m['k']);
  Rec get spec => rec(m['spec']);
  bool get done => m['done'] == true;
  Answer? get answer => m['answer'] is Map ? Answer(rec(m['answer'])) : null;

  /// What the manager wrote when the step was sent back.
  String get back => str(m['back']);
  String get help => str(spec['help']);
}

extension type Check(Rec m) {
  String get key => str(m['key']);
  String get state => str(m['state']);
  String get title => str(m['title']);
  String get head => str(m['head']);
  String get text => str(m['text']);
  bool get ask => m['ask'] == true;
  bool get stop => state == 'stop';
  bool get warn => state == 'warn';
}

extension type Msg(Rec m) {
  String get id => str(m['id']);
  String get by => str(m['by']);
  DateTime get at => when(m['at']) ?? clock();
  String get text => str(m['text']);
  List<FileRef> get files => [for (final f in recs(m['files'])) FileRef(f)];
  List<Rec> get refs => recs(m['refs']);
  String get ticket => str(m['ticket']);

  /// The work orders named in it with @, as the server found them.
  List<Rec> get tags => recs(m['tags']);
  bool get waiting => m['_wait'] == true;

  /// The vendor who works through a link reads this too.
  bool get share => m['share'] == true;
}

extension type Job(Rec m) {
  String get id => str(m['id']);
  String get ref => str(m['ref']);
  bool get ticket => m['ticket'] == true;
  String get from => str(m['from']);
  String get title => str(m['title']);
  String get status => str(m['status']);
  String get priority => str(m['priority']);
  String get kind => str(m['kind']);
  String get building => str(m['building']);
  String get asset => str(m['asset']);
  String get assetName => str(m['assetName']);
  String get tag => str(m['tag']);
  String get category => str(m['category']);
  String get place => str(m['place']);
  DateTime? get due => when(m['due']);
  /// The hour comes on its own, in the time of the building.
  DateTime? get dueAt {
    final d = due, h = str(m['dueAt']);
    return d == null || h.length < 5 ? null : DateTime(d.year, d.month, d.day, int.parse(h.substring(0, 2)), int.parse(h.substring(3, 5)));
  }
  DateTime? get _dueReal => when(m['dueT']);
  Who get who => Who(rec(m['who']));
  String get vendor => str(m['vendor']);
  String get vendorName => str(m['vendorName']);

  /// A vendor does this job, not one of our people.
  bool get out => who.k == 'vendor';

  /// The address that a manager sent to that vendor, while it works.
  Rec? get link => m['link'] is Map ? rec(m['link']) : null;

  /// Who worked through a link. They have no account, so their names come with the job.
  Rec get guests => rec(m['guests']);

  /// How to reach the person in the building who sent the ticket.
  String get contact => str(m['contact']);
  DateTime? get raised => when(m['raised']);
  Who get by => Who(rec(m['by']));
  DateTime? get started => when(m['started']);
  DateTime? get done => when(m['done']);
  Rec? get hold => m['hold'] is Map ? rec(m['hold']) : null;
  Rec? get review => m['review'] is Map ? rec(m['review']) : null;
  Rec? get safe => m['safe'] is Map ? rec(m['safe']) : null;
  String get why => str(m['why']);
  bool get full => m['full'] == true;
  String get say => str(m['say']);
  List<Step> get steps => [for (final x in recs(m['steps'])) Step(x)];
  List<FileRef> get files => [for (final x in recs(m['files'])) FileRef(x)];
  List<Msg> get messages => [for (final x in recs(m['messages'])) Msg(x)];
  int get fresh => int_(m['new']);

  /// A signature is a picture too, but it shows no work.
  bool isSignature(FileRef f) => f.step.isNotEmpty && steps.any((s) => s.id == f.step && s.k == 'signature');
  List<Rec> get parts => recs(m['parts']);
  List<Rec> get stock => recs(m['stock']);
  Rec get timer => rec(m['timer']);
  List<String> get help => strs(m['help']);
  List<FileRef> get docs => [for (final x in recs(m['docs'])) FileRef(x)];
  List<Rec> get past => recs(m['past']);
  Rec? get sop => m['sop'] is Map ? rec(m['sop']) : null;
  String get plan => str(m['plan']);
  List<Rec> get windows => recs(m['windows']);
  List<Check> get checks => [for (final x in recs(m['checks'])) Check(x)];
  Rec? get cert => m['cert'] is Map ? rec(m['cert']) : null;
  Rec? get finish => m['finish'] is Map ? rec(m['finish']) : null;

  /// What was written about it, and by whom, when it was not finished in the app.
  Rec get closing => rec(m['closing']);
  Rec? get question => m['question'] is Map ? rec(m['question']) : null;
  List<Rec> get brief => recs(m['brief']);

  bool get active => status == 'approved' || status == 'progress' || status == 'hold';
  bool get over => status == 'done' || status == 'rejected';
  bool get late => active && isLate(due, dueAt, _dueReal);
  String get dueSay => dueWords(due, dueAt, _dueReal);
  int get stepsDone => steps.where((s) => s.done).length;

  /// The first step without an answer, or -1 when all are answered.
  int get nextStep => steps.indexWhere((s) => !s.done);
  bool get mustCheck => priority == 'Critical' || cert != null;

  /// Seconds on the timer until now.
  int seconds([DateTime? now]) {
    final s = int_(timer['seconds']), since = when(timer['since']);
    return since == null ? s : s + (now ?? clock()).difference(since).inSeconds.clamp(0, 864000);
  }

  bool get running => str(timer['since']).isNotEmpty;
}

extension type Plan(Rec m) {
  String get id => str(m['id']);
  String get ref => str(m['ref']);
  String get title => str(m['title']);
  String get asset => str(m['asset']);
  String get assetName => str(m['assetName']);
  String get category => str(m['category']);
  String get tag => str(m['tag']);
  String get building => str(m['building']);
  String get every => str(m['every']);
  DateTime? get next => when(m['next']);

  /// Its work renews a certificate, so it cannot be skipped or moved past the day that one runs out.
  bool get renews => m['renews'] == true;
  Who get who => Who(rec(m['who']));
  int get steps => int_(m['steps']);
  /// How many days before the date its job appears. 14 unless the plan says otherwise, as on the server.
  int get early => m['early'] == null ? 14 : int_(m['early']);
  String get hours => str(m['hours']);
  Rec? get job => m['job'] is Map ? rec(m['job']) : null;
  Rec? get paused => m['paused'] is Map ? rec(m['paused']) : null;

}

extension type Asset(Rec m) {
  String get id => str(m['id']);
  String get name => str(m['name']);
  String get tag => str(m['tag']);
  String get building => str(m['building']);
  String get status => str(m['status']);
  String get category => str(m['category']);
  String get floor => str(m['floor']);
  String get space => str(m['space']);
  String get place => str(m['place']);
}

extension type Building(Rec m) {
  String get id => str(m['id']);
  String get name => str(m['name']);
  String get code => str(m['code']);
  String get address => str(m['address']);
  int get floors => int_(m['floors']);
  int get assets => int_(m['assets']);
  List<Rec> get levels => recs(m['levels']);
}

extension type Person(Rec m) {
  String get id => str(m['id']);
  String get name => str(m['name']);
  String get job => str(m['job']);
  String get trade => str(m['trade']);
  String get role => str(m['role']);
  String get phone => str(m['phone']);
  String get team => str(m['team']);
  String get status => str(m['status']);
  DateTime? get until => when(m['until']);
  String get face => str(m['face']);
  bool get decides => role == 'admin' || role == 'facility_manager';
}

extension type Team(Rec m) {
  String get id => str(m['id']);
  String get name => str(m['name']);
  List<String> get people => strs(m['people']);
}

extension type Ask(Rec m) {
  String get id => str(m['id']);
  String get kind => str(m['kind']);
  String get check => str(m['check']);
  String get text => str(m['text']);
  String get state => str(m['state']);
  String get answer => str(m['answer']);
  String get by => str(m['by']);
  String get job => str(m['job']);
  String get plan => str(m['plan']);
  Rec get data => rec(m['data']);
  DateTime? get at => when(m['at']);
  bool get open => state == 'waiting';
}

extension type AlertRec(Rec m) {
  String get id => str(m['id']);
  String get kind => str(m['kind']);
  String get title => str(m['title']);
  String get body => str(m['body']);
  Rec get link => rec(m['link']);
  bool get critical => m['critical'] == true;
  DateTime get at => when(m['at']) ?? clock();
  bool get read => m['read'] == true;
}

extension type Talk(Rec m) {
  String get id => str(m['id']);
  String get name => str(m['name']);
  List<String> get people => strs(m['people']);
  Rec get readBy => rec(m['read']);
  int get fresh => int_(m['new']);
  List<Msg> get messages => [for (final x in recs(m['messages'])) Msg(x)];
}

extension type Card(Rec m) {
  String get id => str(m['id']);
  String get user => str(m['user']);
  String get name => str(m['name']);
  String get no => str(m['no']);
  String get by => str(m['by']);
  DateTime? get issued => when(m['issued']);
  DateTime? get expires => when(m['expires']);
  String get file => str(m['file']);
  String get check => str(m['check']);
  String get why => str(m['why']);
  int? get days => expires == null ? null : daysTo(expires!);
}

/// The signed-in person, as the server describes them.
extension type Me(Rec m) {
  String get id => str(m['id']);
  String get name => str(m['name']);
  String get email => str(m['email']);
  String get phone => str(m['phone']);
  String get role => str(m['role']);
  bool get decides => m['decides'] == true;
  String get team => str(m['team']);
  String get job => str(m['job']);
  String get company => str(m['company']);
  bool get readOnly => m['readOnly'] == true;

  /// How many jobs are open, when that is more than a phone gets. 0: all of them are here.
  int get openJobs => int_(m['openJobs']);
  Rec get settings => rec(m['settings']);

  /// Front desk people work from what they reported, not from a list of jobs.
  bool get desk => !decides && role == 'staff';
  bool get viewer => role == 'viewer';
}
