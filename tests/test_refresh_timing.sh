#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
DEFINITIONS=$(sed -e '/^main() {/,$d' \
  -e '/^\. "\$SRC_DIR\/time_sync\.sh"$/d' "$ROOT/kfc/src/start.sh")
eval "$DEFINITIONS"

monotonic_centiseconds >/dev/null

log_message() { :; }
save_settings() { :; }
SETTINGS_VERSION=3
RTC_WAKE_LEAD_SECONDS=2
TIME_SYNC_TIMEOUT=45
PARTIAL_REFRESH_DURATION_MS=800
FULL_REFRESH_DURATION_MS=1400
load_settings
[ "$SETTINGS_VERSION" = 14 ]
[ "$RTC_WAKE_LEAD_SECONDS" = 2 ]
[ "$AUTO_DRIFT_CALIBRATION" = 1 ]
[ "$AUTO_TIME_SYNC_INTERVAL_HOURS" = 0 ]
[ "$BATTERY_REFRESH_SETTLE_SECONDS" = 0 ]
[ "$TIME_SYNC_TIMEOUT" = 20 ]
[ "$PARTIAL_REFRESH_DURATION_MS" = 800 ]
[ "$FULL_REFRESH_DURATION_MS" = 1800 ]

SETTINGS_VERSION=8
RTC_WAKE_LEAD_SECONDS=2
AUTO_TIME_SYNC_INTERVAL_HOURS=6
TIME_SYNC_TIMEOUT=20
PARTIAL_REFRESH_DURATION_MS=800
FULL_REFRESH_DURATION_MS=1400
load_settings
[ "$SETTINGS_VERSION" = 14 ]
[ "$RTC_WAKE_LEAD_SECONDS" = 2 ]
[ "$AUTO_TIME_SYNC_INTERVAL_HOURS" = 2 ]
[ "$TIME_SYNC_TIMEOUT" = 20 ]
[ "$PARTIAL_REFRESH_DURATION_MS" = 800 ]
[ "$FULL_REFRESH_DURATION_MS" = 1800 ]

SETTINGS_VERSION=9
TIME_SYNC_TIMEOUT=30
PARTIAL_REFRESH_DURATION_MS=800
FULL_REFRESH_DURATION_MS=1400
load_settings
[ "$SETTINGS_VERSION" = 14 ]
[ "$TIME_SYNC_TIMEOUT" = 30 ]
[ "$PARTIAL_REFRESH_DURATION_MS" = 800 ]
[ "$FULL_REFRESH_DURATION_MS" = 1800 ]
TIME_SYNC_TIMEOUT=20

SETTINGS_VERSION=10
PARTIAL_REFRESH_DURATION_MS=700
FULL_REFRESH_DURATION_MS=1600
load_settings
[ "$SETTINGS_VERSION" = 14 ]
[ "$PARTIAL_REFRESH_DURATION_MS" = 700 ]
[ "$FULL_REFRESH_DURATION_MS" = 1600 ]

SETTINGS_VERSION=13
TIME_SYNC_TIMEOUT=20
PARTIAL_REFRESH_DURATION_MS=600
FULL_REFRESH_DURATION_MS=1800
load_settings
[ "$SETTINGS_VERSION" = 14 ]
[ "$TIME_SYNC_TIMEOUT" = 20 ]
[ "$PARTIAL_REFRESH_DURATION_MS" = 800 ]
[ "$FULL_REFRESH_DURATION_MS" = 1800 ]

SETTINGS_VERSION=13
TIME_SYNC_TIMEOUT=30
PARTIAL_REFRESH_DURATION_MS=700
FULL_REFRESH_DURATION_MS=1500
load_settings
[ "$SETTINGS_VERSION" = 14 ]
[ "$TIME_SYNC_TIMEOUT" = 30 ]
[ "$PARTIAL_REFRESH_DURATION_MS" = 700 ]
[ "$FULL_REFRESH_DURATION_MS" = 1500 ]
TIME_SYNC_TIMEOUT=20
PARTIAL_REFRESH_DURATION_MS=800
FULL_REFRESH_DURATION_MS=1800

# Test full_refresh performs two-phase deep clean (`eips -f -c` -> 800ms settle -> `eips -f -g`)
EIPS_CALLS=""
eips() { EIPS_CALLS="${EIPS_CALLS}${EIPS_CALLS:+;}eips $*"; return 0; }
sleep_ms() { EIPS_CALLS="${EIPS_CALLS}${EIPS_CALLS:+;}sleep_ms $1"; return 0; }
full_refresh "/tmp/kfc/next.png"
[ "$EIPS_CALLS" = "eips -f -c;sleep_ms 800;eips -f -g /tmp/kfc/next.png" ]

# Test display_frame only triggers full_refresh when FORCE_FULL=1, while BOTH FORCE_FULL=0/1 use full settle hold (2000ms)
FAKE_CS=5000
monotonic_centiseconds() { echo "$FAKE_CS"; }
EIPS_CALLS=""
DISPLAY_SETTLE_DEADLINE_CS=""
display_frame "/tmp/kfc/next.png" 0 3600 80
[ "$EIPS_CALLS" = "eips -g /tmp/kfc/next.png" ]
[ "$DISPLAY_SETTLE_DEADLINE_CS" = "5200" ]
EIPS_CALLS=""
DISPLAY_SETTLE_DEADLINE_CS=""
display_frame "/tmp/kfc/current.png" 1 3600 80
[ "$EIPS_CALLS" = "eips -f -c;sleep_ms 800;eips -f -g /tmp/kfc/current.png" ]
[ "$DISPLAY_SETTLE_DEADLINE_CS" = "5200" ]
unset -f eips sleep_ms

NEXT_FRAME_EPOCH=120
NEXT_DISPLAY_CLOCK=120
NEXT_FRAME_KIND=partial
NEXT_FRAME_CHANGED_DIGITS=1
sleep_until_monotonic_centiseconds() {
  TEST_SLEEP_TARGET="$1"
  return 0
}

prepare_refresh_release 119
[ "$REFRESH_PROFILE_KIND" = digit1 ]
[ "$REFRESH_DURATION_MS" = 800 ]
[ "$REFRESH_BOUNDARY_UPTIME_CS" = 5100 ]
[ "$REFRESH_PLANNED_START_UPTIME_CS" = 5060 ]
[ "$TEST_SLEEP_TARGET" = 5060 ]
[ "$(format_monotonic_centiseconds 5060)" = 50.60 ]
format_cs_into TEST_FMT_CS 5005
[ "$TEST_FMT_CS" = "50.05" ]
format_cs_into TEST_FMT_CS 5070
[ "$TEST_FMT_CS" = "50.70" ]
if format_cs_into TEST_FMT_CS bad; then exit 1; fi
[ "$TEST_FMT_CS" = "unknown" ]

NEXT_FRAME_CHANGED_DIGITS=2
select_refresh_profile 3600
[ "$REFRESH_PROFILE_KIND" = digit2 ]
[ "$REFRESH_DURATION_MS" = 800 ]

NEXT_FRAME_KIND=png
select_refresh_profile 3600
[ "$REFRESH_PROFILE_KIND" = full ]
[ "$REFRESH_DURATION_MS" = 1800 ]

parse_partial_detail "170 612 260 178 DIGITS 1 START_CS 5058 END_CS 5133"
[ "$PARTIAL_CHANGED_COUNT" = 1 ]
[ "$PARTIAL_START_CS" = 5058 ]
[ "$PARTIAL_END_CS" = 5133 ]

# Effective PPM no longer depends on voltage; trim and feedforward may drive it negative.
[ "$(calc_effective_ppm 4120 5400)" = "5400" ]
[ "$(calc_effective_ppm 3800 5400)" = "5400" ]
[ "$(calc_effective_ppm "" 5400)" = "5400" ]
[ "$(calc_effective_ppm 4120 0)" = "0" ]
[ "$(calc_effective_ppm 4120 0 3000)" = "0" ]
[ "$(calc_effective_ppm 3800 5400 300)" = "5700" ]
[ "$(calc_effective_ppm 3800 5400 -9000)" = "-3600" ]
[ "$(calc_effective_ppm 4120 5400 9000)" = "12000" ]
[ "$(calc_effective_ppm 4120 5400 -20000)" = "-8000" ]
[ "$(calc_effective_ppm "" 5400 -7500 5100)" = "3000" ]
[ "$(calc_effective_ppm "" 5400 6000 5000)" = "12000" ]
[ "$(calc_effective_ppm "" 5400 -10000 -5000)" = "-8000" ]

# Signed drift adjustment with millisecond carry.
DRIFT_REMAINDER_MS=0
for _ in 1 2 3; do calc_drift_adjustment 57 5400; [ "$DRIFT_ADJUST_SECONDS" = 0 ]; done
[ "$DRIFT_REMAINDER_MS" = 918 ]
calc_drift_adjustment 57 5400
[ "$DRIFT_ADJUST_SECONDS" = -1 ]
[ "$DRIFT_REMAINDER_MS" = 224 ]
DRIFT_REMAINDER_MS=0
for _ in 1 2 3 4; do calc_drift_adjustment 57 -3600; [ "$DRIFT_ADJUST_SECONDS" = 0 ]; done
calc_drift_adjustment 57 -3600
[ "$DRIFT_ADJUST_SECONDS" = 1 ]
[ "$DRIFT_REMAINDER_MS" = -25 ]
if calc_drift_adjustment 57 0; then exit 1; fi
DRIFT_REMAINDER_MS=0

# Test update_adaptive_drift_trim
RUNTIME_DIR=$(mktemp -d 2>/dev/null || mktemp -d -t 'kfc')
mkdir -p "$RUNTIME_DIR" /tmp/kfc
BASE_DIR="$RUNTIME_DIR"
LOG_DIR="$RUNTIME_DIR"
LOG_FILE="$RUNTIME_DIR/kfc.log"
SYNC_PID_FILE="$RUNTIME_DIR/time_sync.pid"
SYNC_RESULT_FILE="$RUNTIME_DIR/time_sync.result"
SYNC_RESULT_TMP="$RUNTIME_DIR/time_sync.result.tmp"
TRIM_PERSIST_FILE="$BASE_DIR/learned_ppm.trim"
AUTO_DRIFT_CALIBRATION=1
RTC_DRIFT_COMPENSATION_PPM=5400
ADAPTIVE_PPM_TRIM=0
SYNC_STAT_FILE="$RUNTIME_DIR/last_sntp_sync"
printf "OFFSET_MS=-1800\nELAPSED_SEC=3600\nDRIFT_PPM=500\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "166" ]
[ "$(cat "$RUNTIME_DIR/adaptive_ppm.trim")" = "166" ]
[ "$(cat "$TRIM_PERSIST_FILE")" = "166" ]
[ ! -f "$SYNC_STAT_FILE" ]

# Steady-state zone (< 1500 PPM): 33% damping (1/3)
printf "OFFSET_MS=-1800\nELAPSED_SEC=3600\nDRIFT_PPM=400\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "299" ]

# Transition zone (1500 <= |PPM| < 3000): 60% step (2000 * 3 / 5 = 1200)
printf "OFFSET_MS=-7200\nELAPSED_SEC=3600\nDRIFT_PPM=2000\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "1499" ]

# Aggressive zone (|PPM| >= 3000): 80% step (-5000 * 4 / 5 = -4000)
printf "OFFSET_MS=18000\nELAPSED_SEC=3600\nDRIFT_PPM=-5000\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "-2501" ]

# Large residual: step capped at 10000 PPM
printf "OFFSET_MS=72000\nELAPSED_SEC=3600\nDRIFT_PPM=-20000\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "-12501" ]

# Anti-windup: trim stops where effective PPM reaches -8000 (trim = -13400)
printf "OFFSET_MS=72000\nELAPSED_SEC=3600\nDRIFT_PPM=-20000\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "-13400" ]
[ "$(calc_effective_ppm "" 5400 "$ADAPTIVE_PPM_TRIM")" = "-8000" ]

# Short elapsed interval accepted (>= 600s)
printf "OFFSET_MS=1000\nELAPSED_SEC=900\nDRIFT_PPM=0\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ ! -f "$SYNC_STAT_FILE" ]

# Too-short interval ignored (< 600s): trim is unchanged
printf "OFFSET_MS=1000\nELAPSED_SEC=300\nDRIFT_PPM=500\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "-13400" ]

# Test restore_persistent_adaptive_trim
rm -f "$RUNTIME_DIR/adaptive_ppm.trim"
ADAPTIVE_PPM_TRIM=0
restore_persistent_adaptive_trim
[ "$ADAPTIVE_PPM_TRIM" = "-13400" ]
[ "$(cat "$RUNTIME_DIR/adaptive_ppm.trim")" = "-13400" ]

# Implausible samples are ignored
printf "OFFSET_MS=-90000\nELAPSED_SEC=3600\nDRIFT_PPM=25000\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "-13400" ]
printf "OFFSET_MS=-9000\nELAPSED_SEC=90000\nDRIFT_PPM=450\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "-13400" ]

# Test hourly auto-sync scheduling logic
CURRENT_FRAME_EPOCH=3600
AUTO_TIME_SYNC_INTERVAL_HOURS=1
SYNC_PID=""
CURRENT_FRAME_BATTERY=80
AUTO_SYNC_RESULT_FILE="$RUNTIME_DIR/auto_sync.result"
AUTO_SYNC_RESULT_TMP="$RUNTIME_DIR/auto_sync.result.tmp"
get_battery_voltage() { echo 4000; }
get_battery_level() { echo 80; }
BATTERY_REFRESH_SETTLE_SECONDS=0

# Mock scheduler_now to 19:00:00 (epoch 3600)
scheduler_now() { echo 3600; }
time_sync_now() { return 0; }
start_time_sync() { :; }

# Case 1: First top-of-the-hour after startup (LAST_AUTO_SYNC_EPOCH=0, startup at 1620, elapsed=1980s >= 300s)
LAST_AUTO_SYNC_EPOCH=0
LAST_SYNC_EPOCH=1620
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = 1 ]

# Case 2: Cooldown active (synced 100s ago at epoch 3500)
LAST_SYNC_EPOCH=3500
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = 0 ]

# Case 3: Regular hourly sync (interval=1, last sync at epoch 0)
LAST_AUTO_SYNC_EPOCH=0
LAST_SYNC_EPOCH=0
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = 1 ]

# Case 4: Unconverged (DRIFT_CONVERGED_STREAK < 2) forces 1h sync even when AUTO_TIME_SYNC_INTERVAL_HOURS=6
AUTO_TIME_SYNC_INTERVAL_HOURS=6
DRIFT_CONVERGED_STREAK=0
LAST_AUTO_SYNC_EPOCH=3600
LAST_SYNC_EPOCH=3600
SYNC_PID=""
scheduler_now() { echo 7200; }
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = 1 ]

# Two consecutive accurate syncs (|DRIFT_PPM| <= 300 and |OFFSET_MS| <= 2000) reach DRIFT_CONVERGED_STREAK=2
printf "OFFSET_MS=-360\nELAPSED_SEC=3600\nDRIFT_PPM=100\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$DRIFT_CONVERGED_STREAK" = 1 ]
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = 1 ]

printf "OFFSET_MS=180\nELAPSED_SEC=3600\nDRIFT_PPM=-50\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$DRIFT_CONVERGED_STREAK" = 2 ]

# Case 5: Converged (DRIFT_CONVERGED_STREAK=2), Interval=2: 1 hour later at 20:00 (not due), 2 hours later at 21:00 (due)
AUTO_TIME_SYNC_INTERVAL_HOURS=2
LAST_AUTO_SYNC_EPOCH=3600
LAST_SYNC_EPOCH=3600
SYNC_PID=""
scheduler_now() { echo 7200; }
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = 0 ]

scheduler_now() { echo 10800; }
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = 1 ]

# Case 6: Converged (DRIFT_CONVERGED_STREAK=2), Interval=4: maximum blind window is capped to 2 hours
AUTO_TIME_SYNC_INTERVAL_HOURS=4
LAST_AUTO_SYNC_EPOCH=3600
LAST_SYNC_EPOCH=3600
scheduler_now() { echo 7200; }
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = 0 ]
scheduler_now() { echo 10800; }
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = 1 ]

# Test low-voltage adaptive drift damping (< 3600mV clamped to +/-500) and streak reset on large drift
get_battery_voltage() { echo 3500; }
printf "OFFSET_MS=-7200\nELAPSED_SEC=3600\nDRIFT_PPM=2000\n" > "$SYNC_STAT_FILE"
ADAPTIVE_PPM_TRIM=0
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "500" ]
[ "$DRIFT_CONVERGED_STREAK" = "0" ]

# Test monotonic discharge filter (when not charging, sampled 85 > current 80 is capped to 80)
get_battery_level() { echo 85; }
get_battery_voltage() { echo 4000; }
is_battery_charging() { return 1; }
CURRENT_FRAME_BATTERY=80
NEXT_FRAME_EPOCH=3600
SYNC_PID=""
cancel_next_frame_render
start_next_frame_render
[ "$NEXT_FRAME_BATTERY" = 80 ]

# When charging, battery level can rise (sampled 85 is allowed)
is_battery_charging() { return 0; }
CURRENT_FRAME_BATTERY=80
NEXT_FRAME_EPOCH=3600
SYNC_PID=""
cancel_next_frame_render
start_next_frame_render
[ "$NEXT_FRAME_BATTERY" = 85 ]
cancel_next_frame_render

# Test that render_current_frame preserves locked CURRENT_FRAME_BATTERY instead of re-sampling under load
get_battery_level() { echo 65; }
CURRENT_FRAME_BATTERY=82
CURRENT_FRAME_EPOCH=3660
render_frame() { :; }
render_current_frame
[ "$CURRENT_FRAME_BATTERY" = 82 ]
[ "$BATTERY_LEVEL" = 82 ]

# Test ACCUMULATED_SLEPT_SECONDS denominator in update_adaptive_drift_trim
# OFFSET_MS=-1800ms over ELAPSED_SEC=3600s (naive 500ppm), but actual sleep was 1800s -> true residual is 1000ppm -> 1/3 step = +333ppm
get_battery_voltage() { echo 4000; }
rm -f "$RUNTIME_DIR/battery.volt"
ADAPTIVE_PPM_TRIM=0
ACCUMULATED_SLEPT_SECONDS=1800
printf "OFFSET_MS=-1800\nELAPSED_SEC=3600\nDRIFT_PPM=500\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "333" ]
[ "$ACCUMULATED_SLEPT_SECONDS" = "0" ]

# Test synchronous partial pre-render when PARTIAL_ELIGIBLE=1 (zero background subshell fork)
RENDER_SERVER_READY=1
HELP_VISIBLE=0
CURRENT_FRAME_EPOCH=3600
NEXT_FRAME_EPOCH=3660
CURRENT_FRAME_BATTERY=82
NEXT_RENDER_PID=""
rm -f "$PARTIAL_DISABLED_FILE"
prepare_partial_frame() {
  PARTIAL_CHANGED_COUNT=2
  return 0
}
start_next_frame_render
[ -z "$NEXT_RENDER_PID" ]
[ "$NEXT_FRAME_READY" = 1 ]
[ "$NEXT_FRAME_KIND" = "partial" ]
[ "$NEXT_FRAME_CHANGED_DIGITS" = "2" ]
[ "$(cat "$NEXT_FRAME_META")" = "partial 3660 82 2" ]

# Test WAIT_UNTIL FFI boundary assignment in prepare_refresh_release
run_wait_until_renderer() {
  REFRESH_BOUNDARY_UPTIME_CS=7500
  REFRESH_PLANNED_START_UPTIME_CS=7460
  return 0
}
REFRESH_SCHEDULE_EPOCH=0
prepare_refresh_release 3659
[ "$REFRESH_BOUNDARY_UPTIME_CS" = "7500" ]
[ "$REFRESH_PLANNED_START_UPTIME_CS" = "7460" ]

# Test DISPLAY_SETTLE_DEADLINE_CS wait before RTC suspend and >= 5s minimum alarm
RTC_PATH="$RUNTIME_DIR/wakeup_enable"
POWER_STATE_PATH="$RUNTIME_DIR/power_state"
RTC_PMIC_EPOCH_PATH="$RUNTIME_DIR/pmic_epoch"
LOG_FILE="$RUNTIME_DIR/test.log"
echo "0" > "$RTC_PATH"
echo "1000" > "$RTC_PMIC_EPOCH_PATH"
: > "$POWER_STATE_PATH"
DISPLAY_SETTLE_DEADLINE_CS=7560
TEST_SLEEP_TARGET=""
date() { echo 3600; }
# Short alarm (3604 - 3600 = 4s < 5s) must be rejected after waiting for settle deadline
if try_rtc_suspend 3604; then exit 1; fi
[ "$TEST_SLEEP_TARGET" = "7560" ]
[ -z "$DISPLAY_SETTLE_DEADLINE_CS" ]

# Rejected suspend (kernel refuses `echo mem`): must return a plain failure
# status instead of aborting the shell, disarm the RTC alarm, and not count
# the interval as RTC sleep.
rm -f "$POWER_STATE_PATH"
mkdir -p "$POWER_STATE_PATH"
echo "0" > "$RTC_PATH"
ACCUMULATED_SLEPT_SECONDS=0
RTC_FAILURE_LOGGED=0
REJECT_STATUS=0
try_rtc_suspend 3700 2>/dev/null || REJECT_STATUS=$?
[ "$REJECT_STATUS" -ge 1 ] && [ "$REJECT_STATUS" -le 255 ]
[ "$(cat "$RTC_PATH")" = "0" ]
[ "$ACCUMULATED_SLEPT_SECONDS" = "0" ]
rmdir "$POWER_STATE_PATH"

# Test 2-hour convergence retention (slept=7000s, offset=-4900ms -> 700ppm <= 1000ppm and offset <= 10000ms stays converged)
DRIFT_CONVERGED_STREAK=2
ACCUMULATED_SLEPT_SECONDS=7000
printf "OFFSET_MS=-4900\nELAPSED_SEC=7200\nDRIFT_PPM=700\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$DRIFT_CONVERGED_STREAK" = "3" ]

# Test 1000ppm steady-state convergence retention and 1/3 damping (avoids 885ppm oscillation reset)
DRIFT_CONVERGED_STREAK=1
ADAPTIVE_PPM_TRIM=-1465
DRIFT_REMAINDER_MS=234
ACCUMULATED_SLEPT_SECONDS=3383
printf "OFFSET_MS=2760\nELAPSED_SEC=3607\nDRIFT_PPM=-765\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "-1760" ]
[ "$DRIFT_CONVERGED_STREAK" = "2" ]

# Test > 15s offset trips the error fuse even when sample is rejected for trim learning (ELAPSED < 600s)
DRIFT_CONVERGED_STREAK=3
ADAPTIVE_PPM_TRIM=0
printf "OFFSET_MS=18600\nELAPSED_SEC=300\nDRIFT_PPM=-600\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "0" ]
[ "$DRIFT_CONVERGED_STREAK" = "0" ]

# Test > 15s offset trips the error fuse on valid sample: resets streak to 0 and collapses to 1h
ADAPTIVE_PPM_TRIM=0
ACCUMULATED_SLEPT_SECONDS=31000
printf "OFFSET_MS=18600\nELAPSED_SEC=32418\nDRIFT_PPM=-600\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "-200" ]
[ "$DRIFT_CONVERGED_STREAK" = "0" ]

# Test large offset > 120s is calibrated rather than dropped (fixes permanent calibration deadlock)
ADAPTIVE_PPM_TRIM=0
ACCUMULATED_SLEPT_SECONDS=25000
printf "OFFSET_MS=188000\nELAPSED_SEC=25200\nDRIFT_PPM=-7500\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "-6016" ]
[ "$DRIFT_CONVERGED_STREAK" = "0" ]

# Test bimodal crystal mode jump (|DRIFT_PPM| >= 8000 over >= 1800s sleep) uses 100% single-step convergence up to 16000 PPM
ADAPTIVE_PPM_TRIM=-10649
DRIFT_CONVERGED_STREAK=22
DRIFT_REMAINDER_MS=0
ACCUMULATED_SLEPT_SECONDS=6840
printf "OFFSET_MS=-86559\nELAPSED_SEC=7109\nDRIFT_PPM=-12175\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "2005" ]
[ "$DRIFT_CONVERGED_STREAK" = "0" ]

# Test should_keep_displayed_frame_after_sync prevents backward :00 -> :59 -> :00 double full refresh
CURRENT_FRAME_EPOCH=3600
SYNC_REASON=auto
should_keep_displayed_frame_after_sync 3609
should_keep_displayed_frame_after_sync 3581
should_keep_displayed_frame_after_sync 3555
if should_keep_displayed_frame_after_sync 3554; then exit 1; fi
if should_keep_displayed_frame_after_sync 3660; then exit 1; fi
SYNC_REASON=manual
if should_keep_displayed_frame_after_sync 3609; then exit 1; fi

# Test post-sync frame preparation in should_keep_displayed_frame_after_sync branch
SYNC_REASON=auto
PREPARED_MINUTE=0
prepare_next_minute() { PREPARED_MINUTE=1; }
SYSTEM_NOW=3609
if should_keep_displayed_frame_after_sync "$SYSTEM_NOW"; then
  NEXT_FRAME_EPOCH=$((CURRENT_FRAME_EPOCH + 60))
  NEXT_DISPLAY_CLOCK="$NEXT_FRAME_EPOCH"
  prepare_next_minute
fi
[ "$PREPARED_MINUTE" = "1" ]
[ "$NEXT_DISPLAY_CLOCK" = "3660" ]

# Test rtc_late feedforward: 1/24 EWMA, 250/150ms hysteresis, 450ms streak reset, and trim absorption
CALIBRATED_LATE_MILLI=500
reset_rtc_late_tracking
DRIFT_CONVERGED_STREAK=5
# 9 samples of rtc_late=1 (below 10-sample warmup): feedforward stays 0
for _ in 1 2 3 4 5 6 7 8 9; do record_rtc_resume_lateness 1; done
[ "$INTERVAL_LATE_COUNT" = "9" ]
[ "$RTC_LATE_FF_ACTIVE" = "0" ]
[ "$RTC_LATE_FF_PPM" = "0" ]
[ "$DRIFT_CONVERGED_STREAK" = "5" ]
# Continue feeding rtc_late=1 until EWMA crosses 250ms enter threshold (750ms) but stays < 450ms (950ms):
# feedforward engages WITHOUT prematurely resetting DRIFT_CONVERGED_STREAK!
for _ in 1 2 3 4 5 6 7 8 9 10 11; do record_rtc_resume_lateness 1; done
[ "$INTERVAL_LATE_COUNT" = "20" ]
[ "$RTC_LATE_FF_ACTIVE" = "1" ]
[ "$RTC_LATE_FF_PPM" -gt 2100 ]
[ "$DRIFT_CONVERGED_STREAK" = "5" ]
# Hysteresis retention: drop recent slightly below 250ms (to ~200ms delta); must stay active until < 150ms
RECENT_LATE_MILLI=715
record_rtc_resume_lateness 0
[ "$RTC_LATE_FF_ACTIVE" = "1" ]
[ "$RTC_LATE_FF_PPM" -gt 1200 ]
# Drop below 150ms exit threshold: deactivates cleanly
RECENT_LATE_MILLI=640
record_rtc_resume_lateness 0
[ "$RTC_LATE_FF_ACTIVE" = "0" ]
[ "$RTC_LATE_FF_PPM" = "0" ]
# Large genuine phase shift (>= 450ms delta, e.g. rtc_late=2): resets DRIFT_CONVERGED_STREAK to 0
RECENT_LATE_MILLI=940
record_rtc_resume_lateness 2
[ "$RTC_LATE_FF_ACTIVE" = "1" ]
[ "$RTC_LATE_FF_PPM" -gt 3800 ]
[ "$DRIFT_CONVERGED_STREAK" = "0" ]

# Feedforward absorption into ADAPTIVE_PPM_TRIM on SNTP calibration (positive & negative)
ADAPTIVE_PPM_TRIM=-7500
CALIBRATED_LATE_MILLI=500
INTERVAL_LATE_SUM=22000
INTERVAL_LATE_COUNT=20
ACCUMULATED_SLEPT_SECONDS=3600
ACCUMULATED_FF_MS=14400
ACCUMULATED_FF_REM=0
DRIFT_REMAINDER_MS=0
get_battery_voltage() { echo 4000; }
rm -f "$RUNTIME_DIR/battery.volt"
# AVG_FF_PPM = 14400*1000/3600 = +4000, OFFSET_MS = -1080ms -> residual = +300ppm -> step = +100ppm -> trim += +4100 -> -3400
printf "OFFSET_MS=-1080\nELAPSED_SEC=3600\nDRIFT_PPM=300\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "-3400" ]
[ "$CALIBRATED_LATE_MILLI" = "1100" ]
[ "$ACCUMULATED_FF_MS" = "0" ]
[ "$INTERVAL_LATE_COUNT" = "0" ]
[ "$RTC_LATE_FF_PPM" = "0" ]

# Negative feedforward absorption + low-voltage clamp preserves CALIBRATED_LATE_MILLI
ADAPTIVE_PPM_TRIM=-3400
CALIBRATED_LATE_MILLI=1100
INTERVAL_LATE_SUM=10000
INTERVAL_LATE_COUNT=20
ACCUMULATED_SLEPT_SECONDS=3600
ACCUMULATED_FF_MS=-14400
ACCUMULATED_FF_REM=0
get_battery_voltage() { echo 3500; }
printf "OFFSET_MS=1080\nELAPSED_SEC=3600\nDRIFT_PPM=-300\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ADAPTIVE_PPM_TRIM" = "-3900" ]
[ "$CALIBRATED_LATE_MILLI" = "1100" ]
[ "$ACCUMULATED_FF_MS" = "0" ]

# Rejected sync (< 600s elapsed) resets feedforward & lateness accumulators cleanly
get_battery_voltage() { echo 4000; }
ACCUMULATED_FF_MS=5000
INTERVAL_LATE_SUM=9000
INTERVAL_LATE_COUNT=10
printf "OFFSET_MS=1000\nELAPSED_SEC=300\nDRIFT_PPM=500\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$ACCUMULATED_FF_MS" = "0" ]
[ "$INTERVAL_LATE_COUNT" = "0" ]
CALIBRATED_LATE_MILLI=""
reset_rtc_late_tracking

# Test sub-second DRIFT_REMAINDER_MS folding in update_adaptive_drift_trim
DRIFT_CONVERGED_STREAK=1
DRIFT_REMAINDER_MS=-500
ACCUMULATED_SLEPT_SECONDS=3320
printf "OFFSET_MS=1225\nELAPSED_SEC=3600\nDRIFT_PPM=-340\n" > "$SYNC_STAT_FILE"
update_adaptive_drift_trim
[ "$DRIFT_CONVERGED_STREAK" = "2" ]
[ "$DRIFT_REMAINDER_MS" = "0" ]

# Test universal Wi-Fi failure progressive backoff (applies even when unconverged, streak=1)
AUTO_TIME_SYNC_INTERVAL_HOURS=6
CURRENT_FRAME_EPOCH=7200
LAST_SYNC_EPOCH=3600
LAST_AUTO_SYNC_EPOCH=3600
LAST_AUTO_SYNC_ATTEMPT_EPOCH=25200
DRIFT_CONVERGED_STREAK=1
WIFI_FAIL_STREAK=1
get_battery_voltage() { echo 3800; }
rm -f "$RUNTIME_DIR/battery.volt"
# 1st failure: retries after 1h (25200 + 3600 = 28800)
scheduler_now() { echo 28800; }
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = "1" ]

# 2nd failure: backs off to 2h (28800 + 7200 = 36000)
WIFI_FAIL_STREAK=2
LAST_AUTO_SYNC_ATTEMPT_EPOCH=28800
scheduler_now() { echo 32400; }
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = "0" ]
scheduler_now() { echo 36000; }
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = "1" ]

# 3rd failure: backs off to 3h (36000 + 10800 = 46800)
WIFI_FAIL_STREAK=3
LAST_AUTO_SYNC_ATTEMPT_EPOCH=36000
scheduler_now() { echo 39600; }
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = "0" ]
scheduler_now() { echo 46800; }
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = "1" ]

# 4th failure: backs off to 4h (46800 + 14400 = 61200)
WIFI_FAIL_STREAK=4
LAST_AUTO_SYNC_ATTEMPT_EPOCH=46800
scheduler_now() { echo 57600; }
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = "0" ]
scheduler_now() { echo 61200; }
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = "1" ]

# Test unified 3600mV low-battery protection:
# 1. Cold start (ADAPTIVE_PPM_TRIM=0, DRIFT_CONVERGED_STREAK=0): allows sync at 3580mV (>= 3550mV)
WIFI_FAIL_STREAK=0
ADAPTIVE_PPM_TRIM=0
DRIFT_CONVERGED_STREAK=0
LAST_AUTO_SYNC_EPOCH=3600
LAST_AUTO_SYNC_ATTEMPT_EPOCH=3600
get_battery_voltage() { echo 3580; }
rm -f "$RUNTIME_DIR/battery.volt"
scheduler_now() { echo 7200; }
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = "1" ]

# 2. Calibrated trim (ADAPTIVE_PPM_TRIM=2350, even when DRIFT_CONVERGED_STREAK=0): skips auto-sync at 3580mV (< 3600mV)
ADAPTIVE_PPM_TRIM=2350
DRIFT_CONVERGED_STREAK=0
rm -f "$RUNTIME_DIR/battery.volt"
SYNC_PID=""
refresh_battery_sample_after_hourly_full_refresh >/dev/null
[ "$AUTO_SYNC_DUE" = "0" ]

# Test restore_normal_priority sheds KUAL Kindlet nice=5 handicap
RENICE_CALLS=""
nice() { echo 5; }
renice() { RENICE_CALLS="${RENICE_CALLS}${RENICE_CALLS:+;}$*"; return 0; }
RENDER_SERVER_PID=4321
restore_normal_priority
[ "$RENICE_CALLS" = "-n -5 $$;0 -p 4321" ]
unset -f nice renice

# Test inline zero-tempfile FIFO reply mode (STATUS_PATH="-")
INLINE_REPLIES="$RUNTIME_DIR/inline_replies"
printf "OK PONG\nOK PARTIAL 170 612 260 178 DIGITS 1 START_CS 5058 END_CS 5059\nERROR boom\n" > "$INLINE_REPLIES"
exec 9<"$INLINE_REPLIES"
RENDER_SERVER_READY=1
RENDER_REPLY_READY=1
RENDER_SERVER_PID=1234
kill() { return 0; }
alloc_render_status_path
[ "$STATUS_PATH" = "-" ]
wait_renderer_reply "-"
[ "$SERVER_REPLY" = "OK PONG" ]
wait_renderer_reply "-"
[ "$SERVER_REPLY" = "OK PARTIAL 170 612 260 178 DIGITS 1 START_CS 5058 END_CS 5059" ]
if wait_renderer_reply "-"; then exit 1; fi
if wait_renderer_reply "-"; then exit 1; fi
exec 9<&-
unset -f kill
RENDER_REPLY_READY=0

# Test wait_renderer_reply always drains fd 9 token even when STATUS_PATH already exists
REPLY_TOKENS="$RUNTIME_DIR/reply_tokens"
STATUS_FAST="$RUNTIME_DIR/status_fast"
printf "1\n2\n" > "$REPLY_TOKENS"
printf "OK PONG\n" > "$STATUS_FAST"
exec 9<"$REPLY_TOKENS"
RENDER_SERVER_READY=1
RENDER_REPLY_READY=1
RENDER_SERVER_PID=1234
kill() { return 0; }
wait_renderer_reply "$STATUS_FAST"
read -r NEXT_TOKEN <&9
exec 9<&-
unset -f kill
[ "$NEXT_TOKEN" = "2" ]
[ "$SERVER_REPLY" = "OK PONG" ]

# Test sanitize_process_environment clears Duokan/KUAL polluted env vars and resets PATH
(
  LD_LIBRARY_PATH=".:/DuoKan/lib/:../lib/:"
  LD_PRELOAD="/usr/java/lib/libmicrowindowsawt.so"
  FONTCONFIG_PATH="/DuoKan/res/fontconfig"
  export LD_LIBRARY_PATH LD_PRELOAD FONTCONFIG_PATH
  sanitize_process_environment
  [ -z "${LD_LIBRARY_PATH:-}" ]
  [ -z "${LD_PRELOAD:-}" ]
  [ -z "${FONTCONFIG_PATH:-}" ]
  [ "$PATH" = "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" ]
)

# Test auto_sync_past_minute_deadline & wait_for_wifi do not false-abort at :59:59 before :00:00
(
  . "$ROOT/kfc/src/time_sync.sh"
  CURRENT_FRAME_EPOCH=1795291200
  SYNC_MODE=auto
  TIME_SYNC_TIMEOUT=2
  sleep() { :; }

  # 1. Pre-boundary start at 03:59:59 (epoch 1795291199, -1s before 04:00:00): must NOT abort
  date() { echo 1795291199; }
  if auto_sync_past_minute_deadline 38; then exit 1; fi
  LOGGED_SYNC=""
  time_sync_log() { LOGGED_SYNC="${LOGGED_SYNC}${1};"; }
  wait_for_wifi || true
  [ -z "$LOGGED_SYNC" ]

  # 2. Mid-minute at 04:00:25 (+25s < 38s): must NOT abort
  date() { echo 1795291225; }
  if auto_sync_past_minute_deadline 38; then exit 1; fi

  # 3. Genuine minute deadline at 04:00:38 (+38s >= 38s): MUST abort cleanly
  date() { echo 1795291238; }
  auto_sync_past_minute_deadline 38
  [ "$DEADLINE_OBSERVED_SEC" = "38" ]
  LOGGED_SYNC=""
  if wait_for_wifi; then exit 1; fi
  [ "$LOGGED_SYNC" = "Wi-Fi connection aborted: minute deadline reached (38s >= 38s);" ]

  # 4. Forward clock jump during Wi-Fi association (+125s >= 60s): must NOT abort pre-jump SNTP
  date() { echo 1795291325; }
  if auto_sync_past_minute_deadline 40; then exit 1; fi

  # 5. Fallback when CURRENT_FRAME_EPOCH is unset: :59 does NOT abort, :42 DOES abort
  CURRENT_FRAME_EPOCH=""
  date() { echo 1795291199; }
  if auto_sync_past_minute_deadline 38; then exit 1; fi
  date() { echo 1795291242; }
  auto_sync_past_minute_deadline 38
  [ "$DEADLINE_OBSERVED_SEC" = "42" ]

  # 6. Stalled wifid recovery nudge fires once at WAITED=12s when cmState=READY, then connects
  SYNC_MODE=auto
  CURRENT_FRAME_EPOCH=1795291200
  date() { echo 1795291205; }
  TIME_SYNC_TIMEOUT=26
  NUDGE_COUNT=0
  LOGGED_SYNC=""
  wifi_nudge_connection() { NUDGE_COUNT=$((NUDGE_COUNT + 1)); }
  wifi_get_cm_state() {
    if [ "$NUDGE_COUNT" -ge 1 ]; then
      echo CONNECTED
    else
      echo READY
    fi
  }
  wait_for_wifi
  [ "$NUDGE_COUNT" = "1" ]
  [ "$LAST_WIFI_STATE" = "CONNECTED" ]
  [ "$LOGGED_SYNC" = "Wi-Fi stalled at 12s (cmState=READY); nudging wifid;" ]

  # 7. Active PENDING association is NOT interrupted by wifid nudge, and timeout preserves cmState
  NUDGE_COUNT=0
  LOGGED_SYNC=""
  wifi_get_cm_state() { echo PENDING; }
  if wait_for_wifi; then exit 1; fi
  [ "$NUDGE_COUNT" = "0" ]
  [ "$LAST_WIFI_STATE" = "PENDING" ]
  [ -z "$LOGGED_SYNC" ]
)

rm -rf "$RUNTIME_DIR"

printf 'refresh timing tests passed\n'

