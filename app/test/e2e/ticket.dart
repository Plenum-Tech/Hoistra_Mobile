import 'dart:async';


import 'phone.dart';

void main() => stories('ticket', () {
  story('a ticket from the front desk: raised, approved, done, and the front desk hears it', (w) async {
    final grace = await w.signedIn('grace');
    await w.see('My tickets');
    await w.tap('Raise');
    await w.tap('Next');
    await w.see('Say or type what is wrong first.');
    final asks = w.camera.asks = Completer<void>();
    await w.tap('Add a photo');
    await w.go(200);
    w.t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive); // the phone asks: may Hoistra use the camera?
    await w.go(200);
    w.t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await w.go(200);
    asks.complete();
    w.camera.asks = null;
    await w.photo();
    await w.type('For example: the lights in the kitchen do not come on', 'The café fridge is warm and it smells. The milk is spoiled.');
    await w.tap('Next');
    await w.see('Check your ticket');
    await w.see('Café fridge');
    await w.see('Copperfield House');
    await w.tap('Send the ticket');
    await w.see('Your ticket is sent');
    await w.tap('Follow this ticket');
    await w.see('Waiting for approval');
    await w.home();
    await w.fresh();
    final t = grace.b.jobs.firstWhere((j) => j.say.startsWith('The café fridge'));
    expect((t.status, t.files.length), ('await', 1));

    final owen = await w.signedIn('owen');
    await w.tap(t.title);
    await w.see('The café fridge is warm and it smells. The milk is spoiled.');
    await w.tap('Approve');
    await w.tap('Technician');
    await w.tap('Maya Torres');
    await w.tap('Today');
    await w.type('Only if it helps', 'Please before lunch.');
    await w.tap('Approve');
    await w.see('Approved. Maya has it now');
    await w.home();
    await w.fresh();
    final o = owen.b.jobs.firstWhere((j) => j.say.startsWith('The café fridge'));
    expect((o.status, o.who.k), ('approved', 'user'));

    final maya = await w.signedIn('maya');
    await w.tap(t.title);
    await w.see('Please before lunch.');
    await w.tap('Start');
    await w.see('Café fridge is under warranty');
    await w.tap('Start the job');
    await w.until(() => maya.b.running != null, 'the timer');
    if (maya.b.running!.steps.isNotEmpty) await w.home();
    await w.fresh();

    await w.use(grace);
    await w.tap(t.title);
    await w.see('In progress');
    await w.tap('Add a message');
    await w.type('Write to this job', 'The key is at the front desk.');
    await w.tap('Send');
    await w.see('The key is at the front desk.');
    await w.home();
    await w.fresh();

    await w.use(maya);
    await w.until(() => maya.b.running!.messages.any((m) => m.text == 'The key is at the front desk.'), 'the message');
  });

  story('the manager asks first, then says no, and the reason reaches the person who asked', (w) async {
    final grace = await w.signedIn('grace');
    await w.tap('Raise');
    await w.type('For example: the lights in the kitchen do not come on', 'We would like a second coffee machine.');
    await w.tap('Next');
    await w.tap('Send the ticket');
    if (w.sees('Is it this one?')) await w.tap('No, send mine too');
    await w.see('Your ticket is sent');
    await w.tap('Close');
    await w.fresh();
    final title = grace.b.jobs.firstWhere((j) => j.say.contains('second coffee')).title;
    await w.signedIn('owen');
    await w.tap(title);
    await w.tap('Reject');
    await w.type('A short reason, in plain words', 'Machines are ordered by the office, not by us.');
    await w.tap('Reject and tell them');
    await w.home();
    await w.fresh();
    await w.use(grace);
    final j = grace.b.jobs.firstWhere((j) => j.say.contains('second coffee'));
    expect((j.status, j.why), ('rejected', 'Machines are ordered by the office, not by us.'));
    await w.tap(title);
    await w.see('Why it was rejected');
  });
});
