import 'phone.dart';

void main() => stories('signal', () {
  story('a whole job without signal, with the phone switched off in the middle, arrives once', (w) async {
    final maya = await w.signedIn('maya');
    await w.see('Chiller 2 trips on high pressure');
    maya.line.cut = true;
    await w.fresh();
    await w.see('No signal');
    await w.tap('Start');
    await w.tap('Start the job');
    await w.tap('Locked off and tested dead');
    await w.tap('Next step');
    await w.tap('No');
    await w.tap('Next step');
    await w.type('0', '15');
    await w.tap('Next step');
    // The battery is empty: only what is stored on the phone is left.
    await w.start(maya);
    await w.see('Chiller 2 trips on high pressure');
    await w.see('No signal');
    expect((maya.job('Chiller 2').stepsDone, maya.job('Chiller 2').running), (3, true));
    await w.tap('Continue');
    await w.see('Condenser fan and guard');
    await w.tap('Pass');
    await w.tap('Next step');
    await w.tap('It was not needed');
    await w.tap('Next step');
    await w.tap('Take a photo');
    await w.photo();
    await w.tap('Next step');
    await w.sign();
    await w.tap('Finish the steps');
    await w.tap('Next');
    await w.tap('Tested, works');
    await w.tap('Next');
    await w.tap('Yes', which: 0);
    await w.tap('Finish');
    await w.see('It is sent when the signal is back.');
    await w.tap('Back to My jobs');
    await w.start(maya);
    await w.see('waiting to send');
    await w.tap('See');
    await w.see('What still works');
    expect(maya.line.sent, isEmpty);
    maya.line.cut = false;
    await w.tap('Send now');
    await w.see('Everything is sent', seconds: 20);
    final j = maya.job('Chiller 2');
    expect((j.status, j.stepsDone, j.finish != null), ('check', 7, true));
    expect(maya.b.refused, isEmpty);
  });

  story('the answer of the server is lost every time, and nothing happens twice', (w) async {
    final maya = await w.signedIn('maya');
    await w.tap('Ticket');
    await w.tap('Add a photo');
    await w.photo();
    await w.type('What is wrong', 'The handrail on the stairs is loose.');
    maya.line.lose = 4;
    await w.tap('Next');
    await w.tap('Send the ticket');
    if (w.sees('Is it this one?')) await w.tap('No, send mine too');
    for (var i = 0; i < 12 && (maya.b.waiting.isNotEmpty || maya.b.filesWaiting.isNotEmpty); i++) {
      await w.fresh();
    }
    expect(maya.line.lose, 0, reason: 'four answers were lost');
    expect((maya.b.waiting.length, maya.b.filesWaiting.length, maya.b.refused.length), (0, 0, 0));
    final L = maya.b.jobs.where((j) => j.say.contains('handrail')).toList();
    expect(L.length, 1);
    expect(L.single.files.length, 1);
    final owen = await w.signedIn('owen');
    expect(owen.b.jobs.where((j) => j.say.contains('handrail')).length, 1);
  });

  story('the manager gives the job away while the technician works on it without signal', (w) async {
    final maya = await w.signedIn('maya');
    await w.see('Lobby door does not latch');
    maya.line.cut = true;

    await w.signedIn('owen');
    await w.tap('Search');
    await w.type('Number, title, asset or place', 'latch');
    await w.tap('Lobby door does not latch');
    await w.tap('Give it to someone else');
    await w.tap('Femi Adeyemi');
    await w.type('For example: Maya is at Harrow Mill today', 'Femi is on Level 3 already.');
    await w.tap('Give it to Femi');
    await w.home();
    await w.fresh();

    await w.start(maya);
    await w.tap('Lobby door does not latch');
    await w.tap('Start');
    await w.until(() => maya.job('Lobby door').running, 'the timer');
    maya.line.cut = false;
    await w.home();
    await w.fresh();
    if (maya.b.refused.isEmpty) fail('acts ${maya.b.acts.map((a) => '${a.kind} ${a.state} ${a.said}').join('; ')} sent ${maya.line.sent} job ${maya.job('Lobby door').m['who']} ${maya.job('Lobby door').status} ${maya.job('Lobby door').timer}');
    await w.see('could not be saved');
    await w.tap('See why');
    await w.see('Femi');
    await w.tap('Let it go');
    await w.tap('Let it go');
    await w.see('Everything is sent');
    expect((maya.job('Lobby door').running, maya.b.refused.length), (false, 0));
  });
});
