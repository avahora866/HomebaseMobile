# Media filter dropdowns (mobile) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Media filter sheet becomes a short list of rows with summaries; each opens its own checklist; Fandom/Tags/Genre are searchable.

**Architecture:** Two pure helpers in `media_logic.dart`; `media_filter_sheet.dart` renders summary rows that open a second sheet per filter.

**Tech Stack:** Flutter, `provider`, `flutter_test`.

**Spec:** `/home/user/HomebaseWeb/docs/superpowers/specs/2026-12-11-media-filter-dropdowns-design.md`

## Global Constraints
- Filtering behaviour, `MediaFilters`, the badge count, Clear (keeps search) and Done are unchanged.
- Summary text exactly: `Any` / the single value / `N selected` — same as web.
- Theme from `lib/theme/app_theme.dart`. Checks: `flutter analyze` (no new issue kinds) and `flutter test`.
- Commit trailers: `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` and `Claude-Session: https://claude.ai/code/session_017m7noZVoaChz355R8J2bRC`.

## Review Focus
1. A value selected but hidden by the search stays selected.
2. The row summaries update live when a value is toggled in the nested sheet.
3. A label filter with no values shows "None yet" and doesn't open an empty list.
4. The search field's controller is disposed with its sheet.

---

### Task 1: Filter rows and per-filter sheets

**Files:**
- Modify: `lib/utils/media_logic.dart`, `test/media_logic_test.dart`, `lib/widgets/media_filter_sheet.dart`, `test/media_screen_test.dart`

**Interfaces:**
- `String filterSummary(Iterable<String> selected)` and `List<String> matchOptions(List<String> options, String query)` — same rules as web's `logic.ts`.

- [ ] **Step 1: Tests**: helper cases (as web); widget test — open Filters, the Fandom row shows `Any`; tap it, type `nar` in the search, only matching fandoms show; tick one, go back, row shows that fandom and the count text updates.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement**: main sheet = header (Filters, Clear, Done) + one `ListTile` per filter (`title: label`, `trailing: summary ›`); tapping opens a nested modal sheet (a `StatefulWidget` owning the search controller for label filters) with a `CheckboxListTile` list (option/label filters) or a single-choice list (Rating, Animation), reading/writing through `MediaProvider` via `Consumer` so summaries stay live.
- [ ] **Step 4: Verify** checks pass. **Step 5: Commit** `Turn the media filters into rows with searchable checklists`.
