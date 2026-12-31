# Hoistra on the phone

A Flutter app for technicians, managers and front-desk staff, on top of the Hoistra CMMS. It keeps the day's work on the phone,
works without a signal, and sends what was done when the signal is back.

- `app/` is the app (Android now, iPhone from the same code).
- `practice/` runs a practice server and database on this laptop, with invented data.
- `out/` holds the app file to install (`Hoistra-practice.apk`).
- The server part is not here. It is `../Hoistra_CMMS/backend/app/phone/`, with its tests in `../Hoistra_CMMS/backend/tests_phone/`.
- What it takes to go live is in [GOING-LIVE.md](GOING-LIVE.md).

## Try it

```sh
practice/server.sh start          # for the Android emulator on this laptop
practice/server.sh start --lan    # also for a real phone on the same Wi-Fi; it prints the address
practice/server.sh fresh          # the sample company again, with today's dates
practice/server.sh stop
```

Install `out/Hoistra-practice.apk` on an Android phone. The app starts with the emulator's address (`http://10.0.2.2:8730`). On a real
phone, change the server on the sign-in page to the address that `start --lan` printed.

| Sign in as | Who it is |
|---|---|
| `maya`, `femi`, `lena` | technicians |
| `owen` | facility manager |
| `grace` | front desk |
| `ines` | administrator |

Each is followed by `@practice.example`, with the password `practice-1234`. Never put real data on the practice server: with `--lan`,
everybody on the Wi-Fi can reach it, without encryption.

The bar at the bottom has five pages: Maintenance, Assets, ASK, Messages and Profile. Maintenance holds all work in three views: what waits for
you (*Needs you* for a manager, *My jobs* for a technician, *My tickets* for the front desk), *Planned*, and *Calendar*.

## The app and the website are one flow

Both work on the same records, so any step can happen on either side, and the next person hears about it on their phone.

| Step | On the website | In the app |
|---|---|---|
| Report something | Tickets, Add ticket | Ticket |
| Planned work comes up | by itself, 14 days before its date (or the plan's own number of days), as a job that waits for approval | the same job |
| Approve and give it to a person, team or vendor | Approve on the ticket or job | Maintenance, Needs you |
| See it on the day | Work orders, Calendar | Maintenance, My jobs or Calendar |
| Put it on hold, ask for a part, time or a person | shown on the job, answered there | the job |
| Do the steps | shown with reading, note, photo and warnings | the job |
| Check the finished work | Agree and complete, or Send back | Maintenance, Needs you |

- Every work order has one of two tags, in the app and on the website. **PPM**: it comes from a plan, or is saved as planned, statutory or
  inspection work. **Adhoc**: everything else, also a ticket and a reading over its alert level. The tag is worked out from the record, so
  Hoistra keeps its own values.
- A message can name a work order: type @ and its number, name, asset or building, and choose it. The name becomes a link with a card under it.
  A finished work order opens as its report, any other one as the job, or as the request while it waits for approval. The link always follows the
  work order as it stands now. On the website the same works in the updates of a work order; people write to each other only in the app. A number
  that is not on record, or belongs to a building the reader may not see, stays plain text.
- Work that renews a certificate is an ordinary PPM. Finishing it asks for the new certificate, a manager checks it, and its plan cannot be
  skipped or moved past the day the old certificate runs out.
- A planned job always waits for a manager. The one exception is a manager who presses "Do it now" on the plan in the app: that press is the approval.
- A planned job that was rejected does not come back until its date is moved or skipped.
- Plans that were already overdue on the day the phone part is switched on are left for people. Only dates from that day on come up by themselves.
- A scan knows codes linked in the app first, then "Barcode or QR code" on the asset's record, then the asset's tag. When several assets share a
  barcode, the app asks which one it is.
- Work brought in with Import data sends no alerts.

## Check it

```sh
cd app && flutter analyze && flutter test                 # the app's own rules
practice/e2e.sh                                           # whole days of work, tapped through the real app against real servers
practice/e2e.sh day signal                                # only these stories
```

Server tests, from `../Hoistra_CMMS/backend` with the practice database on:

```sh
CMMS_TEST_ADMIN_URL=postgresql://cmms:cmms-local-only@127.0.0.1:55433/cmms .venv/bin/python -m pytest tests_phone -q
```

`app/test/shots/` draws every page to a picture, light and dark and with large text.

## Make the app file

```sh
cd app
flutter build apk --release --flavor dev --target-platform android-arm64
```

There are three versions, and all three can be on one phone: `dev` (practice), `trial` (test server) and `live`. The last two need the
address of their server: `--dart-define=HOISTRA_SERVER=https://…`. Only `dev` may use an address without encryption.

## Where things are in the app

| Folder | What it does |
|---|---|
| `lib/core/desk.dart` | The heart: records from the server, this person's own work on top, and the list of what waits to be sent. |
| `lib/core/effects.dart` | What each action changes on the screen before the server has answered. |
| `lib/core/session.dart` | Signing in, several people on one phone, the lock, and asking for news. |
| `lib/ui/` | Colours, buttons, rows, pages. |
| `lib/screens/` | One folder for each part: work, tickets, plan, assets, chat, ai, manager. |

Three rules hold everywhere:

1. Work is written on the phone first, with the time it was done, and sent afterwards. Each action has a number, so the server saves it once.
2. What needs an answer from the server first (approving, giving a job to somebody) is refused without a signal, and says so.
3. What the server refuses is never thrown away. It waits under "Could not be saved" until the person has looked at it.

After a change in `lib/core/db.dart`, run `dart run build_runner build`.

## Things to know about this laptop

- **Disk.** Making an app file needs about 2 GB for a moment. Do not run the emulator at the same time.
- **Google's native kit (NDK)** is only partly installed, to save space. `path_provider_android` is therefore held at 2.2.23 in `pubspec.yaml`. With a full kit that line can go.
- **iPhone, web and some engine files** were taken out of the Flutter folder. `flutter precache` brings them back.
- **Android's code check (lint)** is off for release builds, because it needs Java 21 and this laptop has 17.
- **The emulator** `hoistra` has a data file made by hand, because the normal one wants 7 GB free.
