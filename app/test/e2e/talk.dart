import 'phone.dart';

void main() => stories('talk', () {
  story('two people write to each other, with a photo and a job in the message', (w) async {
    final maya = await w.signedIn('maya');
    await w.tap('Messages');
    await w.tap('People');
    await w.tap('Owen Blake');
    await w.type('Message Owen', 'The belt does not fit. Can we get the longer one?');
    await w.tap('Send');
    await w.see('The belt does not fit. Can we get the longer one?');
    await w.tap('Add a photo, a work order or an asset');
    await w.tap('Take a photo');
    await w.photo();
    await w.home();
    await w.fresh();
    expect(maya.b.acts, isEmpty);
    final owen = await w.signedIn('owen');
    expect(owen.b.talks.fold<int>(0, (n, t) => n + t.fresh), 3, reason: 'two new ones, and one of yesterday');
    await w.tap('Messages');
    await w.tap('People');
    await w.tap('Maya Torres');
    await w.see('The belt does not fit. Can we get the longer one?');
    await w.home();
    await w.fresh();
    expect(owen.b.talks.fold<int>(0, (n, t) => n + t.fresh), 0);
  });

  story('a work order named with @ opens for the other person: the job while it is open, the report when it is done', (w) async {
    final maya = await w.signedIn('maya');
    await w.tap('Messages');
    await w.tap('People');
    await w.tap('Owen Blake');
    await w.type('Message Owen', 'Can you look at @drips');
    await w.tap('Kitchen tap drips');
    await w.tap('Send');
    await w.see('Open the work order');
    final tap = maya.job('Kitchen tap drips');
    expect(maya.b.talks.expand((t) => t.messages).last.text, 'Can you look at @${tap.ref}');
    await w.home();
    await w.fresh();
    expect(maya.b.acts, isEmpty);

    final owen = await w.signedIn('owen');
    await w.tap('Messages');
    await w.tap('People');
    await w.tap('Maya Torres');
    await w.tap('Open the work order');
    await w.see('Kitchen tap, Level 2');
    await w.tap('Back');
    await w.tap('Add a photo, a work order or an asset');
    await w.tap('A work order');
    await w.type('Message Maya', 'It was like @lift stops');
    await w.tap('Lift stops between floors');
    await w.tap('Send');
    await w.see('Open the report');
    await w.home();
    await w.fresh();
    expect(owen.b.acts, isEmpty);

    await w.use(maya);
    await w.fresh();
    await w.tap('Messages');
    await w.tap('People');
    await w.tap('Owen Blake');
    await w.tap('Open the report');
    await w.see('Work order report');
    await w.see('Upright Lifts replaced the door contact on Level 2.');
  });

  story('a check stops a job: the technician asks, the manager allows it once, and it starts', (w) async {
    final owen = await w.signedIn('owen');
    await w.tap('Assets');
    await w.tap('Name, tag or place');
    await w.type('Name, tag or place', 'tap');
    await w.tap('Kitchen tap, Level 2');
    await w.tap('More');
    await w.tap('Change the state');
    await w.tap('Out of use');
    await w.type('A few words', 'The kitchen is closed.');
    await w.tap('Set to out of use');
    await w.home();
    await w.fresh();

    final maya = await w.signedIn('maya');
    await w.tap('Search');
    await w.type('Number, title, asset or place', 'drips');
    await w.tap('Kitchen tap drips');
    await w.tap('Start');
    await w.see('This job cannot start yet');
    await w.see('Kitchen tap, Level 2 is out of use');
    await w.tap('Ask Owen to allow it');
    await w.type('Write to Owen', 'The café next door still uses it. Can I start?');
    await w.tap('Send');
    await w.see('Owen has been asked');
    await w.tap('Back to My jobs');
    await w.fresh();

    await w.use(owen);
    await w.see('Somebody cannot start');
    await w.tap('Maya: can this start?');
    await w.see('The café next door still uses it. Can I start?');
    await w.tap('Allow it once');
    await w.see('Say why it may go on.');
    await w.type('Why is it safe to go ahead?', 'Yes, the water is still on there.');
    await w.tap('Allow it once');
    await w.home();
    await w.fresh();
    expect(owen.b.asks.where((a) => a.open), isEmpty);

    await w.use(maya);
    await w.tap('Search');
    await w.type('Number, title, asset or place', 'drips');
    await w.tap('Kitchen tap drips');
    await w.tap('Start');
    await w.until(() => maya.job('Kitchen tap drips').running, 'the timer');
  });
});
