# Petlee

A pet-care app for Android and iOS, built with Flutter. Accounts, pet data and Lost & found are saved online in Supabase. The AI (symptom checker, chat) runs only on the phone, with no AI cloud APIs.

- **Home:** your pet's avatar, wellness score, daily care, streak and diary
- **Health:** daily check-in (with who logged it), weight, medicines, vaccines, documents and reminders, with phone notifications scheduled on the device
- **Money:** spending by month and category, budget and emergency fund
- **Community:** lost & found shared with everyone (each post saves its spot on the map and opens in Google Maps; an optional photo, otherwise the pet's own avatar from its home page, shown on the map, the list and the post; call the poster, add a sighting, mark reunited), adoption, breeding partners, chat rooms and a QR pet tag
- **AI (on device):** symptom check, body map, first-aid guides and chat

Health content is first aid first: home care steps and generic medicine names, never doses. Food advice respects the pet's allergies.

Accounts use Supabase Auth (email and password; a forgotten password is reset with a code sent by email). Each account's data is kept on the phone and synced to the `user_stores` table, newest change wins. Every table has Row Level Security, so people can only read and change their own data; Lost & found reports, and their photos (private `lost-photos` bucket, each user uploads only into their own folder), can be read by everyone signed in.

Pet avatars (38 cartoon dogs, cats and bunnies) are not inside the app: after install it downloads the list (`avatars` table) and the pictures (public `avatars` storage bucket) once, keeps them on the phone, and checks for new ones each time it starts. The pictures and the list are in `supabase/avatars/`.

Walking companion (Settings > Walking companion, off until turned on): a pet that walks and plays around the app. Each companion is the walking version of an avatar (now the Beagle pup, the Beagle, the Golden Retriever and the Husky, and two cats: the British Shorthair and the Orange Tabby; a cat gets a cat first): the pet drawn side-on and cut into pieces, so its legs really walk and trot, and when it eats it lowers its head and neck into the bowl. You pick which one; its pieces are downloaded the first time it is shown.

## The on-device model

Everything the AI needs ships inside the app, in `assets/data/`:

| File | What it is |
|---|---|
| `model.json` | Symptom classifier: TF-IDF features (word 1–2 grams + character 3–5 grams) and logistic regression weights |
| `conditions.json` | 86 conditions with symptoms, home care, over-the-counter medicine names and prevention |
| `content.json` | First-aid guides, food safety list, emergency signs, reminders and other app content |

The Dart engine in `lib/engine/` loads these files at start-up and runs the model locally. `test/engine_test.dart` checks that the Dart engine gives the same results as the original Python model (260/260 cases).

## Run it

Requirements: Flutter 3.50+ (Dart 3.14+). For Android you need the Android SDK; for iOS you need Xcode.

```bash
flutter pub get
flutter test                    # engine, offline AI and every-screen smoke tests
flutter run                     # on a connected phone, emulator or simulator
```

The app connects to the Supabase project set in `lib/data/backend_config.dart` (project URL and publishable key, which are public). `integration_test/` has tests that run against it on a simulator:

```bash
flutter test integration_test/cloud_sync_test.dart -d <simulator id>
flutter test integration_test/lost_found_cloud_test.dart -d <simulator id>
flutter test integration_test/avatars_cloud_test.dart -d <simulator id>
```

## Build

```bash
flutter build apk --release     # Android → build/app/outputs/flutter-apk/app-release.apk
flutter build ios --simulator   # iOS simulator (a real iPhone needs an Apple developer account for signing)
```

The release APK is signed with the debug key by default. For the Play Store, set up your own release signing first.

## Project layout

```
android/ ios/ web/   platform projects
lib/
├── core/            theme, icons/, widgets, avatar/ (pet stickers and the walking companion), routes, formatting
├── data/            stores saved per account (repo, account, pets), Supabase connection (cloud, backend_config), app content
├── services/        phone features: location (walk_watch), reminders, bill and document readers
├── engine/          on-device symptom model, condition ranking and triage rules
├── features/        home, health, money, community, ai, account (each has its own store, tab and routes)
└── shell/           bottom tab bar
assets/
├── data/            model.json, conditions.json, content.json
└── fonts/           Bricolage Grotesque and Figtree (SIL Open Font License)
supabase/            backend: config.toml, migrations/ (tables, Row Level Security) and avatars/ (the avatar pictures and list, uploaded to the project)
test/                engine parity, offline AI, smoke and screenshot tests
integration_test/    real-app tests against the online Supabase project
```

### Backend (Supabase)

Database changes are SQL files in `supabase/migrations/`. To send new ones to the online project, put the access token and project ref in `supabase/.env.local` (never committed), then from this folder:

```bash
set -a && . supabase/.env.local && set +a
supabase db push --remote
```

New avatar pictures are uploaded the same way: `supabase storage cp --remote supabase/avatars/<file> ss:///avatars/<file>` (see `supabase/avatars/README.md`).

Features never import each other. They open each other's screens by route name (`lib/core/routes.dart`).

## Disclaimer

Petlee gives general guidance for pet owners. It does not diagnose.
