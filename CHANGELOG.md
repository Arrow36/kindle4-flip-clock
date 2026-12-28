# Changelog

All notable changes to this project are documented here.

## 2.7.0 - 2026-12-29

Based on direct hardware photograph forensics (`00:18` full-height dark E-Ink source-line crosstalk / VCOM-droop banding aligned with digit strokes across the entire 600px column height).

### Fixed

- **Eliminated E-Ink Source-Line Crosstalk / VCOM-Droop Banding on Premature Suspend (`display_partial_frame`, `display_frame`, Settings Schema v14)**:
  - Once v2.6.7 removed ~`300ms` of per-minute IPC/fork overhead, an `800ms` settle hold (`PARTIAL_REFRESH_DURATION_MS=600 + 200ms`) allowed `echo mem` to cut EPDC/PMIC power before the physical E-Ink waveform and charge-pump discharge completed, freezing full-height vertical crosstalk bands on dark-theme frames; additionally, `display_frame()` with `FORCE_FULL=0` (midnight `00:00` date redraw and hourly battery-% PNG via `eips -g`) mistakenly used the `800ms` partial settle hold for a full `600×800` framebuffer update.
  - Restored default `PARTIAL_REFRESH_DURATION_MS=800` (auto-migrating v13 `600 -> 800` while preserving custom values) with a `400ms` EPDC/VCOM discharge margin (`1200ms` total partial settle hold, matching v2.6.6's 18-day zero-stripe real pre-suspend window).
  - Updated `display_frame()` so **all** full-screen PNG updates (`FORCE_FULL=0` non-flashing `eips -g` as well as `FORCE_FULL=1` two-phase `full_refresh`) wait the full `FULL_REFRESH_DURATION_MS + 200ms` (`2000ms`) settle window before `echo mem`.

## 2.6.10 - 2026-12-24

Based on 57.88-hour v2.6.9 real-world validation (`kfc.log`, 4,268 lines; `4.84%` CPU awake / `95.16%` deep sleep, `100%` of 26 auto-syncs `< 25s`, `0` false `rtc_late` streak resets) and visual observation that a single-pass `eips -f -g` full refresh could still occasionally leave faint dark-theme ghosting.

### Changed

- **Two-Phase Deep-Clean Full Refresh Triggered After Successful Wi-Fi Time Sync (`full_refresh`, `display_frame`, `main`)**:
  - Replaced single-pass `eips -f -g` with a true two-phase deep clean on Kindle 4 `eink_fb`: `eips -f -c` (full white flash) -> `sleep_ms 800` (clear waveform settle) -> `eips -f -g "$FRAME_PATH"` (full-flash PNG redraw), anchoring `DISPLAY_SETTLE_DEADLINE_CS` to `DISPLAY_END_UPTIME_CS` so `echo mem` never truncates the second waveform.
  - Moved automatic full-refresh triggering from every top-of-the-hour `:00` to **after successful Wi-Fi time synchronization** (overlapping naturally with the existing `3.0s` Wi-Fi teardown settle window at zero extra battery cost).
  - Ordinary `:00` hour transitions now use fast partial digit updates when battery percentage and calendar date/period are unchanged, while midnight (`00:00`), `AM/PM` flips (in 12-hour mode), and hourly battery percentage changes still render a clean non-flashing PNG (`eips -g`).

## 2.6.9 - 2026-12-21

Based on 20.5-hour v2.6.8 real-world telemetry (`kfc.log`, 1,484 lines) and direct visual confirmation that faint ghosting occurred specifically **after top-of-the-hour full refreshes** (especially non-sync hours where `echo mem` ran right after the `1600ms` settle window) rather than on `:01..:59` partial digit updates.

### Fixed

- **Atomic Hardware Full-Flash Refresh (`eips -f -g`) & Extended Full-Refresh Settle (`FULL_REFRESH_DURATION_MS=1800`, Settings Schema v13)**:
  - Previously, `full_refresh()` executed `eips -c` followed immediately (~`90ms` later) by non-flashing `eips -g "$FRAME_PATH"`. Once v2.6.5–v2.6.8 eliminated FUSE/fork stalls, both calls completed in `180–190ms` total — causing `eips -g` to overwrite `/dev/fb0` and submit a partial update while `eips -c`'s clear waveform was still running, leaving ghosting on dark-theme frames until the next hour.
  - Replaced the two-command sequence with a single atomic hardware full-flash (`GC16`) call `eips -f -g "$FRAME_PATH"` and widened default `FULL_REFRESH_DURATION_MS` from `1400ms` to `1800ms` (`2000ms` total settle hold including the `200ms` discharge margin; adds only ~`2.4s/day` across non-sync hours).

### Changed

- **Restored Low-Power `PARTIAL_REFRESH_DURATION_MS=600` (Settings Schema v13)**:
  - With ghosting confirmed to originate from top-of-the-hour `full_refresh()` rather than partial updates, restored default `PARTIAL_REFRESH_DURATION_MS=600` (`800ms` total partial settle hold, which achieved the all-time lowest `4.84%` CPU awake duty cycle / `95.16%` deep sleep on v2.6.7). Auto-migrates v12 defaults (`800 -> 600` partial, `1400 -> 1800` full) while preserving custom values, and logs `full_ms=...` on startup.

## 2.6.8 - 2026-12-19

Based on 188.83-hour (7.87-day, `80% -> 20%` lasted `164.0h` vs v2.6.6's `158.0h`, `4.84%` CPU awake duty cycle / `95.16%` deep sleep — all-time lowest CPU awake, `100.00%` `< 60s` and `97.01%` `<= 15s` clock accuracy across `78/78` syncs with `2.60s` median `|offset|`, `0` inline FIFO IPC errors across `11,141` minutes) full-cycle empirical telemetry of v2.6.7 (`kfc.log`, 14,246 lines).

### Fixed

- **Restored `PARTIAL_REFRESH_DURATION_MS=800` to Eliminate Cold-Weather Partial Ghosting (Settings Schema v12)**:
  - Lowering `PARTIAL_REFRESH_DURATION_MS` to `600ms` (`800ms` total settle hold) in v2.6.7 occasionally cut off slower winter temperature-compensated E Ink partial waveforms before completion, leaving faint ghosting on changed digits until the next hourly full refresh.
  - Restored default `PARTIAL_REFRESH_DURATION_MS=800` (`1000ms` settle hold, previously validated ghost-free across 18 consecutive days on v2.6.5–v2.6.6), auto-migrating v11 defaults (`600 -> 800`) while preserving custom values.

### Changed

- **Smoother `rtc_late` Feedforward with Hysteresis & Higher Regime-Shift Threshold (`record_rtc_resume_lateness`)**:
  - v2.6.7's `1/16` EWMA with a non-hysteretic `200ms` deadband and `300ms` streak-reset threshold achieved `100.0%` `< 60s` accuracy, but logged `754` feedforward chatter lines and triggered `24` unnecessary `DRIFT_CONVERGED_STREAK=0` resets back to 1-hour Wi-Fi syncs (`12.5 s/h` RF vs `11.4 s/h`).
  - Smoothed the EWMA to `1/24`, added deadband hysteresis (`RTC_LATE_FF_ACTIVE`: enter `>= 250ms`, exit `< 150ms`), and raised the regime-shift streak-reset threshold to `>= 450ms` (17-day offline replay cut feedforward log chatter by `85–88%` and unnecessary streak resets by `94–97%` while preserving `100.0%` `< 60s` accuracy).
- **Tightened Default Wi-Fi Timeout Back to `20s` (`TIME_SYNC_TIMEOUT=20`, Settings Schema v12)**:
  - v2.6.7's new `cmState` telemetry revealed `56/56` (`100%`) timeouts stalled in `cmState=PENDING` and `78/78` (`100%`) successful connects completed within `6–19s` (`163/165 = 98.8%` across 17 combined days).
  - Auto-migrates `TIME_SYNC_TIMEOUT` from `26s` back to `20s` (preserving custom values) to save ~`6s` of high-power RF airtime per failed attempt while retaining `cmState` timeout logging.

## 2.6.7 - 2026-12-11

Based on 213.70-hour (8.90-day, `100% / 4160mV -> 1% / 3427mV`, `0.463%/h` average drain, `5.36%` CPU awake duty cycle / `94.64%` deep sleep, `100%` partial-refresh hit rate across 12,609 ordinary minutes, `0` pre-boundary `:59:59` false aborts, `98.57%` `< 60s` clock accuracy) full-cycle empirical telemetry of v2.6.6 (`kfc.log`, 15,539 lines).

### Fixed

- **Removed Hour-Wide `EFFECTIVE_PPM < -3000` (`lead=3`) Oscillation & Awake-Time Trap (`wait_for_event_or_minute`)**:
  - Empirical forensics across all 6 intervals (`767 minutes / 12.8h`) where `EFFECTIVE_PPM` dipped below `-3000 PPM` revealed a 100% (6/6) dual penalty: raising `EFFECTIVE_WAKE_LEAD` to `3s` while keeping `REFRESH_LEAD_SECONDS=2` left the main loop spinning in `pause_briefly` for an extra ~`0.9s` every minute (`3.49s/min` vs `3.00s/min` awake), and shifted the `echo mem` sub-second phase by `+2,500 PPM`, inducing persistent hourly limit-cycle oscillation across the `-3000 PPM` threshold (`-3147 <-> -2072 <-> -3086 <-> -1725 PPM`).
  - Restored uniform `RTC_WAKE_LEAD_SECONDS` (`2s`) scheduling (`forward 1s` minutes under `lead=2` already achieve a `+120ms` median `start_offset_ms` across 612 measured events), eliminating both the limit-cycle oscillation and wasted awake time.

### Added

- **Real-Time `rtc_late` Phase-Flip Drift Feedforward (`record_rtc_resume_lateness` & `update_adaptive_drift_trim`)**:
  - 9-day telemetry uncovered a strong linear correlation (`r = +0.8969` across 81 `lead=2` sync intervals, reproduced at `r = +0.737` on the prior 18h run) between hardware suspend/resume drift and interval mean `rtc_late` (`true_hw ~= +10466 * mean_rtc_late - 8183 PPM`), showing that abrupt `±5,000 PPM` regime shifts are caused by 1-second `mxc_rtc` phase locking and become observable via `rtc_late` within 15 minutes (hours before SNTP runs).
  - Added integer EWMA (`1/16`) `rtc_late` tracking (`record_rtc_resume_lateness`) with a `200ms` deadband, `10`-sample warmup, and `K = 8500 PPM/s` feedforward clamped to `±6000 PPM`; shifts `>= 300ms` also reset `DRIFT_CONVERGED_STREAK=0` for timely top-of-the-hour verification, and `update_adaptive_drift_trim()` cleanly absorbs `AVG_FF_PPM` into `ADAPTIVE_PPM_TRIM` on sync without windup (offline replay on the 9-day log cut max error from `85.7s` to `43.6s` and lifted `< 60s` accuracy to `100.0%` with zero extra Wi-Fi syncs).
- **Stalled `wifid` Recovery Nudge & Timeout `cmState` Diagnostics (`time_sync.sh`)**:
  - 54 Wi-Fi timeouts accounted for `57.5%` (`1,404s / 2,442s`) of total RF airtime while `85.1%` (74/87) of healthy associations completed within `6–11s`.
  - `wait_for_wifi()` now records `LAST_WIFI_STATE` (logged on timeout as `cmState=...`) and issues a single non-disruptive `wifi_nudge_connection()` (`enable 1` + `cmd ensureConnection wifi`) if `cmState` remains stuck in `NA`/`READY`/empty at `WAITED=12s` (never interrupting active `PENDING` associations).

### Changed

- **Zero-Tempfile Inline Reply-FIFO IPC & Per-Minute Hot-Path Fork Reduction (`render_server.lua`, `start.sh`)**:
  - Ordinary minute refreshes accounted for `90.5%` (`37,336s / 41,242s`) of total CPU awake time. When `RENDER_REPLY_FIFO` (`fd 9`) is ready, `start.sh` now sends `STATUS_PATH="-"` so `render_server.lua` writes single-line responses directly over the reply FIFO, eliminating ~50,000 `/tmp/kfc/render-status-*` file create/rename/unlink cycles and ~100,000 `rm` forks per 9-day discharge while retaining file-based fallback when `RENDER_REPLY_READY=0`.
  - Replaced 3 per-minute `$(format_monotonic_centiseconds)` subshells with zero-fork `format_cs_into`, split `calc_effective_ppm` into zero-fork `compute_effective_ppm`, guarded redundant `rm -f` calls in `prepare_next_minute` / `start_next_frame_render`, closed `fd 8/9` in background `watch_keys` / `start_time_sync` subshells, and simplified `sleep_until_monotonic_centiseconds()` to single-shot `usleep`.
- **Refined Default Partial Refresh Settle Estimate (`PARTIAL_REFRESH_DURATION_MS=600`, Settings Schema v11)**:
  - Lowered default `PARTIAL_REFRESH_DURATION_MS` from `800ms` to `600ms` (total settle hold `800ms` including the `200ms` discharge margin; auto-migrated from `800 -> 600` for `SETTINGS_VERSION < 11` while preserving custom values, and logged as `partial_ms=...` on startup), saving ~`0.20s/min` (~`43 min` over 9 days) and centering partial flips closer to `:00.00`.

## 2.6.6 - 2026-12-01

Based on 219.20-hour (9.13-day, `100% -> 2%`, `0.447%/h` average drain, `5.22%` CPU awake duty cycle / `94.78%` deep sleep, `99.985%` partial-refresh hit rate across 12,929 ordinary minutes, `190ms` median PNG full refresh, launched directly after a Duokan `Exit 4` hot-switch) full-cycle empirical telemetry of v2.6.5 (`kfc.log`, 16,038 lines).

### Fixed

- **Pre-Boundary `:59:59` Auto-Sync False Abort (`auto_sync_past_minute_deadline` in `time_sync.sh`)**:
  - After v2.6.5 reduced hourly `full_refresh` execution to `180–190ms`, top-of-the-hour redraws (triggered with a `700ms` centering lead) frequently completed ~`480ms` *before* `:00:00` (`XX:59:59.52`) and spawned background `time_sync_now "auto"` at `XX:59:59.85`. Previously, `wait_for_wifi()` evaluated `$(date +%s) % 60 >= 38`, mistaking `59` seconds of the outgoing minute (`-0.15s` before `:00:00`) for `+59s` past `:00:00`, immediately aborting Wi-Fi (`59s >= 38s`, observed 24 times in 9.13 days) and pushing `WIFI_FAIL_STREAK` into multi-hour backoff (`39.0h` / `19.1h` blind intervals).
  - Added `auto_sync_past_minute_deadline()` in `time_sync.sh` to measure elapsed seconds directly against `CURRENT_FRAME_EPOCH` (`0 <= NOW - CURRENT_FRAME_EPOCH < 60`, with a `< 55` guard fallback when unset), allowing pre-`:00` starts to proceed normally while still aborting cleanly at `+38s` / `+40s` to protect `:01` transitions and preserving forward `--pre-jump` SNTP runs.

### Changed

- **Extended Second-Wave Wi-Fi Association Timeout (`TIME_SYNC_TIMEOUT=26`, Settings Schema v10)**:
  - Empirical distribution across 53 successful Wi-Fi associations showed two distinct DHCP/WPA waves: `6–11s` (45 connects) and `16–19s` (7 connects), truncated sharply at `TIME_SYNC_TIMEOUT=20`.
  - Widened the default `TIME_SYNC_TIMEOUT` from `20s` to `26s` (auto-migrated for existing `SETTINGS_VERSION < 10` configs still on the default `20s`, while preserving custom timeouts and staying 12s clear of the `38s` minute safety deadline) to capture second-wave Wi-Fi associations instead of wasting 20s of RF power on near-miss timeouts.

## 2.6.5 - 2026-11-22

Based on controlled A/B native cold-boot vs Duokan `"Switch to kindle"` (`Exit 4`) hot-switch diagnostics (`kfc.log` / `DIAGNOSTIC.log`) and multi-hour convergence telemetry, eliminating the root cause of the residual ~3x post-Duokan slowdown and FUSE I/O drain.

### Fixed

- **Root-Cause Elimination of Duokan Hot-Switch 3x Slowdown & FUSE Exec Penalty (`sanitize_process_environment`)**:
  - Controlled cold-boot vs `Exit 4` hot-switch environment capture revealed that Duokan's hot-switch leaves `/etc/init.d/framework` running with `LD_LIBRARY_PATH=.:/DuoKan/lib/:../lib/:` (trailing colon also searches `.`), `FONTCONFIG_PATH=/DuoKan/res/fontconfig`, KUAL Java's `LD_PRELOAD=/usr/java/lib/libmicrowindowsawt.so`, and KUAL's `PWD=/mnt/us/extensions/kfc`. Every child `exec()` (`eips`, `date`, `rm`, `lipc-get-prop`) forced `ld.so` to resolve `.` and preload Java AWT through the `/mnt/us` FUSE daemon (`fsp`), adding ~200ms per command, pushing `fsp` startup CPU from `1.66s` to `18.16s`, inflating `wait_for_wifi` 20s timeouts to `30–34s`, and stretching per-minute awake time from `2.93s` to `4.87s`.
  - Added `sanitize_process_environment()` at the top of `main()` to unset `LD_LIBRARY_PATH`, `LD_PRELOAD`, and `FONTCONFIG_PATH`, reset `PATH` to clean system directories, and `cd /tmp` off `/mnt/us`. Verified post-Duokan `Exit 4` telemetry immediately matched cold boot: `full_refresh` dropped from `600ms` to `190ms`, `start_offset_ms` improved from `+350..+1250ms` to `-350..+20ms`, normal-minute awake duration halved from `4.87s` to `2.52s` (`4.2%` duty cycle), `wait_for_wifi` timeouts normalized to `21s`, and `fsp` startup CPU dropped 85% (`18.16s -> 2.79s`).
- **Clean `browserd` Teardown (`eink_fb_hal` Refcount `4 -> 3`) & 3s Startup Sanitization (`sanitize_runtime_environment`)**:
  - Full-system `ps -ef` and `lsmod` diff identified a lingering `pmond`-managed `/usr/bin/browserd` (`state=T`, 7 threads, zombie `sh`) surviving `/etc/init.d/framework stop` and holding `/dev/fb0` (`eink_fb_hal` refcount `4` vs native `3`). Added `/etc/init.d/browserd stop`, `lipc-set-prop com.lab126.pmond stop browserd`, and `browserd` to the `killall -9` / `ps | awk` cleanup lists, restoring `eink_fb_hal` refcount to `3`.
  - Replaced the 23-iteration `killall` loop and ~148 `/proc/[0-9]*/cmdline` `tr` forks (`37s` startup stall in v2.6.4) with a single multi-argument `killall -9` (expanded with `S96rundk`, `usbsingle.sh`, `S95dkupdate`, `S79showmenu`, `usb_switch`, `/test/DKLite`) and a single `ps | awk` pass, cutting sanitization time from `37s` to `3s` (-92%), and gated BusyBox-compatible diagnostic snapshots behind `DEBUG_LOG=1`.

### Changed

- **Anti-Oscillation Steady-State Drift Convergence (`update_adaptive_drift_trim`)**:
  - Raised the steady-state convergence tolerance in `update_adaptive_drift_trim()` from `800` to `1000 PPM` (keeping the `10s` offset cap and `15s` error fuse unchanged) and softened steady-state (`|DRIFT_PPM| < 1500`) damping from `1/2` to `1/3`, preventing 1-second integer quantization residuals (~873–885 PPM) from overshooting `trim` (`3935 -> 3493 -> 3929ppm`) and repeatedly resetting `DRIFT_CONVERGED_STREAK` back to 1h syncs.

## 2.6.4 - 2026-11-20

Based on 16-hour v2.6.3 empirical telemetry (`kfc.log`, 1,402 lines) cross-referenced against Duokan `DIAGNOSTIC.log` and 8 historical runs, resolving why launches immediately after a Duokan `"Switch to kindle"` (`Exit 4`) hot-switch exhibited `80ms` partial refreshes (vs `20ms`), `620ms` full refreshes (vs `200ms`), `+950ms` start-offset latency (vs `+180ms`), and `1.54%/h` drain (vs `0.501%/h`).

### Fixed

- **Restored Normal `nice=0` CPU Scheduling Priority (`restore_normal_priority`) & Enabled Nice-Aware `ondemand` Scaling**:
  - KUAL Kindlet spawns child processes with `nice = 5` (Linux CFS weight `335` vs `1024` for `nice = 0`, an exact `1 / 4.057` CPU share against any `nice = 0` background process, matching the observed `20ms -> 80ms` slow-down), and `ondemand` with `ignore_nice_load=1` ignores `nice > 0` work.
  - Added `restore_normal_priority()` at the start of `main()` and inside `sanitize_runtime_environment()` to reset `$$` and `RENDER_SERVER_PID` back to `nice = 0`, and set `/sys/devices/system/cpu/cpu0/cpufreq/ondemand/ignore_nice_load` to `0` alongside restoring `scaling_max_freq`.
- **Fixed `wait_renderer_reply()` Reply-FIFO Token Desynchronization (`fd 9`)**:
  - Previously, `wait_renderer_reply()` only read a notification token from `fd 9` (`RENDER_REPLY_FIFO`) when `[ ! -f "$STATUS_PATH" ]`. Whenever a fast command (`PING` / `PREPARE`) finished before the shell entered `wait_renderer_reply()`, its `"1\n"` token stayed buffered in `fd 9`, causing the subsequent `WAIT_UNTIL` call to consume the stale token immediately and fall back into the coarse `sleep 1` (1000ms) polling loop (`+950ms` refresh delay).
  - Unconditionally consumes one reply token per request on `fd 9` and also blocks on `fd 9` inside the wait loop before falling back to `sleep 1`.
- **Command-Line `/proc/[0-9]*/cmdline` Cleanup of Duokan `/bin/sh` Wrapper Scripts (`sanitize_runtime_environment`)**:
  - Multi-boot Duokan scripts (`/etc/rc5.d/S96DK_run`, `/etc/rc5.d/S96boot_finished`, `rundk.sh`) run as `/bin/sh` (`comm = sh`), evading name-based `killall -9`.
  - Expanded `sanitize_runtime_environment()` to scan `/proc/[0-9]*/cmdline`, forcefully terminating any residual `DK_run`, `DK_switch`, `S96DK_run`, `S95DK_switch`, `rundk.sh`, `/DuoKan/`, `DK_System`, `S96boot_finished`, `boot_finished`, `/usr/java/`, or `cvm` process while logging post-sanitization `nice`, CPU governor/frequency, and `/proc/loadavg` diagnostics.

## 2.6.3 - 2026-11-20

Based on 187.44-hour (7.81-day, `100% -> 6%`, `0.501%/h` average drain, `100%` partial-refresh hit rate across `11,061` ordinary minutes) full-cycle empirical validation of v2.6.2 (`kfc.log`, 15,866 lines).

### Changed

- **Unified `3600mV` Low-Battery Protection Once Trim Is Calibrated (`refresh_battery_sample_after_hourly_full_refresh`)**:
  - Previously, the `3600mV` (~12% battery) automatic Wi-Fi skip threshold only activated when `DRIFT_CONVERGED_STREAK >= 2`. If a late-discharge retry happened when `streak` was temporarily `0` or `1`, automatic Wi-Fi fell back to the `3550mV` threshold, causing a high-current Wi-Fi burst near `9%` battery that collapsed terminal voltage to `6% (3530mV)` and triggered repeated PMIC brownout wakes.
  - Raised the automatic background Wi-Fi skip floor to `3600mV` whenever `DRIFT_CONVERGED_STREAK >= 1` or a calibrated non-zero `ADAPTIVE_PPM_TRIM` exists (leaving `3550mV` strictly for uncalibrated cold starts and manual key syncs), allowing the remaining battery tail to cruise smoothly on local RTC drift compensation.
- **Single-Step Bimodal Crystal Mode-Jump Convergence (`update_adaptive_drift_trim`)**:
  - Empirical telemetry captured a sudden hardware 32.768 kHz RTC bimodal resonance mode jump from `-5249 PPM` to `+7500 PPM` (`residual=+12,657 PPM`). With the previous `80%` damping ratio and `10,000 PPM` step cap, convergence required 3–4 sequential hourly re-calibrations to close the gap.
  - Added an undamped `100%` single-step branch (step clamp widened to `+/-16000 PPM`) whenever observed `|DRIFT_PPM| >= 8000` over at least `1800s` of actual sleep (`EFFECTIVE_SLEPT_SEC >= 1800`), locking onto the new crystal resonance mode in a single calibration cycle.

## 2.6.2 - 2026-11-12

Based on 59.1-hour empirical telemetry forensics (`kfc.log`, 5,028 lines) and external verification.

### Fixed

- **Universal Wi-Fi Timeout Backoff Independent of Convergence (`WIFI_FAIL_STREAK`)**:
  - Lifted progressive Wi-Fi failure backoff (`1h -> 2h -> 3h -> 4h`) to top priority in `refresh_battery_sample_after_hourly_full_refresh`, completely decoupling it from `DRIFT_CONVERGED_STREAK`.
  - Previously, `elif [ "$WIFI_FAIL_STREAK" -gt 0 ]` was chained behind `if [ "$DRIFT_CONVERGED_STREAK" -lt 2 ]`. When a clock had not yet achieved 2 consecutive converged calibrations and Wi-Fi was unavailable (e.g. router powered down overnight), it retried every single hour without backoff (causing 23 timeouts in 59 hours, 460s of active Wi-Fi RF scanning, and rapid battery depletion).
  - The universal backoff now applies to all automatic sync attempts when Wi-Fi is unreachable, capping at 4 hours to preserve battery while resuming normal intervals immediately once Wi-Fi succeeds.
- **Post-Sync Frame Preparation (`prepare_next_minute`) in `should_keep_displayed_frame_after_sync`**:
  - When automatic SNTP synchronization completes during the top of the hour and `should_keep_displayed_frame_after_sync` determines that the displayed frame matches the new synchronized wall time, it now explicitly prepares the next minute (`prepare_next_minute "$DISPLAY_SLOT"`) after aligning the clock.
  - Fixes an issue where the background LuaJIT worker retained an outdated cached card for the minute following synchronization (e.g. at 01:02), triggering a frame mismatch, an emergency fallback to the slow PNG renderer (+3.8s delay), and unnecessary CPU load.
- **Decoupled Error Fuse Streak Reset in `update_adaptive_drift_trim`**:
  - In `update_adaptive_drift_trim()`, the `|OFFSET_MS| > 15000` (15s) error fuse is now evaluated immediately upon parsing `OFFSET_MS`, before any sample filtering (such as minimum sleep duration or maximum drift bounds) can return early.
  - Guarantees that any large clock discrepancy instantly breaks multi-hour cruise mode and forces hourly calibration (`DRIFT_CONVERGED_STREAK=0`), even if the sample is rejected for crystal mathematical trim updates.
- **Diurnal Crystal Drift Tolerance (`CONVERGED_PPM_LIMIT=800` & Dynamic Offset Bound)**:
  - Widened `CONVERGED_PPM_LIMIT` from 350 to 800 PPM and dynamically scaled `CONVERGED_MAX_OFFSET_MS` as `2000 + (DURATION * 800) / 1000` (clamped between 2,000ms and 10,000ms).
  - Absorbs realistic day/night ambient temperature swings ($\pm 600\text{ PPM}$) so the clock retains cruise intervals without repeatedly collapsing into 1-hour mode on minor thermal drift.
- **Dynamic RTC Wake Lead for Slow Hardware Crystals (`EFFECTIVE_PPM < -3000`)**:
  - When the hardware 32.768 kHz RTC crystal runs significantly slow (`EFFECTIVE_PPM < -3000`), the hardware alarm fires slightly later in real time than nominal.
  - Automatically increases `EFFECTIVE_WAKE_LEAD` to 3 seconds (`RTC_WAKE_LEAD_SECONDS + 1`), ensuring the kernel wakes up comfortably ahead of the `:00` boundary so sub-second `usleep` alignment can fire frame updates precisely on the second.

## 2.6.1 - 2026-11-08

Based on 166.9-hour (6.95-day, `97% -> 6%`) full-cycle empirical runtime telemetry (`kfc.log`, 12,610 lines) and clock accuracy forensics.

### Fixed

- **Eliminated 120-Second Drift Calibration Deadlock (`update_adaptive_drift_trim`)**:
  - Previously, `update_adaptive_drift_trim()` dropped any synchronization result with `|OFFSET_MS| > 120000` (120s) before computing `DRIFT_PPM`. When a large environmental crystal frequency shift (e.g. -6000 PPM) coincided with a multi-hour cruise interval or night-time Wi-Fi timeouts, accumulated drift exceeded 120s, causing the algorithm to permanently discard the error and refuse to adapt the trim (locking the clock in a 29-hour stale compensation loop).
  - Replaced the premature 120s offset drop with an 1800s bound while relying on the existing `|DRIFT_PPM| <= 20000` rate check to guard against rogue timestamps, ensuring continuous closed-loop learning across long or volatile intervals.
- **Dynamic Accuracy Fuse & Immediate 1-Hour Sync Collapse**:
  - Enforced strict $\le 5\text{s}$ tolerance (`CONVERGED_MAX_OFFSET_MS <= 5000`) for advancing `DRIFT_CONVERGED_STREAK`.
  - Added an immediate error fuse: whenever observed `|OFFSET_MS| > 15\text{s}`, `DRIFT_CONVERGED_STREAK` is instantly reset to `0`, immediately collapsing the synchronization interval from multi-hour cruise back to hourly 1-hour calibration until the crystal stabilizes.
- **Compressed Maximum Cruise Blind Window to 2 Hours (`AUTO_TIME_SYNC_INTERVAL_HOURS=2`)**:
  - Lowered default `AUTO_TIME_SYNC_INTERVAL_HOURS` from `6` to `2` (settings schema migrated to version `9`) and capped the effective cruise interval to at most 2 hours.
  - Even under extreme crystal temperature swings ($\pm 6000\text{ PPM}$ / $\pm 21.6\text{s/hr}$), limiting the unmonitored window to $\le 2$ hours bounds maximum drift between syncs to $\le 30\text{s}$, completely eliminating multi-minute visual clock error while preserving $\sim 7\text{ days}$ of battery endurance.

## 2.6.0 - 2026-10-27

Based on 57.1-hour empirical runtime telemetry (`kfc.log`, 4,466 lines) and Duokan (`DK_System/xKindle`) cross-system startup forensics.

### Added

- **Runtime Environment Sanitization on Startup (`sanitize_runtime_environment`)**:
  - When the Kindle boots into Duokan (`DK_System`) and is switched to the native Kindle OS via Duokan's "Switch to Kindle" hot-switch (without a cold reboot), residual Duokan helper daemons (`KindleApp`, `ebook`, `lcrun`, `UsbSignal.bin`, `BatterySignal.bin`, `Charging.bin`, `notCharging.bin`, `PowerState.bin`, `suspending.bin`, `mplayer`, `miniftp`, `lipc-wait-event`) and non-Upstart native `cvm` / indexer processes survive `/etc/init.d/framework stop`, causing 100% CPU contention and 4x–5x slower `/mnt/us` FAT32 I/O across the entire session.
  - `main()` now calls `sanitize_runtime_environment()` immediately after stopping `framework` to explicitly terminate all residual Duokan daemons and stray native framework/indexer processes (`cvm`, `mesquite`, `webreader`, `phd`, `tmd`) and enforce the `ondemand` CPU frequency governor.
- **Pre-SNTP `wifid` Clock Jump Detection (`--pre-jump` in `time_sync.sh` & `sntp.lua`)**:
  - Occasionally, Kindle's native `wifid` / network daemon steps the system clock while `wait_for_wifi()` is waiting for association, before `sntp.lua` sends its UDP query (e.g., stepping the clock back by 14s during a 12s Wi-Fi connect). Previously, `sntp.lua` then measured `offset = ~0ms (0 ppm)`, causing `update_adaptive_drift_trim()` to miss the true crystal drift.
  - `time_sync_now()` now compares `(POST_WIFI_EPOCH - PRE_WIFI_EPOCH)` against monotonic `WIFI_CONNECT_SEC` (`/proc/uptime`). Any clock jump `>= 2s` during Wi-Fi connection is passed via `--pre-jump=<sec>` to `sntp.lua` and folded into `OFFSET_MS` for accurate closed-loop drift calibration.
- **Accuracy-Gated Wi-Fi Timeout Backoff & Low-Battery Protection (`WIFI_FAIL_STREAK`)**:
  - Balances time accuracy and battery life: while `DRIFT_CONVERGED_STREAK < 2` (clock not yet proven accurate), auto-sync always retries every `1` hour at `:00` down to `3550mV` so the clock calibrates as quickly as possible.
  - Once `DRIFT_CONVERGED_STREAK >= 2` (local drift compensation proven accurate over 2+ consecutive syncs):
    - If scheduled Wi-Fi syncs time out repeatedly (e.g., router powered off overnight), retries back off progressively (`1h -> 3h -> full interval`) via `WIFI_FAIL_STREAK` instead of scanning Wi-Fi for 20–38s every single hour.
    - Automatic Wi-Fi sync is skipped below `3600mV` (~12% battery, up from `3550mV`) so high-current Wi-Fi bursts do not collapse late-discharge battery voltage while local RTC drift compensation is already running accurately.
- **RAM-Buffered Per-Minute Logging (`/tmp/kfc/kfc.log.buf`)**:
  - Routine per-minute (`:01..:59`) and drift-adjustment logs are buffered in `/tmp/kfc/kfc.log.buf` (`tmpfs` in RAM) and flushed in a single batch to `/mnt/us/extensions/kfc/logs/kfc.log` at the top of each hour (`:00`), on key events, around SNTP syncs, on exit, or immediately whenever battery voltage is `< 3600mV`, eliminating ~98% of eMMC/FAT32 flash writes.

### Fixed

- **Sub-Second `DRIFT_REMAINDER_MS` Accounting in `update_adaptive_drift_trim()`**:
  - Folds the unapplied sub-second drift remainder (`DRIFT_REMAINDER_MS`, `-999..+999ms`) into `EFFECTIVE_OFFSET_MS` when evaluating real sleep intervals (`EFFECTIVE_SLEPT_SEC >= 300`), preventing integer-second `setback 1s` quantization from falsely resetting `DRIFT_CONVERGED_STREAK` on 1-hour intervals.
- **Repeated Non-Key Early Hardware Wake Storm Guard (`EARLY_WAKE_COUNT_IN_MINUTE`)**:
  - Caps the 2-second fast re-suspend on non-key early hardware wakes (`RTC_WOKE_EARLY=1`) to once per minute; if a persistent PMIC low-battery interrupt wakes the kernel a second time within the same minute, `wait_for_event_or_minute()` holds awake for `IDLE_SUSPEND_SECONDS` (`15s`) instead of thrashing 8–9 suspend/resume cycles inside a single minute.
- **Hot-Path Subshell Fork Removal & Clean `full_refresh` Timing**:
  - Moved `log_message "full refresh: ..."` outside the `DISPLAY_START_UPTIME_CS ... DISPLAY_END_UPTIME_CS` measurement window and redirected `eips` output to `/dev/null` so `duration_ms` measures pure `eips` execution without FAT32 log I/O overhead.
  - Guarded `REFRESH_ACTUAL_CLOCK` and `DISPLAY_START_CLOCK` behind `DEBUG_LOG=1` and `DISPLAY_END_CLOCK` behind the timing-unavailable fallback branch, removing redundant `date +%s` forks from the per-minute wake-to-display critical path.

## 2.5.9 - 2026-10-25

Based on 186.1-hour (7.75-day, `100% -> 3%`) full-cycle empirical runtime telemetry (`kfc.log`, 14,581 lines).

### Fixed

- **Multi-Hour Convergence Retention (`CONVERGED_MAX_OFFSET_MS`) & 24-Hour Calibration Window**:
  - Previously, `update_adaptive_drift_trim()` checked a fixed `|OFFSET_MS| <= 2000` (2.0s) threshold regardless of how many hours had elapsed since the previous SNTP sync. Once `DRIFT_CONVERGED_STREAK=2` switched the sync interval from `1h` to `6h` (`~20,745s` of RTC sleep), even an accurate residual drift rate of `283 ppm` (`< 1s/hr`) accumulated `5,879ms > 2,000ms` over 6 hours, falsely resetting `DRIFT_CONVERGED_STREAK=0` and kicking the clock back to hourly Wi-Fi sync.
  - Scaled `CONVERGED_MAX_OFFSET_MS` proportionally to sleep duration (`350 ppm * duration`, with a `2,000ms` floor for 1-hour intervals) and widened the rate threshold from `300 ppm` to `350 ppm` to absorb 1-second integer `date +%s` quantization noise (`~290 ppm/hr`).
  - Expanded the valid calibration interval upper bound (`ELAPSED_SEC` and `EFFECTIVE_SLEPT_SEC`) from `28,800s` (8h) to `86,400s` (24h) so valid calibrations are not discarded when one or more 6-hour Wi-Fi sync attempts time out.
- **Backward Minute Re-Anchor & Double Full PNG Refresh After Top-of-the-Hour Sync (`should_keep_displayed_frame_after_sync`)**:
  - When the top-of-the-hour `:00` full refresh completed and background SNTP sync finished ~9s later (`:00:09`) with a negative offset (`-10s ~ -28s`), stepping the system clock backward into `:59:32 ~ :59:59` caused `CURRENT_MIN != CURRENT_FRAME_EPOCH`. The clock previously flashed a full PNG redraw back to `:59` and then performed a second full PNG redraw to `:00` a few seconds later (observed 10 times in the 7.75-day log).
  - Added `should_keep_displayed_frame_after_sync()`: when an automatic sync steps the system clock into the final 45 seconds before the already-displayed `CURRENT_FRAME_EPOCH`, the displayed `:00` frame and pre-rendered `:01` partial digit frame are retained without flashing back to `:59`, and `REFRESH_BOUNDARY_UPTIME_CS` / `REFRESH_PLANNED_START_UPTIME_CS` are cleared so the `:01` boundary recalculates cleanly.
- **Non-Key Early Hardware Wake 15s Awake Penalty**:
  - At low battery (`< 19%`), transient PMIC / battery threshold interrupts occasionally woke the kernel 2–3 seconds after entering `mem` suspend without any physical key press (23 occurrences in the final hours). Previously, `RTC_WOKE_EARLY=1` unconditionally restarted the full 15-second `IDLE_SUSPEND_SECONDS` interactive window.
  - `wait_for_event_or_minute()` now runs `pause_briefly` (`100ms`) first and checks `[ -f "$KEY_EVENT_FILE" ]`: only genuine key wakes restart the 15-second interactive window, whereas non-key hardware wakes apply a brief 2-second settle before re-entering RTC suspend.
- **Spurious `RTC suspend unavailable` Warnings on Early Wake Setback**:
  - Aligned `LATEST_SUSPEND_CLOCK=$((WAKE_CLOCK - 4))` in `wait_for_event_or_minute()` with `try_rtc_suspend()`'s minimum 5-second alarm requirement (`WAKE_CLOCK - NOW_CLOCK >= 5`), eliminating the 6 spurious `RTC suspend unavailable; continuing awake` warnings and `sleep 1` delays when an early wake at `:57` was adjusted back 1 second to `:56`.

## 2.5.8 - 2026-10-16

### Added

- **Duplex Reply Pipe (`RENDER_REPLY_FIFO`) & Zero-Latency IPC**: Added a synchronous completion notification pipe (`render.reply`, `fd 9`) between `render_server.lua` and `start.sh`. Instead of falling back to `sleep 1` (`1000ms`) on Kindle 4's BusyBox 1.7.2 while polling for `$STATUS_PATH`, `wait_renderer_reply()` blocks in the kernel on `read -r _ <&9` and wakes immediately when `render_server.lua` finishes (`0.5ms` for `ADJUST`, `2ms` for `PREPARE`, `20–80ms` for `DISPLAY`, `0%` CPU spin, safe EOF on server exit).
- **LuaJIT FFI Microsecond Timing (`WAIT_UNTIL` & `SLEEP_MS`)**: Integrated C `gettimeofday` and `usleep` in `render_server.lua` to align refresh releases with microsecond wall-clock precision, eliminating both the `date +%s` whole-second truncation jitter (`0~990ms`) and the BusyBox `sleep 1` overshoot (`+420ms`).
- **E Ink Physical Waveform Settle Guard (`DISPLAY_SETTLE_DEADLINE_CS`)**: Because Kindle 4's `FBIO_EINK_UPDATE_DISPLAY_AREA` ioctl returns asynchronously in `20–30ms` while the physical E Ink electrophoretic waveform takes `PARTIAL_REFRESH_DURATION_MS=800` (`1400ms` for full refresh), `display_partial_frame()` and `display_frame()` record `DISPLAY_SETTLE_DEADLINE_CS` (`refresh_start + 1000ms` partial / `1600ms` full, including `200ms` charge-pump discharge margin), and `try_rtc_suspend()` waits via `usleep` (0% CPU) until the physical scan finishes before writing `echo mem > /sys/power/state`, preventing premature suspend scanline artifacts while overlapping next-minute `PREPARE` with the hardware scan.

### Changed

- **Substantial Reduction in Per-Minute Userspace Awake Time**:
  - **Synchronous In-Process Pre-rendering**: When the persistent renderer is active (`RENDER_SERVER_READY=1`), `start_next_frame_render()` executes `PREPARE` (2ms) directly in the main process while the E Ink panel is physically scanning, without forking a background subshell or polling in `wait_for_event_or_minute()`. The Kindle enters `echo mem > /sys/power/state` at `:00.6s` right after the physical waveform finishes (previously delayed until `:03.5s`).
  - **Convergence-Gated Dynamic Auto-Sync Interval (`DRIFT_CONVERGED_STREAK`)**: Instead of jumping directly to a multi-hour sync interval before the crystal drift trim has proven stable, `update_adaptive_drift_trim()` tracks consecutive accurate syncs (`|DRIFT_PPM| <= 300` and `|OFFSET_MS| <= 2000`). While `DRIFT_CONVERGED_STREAK < 2`, auto-sync runs every `1` hour to rapidly lock in the trim; once `DRIFT_CONVERGED_STREAK >= 2` (at least two consecutive accurate syncs), it automatically switches to `AUTO_TIME_SYNC_INTERVAL_HOURS` (default `6` hours), and drops back to `1` hour if a later sync detects a regime shift. Also raised the minimum RTC alarm threshold in `try_rtc_suspend()` from `2s` to `5s` to avoid `mxc_rtc.0` short-alarm stalls.
  - **Zero-Fork Hot Path**: Replaced `$(cat ...)` and `$(printf '%.2s' ...)` in per-minute hot paths (`monotonic_centiseconds`, `monotonic_stamp`, `try_rtc_suspend`, `wait_renderer_reply`) with POSIX shell builtins (`read -r` and parameter expansion), and moved log size checks (`truncate_log_if_oversize`) to run once per hour instead of every minute, eliminating ~55,000 child process forks per day.
- **Actual Sleep Duration Denominator for Adaptive Drift Calibration**: `try_rtc_suspend()` now accumulates actual RTC suspend seconds (`ACCUMULATED_SLEPT_SECONDS`), and `update_adaptive_drift_trim()` computes residual `DRIFT_PPM` against actual sleep time rather than total wall-clock elapsed time, preventing awake intervals or key presses from skewing the learned crystal trim.
- **Hardened `adjust_system_time` Pipe Handling**: Uses the persistent `>&8` descriptor with `kill -0` liveness check and falls back to one-shot `luajit -e` if the persistent server is unavailable.

### Fixed

- **BusyBox 1.7.2 `ash` Shell Crash on Rejected Suspend & Native Framework Freeze**: Fixed an issue where kernel rejection of `echo mem` (e.g. while the Wi-Fi `ar6000` SDIO driver is powering down) causes `echo` in BusyBox 1.7.2 to return exit status `-1`. `ash` treats `return -1` as a fatal syntax error, terminating `start.sh` immediately and triggering `cleanup()`, which relaunches the native Kindle framework. Concurrently, an active hardware RTC alarm previously armed for suspend was left pending, which fired during framework initialization and caused a hardware interrupt freeze (requiring a hard power reboot).
  - Sanitized `SUSPEND_RAW_STATUS` in `try_rtc_suspend()` to `0..255` (converting invalid numbers such as `-1` to `1`) and added automatic RTC alarm cancellation (`echo -n 0 > "$RTC_PATH"`) upon suspend rejection.
  - Added a 3.0-second driver settle grace period (`WIFI_SETTLE_DEADLINE_CS = now + 300`) after disabling Wi-Fi in `finish_time_sync()` to prevent `try_rtc_suspend()` from calling `echo mem` while the kernel SDIO driver is still tearing down.
  - Added explicit hardware RTC alarm cancellation in `cleanup()` before starting `/etc/init.d/framework` to ensure orphaned alarms can never trigger during Kindle OS boot.

## 2.5.7 - 2026-10-16

Based on 46-hour empirical runtime telemetry (`kfc.log`, 4,844 lines).

### Fixed

- **606 Rejected Pre-rendered Frames & Epoch Invariant Corruption**: Fixed a critical regression introduced in 2.5.6 where applying `DRIFT_ADJUST_SECONDS` (`+1s` forward compensation) also mutated `NEXT_DISPLAY_CLOCK`, `NEXT_FRAME_EPOCH`, and `CURRENT_FRAME_EPOCH`:
  - Preserved the strict `epoch % 60 == 0` invariant across all virtual clock and frame target epochs, completely eliminating the 606 `next-minute frame rejected` errors and their 7–10s emergency full PNG fallback renders (saving ~1.4 hours of unnecessary CPU awake time per day).
  - Kept `NEXT_DISPLAY_CLOCK` anchored to real `:00` minute boundaries so top-of-the-hour refreshes occur at `:00` instead of walking into `:30s ~ :58s` and colliding with the `:38s` Wi-Fi sync deadline.
  - Restored accurate drift compensation so `adjust_system_time` is no longer canceled out by shifting `NEXT_DISPLAY_CLOCK` in the same direction.
  - Reset `REFRESH_BOUNDARY_UPTIME_CS` and `REFRESH_PLANNED_START_UPTIME_CS` after drift adjustment so uptime boundary diagnostics recalculate cleanly without shifting minute epochs.
- **1000ms Post-Wake Polling Delay on BusyBox 1.7.2**: Moved `pause_briefly` inside the `if [ "$RTC_WOKE_EARLY" = "1" ]; then` branch in `wait_for_event_or_minute()`. On Kindle 4's BusyBox 1.7.2 (which lacks `usleep` and fractional `sleep`), `pause_briefly` falls back to `sleep 1` (1000ms), which previously delayed every scheduled `rtc_late=1` wake past the minute boundary (`start_offset_ms=1420ms`).
- **Mid-Hour Battery Re-Sampling Under Load**: Preserved locked `CURRENT_FRAME_BATTERY` in `render_current_frame()` and `publish_minute_frame()` fallback so mid-hour full redraws (e.g., after SNTP sync or key events) never re-sample transient load-drooped voltage.

## 2.5.6 - 2026-10-14

Based on 52.7-hour empirical runtime telemetry (4,688 lines in `kfc.log`).

### Fixed

- **Top-of-the-Hour Dropped / Skipped Frames**: Fixed `:01` minute dropping and skipping (`18:01` and `21:01` skipped completely in v2.5.5) caused by Wi-Fi synchronization blocking across the minute boundary:
  - Immediately pre-renders the `XX:01` digit frame in background upon completing the `XX:00` full refresh, before Wi-Fi is turned on.
  - Replaced synchronous `wait "$NTP_SYNC_PID"` in the main loop with asynchronous `start_time_sync "auto"`.
  - Added a hard minute deadline in `time_sync.sh` (`current_sec >= 38` during connect, `>= 40` during sync): forces Wi-Fi to shut down and abort auto-sync before the minute boundary is ever reached.
  - Fixed re-anchor jump: when auto-sync finishes within the same minute, aligns `NEXT_DISPLAY_CLOCK` smoothly without flashing the display; if a cross-minute sync occurs under extreme latency, immediately renders and displays the current minute instead of skipping ahead to the next.
- **Battery IR Drop Distortion & Redundant `:01` Full Refresh**: Fixed battery bouncing (e.g. 100% -> 92% -> 100%) caused by sampling during Wi-Fi load drop:
  - Sample quiet open-circuit voltage (OCV) immediately upon waking before the top-of-the-hour refresh, prior to enabling Wi-Fi or refreshing the display.
  - Eliminated the redundant secondary full PNG refresh at `XX:01` (and the resulting 2.7s latency spike at `XX:02`), preserving partial DIGITS refresh for `XX:01`.
  - Added monotonic discharge filter: when not actively charging, battery percentage is clamped to never increase due to temperature fluctuations.
- **420ms / 1420ms Dual-Peak Refresh Latency**: Synchronized `NEXT_DISPLAY_CLOCK`, `NEXT_FRAME_EPOCH`, and `CURRENT_FRAME_EPOCH` with `DRIFT_ADJUST_SECONDS` when applying drift setback after suspend, eliminating the 1000ms schedule misalignment.

### Changed

- **Substantially Extended Battery Life (From ~46h to 100-140+ Hours / 4-6 Days)**:
  - Increased default `AUTO_TIME_SYNC_INTERVAL_HOURS` from `1` to `4` (since learned trim is now permanently persisted and steady-state drift is $< 0.3\,\text{s/hr}$).
  - Reduced `TIME_SYNC_TIMEOUT` from 45s to 20s.
  - Set default `BATTERY_REFRESH_SETTLE_SECONDS` to `0` (eliminating 25s of awake idling every hour).
  - Reduced default `RTC_WAKE_LEAD_SECONDS` from 3s to 2s.
- **Adaptive Calibration Safeguards**:
  - Added low-battery damping: clamps adaptive step to $\pm 500$ PPM when battery voltage $< 3600\text{mV}$ to prevent dying crystal slowdown from corrupting converged trim.
  - Expanded accepted calibration interval `ELAPSED_SEC` up to 28800s (8 hours) to support multi-hour auto-sync intervals.
  - Bumped settings schema to version 7 with automatic migration.

## 2.5.5 - 2026-10-10

Based on the 48.5-hour 2.5.4 empirical test log (39 successful hourly syncs, 794 forward drift adjustments).

### Changed

- **Forced Top-of-the-Hour Auto-Sync**: Startup time synchronization now records its timestamp independently (`LAST_SYNC_EPOCH`) without setting `LAST_AUTO_SYNC_EPOCH`. The first top-of-the-hour (`:00`) after startup and every hourly sync with `AUTO_TIME_SYNC_INTERVAL_HOURS=1` is now guaranteed to trigger whenever 300 seconds have passed since startup or manual sync, eliminating the legacy 93-minute startup gap.
- **Dynamic Damping Factor (Fast Cold-Start Convergence)**: Closed-loop adaptive calibration now adjusts step size based on residual drift rate:
  - Aggressive zone ($|\Delta \text{PPM}| \ge 3000$): 80% step (`DRIFT_PPM * 4 / 5`, capped at 10000 PPM) to lock onto physical crystal drift within 1-2 hours instead of 5-6 hours.
  - Transition zone ($1500 \le |\Delta \text{PPM}| < 3000$): 60% step (`DRIFT_PPM * 3 / 5`).
  - Steady state ($|\Delta \text{PPM}| < 1500$): 50% critical damping (`DRIFT_PPM / 2`) to filter network and measurement noise.
- **Wider Minimum Sample Window**: Minimum elapsed interval for calibration accepted down to 600 seconds (10 minutes, previously 1800s), enabling immediate drift learning on the first top-of-the-hour even when KFC starts 10-30 minutes before the hour.

### Added

- **Persistent Learned Trim**: Converged `ADAPTIVE_PPM_TRIM` is now automatically mirrored to flash (`learned_ppm.trim`) and restored upon KFC startup, allowing subsequent runs or reboot cycles to operate at steady-state precision from minute 1.

## 2.5.4 - 2026-10-08

Based on the complete 137-hour 2.5.3 discharge log (96 successful hourly syncs).

### Changed

- Removed the voltage-scaled PPM curve introduced in 2.5.2. The log showed the suspend/resume drift switching abruptly between regimes (about -13 s/h to +22 s/h before compensation), including fast drift of ~20 s/h at 3700-3567 mV where the curve applied no correction. Regime changes coincided with shifts in the `rtc_late` wake distribution, not with voltage
- Effective PPM is now `RTC_DRIFT_COMPENSATION_PPM + learned trim`, clamped to `[-8000, +12000]`. Negative values move the clock forward after each suspend, so a slow regime can be corrected
- Adaptive calibration keeps the 0.5 damping but allows steps up to ±6000 PPM per sync and limits the trim to the range the effective PPM can actually use (anti-windup). Replaying the 2.5.3 log, this controller gives a mean hourly error of about 5.0 s/h versus 8.5 s/h measured with 2.5.3
- Calibration accepts sync intervals up to 4 hours and offsets up to 120 s, and ignores residuals above 20000 PPM

### Added

- `calc_drift_adjustment()` helper with signed millisecond carry, plus unit tests for forward correction, anti-windup and sample rejection

## 2.5.3 - 2026-10-02

### Added

- Closed-loop adaptive crystal drift calibration (`AUTO_DRIFT_CALIBRATION=1`, enabled by default):
  - Automatically measures residual time offset $\Delta t$ and elapsed interval $T_{\text{elapsed}}$ against NTP during hourly syncs (`sntp.lua` exports `/tmp/kfc/last_sntp_sync`)
  - Calculates residual drift error rate: $\Delta \text{PPM} = \frac{-\Delta t}{T_{\text{elapsed}}} \times 10^6$
  - Applies damped integral feedback trim ($\alpha = 0.5$, $\text{step} = \Delta \text{PPM} / 2$, clamped to $\pm 1500$ PPM/hr) to smoothly calibrate individual crystal variations across temperature and hardware aging without hunting or overshoot
  - Dynamically combines feedforward voltage scaling with closed-loop trim: $\text{Effective PPM} = \text{clamp}(\text{Base}(V) + \text{Trim}, 0, 8000)$
  - Restricts calibration to reliable time intervals ($1800\text{s} \le T_{\text{elapsed}} \le 10800\text{s}$, $|\Delta t| \le 60\text{s}$) and bounds total trim to $[-3000, +3000]$ PPM
  - Persists learned trim across suspends via `/tmp/kfc/adaptive_ppm.trim` and automatically preserves the last converged value when offline or when Wi-Fi is unavailable
- Comprehensive unit test coverage in `tests/test_refresh_timing.sh` for adaptive PPM trim, damping calculations, bounds clamping, and schema version 6 migration

### Changed

- Bumped settings schema to version 6 with `AUTO_DRIFT_CALIBRATION=1` in `kfc/settings.conf` and automatic migration for existing configurations

## 2.5.2 - 2026-10-02

### Changed

- Updated default `RTC_DRIFT_COMPENSATION_PPM` from 1414 to 5400 based on 150-hour empirical discharge telemetry, perfectly counteracting ~18.5s/h fast crystal drift at high battery voltage (>=4050mV)
- Implemented `calc_effective_ppm()` continuous piecewise linear scaling for RTC drift compensation:
  - $\ge 4050\text{mV}$: 100% of base PPM (5400 PPM, compensating ~18.3s/h fast drift)
  - $3950\text{mV} \sim 4050\text{mV}$: linear ramp down to 0 PPM across the 100mV transition zone (e.g. 2700 PPM at 4000mV, matching ~8.2s/h drift)
  - $< 3950\text{mV}$: completely suppressed (0 PPM) to avoid compounding crystal lag
- Added low-battery Wi-Fi protection in hourly auto-sync: skips Wi-Fi initiation when battery voltage is below 3550mV (~7%), preventing 200-300mA inrush current spikes from triggering PMIC brownout shutdowns and allowing the device to run on local RTC down to empty

### Added

- Unit test coverage in `tests/test_refresh_timing.sh` for `calc_effective_ppm()` voltage interpolation

## 2.5.1 - 2026-09-25

### Added

- Physical battery voltage sampling (`gasgauge-info -v` and sysfs fallback) with runtime IPC export (`battery.volt`) and millivolt telemetry in runtime logs
- Empirical non-linear voltage-to-percentage piecewise estimation model (`calc_battery_from_voltage()`) calibrated against actual Kindle 4 discharge telemetry (4120mV down to 3420mV)

### Changed

- Battery percentage calculation in `get_battery_level()` now prioritizes physical voltage over the distorted Kindle 4 fuel gauge coulomb counter (`gasgauge-info -c`)
- RTC suspend wall-clock drift compensation dynamically adapts to battery voltage: setback (`PPM`) is automatically suppressed when battery voltage is below 3950mV, preventing reverse clock lag caused by crystal oscillator slowdown under low voltage

### Fixed

- Hourly automatic SNTP time synchronization interval check: added a 300-second (5-minute) tolerance margin to prevent Wi-Fi handshake and NTP network latency (~7-10s) from skipping the next hourly interval check
- Migrated settings version check in `tests/test_refresh_timing.sh` to match schema version 5

## 2.5.0 - 2026-08-27

### Added

- Configurable periodic SNTP synchronization, checked at each hour and scheduled from the last successful synchronization
- Optional passive hourly NTP offset checks for clock-drift diagnostics
- Configurable RTC suspend/resume wall-clock compensation through `RTC_DRIFT_COMPENSATION_PPM`
- Persistent-renderer `ADJUST` requests for applying whole-second clock corrections without starting another LuaJIT process

### Changed

- Wi-Fi shutdown now also applies the Kindle hardware RF-kill property
- Idle suspend now defaults to 15 seconds and hourly battery settling to 25 seconds
- Wi-Fi connection, synchronization, and battery-settle durations now use monotonic `/proc/uptime` measurements, so SNTP wall-clock steps cannot create negative or extended waits
- Runtime logs now allow up to 4 MiB and no longer query or log battery status every second during the hourly settle window
- Settings schema is now version 5

### Fixed

- `--check-only` now observes NTP offset without calling `settimeofday`
- `AUTO_TIME_SYNC_INTERVAL_HOURS` now honors its configured interval instead of synchronizing every hour for every positive value
- Automatic synchronization only re-anchors the virtual clock after a successful result and retries a failure at the next hourly check
- KUAL metadata, packaged documentation, and release version now agree on 2.5.0

## 2.4.5 - 2026-08-21

### Added

- A persistent LuaJIT renderer with a FIFO command protocol and startup `PING/PONG` handshake
- Cached 0–9 digit cards and next-minute preparation of only the changed one- or two-card region
- Direct 8-bit framebuffer writes and Kindle 4 `FBIO_EINK_UPDATE_DISPLAY_AREA` partial refreshes, with an MXCFB compatibility branch
- Centisecond refresh diagnostics from `/proc/uptime`, including start, target-boundary, return time, offsets, and RTC lateness
- Bounded persistent logs, one previous-session log, optional debug logging, and renderer/RTC fallback diagnostics
- Hourly gas-gauge settling and sampling so battery changes do not force ordinary minutes into full redraws

### Changed

- Startup now synchronizes time before the first frame and always turns Wi-Fi off afterward
- The idle interval is 60 seconds and the RTC wake margin is fixed at three seconds
- Ordinary minutes no longer encode PNG files; they publish the prepared changed-digit buffer directly
- Refresh scheduling uses fixed 800 ms partial and 1400 ms full visible-duration estimates; runtime driver timings never modify them
- The persistent renderer retains FreeType faces, digit caches, the framebuffer mapping, and the prepared region between minutes

### Fixed

- FIFO creation now tries `mkfifo`, BusyBox, and `mknod`, and falls back safely if the persistent worker cannot start
- Partial-refresh failures disable the optimization for the current session and fall back to validated full PNG rendering
- Normal logs are limited to approximately one summary record per minute and rotate before unbounded growth

### Known limitations

- Kindle 4 suspend/resume can make the system wall clock run fast; periodic SNTP is still needed for long unattended runs
- The eInkFB ioctl may return before the visible waveform finishes, so recorded return time is not the physical end of screen motion
- A manual SNTP operation that crosses a minute boundary can briefly race with minute publication; the subsequent re-anchor and full refresh recover the display

## 2.2.4 - 2026-08-20

### Fixed

- A virtual minute clock now advances from the startup or SNTP anchor instead of deriving every frame from the post-resume system clock
- RTC alarms now follow an absolute PMIC schedule and compensate the next relative delay after an early or late resume
- Frame metadata binds the sampled battery level to its target minute so stale pre-rendered images are rejected

### Changed

- The startup and post-key awake interval now defaults to three minutes instead of ten
- The packaged defaults now use left landscape orientation, 12-hour time, and the dark theme
- Partial and full E Ink refreshes start before the virtual minute boundary so the visible transition is centered around it
- RTC diagnostics now record planned and actual PMIC epochs, resume lateness, selected relative delay, frame battery samples, and display timing

## 2.2.3 - 2026-08-18

### Changed

- Renamed the extension from `kclock` to lowercase `kfc`
- The install path is now `/mnt/us/extensions/kfc`, runtime state is in `/tmp/kfc`, and the main log is `kfc/logs/kfc.log`
- Updated the KUAL menu name, extension ID, renderer paths, documentation, and release directory to use `kfc`

## 2.2.2 - 2026-08-18

### Fixed

- Resume time is now compared with the scheduled RTC wake time
- A hardware wake occurring at least about two seconds early is treated as a power-button wake and restarts the ten-minute awake interval
- Normal minute RTC wakes do not restart the awake interval, so the clock returns to suspend after updating and pre-rendering

## 2.2.1 - 2026-08-18

### Changed

- Manual synchronization now uses KOReader LuaSocket SNTP directly instead of probing `ntpdate` and `ntpd`
- After ten minutes without a physical-key press, the clock uses RTC Suspend-to-RAM between minute updates
- The power button can wake the suspended Kindle; ordinary physical keys restart the interval while the clock is already awake
- RTC wake is scheduled shortly before the next absolute minute boundary; unsupported RTC suspend falls back to awake waiting

## 2.2.0 - 2026-08-18

### Added

- Background pre-rendering of the next minute for direct publication at the absolute minute boundary
- Manual synchronization on the Kindle Keyboard key, trying `ntpdate`, `ntpd`, then KOReader LuaSocket SNTP
- Alibaba Cloud NTP defaults: `ntp1.aliyun.com`, `ntp2.aliyun.com`, and `ntp.aliyun.com`
- Back-key forced full refresh using the upstream clear-then-redraw sequence

### Changed

- Wi-Fi remains off while the clock runs, is enabled temporarily for synchronization, and returns to its launch-time state on exit
- Startup, hourly boundaries, and successful synchronization use a full clear and redraw
- Frames, PID files, and key/synchronization events now live in `/tmp/kclock`
- Launcher and runtime logs now persist under `kclock/logs` for USB access

## 2.1.0 - 2026-08-18

Initial public release of the custom Kindle 4 flip clock edition.

### Added

- Flip-clock-style four-digit layout rendered with KOReader's graphics stack
- Portrait and landscape orientations in all four rotations
- Light/dark themes and 12/24-hour formats
- Gregorian date, weekday, Chinese lunar date, AM/PM, and battery display
- Persistent settings controlled by physical keys
- Physical-key shortcuts and an on-screen shortcut page
- Direct minute refresh with periodic full clears
- First-frame validation and guarded cleanup to restore the Kindle framework
- Official Douyin Sans Bold font with its OFL-1.1 license

### Changed from the original concept

- Replaced the SVG, `rsvg-convert`, and `pngcrush` pipeline with LuaJIT, FreeType, and BlitBuffer from KOReader
- Kept Wi-Fi state unchanged
- Removed the simulated transition frame in favor of direct refreshes
