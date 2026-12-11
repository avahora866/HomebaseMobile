# HomebaseMobile Media screen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Media screen in HomebaseMobile with the same features as HomebaseWeb's Media tab — browse, search, filter, add, edit, rate, bump progress, Caught Up, delete — plus removing the Media Search job and linking Random Media results to the new detail screen; then a built APK for the user.

**Architecture:** Models parsed from `GET /media/types` and `GET /media/items`; pure Dart logic (filter, sort, label options, patch diff, rating steps) unit-tested; a `MediaProvider` (ChangeNotifier) caches types and per-type lists for the session; screens render generically from the type's field list.

**Tech Stack:** Flutter (Dart ^3.12), `provider`, `http` via `ApiService`, `url_launcher`, `flutter_test`.

**Spec:** `/home/user/Homebase/docs/superpowers/specs/2026-12-11-media-screens-design.md` (sections 2 and 4). Backend contract: `/home/user/Homebase/docs/superpowers/plans/2026-12-11-media-types-endpoint.md`, Task 2 Interfaces. HomebaseWeb's `src/media/logic.ts` (once built) implements the same rules — keep behaviour identical.

## Global Constraints

- Checks: `flutter analyze` (no new issues) and `flutter test`. Flutter SDK must be installed in the session (download from storage.googleapis.com is allowed).
- Base URL is `AppConfig.baseUrl`; all requests through `ApiService` (it adds the existing headers). Responses are `{'success', 'data'|'error', 'status'}`; the error text is `error['message']`, then `error['detail']`, then the raw error.
- Follow existing patterns: providers registered in `lib/main.dart` `MultiProvider`; screens in `lib/screens/`, widgets in `lib/widgets/`, models in `lib/models/`; colours/typography from `lib/theme/app_theme.dart` (`AppColors`, `AppTypography`); drawer entries in `lib/widgets/app_drawer.dart` (`DrawerDestination`).
- Bumping progress never changes status; floor 0, no upper cap. Ratings 0–5 in 0.5 steps, whole steps when `wholeStarsOnly`. List shows only `parentId == null`.
- "Waking Homebase up…" after 5 s of an unfinished first request; failure → error with Retry.
- Commit trailer lines: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` and `Claude-Session: https://claude.ai/code/session_017m7noZVoaChz355R8J2bRC`.

## Review Focus

1. **Adding `patch` to `ApiService` breaks every test fake that `implements ApiService`** (e.g. `_OfflineApi` in `test/provider_failures_test.dart`) — Task 1 updates them; the full `flutter test` run proves it.
2. **A quick save Homebase refuses rolls back** the shown value and shows the message (provider test in Task 2).
3. **PATCH bodies carry `null` for cleared fields and omit untouched ones** — `buildPatch` tests; `jsonEncode` keeps nulls.
4. **Items with null name / rating / logDate / labels** filter and sort without throwing.
5. **A slow response for a type the user has switched away from** doesn't overwrite a newer one (per-type request counter, provider test).

---

### Task 1: API patch, models and pure logic

**Files:**
- Modify: `lib/services/api_service.dart` (add `Future<Map<String, dynamic>> patch(String endpoint, Map<String, dynamic> body)`, same shape as `put`)
- Modify: every test fake implementing `ApiService` (`grep -rn "implements ApiService" test`) to add `patch`
- Create: `lib/models/media.dart`, `lib/utils/media_logic.dart`
- Test: `test/media_logic_test.dart`

**Interfaces:**
- Produces in `media.dart`:
  - `class MediaFieldInfo { final String key, label, input; factory MediaFieldInfo.fromJson(Map<String, dynamic>) }`
  - `class MediaTypeInfo { type, label, addBy, todoStatus, List<String> statuses, publicationStatuses, kinds, bool wholeStarsOnly, hasCaughtUp, String? parentKind, childKind, List<MediaFieldInfo> fields, readOnly, List<String> filters, sorts; factory fromJson; bool get hasProgress => fields.any((f) => f.key == 'currentProgress') }`
  - `class MediaItem { int id; String mediaType; Map<String, dynamic> raw; int? parentId; String? name, status; double? rating; int? total, currentProgress; bool? animated; String? logDate; List<MediaChild>? children; dynamic operator [](String key) => raw[key]; List<String> labels(String key); factory fromJson }` — generic field access by key via `raw`, typed getters for the ones logic needs.
  - `class MediaChild { int id; String? name, status; int? total, currentProgress; factory fromJson }`
  - `class MediaFilters { String search; Map<String, Set<String>> options; Map<String, Set<String>> labels; Object? minRating /* double | 'unrated' | null */; String animated /* all|animated|live */; MediaFilters.empty(); MediaFilters copyWith(...) }`
- Produces in `media_logic.dart` (same rules as the web plan's `logic.ts`):
  - `List<MediaItem> filterItems(List<MediaItem>, MediaFilters)`
  - `List<MediaItem> sortItems(List<MediaItem>, String sort)` — `name|rating|logDate`, nulls last, new list
  - `List<String> labelOptions(List<MediaItem>, String key)`
  - `Map<String, dynamic> buildPatch(MediaItem original, Map<String, dynamic> edited, List<MediaFieldInfo> fields)` — changed keys only; `''`/null → `null`; numbers as `int`; labels compared as sets
  - `List<double> ratingSteps(bool wholeStarsOnly)`
  - `int nextProgress(int? current, int delta)`
  - `String? errorMessage(Map<String, dynamic> response)` — message/detail/raw as in Global Constraints

- [ ] **Step 1: Write failing tests** `test/media_logic_test.dart` mirroring the web plan's Task 1 cases: top-level only; case-insensitive search; status any-of; fandom any-of excluding `[]` and missing; `minRating` 4 keeps 4/4.5 drops 3.5/null; `'unrated'`; animated `'live'`; AND; sorts with nulls last and no mutation; `labelOptions` distinct/sorted/ignores children; `buildPatch` (unchanged `{}`, cleared summary → `{'summary': null}`, reordered tags → `{}`, emptied tags → `{'tags': []}`, `'12'` → `{'total': 12}`, non-field key ignored); `ratingSteps`; `nextProgress(0,-1)==0`; `MediaTypeInfo.fromJson` on a sample `/media/types` entry (copy the FANFICTION row from the backend plan) gives `hasProgress == true` and statuses in order; `errorMessage` picks `message`.
- [ ] **Step 2: Run** `flutter test test/media_logic_test.dart` — FAIL.
- [ ] **Step 3: Implement** `patch`, update the fakes, models, logic.
- [ ] **Step 4: Run** `flutter analyze && flutter test` — PASS.
- [ ] **Step 5: Commit** `Add media models, filtering logic and ApiService.patch`.

### Task 2: MediaProvider

**Files:**
- Create: `lib/providers/media_provider.dart`
- Modify: `lib/main.dart` (register `ChangeNotifierProvider(create: (_) => MediaProvider())`)
- Test: `test/media_provider_test.dart`

**Interfaces:**
- Consumes: Task 1.
- Produces `class MediaProvider extends ChangeNotifier` (`MediaProvider({ApiService? api})`):
  - state: `List<MediaTypeInfo> types`, `String? selectedType`, `Map<String, List<MediaItem>> itemsByType`, `bool loading`, `bool waking`, `String? error`, `Map<String, MediaFilters> filtersByType`, `Map<String, String> sortByType`
  - `Future<void> loadTypes()`; `Future<void> selectType(String type, {bool force = false})` (loads list if not cached; `waking` after 5 s; stale-response guard)
  - `List<MediaItem> visibleItems()` (filtered + sorted for the selected type); `int topLevelCount()`
  - `void setFilters(MediaFilters)`, `void setSort(String)`
  - `Future<MediaItem> fetchItem(int id)`
  - `Future<String?> quickPatch(MediaItem item, Map<String, dynamic> patch)` — applies optimistically to the cached list, PATCHes, replaces with the response; on failure restores the old item and returns the message (null on success)
  - `Future<String?> caughtUp(MediaItem)`, `Future<String?> save(MediaItem, Map<String, dynamic> patch)` (no request when patch empty), `Future<(MediaItem?, String?)> create(String type, Map<String, dynamic> body)`, `Future<String?> delete(MediaItem)`
  - `@visibleForTesting void seedForTest({types, items})`
- [ ] **Step 1: Write failing tests** (fake `ApiService` like `_ManualApi` in `test/provider_failures_test.dart`): caching and `force`; `waking` after 5 s (`fake_async` or `tester`-free `Future.delayed` with a manual completer); stale response ignored; `quickPatch` success replaces item; `quickPatch` refusal restores the old rating and returns the message; `save` with `{}` makes no request; `delete` removes from cache; `create` appends and returns the item.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement.** **Step 4: Run** `flutter analyze && flutter test` — PASS.
- [ ] **Step 5: Commit** `Add MediaProvider caching media lists and edits`.

### Task 3: Media list screen, filters and add

**Files:**
- Create: `lib/screens/media_screen.dart`, `lib/widgets/media_filter_sheet.dart`, `lib/widgets/media_add_sheet.dart`
- Modify: `lib/widgets/app_drawer.dart` (new `DrawerDestination.media`, "Media" item after Project Tracker) and wherever destinations are routed (`lib/screens/home_screen.dart` and the other screens passing drawer callbacks — follow how `projectTracker` is wired)
- Test: `test/media_screen_test.dart`

Behaviour (spec §2 List, §4): scrollable chip row of types; search field; "Filters" button with a count badge opening `media_filter_sheet` (option chips from the type's option lists; label chips from `labelOptions`; rating choice Any/Unrated/≥ steps; animated All/Animated/Live; Clear); sort menu from `sorts`; "N of M"; `ListView.builder` rows (name, status, rating stars, `progress/total` when `hasProgress`); pull-to-refresh → `selectType(type, force: true)`; loading / waking / error+Retry; FAB "Add" → `media_add_sheet` (the `addBy` field, Status defaulting to `todoStatus`; on success open the detail screen with the "filled in by the next weekly update" note; on error show the message in the sheet). Row tap → detail screen (Task 4; in this task push a placeholder route that Task 4 replaces).

- [ ] **Step 1: Write widget tests** with `seedForTest`: rows show only top-level items; typing in search narrows the list; applying a status filter in the sheet updates the count text "1 of 2"; an error state shows Retry.
- [ ] **Step 2: Implement.** **Step 3: Run** `flutter analyze && flutter test` — PASS.
- [ ] **Step 4: Commit** `Add the Media screen with search, filters and add`.

### Task 4: Detail screen and edit form

**Files:**
- Create: `lib/screens/media_detail_screen.dart`, `lib/screens/media_edit_screen.dart`, `lib/widgets/media_rating_stars.dart`, `lib/widgets/media_progress_control.dart`
- Modify: `lib/screens/media_screen.dart` (row tap → detail)
- Test: `test/media_detail_test.dart`

Behaviour (spec §2 Detail, Edit; §4): opens with the cached item, then `fetchItem` for children. Top: name, status chip (tap → bottom sheet of statuses → `quickPatch`), rating stars (tap → `quickPatch`; tap current value → null), and — when `hasProgress` — a thumb-sized `media_progress_control` (`−` / number tap-to-type / `+` → `quickPatch` with `nextProgress`). "Caught up" button when `hasCaughtUp`. Then every `fields` and `readOnly` entry ("—" when empty; links via `url_launcher`; labels as chips). Children list when `childKind`, tapping pushes another detail screen. App-bar actions Edit and Delete (confirm dialog naming the children count). Refusals show a SnackBar with the message. `media_edit_screen`: one input per field by `input` (text/url `TextField`, longtext multi-line, number with digits-only keyboard, date picker, `Switch`, stars, option dropdown with "None", labels as chips + add field suggesting `labelOptions`); Save → `provider.save(item, buildPatch(...))`; on error stay and show the message.

- [ ] **Step 1: Write widget tests**: `+` on progress 3 shows 4 and sends `{'currentProgress': 4}` without a `status` key; `−` at 0 stays 0 and sends nothing; a refused rating save restores the old stars and shows the message; types without progress don't show the control; Delete with 2 children shows "2" in the confirmation.
- [ ] **Step 2: Implement.** **Step 3: Run** `flutter analyze && flutter test` — PASS.
- [ ] **Step 4: Commit** `Add media detail and edit screens`.

### Task 5: Remove Media Search, link Random Media, docs, APK

**Files:**
- Modify: `lib/config/job_registry.dart` (delete the `media_search` job), `lib/screens/job_detail_screen.dart` (drop the `MediaSearchResults` branch and import)
- Delete: `lib/widgets/media_search_results.dart`, `test/media_search_test.dart` (if nothing else uses them — check with grep)
- Modify: `lib/widgets/media_result_card.dart` — when the result's `media['id']` is present, an "Open" action pushing `MediaDetailScreen` for it (fetch via `MediaProvider.fetchItem`); drop the "Notion" link row (`notionUrl` is always empty now)
- Modify: `README.md` (Media screen in the feature list; Media Search job removed)
- Test: extend `test/widget_test.dart` or add a small test that the job registry has no `media_search` and that `MediaResultCard` shows "Open" when `id` is set.

- [ ] **Step 1: Write the tests.** **Step 2: Implement.** **Step 3: Run** `flutter analyze && flutter test` — PASS.
- [ ] **Step 4: Commit** `Remove the Media Search job and open Random Media picks in the Media screen`.
- [ ] **Step 5: Build the APK** — `flutter build apk --release` needs the Android SDK (download host `dl.google.com`, not allowed in this session today) and the user's signing key (`android/key.properties`, not in the repo). The controller handles this step, not the implementer: it either gets the host allowed and builds a debug APK (`flutter build apk --debug`), or hands the user the command to build the signed release locally.
