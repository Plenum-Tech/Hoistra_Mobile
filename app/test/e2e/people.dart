import 'phone.dart';

void main() => stories('people', () {
  story('a certificate that ran out stops a job; the new card is agreed, and the job starts', (w) async {
    final maya = await w.signedIn('maya');
    await w.tap('Search');
    await w.type('Number, title, asset or place', 'gas');
    await w.tap('Gas meter room: tightness test');
    await w.tap('Start');
    await w.see('This job cannot start yet');
    await w.see('Your gas card ran out');
    await w.tap('I have a new card');
    await w.tap('Send to Owen');
    await w.tap('All four corners in the picture');
    await w.photo();
    await w.type('Card number', 'ACS-90001');
    await w.tap('Choose the day');
    await w.tap('Choose');
    await w.tap('Send to Owen');
    await w.home();
    await w.fresh();
    expect(maya.b.cards.where((c) => c.check == 'waiting').length, 1);

    final owen = await w.signedIn('owen');
    await w.tap(' from Maya', part: true);
    await w.see('ACS-90001');
    await w.tap('Agree');
    await w.home();
    await w.fresh();
    expect(owen.b.cards.where((c) => c.check == 'waiting'), isEmpty);

    await w.use(maya);
    await w.tap('Search');
    await w.type('Number, title, asset or place', 'gas');
    await w.tap('Gas meter room: tightness test');
    await w.tap('Start');
    await w.until(() => maya.job('Gas meter room').running, 'the timer');
  });

  story('the shift goes to a colleague, with a job and a note', (w) async {
    final maya = await w.signedIn('maya');
    await w.tap('Profile');
    await w.tap('Hand over the shift');
    await w.tap('Lena Fischer');
    await w.type('For example: the ladder is in the plant room', 'The keys are in the drawer.');
    await w.tap('Hand over');
    await w.see('Lena has your handover');
    await w.tap('End my shift');
    await w.fresh();
    await w.until(() => maya.b.acts.isEmpty, 'the handover to be sent');
    final lena = await w.signedIn('lena');
    await w.tap('Maya Torres handed the shift over to you');
    await w.see('The keys are in the drawer.');
    await w.tap('I have read it');
    await w.fresh();
    expect(lena.b.of('handovers').values.every((h) => str(h['seen']).isNotEmpty), true);
  });

  story('Hoistra AI shows today from the phone, and says plainly when it is not connected', (w) async {
    await w.signedIn('femi');
    await w.tap('ASK');
    await w.go(600);
    await w.shot('e2e-ai');
    await w.type('Ask about your buildings', 'What is open at Harrow Mill?');
    await w.tap('Send');
    await w.see('Your records are all here, so search them, or ask a person.');
  });
});
