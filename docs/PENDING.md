# Pending — where to start

> Snapshot 2026-12-28. iOS 2.5.0 (since 2026-12-28) and Android 2.5.0 (since 2026-12-26)
> are live.
> Priorities and funnel in `docs/roadmap.md`.

## 🚨 Risks first

- **Android coach: Gemini not confirmed on real phones.** One real phone produced a suggestion
  by 2026-12-27, but the engine wasn't visible in reports yet. Check that new `coach_generated`
  events arrive with `engine=gemini`. Failures send no event, so a phone where App Check rejects
  the call doesn't show up in Analytics.
- **Gemini spend cap.** Agent Platform (Vertex AI) usage in the Firebase project pauses at
  $2 a month and resumes on the 1st. Enforcement can lag by minutes. While paused, the Android
  coach falls back to Gemini Nano or shows an error. Other Google Cloud services aren't capped.
- **PCC entitlement.** Without `com.apple.developer.private-cloud-compute`, FoundationModels traps
  (fatal error) instead of throwing, so an unsigned build crashes on "Suggested day". Build the
  simulator with signing on, and check every new provisioning profile.
- **Android keystore (`.jks`) lives only in iCloud Drive.** Keep a copy outside iCloud
  (`docs/tech-debt.md` §0).

## 1 · Polish (portfolio)

- **Restrict the Firebase API keys** in Google Cloud Console: iOS key → bundle ID, Android key →
  package + signing SHA-1. The repo is public.

### Scan a paper routine (F20, `feature/scan-routine`)

- [ ] **Test on an iPhone with iOS 27** (the model doesn't run in the simulator): handwritten
      sheet, magazine page and screenshot; portrait photo; long routine (>15 exercises); ranges
      and pyramids; typing numbers, the group menu, swipe to delete, "Swap".
- [ ] **Re-scan the sheet that failed** (Prensa → Back, Bulgares → Shoulders) and confirm both
      now land in the legs group.
- **On-device eval** (2026-09-14, 32 synthetic images: handwritten, PDF, screenshots and
  negatives; how to run it: `tools/scan-eval/README.md`). First run: detection 86%, sets 92%,
  reps 81%, muscle 80%, group 81%, 8.4 s per scan (first result at 3.3 s). Second run, with the
  fixes (headings out of the assignment, "5x5" in reps, "none" rows): detection 89%, sets 95%,
  reps 86%, group 83%, 6.3 s per scan.
- [ ] **Confirm on the iPhone** the exercise → muscle dictionary and the Vision pre-check
      together: measured by replaying the v2 output (muscle 98%, group 98%) and in the simulator
      (28/28 routines pass, 4/4 negatives rejected), not in a full on-device run.
- [ ] **Long routines** (>10 rows) degrade: 20 exercises → 11 right, 10 invented, 33 s. Suggest
      "one routine per photo" or split the image.
- [ ] **Sheet photographed sideways** → garbage: detect text orientation (Vision).
- [ ] **Printable routine template (PDF).** A downloadable one-page sheet (exercise / sets /
      reps / weight columns, grouped by muscle) that people print or fill in on a tablet and
      then scan with F20. It gives scan a clean, known layout (better detection than free-form
      handwriting) and works as a marketing hook (landing page, store listing, social).
      Open points: where it's hosted (repo `docs/` or a landing page), ES + EN versions, and
      whether the sheet carries a "scan it with MuscleCheck" footer with the store link.
      Product call, so propose first, don't build.
- [ ] **Crossed-out rows** load anyway. **PDFs**: photos/screenshots only today (no importer).
- [ ] **Existing group duplicates** (same muscle in two languages): prevention is done (add,
      presets and coach use `TargetMuscle`); merging them ("Merge groups") is pending and only if
      analytics shows it happens to real users. Meanwhile, on the dev phone: move the exercises
      and delete the duplicate by hand.
- [ ] **Archive with Crashlytics:** the foreground symbol upload is still on for archives; if
      the network hangs, the archive hangs (kill `upload-symbols` or give it a timeout).

## 2 · Adoption

### Home restructure: cross off + unfold (#68, iOS)

Why: testers who go to the gym don't understand the app (what to do on first open) or what
checking gives them. The row now shows the reward, the last weight, and checking is crossing
the name off. Mockups: Claude Design canvas "MuscleCheck — Esta semana".

Merged in #68:

- [x] No check circle: tapping the icon or name crosses it off (animated stroke, dimmed, haptic).
- [x] Tapping the trailing zone (last value + chevron) unfolds the group's exercises inline,
      plus "Add exercise". `GroupDetailView` (sheet) became `GroupExerciseRows` (list rows).
- [x] Crossing off a group with exercises unfolds it.
- [x] Closed row shows only the last exercise ("Barra 40 kg"); more than 7 days untrained →
      "N days ago" in amber.
- [x] "N/M this week" as the streak card's third cell.
- [x] "Suggested day" button → "Up today · A + B" banner above the list.
- [x] Bottom bar: "Scan routine" left, "Add" right.
- [x] Group delete is a swipe action (no full-swipe delete any more); both tips' copy updated
      in ES/EN/FR/IT.

Pending:

- [ ] **Spacing looks wrong; review the look and feel** of the new home before shipping:
      gaps between the streak card, the "Up today" banner and the list, the unfolded exercise
      rows' indent and height, and the row's trailing zone.
- [ ] **Check on a real iPhone**: the two-button bottom bar (the simulator can't scan, so it
      only showed "Add") and the unfolded spacing after the last tweaks.
- [ ] **First run with an example week** (in memory only, no SwiftData or analytics; two
      groups already crossed off; disappears on the first real cross-off). Replaces
      `EmptyStateView` / the end of onboarding.
- [ ] **Widget** still shows circles.
- [ ] **Android** parity.
- [ ] **Docs**: roadmap entry, screenshots in the store listing.
- [ ] Later, if the funnel needs it: prefilled weight right when crossing off.

- **Crashlytics:** confirm `MuscleEntry.exercisesSummary.getter` (EXC_BREAKPOINT) doesn't come
  back — the real validation of the 2.2.1 fix.
- **Store listing:** subtitle, keywords, ES + EN screenshots (iPhone 6.9" + iPad 13"),
  campaign links (`ct=`) per channel.
- [x] **Play Data safety**: published 2026-12-26, covering analytics, crash reports, purchases
      and the coach. Update it with the privacy policy whenever the data the app sends changes.
- [x] **Android Pro on Play**: products, RevenueCat and server notifications are set up. Monthly,
      yearly and lifetime were bought with test cards on builds installed from Play.
- **App Privacy** in App Store Connect (?) — Usage Data → Product Interaction, not linked to
  identity, no tracking. With the PCC coach: confirm nothing changes (data goes to Apple, not
  to us, and isn't stored).
- [x] **GA4 custom dimensions** for `coach_generated`: `engine`, `fallback_reason` and
      `latency_bucket` registered 2026-12-28. Earlier events don't get them.

### Exercise logging follow-ups (iOS)

Designed 2026-11-23. Order = build order. Merged in #69.

- [x] **Weight with decimals.** Up to one decimal (22.5 kg), comma or point. Display shows the
      decimal only when there is one ("40 kg", "22.5 kg"). Stored in kg; lbs rounded only on
      display. Applies to the session log and the add-exercise value.
- [x] **Progress in the session log.** Below sets/reps: a small Swift Charts line of the
      exercise's last sessions plus "Last time: 40 kg · 3×8". No separate screen for now.
- [x] **Inline add exercise (try it).** "Add exercise" turns into an inline row: name + optional
      value, Return creates it with the group's metric and icon. No form on the way. Rename
      becomes "Edit" (swipe + long press): name, metric, icon. Keep it only if it feels better
      on the phone than the current sheet.
- [x] **Edit past days from History.** The week detail lists every day up to today (empty days
      as "Rest"). Tapping one opens that day: what was logged, by group, plus "+ Add".
      "+ Add" lists existing groups and their exercises — nothing is created here. Tapping an
      exercise opens the session log for that date; tapping a group without exercises marks it
      trained that day. Logging anything marks the group trained that day. Swipe deletes that
      day's log (not the exercise); deleting the group's last log that day un-marks it. Any
      past day, never the future. Analytics unchanged. Refresh the widget after edits.
- [ ] **Verify `SessionLogUITests` on a clean simulator.** Updated for the inline add (unique
      exercise name, waits for the keyboard); local runs failed on data left by earlier runs
      (the store lives in the App Group container and survives uninstalling the app). CI runs
      on a fresh simulator. Try the new flows on a real iPhone too.

## 3 · Code

- **Assay in the test target** (#58): `MuscleCheckAITests` runs the coach's real prompts,
  schemas and fallback on `FakeModel`. When the coach's schema changes, update the fixtures
  in the same PR: CI tests the PR merged into `main`, and #60 broke them silently that way.
- **Coach tapes** (Assay): `CoachTapeTests` replays four real Private Cloud Compute answers from
  `MuscleCheckTests/__Cassettes__`. Changing the coach's English prompt, instructions or schema
  means recording them again, and `COACH_DRIFT=1` asks PCC the same requests to see whether its
  model got worse. Both commands are in the file's header; they run on a simulator.
- **PCC deadline:** the first request of a process took 10.3 s and 5.8 s in two runs on a
  simulator (2027-01-01), against the coach's 6 s limit; the rest took 2.0–3.3 s. Measure a cold
  start on an iPhone.
- **Dead code:** `ContentViewModel.saveSession(_:for:)` (iOS) and `HomeViewModel.saveSession` +
  the group-level `SessionLogSheet` (Android, `sessionEntry` is never set). Tested on iOS —
  decide whether to remove on both.
- **Cleanup:** the `.none` case folded into `.strength` inside `SessionLogView`.
- **CI:** add lint; later, TestFlight distribution.
- **Release builds:** run `./gradlew clean` before an Android release build, and don't switch
  branches mid-build (a mixed tree shipped a stale APK once). New iOS snapshot suites go in the
  CI skip list (`.github/workflows/ios.yml`). Don't run `lintRelease` in parallel with
  `bundleRelease`: lint crashed once that way (`NoClassDefFoundError`) and passed when run on
  its own.
