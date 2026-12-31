import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:hoistra/screens/work/job.dart';

import 'phone.dart';

/// Somebody with only a browser: no app, no account.
class Browser {
  Browser(this.w);
  final World w;
  String html = '', url = '';

  /// What a person reads on the page.
  String get words => html.replaceAll(RegExp(r'<style.*?</style>|<script.*?</script>', dotAll: true), ' ').replaceAll(RegExp('<[^>]+>'), ' ').replaceAll('&#x27;', '’').replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _go(Future<HttpClientResponse> Function(HttpClient) f) async {
    await w.t.runAsync(() async {
      final c = HttpClient(), r = await f(c), b = await r.fold<BytesBuilder>(BytesBuilder(copy: false), (b, x) => b..add(x));
      html = String.fromCharCodes(b.takeBytes()).replaceAll('â', '’');
      final to = r.headers.value('location');
      c.close();
      if (r.statusCode == 303) {
        url = Uri.parse(url).resolve(to!).toString();
      } else if (r.statusCode != 200) {
        fail('The browser got ${r.statusCode} from $url: $words');
      }
      if (r.statusCode == 303) html = '';
    });
    if (html.isEmpty) await open(url);
  }

  Future<void> open(String at) {
    url = at.startsWith('http') ? at : Uri.parse(url).resolve(at).toString();
    return _go((c) async => (await c.getUrl(Uri.parse(url))).close());
  }

  /// Sends the form with this name, with its hidden fields, as the button on the page does.
  Future<void> send(String form, Map<String, String> say, {String? photo}) async {
    final f = RegExp('<form(?:(?!</form>).)*name="do" value="$form".*?</form>', dotAll: true).firstMatch(html)?.group(0) ?? fail('There is no form "$form" here: $words');
    final all = {for (final m in RegExp(r'<input type="hidden" name="([^"]+)" value="([^"]*)"').allMatches(f)) m[1]!: m[2]!, ...say};
    final pic = photo == null ? null : await w.t.runAsync(() => File(photo).readAsBytes());
    await _go((c) async {
      const line = '----a-browser';
      final q = await c.postUrl(Uri.parse(url));
      q.followRedirects = false;
      q.headers.set('content-type', 'multipart/form-data; boundary=$line');
      for (final e in all.entries) {
        q.write('--$line\r\ncontent-disposition: form-data; name="${e.key}"\r\n\r\n${e.value}\r\n');
      }
      if (pic != null) {
        q.write('--$line\r\ncontent-disposition: form-data; name="photo"; filename="work.png"\r\ncontent-type: image/png\r\n\r\n');
        q.add(pic);
        q.write('\r\n');
      }
      q.write('--$line--\r\n');
      return q.close();
    });
  }
}

void main() => stories('outside', () {
  story('a tenant scans a code, a vendor does the job in a browser, and the manager follows both on the phone', (w) async {
    var copied = '', shared = '';
    final m = w.t.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(SystemChannels.platform, (c) async { if (c.method == 'Clipboard.setData') copied = '${(c.arguments as Map)['text']}'; return null; });
    m.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/share'), (c) async { shared = '${(c.arguments as Map)['text']}'; return 'ok'; });
    addTearDown(() => m.setMockMethodCallHandler(SystemChannels.platform, null));

    final owen = await w.signedIn('owen');
    await w.tap('Assets');
    await w.tap('Harrow Mill');
    await w.tap('Codes for the walls');
    await w.shot('out-codes');
    await w.tap('Send the page to my computer');
    await w.until(() => shared.isNotEmpty, 'the page to print');
    final tenant = Browser(w);
    await tenant.open(shared);
    final code = RegExp(r'<br>([A-Z0-9]{8})</span>').firstMatch(tenant.html)!.group(1)!;
    await tenant.open('${owen.line.url}/t/$code');
    await tenant.send('tell', {'words': 'The lift makes a loud noise.', 'where': 'Level 2', 'name': 'Sam Reed', 'contact': '07700 900123'});
    expect(tenant.words, contains('Thank you, we have it'));

    await w.home();
    await w.fresh();
    await w.tap('Maintenance');
    await w.tap('The lift makes a loud noise');
    await w.see('Sam Reed');
    await w.see('07700 900123');
    await w.tap('Approve');
    await w.tap('Vendor');
    await w.tap('Upright Lifts');
    await w.type('Only if it helps', 'Ask for the lift key at the desk.');
    await w.tap('Approve');
    await w.see('Now send it to Upright Lifts');
    await w.shot('out-send');
    await w.see('Text ', seconds: 6);
    await w.tap('Copy the link');
    await w.until(() => copied.contains('/v/'), 'the link');
    await w.see('The link is copied');
    await tenant.open(tenant.url);
    expect(tenant.words, contains('It is planned'));

    final rhys = Browser(w);
    await rhys.open(copied);
    expect(rhys.words, allOf(contains('The lift makes a loud noise'), contains('For Upright Lifts'), contains('Owen Blake')));
    await rhys.open('?p=start');
    await rhys.send('start', {'name': 'Rhys Morgan'});
    await rhys.open('?p=messages');
    expect(rhys.words, contains('Ask for the lift key at the desk.'));
    await rhys.send('message', {'text': 'Which door is open?'});

    await w.home();
    await w.fresh();
    await w.show(JobPage(owen.b.jobs.firstWhere((j) => j.title == 'The lift makes a loud noise' && !j.ticket).id));
    await w.see('They work through the link');
    await w.see('Rhys Morgan opened it');
    await w.shot('out-job');
    await w.tap('Messages');
    await w.see('Rhys Morgan, Upright Lifts');
    await w.type('Write to Upright Lifts', 'The back door.');
    await w.tap('Send');
    await w.see('the vendor reads this');
    await w.tap('Only your people');
    await w.type('Write to your own people', 'They were late again.');
    await w.tap('Send');
    await w.go(400);
    await w.shot('out-talk');
    await w.fresh();
    await rhys.open('?p=messages');
    expect(rhys.words, contains('The back door.'));
    expect(rhys.words, isNot(contains('late again')));

    final photo = (await w.t.runAsync(() => w.camera.takePicture(1)))!.path;
    await rhys.open('?p=steps');
    for (final x in RegExp(r'name="step" value="([^"]+)"').allMatches(rhys.html).map((m) => m[1]!).toSet()) {
      await rhys.open('?p=steps');
      final at = rhys.html.indexOf('value="$x"'), form = rhys.html.substring(rhys.html.lastIndexOf('<form', at), rhys.html.indexOf('</form>', at));
      rhys.html = '$form</form>';
      final v = RegExp(r'name="v" value="([^"]+)"').firstMatch(form)?.group(1);
      await rhys.send('step', {'step': x, 'v': v ?? (form.contains('decimal') ? '50' : 'Rhys Morgan')}, photo: photo);
    }
    await rhys.open('?p=finish');
    await rhys.send('finish', {'note': 'Tightened the guide shoes.', 'ok': 'yes', 'name': 'Rhys Morgan'}, photo: photo);
    expect(rhys.words, contains('Owen checks it next'));

    await w.home();
    await w.fresh();
    await w.tap('The lift makes a loud noise');
    await w.tap('Check the work');
    await w.see('Tightened the guide shoes.');
    await w.see('Rhys Morgan, Upright Lifts');
    await w.shot('out-check');
    await w.tap('Send back');
    await w.type('Say what is missing', 'Add a photo of the oil.');
    await w.tap('Send it back');
    await w.see('Sent back. Tell Rhys');
    copied = '';
    await w.tap('Copy the link');
    await w.until(() => copied == rhys.url.split('?').first, 'the same link');
    await rhys.open(copied);
    expect(rhys.words, contains('Add a photo of the oil.'));
    await rhys.open('?p=finish');
    await rhys.send('finish', {'note': 'Here it is.', 'ok': 'yes', 'name': 'Rhys Morgan'}, photo: photo);

    await w.home();
    await w.fresh();
    await w.tap('The lift makes a loud noise');
    await w.tap('Check the work');
    await w.tap('Agree, close the job');
    await w.see('Completed');
    await rhys.open(copied);
    expect(rhys.words, contains('This job is closed'));
    await tenant.open(tenant.url);
    expect(tenant.words, contains('It is done'));
  });

  story('a manager closes the link, and a job given to somebody else closes it too', (w) async {
    var copied = '';
    final m = w.t.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(SystemChannels.platform, (c) async { if (c.method == 'Clipboard.setData') copied = '${(c.arguments as Map)['text']}'; return null; });
    addTearDown(() => m.setMockMethodCallHandler(SystemChannels.platform, null));
    final owen = await w.signedIn('owen');
    final j = owen.b.jobs.firstWhere((j) => j.status == 'approved' && j.who.k == 'user' && j.started == null && j.m['cert'] == null);
    await w.show(JobPage(j.id));
    await w.tap('Give it to someone else');
    await w.tap('Vendor');
    await w.tap('Upright Lifts');
    await w.tap('Give it to Upright Lifts');
    await w.see('Now send it to Upright Lifts');
    await w.tap('Copy the link');
    await w.until(() => copied.contains('/v/'), 'the link');
    final first = copied, v = Browser(w);
    await v.open(first);
    expect(v.words, contains(j.title));
    await w.fresh();
    await w.tap('They have not opened it yet', seconds: 3).catchError((_) => w.tap('They work through the link'));
    await w.tap('Close this link');
    await w.tap('Close it');
    await w.see('The link does not work any more');
    await v.open(first);
    expect(v.words, contains('This link has ended'));
    await w.tap('Send the link');
    await w.tap('Copy the link');
    await w.until(() => copied != first, 'a new link');
    await v.open(copied);
    expect(v.words, contains(j.title));
    await w.go(400);
    await w.tap('Give it to someone else');
    await w.tap('Maya Torres');
    await w.tap('Give it to Maya');
    await w.see('Maya has it now');
    await v.open(copied);
    expect(v.words, contains('Somebody else has this job now'));
  });
});
