# Product Requirements Document (PRD)

**Project Name:** ChooseThere
**Feature:** Restaurant Experience — Imagery, Portuguese Taxonomy, List CRUD
**Version:** 1.0
**Date:** 2026-07-28
**Status:** Approved (plan reviewed and accepted by product owner)

---

## Prompt Context

### Original User Prompt

> "I need verify on project, There are three things I need to address regarding the project. First, I lack images of the restaurants and their respective dishes—since I don't have a backend for that—yet I want to create a positive impression and give users a clear idea of what the food and the restaurant are like. Second, the restaurant type filters are a mix of English and Portuguese; they should be in Portuguese only. Also, I need to limit the list to no more than 10 tags, as too many options can overwhelm users. Finally, the main list displays all restaurants as if they have photos, even though not all of them do; furthermore, I am currently unable to modify the list—neither deleting nor adding restaurants."

### Enriched Prompt

Three problems, one root cause: a bundled, read-only, 115-restaurant São Paulo catalog with no backend and no image source. Solve all three with backend-free, on-device techniques: (1) a generated visual identity per cuisine plus opportunistic Apple Look Around photos in place of unreliable OpenGraph scraping; (2) a single canonical Portuguese cuisine taxonomy (10 cases, verified 1:1 against all seed data) replacing 45 bilingual free-text tags; (3) full local create/edit/delete on restaurants, with the list adapting its layout when no photo exists instead of always reserving image space.

### Codebase Context

| Attribute             | Value                                                                                                         |
| --------------------- | ------------------------------------------------------------------------------------------------------------- |
| Stack                 | iOS native app                                                                                                |
| Language(s)           | Swift 5 (approachable concurrency, default actor isolation = MainActor)                                       |
| Framework(s)          | SwiftUI, SwiftData, MapKit                                                                                    |
| Package Manager       | Swift Package Manager (only dep: airbnb/lottie-ios)                                                           |
| Test Framework        | XCTest (19 files), 1 swift-testing file                                                                       |
| Relevant Entry Points | `ChooseThereApp.swift`, `Presentation/Views/RestaurantListView.swift`, `Data/Services/RestaurantSeeder.swift` |

### Environment Manifest

| Tool                                     | Available | Notes                                                                                       |
| ---------------------------------------- | --------- | ------------------------------------------------------------------------------------------- |
| Backend / API                            | No        | Explicit constraint — all solutions must be on-device                                       |
| MapKit (Look Around, MKLocalSearch)      | Yes       | Apple-licensed imagery and POI data                                                         |
| Localization infra (.strings/.xcstrings) | No        | Every string is a hardcoded PT literal; no new infra needed since output is single-language |

---

## Executive Summary

**Problem Statement:** The restaurant catalog looks unfinished. Cards always reserve space for a photo that 98% of the time never loads, filter chips mix English and Portuguese across 45 unpruned tags, and the user has no way to correct, add to, or remove from the list.

**Proposed Solution:** Replace unreliable per-card image scraping with a two-layer backend-free imagery pipeline (generated cuisine artwork + opportunistic Apple Look Around); collapse the tag vocabulary into one 10-case Portuguese `Cuisine` enum used everywhere filtering happens; make the card layout honest about photo presence; add full CRUD with data-loss-safe archiving.

**Business Value:** A catalog that looks curated instead of broken builds trust in the roulette recommendation itself — the app's core value prop. A self-correctable list (add/delete) keeps the catalog useful indefinitely without waiting on the developer to ship a data update.

**Success Metrics:**

| Metric                                          | Baseline                                     | Target                                                                    | How to Measure                                   |
| ----------------------------------------------- | -------------------------------------------- | ------------------------------------------------------------------------- | ------------------------------------------------ |
| Cards falling back to bare placeholder gradient | ~98% (113/115 have no `externalLink`)        | 0% show broken/generic gradient; all show curated artwork or a real photo | Manual scroll of full list, Phase 5 verification |
| Filter chip count                               | 90 (45 × 2 sections), bilingual              | ≤10 per section, 100% Portuguese                                          | Visual count in `PreferencesView`                |
| Restaurant CRUD availability                    | None (0 of create/update/delete in protocol) | Full create/edit/delete from the list UI                                  | Manual add→edit→delete round trip                |

---

## Project Overview

### Background

`Restaurants.json` (115 rows, all São Paulo) has zero image fields. `RestaurantCard` compensates by firing an `MKLocalSearch` plus an HTML OpenGraph scrape per visible card with no cross-launch cache, which is why photos almost never appear. Categories/tags are free-form strings accumulated organically — 9 category values and 45 tag values in a mix of English, Portuguese, and slugs, with no enum, no localization layer, and four different (and drifting) string-matching strategies across the filter, search, roulette, and nearby-search features. There is no `create`/`delete` on `RestaurantRepository` at all; the only bulk mutations are an automatic reseed that force-deletes every row when the count sits between 1 and 99, and a backup-restore path that also wipes the store.

### Current State

Read-only bundled catalog; always-140pt image slot per card regardless of data availability; 90 bilingual filter chips; no add/edit/delete; an automatic reseed that will destroy any future user-added data as soon as deletion becomes possible; a `ModelContainer` init failure path that silently deletes the entire on-disk store.

### Desired State

Every card shows either a real Look Around photo or a deliberately designed, deterministic per-restaurant cuisine artwork — never a generic broken-looking placeholder. Exactly one Portuguese cuisine taxonomy (≤10 values) drives every filter, chip, and matching path in the app. Users can add, edit, and delete restaurants locally; seeded and user-created data coexist safely across reseeds and backups.

### Existing Codebase Patterns

- **Naming conventions:** PascalCase types, `camelCase` members, PT-language UI strings, EN-language internal identifiers
- **File structure:** `Domain/Entities`, `Domain/Services`, `Domain/Repositories`, `Data/Models`, `Data/Repositories`, `Data/Services`, `Presentation/Views`, `Presentation/Components`, `Presentation/ViewModels`
- **Error handling:** `LocalizedError` conformances with PT `errorDescription`; `Logger` (OSLog) per service
- **State management:** `@Observable` view models (no `ObservableObject`); SwiftData `@Model` + `ModelContext`
- **Config management:** `UserDefaults`-backed static namespaces (e.g. `AppSettingsStorage`)

---

## User Personas

### Primary Persona: São Paulo diner using the roulette

| Attribute       | Detail                                                                       |
| --------------- | ---------------------------------------------------------------------------- |
| Role            | End user deciding where to eat                                               |
| Technical Level | Non-technical                                                                |
| Primary Goal    | Get a confident, appealing restaurant suggestion fast                        |
| Key Pain Point  | Suggestions look untrustworthy — no photo, awkward English/Portuguese labels |
| Usage Context   | On the go, quick glance, one-handed                                          |

### Secondary Persona: The developer/curator (app owner)

| Attribute       | Detail                                                                                                       |
| --------------- | ------------------------------------------------------------------------------------------------------------ |
| Role            | Maintains the catalog personally, no backend team                                                            |
| Technical Level | Technical                                                                                                    |
| Primary Goal    | Keep the catalog accurate without shipping an app update for every restaurant change                         |
| Key Pain Point  | Cannot add a newly discovered restaurant or remove a closed one without editing bundled JSON and re-shipping |
| Usage Context   | Periodic catalog maintenance from within the app                                                             |

---

## Functional Requirements

### FR-001: Backend-free restaurant imagery [MUST]

Every restaurant card renders either a real Apple Look Around photo (when available) or a generated cuisine-specific artwork — never a broken-looking generic gradient.

1. **Given** a restaurant with no cached photo, **When** its card renders, **Then** it shows a `CuisineArtworkView` whose palette/icon match its cuisine and whose layout variation is deterministic per restaurant id (stable across launches).
2. **Given** a restaurant near a Look Around-covered location, **When** the user opens its detail view or a batch fetch runs, **Then** a Look Around snapshot is fetched once, cached to disk, and reused on future renders.
3. **Negative:** **Given** Look Around fetch fails or times out, **Then** the card falls back to artwork without retry-storming the API.

### FR-002: Single Portuguese cuisine taxonomy [MUST]

1. **Given** the 9 existing category values and 45 tag values, **When** the app resolves a restaurant's cuisine, **Then** it maps deterministically to exactly one of 10 Portuguese `Cuisine` cases (category takes precedence over tags).
2. **Given** the taxonomy, **When** filter chips render in Preferences or the restaurant list, **Then** at most 10 chips appear per section, all Portuguese, only for cuisines present in the current dataset.
3. **Negative:** **Given** a restaurant sourced from Apple Maps with an unresolved category, **Then** it defaults to `outros` rather than crashing or showing an English string.

### FR-003: Unified cuisine filtering across features [MUST]

1. **Given** a selected cuisine, **When** the user filters the list, runs the roulette, or searches nearby, **Then** all three use the same `Cuisine` equality check (fixing the current bug where the roulette matches tags only and ignores category).

### FR-004: Photo-aware adaptive card layout [MUST]

1. **Given** a restaurant with a real photo, **When** its card renders, **Then** it uses the `.hero` layout (large image).
2. **Given** a restaurant with no photo, **When** its card renders, **Then** it uses a denser `.compact` layout — no reserved blank/placeholder image slot pretending a photo might appear.

### FR-005: Restaurant create/edit/delete [MUST]

1. **Given** the restaurant list, **When** the user taps add, **Then** a form lets them create a restaurant (name, cuisine, address, notes, signature dish).
2. **Given** an existing restaurant, **When** the user opens its menu, **Then** they can edit or delete it, with delete requiring confirmation.
3. **Negative — data safety:** **Given** a bundled (seeded) restaurant is deleted, **When** the app later reseeds or restores a backup, **Then** the deleted restaurant is **not** resurrected, and no user-created restaurant is ever deleted by an automatic process.

### FR-006: Save Apple Maps results into the local catalog [SHOULD]

**Given** a restaurant found via "Perto de mim", **When** the user taps "Salvar na minha base", **Then** it is actually persisted (fixing the current dead/decorative button) using the same create path as FR-005.

---

## Non-Functional Requirements

### NFR-001: Performance [MUST]

**Requirement:** No per-card network calls during list scroll.
**Target:** Zero MapKit/HTTP requests observed while scrolling the full 115-row list after first load.
**Validation:** Manual scroll + network activity check (Instruments or Console).

### NFR-002: Data safety [MUST]

**Requirement:** No automatic process may delete user-created data or resurrect user-deleted seed data.
**Constraints:** Seeder becomes an id-scoped upsert over `origin == "seed"` rows only; deleted seed rows are archived, not hard-deleted.
**Validation:** Migration test in Phase 3 verification — delete rows, force-quit, relaunch, confirm state.

### NFR-003: Compatibility [MUST]

**Backward Compatibility:** Existing favorites, ratings, and visit history must survive the schema migration; v1 backup files must still import.
**Breaking Changes Allowed:** No (all new model fields optional/defaulted for SwiftData lightweight migration; backup schema bumped to v2 with optional new fields).

### NFR-004: Code quality [MUST]

**Test Coverage Target:** New logic (`CuisineMapper`, seeder upsert, backup v1→v2 decode) covered by XCTest, matching existing test conventions.
**Documentation:** Inline doc comments only, matching current file style (no new standalone docs).

---

## Assumptions and Dependencies

### Assumptions

1. Apple Look Around coverage in São Paulo is partial, not universal — artwork must fully cover the gap, not just supplement it.
2. No user photo upload (`PhotosPicker`) is in scope for this phase — confirmed with product owner.
3. OpenGraph scraping is removed entirely rather than kept as an opt-in tool — confirmed with product owner (closes the ToS ambiguity around hotlinking third-party images).

### Dependencies

| Dependency                                | Type             | Required Before   | Risk if Unavailable                                              |
| ----------------------------------------- | ---------------- | ----------------- | ---------------------------------------------------------------- |
| `ChooseThereApp.swift` store-deletion fix | Internal         | Any schema change | Silent full data loss on a migration hiccup                      |
| `RestaurantSeeder` upsert rewrite         | Internal         | FR-005 (delete)   | Deleting restaurants wipes the whole catalog on next launch      |
| `Cuisine` enum + `CuisineMapper`          | Internal         | FR-002, FR-003    | Filters cannot go Portuguese-only                                |
| `MKLookAroundSnapshotter` availability    | External (Apple) | FR-001            | Falls back to artwork-only, which is acceptable per assumption 1 |

---

## Constraints

### Hard Constraints (Non-Negotiable)

- No backend of any kind; all imagery and data must be resolvable on-device.
- No bundling of third-party restaurant photos (no distribution rights).
- Filter/category UI must be 100% Portuguese with ≤10 chips per section.

### Soft Constraints (Preferred)

- Reuse existing components (`ShimmerView`, `CategoryPlaceholderView` styling cues) rather than a ground-up visual redesign.
- Keep `RestaurantListView`'s existing `ScrollView`/`LazyVStack` structure rather than migrating to `List`.

---

## Out of Scope

| Feature / Capability                            | Reason                                                                             | Future Phase?                                       |
| ----------------------------------------------- | ---------------------------------------------------------------------------------- | --------------------------------------------------- |
| User-uploaded photos (PhotosPicker)             | Explicitly excluded by product owner this round                                    | Yes — natural Phase 2 once artwork/Look Around ship |
| Dedicated dish/menu data model                  | No data source without a backend; `signatureDish: String?` covers the need cheaply | No                                                  |
| User-created restaurant "lists"/collections     | Not one of the three reported problems; separate feature                           | Possibly                                            |
| Localization to languages other than Portuguese | Out of scope; app is PT-only by design                                             | No                                                  |
| Swipe-to-delete / converting list to `List`     | Ellipsis menu chosen instead — avoids fighting the custom `ScrollView` layout      | No                                                  |

---

## Risks and Mitigations

| Risk                                                                 | Impact | Probability | Mitigation                                                                                       |
| -------------------------------------------------------------------- | ------ | ----------- | ------------------------------------------------------------------------------------------------ |
| Schema migration corrupts existing installs                          | H      | L           | Fix silent store-deletion first (Phase 1); test migration on pre-populated store before shipping |
| Seeder still deletes user data via an edge case                      | H      | M           | Explicit `RestaurantSeederTests` asserting survival across reseed and archive-not-resurrect      |
| Look Around rate limiting/attribution violation                      | M      | M           | Fetch only on-demand/batched, never per-card; never crop Apple attribution                       |
| `LearnedPreferences` migration loses learned weights                 | M      | L           | Average (not sum) collapsed weights; one-way migration gated on frozen taxonomy                  |
| `@Attribute(.unique) id` collision between user/seed/Apple Maps rows | H      | L           | Mandatory id prefixing (`user-`, `am-`) for all non-seed sources                                 |

---

## Release Planning

### Phase 1: Foundation (safety + taxonomy + schema/CRUD)

**Scope:** FR-002, FR-003, FR-005, NFR-002, NFR-003
**Success Gate:** Store-deletion bug fixed; taxonomy resolves all seed data with no residue; add/edit/delete works and survives reseed + backup round-trip.

### Phase 2: Experience (imagery + adaptive layout + polish)

**Scope:** FR-001, FR-004, FR-006, NFR-001
**Success Gate:** No broken-looking cards in a full scroll; no network calls at scroll time; "Salvar na minha base" actually saves.

---

## PRD Validation Checklist

- [x] All FRs have Given/When/Then acceptance criteria
- [x] All FRs have at least one negative/edge case
- [x] Codebase patterns section reflects actual project conventions (verified via codebase exploration)
- [x] No FR contradicts existing constraints (no backend, PT-only UI)
- [x] Out of scope items are explicit and justified
- [x] NFRs have measurable targets with validation methods
- [x] Backward compatibility impact is assessed
- [x] Dependencies verified as available (MapKit/Look Around confirmed in codebase)

---

## Glossary

| Term            | Definition                                                                                                       |
| --------------- | ---------------------------------------------------------------------------------------------------------------- |
| Cuisine         | The new 10-case Portuguese enum replacing free-form category/tag strings                                         |
| Seed restaurant | A restaurant originating from bundled `Restaurants.json` (`origin == "seed"`)                                    |
| Archive         | Soft-delete of a seed restaurant (`isArchived = true`) so it's hidden but not resurrected by reseeding           |
| Look Around     | Apple's MapKit street-level imagery API (`MKLookAroundSnapshotter`)                                              |
| Cuisine artwork | Generated, deterministic per-restaurant visual (gradient + SF Symbol composition) used when no real photo exists |

---

**Document End**
