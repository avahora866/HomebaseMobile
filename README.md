# Homebase Mobile

A Flutter (Android) client for [Homebase](https://github.com/avahora866/Homebase) — a personal,
single-user app for triggering server endpoint jobs (random media picks, Zettelkasten
trunk notes) and for the budget, net worth, project tracker and learning path
sections, plus a **Media screen** for your media library: browse the 8 media types with search,
filters and sort; add items by link, ISBN or name; edit them, rate, bump progress, mark "Caught up"
or delete; and manage seasons/issues. Fanfiction, web novels and manga can be parked as Waiting: the
list shows how close each is to 50 chapters, and once Homebase marks them Ready they get a count on the
type chip, a banner and the top of the list. Random Media picks open straight into the Media screen.
This replaces the old `job_runner_mobile` app. The app only ever talks to the production Homebase
server — there's no dev/local environment to switch between.

Visual design: the **modernist** system from the Job Runner Mobile Redesign handoff — flat,
architectural, set in Archivo, a single green accent (`#178A4F`) on paper, strong 2px dividers,
rounded corners on every card, field and result surface.

# Build command
flutter build apk

(`.env` is bundled as an asset, so no `--dart-define` is needed; nothing reads dart-defines.)

Release builds are signed with the permanent release key — set it up once per machine (see
[Release signing](#3-release-signing)) or the build stops and tells you what's missing.
---

## Setup

### 1. Secrets

Copy `.env.example` to `.env` and fill in the real values:

```bash
cp .env.example .env
```

- `X_INTERNAL_HEADER` — sent as `X-Internal-Header` on every request.
- `GAS_SECRET` — secret for the external Google Apps Script Zettelkasten endpoint (Random Trunk job).

`.env` is gitignored and bundled as an app asset via `flutter_dotenv`, so once it's set up you don't
need to pass anything on the command line.

### 2. Install & run

```bash
flutter pub get
flutter run
```

### 3. Release signing

Every release APK must be signed with the **same** key — Android refuses to install an update signed
with a different one, so you'd have to uninstall first. Flutter's default debug key is generated per
machine, which is why a build from a new computer (or a fresh cloud session) wouldn't install over
the app. The release build therefore uses one permanent key, kept out of the repo:

1. **Create the keystore once** — outside the repo, with a JDK's `keytool` (Android Studio bundles
   one in `jbr/bin`). It asks for a password and a name; the name is just a label.

   ```bash
   keytool -genkeypair -v -keystore ~/homebase-release.jks -alias homebase \
     -keyalg RSA -keysize 2048 -validity 10000
   ```

   On Windows (PowerShell): `keytool -genkeypair -v -keystore $env:USERPROFILE\homebase-release.jks -alias homebase -keyalg RSA -keysize 2048 -validity 10000`

2. **Point the build at it** — copy `android/key.properties.example` to `android/key.properties`
   and fill in the keystore's path and password (`storePassword` and `keyPassword` are the same
   unless you chose otherwise). `key.properties` and keystore files are gitignored; never commit
   them — this repo is public.

3. **Back both up** — the `.jks` file and its password, e.g. in your password manager. Lose them and
   the next build can't update the installed app (you'd uninstall once and switch to a new key).

4. **Switch over once** — the copy already on your phone was signed with a debug key, so uninstall it
   before installing the first release-key build. After that, every new APK installs over the top.
   Nothing is lost: the app keeps everything on the server (only `.env` is bundled, at build time).

`flutter build apk` then signs with that key; check with
`apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk` (in the Android SDK's
`build-tools`) — the SHA-256 digest should be the same on every build. A release build without
`android/key.properties` fails on purpose; `flutter build apk --debug` still works for a quick test.

---

## 📁 Project structure

```
lib/
├── main.dart                        # Entry point
├── config/
│   ├── app_config.dart              # ✏️ Prod base URL, GAS url/secret
│   └── job_registry.dart            # ✏️ Add your jobs/endpoints here
├── models/
│   ├── budget.dart                  # Monthly summary + transaction models
│   ├── job.dart                     # Job data model
│   ├── job_param.dart               # Job parameter model
│   ├── learning.dart                # Learning Path fields/specialisations/topics + rating helpers
│   ├── net_worth.dart               # Net worth account/category/summary models
│   ├── project.dart                 # Project tracker projects + categories
│   └── task.dart                    # Project tracker tasks + subtasks
├── providers/
│   ├── budget_provider.dart         # Budget month/filter/sort state (read-only)
│   ├── job_provider.dart            # Job running logic, param option fetching
│   ├── learning_provider.dart       # Learning Path fields + cached specialisations, all writes
│   ├── net_worth_provider.dart      # Net worth accounts + add/edit/delete
│   └── project_provider.dart        # Projects, categories and per-project task cache, all writes
├── services/
│   └── api_service.dart             # HTTP client wrapper
├── theme/
│   └── app_theme.dart               # Modernist design tokens (colors, type, spacing, radius)
├── utils/
│   └── formatting.dart              # GBP formatting
├── screens/
│   ├── home_screen.dart             # Job list, search, category chips, drawer
│   ├── job_detail_screen.dart       # Run a job, view results
│   ├── budget_screen.dart           # Finance → Budget (read-only)
│   ├── net_worth_screen.dart        # Finance → Net Worth (add/edit/delete)
│   ├── project_tracker_screen.dart  # Project Tracker → project list by category/status
│   ├── project_detail_screen.dart   # Project Tracker → one project's tasks (add/edit/delete)
│   ├── fanfiction_chapters_screen.dart # Chapter list for a fanfiction pick (see Known limitations)
│   ├── learning_path_screen.dart    # Learning Path → fields overview (with each field's Active list)
│   ├── specialisation_screen.dart   # Learning Path → one specialisation's topic tree
│   ├── topic_detail_screen.dart     # Learning Path → one topic (rate, subtopics, prereqs, logs, links)
│   └── settings_screen.dart         # About / server info
└── widgets/                         # Job card, param form, result cards, etc.
```

The drawer groups the two finance screens under a **Finance** parent: **Budget** (read-only
month summary + transactions) and **Net Worth** (the hand-maintained balances behind
`finance/networth`, fully editable from the phone).

**Learning Path** mirrors HomebaseWeb's section on the same `/learning/**` endpoints: fields →
specialisations → nested topics with 1–5 confidence ratings. Only leaf topics are rated by hand
(tap a dot; tap it again to clear); anything with subtopics shows the server's derived average,
read-only. Prerequisites, logs, suggested order, project links and subtopic nesting appear only
where the field's capabilities allow them, and the server enforces the same rules. On a topic,
tapping a subtopic or any ancestor in the breadcrumb switches topics in place, so Back always
returns to the tree.

## ✏️ The two files you'll usually touch

### `lib/config/app_config.dart` — the production URL

```dart
static const String baseUrl = 'https://job-runner-3sjl.onrender.com'; // 👈 update if Homebase moves
```

### `lib/config/job_registry.dart` — add a job

```dart
Job(
  id: 'job_unique_id',
  name: 'Human Readable Name',
  description: 'What this endpoint does.',
  endpoint: '/your-domain/your-endpoint',
  method: 'GET', // GET | POST | PUT | DELETE
  category: JobCategory.cs,
),
```

Jobs are grouped on the home screen by `JobCategory` (`media`, `cs`) in
declaration order.

## Tests

```bash
cp .env.example .env   # pubspec.yaml lists .env as an asset; the build fails if it's missing
flutter test
flutter analyze
```

The tests are unit and widget tests with no network. `BudgetProvider` and `ProjectProvider` take an
optional `ApiService`, so tests can substitute a fake one.

## Known limitations

- **Secrets in the APK.** `.env` is bundled as a plain asset, so `X_INTERNAL_HEADER` and `GAS_SECRET`
  can be read by anyone who has the APK. The Homebase server doesn't check `X-Internal-Header` at
  all, so it doesn't protect anything there either.
- Production only: the base URL is a constant in `app_config.dart`; there's no local/dev switch.
- Budget is read-only on the phone (no notes, tags or statement upload; use HomebaseWeb).
- HTTP requests have no timeout, so a hung connection leaves a screen loading until the OS gives up.
- The fanfiction chapter list (`FanfictionChaptersScreen`) is only reachable when the server sends a
  `chapters` list with a pick, which it currently never does — the screen is not reachable yet.
- `flutter_markdown` is discontinued upstream; it still works but gets no updates.
