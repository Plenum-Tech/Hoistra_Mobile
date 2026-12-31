# Going live with the phone app

Everything below is still to be done. Until then the app works only against the practice server on one laptop.

The order matters: server first, then the test app on real phones, then the stores. Steps 1 to 4 make the app usable on Android. Alerts on
a closed phone (step 5), the stores (step 6) and the iPhone (step 7) can follow later.

| Step | Who | Needs |
|---|---|---|
| 1. Put the server part in the code | developer | permission to push to Hoistra_CMMS |
| 2. Add the phone's tables | whoever looks after the database | the live database |
| 3. Switch it on and roll out | whoever runs the platform | the Container App |
| 4. Try it on real phones | facility manager, one or two technicians | one building |
| 5. Alerts on a closed phone | developer, whoever owns the Google account | a Firebase project |
| 6. Google Play | whoever may sign for the company | a company account, D-U-N-S number |
| 7. iPhone | developer with a Mac | Xcode, an Apple company account |

The production steps in order, for whoever runs the live platform (roll-out, read-only check, tables, switch, rollback), are in a separate file kept outside this repository. Where the two differ, that file is the newer one.

## 1. Put the server part in the code

In `Hoistra_CMMS`, these belong to the phone app:

- `backend/app/phone/` and `backend/tests_phone/` (new)
- `backend/app/main.py`: the last lines, which add the phone's addresses only when `CMMS_PHONE` is on, and every line with `phone_web`, which
  tells phones about changes made on the website and shows the app's facts there. With `CMMS_PHONE` off they do nothing.
- `frontend/js/phone.js` and `frontend/js/tags.js` (both new), and the changes in `frontend/index.html`, `frontend/css/app.css`, `frontend/css/v2.css` and in `api`, `core`, `data`, `forms`, `lists`,
  `orch`, `screens` and `ui` in `frontend/js/`: holds, checks, answers, questions and planned work on the website, work orders named with @, and the report of a finished one
- `backend/app/rules.py`: approving a ticket for a person or a team, not only for a vendor (`approve_request`), and an asset's barcode
- `backend/app/catalog.py`: the two sorts of work order, PPM and Adhoc (`wo_tag`), and "adhoc" as a word for reactive work
- `backend/app/store.py`, `backend/app/spec.py`, and one line in `backend/app/imports.py`: the asset's barcode. In `store.py` also what was written when a
  work order was finished (`one_wo`), with its test in `backend/tests/test_lists.py`
- `backend/app/vocab.py`: "Technician" as somebody who can sign off a job that needs no check
- `backend/pyproject.toml` and `backend/uv.lock`: `segno` (printed codes) and `cryptography` (proof for Google)

The other changes in that folder on 31 December 2026 are separate work on imports and registers: `registers.py`, `frontend/js/import.js`, the
three changed files in `backend/tests/`, `partC` in `core.js`, and parts of `imports.py`, `rules.py` and `main.py`. Those last four files have
to be committed in parts, or both pieces of work together.

Hoistra_CMMS is a public repository. The phone part holds no passwords or keys, but anybody can read it there.

## 2. Add the phone's tables

`backend/app/phone/schema.sql` makes a new schema, `cmms_phone`. It does not change, lock or point to any table of Hoistra, and it can be run
twice without harm. The CMMS signs in to the database with its own user. If somebody else runs the file, give that user the rights too:

```sql
GRANT USAGE ON SCHEMA cmms_phone TO <the CMMS user>;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA cmms_phone TO <the CMMS user>;
```

Run it on the test database first. To take the phone part away again: switch off `CMMS_PHONE`, then drop the schema. Dropping it deletes the
phone's own records for good (step answers, reasons, messages, handovers). The work orders themselves stay, because they are Hoistra's.

## 3. Switch it on and roll out

Settings of the Container App:

| Setting | Value | What happens without it |
|---|---|---|
| `CMMS_PHONE` | `true` | the phone's addresses do not exist |
| `CMMS_READ_ONLY` | `false` | people can sign in and look, but nothing is saved. Work waits on the phones. |
| `CMMS_PHONE_FIREBASE` | the text of the service file from step 5, as a secret | alerts are only in the list inside the app |
| `CMMS_PHONE_MIN_APP` | oldest version that may still be used, like `0.1.0` | nobody is asked to update |
| `CMMS_PHONE_NAME` | the name on the sign-in page | "Hoistra" |

**The first hour.** With both switches on, every active plan of every company on that database whose date is within the next 14 days gets a job
that waits for approval, and each manager gets one alert that says how many. Count those plans first, and tell the managers. Plans that are
overdue already are left alone.

`CMMS_READ_ONLY=false` counts for the whole CMMS, not only for the phone. From then on, both write to the live database. That is a decision
for whoever is responsible for the platform.

`AUTH_JWT_SECRET` must be set, as it is for the platform. Links sent to vendors, printed codes and renewed sign-ins depend on it. When it
changes, codes that hang on walls have to be printed again.

The CMMS is taken from its repository when the image is built (`CMMS_REF`, normally `main`), so step 1 has to be pushed first. After
`deploy/roll.sh`, open `https://<host>/cmms/api/phone/v1/hello`. It must say `"ok": true` and `"readOnly": false`.

## 4. Try it on real phones

Make the signing key first (step 6, point 2). Without it a trial version is signed with this laptop's test key, a later version cannot be put over it, and removing the app loses work that was not sent.

**The people.** Everybody signs in with their Hoistra account. What they see follows from it:

| On the phone | In Hoistra |
|---|---|
| Technician | the access role technician. **Hoistra does not have it yet, so nobody can be a technician on the live platform until it is added.** |
| Administrator | a platform administrator |
| Facility manager | the access roles property manager, portfolio management and facility manager |
| Front desk | everybody else |
| Only looking | the access roles consultant, viewer and vendor |

**Do this before the trial: add "Technician" to Hoistra's access roles.** It is one line in each of two files of Hoistra_Plenum:
`ACCESS_ROLES` in `svc-operations-intelligence/src/engines/auth/pages.py` and in `apps/frontend/src/logic/accessRoles.js`. The CMMS and the
app know the role already. Then invite technicians in Users & access with this role, the pages Maintenance, Assets and Compliance, and their
buildings.

A job title does not work instead (checked in the code on 31 December 2026). The CMMS can read one, but Hoistra's sign-in answer
(`/api/auth/me`) does not contain it, and the invitation form has no field for it. Such a person becomes "Front desk". The practice server
hides this, because it reads the title straight from its own database.

**The app.**

```sh
cd app
flutter build apk --release --flavor trial --target-platform android-arm64 --dart-define=HOISTRA_SERVER=https://<host>/cmms
```

Send the file to the phones and allow "install unknown apps" once. The address needs `/cmms` at the end, and `https`.

**What to try**, because it could not be tried on the laptop:

- a whole day with a basement in it: start with signal, work without, come back
- the camera, voice notes and scanning a printed code on an old phone and a new one
- a vendor link and a tenant code, opened on phones that do not have the app
- speaking a message instead of typing it. The laptop's test phone has no speech service.
- Ask Hoistra against the real assistant. The practice server has none.
- how long the first load takes in the largest building

## 5. Alerts on a closed phone

1. Make a Firebase project in the company's Google account. Add an Android app for each version: `ai.hoistra.app` (live) and
   `ai.hoistra.app.trial` (test).
2. For the server: Project settings, Service accounts, Generate new private key. The text of that file goes into `CMMS_PHONE_FIREBASE`, as a
   secret. It must never be put in the code.
3. For the app: four values from the same page, given when it is built. They are not secret.

```sh
--dart-define=FIREBASE_KEY=… --dart-define=FIREBASE_APP=… --dart-define=FIREBASE_SENDER=… --dart-define=FIREBASE_PROJECT=…
```

`FIREBASE_APP` is different for each version of the app. Then try it with the app swiped away: once with a normal job and once with a critical
one. The sender on the server is tested against stand-ins for Google, but no alert has ever gone through the real one.

## 6. Google Play

1. **Company account.** Google asks for a D-U-N-S number. It is free, but can take days or weeks, so ask for it first.
2. **The signing key.** Make it once, keep two copies in two safe places, and never put it in the code:

   ```sh
   keytool -genkey -v -keystore hoistra-upload.jks -keyalg RSA -keysize 4096 -validity 10000 -alias upload
   ```

   Then write `app/android/key.properties` (never commit it) with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`. Without that file
   the app is signed with the laptop's test key, and Google refuses it.
3. **The file for Google**, with the four Firebase values from step 5 added:

   ```sh
   flutter build appbundle --release --flavor live --dart-define=HOISTRA_SERVER=https://<host>/cmms
   ```

4. **What Google asks:** a page with the privacy policy, pictures of the app, what data is collected (name, email, photos, voice notes, which
   phone), and a sign-in for its testers. Give them an account with invented data.
5. Start with "Internal testing". It needs no review and works by link.

Two addresses in the app must be right before it goes to a store: `support@hoistra.ai` (Trouble signing in) must be a mailbox somebody reads,
and the store page in "Get the update" uses the name `ai.hoistra.app`. Both are in `app/lib/screens/start.dart`.

For every new version, raise two numbers together: `version` in `app/pubspec.yaml` and `Env.version` in `app/lib/core/env.dart`. When an old
version must stop, raise `CMMS_PHONE_MIN_APP`. Do that only when the new one is in the store.

## 7. iPhone

The app's code is the same, but no iPhone version has been built yet, because this laptop has no Xcode.

1. On a Mac with Xcode: `flutter precache --ios`, then `flutter create --platforms=ios --org ai.hoistra .` in `app/`. Set the name to
   `ai.hoistra.app`, and make the three versions (dev, trial, live) in Xcode.
2. In `ios/Runner/Info.plist`, say why the app needs the camera, the microphone, the photos and Face ID. Without these words the app is closed
   by the phone.
3. In Xcode, add "Push Notifications" and "Time Sensitive Notifications". Upload the Apple push key to Firebase.
4. An Apple company account (paid each year, and it needs the same D-U-N-S number). TestFlight first, the App Store after that.
5. Try everything from step 4 again. The camera, alerts, the lock and the safe for keys all work differently there.

## Left out on purpose

- Translating messages, private papers of a person, weekly working hours and "quiet for today"
- Sending while the app is closed. Work is sent when the app is open. If something waits, the phone reminds its owner after about an hour.
  Android decides the exact minute of such reminders, to save battery.
- Sending text messages from the server. The manager sends a vendor's link from their own phone.
- Actions by the assistant. It answers questions and changes nothing.
- Languages other than English
