Analyzed SKILL.md:L1-98
Ran list workspace files
Analyzed manifest.xml:L1-46
Analyzed monkey.jungle:L1-4
Analyzed WattsAndBeatsApp.mc:L1-183
Analyzed WattsAndBeatsView.mc:L1-800
Analyzed WattsAndBeatsBackground.mc:L1-28
Analyzed field_utils.mc:L1-48
Analyzed utils.mc:L1-800
Analyzed WattsAndBeatsView.mc:L801-1600
Analyzed WattsAndBeatsView.mc:L1601-2024
Analyzed utils.mc:L801-863
Analyzed TrendEngine.mc:L1-547
Analyzed TrendEngineGenerator.mc:L1-142
Analyzed TauEstimator.mc:L1-101
Analyzed DataFieldSettingsMenu.mc:L1-372
Analyzed DataFieldSettingsView.mc:L1-96
Analyzed NumericInputDelegate.mc:L1-21
Analyzed NumericInputView.mc:L1-800
Analyzed selectionMenuPicker.mc:L1-105
Analyzed AnaerobicWork.mc:L1-255
Analyzed EfficiencyFactorTracker.mc:L1-193
Analyzed NumericInputView.mc:L801-885
Analyzed strings.xml:L1-5
Analyzed drawables.xml:L1-3
Analyzed layouts.xml:L1-30
Ran verify unused and missing symbol refs
Ran confirm exact line numbers

### Bugs

#### High (active runtime / math)
1. **Circular buffer wrap bug in rolling VI** — [TrendEngine.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/TrendEngine.mc#L394-L420)
   Once `isBufferFull` is true, `powerHistory` wraps at `writeIndex`, but `calculateRollingVI` iterates linearly from `0` to `maxElements - 30`. Any 30s chunk straddling `writeIndex` mixes the oldest and newest samples (~3 min jump), skewing `actualVI`. Index with `(startIdx + i + j) % buffer180` where `startIdx = isBufferFull ? writeIndex : 0`.
2. **Integer division truncates session VI to `.00`** — [WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L367-L372), [WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L1218-L1219)
   Both `globalNP` and `mAveragePower` are `Number`, so `globalNP / safeAvgPower` performs integer division (e.g. `215 / 200 → 1.00`). Use `globalNP.toFloat() / safeAvgPower` (and fix line 1219 the same way).
3. **`TrendEngine.reset()` leaves stale state** — [TrendEngine.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/TrendEngine.mc#L491-L508)
   Does not clear `mPowerDataPer30Sec`, `mSumPowerToFourth`, `mTotalNPSamples`, `activitySeconds`, `lockNowOnLap`, `setInitialEF`, `maxInstantTorque`, `peakRollingEF`, `maxRollingVI`, `maxTorque`, `previousPower/HR/Torque/EF`, `_sumPowerForEF`, or `_validEffortCount`. After restarting an activity or exiting demo mode, `globalNP` and historical maxes carry over from the previous run.
4. **Demo mode cancels itself on settings exit & ticks while paused**
   - [WattsAndBeatsApp.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsApp.mc#L137-L150): sets `demoMode` in storage back to `false` immediately on start, so reopening settings and pressing Back while demo is running reads `false != true` and aborts/resets the demo.
   - [WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L128-L135): `mTestGenerator.getAverages(mDemoCounter - 1)` runs even when `mPaused` is true, skewing `mNTicks`/averages (and passes `-1` when `mDemoCounter == 0`).
   - [WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L218-L225): exiting demo resets `mTrendEngine` but not `mCycloData`, `mBlockCompletedCounter`, `mFirstBlockEF`, or `mLatestBlockEF`.
5. **Activity reset leaves view state stale** — [WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L95-L100)
   On activity start, `mBlockCompletedCounter`, `mFirstBlockEF`, `mLatestBlockEF`, `mEfWarningSeconds`, `mViWarningSeconds`, `mTqWarningSeconds`, `mPreviousValidGlobalNP`, and `mWarningMessage`/`mWarningTrendFocus` aren't reset.
6. **`NumericInputView.onKeyEvent` returns `false` after handling keys** — [NumericInputView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/menu/numberpicker/NumericInputView.mc#L418-L433)
   On button-only Edge devices (540/550), returning `false` lets the system also handle UP/DOWN/LEFT/RIGHT/ENTER. Return `true` in the handled branches.
7. **`NumericInputView` edge cases**
   - `CLR` doesn't reset `_negative = false` ([NumericInputView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/menu/numberpicker/NumericInputView.mc#L515-L519)).
   - Overwrite cursor (`!insert`) draws a `0`-width bar at end-of-string when `widthCursor == 0` ([NumericInputView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/menu/numberpicker/NumericInputView.mc#L341-L347)).
   - In `onLayout`, `_margin` omits the `2 * _space` gaps between keys, pushing the rightmost column slightly right on narrow screens (`< 400px` high) ([NumericInputView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/menu/numberpicker/NumericInputView.mc#L219-L227)).

#### Medium (UI / behavior / config)
8. **Double lock / double callback on `setInitialEF`** — [TrendEngine.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/TrendEngine.mc#L279-L310)
   If `setInitialEF` is true on the same tick as `!hasFirstBaseline && isBufferFull` or `elapsedSeconds % lockStep1800 == 0`, `handleOnBlockCompleted()` fires twice and `elapsedSeconds` resets to `0`.
9. **Safe zone progress bar overlaps warning bar & passes negative width** — [WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L1953-L1970)
   - Drawn over `drawBottomWarningBar`.
   - When `fillWidth` is `1`, `fillWidth - 2` passes `-1` to `fillRectangle`. Guard with `if (fillWidth > 2)`.
   - Text uses `color[:background]` at `barY + 1` (no `TEXT_JUSTIFY_VCENTER`), becoming unreadable where the fill crosses the text.
10. **Small-field warning bar overlaps Row 3 pill** — [WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L492-L497), [WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L568-L576)
    On `EfSmall`, the 2-line bar takes `0.32 * height` (starts at `0.68`), while Row 3's warning pill extends to `~0.71`.
11. **Backlight spammed every second during any alert** — [WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L1841-L1846)
    Trigger on alert transition (edge) rather than calling `Attention.backlight(true)` every tick.
12. **Unicode arrows in column layout** — [WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L1073-L1089)
    `"▲"`, `"▼"`, `"•"` can render as missing glyphs on some Edge bitmap fonts; `drawTrendsInRows` already uses vector `drawUpTriangle`/`drawDownTriangle`/`drawSteadyCircle`.
13. **Mismatched defaults & unhandled menu item**
    - `resetDefaults` writes `beep_onEFwarning/VI/TQ` as `true`, while `onSettingsChanged` and `DataFieldSettingsMenu` fall back to `false` ([WattsAndBeatsApp.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsApp.mc#L63-L65), [WattsAndBeatsApp.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsApp.mc#L93-L98)).
    - `"Lock interval sec|180~"` clamps `< 180` to `360` (`2 * buffer180`) instead of `180` ([TrendEngine.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/TrendEngine.mc#L94-L99)).
    - `"Stamina"` menu item ([DataFieldSettingsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/menu/DataFieldSettingsView.mc#L62-L63)) has no handler in `DataFieldSettingsMenuDelegate.onSelect`.
    - `drawPedalWithInsetFill` can produce `innerWidth`/`innerHeight <= 0` when `bodyWidth`/`bodyHeight <= 8` ([WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L1619-L1624)).
    - `drawTrendsInColumns` formats `actualTQ` as `%.1f`, while `drawTrendsInRows` uses `%.2f`.
    - `getThemeColor` declares `Dictionary<String, ColorType>` but uses `Symbol` keys, and misspells `:critial` ([WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L1381-L1404)).
    - Typos: `"Lock data setings"` ([DataFieldSettingsMenu.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/menu/DataFieldSettingsMenu.mc#L32)), `blockCompletedargetRef` ([TrendEngine.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/TrendEngine.mc#L63)).
    - `drawDebugInfo` passes `new Time.Moment(0)` when `BlockCompleted == 0`, showing the Garmin epoch.
    - Pause screen calls `dc.drawLine` with floats ([WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L328-L333)) and shows `globalInitialEF` under the `AVG` column header.
    - `getStorageValue` compares `Number?` (`idx`) to `""` and passes `PropertyKeyType` directly to `stringRight` ([utils.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/utils.mc#L834-L845)).

#### Latent bugs in currently unused files
- [AnaerobicWork.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/stamina/AnaerobicWork.mc#L130): references undefined `$.gPowerPerSec`, misses `import Toybox.Math;`, hardcodes `300.0f` instead of `TAU` (line 55), and never resets `EXP_RECOVERY_BASE` after HR drops below 85% Max HR (lines 89–96).
- [utils.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/utils.mc#L378): `PERC_COLORS_GREEN_RED` has blue channel `341` (`> 255`).
- [utils.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/utils.mc#L532): `transitionFromTo` does integer division `percent / 100` (always `0` for `0..99`).
- [utils.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/utils.mc#L776): `hasLowMemory()` calls `settings.partNumber()` as a method instead of the `settings.partNumber` property.
- [TauEstimator.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/TauEstimator.mc#L32-L34): trigger `currentHr > mHrEndEstimate + 30.0` doesn't match the `> 120 bpm` comment.

---

### Ponytail Improvements (smallest high-value wins)

1. **Reuse `powerHistory` & stop per-second array allocation**: [TrendEngine.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/TrendEngine.mc#L519-L528) slices and allocates a new 29-element `mPowerDataPer30Sec` every second even though `powerHistory` already holds the last 180 seconds of power. Keep a running 30s sum indexing `powerHistory` directly (O(1), zero allocations).
2. **Reuse `stillInSafeZone` & collapse 3x duplicated alert escalation**: [WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L1850-L1922) duplicates the urban-gate check from `stillInSafeZone` and repeats the same EF/VI/TQ beep escalation block three times.
3. **Remove throwaway allocations & unused permissions**:
   - Drop `= new TrendEngine()` in [WattsAndBeatsView.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/WattsAndBeatsView.mc#L15) (immediately overwritten in `initialize()`), and remove the dummy `lockNow()` call in [TrendEngine.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/TrendEngine.mc#L60).
   - Drop unused `Communications` and `UserProfile` permissions from [manifest.xml](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/manifest.xml#L29-L32).
   - Replace `stringReplace` loops in `secondsToHourMinutesSeconds` ([utils.mc](file:///mnt/dbw/0_development/projects/ConnectIQWorkspace/WattsAndBeats/source/utils.mc#L646-L666)) with direct string concatenation.

Skipped: edits and compiler verification (read-only review requested) — apply fixes or run `monkeyc` strict check when you're ready to patch.