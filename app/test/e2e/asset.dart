import 'dart:async';

import 'phone.dart';

void main() => stories('asset', () {
  story('an asset stops and works again: its state, a ticket for it, and the manager hears', (w) async {
    final femi = await w.signedIn('femi');
    await w.tap('Assets');
    await w.tap('Name, tag or place');
    await w.type('Name, tag or place', 'gate');
    await w.tap('Yard gate motor');
    await w.tap('More');
    await w.tap('Change the state');
    await w.tap('Not working');
    await w.tap('Set to not working');
    await w.see('Say why.');
    await w.tap('It broke down');
    await w.tap('Set to not working');
    await w.home();
    await w.fresh();
    expect(femi.b.assets.firstWhere((a) => a.name == 'Yard gate motor').status, 'Out of service');
    final owen = await w.signedIn('owen');
    expect(owen.b.assets.firstWhere((a) => a.name == 'Yard gate motor').status, 'Out of service');
    expect(owen.b.alerts.any((a) => a.title.contains('Yard gate motor')), true, reason: owen.b.alerts.map((a) => a.title).join('; '));
  });

  story('a menu opened while the page still loads works after it has loaded', (w) async {
    final femi = await w.signedIn('femi');
    await w.tap('Assets');
    await w.tap('Name, tag or place');
    await w.type('Name, tag or place', 'gate');
    final answer = Completer<void>();
    femi.line.slow = ('/assets/', answer);
    await w.tap('Yard gate motor');
    await w.tap('More');
    expect(w.page(), isNot(contains('Installed')), reason: 'the rest of the page has not arrived yet');
    answer.complete();
    await w.go(1200);
    await w.tap('Change the state');
    await w.see('How is it now?');
  });

  story('a reading over its alert level raises a job by itself', (w) async {
    final owen = await w.signedIn('owen');
    final before = owen.b.jobs.where((j) => j.by.k == 'meter').length;
    await w.tap('Assets');
    await w.tap('Name, tag or place');
    await w.type('Name, tag or place', 'lift');
    await w.tap('Passenger lift 1');
    await w.tap('Lift 1 motor temperature');
    await w.tap('Add a reading');
    await w.tap('Save the reading');
    await w.see('Type the number on the meter.');
    await w.type('0', '86');
    await w.see('16 °C above normal');
    await w.tap('Save the reading');
    await w.home();
    await w.fresh();
    // One is open for this asset already, so the new reading goes to it and no second job is raised.
    expect(owen.b.jobs.where((j) => j.by.k == 'meter').length, before);
  });
});
