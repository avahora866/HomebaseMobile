# YouTube screen (mobile) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A YouTube screen in the drawer that shows playlists and their videos (no upload).

**Architecture:** `lib/models/youtube.dart` (models), `lib/utils/youtube_logic.dart` (pure filtering/sorting/formatting, unit-tested), `lib/providers/youtube_provider.dart` (ChangeNotifier using `ApiService`, mockable like `MediaProvider`), screens `youtube_screen.dart` (playlist list), `youtube_playlist_screen.dart`, `youtube_video_screen.dart`. Registered in `main.dart` and the drawer after Media.

**Tech Stack:** Flutter, provider, url_launcher (already a dependency), flutter_test.

**Spec:** Homebase repo `docs/superpowers/specs/2026-12-16-youtube-design.md`.

## Global Constraints

- Same endpoints, Watch Later id, length buckets, filters, sorts and formats as the web plan (`HomebaseWeb/docs/superpowers/plans/2026-12-16-youtube-tab.md`, Global Constraints) — duplicated here: Short `< 10` min, Medium `10–30` inclusive, Long `> 30`; null duration matches only Any; Topic limited to the chosen Area; choosing Area/Topic hides non-Zettle playlists; search on `displayTitle`; video search on title or channel; sorts title A–Z and length shortest first, default playlist order; `formatDuration(3723)` = `1:02:03`, `formatDuration(65)` = `1:05`, null = `—`; `formatCount(1200)` = `1.2K`, `3400000` = `3.4M`.
- No upload on mobile.
- Links open with `launchUrl(uri, mode: LaunchMode.externalApplication)` (the YouTube app when installed).
- Never commit the placeholder `.env`; run `git checkout -q pubspec.lock` after flutter commands. `flutter analyze` may only add one "material.dart is deprecated" info per new file.

## Review Focus

1. Opening a second playlist while the first loads → the screen shows the second's videos only (Task 1).
2. 503 (YouTube not set up) → the list still shows Watch Later and the message (Task 1/2).
3. Pull-to-refresh failing → keeps the old list and shows the error (Task 1).
4. Random pick with nothing matching the filters → disabled (Task 2).
5. A video with no thumbnail or duration → the row still renders (Task 2).

---

### Task 1: Models, logic and provider

**Files:**
- Create: `lib/models/youtube.dart`, `lib/utils/youtube_logic.dart`, `lib/providers/youtube_provider.dart`
- Modify: `lib/main.dart` (register `YouTubeProvider`)
- Test: `test/youtube_logic_test.dart`, `test/youtube_provider_test.dart`

**Interfaces:**
- Produces: `YouTubePlaylist.fromJson` (fields as the web `Playlist`), `YouTubeVideo.fromJson` (fields as the web `Video`), `PlaylistVideos(videos, missing)`; logic functions `areasOf`, `topicsOf`, `filterPlaylists(list, {search, area, topic})`, `filterVideos(list, {search, length})` with `enum VideoLength { any, short, medium, long }`, `sortVideos(list, VideoSort)` with `enum VideoSort { playlist, title, length }`, `formatDuration(int?)`, `formatCount(int?)`.
- `YouTubeProvider({ApiService? api})`: `List<YouTubePlaylist>? playlists`, `String? playlistsError`, `bool playlistsLoading`, `Future<void> loadPlaylists({bool refresh = false})`, `Map<String, PlaylistVideos> videosById`, `String? videosError`, `bool videosLoading`, `Future<void> openPlaylist(String id, {bool refresh = false})`, `String? selectedId`. Endpoints get `?refresh=true` when refreshing. Errors via the same `errorMessage()` helper `MediaProvider` uses.

- [ ] **Step 1: Failing tests** — logic boundaries as in Global Constraints; provider with a fake `ApiService` (pattern: `test/media_provider_test.dart` `_FakeApi`): loads playlists; refresh hits `/youtube/playlists?refresh=true`; a failed refresh keeps the old list and sets `playlistsError`; a slow `openPlaylist('a')` finishing after `openPlaylist('b')` doesn't overwrite or reselect.
- [ ] **Step 2:** `flutter test test/youtube_logic_test.dart test/youtube_provider_test.dart` → FAIL.
- [ ] **Step 3:** Implement; register the provider.
- [ ] **Step 4:** Same command → PASS.
- [ ] **Step 5: Commit** — `git commit -m "Add YouTube models, logic and provider"`

---

### Task 2: Screens and drawer entry

**Files:**
- Create: `lib/screens/youtube_screen.dart`, `lib/screens/youtube_playlist_screen.dart`, `lib/screens/youtube_video_screen.dart`
- Modify: `lib/widgets/app_drawer.dart` (a "YouTube" entry after Media, `onYouTube` callback), `lib/screens/home_screen.dart` (`_openYouTube` pushing `YouTubeScreen` with `slideRoute`)
- Test: `test/youtube_screen_test.dart`

- [ ] **Step 1: Failing widget tests** — the list shows Watch Later first and a Zettle playlist's display title; picking an Area narrows the list; tapping a playlist opens its screen with "N of M"; the Length filter narrows the videos; Random pick is disabled when nothing matches; a 503 shows the message with Watch Later still listed.
- [ ] **Step 2: Build screens** in the style of `media_screen.dart` (header with back arrow, `AppColors`/`AppTypography`):
  - list: search field, Area/Topic rows opening a single-choice bottom sheet (Topic disabled until an Area is set, reset when Area changes), Clear, cards (thumbnail via `Image.network` with a placeholder on error, displayTitle, "N videos"), pull-to-refresh;
  - playlist: search, Length and Sort popup menus, "N of M" (+ "· K unavailable"), Random pick (opens the video screen) and Open random (launches the url) as icon buttons, rows (thumbnail, title, channel · length), pull-to-refresh;
  - video: thumbnail, title, channel, views, likes, length, published date, description, "Open on YouTube".
- [ ] **Step 3: Drawer wiring.**
- [ ] **Step 4:** `flutter test` (all) and `flutter analyze` → pass with no new non-deprecation issues; `git checkout -q pubspec.lock`.
- [ ] **Step 5: Commit** — `git commit -m "Add the YouTube screen"`
