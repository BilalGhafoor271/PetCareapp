# PawPilot

A pet-care app for Android and iOS, built with Flutter. It works fully offline: the symptom checker runs on the phone, with no cloud APIs and no API keys.

- **Home:** your pet's avatar, wellness score, daily care, streak and diary
- **Health:** daily check-in (with who logged it), weight, medicines, vaccines, documents and reminders, with phone notifications scheduled on the device
- **Money:** spending by month and category, budget and emergency fund
- **Community:** lost & found (post, share, edit, mark reunited), adoption, breeding partners, chat rooms and a QR pet tag (other people's posts are labelled sample data)
- **AI (on device):** symptom check, body map, first-aid guides, food safety checker and chat

Health content is first aid first: home care steps and generic medicine names, never doses. Food advice respects the pet's allergies.

Accounts live only on the phone (password stored as a salted hash). Each account gets a recovery code at sign-up for a forgotten password.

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

Tap **Try the demo account** on the log-in screen to explore with sample pets.

## Build

```bash
flutter build apk --release     # Android → build/app/outputs/flutter-apk/app-release.apk
flutter build ios --simulator   # iOS simulator (a real iPhone needs an Apple developer account for signing)
```

The release APK is signed with the debug key by default. For the Play Store, set up your own release signing first.

## Project layout

```
lib/
├── core/       theme tokens, icons, widgets, animated pet avatar, routes, formatting
├── data/       on-device storage (per account), account and pets stores, app content
├── engine/     symptom model, condition ranking and triage rules
├── features/   home, health, money, community, ai, account (each has its own store, tab and routes)
└── shell/      bottom tab bar
assets/
├── data/       model.json, conditions.json, content.json
└── fonts/      Bricolage Grotesque and Figtree (SIL Open Font License)
test/           engine parity, offline AI, smoke and screenshot tests
```

Features never import each other. They open each other's screens by route name (`lib/core/routes.dart`).

## Disclaimer

PawPilot gives general guidance for pet owners. It does not diagnose.
