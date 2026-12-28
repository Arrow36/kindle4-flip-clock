# kfc (Kindle Flip Clock)

[中文说明](README.md) · A full-screen KUAL flip-clock-style display for the Kindle 4 Non-Touch (K4NT).

**Current version: 2.7.0** · [Download the latest release](https://github.com/Arrow36/kindle4-flip-clock/releases/latest) · [Changelog](CHANGELOG.md)

![kfc preview](docs/preview.svg)

The extension shows the time, Gregorian date, weekday, Chinese lunar date, and battery level. Screen orientation, 12/24-hour mode, and light/dark themes are controlled with the Kindle's physical keys while the clock is running.

The current release caches digit cards, prepares only the changed part of the next minute, and publishes that region directly through the framebuffer without an animated transition.

## What changed in 2.7.0 (Eliminate E-Ink source-line crosstalk banding from premature suspend)

Based on direct hardware photograph forensics showing full-height dark E-Ink source-line crosstalk / VCOM-droop bands aligned with digit strokes:

1. **Restore `1200ms` Partial Settle Hold (`PARTIAL_REFRESH_DURATION_MS=800` + `400ms` EPDC/VCOM margin, Settings Schema v14)**:
   - After v2.6.7's zero-fork IPC removed ~`300ms` of implicit delay before `echo mem`, an `800ms` settle hold occasionally cut EPDC power mid-discharge in winter temperatures. Restores default `PARTIAL_REFRESH_DURATION_MS=800` (auto-migrating v13 `600 -> 800`, preserving custom values) with a `400ms` discharge margin (`1200ms` total), matching v2.6.6's 18-day stripe-free window.
2. **Use Full `2000ms` Settle Hold for All Full-Screen PNG Updates (`display_frame`)**:
   - Ensures `FORCE_FULL=0` full-screen `eips -g` updates (midnight `00:00` date change and hourly battery % updates) also wait `FULL_REFRESH_DURATION_MS + 200ms` (`2000ms`) before `echo mem`, instead of the short partial settle hold.

## What changed in 2.6.10 (Two-phase deep-clean full refresh triggered after successful Wi-Fi time sync)

Based on 57.88-hour v2.6.9 validation (`4.84%` CPU awake, `100%` of 26 syncs `< 25s`, `0` false `rtc_late` streak resets):

1. **Two-Phase Deep-Clean Full Refresh (`eips -f -c` -> `sleep_ms 800` -> `eips -f -g`)**:
   - Flashes the screen completely white first, waits `800ms` for the clear waveform to finish, then submits `eips -f -g` with `DISPLAY_SETTLE_DEADLINE_CS` anchored to `DISPLAY_END_UPTIME_CS`, eliminating residual dark-theme ghosting without waveform collision.
2. **Trigger Full Refresh After Successful Wi-Fi Time Sync (Ordinary `:00` Uses Fast Partial Refresh)**:
   - Moves automatic full refreshes from every `:00` to right after a successful Wi-Fi sync (reusing the existing `3.0s` post-Wi-Fi teardown window at zero extra battery cost). Ordinary `:00` transitions now use fast partial digit updates unless battery percentage, calendar date (`00:00`), or 12-hour `AM/PM` changes (which draw a smooth non-flashing `eips -g` PNG).

## What changed in 2.6.9 (Fix hourly full-refresh ghosting with atomic `eips -f -g` & restore low-power 600ms partial settle)

Based on v2.6.8 telemetry and visual confirmation that ghosting occurred specifically after **top-of-the-hour full refreshes** rather than ordinary `:01..:59` partial digit updates:

1. **Atomic Hardware Full-Flash (`eips -f -g`) & Extended Full-Refresh Settle (`FULL_REFRESH_DURATION_MS=1800`, Settings Schema v13)**:
   - **Rationale**: Running `eips -c` followed ~`90ms` later by non-flashing `eips -g` caused the two asynchronous waveforms to collide in `/dev/fb0` without triggering a hardware `GC16` flash, leaving ghosting until the next hour (especially on non-sync hours with a `1600ms` settle window in winter).
   - **Implementation**: Replaces the two-command sequence with a single atomic `eips -f -g "$FRAME_PATH"` hardware full-flash call and raises default `FULL_REFRESH_DURATION_MS` from `1400ms` to **`1800ms`** (`2000ms` settle hold; ~`2.4s/day` extra awake, negligible battery cost), logging `full_ms=...` on startup.
2. **Restore Low-Power `PARTIAL_REFRESH_DURATION_MS=600` (Settings Schema v13)**:
   - **Implementation**: Restores default `PARTIAL_REFRESH_DURATION_MS=600` (`800ms` total partial settle hold, which delivered the all-time lowest `4.84%` CPU awake duty cycle on v2.6.7), auto-migrating v12 defaults while preserving custom values.

## What changed in 2.6.8 (Restore 800ms ghost-free partial settle, add `rtc_late` hysteresis & tighten Wi-Fi timeout to 20s)

Based on 188.83 hours (7.87 days, `80% -> 20%` lasted `164.0h` vs v2.6.6's `158.0h`, all-time lowest `4.84%` CPU awake duty cycle / `95.16%` deep sleep, `100.00%` `< 60s` and `97.01%` `<= 15s` clock accuracy across `78/78` syncs with `2.60s` median `|offset|`, `0` inline FIFO IPC errors across `11,141` minutes) of full-cycle empirical telemetry in v2.6.7 (`kfc.log`, 14,246 lines):

1. **Restore Default `PARTIAL_REFRESH_DURATION_MS=800` (Settings Schema v12)**:
   - **Rationale**: In winter temperatures, `600ms` (`800ms` total settle hold) occasionally cut off slower temperature-compensated E Ink partial waveforms on `echo mem`, leaving faint ghosting until the next hourly full refresh.
   - **Implementation**: Restores default `PARTIAL_REFRESH_DURATION_MS=800` (`1000ms` total settle hold, validated ghost-free across 18 days on v2.6.5–v2.6.6), auto-migrating v11 `600 -> 800` defaults while preserving custom values.
2. **Smoother `rtc_late` Feedforward with Hysteresis & `450ms` Regime-Shift Threshold (`record_rtc_resume_lateness`)**:
   - **Rationale**: v2.6.7's `1/16` EWMA with a non-hysteretic `200ms` deadband and `300ms` streak-reset threshold achieved `100.0%` `< 60s` accuracy, but produced `754` chatter log lines and `24` unnecessary streak resets to 1-hour Wi-Fi syncs (`12.5 s/h` RF vs `11.4 s/h`).
   - **Implementation**: Smoothed EWMA to **`1/24`**, added hysteresis (`RTC_LATE_FF_ACTIVE`: enter `>= 250ms`, exit `< 150ms`), and raised streak-reset threshold to **`>= 450ms`** (17-day offline replay cut chatter `85–88%` and unnecessary streak resets `94–97%` while preserving `100.0%` `< 60s` accuracy).
3. **Tighten Default Wi-Fi Timeout Back to `20s` (`TIME_SYNC_TIMEOUT=20`, Settings Schema v12)**:
   - **Rationale**: `cmState` telemetry revealed `56/56` (`100%`) timeouts stalled in `PENDING` while `163/165` (`98.8%`) successful associations across 17 combined days completed within `6–19s`.
   - **Implementation**: Auto-migrates `TIME_SYNC_TIMEOUT` from `26s` back to **`20s`** (preserving custom values and `cmState` timeout diagnostics), saving ~`6s` of high-power RF airtime per timeout.

## What changed in 2.6.7 (8.90-day full-cycle telemetry: remove `lead=3` oscillation, real-time `rtc_late` feedforward, zero-tempfile IPC & `wifid` stall recovery)

Based on 213.70 hours (8.90 days, `100% / 4160mV -> 1% / 3427mV`, `0.463%/h` average drain, `5.36%` CPU awake duty cycle / `94.64%` deep sleep, `100%` partial-refresh hit rate across `12,609` ordinary minutes, `0` pre-boundary `:59:59` false aborts, `98.57%` `< 60s` clock accuracy) of full-cycle empirical telemetry in v2.6.6 (`kfc.log`, 15,539 lines):

1. **Remove Hour-Wide `EFFECTIVE_PPM < -3000` (`lead=3`) Oscillation & Awake-Time Bug (`wait_for_event_or_minute`)**:
   - **Rationale**: Across all 6 intervals (`12.8h`) where `EFFECTIVE_PPM < -3000`, extending `EFFECTIVE_WAKE_LEAD` to `3s` while leaving `REFRESH_LEAD_SECONDS=2` wasted `+0.9s/min` spinning in `pause_briefly` (`3.49s/min` vs `3.00s/min`) and shifted the `echo mem` phase by `+2,500 PPM`, causing 100% (6/6) hourly oscillation across `-3000 PPM`.
   - **Implementation**: Keeps wake lead uniformly at `RTC_WAKE_LEAD_SECONDS` (`2s`; measured `forward 1s` minutes under `lead=2` already have a `+120ms` median `start_offset_ms`).
2. **Real-Time `rtc_late` Phase-Flip Drift Feedforward (`record_rtc_resume_lateness` & `update_adaptive_drift_trim`)**:
   - **Rationale**: 9-day telemetry revealed a strong linear correlation (`r = +0.8969` over 81 `lead=2` intervals) between hardware suspend/resume drift and interval mean `rtc_late`, exposing `±5,000 PPM` regime flips within 15 minutes without extra Wi-Fi.
   - **Implementation**: Tracks `rtc_late` via integer EWMA (`1/16`), applies `K = 8500 PPM/s` feedforward (`±6000 PPM` cap) once shifted `>= 200ms` after 10 samples, breaks cruise (`streak=0`) on `>= 300ms` flips, and cleanly absorbs `AVG_FF_PPM` into `ADAPTIVE_PPM_TRIM` on the next SNTP sync (offline replay reduced max error from `85.7s` to `43.6s` and lifted `< 60s` accuracy to `100.0%`).
3. **Zero-Tempfile Inline Reply-FIFO IPC & Per-Minute Fork Reduction (`render_server.lua`, `start.sh`)**:
   - **Implementation**: Sends `STATUS_PATH="-"` when `RENDER_REPLY_READY=1` so `render_server.lua` writes single-line replies directly over `fd 9`, eliminating ~50,000 tmpfs status files and ~100,000 `rm` forks per 9-day cycle; replaces per-minute subshells with zero-fork `format_cs_into` / `compute_effective_ppm`, uses single-shot `usleep` in `sleep_until_monotonic_centiseconds`, and closes `fd 8/9` in background workers.
4. **Refined Default Partial Refresh Duration (`PARTIAL_REFRESH_DURATION_MS=600`, Settings Schema v11)**:
   - **Implementation**: Lowers default `PARTIAL_REFRESH_DURATION_MS` from `800ms` to `600ms` (`800ms` total settle hold including `200ms` margin; auto-migrated for `SETTINGS_VERSION < 11` while preserving custom values), saving ~`0.20s/min` and centering flips closer to `:00.00`.
5. **Wi-Fi Timeout `cmState` Diagnostics & 12s `wifid` Stall Nudge (`time_sync.sh`)**:
   - **Implementation**: Logs `cmState=...` on timeout and sends a single non-disruptive `wifi_nudge_connection()` (`enable 1` + `cmd ensureConnection wifi`) if `cmState` stays stuck in `NA`/`READY`/empty at `WAITED=12s` without interrupting active `PENDING` associations.

## What changed in 2.6.6 (9.13-day battery milestone, fix `:59:59` pre-boundary auto-sync false abort & extend Wi-Fi timeout to 26s)

Based on 219.20 hours (9.13 days, `100% / 4147mV -> 2% / 3450mV`, `0.447%/h` average drain, `5.22%` CPU awake duty cycle / `94.78%` deep sleep, `99.985%` partial-refresh hit rate across 12,929 ordinary minutes, started directly after a Duokan `Exit 4` hot-switch) of full-cycle empirical telemetry in v2.6.5 (`kfc.log`, 16,038 lines):

1. **Fix Pre-Boundary `:59:59` Auto-Sync False Abort (`auto_sync_past_minute_deadline` in `time_sync.sh`)**:
   - **Rationale**: With v2.6.5 reducing hourly `full_refresh` duration to `180–190ms`, top-of-the-hour updates (started `700ms` early) frequently finished at `XX:59:59.52` (~0.5s before `:00:00`) and spawned `time_sync_now "auto"` while the wall clock was still at second `59`. Checking `$(date +%s) % 60 >= 38` mistook `XX:59:59` for `YY:00:59`, immediately aborting Wi-Fi (`59s >= 38s`, 24 occurrences in 9.13 days) and triggering multi-hour failure backoff (`39.0h` / `19.1h` blind drift).
   - **Implementation**: Evaluates the `+38s` / `+40s` minute deadline directly against `CURRENT_FRAME_EPOCH` (`0 <= NOW - CURRENT_FRAME_EPOCH < 60`, with a `< 55` fallback guard when unset), eliminating pre-boundary false aborts and wasted RF power-ups.
2. **Extend Default Second-Wave Wi-Fi Timeout to `26s` (Settings Schema v10)**:
   - **Rationale**: Across 53 successful Wi-Fi associations, connection times clustered into a primary wave (`6–11s`, 45 connects) and a second retry wave (`16–19s`, 7 connects) cut off at `TIME_SYNC_TIMEOUT=20`.
   - **Implementation**: Raises default `TIME_SYNC_TIMEOUT` from `20s` to **`26s`** (auto-migrated for existing `SETTINGS_VERSION < 10` configs using `20s` while preserving custom values and staying 12s ahead of the `38s` minute deadline) to capture second-wave associations and keep time error within `±15s`.

## What changed in 2.6.5 (Eliminate Duokan hot-switch `LD_LIBRARY_PATH`/`LD_PRELOAD` FUSE slowdown & `browserd` leak, 3s sanitization & anti-oscillation drift convergence)

Based on controlled A/B native cold-boot vs Duokan `"Switch to kindle"` (`Exit 4`) system telemetry, eliminating the root causes behind the residual 3x slower full refreshes (`600ms -> 190ms`), elevated awake duty cycle (`4.87s/min -> 2.52s/min`), and `eink_fb_hal` handle leak after hot-switching from Duokan:

1. **Process Environment & Working-Directory Sanitization (`sanitize_process_environment`)**:
   - **Rationale**: A/B capture revealed that Duokan hot-switches leave `framework` and KUAL children inheriting `LD_LIBRARY_PATH=.:/DuoKan/lib/:../lib/:`, `FONTCONFIG_PATH=/DuoKan/res/fontconfig`, KUAL Java's `LD_PRELOAD=/usr/java/lib/libmicrowindowsawt.so`, and `PWD=/mnt/us/extensions/kfc`. Every short-lived child command (`eips`, `date`, `lipc-get-prop`) resolved `.` and preloaded Java AWT through the `/mnt/us` FUSE daemon (`fsp`), adding ~200ms per `exec()`, inflating `fsp` startup CPU 11x (`18.16s` vs `1.66s`), dragging 20s `wait_for_wifi` timeouts to `30–34s`, and stretching awake time to `4.87s/min`.
   - **Implementation**: Clears `LD_LIBRARY_PATH`, `LD_PRELOAD`, and `FONTCONFIG_PATH`, resets `PATH`, and switches CWD to `/tmp` at the top of `main()`. Verified post-Duokan telemetry matched native cold boot: PNG full refresh dropped from **`600ms` to `190ms`**, `start_offset_ms` improved from `+350..+1250ms` to **`-350..+20ms`**, awake time halved to **`2.52s/min` (`4.2%` duty cycle)**, Wi-Fi timeout normalized to `21s`, and `fsp` startup CPU fell 85% (`2.79s`).
2. **Clean `browserd` Teardown (`eink_fb_hal` Refcount `4 -> 3`) & 3s Startup Sanitization**:
   - **Implementation**: Stops `pmond`-managed `/usr/bin/browserd` (`/etc/init.d/browserd stop`, `lipc-set-prop com.lab126.pmond stop browserd`, and `killall -9`), dropping `eink_fb_hal` open handle count back from `4` to native `3`. Replaces the 23-iteration `killall` loop and ~148 `/proc/*/cmdline` `tr` forks (`37s` stall in v2.6.4) with a single multi-argument `killall -9` (also covering `S96rundk`, `usbsingle.sh`, `S95dkupdate`, `S79showmenu`, `usb_switch`, `/test/DKLite`) and a single `ps | awk` pass (`3s`, -92%), while gating verbose diagnostic snapshots behind `DEBUG_LOG=1`.
3. **Anti-Oscillation Steady-State Drift Convergence (`update_adaptive_drift_trim`)**:
   - **Implementation**: Widens steady-state convergence tolerance from `800` to **`1000 PPM`** (retaining the `10s` offset cap and `15s` error fuse) and softens small-residual (`|DRIFT_PPM| < 1500`) step damping from `1/2` to **`1/3`**, preventing single-hour integer quantization noise (~873–885 PPM) from overshooting `trim` and resetting `DRIFT_CONVERGED_STREAK`.

## What changed in 2.6.4 (Remove KUAL `nice=5` CPU handicap, fix reply-FIFO token desync & `/proc` cleanup of Duokan wrapper shells)

Based on 16-hour v2.6.3 empirical telemetry cross-referenced against Duokan `DIAGNOSTIC.log`, resolving the 4x slower screen updates (`80ms` vs `20ms`), `+950ms` boundary latency, and `1.54%/h` drain after a Duokan `"Switch to kindle"` (`Exit 4`) hot-switch:

1. **Restore Normal `nice=0` Priority (`restore_normal_priority`) & Nice-Aware `ondemand` Scaling**:
   - **Rationale**: KUAL Kindlet spawns `start.sh` and children with `nice=5` (Linux CFS weight `335` vs `1024`, a 4.057x CPU disadvantage), while `ondemand` with `ignore_nice_load=1` ignores `nice > 0` work.
   - **Implementation**: Resets `$$` and `RENDER_SERVER_PID` to `nice=0` in `main()` and `sanitize_runtime_environment()`, and sets `ondemand/ignore_nice_load` to `0` while restoring `scaling_max_freq`.

2. **Fix Reply-FIFO (`fd 9`) Token Desynchronization in `wait_renderer_reply()`**:
   - **Rationale**: Skipping the `fd 9` read whenever a fast command pre-created `$STATUS_PATH` left stale tokens in the pipe, causing the next `WAIT_UNTIL` to immediately fall back to 1-second polling (`sleep 1`).
   - **Implementation**: Unconditionally consumes one reply token per request on `fd 9` and blocks on `fd 9` inside the wait loop before any `sleep 1` fallback.

3. **Command-Line `/proc/[0-9]*/cmdline` Cleanup of Duokan `/bin/sh` Wrappers**:
   - **Implementation**: Scans `/proc/[0-9]*/cmdline` to terminate residual `S96DK_run`, `DK_run`, `DK_switch`, `S96boot_finished`, `rundk.sh`, `/DuoKan/`, and `/usr/java/` processes disguised under `sh`, and logs post-sanitization `nice`, CPU governor/frequency, and load average to `kfc.log`.

## What changed in 2.6.3 (7.81-day battery milestone, unified 3600mV low-battery protection & single-step bimodal mode-jump convergence)

Based on 187.44 hours (7.81 days, `100% -> 6%`, `0.501%/h` average drain, `100%` partial-refresh hit rate across `11,061` ordinary minutes) of full-cycle empirical telemetry in v2.6.2 (`kfc.log`, 15,866 lines):

1. **Unified `3600mV` Low-Battery Auto-Sync Protection Once Calibrated**:
   - **Rationale**: Previously, skipping automatic background Wi-Fi below `3600mV` (~12% battery) required `DRIFT_CONVERGED_STREAK >= 2`. A late-discharge retry near `9%` when `streak < 2` fell back to `3550mV`, collapsing terminal voltage to `3530mV` and inducing PMIC brownout wakes.
   - **Implementation**: Applies the `3600mV` auto-sync floor whenever `DRIFT_CONVERGED_STREAK >= 1` or a calibrated non-zero `ADAPTIVE_PPM_TRIM` exists, reserving `3550mV` strictly for uncalibrated cold starts and manual key syncs.

2. **Single-Step Bimodal Crystal Mode-Jump Convergence (`|DRIFT_PPM| >= 8000`)**:
   - **Rationale**: Telemetry captured an abrupt hardware 32.768 kHz RTC bimodal resonance mode jump from `-5249 PPM` to `+7500 PPM` (`residual=+12,657 PPM`), which took 3–4 hours to settle under the `80%` damping and `10,000 PPM` step cap.
   - **Implementation**: Adds an undamped `100%` step branch (clamped to `+/-16000 PPM`) when observed `|DRIFT_PPM| >= 8000` over `>= 1800s` of actual sleep, snapping directly onto the new crystal mode in a single calibration.

## What changed in 2.6.2 (Universal Wi-Fi timeout backoff, post-sync frame preparation & diurnal drift tolerance)

Based on 59.1 hours of empirical telemetry forensics (`kfc.log`, 5,028 lines) and external verification:

1. **Universal Wi-Fi Failure Backoff (`WIFI_FAIL_STREAK`) Independent of Convergence**:
   - **Rationale**: In v2.6.1, Wi-Fi failure backoff was gated behind `DRIFT_CONVERGED_STREAK >= 2`. When the clock was not yet converged or recovering from thermal drift, router outages caused 20s RF scans every hour (23 timeouts in 59 hours, 460s RF awake), rapidly depleting battery.
   - **Implementation**: Elevated `WIFI_FAIL_STREAK > 0` progressive backoff (`1h -> 2h -> 3h -> 4h`) to top priority, completely decoupled from convergence state. Protects battery during extended network outages while resuming immediately once Wi-Fi reconnects.

2. **Explicit Next-Minute Card Preparation After Time Sync (`prepare_next_minute`)**:
   - **Rationale**: When an hourly sync finished and the current displayed frame was kept (`should_keep_displayed_frame_after_sync`), the next minute's card was not explicitly pre-rendered, causing a frame miss at 01:02 and triggering an emergency full PNG fallback (+3.8s delay and high CPU load).
   - **Implementation**: Added explicit `prepare_next_minute "$DISPLAY_SLOT"` after keeping the displayed frame to ensure Lua worker state stays synchronized.

3. **Decoupled Error Fuse & Diurnal Crystal Drift Tolerance (`CONVERGED_PPM_LIMIT=800`)**:
   - **Rationale**: Diurnal ambient temperature swings cause up to $\pm 600\text{ PPM}$ natural frequency drift in the 32.768 kHz RTC crystal. The previous 350 PPM and 5s bounds caused perpetual oscillation between 1-hour calibration and cruise mode.
   - **Implementation**: Widened `CONVERGED_PPM_LIMIT` to 800 PPM with dynamic offset tolerance (`2s ~ 10s`), and decoupled the 15s error fuse so `streak=0` triggers immediately upon reading large offsets regardless of sample eligibility.

4. **Dynamic Wake Lead for Slow RTC Crystals (`EFFECTIVE_PPM < -3000`)**:
   - **Rationale**: When the crystal runs slow, hardware RTC alarms trigger late in physical time, causing wakeups to occasionally cross the `:00` boundary (+1.11s).
   - **Implementation**: Dynamically extends the wake lead to 3 seconds (`EFFECTIVE_WAKE_LEAD=3`), providing ample margin for sub-second `usleep` alignment.

## What changed in 2.6.0 (Duokan hot-switch runtime sanitization, pre-SNTP jump capture, accuracy-gated Wi-Fi power saving & RAM log buffering)

Based on 57.1 hours of empirical runtime telemetry (`kfc.log`, 4,466 lines) and Duokan (`DK_System`) cross-system startup forensics:

1. **Startup Runtime Environment Sanitization (`sanitize_runtime_environment`)**:
   - **Rationale**: When the Kindle boots into Duokan (`DK_System`) after battery depletion and is hot-switched back to the native Kindle OS via Duokan's "Switch to Kindle" menu option without a cold reboot, residual Duokan daemons (`KindleApp`, `ebook`, `UsbSignal.bin`, `BatterySignal.bin`, `Charging.bin`, `notCharging.bin`, `PowerState.bin`, `suspending.bin`, `lipc-wait-event`) and non-Upstart native `cvm` / indexer processes survive `/etc/init.d/framework stop`, causing 100% CPU contention and 4x–5x slower `/mnt/us` FAT32 I/O (`eips` full refresh `1340ms` vs `250ms`, doubling active power draw).
   - **Implementation**: `main()` calls `sanitize_runtime_environment()` immediately after stopping `framework` to terminate all residual Duokan daemons and stray native framework/indexer processes (`cvm`, `mesquite`, `webreader`, `phd`, `tmd`) and enforce the `ondemand` CPU scaling governor.

2. **Pre-SNTP `wifid` Clock Jump Capture (`--pre-jump`) & Sub-Second Remainder (`DRIFT_REMAINDER_MS`) Folding**:
   - **Rationale**: Kindle's native `wifid` occasionally steps the system clock while `wait_for_wifi()` is associating (before `sntp.lua` queries NTP), causing `sntp.lua` to measure a false `~0ms` offset and skip drift calibration. In addition, unapplied sub-second drift remainders (`DRIFT_REMAINDER_MS`) could push 1-hour offsets slightly past the convergence threshold.
   - **Implementation**: `time_sync_now()` compares `(POST_WIFI_EPOCH - PRE_WIFI_EPOCH)` against monotonic `WIFI_CONNECT_SEC` (`/proc/uptime`) and passes any `>= 2s` jump via `--pre-jump=<sec>` to `sntp.lua`. `update_adaptive_drift_trim()` also folds `DRIFT_REMAINDER_MS` into `EFFECTIVE_OFFSET_MS` when evaluating real sleep intervals (`EFFECTIVE_SLEPT_SEC >= 300`).

3. **Accuracy-Gated Wi-Fi Timeout Backoff & Low-Battery Protection (`WIFI_FAIL_STREAK`)**:
   - **Rationale**: Repeated 20–38s Wi-Fi timeouts during router outages and high-current Wi-Fi bursts below `3600mV` drain significant battery, but Wi-Fi must never be backed off or disabled before the clock is proven accurate.
   - **Implementation**: Strictly gated on **`DRIFT_CONVERGED_STREAK >= 2`** (at least two consecutive verified accurate syncs):
     - **While unconverged (`streak < 2`)**: Always retries every `1` hour at `:00` down to `3550mV` to prioritize time accuracy.
     - **Once converged (`streak >= 2`)**: Uses the 6-hour cruise interval, backs off progressively (`1h -> 3h -> full interval`) if scheduled Wi-Fi syncs time out repeatedly (`WIFI_FAIL_STREAK`), and skips automatic Wi-Fi below `3600mV` (~12% battery) while local drift compensation is verified accurate.

4. **Repeated Non-Key Early Hardware Wake Storm Guard (`EARLY_WAKE_COUNT_IN_MINUTE`)**:
   - **Implementation**: Limits the 2-second fast re-suspend on non-key early hardware wakes (`RTC_WOKE_EARLY=1`) to once per minute; if a persistent PMIC low-battery interrupt wakes the kernel again within the same minute, `wait_for_event_or_minute()` holds awake for `IDLE_SUSPEND_SECONDS` (`15s`) to prevent 8–9 suspend/resume cycles inside one minute.

5. **RAM-Buffered Per-Minute Logging (`/tmp/kfc/kfc.log.buf`) & Hot-Path Fork Reduction**:
   - **Implementation**: Buffers routine `:01..:59` logs in `/tmp/kfc/kfc.log.buf` (`tmpfs` in RAM) and flushes to `/mnt/us/extensions/kfc/logs/kfc.log` at `:00`, on key events, around SNTP syncs, on exit, or immediately when battery `< 3600mV`, eliminating ~98% of FAT32 flash writes. Moved `full_refresh` logging outside the timed `eips` block and removed redundant `date +%s` forks when `DEBUG_LOG=0`.

## What changed in 2.5.9 (7.75-day full-cycle telemetry refinements: multi-hour convergence retention, zero backward double-refresh & non-key wake filtering)

Based on a complete 186.1-hour (7 days 18 hours, `100% -> 3%`, 14,581 log lines) single-charge runtime log on v2.5.8:

1. **Multi-Hour Convergence Retention (`CONVERGED_MAX_OFFSET_MS`) & 24-Hour Calibration Window**:
   - **Rationale**: `update_adaptive_drift_trim()` previously enforced a static `|OFFSET_MS| <= 2000` (2.0s) cap regardless of elapsed sleep time. Once `DRIFT_CONVERGED_STREAK=2` switched auto-sync to `6` hours (`~20,745s` sleep), an accurate residual drift of `283 ppm` (`< 1s/hr`) accumulated `5,879ms > 2,000ms` over 6 hours, falsely resetting `DRIFT_CONVERGED_STREAK=0` back to 1-hour sync.
   - **Implementation**: Scaled `CONVERGED_MAX_OFFSET_MS` proportionally to sleep duration (`duration * 350 / 1000`, with a `2,000ms` floor for 1-hour intervals), widened the rate bound to `350 ppm` to absorb 1-second integer `date +%s` quantization noise, and extended the valid calibration window from 8 hours (`28,800s`) to 24 hours (`86,400s`).

2. **Eliminated Backward `:00 -> :59 -> :00` Double Full Refresh After Top-of-the-Hour Sync (`should_keep_displayed_frame_after_sync`)**:
   - **Rationale**: When background SNTP sync completed ~9s after the `:00` full refresh and stepped a fast clock backward by 10–28s into `:59:32 ~ :59:59`, `CURRENT_MIN != CURRENT_FRAME_EPOCH` caused the clock to flash back to `:59` with a full PNG refresh and then perform a second full PNG refresh at `:00` a few seconds later.
   - **Implementation**: Added `should_keep_displayed_frame_after_sync()` to keep the already-displayed `:00` frame and pre-rendered `:01` partial frame whenever an automatic sync steps the clock into the final 45 seconds before `CURRENT_FRAME_EPOCH`, clearing stale monotonic boundary estimates so `:01` schedules cleanly.

3. **Filtered Non-Key Hardware Wakes from the 15s Interactive Awake Window**:
   - **Rationale**: At low battery (`< 19%`), PMIC voltage threshold interrupts occasionally woke the kernel 2–3s after suspend without any physical key press, previously triggering the full 15s `IDLE_SUSPEND_SECONDS` interactive window.
   - **Implementation**: After `pause_briefly` (`100ms`), `wait_for_event_or_minute()` checks `[ -f "$KEY_EVENT_FILE" ]`; genuine key wakes keep the 15s window, while non-key hardware wakes use a brief 2s settle before re-suspending.

4. **Aligned `LATEST_SUSPEND_CLOCK` with Minimum 5s RTC Alarm Guard**:
   - **Implementation**: Updated `LATEST_SUSPEND_CLOCK=$((WAKE_CLOCK - 4))` to match `try_rtc_suspend()`'s `>= 5s` minimum alarm check, eliminating spurious `RTC suspend unavailable` warnings and `sleep 1` delays when an early wake at `:57` is set back 1s to `:56`.

## What changed in 2.5.8 (Duplex reply pipe, FFI microsecond alignment & physical waveform settle guard)

Based on kernel `/proc/uptime` profiling showing that Kindle 4's BusyBox 1.7.2 (which lacks `usleep` and fractional `sleep`) forced every `sleep_ms` and `pause_briefly` call to sleep a full 1000ms (`sleep 1`), keeping the CPU awake for ~6.0s per minute:

1. **Duplex Reply Pipe (`RENDER_REPLY_FIFO`) for Zero-Latency IPC**:
   - Added a response notification pipe (`render.reply`, `fd 9`) so `wait_renderer_reply()` wakes immediately upon request completion (`0.5ms` for `ADJUST`, `2ms` for `PREPARE`, `20–80ms` for `DISPLAY`) instead of sleeping 1 full second on every IPC call.

2. **Synchronous In-Process Pre-rendering & E Ink Physical Waveform Settle Guard (`DISPLAY_SETTLE_DEADLINE_CS`)**:
   - When the persistent renderer is active, `PREPARE` runs synchronously in 2ms (overlapping with the hardware E Ink scan) without forking a background subshell or polling in `wait_for_event_or_minute()`.
   - Because Kindle 4's `FBIO_EINK_UPDATE_DISPLAY_AREA` ioctl returns asynchronously in `20–30ms` while the physical waveform takes `PARTIAL_REFRESH_DURATION_MS=800` (`1400ms` full), `try_rtc_suspend()` waits via `usleep` (0% CPU) until `DISPLAY_SETTLE_DEADLINE_CS` (`refresh_start + 1000ms` partial / `1600ms` full, including `200ms` charge-pump discharge margin) before entering deep `mem` suspend at `:00.6s` (instead of `:03.5s`), eliminating vertical scanline artifacts while saving ~3s of awake time every minute.

3. **LuaJIT FFI Microsecond Timing (`WAIT_UNTIL` & `SLEEP_MS`) & Short-Alarm Guard**:
   - Integrated C `gettimeofday` and `usleep` in `render_server.lua` to eliminate both the `date +%s` whole-second truncation jitter (`0~990ms`) and the BusyBox `sleep 1` overshoot (`+420ms`).
   - Preserved `RTC_WAKE_LEAD_SECONDS=2` to absorb hardware wake jitter and raised minimum RTC suspend threshold from `2s` to `5s` to avoid `mxc_rtc.0` short-alarm stalls.

4. **Convergence-Gated Auto-Sync Interval (`DRIFT_CONVERGED_STREAK`), Actual Sleep Denominator & Zero-Fork Hot Path**:
   - **Hourly Sync Until Converged**: Tracks consecutive accurate syncs (`|DRIFT_PPM| <= 350` and offset $\le 5\text{s}$) via `DRIFT_CONVERGED_STREAK`. While `< 2`, sync runs every `1` hour to rapidly converge; once `>= 2` consecutive syncs are accurate, it switches to `AUTO_TIME_SYNC_INTERVAL_HOURS` (`2` hours default, capped at 2 hours max blind window) and instantly trips an error fuse back to `1` hour if drift exceeds 15 seconds; completely removes the 120s calibration drop to prevent deadlocks under large temperature swings.
   - `update_adaptive_drift_trim()` now computes residual `DRIFT_PPM` against accumulated RTC sleep seconds (`ACCUMULATED_SLEPT_SECONDS`) rather than total wall-clock elapsed time.
   - Replaced `$(cat ...)` and `$(printf ...)` in per-minute hot paths with shell builtins (`read -r` and parameter expansion) and moved log truncation checks to once per hour, eliminating ~55,000 child process forks per day.

5. **Rejected Suspend `ash` Crash Guard & Orphaned RTC Alarm Cleanup**:
   - **Rationale**: When auto-sync times out and shuts down Wi-Fi, calling `try_rtc_suspend` while the wireless SDIO driver (`ar6000`) is tearing down causes the kernel to reject `echo mem`. In Kindle 4's BusyBox 1.7.2, the builtin `echo` returns the raw write failure code `-1`, which `ash` treats as a fatal `Illegal number: -1` error, abruptly terminating `start.sh`. The exit trap triggers `cleanup()`, relaunching the native Kindle framework ("jumped out of the clock"). Meanwhile, the active hardware RTC alarm remains armed in the PMIC; when it fires seconds later during Java framework initialization, the unexpected hardware interrupt causes a hard kernel/PMIC lockup ("frozen, requiring hard reboot").
   - **Implementation**:
     - Sanitized `SUSPEND_RAW_STATUS` in `try_rtc_suspend` to valid exit codes (`0..255`, mapping negative numbers to `1`) and disarms the hardware RTC alarm (`echo -n 0 > "$RTC_PATH"`) immediately upon suspend rejection.
     - Added a 3.0-second driver settle grace period (`WIFI_SETTLE_DEADLINE_CS = now + 300`) after disabling Wi-Fi in `finish_time_sync()` to guarantee the network driver has finished powering down before any suspend is attempted.
     - Added explicit hardware RTC alarm disarm in `cleanup()` before starting `/etc/init.d/framework` to eliminate orphaned interrupt lockups during boot.

## What changed in 2.5.7 (Fix pre-render epoch mismatch, remove 1s post-wake delay & lock hourly battery)

Based on 46 hours of empirical runtime telemetry (`kfc.log`, 4,844 lines):

1. **Fixed Pre-rendered Frame Rejection (`next-minute frame rejected`) & Hourly Sync Collisions**:
   - **Rationale**: In 2.5.6, shifting `NEXT_DISPLAY_CLOCK`, `NEXT_FRAME_EPOCH`, and `CURRENT_FRAME_EPOCH` by `DRIFT_ADJUST_SECONDS` (`+1s` every 3–4 minutes) broke the `epoch % 60 == 0` invariant. This caused 606 pre-rendered frames to be rejected and re-rendered synchronously as full PNGs (~7–10s awake each), walked `NEXT_DISPLAY_CLOCK` into `:30s ~ :58s` where hourly auto-sync immediately hit the `:38s` hard deadline, and canceled out the drift compensation in relative sleep calculations.
   - **Implementation**: Kept all virtual display and frame epochs strictly aligned to `:00` minute boundaries, and instead cleared `REFRESH_BOUNDARY_UPTIME_CS` and `REFRESH_PLANNED_START_UPTIME_CS` after drift adjustments so uptime boundary targets recalculate cleanly.

2. **Eliminated 1000ms Post-Wake Delay on BusyBox 1.7.2**:
   - **Rationale**: Kindle 4's BusyBox 1.7.2 lacks `usleep` and fractional `sleep`, so `pause_briefly()` falls back to `sleep 1` (1000ms). Running `pause_briefly` unconditionally after scheduled RTC wakes delayed `rtc_late=1` wakes past the `:00` boundary (`start_offset_ms=1420ms`).
   - **Implementation**: Moved `pause_briefly` inside the `RTC_WOKE_EARLY=1` branch so normal scheduled RTC wakes proceed immediately to centisecond `/proc/uptime` alignment.

3. **Locked Hourly OCV Battery Across Mid-Hour Redraws**:
   - **Implementation**: Preserved `CURRENT_FRAME_BATTERY` in `render_current_frame()` and `publish_minute_frame()` fallback so post-sync re-anchors and fallback renders never re-sample transient Wi-Fi load droop.

## What changed in 2.5.6 (Zero dropped frames, OCV battery sampling & doubled battery life)

Based on 52.7 hours of empirical runtime telemetry (4,688 log lines):

1. **Zero Dropped Frames & Non-blocking Hourly Sync**:
   - **Rationale**: In previous releases, the main loop synchronously blocked on Wi-Fi sync during `:00`. When network latency exceeded 1 minute, the clock crossed `:01:00` and advanced the display target directly to `:02:00`, completely skipping `:01` (e.g. `18:01` and `21:01` were dropped entirely from display).
   - **Implementation**:
     - **Pre-render First**: Immediately dispatches the `XX:01` pre-render (~80ms) upon finishing the `XX:00` full refresh, ensuring digit cards are ready before Wi-Fi starts.
     - **Asynchronous Sync**: Auto-sync runs in the background without blocking the main event scheduler.
     - **Hard Minute Deadline**: Strict `:40` second deadline in `time_sync.sh` aborts sync and turns off Wi-Fi before reaching the minute boundary.
     - **Smooth Re-anchor**: Synchronizing within the same minute updates scheduling without flashing the screen; cross-minute syncs immediately display the current minute rather than skipping ahead.

2. **Open-Circuit Voltage (OCV) Battery Sampling & Eliminated `:01` Full Refresh**:
   - **Rationale**: Concurrent Wi-Fi transmission drew 300mA pulses causing ~80mV transient IR drop, yielding erroneous battery percentages (e.g. 100% -> 92% -> 100%). Furthermore, updated battery levels forced a redundant full PNG refresh at `:01`, triggering a 2.7s latency spike at `:02`.
   - **Implementation**:
     - Samples quiet open-circuit voltage (OCV) upon waking from 53s deep sleep before enabling Wi-Fi or refreshing the screen, eliminating the redundant full refresh at `:01`.
     - Set default `BATTERY_REFRESH_SETTLE_SECONDS` to `0`, saving 25 seconds of awake time every hour.
     - Added monotonic discharge filter when not actively charging.

3. **Eliminated 420ms / 1420ms Dual-Peak Latency**:
   - Synchronized `NEXT_DISPLAY_CLOCK` and frame epochs with `DRIFT_ADJUST_SECONDS` during setback corrections, removing the 1000ms schedule offset artifact.

4. **Substantially Extended Battery Life (~46h to 100-140+ Hours / 4-6 Days)**:
   - Since `learned_ppm.trim` is fully converged and stored in flash, default `AUTO_TIME_SYNC_INTERVAL_HOURS` is increased from `1` to `4` (75% less Wi-Fi traffic).
   - `TIME_SYNC_TIMEOUT` reduced to 20s; `RTC_WAKE_LEAD_SECONDS` tuned to 2s.
   - Low-battery damping protects converged trim below 3600mV.

## What changed in 2.5.5 (Forced top-of-the-hour sync, dynamic damping factor & persistent trim)

Based on the 48.5-hour empirical run revealing cold-start startup gaps and convergence lag:

1. **Forced Top-of-the-Hour Auto-Sync**:
   - **Rationale**: Startup sync previously set `LAST_AUTO_SYNC_EPOCH`, causing the first top-of-the-hour (e.g. 19:00 after 18:27 boot) to be skipped because 55 minutes had not elapsed, running on the wrong drift baseline for 93 minutes.
   - **Implementation**: Startup sync records its own cooldown timestamp (`LAST_SYNC_EPOCH`). The first `:00` after boot and every hourly sync with `AUTO_TIME_SYNC_INTERVAL_HOURS=1` is forced to trigger whenever 300 seconds have passed since boot or manual sync. Minimum calibration interval is also lowered to 600s (10 minutes) so the first top-of-the-hour immediately adapts.

2. **Dynamic Damping Factor (Fast Cold-Start Convergence)**:
   - **Rationale**: Fixed 0.5 damping required 5-6 hours to close a 10000+ PPM initial error gap.
   - **Implementation**: Step scaling adapts dynamically:
     - Large residuals ($|\Delta \text{PPM}| \ge 3000$): 80% step (`DRIFT_PPM * 4 / 5`, capped at 10000 PPM), converging in 1-2 hours instead of 5-6 hours.
     - Transition zone ($1500 \le |\Delta \text{PPM}| < 3000$): 60% step (`DRIFT_PPM * 3 / 5`).
     - Steady state ($|\Delta \text{PPM}| < 1500$): 50% critical damping (`DRIFT_PPM / 2`) to reject noise.

3. **Persistent Learned Trim across Reboots**:
   - **Rationale**: Storing trim in RAM (`/tmp`) lost learned calibration upon power-off or restart.
   - **Implementation**: The converged trim is saved to flash (`learned_ppm.trim`) and automatically restored on startup, achieving steady-state accuracy from minute 1.

## What changed in 2.5.4 (Voltage-independent closed-loop drift model & signed PPM)

Based on a complete 137-hour empirical discharge run (96 successful hourly syncs), this release completely decouples drift correction from battery voltage and redesigns the closed-loop controller:

1. **Removed Voltage-Scaled PPM Lookup Curve**:
   - **Rationale**: Reconstructed uncompensated crystal drift showed that drift regimes (switching between -13 s/h and +22 s/h) do not correlate with battery voltage (even at 3700~3567mV, the clock ran fast by ~20 s/h, where 2.5.2 suppressed compensation to 0). Drift regime transitions coincided with integer-second truncation shifts in `rtc_late`, not cell voltage.
   - **Implementation**: The feedforward voltage curve is replaced by a fixed baseline estimate (default 5400 PPM), with the closed-loop learner directly tracking the active regime.

2. **Signed PPM Compensation (Forward Clock Adjustments for Slow Regimes)**:
   - **Rationale**: During real-world testing, the device entered an extended slow regime (~-10 s/h). Because previous versions enforced `EFFECTIVE_PPM >= 0` (setback only), no compensation could be applied to a slow clock.
   - **Implementation**: Effective PPM range expanded to `[-8000, +12000] PPM`. Added `calc_drift_adjustment()` helper with signed millisecond remainder carry. When effective PPM is negative, the clock is adjusted forward after suspend.

3. **Anti-Windup Bounds and Wider Learning Steps**:
   - **Rationale**: Legacy trim limits ($\pm 3000$) and step caps (1500 PPM) caused the integrator to take hours to reach target values during regime changes, while risking integral windup in uncorrectable directions.
   - **Implementation**: Step cap increased to 6000 PPM, and trim range dynamically matches the effective PPM limits (`TRIM_MAX = DRIFT_PPM_MAX - BASE_PPM`, `TRIM_MIN = DRIFT_PPM_MIN - BASE_PPM`). In offline trace replay, this reduced mean absolute hourly error from 8.5 s/h to 5.0 s/h.

## What changed in 2.5.3 (Closed-loop adaptive PPM drift calibration)

To address individual crystal variations, ambient temperature fluctuations, and crystal aging, this release introduces **closed-loop adaptive learning based on measured NTP offsets** (`AUTO_DRIFT_CALIBRATION=1`) on top of 2.5.2's feedforward voltage curve:

1. **Closed-Loop Dynamic PPM Drift Calibration**:
   - **Rationale**: While 2.5.2 provided an accurate voltage-based baseline curve (5400 PPM), individual 32.768kHz crystals exhibit manufacturing tolerances ($\pm 5\sim 10\text{ PPM}$), and ambient room temperature swings (day/night) cause persistent frequency drift. A purely static feedforward lookup would still accumulate drift over weeks of operation.
   - **Implementation**:
     - `sntp.lua` records the elapsed interval $T_{\text{elapsed}}$ and measured residual offset $\Delta t$ at each successful sync, computes the actual drift rate $\Delta \text{PPM} = \frac{-\Delta t}{T_{\text{elapsed}}} \times 10^6$, and writes it to `/tmp/kfc/last_sntp_sync`.
     - `start.sh` calculates a damped adjustment step ($\alpha = 0.5$, $\text{Step} = \Delta \text{PPM} / 2$, clamped to $\pm 1500\text{ PPM/hr}$) to calibrate smoothly without overshooting or hunting.
     - Adds accumulated integral trim $\text{Trim}$ ($[-3000, +3000]\text{ PPM}$) onto the feedforward baseline:
       $$\text{Effective PPM} = \text{clamp}(\text{Base}(V) + \text{Trim}, 0, 8000)$$
     - Recalculates effective PPM on each resume from RTC suspend, achieving per-device zero-drift operation.
2. **Robust Bounds and Offline Stability**:
   - Updates only when sync intervals are between 30 minutes and 3 hours ($1800\text{s} \le T_{\text{elapsed}} \le 10800\text{s}$) with sane offsets ($|\Delta t| \le 60\text{s}$).
   - If Wi-Fi fails or the device is offline, the last converged trim value is maintained without loss or degradation.
   - Settings schema upgraded to `SETTINGS_VERSION=6` with `AUTO_DRIFT_CALIBRATION=1` enabled by default.

## What changed in 2.5.2 (PPM curve optimization & brownout protection)

Based on a complete 150-hour (6.21-day) empirical discharge test, this release fine-tunes crystal oscillator drift compensation across voltages and adds low-battery shutdown prevention:

1. **Piecewise Continuous Voltage-Scaled PPM Drift Compensation**:
   - **Rationale**: Telemetry revealed the 32.768kHz crystal runs fast by ~18.5s/h at high battery voltage ($\ge 4050\text{mV}$). The legacy default of `PPM=1414` only set back ~4.8s/h, leaving ~13.7s/h fast drift. Across the transition zone ($3950 \sim 4050\text{mV}$), drift reduces linearly to 0s/h at ~3960mV before crystal inversion.
   - **Implementation**: Added `calc_effective_ppm()` and raised the reference default from 1414 to **5400**:
     - $\ge 4050\text{mV}$: Full baseline PPM (5400, compensating ~18.3s/h fast drift, minimizing error to $\pm 1\text{s}$)
     - $3950\text{mV} \sim 4050\text{mV}$: Linearly ramps from 0 to full PPM (e.g., 2700 PPM at 4000mV, compensating ~9.1s/h drift)
     - $< 3950\text{mV}$: Completely suppressed (`EFFECTIVE_PPM=0`) to avoid compounding low-voltage crystal lag
     - Custom `RTC_DRIFT_COMPENSATION_PPM` in `settings.conf` scales proportionately.

2. **Low-Battery Wi-Fi Inrush Protection (Brownout Prevention)**:
   - **Rationale**: In real-world battery exhaustion tests, initiating Wi-Fi at 3432mV (3%) drew a 200–300mA inrush current spike that caused cell voltage sag to breach the PMIC low-voltage cutoff, causing an abrupt brownout.
   - **Implementation**: Hourly auto-sync now inspects cell voltage; if $< 3550\text{mV}$ (~7% battery), it skips Wi-Fi activation and relies on local RTC suspend, allowing the device to safely drain its remaining capacity.

## What changed in 2.5.1 (Field-tested fixes & optimizations)

Based on a 144.5-hour (~6-day) complete discharge run and long-term diagnostic telemetry, this release addresses battery percentage distortion, missed hourly NTP synchronizations, and low-voltage clock drift:

1. **Empirical Voltage-Based Battery Percentage Model (Fixes persistent 0% bug)**:
   - **Rationale**: The Kindle 4 fuel gauge coulomb counter (`gasgauge-info -c`) suffers from severe charge-integration decay during frequent Suspend-to-RAM cycles and on aging batteries. In a 144.5-hour discharge test, the coulomb counter dropped to 0% after just 18 hours (with cell voltage still at 4038mV), leaving the clock running for another 127 hours (88% of total battery life) displaying 0%. Physical cell voltage does not drift with sleep cycles.
   - **Implementation**: Added `get_battery_voltage()` (`gasgauge-info -v` and sysfs fallback) and `calc_battery_from_voltage()`. Implemented a calibrated piecewise non-linear interpolation model ($\ge 4120\text{mV} \to 100\%$, $4050\text{mV} \to 85\%$, $3950\text{mV} \to 70\%$, $3850\text{mV} \to 55\%$, $3770\text{mV} \to 40\%$, $3700\text{mV} \to 25\%$, $3620\text{mV} \to 15\%$, $3520\text{mV} \to 5\%$, $3420\text{mV} \to 1\%$, shutdown cutoff ~3413mV). `get_battery_level()` now prioritizes physical voltage, using the coulomb counter only as a fallback.

2. **Fixed Hourly Auto-SNTP Interval Boundary Skip Bug**:
   - **Rationale**: Periodic synchronization runs on the hour, but Wi-Fi initialization, DHCP, and SNTP take 6–10 seconds, landing completion around `XX:00:07`. When the next top-of-hour arrives, elapsed time is ~3593 seconds ($< 3600\text{s}$), causing the check to falsely report that the interval has not yet elapsed and skipping the hour, turning a 1-hour interval into a 2-hour interval.
   - **Implementation**: Added a 300-second (5-minute) threshold margin (`AUTO_TIME_SYNC_INTERVAL_HOURS * 3600 - 300`) to guarantee reliable hourly execution.

3. **Voltage-Adaptive RTC Drift Compensation Suppression**:
   - **Rationale**: Physical measurements showed the 32.768kHz crystal oscillator frequency shifts with battery voltage. While the battery is full ($\ge 3950\text{mV}$), the crystal runs fast, and `PPM=1414` setback (~5s/h) works well. At lower voltages ($< 3950\text{mV}$), the hardware oscillator naturally slows down (~15s/h slow). Continuing to apply a 5s/h setback added unnecessary reverse lag (leading to +21s/h lag).
   - **Implementation**: The RTC drift logic dynamically reads `$RUNTIME_DIR/battery.volt` and suppresses setback (`EFFECTIVE_PPM=0`) below 3950mV.

4. **Continuous Physical Voltage Telemetry & IPC**:
   - **Rationale**: Enables battery health tracking and exports voltage state across subshells.
   - **Implementation**: Logs physical millivolts at startup and hourly sampling windows (e.g. `battery refresh sample: old=85 new=85 (4052mV)`) and records to `$RUNTIME_DIR/battery.volt`.

## What changed in 2.5.0

- Added configurable periodic SNTP synchronization, checked hourly and scheduled from the last successful synchronization.
- Added passive NTP offset checks and configurable `RTC_DRIFT_COMPENSATION_PPM` suspend-clock compensation.
- Wi-Fi shutdown now also applies the Kindle hardware RF-kill property.
- Wi-Fi, synchronization, and battery-settle durations use monotonic `/proc/uptime` measurements and are unaffected by SNTP wall-clock steps.
- Idle suspend now starts after 15 seconds; the hourly full refresh waits 25 seconds for one final battery sample without per-second queries or logs.
- Fixed `--check-only` modifying system time and positive synchronization intervals always running every hour.
- Increased the log limit to 4 MiB and upgraded the settings schema to version 5.

See [CHANGELOG.md](CHANGELOG.md) for the complete release notes.

## Features

- Four screen orientations
- 12-hour and 24-hour formats
- Light and dark themes
- Gregorian date, weekday, Chinese lunar date, and battery percentage
- ByteDance Douyin Sans font
- Changed-digit pre-rendering and direct partial framebuffer refreshes
- Clear-then-redraw full refresh at startup, every hour, and after successful synchronization
- Back forces a full refresh; Home safely exits
- Keyboard-key manual synchronization directly through KOReader LuaSocket SNTP
- Configurable periodic synchronization and optional passive hourly offset checks
- Alibaba Cloud NTP defaults: `ntp1.aliyun.com`, `ntp2.aliyun.com`, and `ntp.aliyun.com`
- Persistent settings and physical-key shortcuts
- First-frame validation before the Kindle framework is stopped
- Wi-Fi off while the clock runs, temporarily enabled for synchronization, and restored to its launch-time state on exit
- RTC Suspend-to-RAM after 15 seconds without a physical-key press; the power button wakes the Kindle and restarts the awake interval
- A persistent renderer avoids loading KOReader graphics libraries and rebuilding digit cards every minute
- Runtime frames, PIDs, and events in `/tmp/kfc`; persistent USB-visible logs in `kfc/logs`

## Tested setup

- Kindle 4 Non-Touch
- Firmware 4.1.4
- Jailbreak and [KUAL](https://www.mobileread.com/forums/showthread.php?t=203326)
- [KOReader](https://github.com/koreader/koreader) installed at `/mnt/us/koreader`

Other Kindle models use different resolutions, framebuffer rotations, and key codes and are not currently supported.

## Installation

1. Download and extract the latest ZIP from [Releases](https://github.com/Arrow36/kindle4-flip-clock/releases).
2. Copy the complete `kfc` directory to the Kindle's `extensions` directory.
3. Verify that the final path is `/mnt/us/extensions/kfc`.
4. Safely eject the Kindle.
5. Select `kfc` in KUAL.

Do not rename the `kfc` directory; the current scripts use an absolute path.

### Upgrading from an older release

Version 2.2.3 renamed the extension directory from `kclock` to lowercase `kfc`. Exit the running clock and back up `settings.conf` before upgrading. Version 2.5.0 uses settings schema 5 and adds automatic synchronization, RTC drift compensation, and new power defaults. Remove `/mnt/us/extensions/kclock` only after the new version starts correctly.

## Physical-key shortcuts

| Key | Action | K4NT key code |
|---|---|---:|
| Left previous-page | Previous screen orientation | 193 |
| Left next-page | Next screen orientation | 104 |
| Right previous-page | Toggle light/dark theme | 109 |
| Five-way center | Toggle 12/24-hour format | 194 |
| Keyboard | Synchronize time now | 29 |
| Menu | Show/hide shortcut help | 139 |
| Back | Clear and force a complete redraw | 158 |
| Home | Exit | 102 |

The directional pad and right next-page key are currently unassigned.

## Configuration

`kfc/settings.conf` contains:

```sh
SETTINGS_VERSION=14
ORIENTATION=landscape_left
HOUR_MODE=24
THEME=dark
TIMEZONE=CST-8
TIME_SYNC_TIMEOUT=20
NTP_SERVERS="ntp1.aliyun.com ntp2.aliyun.com ntp.aliyun.com"
AUTO_TIME_SYNC_INTERVAL_HOURS=2
AUTO_TIME_CHECK_HOURLY=0
RTC_DRIFT_COMPENSATION_PPM=5400
AUTO_DRIFT_CALIBRATION=1
IDLE_SUSPEND_SECONDS=15
RTC_WAKE_LEAD_SECONDS=2
PARTIAL_REFRESH_DURATION_MS=800
FULL_REFRESH_DURATION_MS=1800
BATTERY_REFRESH_SETTLE_SECONDS=0
DEBUG_LOG=0
LOG_MAX_BYTES=4194304
```

`TIMEZONE` uses POSIX TZ syntax. Note that the sign is reversed compared with the usual UTC notation; UTC+8 is written as `CST-8`. `TIME_SYNC_TIMEOUT` accepts 10–180 seconds. `AUTO_TIME_SYNC_INTERVAL_HOURS` accepts 0–72 (`0` disables it), `AUTO_TIME_CHECK_HOURLY=1` enables passive checks, and `RTC_DRIFT_COMPENSATION_PPM=0` disables all drift compensation. `AUTO_DRIFT_CALIBRATION=1` enables closed-loop adaptive drift learning from hourly NTP offsets (tracking both fast and slow regimes); `0` uses only the static baseline estimate. `IDLE_SUSPEND_SECONDS` accepts 5–3600 seconds, `RTC_WAKE_LEAD_SECONDS` accepts 1–10 seconds, both fixed refresh-duration estimates accept 100–5000 milliseconds, and `BATTERY_REFRESH_SETTLE_SECONDS` accepts 0–50 seconds.

## Rendering

The extension uses KOReader's LuaJIT, FreeType, and BlitBuffer. A persistent worker receives `RENDER`, `PREPARE`, `DISPLAY`, and clock-adjustment commands over a FIFO. Full frames are still encoded as 600×800 PNGs for startup, hourly cleanup, setting/help changes, synchronization, and fallbacks. Ordinary minutes compare four digits, assemble only the changed card region, rotate it to physical framebuffer coordinates, copy it into `/dev/fb0`, and submit an eInkFB partial update. The worker keeps its font faces, digit cache, framebuffer mapping, and prepared region alive between minutes. After 15 seconds without a key press, the clock suspends and requests an RTC wake three seconds before the next target. Home restores Wi-Fi, the sleep policy, and the Kindle framework before exit.

Logs:

```text
/mnt/us/extensions/kfc/logs/launcher.log
/mnt/us/extensions/kfc/logs/kfc.log
```

## Font

`kfc/fonts/DouyinSansBold.ttf` is the official Douyin Sans Bold file from [ByteDance Fonts](https://github.com/bytedance/fonts). It is redistributed under the SIL Open Font License 1.1; see `kfc/fonts/OFL.txt`.

## Known limitations

- Designed for the Kindle 4 Non-Touch 600×800 framebuffer and its physical key codes.
- RTC low-power phase scheduling requires `/sys/devices/platform/mxc_rtc.0/wakeup_enable` and the adjacent `rtc_pmic_epoch_time`; when unavailable, the clock remains awake and uses the system clock for scheduling.
- Battery estimation prioritizes physical voltage piecewise interpolation (`gasgauge-info -v` / sysfs) calibrated against real-device discharge curves, falling back to `gasgauge-info -c`; other Kindle models may have different voltage sysfs paths and discharge curves.
- Lunar dates are supported from 1900 through 2100.
- Seconds and per-second updates are intentionally omitted.
- Minute changes use direct refreshes and do not include a flip animation.
- Kindle 4 suspend/resume can make the system wall clock run fast; long unattended sessions still benefit from periodic SNTP synchronization.
- The eInkFB ioctl may return before the visible waveform finishes, so recorded return time is not the physical end of screen motion.
- Manual SNTP crossing a minute boundary can briefly race with minute publication; the subsequent re-anchor and full redraw recover the display.
- If the Kindle environment does not expose a sub-second `usleep`, the fallback rounds waits to whole seconds and refresh submission can be later than planned; inspect `kfc.log` offsets when tuning.

## Credits and license

Inspired by [LaisRast/kclock](https://github.com/LaisRast/kclock). This public edition removes the original SVG/rsvg/pngcrush pipeline and uses a new Lua/KOReader renderer.

Code is licensed under the [MIT License](LICENSE). The bundled font remains under its separate [SIL Open Font License 1.1](kfc/fonts/OFL.txt). See [NOTICE.md](NOTICE.md).

Use jailbreak software and third-party extensions at your own risk.
