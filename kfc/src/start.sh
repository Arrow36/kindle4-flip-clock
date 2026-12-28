#!/bin/sh
BASE_DIR="/mnt/us/extensions/kfc"
SRC_DIR="$BASE_DIR/src"
SETTINGS_FILE="$BASE_DIR/settings.conf"
RUNTIME_DIR="/tmp/kfc"
LOG_DIR="$BASE_DIR/logs"
LOG_FILE="$LOG_DIR/kfc.log"
LAUNCHER_LOG="$LOG_DIR/launcher.log"
CURRENT_FRAME="$RUNTIME_DIR/current.png"
NEXT_FRAME="$RUNTIME_DIR/next.png"
NEXT_RENDER_WORK="$RUNTIME_DIR/next.rendering.png"
NEXT_RENDER_RESULT="$RUNTIME_DIR/next.rendering.meta"
NEXT_FRAME_META="$RUNTIME_DIR/next.meta"
EXIT_FILE="$RUNTIME_DIR/EXIT"
KEY_EVENT_FILE="$RUNTIME_DIR/KEY_EVENT"
PID_FILE="$RUNTIME_DIR/kfc.pid"
KEY_PID_FILE="$RUNTIME_DIR/keywatch.pid"
NEXT_RENDER_PID_FILE="$RUNTIME_DIR/next_render.pid"
SYNC_PID_FILE="$RUNTIME_DIR/time_sync.pid"
SYNC_RESULT_FILE="$RUNTIME_DIR/time_sync.result"
SYNC_RESULT_TMP="$RUNTIME_DIR/time_sync.result.tmp"
AUTO_SYNC_RESULT_FILE="$RUNTIME_DIR/auto_sync.result"
AUTO_SYNC_RESULT_TMP="$RUNTIME_DIR/auto_sync.result.tmp"
LOG_BUFFER_FILE="$RUNTIME_DIR/kfc.log.buf"
RENDER_REQUEST_FIFO="$RUNTIME_DIR/render.request"
RENDER_REPLY_FIFO="$RUNTIME_DIR/render.reply"
RENDER_SERVER_PID_FILE="$RUNTIME_DIR/render_server.pid"
PARTIAL_DISABLED_FILE="$RUNTIME_DIR/partial.disabled"
TRIM_PERSIST_FILE="$BASE_DIR/learned_ppm.trim"
RTC_PATH="/sys/devices/platform/mxc_rtc.0/wakeup_enable"
RTC_PMIC_EPOCH_PATH="/sys/devices/platform/mxc_rtc.0/rtc_pmic_epoch_time"
POWER_STATE_PATH="/sys/power/state"
ORIENTATION=landscape_right
HOUR_MODE=24
THEME=light
TIMEZONE=CST-8
TIME_SYNC_TIMEOUT=20
NTP_SERVERS="ntp1.aliyun.com ntp2.aliyun.com ntp.aliyun.com"
AUTO_TIME_SYNC_INTERVAL_HOURS=2
AUTO_TIME_CHECK_HOURLY=0
AUTO_DRIFT_CALIBRATION=1
RTC_DRIFT_COMPENSATION_PPM=5400
ADAPTIVE_PPM_TRIM=0
# Effective drift compensation bounds (negative = move the clock forward).
DRIFT_PPM_MIN=-8000
DRIFT_PPM_MAX=12000
IDLE_SUSPEND_SECONDS=15
RTC_WAKE_LEAD_SECONDS=2
PARTIAL_REFRESH_DURATION_MS=800
FULL_REFRESH_DURATION_MS=1800
BATTERY_REFRESH_SETTLE_SECONDS=0
LAST_AUTO_SYNC_EPOCH=0
LAST_AUTO_SYNC_ATTEMPT_EPOCH=0
LAST_SYNC_EPOCH=0
DRIFT_CONVERGED_STREAK=0
WIFI_FAIL_STREAK=0
ACCUMULATED_SLEPT_SECONDS=0
CALIBRATED_LATE_MILLI=""
RECENT_LATE_MILLI=""
INTERVAL_LATE_SUM=0
INTERVAL_LATE_COUNT=0
RTC_LATE_FF_ACTIVE=0
RTC_LATE_FF_PPM=0
RTC_LATE_FF_LOGGED_PPM=0
ACCUMULATED_FF_MS=0
ACCUMULATED_FF_REM=0
LAST_SAMPLED_VOLTAGE=""
SETTINGS_VERSION=""
CURRENT_SETTINGS_VERSION=14
SETTINGS_MIGRATED=0
DEBUG_LOG=0
LOG_MAX_BYTES=4194304
LAUNCHER_LOG_MAX_BYTES=131072
HELP_VISIBLE=0
BATTERY_LEVEL=0
CURRENT_FRAME_EPOCH=0
CURRENT_FRAME_BATTERY=0
NEXT_FRAME_EPOCH=0
NEXT_FRAME_READY=0
NEXT_FRAME_KIND=""
NEXT_FRAME_CHANGED_DIGITS=0
NEXT_FRAME_RENDER_EPOCH=0
NEXT_FRAME_BATTERY=0
NEXT_DISPLAY_CLOCK=0
CLOCK_SOURCE=system
KEY_PID=""
NEXT_RENDER_PID=""
SYNC_PID=""
RENDER_SERVER_PID=""
RENDER_SERVER_READY=0
RENDER_REPLY_READY=0
RENDER_REQUEST_SEQUENCE=0
KEY_ACTION=""
WAIT_REASON=""
ORIGINAL_WIFI_STATE=""
LAST_INTERACTION_CLOCK=0
RTC_FAILURE_LOGGED=0
RTC_WOKE_EARLY=0
RTC_RESUME_LATENESS_SECONDS=0
EARLY_WAKE_COUNT_IN_MINUTE=0
REFRESH_SCHEDULE_EPOCH=0
DRIFT_REMAINDER_MS=0
REFRESH_BOUNDARY_UPTIME_CS=""
REFRESH_PLANNED_START_UPTIME_CS=""
REFRESH_PROFILE_KIND=""
REFRESH_DURATION_MS=0
DISPLAY_SETTLE_DEADLINE_CS=""
LOG_BUFFER_ACTIVE=0
CLEANED=0
UI_STOPPED=0

is_uint() {
  case "$1" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac
}
flush_log_buffer() {
  if [ -n "${LOG_BUFFER_FILE:-}" ] && [ -s "$LOG_BUFFER_FILE" ]; then
    cat "$LOG_BUFFER_FILE" >> "$LOG_FILE" 2>/dev/null || true
    : > "$LOG_BUFFER_FILE" 2>/dev/null || true
  fi
}
log_message() {
  if [ "${LOG_BUFFER_ACTIVE:-0}" = "1" ] && [ -n "${LOG_BUFFER_FILE:-}" ]; then
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG_BUFFER_FILE"
    if [ -r "$RUNTIME_DIR/battery.volt" ]; then
      LOG_VOLT=""
      read -r LOG_VOLT < "$RUNTIME_DIR/battery.volt" 2>/dev/null || true
      if is_uint "$LOG_VOLT" && [ "$LOG_VOLT" -lt 3600 ]; then
        flush_log_buffer
      fi
    fi
  else
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG_FILE"
  fi
}
log_debug() {
  [ "$DEBUG_LOG" = "1" ] && log_message "debug: $1"
  return 0
}
file_size_bytes() {
  [ -f "$1" ] || { echo 0; return; }
  wc -c < "$1" 2>/dev/null | tr -d ' '
}
truncate_log_if_oversize() {
  ROTATE_PATH="$1"
  ROTATE_LIMIT="$2"
  ROTATE_SIZE=$(file_size_bytes "$ROTATE_PATH")
  is_uint "$ROTATE_SIZE" || return 1
  if [ "$ROTATE_SIZE" -gt "$ROTATE_LIMIT" ]; then
    : > "$ROTATE_PATH"
    return 0
  fi
  return 1
}
start_new_session_log() {
  truncate_log_if_oversize "$LOG_FILE" "$LOG_MAX_BYTES"
  if [ -s "$LOG_FILE" ]; then
    rm -f "$LOG_FILE.1"
    mv "$LOG_FILE" "$LOG_FILE.1"
  fi
  : > "$LOG_FILE"
}

. "$SRC_DIR/time_sync.sh"

load_settings() {
  [ -f "$SETTINGS_FILE" ] && . "$SETTINGS_FILE"
  is_uint "$SETTINGS_VERSION" || SETTINGS_VERSION=0
  if [ "$SETTINGS_VERSION" -lt "$CURRENT_SETTINGS_VERSION" ]; then
    # Version 3 shortened idle; version 4 adjusted lead;
    # Version 5 adds auto NTP sync, drift compensation, and power optimizations.
    [ "$SETTINGS_VERSION" -lt 3 ] && IDLE_SUSPEND_SECONDS=15
    if [ "$SETTINGS_VERSION" -lt 5 ]; then
      IDLE_SUSPEND_SECONDS=15
      RTC_WAKE_LEAD_SECONDS=3
      BATTERY_REFRESH_SETTLE_SECONDS=25
      AUTO_TIME_SYNC_INTERVAL_HOURS=0
      RTC_DRIFT_COMPENSATION_PPM=5400
    fi
    if [ "$SETTINGS_VERSION" -lt 6 ]; then
      AUTO_DRIFT_CALIBRATION=1
    fi
    if [ "$SETTINGS_VERSION" -lt 7 ]; then
      [ "$TIME_SYNC_TIMEOUT" = "45" ] && TIME_SYNC_TIMEOUT=20
      [ "$BATTERY_REFRESH_SETTLE_SECONDS" = "25" ] && BATTERY_REFRESH_SETTLE_SECONDS=0
      [ "$RTC_WAKE_LEAD_SECONDS" = "3" ] && RTC_WAKE_LEAD_SECONDS=2
      [ "$AUTO_TIME_SYNC_INTERVAL_HOURS" = "1" ] && AUTO_TIME_SYNC_INTERVAL_HOURS=4
    fi
    if [ "$SETTINGS_VERSION" -lt 8 ]; then
      [ "$RTC_WAKE_LEAD_SECONDS" = "1" ] && RTC_WAKE_LEAD_SECONDS=2
      [ "$AUTO_TIME_SYNC_INTERVAL_HOURS" = "4" ] && AUTO_TIME_SYNC_INTERVAL_HOURS=6
    fi
    if [ "$SETTINGS_VERSION" -lt 9 ]; then
      [ "$AUTO_TIME_SYNC_INTERVAL_HOURS" = "6" ] && AUTO_TIME_SYNC_INTERVAL_HOURS=2
    fi
    if [ "$SETTINGS_VERSION" -lt 10 ]; then
      [ "$TIME_SYNC_TIMEOUT" = "20" ] && TIME_SYNC_TIMEOUT=26
    fi
    if [ "$SETTINGS_VERSION" -lt 11 ]; then
      [ "$PARTIAL_REFRESH_DURATION_MS" = "800" ] && PARTIAL_REFRESH_DURATION_MS=600
    fi
    if [ "$SETTINGS_VERSION" -lt 12 ]; then
      [ "$TIME_SYNC_TIMEOUT" = "26" ] && TIME_SYNC_TIMEOUT=20
      [ "$PARTIAL_REFRESH_DURATION_MS" = "600" ] && PARTIAL_REFRESH_DURATION_MS=800
    fi
    if [ "$SETTINGS_VERSION" -lt 13 ]; then
      [ "$PARTIAL_REFRESH_DURATION_MS" = "800" ] && PARTIAL_REFRESH_DURATION_MS=600
      [ "$FULL_REFRESH_DURATION_MS" = "1400" ] && FULL_REFRESH_DURATION_MS=1800
    fi
    if [ "$SETTINGS_VERSION" -lt 14 ]; then
      [ "$PARTIAL_REFRESH_DURATION_MS" = "600" ] && PARTIAL_REFRESH_DURATION_MS=800
    fi
    SETTINGS_VERSION="$CURRENT_SETTINGS_VERSION"
    SETTINGS_MIGRATED=1
  fi
  case "$ORIENTATION" in portrait|portrait_down|landscape_right|landscape_left) ;; *) ORIENTATION=landscape_right ;; esac
  case "$HOUR_MODE" in 12|24) ;; *) HOUR_MODE=24 ;; esac
  case "$THEME" in light|dark) ;; *) THEME=light ;; esac
  is_uint "$TIME_SYNC_TIMEOUT" || TIME_SYNC_TIMEOUT=20
  is_uint "$AUTO_TIME_SYNC_INTERVAL_HOURS" || AUTO_TIME_SYNC_INTERVAL_HOURS=2
  is_uint "$RTC_DRIFT_COMPENSATION_PPM" || RTC_DRIFT_COMPENSATION_PPM=0
  is_uint "$IDLE_SUSPEND_SECONDS" || IDLE_SUSPEND_SECONDS=15
  is_uint "$RTC_WAKE_LEAD_SECONDS" || RTC_WAKE_LEAD_SECONDS=2
  is_uint "$PARTIAL_REFRESH_DURATION_MS" || PARTIAL_REFRESH_DURATION_MS=800
  is_uint "$FULL_REFRESH_DURATION_MS" || FULL_REFRESH_DURATION_MS=1800
  is_uint "$BATTERY_REFRESH_SETTLE_SECONDS" || BATTERY_REFRESH_SETTLE_SECONDS=0
  case "$DEBUG_LOG" in 0|1) ;; *) DEBUG_LOG=0 ;; esac
  case "$AUTO_TIME_CHECK_HOURLY" in 0|1) ;; *) AUTO_TIME_CHECK_HOURLY=0 ;; esac
  case "$AUTO_DRIFT_CALIBRATION" in 0|1) ;; *) AUTO_DRIFT_CALIBRATION=1 ;; esac
  is_uint "$LOG_MAX_BYTES" || LOG_MAX_BYTES=4194304
  [ "$TIME_SYNC_TIMEOUT" -lt 10 ] && TIME_SYNC_TIMEOUT=10
  [ "$TIME_SYNC_TIMEOUT" -gt 180 ] && TIME_SYNC_TIMEOUT=180
  [ "$AUTO_TIME_SYNC_INTERVAL_HOURS" -gt 72 ] && AUTO_TIME_SYNC_INTERVAL_HOURS=72
  [ "$IDLE_SUSPEND_SECONDS" -lt 5 ] && IDLE_SUSPEND_SECONDS=5
  [ "$IDLE_SUSPEND_SECONDS" -gt 3600 ] && IDLE_SUSPEND_SECONDS=3600
  [ "$RTC_WAKE_LEAD_SECONDS" -lt 1 ] && RTC_WAKE_LEAD_SECONDS=1
  [ "$RTC_WAKE_LEAD_SECONDS" -gt 10 ] && RTC_WAKE_LEAD_SECONDS=10
  [ "$PARTIAL_REFRESH_DURATION_MS" -lt 100 ] && PARTIAL_REFRESH_DURATION_MS=100
  [ "$PARTIAL_REFRESH_DURATION_MS" -gt 5000 ] && PARTIAL_REFRESH_DURATION_MS=5000
  [ "$FULL_REFRESH_DURATION_MS" -lt 100 ] && FULL_REFRESH_DURATION_MS=100
  [ "$FULL_REFRESH_DURATION_MS" -gt 5000 ] && FULL_REFRESH_DURATION_MS=5000
  [ "$BATTERY_REFRESH_SETTLE_SECONDS" -gt 50 ] && BATTERY_REFRESH_SETTLE_SECONDS=50
  [ "$LOG_MAX_BYTES" -lt 65536 ] && LOG_MAX_BYTES=65536
  [ "$LOG_MAX_BYTES" -gt 16777216 ] && LOG_MAX_BYTES=16777216
  [ -z "$TIMEZONE" ] && TIMEZONE=CST-8
  case "$NTP_SERVERS" in
    ''|*[!A-Za-z0-9._\ -]*) NTP_SERVERS="ntp1.aliyun.com ntp2.aliyun.com ntp.aliyun.com" ;;
  esac
  export TZ="$TIMEZONE"
  [ "$SETTINGS_MIGRATED" = "1" ] && save_settings
}
save_settings() {
  {
    echo "SETTINGS_VERSION=$CURRENT_SETTINGS_VERSION"
    echo "ORIENTATION=$ORIENTATION"
    echo "HOUR_MODE=$HOUR_MODE"
    echo "THEME=$THEME"
    echo "TIMEZONE=$TIMEZONE"
    echo "TIME_SYNC_TIMEOUT=$TIME_SYNC_TIMEOUT"
    echo "NTP_SERVERS=\"$NTP_SERVERS\""
    echo "AUTO_TIME_SYNC_INTERVAL_HOURS=$AUTO_TIME_SYNC_INTERVAL_HOURS"
    echo "AUTO_TIME_CHECK_HOURLY=$AUTO_TIME_CHECK_HOURLY"
    echo "AUTO_DRIFT_CALIBRATION=$AUTO_DRIFT_CALIBRATION"
    echo "RTC_DRIFT_COMPENSATION_PPM=$RTC_DRIFT_COMPENSATION_PPM"
    echo "IDLE_SUSPEND_SECONDS=$IDLE_SUSPEND_SECONDS"
    echo "RTC_WAKE_LEAD_SECONDS=$RTC_WAKE_LEAD_SECONDS"
    echo "PARTIAL_REFRESH_DURATION_MS=$PARTIAL_REFRESH_DURATION_MS"
    echo "FULL_REFRESH_DURATION_MS=$FULL_REFRESH_DURATION_MS"
    echo "BATTERY_REFRESH_SETTLE_SECONDS=$BATTERY_REFRESH_SETTLE_SECONDS"
    echo "DEBUG_LOG=$DEBUG_LOG"
    echo "LOG_MAX_BYTES=$LOG_MAX_BYTES"
  } > "$SETTINGS_FILE.tmp"
  mv "$SETTINGS_FILE.tmp" "$SETTINGS_FILE"
}
next_render_in_progress() {
  [ -n "$NEXT_RENDER_PID" ] && kill -0 "$NEXT_RENDER_PID" 2>/dev/null
}

cancel_next_frame_render() {
  if [ -n "$NEXT_RENDER_PID" ]; then
    if kill -0 "$NEXT_RENDER_PID" 2>/dev/null; then
      kill "$NEXT_RENDER_PID" 2>/dev/null
    fi
    wait "$NEXT_RENDER_PID" 2>/dev/null || true
  fi
  NEXT_RENDER_PID=""
  NEXT_FRAME_READY=0
  NEXT_FRAME_KIND=""
  NEXT_FRAME_CHANGED_DIGITS=0
  rm -f "$NEXT_RENDER_PID_FILE" "$NEXT_RENDER_WORK" "$NEXT_RENDER_RESULT" \
    "$NEXT_FRAME" "$NEXT_FRAME_META"
}

stop_render_server() {
  # Close the request and reply pipes before stopping the server. File
  # descriptors 8 and 9 are reserved for the persistent renderer.
  exec 8>&- 2>/dev/null
  exec 9<&- 2>/dev/null
  if [ -n "$RENDER_SERVER_PID" ]; then
    if kill -0 "$RENDER_SERVER_PID" 2>/dev/null; then
      kill "$RENDER_SERVER_PID" 2>/dev/null
    fi
    wait "$RENDER_SERVER_PID" 2>/dev/null || true
  fi
  RENDER_SERVER_PID=""
  RENDER_SERVER_READY=0
  RENDER_REPLY_READY=0
  rm -f "$RENDER_SERVER_PID_FILE" "$RENDER_REQUEST_FIFO" "$RENDER_REPLY_FIFO"
}

create_fifo_file() {
  TARGET_FIFO="$1"
  FIFO_CREATE_METHOD=""
  rm -f "$TARGET_FIFO"

  if command -v mkfifo >/dev/null 2>&1 && \
     mkfifo "$TARGET_FIFO" 2>> "$LOG_FILE"; then
    FIFO_CREATE_METHOD=mkfifo
  else
    rm -f "$TARGET_FIFO"
    if command -v busybox >/dev/null 2>&1 && \
       busybox mkfifo "$TARGET_FIFO" 2>> "$LOG_FILE"; then
      FIFO_CREATE_METHOD=busybox-mkfifo
    else
      rm -f "$TARGET_FIFO"
      if [ -x /bin/busybox ] && \
         /bin/busybox mkfifo "$TARGET_FIFO" 2>> "$LOG_FILE"; then
        FIFO_CREATE_METHOD=/bin/busybox-mkfifo
      else
        rm -f "$TARGET_FIFO"
        if command -v mknod >/dev/null 2>&1 && \
           mknod "$TARGET_FIFO" p 2>> "$LOG_FILE"; then
          FIFO_CREATE_METHOD=mknod
        else
          rm -f "$TARGET_FIFO"
          if command -v busybox >/dev/null 2>&1 && \
             busybox mknod "$TARGET_FIFO" p 2>> "$LOG_FILE"; then
            FIFO_CREATE_METHOD=busybox-mknod
          elif [ -x /bin/busybox ] && \
               /bin/busybox mknod "$TARGET_FIFO" p 2>> "$LOG_FILE"; then
            FIFO_CREATE_METHOD=/bin/busybox-mknod
          fi
        fi
      fi
    fi
  fi

  if [ -z "$FIFO_CREATE_METHOD" ] || [ ! -p "$TARGET_FIFO" ]; then
    rm -f "$TARGET_FIFO"
    return 1
  fi
  return 0
}

create_render_request_fifo() {
  if ! create_fifo_file "$RENDER_REQUEST_FIFO"; then
    return 1
  fi
  create_fifo_file "$RENDER_REPLY_FIFO" || rm -f "$RENDER_REPLY_FIFO"
  log_message "persistent renderer pipe ready: method=$FIFO_CREATE_METHOD"
  return 0
}

alloc_render_status_path() {
  if [ "$RENDER_REPLY_READY" = "1" ]; then
    STATUS_PATH="-"
  else
    RENDER_REQUEST_SEQUENCE=$((RENDER_REQUEST_SEQUENCE + 1))
    STATUS_PATH="$RUNTIME_DIR/render-status-$$-$RENDER_REQUEST_SEQUENCE"
    rm -f "$STATUS_PATH" "$STATUS_PATH.tmp"
  fi
}

ping_render_server() {
  alloc_render_status_path
  PING_STATUS_PATH="$STATUS_PATH"
  if ! (printf 'PING\t%s\n' "$PING_STATUS_PATH" >&8) 2>/dev/null; then
    return 1
  fi
  if wait_renderer_reply "$PING_STATUS_PATH"; then
    if [ "$SERVER_REPLY" = "OK PONG" ]; then
      return 0
    fi
    log_message "persistent renderer handshake unexpected: ${SERVER_REPLY:-empty}"
  fi
  return 1
}

start_render_server() {
  RENDER_SERVER_READY=0
  RENDER_REPLY_READY=0
  rm -f "$RENDER_SERVER_PID_FILE" "$RENDER_REQUEST_FIFO" "$RENDER_REPLY_FIFO"
  if ! create_render_request_fifo; then
    log_message "persistent renderer unavailable: all FIFO creation methods failed"
    return 1
  fi

  if [ -p "$RENDER_REPLY_FIFO" ]; then
    (
      cd /mnt/us/koreader || exit 1
      exec ./luajit "$SRC_DIR/render_server.lua" "$RENDER_REPLY_FIFO"
    ) < "$RENDER_REQUEST_FIFO" 3> "$RENDER_REPLY_FIFO" >> "$LOG_FILE" 2>&1 &
  else
    (
      cd /mnt/us/koreader || exit 1
      exec ./luajit "$SRC_DIR/render_server.lua" < "$RENDER_REQUEST_FIFO"
    ) >> "$LOG_FILE" 2>&1 &
  fi
  RENDER_SERVER_PID=$!
  echo "$RENDER_SERVER_PID" > "$RENDER_SERVER_PID_FILE"

  # Opening the writer unblocks the server's FIFO reader and keeps stdin open
  # between requests, allowing LuaJIT and its native libraries to stay loaded.
  if ! exec 8>"$RENDER_REQUEST_FIFO"; then
    log_message "persistent renderer unavailable: could not open request pipe"
    stop_render_server
    return 1
  fi
  if [ -p "$RENDER_REPLY_FIFO" ]; then
    if exec 9<"$RENDER_REPLY_FIFO"; then
      RENDER_REPLY_READY=1
    fi
  fi
  if ! kill -0 "$RENDER_SERVER_PID" 2>/dev/null; then
    log_message "persistent renderer exited during startup"
    stop_render_server
    return 1
  fi
  RENDER_SERVER_READY=1
  if ! ping_render_server; then
    log_message "persistent renderer unavailable: startup handshake failed"
    stop_render_server
    return 1
  fi
  log_message "persistent renderer started: pid=$RENDER_SERVER_PID handshake=pong"
  return 0
}

cleanup() {
  [ "$CLEANED" = "1" ] && return
  CLEANED=1
  LOG_BUFFER_ACTIVE=0
  flush_log_buffer
  [ -n "$KEY_PID" ] && kill "$KEY_PID" 2>/dev/null
  cancel_next_frame_render
  stop_render_server
  if [ -n "$SYNC_PID" ]; then
    if kill -0 "$SYNC_PID" 2>/dev/null; then
      kill "$SYNC_PID" 2>/dev/null
    fi
    wait "$SYNC_PID" 2>/dev/null || true
  fi
  SYNC_PID=""

  # Disarm any pending RTC alarm before handing the device back to the
  # framework, so a leftover alarm cannot fire during framework startup.
  [ -w "$RTC_PATH" ] && echo -n 0 > "$RTC_PATH" 2>/dev/null

  # A killed synchronization worker may not have reached its own Wi-Fi
  # cleanup trap yet. Force Wi-Fi off before restoring the launch-time state.
  wifi_set_enabled 0
  case "$ORIGINAL_WIFI_STATE" in
    0|1) wifi_set_enabled "$ORIGINAL_WIFI_STATE" ;;
  esac
  if [ "$UI_STOPPED" = "1" ]; then
    /usr/bin/lipc-set-prop -- com.lab126.powerd preventScreenSaver 0 >/dev/null 2>&1
    /etc/init.d/framework start >/dev/null 2>&1
  fi

  rm -f "$EXIT_FILE" "$KEY_EVENT_FILE" "$KEY_EVENT_FILE.tmp" \
    "$PID_FILE" "$KEY_PID_FILE" "$NEXT_RENDER_PID_FILE" "$SYNC_PID_FILE" \
    "$SYNC_RESULT_FILE" "$SYNC_RESULT_TMP" "$RENDER_SERVER_PID_FILE" \
    "$AUTO_SYNC_RESULT_FILE" "$AUTO_SYNC_RESULT_TMP" "$LOG_BUFFER_FILE" \
    "$RENDER_REQUEST_FIFO" "$RENDER_REPLY_FIFO" "$CURRENT_FRAME" "$NEXT_FRAME" \
    "$NEXT_RENDER_WORK" "$NEXT_RENDER_RESULT" "$NEXT_FRAME_META" \
    "$PARTIAL_DISABLED_FILE"
}
sanitize_process_environment() {
  # Shed polluted LD_LIBRARY_PATH (e.g. Duokan's ".:/DuoKan/lib/:../lib/:"),
  # KUAL Java's LD_PRELOAD (/usr/java/lib/libmicrowindowsawt.so), and
  # FONTCONFIG_PATH (/DuoKan/res/fontconfig), and move CWD off the FUSE
  # /mnt/us mount so child exec calls never traverse FUSE on library lookup.
  unset LD_LIBRARY_PATH LD_PRELOAD FONTCONFIG_PATH 2>/dev/null || true
  PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
  export PATH
  cd /tmp 2>/dev/null || true
}
restore_normal_priority() {
  CURRENT_NICE=$(nice 2>/dev/null) || CURRENT_NICE=""
  if is_uint "$CURRENT_NICE" && [ "$CURRENT_NICE" -gt 0 ]; then
    renice -n "-$CURRENT_NICE" $$ >/dev/null 2>&1 || \
      renice 0 -p $$ >/dev/null 2>&1 || \
      renice 0 $$ >/dev/null 2>&1 || true
  fi
  if [ -n "${RENDER_SERVER_PID:-}" ]; then
    renice 0 -p "$RENDER_SERVER_PID" >/dev/null 2>&1 || \
      renice 0 "$RENDER_SERVER_PID" >/dev/null 2>&1 || true
  fi
}

sanitize_runtime_environment() {
  restore_normal_priority
  if [ -x /etc/init.d/browserd ]; then
    /etc/init.d/browserd stop >/dev/null 2>&1 || true
  fi
  /usr/bin/lipc-set-prop com.lab126.pmond stop browserd >/dev/null 2>&1 || true
  # Terminate residual Duokan background daemons and stray native framework or
  # indexer processes that can survive a Duokan "Switch to Kindle" hot-switch
  # and cause 100% CPU contention or /mnt/us FAT32 I/O stalls.
  killall -9 KindleApp ebook lcrun UsbSignal.bin BatterySignal.bin \
             Charging.bin notCharging.bin PowerState.bin suspending.bin \
             mplayer miniftp cvm mesquite browserd webreader phd tmd \
             DK_run DK_switch S96DK_run S95DK_switch S96boot_finished \
             boot_finished S96rundk usbsingle.sh S95dkupdate S79showmenu \
             usb_switch rundk.sh WaiteAKey lipc-wait-event \
             >/dev/null 2>&1 || true

  # Scan process list via a single ps + awk pass to catch wrapper shells
  # (e.g. "/bin/sh /etc/rc5.d/S96DK_run" or "/DuoKan/...") whose comm is "sh"
  # and therefore invisible to killall, avoiding ~150 slow /proc tr forks.
  STRAY_PROCS=$(
    (ps -ef 2>/dev/null || ps -A 2>/dev/null || ps 2>/dev/null) | awk -v self="$$" -v rpid="${RENDER_SERVER_PID:-0}" -v kpid="${KEY_PID:-0}" '
      NR == 1 {
        if ($2 == "PID") { pid_col = 2; next }
        if ($1 == "PID") { pid_col = 1; next }
        pid_col = 1
      }
      {
        pid = (pid_col == 2 ? $2 : $1)
        if (pid !~ /^[0-9]+$/) next
        if (pid == self || pid == rpid || pid == kpid) next
        if (index($0, "DK_run|DK_switch") > 0 || $0 ~ /awk[ \t]+-v[ \t]+self=/) next
        if ($0 ~ /(DK_run|DK_switch|S96DK_run|S95DK_switch|S96rundk|usbsingle\.sh|S95dkupdate|S79showmenu|usb_switch|rundk\.sh|\/DuoKan\/|\/test\/DKLite|DK_System|S96boot_finished|boot_finished|\/usr\/java\/|browserd|cvm)/) {
          print pid "|" $0
        }
      }
    ' 2>/dev/null
  ) || STRAY_PROCS=""
  if [ -n "$STRAY_PROCS" ]; then
    printf '%s\n' "$STRAY_PROCS" | while IFS='|' read -r PROC_PID CMD_TEXT; do
      is_uint "$PROC_PID" || continue
      kill -9 "$PROC_PID" >/dev/null 2>&1 || true
      log_message "sanitized stray process: pid=$PROC_PID cmd=$CMD_TEXT"
    done
  fi

  CPU_FREQ_DIR="/sys/devices/system/cpu/cpu0/cpufreq"
  if [ -w "$CPU_FREQ_DIR/scaling_governor" ]; then
    echo ondemand > "$CPU_FREQ_DIR/scaling_governor" 2>/dev/null || true
  fi
  if [ -w "$CPU_FREQ_DIR/ondemand/ignore_nice_load" ]; then
    echo 0 > "$CPU_FREQ_DIR/ondemand/ignore_nice_load" 2>/dev/null || true
  fi
  if [ -r "$CPU_FREQ_DIR/cpuinfo_max_freq" ] && [ -w "$CPU_FREQ_DIR/scaling_max_freq" ]; then
    MAX_CPU_FREQ=""
    read -r MAX_CPU_FREQ < "$CPU_FREQ_DIR/cpuinfo_max_freq" 2>/dev/null || true
    if is_uint "$MAX_CPU_FREQ" && [ "$MAX_CPU_FREQ" -gt 0 ]; then
      echo "$MAX_CPU_FREQ" > "$CPU_FREQ_DIR/scaling_max_freq" 2>/dev/null || true
    fi
  fi
  CUR_GOV=""
  CUR_FREQ=""
  CUR_LOAD=""
  [ -r "$CPU_FREQ_DIR/scaling_governor" ] && read -r CUR_GOV < "$CPU_FREQ_DIR/scaling_governor" 2>/dev/null || true
  [ -r "$CPU_FREQ_DIR/scaling_cur_freq" ] && read -r CUR_FREQ < "$CPU_FREQ_DIR/scaling_cur_freq" 2>/dev/null || true
  [ -r /proc/loadavg ] && read -r CUR_LOAD < /proc/loadavg 2>/dev/null || true
  CUR_NICE=$(nice 2>/dev/null) || CUR_NICE="unknown"
  log_message "runtime environment sanitized: nice=${CUR_NICE} gov=${CUR_GOV:-unknown} freq=${CUR_FREQ:-unknown} load=${CUR_LOAD:-unknown}"
  if [ "$DEBUG_LOG" = "1" ] && [ -n "${LOG_FILE:-}" ]; then
    {
      echo "=== startup ps snapshot ==="
      (ps -ef 2>/dev/null || ps -A 2>/dev/null || ps 2>/dev/null) || true
      echo "=== startup proc/stat active+top snapshot ==="
      cat /proc/[0-9]*/stat 2>/dev/null | awk '
        {
          line = $0
          pid = $1
          comm = line
          sub(/^[0-9]+[ \t]+\(/, "", comm)
          sub(/\)[ \t].*$/, "", comm)
          rest = line
          sub(/^.*\)[ \t]+/, "", rest)
          n = split(rest, f, /[ \t]+/)
          if (n >= 18) {
            st = f[1]; ut = f[12] + 0; kt = f[13] + 0; ni = f[17]; th = f[18]
            tot = ut + kt
            if (st == "R" || st == "D") {
              printf "ACTIVE ticks=%010d pid=%s state=%s nice=%s thr=%s comm=%s\n", tot, pid, st, ni, th, comm
            }
            printf "TOP    ticks=%010d pid=%s state=%s nice=%s thr=%s comm=%s\n", tot, pid, st, ni, th, comm
          }
        }
      ' 2>/dev/null | sort -r | awk '/^ACTIVE / { print; next } /^TOP / { if (++c <= 15) print }' 2>/dev/null || true
      echo "=== startup mount snapshot ==="
      mount 2>/dev/null || true
      echo "=== startup meminfo snapshot ==="
      head -n 10 /proc/meminfo 2>/dev/null || true
      echo "=== startup cpufreq stats ==="
      cat /sys/devices/system/cpu/cpu0/cpufreq/stats/time_in_state 2>/dev/null || true
      echo "=== startup lsmod snapshot ==="
      lsmod 2>/dev/null || true
      echo "=== startup original env ==="
      echo "ORIG_PWD=${STARTUP_ORIG_PWD:-unknown}"
      [ -n "${STARTUP_ORIG_ENV:-}" ] && printf '%s\n' "$STARTUP_ORIG_ENV" || true
      echo "=== startup fb0 holders ==="
      ls -l /proc/[0-9]*/fd 2>/dev/null | awk '/^\/proc\/[0-9]+\/fd:/ { d=$0; next } /fb0|eink/ { print d, $0 }' 2>/dev/null || true
      echo "=== startup kernel power/bus/eink state ==="
      for KFILE in /sys/devices/platform/*busfreq*/enable \
                   /sys/devices/platform/*dvfs*/enable \
                   /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor \
                   /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq \
                   /sys/devices/system/cpu/cpu0/cpufreq/scaling_min_freq \
                   /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq \
                   /proc/eink_fb/power_level \
                   /proc/eink_fb/update_display \
                   /proc/sys/vm/overcommit_memory; do
        if [ -r "$KFILE" ]; then
          KVAL=""
          read -r KVAL < "$KFILE" 2>/dev/null || true
          echo "$KFILE=$KVAL"
        fi
      done
      echo "=== startup dmesg tail ==="
      dmesg 2>/dev/null | tail -n 25 || true
    } >> "$LOG_FILE" 2>/dev/null || true
  fi
  sync >/dev/null 2>&1 || true
}
calc_battery_from_voltage() {
  V="$1"
  is_uint "$V" || return 1
  [ "$V" -ge 2500 ] && [ "$V" -le 4500 ] || return 1
  if [ "$V" -ge 4120 ]; then
    echo 100
  elif [ "$V" -ge 4050 ]; then
    echo $(( 85 + (V - 4050) * 15 / 70 ))
  elif [ "$V" -ge 3950 ]; then
    echo $(( 70 + (V - 3950) * 15 / 100 ))
  elif [ "$V" -ge 3850 ]; then
    echo $(( 55 + (V - 3850) * 15 / 100 ))
  elif [ "$V" -ge 3770 ]; then
    echo $(( 40 + (V - 3770) * 15 / 80 ))
  elif [ "$V" -ge 3700 ]; then
    echo $(( 25 + (V - 3700) * 15 / 70 ))
  elif [ "$V" -ge 3620 ]; then
    echo $(( 15 + (V - 3620) * 10 / 80 ))
  elif [ "$V" -ge 3520 ]; then
    echo $(( 5 + (V - 3520) * 10 / 100 ))
  elif [ "$V" -ge 3420 ]; then
    echo $(( 1 + (V - 3420) * 4 / 100 ))
  else
    echo 0
  fi
}

compute_effective_ppm() {
  # $1 (battery voltage) is accepted for call compatibility but no longer used:
  # the 137-hour 2.5.3 run showed the suspend/resume drift switching between
  # regimes (about -13 to +22 s/h) independently of voltage, so the voltage
  # curve introduced in 2.5.2 is replaced by the closed-loop estimate plus
  # optional real-time rtc_late feedforward ($4).
  BASE_PPM="$2"
  TRIM="${3:-0}"
  FF_PPM="${4:-0}"
  is_uint "$BASE_PPM" || BASE_PPM=0
  if [ "$BASE_PPM" -le 0 ]; then
    EFF_PPM=0
    return 0
  fi
  is_uint "${TRIM#-}" || TRIM=0
  is_uint "${FF_PPM#-}" || FF_PPM=0

  # Positive values set the clock back after suspend; negative values move it
  # forward (the slow regime).
  EFF_PPM=$(( BASE_PPM + TRIM + FF_PPM ))
  [ "$EFF_PPM" -lt "$DRIFT_PPM_MIN" ] && EFF_PPM="$DRIFT_PPM_MIN"
  [ "$EFF_PPM" -gt "$DRIFT_PPM_MAX" ] && EFF_PPM="$DRIFT_PPM_MAX"
  return 0
}

calc_effective_ppm() {
  compute_effective_ppm "$@"
  echo "$EFF_PPM"
}

reset_rtc_late_tracking() {
  INTERVAL_LATE_SUM=0
  INTERVAL_LATE_COUNT=0
  RTC_LATE_FF_ACTIVE=0
  RTC_LATE_FF_PPM=0
  RTC_LATE_FF_LOGGED_PPM=0
  ACCUMULATED_FF_MS=0
  ACCUMULATED_FF_REM=0
  if is_uint "$CALIBRATED_LATE_MILLI"; then
    RECENT_LATE_MILLI="$CALIBRATED_LATE_MILLI"
  else
    RECENT_LATE_MILLI=""
  fi
}

record_rtc_resume_lateness() {
  SAMPLE_LATE="$1"
  [ "$AUTO_DRIFT_CALIBRATION" = "1" ] || return 0
  is_uint "$SAMPLE_LATE" || return 0
  [ "$SAMPLE_LATE" -le 3 ] || return 0

  SAMPLE_LATE_MILLI=$((SAMPLE_LATE * 1000))
  is_uint "$INTERVAL_LATE_SUM" || INTERVAL_LATE_SUM=0
  is_uint "$INTERVAL_LATE_COUNT" || INTERVAL_LATE_COUNT=0
  INTERVAL_LATE_SUM=$((INTERVAL_LATE_SUM + SAMPLE_LATE_MILLI))
  INTERVAL_LATE_COUNT=$((INTERVAL_LATE_COUNT + 1))

  if ! is_uint "$RECENT_LATE_MILLI"; then
    RECENT_LATE_MILLI="$SAMPLE_LATE_MILLI"
  else
    RECENT_LATE_MILLI=$(((RECENT_LATE_MILLI * 23 + SAMPLE_LATE_MILLI + 12) / 24))
  fi

  RTC_LATE_FF_PPM=0
  if is_uint "$CALIBRATED_LATE_MILLI" && [ "$INTERVAL_LATE_COUNT" -ge 10 ]; then
    DELTA_LATE_MILLI=$((RECENT_LATE_MILLI - CALIBRATED_LATE_MILLI))
    ABS_DELTA_LATE_MILLI="${DELTA_LATE_MILLI#-}"
    if [ "$RTC_LATE_FF_ACTIVE" = "1" ]; then
      [ "$ABS_DELTA_LATE_MILLI" -lt 150 ] && RTC_LATE_FF_ACTIVE=0
    elif [ "$ABS_DELTA_LATE_MILLI" -ge 250 ]; then
      RTC_LATE_FF_ACTIVE=1
    fi
    if [ "$RTC_LATE_FF_ACTIVE" = "1" ]; then
      RTC_LATE_FF_PPM=$(((DELTA_LATE_MILLI * 8500) / 1000))
      [ "$RTC_LATE_FF_PPM" -gt 6000 ] && RTC_LATE_FF_PPM=6000
      [ "$RTC_LATE_FF_PPM" -lt -6000 ] && RTC_LATE_FF_PPM=-6000
      if [ "$ABS_DELTA_LATE_MILLI" -ge 450 ] && is_uint "$DRIFT_CONVERGED_STREAK" && \
         [ "$DRIFT_CONVERGED_STREAK" -gt 0 ]; then
        log_message "rtc_late regime shift detected: base=${CALIBRATED_LATE_MILLI}ms recent=${RECENT_LATE_MILLI}ms ff=${RTC_LATE_FF_PPM}ppm; streak reset for 1h re-verification"
        DRIFT_CONVERGED_STREAK=0
      fi
    fi
  fi

  is_uint "${RTC_LATE_FF_LOGGED_PPM#-}" || RTC_LATE_FF_LOGGED_PPM=0
  FF_LOG_DELTA=$((RTC_LATE_FF_PPM - RTC_LATE_FF_LOGGED_PPM))
  if [ "${FF_LOG_DELTA#-}" -ge 1000 ] || \
     { [ "$RTC_LATE_FF_PPM" -ne 0 ] && [ "$RTC_LATE_FF_LOGGED_PPM" -eq 0 ]; } || \
     { [ "$RTC_LATE_FF_PPM" -eq 0 ] && [ "$RTC_LATE_FF_LOGGED_PPM" -ne 0 ]; }; then
    log_message "rtc_late feedforward: base=${CALIBRATED_LATE_MILLI:-none}ms recent=${RECENT_LATE_MILLI}ms samples=${INTERVAL_LATE_COUNT} ff=${RTC_LATE_FF_PPM}ppm"
    RTC_LATE_FF_LOGGED_PPM="$RTC_LATE_FF_PPM"
  fi
  return 0
}

update_adaptive_drift_trim() {
  [ "$AUTO_DRIFT_CALIBRATION" = "1" ] || return 0
  SYNC_STAT_FILE="$RUNTIME_DIR/last_sntp_sync"
  [ -f "$SYNC_STAT_FILE" ] || return 0

  OFFSET_MS=""
  ELAPSED_SEC=""
  DRIFT_PPM=""
  while IFS='=' read -r key val; do
    case "$key" in
      OFFSET_MS) OFFSET_MS="$val" ;;
      ELAPSED_SEC) ELAPSED_SEC="$val" ;;
      DRIFT_PPM) DRIFT_PPM="$val" ;;
    esac
  done < "$SYNC_STAT_FILE"
  rm -f "$SYNC_STAT_FILE"

  if ! is_uint "$ACCUMULATED_SLEPT_SECONDS" || [ "$ACCUMULATED_SLEPT_SECONDS" -le 0 ]; then
    if [ -r "$RUNTIME_DIR/accumulated_slept" ]; then
      read -r ACCUMULATED_SLEPT_SECONDS < "$RUNTIME_DIR/accumulated_slept" 2>/dev/null || true
    fi
  fi
  is_uint "$ACCUMULATED_SLEPT_SECONDS" || ACCUMULATED_SLEPT_SECONDS=0
  EFFECTIVE_SLEPT_SEC="$ACCUMULATED_SLEPT_SECONDS"
  ACCUMULATED_SLEPT_SECONDS=0
  rm -f "$RUNTIME_DIR/accumulated_slept"

  PREV_FF_MS="$ACCUMULATED_FF_MS"
  PREV_LATE_SUM="$INTERVAL_LATE_SUM"
  PREV_LATE_COUNT="$INTERVAL_LATE_COUNT"
  INTERVAL_LATE_MILLI=""
  if is_uint "$PREV_LATE_COUNT" && [ "$PREV_LATE_COUNT" -ge 15 ] && is_uint "$PREV_LATE_SUM"; then
    INTERVAL_LATE_MILLI=$((PREV_LATE_SUM / PREV_LATE_COUNT))
  fi

  if ! is_uint "${OFFSET_MS#-}"; then
    reset_rtc_late_tracking
    return 0
  fi
  ABS_RAW_OFFSET_MS="${OFFSET_MS#-}"
  is_uint "$DRIFT_CONVERGED_STREAK" || DRIFT_CONVERGED_STREAK=0
  # Dynamic error fuse: if actual offset exceeds 15s tolerance, immediately reset
  # convergence streak and trigger 1h sync collapse, BEFORE evaluating whether this
  # sample is accepted for mathematical trim learning.
  if [ "$ABS_RAW_OFFSET_MS" -gt 15000 ]; then
    if [ "$DRIFT_CONVERGED_STREAK" -gt 0 ]; then
      log_message "adaptive drift: offset exceeds 15s tolerance (${OFFSET_MS}ms); streak reset, collapsing sync interval to 1h"
    fi
    DRIFT_CONVERGED_STREAK=0
  fi

  if ! is_uint "$ELAPSED_SEC" || [ "$ELAPSED_SEC" -lt 600 ] || [ "$ELAPSED_SEC" -gt 86400 ]; then
    reset_rtc_late_tracking
    return 0
  fi

  # Do not drop offsets > 120s; line 550 bounds DRIFT_PPM to +/-20000 PPM.
  # Dropping large offsets created a permanent calibration deadlock over multi-hour intervals.
  if [ "${OFFSET_MS#-}" -gt 1800000 ]; then
    reset_rtc_late_tracking
    return 0
  fi

  # When actual RTC suspend duration is tracked, compute residual drift rate
  # against actual sleep seconds rather than total wall-clock elapsed time,
  # and fold in any unapplied sub-second drift remainder (DRIFT_REMAINDER_MS)
  # so integer-second setback quantization does not add +/-1000ms noise.
  EFFECTIVE_OFFSET_MS="$OFFSET_MS"
  if [ "$EFFECTIVE_SLEPT_SEC" -ge 300 ] && [ "$EFFECTIVE_SLEPT_SEC" -le 86400 ]; then
    is_uint "${DRIFT_REMAINDER_MS#-}" || DRIFT_REMAINDER_MS=0
    EFFECTIVE_OFFSET_MS=$(( OFFSET_MS + DRIFT_REMAINDER_MS ))
    DRIFT_REMAINDER_MS=0
    DRIFT_PPM=$(( (-EFFECTIVE_OFFSET_MS * 1000) / EFFECTIVE_SLEPT_SEC ))
  fi

  # DRIFT_PPM is the residual rate observed while the previous effective PPM
  # (including any rtc_late feedforward) was active: positive means the clock still ran fast.
  if ! is_uint "${DRIFT_PPM#-}" || [ "${DRIFT_PPM#-}" -gt 20000 ]; then
    reset_rtc_late_tracking
    return 0
  fi
  if [ "${OFFSET_MS#-}" -gt 120000 ]; then
    log_message "adaptive drift calibration: large offset (${OFFSET_MS}ms); adapting trim with residual rate ${DRIFT_PPM}ppm"
  fi

  AVG_FF_PPM=0
  if [ "$EFFECTIVE_SLEPT_SEC" -ge 300 ] && [ "$EFFECTIVE_SLEPT_SEC" -le 86400 ] && \
     is_uint "${PREV_FF_MS#-}" && [ "${PREV_FF_MS#-}" -le 1000000 ]; then
    AVG_FF_PPM=$(((PREV_FF_MS * 1000) / EFFECTIVE_SLEPT_SEC))
    [ "$AVG_FF_PPM" -gt 6000 ] && AVG_FF_PPM=6000
    [ "$AVG_FF_PPM" -lt -6000 ] && AVG_FF_PPM=-6000
  fi

  # Dynamic damping factor:
  # - Bimodal crystal mode jump (|DRIFT_PPM| >= 8000 over >= 1800s of actual sleep):
  #   100% undamped step (clamped to +/-16000 PPM) to lock onto the new resonance
  #   mode in a single cycle (e.g. -5249 -> +7405 PPM mode jump).
  # - Cold start or severe regime shifts (|DRIFT_PPM| >= 3000): aggressive 80% step
  #   (clamped to +/-10000 PPM) to converge rapidly in 1-2 hours.
  # - Transition zone (1500 <= |DRIFT_PPM| < 3000): 60% step.
  # - Steady state (|DRIFT_PPM| < 1500): 33% damping (1/3) to prevent single-hour noise overshoot.
  ABS_DRIFT_PPM="${DRIFT_PPM#-}"
  MAX_ADAPT_STEP=10000
  if [ "$ABS_DRIFT_PPM" -ge 8000 ] && [ "$EFFECTIVE_SLEPT_SEC" -ge 1800 ]; then
    ADAPT_STEP="$DRIFT_PPM"
    MAX_ADAPT_STEP=16000
  elif [ "$ABS_DRIFT_PPM" -ge 3000 ]; then
    ADAPT_STEP=$(( DRIFT_PPM * 4 / 5 ))
  elif [ "$ABS_DRIFT_PPM" -ge 1500 ]; then
    ADAPT_STEP=$(( DRIFT_PPM * 3 / 5 ))
  else
    ADAPT_STEP=$(( DRIFT_PPM / 3 ))
  fi
  [ "$ADAPT_STEP" -gt "$MAX_ADAPT_STEP" ] && ADAPT_STEP="$MAX_ADAPT_STEP"
  [ "$ADAPT_STEP" -lt "-$MAX_ADAPT_STEP" ] && ADAPT_STEP="-$MAX_ADAPT_STEP"

  TOTAL_TRIM_DELTA=$(( AVG_FF_PPM + ADAPT_STEP ))
  LOW_VOLT_CLAMPED=0
  CURRENT_VOLT=""
  [ -r "$RUNTIME_DIR/battery.volt" ] && read -r CURRENT_VOLT < "$RUNTIME_DIR/battery.volt" 2>/dev/null || true
  is_uint "$CURRENT_VOLT" || CURRENT_VOLT=$(get_battery_voltage)
  if is_uint "$CURRENT_VOLT" && [ "$CURRENT_VOLT" -lt 3600 ]; then
    # Low-voltage regime damping: limit single-step trim adjustment to +/- 500 PPM
    # to prevent low-voltage crystal frequency drop from poisoning converged trim
    if [ "$TOTAL_TRIM_DELTA" -gt 500 ]; then
      TOTAL_TRIM_DELTA=500
      LOW_VOLT_CLAMPED=1
    elif [ "$TOTAL_TRIM_DELTA" -lt -500 ]; then
      TOTAL_TRIM_DELTA=-500
      LOW_VOLT_CLAMPED=1
    fi
    log_message "adaptive drift trim: low battery damping (${CURRENT_VOLT}mV < 3600mV); step clamped to ${TOTAL_TRIM_DELTA}ppm"
  fi

  is_uint "${ADAPTIVE_PPM_TRIM#-}" || ADAPTIVE_PPM_TRIM=0
  ADAPTIVE_PPM_TRIM=$(( ADAPTIVE_PPM_TRIM + TOTAL_TRIM_DELTA ))
  # Anti-windup: keep the trim inside the range the effective PPM can use.
  TRIM_MAX=$(( DRIFT_PPM_MAX - RTC_DRIFT_COMPENSATION_PPM ))
  TRIM_MIN=$(( DRIFT_PPM_MIN - RTC_DRIFT_COMPENSATION_PPM ))
  [ "$ADAPTIVE_PPM_TRIM" -gt "$TRIM_MAX" ] && ADAPTIVE_PPM_TRIM="$TRIM_MAX"
  [ "$ADAPTIVE_PPM_TRIM" -lt "$TRIM_MIN" ] && ADAPTIVE_PPM_TRIM="$TRIM_MIN"

  if [ "$LOW_VOLT_CLAMPED" = "0" ] && is_uint "$INTERVAL_LATE_MILLI"; then
    CALIBRATED_LATE_MILLI="$INTERVAL_LATE_MILLI"
  fi
  reset_rtc_late_tracking

  echo "$ADAPTIVE_PPM_TRIM" > "$RUNTIME_DIR/adaptive_ppm.trim"
  [ -n "$TRIM_PERSIST_FILE" ] && echo "$ADAPTIVE_PPM_TRIM" > "$TRIM_PERSIST_FILE" 2>/dev/null
  CONVERGED_DURATION_SEC="$EFFECTIVE_SLEPT_SEC"
  if ! is_uint "$CONVERGED_DURATION_SEC" || [ "$CONVERGED_DURATION_SEC" -lt 3600 ]; then
    CONVERGED_DURATION_SEC="$ELAPSED_SEC"
  fi
  # Allow realistic diurnal crystal temperature drift (~3.6s/hr, 1000 PPM)
  CONVERGED_MAX_OFFSET_MS=$(( 2000 + (CONVERGED_DURATION_SEC * 1000) / 1000 ))
  [ "$CONVERGED_MAX_OFFSET_MS" -lt 2000 ] && CONVERGED_MAX_OFFSET_MS=2000
  [ "$CONVERGED_MAX_OFFSET_MS" -gt 10000 ] && CONVERGED_MAX_OFFSET_MS=10000
  ABS_OFFSET_MS="${EFFECTIVE_OFFSET_MS#-}"
  if [ "$ABS_DRIFT_PPM" -le 1000 ] && [ "$ABS_OFFSET_MS" -le "$CONVERGED_MAX_OFFSET_MS" ]; then
    DRIFT_CONVERGED_STREAK=$((DRIFT_CONVERGED_STREAK + 1))
  else
    DRIFT_CONVERGED_STREAK=0
  fi
  compute_effective_ppm "" "$RTC_DRIFT_COMPENSATION_PPM" "$ADAPTIVE_PPM_TRIM" 0
  NEXT_EFF_PPM="$EFF_PPM"
  log_message "adaptive drift calibration: offset=${OFFSET_MS}ms elapsed=${ELAPSED_SEC}s slept=${EFFECTIVE_SLEPT_SEC}s residual=${DRIFT_PPM}ppm step=${ADAPT_STEP}ppm ff=${AVG_FF_PPM}ppm trim=${ADAPTIVE_PPM_TRIM}ppm next_eff=${NEXT_EFF_PPM}ppm streak=${DRIFT_CONVERGED_STREAK} late=${CALIBRATED_LATE_MILLI:-none}ms"
}

restore_persistent_adaptive_trim() {
  [ "$AUTO_DRIFT_CALIBRATION" = "1" ] || return 0
  if [ -r "$RUNTIME_DIR/adaptive_ppm.trim" ]; then
    TRIM_VAL=""
    read -r TRIM_VAL < "$RUNTIME_DIR/adaptive_ppm.trim" 2>/dev/null || true
    if is_uint "${TRIM_VAL#-}"; then
      ADAPTIVE_PPM_TRIM="$TRIM_VAL"
      return 0
    fi
  fi
  if [ -n "$TRIM_PERSIST_FILE" ] && [ -r "$TRIM_PERSIST_FILE" ]; then
    TRIM_VAL=""
    read -r TRIM_VAL < "$TRIM_PERSIST_FILE" 2>/dev/null || true
    if is_uint "${TRIM_VAL#-}"; then
      ADAPTIVE_PPM_TRIM="$TRIM_VAL"
      echo "$ADAPTIVE_PPM_TRIM" > "$RUNTIME_DIR/adaptive_ppm.trim" 2>/dev/null
      log_message "restored persistent adaptive drift trim: ${ADAPTIVE_PPM_TRIM}ppm"
    fi
  fi
}

# Sets DRIFT_ADJUST_SECONDS to the signed whole-second correction to add to
# the system clock after sleeping $1 seconds at $2 PPM (negative result =
# set back, positive = move forward). Sub-second parts carry over in
# DRIFT_REMAINDER_MS, which keeps the sign of the accumulated correction.
calc_drift_adjustment() {
  ADJ_SLEPT="$1"
  ADJ_PPM="$2"
  DRIFT_ADJUST_SECONDS=0
  is_uint "$ADJ_SLEPT" || return 1
  is_uint "${ADJ_PPM#-}" || return 1
  [ "$ADJ_PPM" -ne 0 ] || return 1
  is_uint "${DRIFT_REMAINDER_MS#-}" || DRIFT_REMAINDER_MS=0
  # Shell arithmetic truncates toward zero, so positive and negative PPM
  # behave symmetrically and % keeps the dividend's sign.
  ADJ_MS=$(( (ADJ_SLEPT * ADJ_PPM * 1000) / (1000000 + ADJ_PPM) ))
  ADJ_TOTAL_MS=$(( ADJ_MS + DRIFT_REMAINDER_MS ))
  DRIFT_REMAINDER_MS=$(( ADJ_TOTAL_MS % 1000 ))
  DRIFT_ADJUST_SECONDS=$(( -(ADJ_TOTAL_MS / 1000) ))
  return 0
}

is_battery_charging() {
  CHARGING=$(/usr/bin/lipc-get-prop com.lab126.powerd isCharging 2>/dev/null)
  [ "$CHARGING" = "1" ] && return 0
  if [ -r /sys/devices/system/yoshi_battery/yoshi_battery0/charging ]; then
    CHARGING=""
    read -r CHARGING < /sys/devices/system/yoshi_battery/yoshi_battery0/charging 2>/dev/null || true
    [ "$CHARGING" = "1" ] && return 0
  fi
  return 1
}

get_battery_level() {
  VOLT="${1:-}"
  [ -n "$VOLT" ] || VOLT=$(get_battery_voltage)
  if [ -n "$VOLT" ]; then
    LEVEL=$(calc_battery_from_voltage "$VOLT")
    if is_uint "$LEVEL"; then
      [ "$LEVEL" -gt 100 ] && LEVEL=100
      echo "$LEVEL"
      return 0
    fi
  fi
  LEVEL=$(gasgauge-info -c 2>/dev/null | sed -n 's/[^0-9]*\([0-9][0-9]*\).*/\1/p' | head -n 1)
  case "$LEVEL" in ''|*[!0-9]*) LEVEL=0 ;; esac
  [ "$LEVEL" -gt 100 ] && LEVEL=100
  echo "$LEVEL"
}

get_battery_voltage() {
  VOLT=$(gasgauge-info -v 2>/dev/null | sed -n 's/[^0-9]*\([0-9][0-9]*\).*/\1/p' | head -n 1)
  case "$VOLT" in
    ''|*[!0-9]*)
      if [ -r /sys/devices/system/yoshi_battery/yoshi_battery0/battery_voltage ]; then
        VOLT=$(cat /sys/devices/system/yoshi_battery/yoshi_battery0/battery_voltage 2>/dev/null | sed -n 's/[^0-9]*\([0-9][0-9]*\).*/\1/p' | head -n 1)
      fi
      ;;
  esac
  case "$VOLT" in
    ''|*[!0-9]*) VOLT="" ;;
    *)
      if [ "$VOLT" -gt 10000 ]; then
        VOLT=$((VOLT / 1000))
      fi
      ;;
  esac
  echo "$VOLT"
}

minute_epoch() {
  EPOCH_VALUE="$1"
  echo $((EPOCH_VALUE / 60 * 60))
}

next_minute_epoch() {
  EPOCH_VALUE="$1"
  echo $(((EPOCH_VALUE / 60 + 1) * 60))
}
read_pmic_epoch() {
  [ -r "$RTC_PMIC_EPOCH_PATH" ] || return 1
  PMIC_HEX=""
  read -r PMIC_HEX < "$RTC_PMIC_EPOCH_PATH" 2>/dev/null || return 1
  case "$PMIC_HEX" in ''|*[!0-9A-Fa-f]*) return 1 ;; esac
  PMIC_EPOCH=$((0x$PMIC_HEX))
  [ "$PMIC_EPOCH" -gt 0 ] || return 1
  echo "$PMIC_EPOCH"
}

scheduler_now() {
  # rtc_pmic_epoch_time is not a continuously advancing clock on K4NT.
  # Use wall-clock epoch time for all scheduling and deadline decisions.
  date +%s
}

monotonic_stamp() {
  UPTIME_VALUE=""
  read -r UPTIME_VALUE _ < /proc/uptime 2>/dev/null || true
  echo "${UPTIME_VALUE%% *}"
}
monotonic_centiseconds() {
  UPTIME_VALUE=""
  read -r UPTIME_VALUE _ < /proc/uptime 2>/dev/null || return 1
  UPTIME_VALUE=${UPTIME_VALUE%% *}
  case "$UPTIME_VALUE" in
    *.*) ;;
    *) return 1 ;;
  esac
  UPTIME_SECONDS=${UPTIME_VALUE%%.*}
  UPTIME_FRACTION=${UPTIME_VALUE#*.}
  is_uint "$UPTIME_SECONDS" || return 1
  UPTIME_FRACTION="${UPTIME_FRACTION}00"
  UPTIME_FRACTION="${UPTIME_FRACTION%"${UPTIME_FRACTION#??}"}"
  is_uint "$UPTIME_FRACTION" || return 1
  echo $((UPTIME_SECONDS * 100 + 1$UPTIME_FRACTION - 100))
}
format_cs_into() {
  FMT_VAR="$1"
  FMT_CS="$2"
  if ! is_uint "$FMT_CS"; then
    eval "$FMT_VAR=unknown"
    return 1
  fi
  FMT_FRAC=$((FMT_CS % 100))
  [ "$FMT_FRAC" -lt 10 ] && FMT_FRAC="0$FMT_FRAC"
  eval "$FMT_VAR=\"$((FMT_CS / 100)).$FMT_FRAC\""
  return 0
}
format_monotonic_centiseconds() {
  FORMAT_CS="$1"
  is_uint "$FORMAT_CS" || { echo unknown; return 1; }
  printf '%s.%02d' "$((FORMAT_CS / 100))" "$((FORMAT_CS % 100))"
}
run_sleep_ms_renderer() {
  SLEEP_REQ_MS="$1"
  [ "$RENDER_SERVER_READY" = "1" ] || return 1
  ! next_render_in_progress || return 1
  [ -n "$RENDER_SERVER_PID" ] && kill -0 "$RENDER_SERVER_PID" 2>/dev/null || return 1
  alloc_render_status_path
  if ! (printf 'SLEEP_MS\t%s\t%s\n' "$STATUS_PATH" "$SLEEP_REQ_MS" >&8) 2>/dev/null; then
    return 1
  fi
  wait_renderer_reply "$STATUS_PATH" >/dev/null 2>&1
}
sleep_ms() {
  DELAY_MS="$1"
  [ "$DELAY_MS" -gt 0 ] || return 0

  if run_sleep_ms_renderer "$DELAY_MS"; then
    return 0
  fi

  DELAY_US=$((DELAY_MS * 1000))
  if command -v usleep >/dev/null 2>&1; then
    usleep "$DELAY_US"
    return
  fi

  if [ -x /bin/busybox-usleep ]; then
    /bin/busybox-usleep "$DELAY_US"
    return
  fi

  if [ -x /bin/busybox ] && \
     /bin/busybox usleep "$DELAY_US" 2>/dev/null; then
    return
  fi

  DELAY_TEXT=$(printf '%d.%03d' \
    "$((DELAY_MS / 1000))" "$((DELAY_MS % 1000))")
  sleep "$DELAY_TEXT" 2>/dev/null && return

  DELAY_SECONDS=$(((DELAY_MS + 999) / 1000))
  sleep "$DELAY_SECONDS"
}

sleep_until_monotonic_centiseconds() {
  SLEEP_TARGET_CS="$1"
  is_uint "$SLEEP_TARGET_CS" || return 1
  while :; do
    SLEEP_NOW_CS=$(monotonic_centiseconds) || return 1
    SLEEP_REMAINING_CS=$((SLEEP_TARGET_CS - SLEEP_NOW_CS))
    [ "$SLEEP_REMAINING_CS" -gt 0 ] || return 0
    sleep_ms $((SLEEP_REMAINING_CS * 10))
  done
}
select_refresh_profile() {
  REFRESH_EPOCH="$1"
  if [ "$NEXT_FRAME_KIND" = "partial" ] && [ "$NEXT_FRAME_CHANGED_DIGITS" = "1" ]; then
    REFRESH_PROFILE_KIND=digit1
    REFRESH_DURATION_MS="$PARTIAL_REFRESH_DURATION_MS"
  elif [ "$NEXT_FRAME_KIND" = "partial" ]; then
    REFRESH_PROFILE_KIND=digit2
    REFRESH_DURATION_MS="$PARTIAL_REFRESH_DURATION_MS"
  else
    REFRESH_PROFILE_KIND=full
    REFRESH_DURATION_MS="$FULL_REFRESH_DURATION_MS"
  fi
}
run_wait_until_renderer() {
  WAIT_TARGET_EPOCH="$1"
  WAIT_LEAD_MS="$2"
  [ "$RENDER_SERVER_READY" = "1" ] || return 1
  ! next_render_in_progress || return 1
  [ -n "$RENDER_SERVER_PID" ] && kill -0 "$RENDER_SERVER_PID" 2>/dev/null || return 1
  alloc_render_status_path
  if ! (printf 'WAIT_UNTIL\t%s\t%s\t%s\n' "$STATUS_PATH" "$WAIT_TARGET_EPOCH" "$WAIT_LEAD_MS" >&8) 2>/dev/null; then
    return 1
  fi
  if wait_renderer_reply "$STATUS_PATH"; then
    WAIT_DETAIL=${SERVER_REPLY#OK WAIT }
    set -- $WAIT_DETAIL
    if is_uint "${1:-}" && [ "${1:-0}" -gt 0 ]; then
      REFRESH_BOUNDARY_UPTIME_CS="$1"
      REFRESH_PLANNED_START_UPTIME_CS="${2:-$1}"
    fi
    return 0
  fi
  return 1
}
prepare_refresh_release() {
  RELEASE_NOW_CLOCK="$1"
  is_uint "$RELEASE_NOW_CLOCK" || return 1
  if [ "$REFRESH_SCHEDULE_EPOCH" != "$NEXT_FRAME_EPOCH" ]; then
    select_refresh_profile "$NEXT_FRAME_EPOCH"
    REFRESH_SCHEDULE_EPOCH="$NEXT_FRAME_EPOCH"
    REFRESH_BOUNDARY_UPTIME_CS=""
    REFRESH_PLANNED_START_UPTIME_CS=""
  fi
  REFRESH_HALF_MS=$((REFRESH_DURATION_MS / 2))
  if run_wait_until_renderer "$NEXT_DISPLAY_CLOCK" "$REFRESH_HALF_MS"; then
    log_debug "refresh schedule (ffi): target=$NEXT_FRAME_EPOCH profile=$REFRESH_PROFILE_KIND estimate_ms=$REFRESH_DURATION_MS start_uptime=$(format_monotonic_centiseconds "$REFRESH_PLANNED_START_UPTIME_CS") boundary_uptime=$(format_monotonic_centiseconds "$REFRESH_BOUNDARY_UPTIME_CS")"
    return 0
  fi
  if ! is_uint "$REFRESH_BOUNDARY_UPTIME_CS"; then
    RELEASE_SAMPLE_CS=$(monotonic_centiseconds) || return 1
    if [ "$RELEASE_NOW_CLOCK" -lt "$NEXT_DISPLAY_CLOCK" ]; then
      REFRESH_BOUNDARY_UPTIME_CS=$((RELEASE_SAMPLE_CS + (NEXT_DISPLAY_CLOCK - RELEASE_NOW_CLOCK) * 100))
    else
      REFRESH_BOUNDARY_UPTIME_CS=$((RELEASE_SAMPLE_CS - (RELEASE_NOW_CLOCK - NEXT_DISPLAY_CLOCK) * 100))
    fi
    REFRESH_HALF_CS=$(((REFRESH_DURATION_MS + 19) / 20))
    REFRESH_PLANNED_START_UPTIME_CS=$((REFRESH_BOUNDARY_UPTIME_CS - REFRESH_HALF_CS))
    log_debug "refresh schedule: target=$NEXT_FRAME_EPOCH profile=$REFRESH_PROFILE_KIND estimate_ms=$REFRESH_DURATION_MS start_uptime=$(format_monotonic_centiseconds "$REFRESH_PLANNED_START_UPTIME_CS") boundary_uptime=$(format_monotonic_centiseconds "$REFRESH_BOUNDARY_UPTIME_CS")"
  fi
  sleep_until_monotonic_centiseconds "$REFRESH_PLANNED_START_UPTIME_CS"
}
initialize_virtual_clock() {
  SYSTEM_NOW=$(date +%s)
  CURRENT_FRAME_EPOCH=$(minute_epoch "$SYSTEM_NOW")
  NEXT_FRAME_EPOCH=$((CURRENT_FRAME_EPOCH + 60))
  CLOCK_SOURCE=system
  NEXT_DISPLAY_CLOCK="$NEXT_FRAME_EPOCH"
  DRIFT_REMAINDER_MS=0
  log_message "virtual clock anchored: system=$SYSTEM_NOW current=$CURRENT_FRAME_EPOCH next=$NEXT_FRAME_EPOCH source=system display_clock=$NEXT_DISPLAY_CLOCK"
}
advance_virtual_clock() {
  CURRENT_FRAME_EPOCH="$NEXT_FRAME_EPOCH"
  NEXT_FRAME_EPOCH=$((NEXT_FRAME_EPOCH + 60))
  NEXT_DISPLAY_CLOCK=$((NEXT_DISPLAY_CLOCK + 60))
  EARLY_WAKE_COUNT_IN_MINUTE=0
}
run_one_shot_renderer() {
  ONE_SHOT_OUTPUT="$1"
  ONE_SHOT_ORIENTATION="$2"
  ONE_SHOT_THEME="$3"
  ONE_SHOT_EPOCH="$4"
  ONE_SHOT_BATTERY="$5"
  ONE_SHOT_HELP="$6"
  ONE_SHOT_HOUR_MODE="$7"
  (
    cd /mnt/us/koreader || exit 1
    ./luajit "$SRC_DIR/render.lua" "$ONE_SHOT_OUTPUT" \
      "$ONE_SHOT_ORIENTATION" "$ONE_SHOT_THEME" "$ONE_SHOT_EPOCH" \
      "$ONE_SHOT_BATTERY" "$ONE_SHOT_HELP" "$ONE_SHOT_HOUR_MODE"
  ) >> "$LOG_FILE" 2>&1
}

wait_renderer_reply() {
  STATUS_PATH="$1"
  [ "$RENDER_SERVER_READY" = "1" ] || return 1
  [ -n "$RENDER_SERVER_PID" ] && kill -0 "$RENDER_SERVER_PID" 2>/dev/null || return 1
  SERVER_REPLY=""
  if [ "$STATUS_PATH" = "-" ] && [ "$RENDER_REPLY_READY" = "1" ]; then
    if ! IFS= read -r SERVER_REPLY <&9; then
      return 1
    fi
  else
    if [ "$RENDER_REPLY_READY" = "1" ]; then
      read -r _ <&9 || true
    fi
    if [ ! -f "$STATUS_PATH" ]; then
      SERVER_WAIT_DEADLINE=$(($(date +%s) + 30))
      while [ ! -f "$STATUS_PATH" ]; do
        if ! kill -0 "$RENDER_SERVER_PID" 2>/dev/null; then
          return 1
        fi
        if [ "$RENDER_REPLY_READY" = "1" ]; then
          read -r _ <&9 || true
          [ -f "$STATUS_PATH" ] && break
        fi
        SERVER_WAIT_NOW=$(date +%s)
        if [ "$SERVER_WAIT_NOW" -ge "$SERVER_WAIT_DEADLINE" ]; then
          log_message "persistent renderer timed out; stopping server before fallback"
          kill "$RENDER_SERVER_PID" 2>/dev/null
          return 1
        fi
        sleep 1
      done
    fi
    read -r SERVER_REPLY < "$STATUS_PATH" 2>/dev/null || true
    rm -f "$STATUS_PATH" "$STATUS_PATH.tmp"
  fi
  case "$SERVER_REPLY" in
    OK|OK\ *) return 0 ;;
    ERROR*) log_message "persistent renderer error: ${SERVER_REPLY#ERROR }" ;;
  esac
  return 1
}

adjust_system_time() {
  OFFSET_SEC="$1"
  is_uint "${OFFSET_SEC#-}" || return 1
  [ "$OFFSET_SEC" -eq 0 ] && return 0

  if [ "$RENDER_SERVER_READY" = "1" ] && [ -n "$RENDER_SERVER_PID" ] && \
     kill -0 "$RENDER_SERVER_PID" 2>/dev/null; then
    alloc_render_status_path
    if (printf 'ADJUST\t%s\t%s\n' "$STATUS_PATH" "$OFFSET_SEC" >&8) 2>/dev/null && \
       wait_renderer_reply "$STATUS_PATH" >/dev/null 2>&1; then
      [ "$STATUS_PATH" != "-" ] && rm -f "$STATUS_PATH"
      return 0
    fi
    [ "$STATUS_PATH" != "-" ] && rm -f "$STATUS_PATH"
  fi

  if [ -x /mnt/us/koreader/luajit ]; then
    /mnt/us/koreader/luajit -e "local ffi=require('ffi'); ffi.cdef[[struct timeval{long tv_sec;long tv_usec;}; int gettimeofday(struct timeval*,void*); int settimeofday(const struct timeval*,const void*);]]; local tv=ffi.new('struct timeval'); if ffi.C.gettimeofday(tv,nil)==0 then tv.tv_sec=tv.tv_sec+($OFFSET_SEC); ffi.C.settimeofday(tv,nil); end" >/dev/null 2>&1
    return 0
  fi
  return 1
}

run_persistent_renderer() {
  STATUS_PATH="$1"
  SERVER_OUTPUT="$2"
  SERVER_ORIENTATION="$3"
  SERVER_THEME="$4"
  SERVER_EPOCH="$5"
  SERVER_BATTERY="$6"
  SERVER_HELP="$7"
  SERVER_HOUR_MODE="$8"
  [ "$RENDER_SERVER_READY" = "1" ] || return 1
  [ -n "$RENDER_SERVER_PID" ] && kill -0 "$RENDER_SERVER_PID" 2>/dev/null || return 1
  [ "$STATUS_PATH" != "-" ] && rm -f "$STATUS_PATH" "$STATUS_PATH.tmp"

  # Every request is below PIPE_BUF, so background preparation and foreground
  # display requests cannot be interleaved in the FIFO.
  if ! (printf 'RENDER\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "$STATUS_PATH" "$SERVER_OUTPUT" "$SERVER_ORIENTATION" "$SERVER_THEME" \
      "$SERVER_EPOCH" "$SERVER_BATTERY" "$SERVER_HELP" "$SERVER_HOUR_MODE" >&8) 2>/dev/null; then
    return 1
  fi
  wait_renderer_reply "$STATUS_PATH"
}

parse_partial_detail() {
  set -- $1
  [ "$5" = "DIGITS" ] || return 1
  is_uint "$1" && is_uint "$2" && is_uint "$3" && is_uint "$4" && \
    is_uint "$6" || return 1
  PARTIAL_X="$1"
  PARTIAL_Y="$2"
  PARTIAL_WIDTH="$3"
  PARTIAL_HEIGHT="$4"
  PARTIAL_CHANGED_COUNT="$6"
  PARTIAL_START_CS=""
  PARTIAL_END_CS=""
  if [ "${7:-}" = "START_CS" ] && is_uint "${8:-}" && \
     [ "${9:-}" = "END_CS" ] && is_uint "${10:-}"; then
    PARTIAL_START_CS="$8"
    PARTIAL_END_CS="${10}"
  fi
  return 0
}

prepare_partial_frame() {
  STATUS_PATH="$1"
  PARTIAL_ORIENTATION="$2"
  PARTIAL_THEME="$3"
  PARTIAL_CURRENT_EPOCH="$4"
  PARTIAL_EPOCH="$5"
  PARTIAL_HOUR_MODE="$6"
  [ "$RENDER_SERVER_READY" = "1" ] || return 1
  [ -n "$RENDER_SERVER_PID" ] && kill -0 "$RENDER_SERVER_PID" 2>/dev/null || return 1
  [ "$STATUS_PATH" != "-" ] && rm -f "$STATUS_PATH" "$STATUS_PATH.tmp"
  if ! (printf 'PREPARE\t%s\t%s\t%s\t%s\t%s\t%s\n' \
      "$STATUS_PATH" "$PARTIAL_ORIENTATION" "$PARTIAL_THEME" \
      "$PARTIAL_CURRENT_EPOCH" "$PARTIAL_EPOCH" "$PARTIAL_HOUR_MODE" >&8) 2>/dev/null; then
    return 1
  fi
  if wait_renderer_reply "$STATUS_PATH"; then
    PARTIAL_DETAIL=${SERVER_REPLY#OK PARTIAL }
    parse_partial_detail "$PARTIAL_DETAIL" || PARTIAL_CHANGED_COUNT=1
    log_debug "partial frame prepared: target=$PARTIAL_EPOCH region=$PARTIAL_DETAIL"
    return 0
  fi
  return 1
}

display_partial_frame() {
  DISPLAY_EPOCH="$1"
  [ "$RENDER_SERVER_READY" = "1" ] || return 1
  [ -n "$RENDER_SERVER_PID" ] && kill -0 "$RENDER_SERVER_PID" 2>/dev/null || return 1
  alloc_render_status_path
  if ! (printf 'DISPLAY\t%s\t%s\n' "$STATUS_PATH" "$DISPLAY_EPOCH" >&8) 2>/dev/null; then
    return 1
  fi
  if ! wait_renderer_reply "$STATUS_PATH"; then
    return 1
  fi
  PARTIAL_DETAIL=${SERVER_REPLY#OK PARTIAL }
  parse_partial_detail "$PARTIAL_DETAIL" || return 1
  DISPLAY_CHANGED_DIGITS="$PARTIAL_CHANGED_COUNT"
  DISPLAY_START_UPTIME_CS="$PARTIAL_START_CS"
  DISPLAY_END_UPTIME_CS="$PARTIAL_END_CS"
  SETTLE_HOLD_CS=$(((PARTIAL_REFRESH_DURATION_MS + 400 + 9) / 10))
  if is_uint "$DISPLAY_START_UPTIME_CS"; then
    DISPLAY_SETTLE_DEADLINE_CS=$((DISPLAY_START_UPTIME_CS + SETTLE_HOLD_CS))
  elif is_uint "$DISPLAY_END_UPTIME_CS"; then
    DISPLAY_SETTLE_DEADLINE_CS=$((DISPLAY_END_UPTIME_CS + SETTLE_HOLD_CS))
  else
    SETTLE_NOW_CS=$(monotonic_centiseconds 2>/dev/null) || SETTLE_NOW_CS=""
    is_uint "$SETTLE_NOW_CS" && DISPLAY_SETTLE_DEADLINE_CS=$((SETTLE_NOW_CS + SETTLE_HOLD_CS))
  fi
  if is_uint "$DISPLAY_START_UPTIME_CS" && is_uint "$DISPLAY_END_UPTIME_CS" && \
     [ "$DISPLAY_END_UPTIME_CS" -ge "$DISPLAY_START_UPTIME_CS" ]; then
    DISPLAY_DURATION_MS=$(((DISPLAY_END_UPTIME_CS - DISPLAY_START_UPTIME_CS) * 10))
    format_cs_into FMT_START_STR "$DISPLAY_START_UPTIME_CS"
    format_cs_into FMT_END_STR "$DISPLAY_END_UPTIME_CS"
    if [ "$REFRESH_SCHEDULE_EPOCH" = "$DISPLAY_EPOCH" ] && is_uint "$REFRESH_BOUNDARY_UPTIME_CS"; then
      DISPLAY_START_OFFSET_MS=$(((DISPLAY_START_UPTIME_CS - REFRESH_BOUNDARY_UPTIME_CS) * 10))
      DISPLAY_END_OFFSET_MS=$(((DISPLAY_END_UPTIME_CS - REFRESH_BOUNDARY_UPTIME_CS) * 10))
      format_cs_into FMT_BOUNDARY_STR "$REFRESH_BOUNDARY_UPTIME_CS"
      log_message "minute: target=$DISPLAY_EPOCH kind=digits region=$PARTIAL_X $PARTIAL_Y $PARTIAL_WIDTH $PARTIAL_HEIGHT DIGITS $DISPLAY_CHANGED_DIGITS refresh_start=$FMT_START_STR minute_boundary=$FMT_BOUNDARY_STR refresh_end=$FMT_END_STR start_offset_ms=$DISPLAY_START_OFFSET_MS end_offset_ms=$DISPLAY_END_OFFSET_MS duration_ms=$DISPLAY_DURATION_MS fixed_ms=$PARTIAL_REFRESH_DURATION_MS rtc_late=${RTC_RESUME_LATENESS_SECONDS:-unknown}"
    else
      log_message "minute: target=$DISPLAY_EPOCH kind=digits region=$PARTIAL_X $PARTIAL_Y $PARTIAL_WIDTH $PARTIAL_HEIGHT DIGITS $DISPLAY_CHANGED_DIGITS refresh_start=$FMT_START_STR minute_boundary=unknown refresh_end=$FMT_END_STR duration_ms=$DISPLAY_DURATION_MS fixed_ms=$PARTIAL_REFRESH_DURATION_MS rtc_late=${RTC_RESUME_LATENESS_SECONDS:-unknown}"
    fi
  else
    DISPLAY_END_CLOCK=$(scheduler_now 2>/dev/null)
    log_message "minute: target=$DISPLAY_EPOCH kind=digits region=$PARTIAL_DETAIL timing=unavailable display_clock=${DISPLAY_END_CLOCK:-unknown} rtc_late=${RTC_RESUME_LATENESS_SECONDS:-unknown}"
  fi
  return 0
}

run_renderer() {
  STATUS_PATH="$1"
  shift
  if run_persistent_renderer "$STATUS_PATH" "$@"; then
    return 0
  fi
  log_message "persistent renderer request failed; using one-shot fallback"
  run_one_shot_renderer "$@"
}

render_frame() {
  TARGET_EPOCH="$1"
  OUTPUT_PATH="$2"
  [ -e "$OUTPUT_PATH" ] && rm -f "$OUTPUT_PATH"
  log_debug "rendering epoch $TARGET_EPOCH to $OUTPUT_PATH"
  alloc_render_status_path
  RENDER_STATUS_PATH="$STATUS_PATH"
  run_renderer "$RENDER_STATUS_PATH" "$OUTPUT_PATH" \
    "$ORIENTATION" "$THEME" "$TARGET_EPOCH" "$BATTERY_LEVEL" \
    "$HELP_VISIBLE" "$HOUR_MODE"
  RENDER_STATUS=$?
  if [ "$RENDER_STATUS" -ne 0 ]; then
    log_message "KOReader renderer failed with status $RENDER_STATUS"
    return 1
  fi
  if [ ! -s "$OUTPUT_PATH" ]; then
    log_message "KOReader renderer produced an empty PNG"
    return 1
  fi
  return 0
}
render_current_frame() {
  if is_uint "$CURRENT_FRAME_BATTERY" && [ "$CURRENT_FRAME_BATTERY" -gt 0 ]; then
    BATTERY_LEVEL="$CURRENT_FRAME_BATTERY"
  else
    BATTERY_LEVEL=$(get_battery_level)
    CURRENT_FRAME_BATTERY="$BATTERY_LEVEL"
  fi
  log_debug "current-frame sample: target=$CURRENT_FRAME_EPOCH battery=$CURRENT_FRAME_BATTERY"
  render_frame "$CURRENT_FRAME_EPOCH" "$CURRENT_FRAME"
}
full_refresh() {
  FRAME_PATH="$1"
  # Two-phase deep clean on Kindle 4 eInkFB: flash white first and wait 800ms
  # for the clear waveform to settle before drawing the full-flash PNG,
  # preventing both the ~90ms dual-waveform collision and dark-theme ghosting.
  eips -f -c >/dev/null 2>&1
  sleep_ms 800
  eips -f -g "$FRAME_PATH" >/dev/null 2>&1
}
display_frame() {
  FRAME_PATH="$1"
  FORCE_FULL="$2"
  DISPLAY_EPOCH="$3"
  DISPLAY_BATTERY="$4"
  if [ "$FORCE_FULL" = "1" ]; then
    log_message "full refresh: $FRAME_PATH"
  fi
  if [ "$DEBUG_LOG" = "1" ]; then
    DISPLAY_START_CLOCK=$(scheduler_now 2>/dev/null)
    DISPLAY_START_UPTIME=$(monotonic_stamp)
    log_debug "display start: target=$DISPLAY_EPOCH battery=$DISPLAY_BATTERY source=$CLOCK_SOURCE clock=${DISPLAY_START_CLOCK:-unknown} uptime=${DISPLAY_START_UPTIME:-unknown}"
  fi
  DISPLAY_START_UPTIME_CS=$(monotonic_centiseconds 2>/dev/null)
  if [ "$FORCE_FULL" = "1" ]; then
    full_refresh "$FRAME_PATH"
  else
    eips -g "$FRAME_PATH" >/dev/null 2>&1
  fi
  DISPLAY_END_UPTIME_CS=$(monotonic_centiseconds 2>/dev/null)
  SETTLE_HOLD_CS=$(((FULL_REFRESH_DURATION_MS + 200 + 9) / 10))
  if [ "$FORCE_FULL" = "1" ]; then
    if is_uint "$DISPLAY_END_UPTIME_CS"; then
      DISPLAY_SETTLE_DEADLINE_CS=$((DISPLAY_END_UPTIME_CS + SETTLE_HOLD_CS))
    elif is_uint "$DISPLAY_START_UPTIME_CS"; then
      DISPLAY_SETTLE_DEADLINE_CS=$((DISPLAY_START_UPTIME_CS + SETTLE_HOLD_CS))
    fi
  else
    if is_uint "$DISPLAY_START_UPTIME_CS"; then
      DISPLAY_SETTLE_DEADLINE_CS=$((DISPLAY_START_UPTIME_CS + SETTLE_HOLD_CS))
    elif is_uint "$DISPLAY_END_UPTIME_CS"; then
      DISPLAY_SETTLE_DEADLINE_CS=$((DISPLAY_END_UPTIME_CS + SETTLE_HOLD_CS))
    fi
  fi
  if is_uint "$DISPLAY_START_UPTIME_CS" && is_uint "$DISPLAY_END_UPTIME_CS" && \
     [ "$DISPLAY_END_UPTIME_CS" -ge "$DISPLAY_START_UPTIME_CS" ]; then
    DISPLAY_DURATION_MS=$(((DISPLAY_END_UPTIME_CS - DISPLAY_START_UPTIME_CS) * 10))
    format_cs_into FMT_START_STR "$DISPLAY_START_UPTIME_CS"
    format_cs_into FMT_END_STR "$DISPLAY_END_UPTIME_CS"
    if [ "$REFRESH_SCHEDULE_EPOCH" = "$DISPLAY_EPOCH" ] && is_uint "$REFRESH_BOUNDARY_UPTIME_CS"; then
      DISPLAY_START_OFFSET_MS=$(((DISPLAY_START_UPTIME_CS - REFRESH_BOUNDARY_UPTIME_CS) * 10))
      DISPLAY_END_OFFSET_MS=$(((DISPLAY_END_UPTIME_CS - REFRESH_BOUNDARY_UPTIME_CS) * 10))
      format_cs_into FMT_BOUNDARY_STR "$REFRESH_BOUNDARY_UPTIME_CS"
      log_message "frame: target=$DISPLAY_EPOCH kind=png battery=$DISPLAY_BATTERY refresh_start=$FMT_START_STR minute_boundary=$FMT_BOUNDARY_STR refresh_end=$FMT_END_STR start_offset_ms=$DISPLAY_START_OFFSET_MS end_offset_ms=$DISPLAY_END_OFFSET_MS duration_ms=$DISPLAY_DURATION_MS fixed_ms=$FULL_REFRESH_DURATION_MS"
    else
      log_message "frame: target=$DISPLAY_EPOCH kind=png battery=$DISPLAY_BATTERY refresh_start=$FMT_START_STR minute_boundary=none refresh_end=$FMT_END_STR duration_ms=$DISPLAY_DURATION_MS fixed_ms=$FULL_REFRESH_DURATION_MS"
    fi
  else
    DISPLAY_END_CLOCK=$(scheduler_now 2>/dev/null)
    DISPLAY_END_UPTIME=$(monotonic_stamp)
    log_message "frame: target=$DISPLAY_EPOCH kind=png battery=$DISPLAY_BATTERY clock=${DISPLAY_END_CLOCK:-unknown} uptime=${DISPLAY_END_UPTIME:-unknown} timing=unavailable"
  fi
}
start_next_frame_render() {
  BATTERY_OVERRIDE="${1:-}"
  [ -n "$SYNC_PID" ] && return 1
  next_render_in_progress && return 1
  NEXT_FRAME_RENDER_EPOCH="$NEXT_FRAME_EPOCH"
  NEXT_RENDER_MINUTE=$(((NEXT_FRAME_RENDER_EPOCH / 60) % 60))
  if is_uint "$BATTERY_OVERRIDE"; then
    BATTERY_LEVEL="$BATTERY_OVERRIDE"
  else
    if [ "$NEXT_RENDER_MINUTE" -eq 0 ]; then
      # Sample quiet OCV battery before top-of-the-hour full refresh
      CURRENT_VOLT=$(get_battery_voltage)
      BATTERY_LEVEL=$(get_battery_level "$CURRENT_VOLT")
      if [ -n "$CURRENT_VOLT" ]; then
        echo "$CURRENT_VOLT" > "$RUNTIME_DIR/battery.volt"
        log_debug "pre-hourly OCV battery sample: level=${BATTERY_LEVEL}% (${CURRENT_VOLT}mV)"
      fi
      # Monotonic discharge filter: if not charging, battery percentage cannot rise
      if is_uint "$CURRENT_FRAME_BATTERY" && [ "$CURRENT_FRAME_BATTERY" -gt 0 ] && \
         ! is_battery_charging; then
        if [ "$BATTERY_LEVEL" -gt "$CURRENT_FRAME_BATTERY" ]; then
          log_debug "monotonic discharge filter: capping level ${BATTERY_LEVEL}% to previous ${CURRENT_FRAME_BATTERY}%"
          BATTERY_LEVEL="$CURRENT_FRAME_BATTERY"
        fi
      fi
    elif is_uint "$CURRENT_FRAME_BATTERY"; then
      BATTERY_LEVEL="$CURRENT_FRAME_BATTERY"
    else
      BATTERY_LEVEL=$(get_battery_level)
    fi
  fi
  NEXT_FRAME_BATTERY="$BATTERY_LEVEL"
  NEXT_FRAME_READY=0
  NEXT_FRAME_KIND=""
  NEXT_FRAME_CHANGED_DIGITS=0
  if [ -e "$NEXT_FRAME" ] || [ -e "$NEXT_RENDER_WORK" ] || [ -e "$NEXT_RENDER_RESULT" ] || \
     [ -e "$NEXT_RENDER_PID_FILE" ] || [ -e "$NEXT_FRAME_META" ]; then
    rm -f "$NEXT_FRAME" "$NEXT_RENDER_WORK" "$NEXT_RENDER_RESULT" \
      "$NEXT_RENDER_PID_FILE" "$NEXT_FRAME_META"
  fi
  log_debug "pre-rendering next minute: target=$NEXT_FRAME_RENDER_EPOCH battery=$NEXT_FRAME_BATTERY"
  alloc_render_status_path
  NEXT_RENDER_STATUS_PATH="$STATUS_PATH"
  NEXT_RENDER_MINUTE=$(((NEXT_FRAME_RENDER_EPOCH / 60) % 60))
  NEXT_RENDER_STEP=$((NEXT_FRAME_RENDER_EPOCH - CURRENT_FRAME_EPOCH))
  DATE_OR_PERIOD_CHANGING=0
  if [ "$NEXT_RENDER_MINUTE" -eq 0 ]; then
    CUR_LOCAL_HOUR=$(date '+%H' 2>/dev/null) || CUR_LOCAL_HOUR=""
    if [ "$CUR_LOCAL_HOUR" = "23" ]; then
      DATE_OR_PERIOD_CHANGING=1
    elif [ "$HOUR_MODE" = "12" ] && [ "$CUR_LOCAL_HOUR" = "11" ]; then
      DATE_OR_PERIOD_CHANGING=1
    fi
  fi
  PARTIAL_ELIGIBLE=0
  if [ "$HELP_VISIBLE" = "0" ] && [ "$DATE_OR_PERIOD_CHANGING" = "0" ] && \
     [ "$NEXT_RENDER_STEP" -eq 60 ] && \
     [ "$NEXT_FRAME_BATTERY" = "$CURRENT_FRAME_BATTERY" ] && \
     [ "$RENDER_SERVER_READY" = "1" ] && [ ! -f "$PARTIAL_DISABLED_FILE" ]; then
    PARTIAL_ELIGIBLE=1
  fi
  if [ "$PARTIAL_ELIGIBLE" = "1" ]; then
    if prepare_partial_frame "$NEXT_RENDER_STATUS_PATH" "$ORIENTATION" "$THEME" \
         "$CURRENT_FRAME_EPOCH" "$NEXT_FRAME_RENDER_EPOCH" "$HOUR_MODE"; then
      is_uint "$PARTIAL_CHANGED_COUNT" || PARTIAL_CHANGED_COUNT=1
      NEXT_FRAME_KIND=partial
      NEXT_FRAME_CHANGED_DIGITS="$PARTIAL_CHANGED_COUNT"
      echo "$NEXT_FRAME_KIND $NEXT_FRAME_RENDER_EPOCH $NEXT_FRAME_BATTERY $NEXT_FRAME_CHANGED_DIGITS" > "$NEXT_FRAME_META"
      NEXT_FRAME_READY=1
      log_debug "next-minute frame ready: kind=$NEXT_FRAME_KIND target=$NEXT_FRAME_RENDER_EPOCH battery=$NEXT_FRAME_BATTERY"
      return 0
    fi
    log_message "partial preparation unavailable; pre-rendering full PNG fallback"
    touch "$PARTIAL_DISABLED_FILE"
  fi
  if [ "$RENDER_SERVER_READY" = "1" ]; then
    if run_renderer "$NEXT_RENDER_STATUS_PATH" "$NEXT_FRAME" \
      "$ORIENTATION" "$THEME" "$NEXT_FRAME_RENDER_EPOCH" "$NEXT_FRAME_BATTERY" \
      "$HELP_VISIBLE" "$HOUR_MODE" && [ -s "$NEXT_FRAME" ]; then
      NEXT_FRAME_KIND=png
      NEXT_FRAME_CHANGED_DIGITS=0
      echo "$NEXT_FRAME_KIND $NEXT_FRAME_RENDER_EPOCH $NEXT_FRAME_BATTERY 0" > "$NEXT_FRAME_META"
      NEXT_FRAME_READY=1
      log_debug "next-minute frame ready: kind=$NEXT_FRAME_KIND target=$NEXT_FRAME_RENDER_EPOCH battery=$NEXT_FRAME_BATTERY"
      return 0
    fi
    log_message "next-minute renderer failed"
    return 1
  fi
  (
    if run_renderer "$NEXT_RENDER_STATUS_PATH" "$NEXT_RENDER_WORK" \
      "$ORIENTATION" "$THEME" "$NEXT_FRAME_RENDER_EPOCH" "$NEXT_FRAME_BATTERY" \
      "$HELP_VISIBLE" "$HOUR_MODE" && [ -s "$NEXT_RENDER_WORK" ]; then
      echo "png $NEXT_FRAME_RENDER_EPOCH $NEXT_FRAME_BATTERY 0" > "$NEXT_RENDER_RESULT"
    else
      false
    fi
  ) &
  NEXT_RENDER_PID=$!
  echo "$NEXT_RENDER_PID" > "$NEXT_RENDER_PID_FILE"
  return 0
}
next_render_finished() {
  [ -n "$NEXT_RENDER_PID" ] && ! kill -0 "$NEXT_RENDER_PID" 2>/dev/null
}

finish_next_frame_render() {
  [ -n "$NEXT_RENDER_PID" ] || return 1
  wait "$NEXT_RENDER_PID" 2>/dev/null
  RENDER_STATUS=$?
  NEXT_RENDER_PID=""
  rm -f "$NEXT_RENDER_PID_FILE"
  RESULT_KIND=""
  RESULT_EPOCH=""
  RESULT_BATTERY=""
  RESULT_CHANGED_DIGITS=0
  [ -f "$NEXT_RENDER_RESULT" ] && \
    read RESULT_KIND RESULT_EPOCH RESULT_BATTERY RESULT_CHANGED_DIGITS < "$NEXT_RENDER_RESULT"
  rm -f "$NEXT_RENDER_RESULT"
  if [ "$RENDER_STATUS" -eq 0 ] && [ "$RESULT_EPOCH" = "$NEXT_FRAME_RENDER_EPOCH" ] && \
     [ "$RESULT_BATTERY" = "$NEXT_FRAME_BATTERY" ]; then
    case "$RESULT_KIND" in
      partial)
        is_uint "$RESULT_CHANGED_DIGITS" || RESULT_CHANGED_DIGITS=1
        NEXT_FRAME_KIND=partial
        NEXT_FRAME_CHANGED_DIGITS="$RESULT_CHANGED_DIGITS"
        ;;
      png)
        if [ ! -s "$NEXT_RENDER_WORK" ]; then
          RESULT_KIND=""
        else
          mv "$NEXT_RENDER_WORK" "$NEXT_FRAME"
          NEXT_FRAME_KIND=png
          NEXT_FRAME_CHANGED_DIGITS=0
        fi
        ;;
      *) RESULT_KIND="" ;;
    esac
    if [ -n "$RESULT_KIND" ]; then
      echo "$NEXT_FRAME_KIND $NEXT_FRAME_RENDER_EPOCH $NEXT_FRAME_BATTERY $NEXT_FRAME_CHANGED_DIGITS" > "$NEXT_FRAME_META"
      NEXT_FRAME_READY=1
      log_debug "next-minute frame ready: kind=$NEXT_FRAME_KIND target=$NEXT_FRAME_RENDER_EPOCH battery=$NEXT_FRAME_BATTERY"
      return 0
    fi
  fi

  rm -f "$NEXT_RENDER_WORK" "$NEXT_FRAME"
  NEXT_FRAME_READY=0
  NEXT_FRAME_KIND=""
  NEXT_FRAME_CHANGED_DIGITS=0
  log_message "next-minute renderer failed with status $RENDER_STATUS"
  return 1
}
prepare_next_minute() {
  BATTERY_OVERRIDE="${1:-}"
  NEXT_FRAME_READY=0
  NEXT_FRAME_KIND=""
  NEXT_FRAME_CHANGED_DIGITS=0
  if [ -e "$NEXT_FRAME" ] || [ -e "$NEXT_RENDER_RESULT" ] || [ -e "$NEXT_FRAME_META" ]; then
    rm -f "$NEXT_FRAME" "$NEXT_RENDER_RESULT" "$NEXT_FRAME_META"
  fi
  [ -n "$SYNC_PID" ] || start_next_frame_render "$BATTERY_OVERRIDE"
}

publish_key_event() {
  echo "$1" > "$KEY_EVENT_FILE.tmp"
  mv "$KEY_EVENT_FILE.tmp" "$KEY_EVENT_FILE"
}
watch_keys() {
  exec 8>&- 9<&- 2>/dev/null || true
  while [ ! -f "$EXIT_FILE" ]; do
    KEY=$(waitforkey)
    case "$KEY" in
      "193 1") publish_key_event orientation_prev ;;
      "104 1") publish_key_event orientation_next ;;
      "109 1") publish_key_event theme_toggle ;;
      "194 1") publish_key_event hour_toggle ;;
      "29 1") publish_key_event time_sync ;;
      "139 1") publish_key_event help_toggle ;;
      "158 1") publish_key_event force_refresh ;;
      "102 1") touch "$EXIT_FILE" ;;
      *" 1") publish_key_event activity ;;
    esac
  done
}
pause_briefly() {
  if run_sleep_ms_renderer 100; then
    return 0
  fi
  if command -v usleep >/dev/null 2>&1; then
    usleep 100000
  else
    sleep 0.1 2>/dev/null || sleep 1
  fi
}

refresh_battery_sample_after_hourly_full_refresh() {
  # CURRENT_FRAME_EPOCH is the frame just displayed. display_frame() performs
  # a full refresh whenever its minute field is 00, so this condition binds
  # the gas-gauge awake window to that same hourly refresh.
  DISPLAYED_MINUTE=$(((CURRENT_FRAME_EPOCH / 60) % 60))
  [ "$DISPLAYED_MINUTE" -eq 0 ] || return 1

  # Concurrently perform active NTP time sync (when its configured interval is
  # due) or a passive check while already awake for the battery sample.
  AUTO_SYNC_DUE=0
  AUTO_SYNC_NOW=$(scheduler_now 2>/dev/null)
  is_uint "$AUTO_SYNC_NOW" && [ "$AUTO_SYNC_NOW" -gt 0 ] || AUTO_SYNC_NOW=$(date +%s)
  if [ "$AUTO_TIME_SYNC_INTERVAL_HOURS" -gt 0 ] && [ -z "$SYNC_PID" ]; then
    COOLDOWN_ACTIVE=0
    if [ "$LAST_SYNC_EPOCH" -gt 0 ] && [ "$AUTO_SYNC_NOW" -ge "$LAST_SYNC_EPOCH" ] && \
       [ $((AUTO_SYNC_NOW - LAST_SYNC_EPOCH)) -lt 300 ]; then
      COOLDOWN_ACTIVE=1
    fi
    if [ "$COOLDOWN_ACTIVE" = "0" ]; then
      INTERVAL_DUE=0
      EFFECTIVE_SYNC_INTERVAL_HOURS="$AUTO_TIME_SYNC_INTERVAL_HOURS"
      is_uint "$DRIFT_CONVERGED_STREAK" || DRIFT_CONVERGED_STREAK=0
      is_uint "$WIFI_FAIL_STREAK" || WIFI_FAIL_STREAK=0
      is_uint "$LAST_AUTO_SYNC_ATTEMPT_EPOCH" || LAST_AUTO_SYNC_ATTEMPT_EPOCH=0
      SYNC_REF_EPOCH="$LAST_AUTO_SYNC_EPOCH"
      if [ "$WIFI_FAIL_STREAK" -gt 0 ] && [ "$LAST_AUTO_SYNC_ATTEMPT_EPOCH" -gt "$LAST_AUTO_SYNC_EPOCH" ]; then
        # Wi-Fi failed or timed out: back off progressively from the last attempt time
        # regardless of whether the crystal was converged, preventing nighttime RF battery drain.
        SYNC_REF_EPOCH="$LAST_AUTO_SYNC_ATTEMPT_EPOCH"
        if [ "$WIFI_FAIL_STREAK" -eq 1 ]; then
          EFFECTIVE_SYNC_INTERVAL_HOURS=1
        elif [ "$WIFI_FAIL_STREAK" -eq 2 ]; then
          EFFECTIVE_SYNC_INTERVAL_HOURS=2
        elif [ "$WIFI_FAIL_STREAK" -eq 3 ]; then
          EFFECTIVE_SYNC_INTERVAL_HOURS=3
        else
          EFFECTIVE_SYNC_INTERVAL_HOURS=4
        fi
      elif [ "$AUTO_DRIFT_CALIBRATION" = "1" ] && [ "$DRIFT_CONVERGED_STREAK" -lt 2 ]; then
        # Normal operation, unconverged: 1-hour intervals to rapidly lock crystal trim
        EFFECTIVE_SYNC_INTERVAL_HOURS=1
      else
        # Normal operation, converged: cruise at configured interval (capped to 2h)
        EFFECTIVE_SYNC_INTERVAL_HOURS="$AUTO_TIME_SYNC_INTERVAL_HOURS"
      fi
      # When Wi-Fi is healthy (WIFI_FAIL_STREAK == 0), cap maximum cruise window to 2 hours
      if [ "$WIFI_FAIL_STREAK" -eq 0 ] && [ "$EFFECTIVE_SYNC_INTERVAL_HOURS" -gt 2 ]; then
        EFFECTIVE_SYNC_INTERVAL_HOURS=2
      fi
      if [ "$SYNC_REF_EPOCH" -le 0 ] || [ "$EFFECTIVE_SYNC_INTERVAL_HOURS" -le 1 ]; then
        # First top-of-the-hour after startup, or unconverged/1h sync interval: always due at :00
        INTERVAL_DUE=1
      elif [ "$AUTO_SYNC_NOW" -lt "$SYNC_REF_EPOCH" ]; then
        INTERVAL_DUE=1
      else
        AUTO_SYNC_THRESHOLD_SECONDS=$(( EFFECTIVE_SYNC_INTERVAL_HOURS * 3600 - 300 ))
        [ "$AUTO_SYNC_THRESHOLD_SECONDS" -lt 1800 ] && AUTO_SYNC_THRESHOLD_SECONDS=1800
        if [ $((AUTO_SYNC_NOW - SYNC_REF_EPOCH)) -ge "$AUTO_SYNC_THRESHOLD_SECONDS" ]; then
          INTERVAL_DUE=1
        fi
      fi
      if [ "$INTERVAL_DUE" = "1" ]; then
        CURRENT_SYNC_VOLT=""
        [ -r "$RUNTIME_DIR/battery.volt" ] && read -r CURRENT_SYNC_VOLT < "$RUNTIME_DIR/battery.volt" 2>/dev/null || true
        is_uint "$CURRENT_SYNC_VOLT" || CURRENT_SYNC_VOLT=$(get_battery_voltage)
        LOW_BATT_SYNC_LIMIT=3550
        is_uint "${ADAPTIVE_PPM_TRIM#-}" || ADAPTIVE_PPM_TRIM=0
        if [ "$AUTO_DRIFT_CALIBRATION" = "1" ] && \
           { [ "$DRIFT_CONVERGED_STREAK" -ge 1 ] || [ "$ADAPTIVE_PPM_TRIM" -ne 0 ]; }; then
          LOW_BATT_SYNC_LIMIT=3600
        fi
        if is_uint "$CURRENT_SYNC_VOLT" && [ "$CURRENT_SYNC_VOLT" -lt "$LOW_BATT_SYNC_LIMIT" ]; then
          log_message "auto sync skipped: low battery (${CURRENT_SYNC_VOLT}mV < ${LOW_BATT_SYNC_LIMIT}mV)"
        else
          AUTO_SYNC_DUE=1
        fi
      fi
    fi
  fi
  if [ "$AUTO_SYNC_DUE" = "1" ]; then
    start_time_sync "auto"
  elif [ "$AUTO_TIME_CHECK_HOURLY" = "1" ] && [ -z "$SYNC_PID" ]; then
    CURRENT_SYNC_VOLT=""
    [ -r "$RUNTIME_DIR/battery.volt" ] && read -r CURRENT_SYNC_VOLT < "$RUNTIME_DIR/battery.volt" 2>/dev/null || true
    is_uint "$CURRENT_SYNC_VOLT" || CURRENT_SYNC_VOLT=$(get_battery_voltage)
    if is_uint "$CURRENT_SYNC_VOLT" && [ "$CURRENT_SYNC_VOLT" -lt 3550 ]; then
      log_message "auto time check skipped: low battery (${CURRENT_SYNC_VOLT}mV < 3550mV)"
    else
      start_time_sync "check_only"
    fi
  fi

  if [ "$BATTERY_REFRESH_SETTLE_SECONDS" -le 0 ]; then
    return 0
  fi

  REFRESH_AWAKE_START_CS=$(monotonic_centiseconds 2>/dev/null)
  is_uint "$REFRESH_AWAKE_START_CS" || return 1
  REFRESH_AWAKE_DEADLINE_CS=$((REFRESH_AWAKE_START_CS + BATTERY_REFRESH_SETTLE_SECONDS * 100))
  START_VOLT=$(get_battery_voltage)
  START_VOLT_MSG=""
  [ -n "$START_VOLT" ] && START_VOLT_MSG=" (${START_VOLT}mV)"
  log_message "battery refresh window started: settle=${BATTERY_REFRESH_SETTLE_SECONDS}s old=${CURRENT_FRAME_BATTERY}%$START_VOLT_MSG"

  while [ ! -f "$EXIT_FILE" ]; do
    if [ -f "$KEY_EVENT_FILE" ]; then
      log_message "battery refresh window interrupted by key event"
      return 1
    fi
    REFRESH_AWAKE_NOW_CS=$(monotonic_centiseconds 2>/dev/null)
    is_uint "$REFRESH_AWAKE_NOW_CS" || return 1

    [ "$REFRESH_AWAKE_NOW_CS" -ge "$REFRESH_AWAKE_DEADLINE_CS" ] && break
    sleep 1
  done

  [ -f "$EXIT_FILE" ] && return 1
  FRESH_BATTERY_VOLT=$(get_battery_voltage)
  FRESH_BATTERY_LEVEL=$(get_battery_level "$FRESH_BATTERY_VOLT")
  VOLT_MSG=""
  if [ -n "$FRESH_BATTERY_VOLT" ]; then
    VOLT_MSG=" (${FRESH_BATTERY_VOLT}mV)"
    echo "$FRESH_BATTERY_VOLT" > "$RUNTIME_DIR/battery.volt"
  fi
  log_message "battery refresh sample: old=$CURRENT_FRAME_BATTERY new=$FRESH_BATTERY_LEVEL$VOLT_MSG awake_uptime_cs=$REFRESH_AWAKE_START_CS"
  if [ "$FRESH_BATTERY_LEVEL" != "$CURRENT_FRAME_BATTERY" ]; then
    prepare_next_minute "$FRESH_BATTERY_LEVEL"
  fi
  return 0
}

try_rtc_suspend() {
  EXPECTED_WAKE_SYSTEM="$1"
  is_uint "$EXPECTED_WAKE_SYSTEM" || return 1
  [ "$EXPECTED_WAKE_SYSTEM" -gt 0 ] || return 1
  [ -r "$RTC_PATH" ] && [ -w "$RTC_PATH" ] && [ -w "$POWER_STATE_PATH" ] && \
    [ -r "$RTC_PMIC_EPOCH_PATH" ] || return 1
  if is_uint "$DISPLAY_SETTLE_DEADLINE_CS" && [ "$DISPLAY_SETTLE_DEADLINE_CS" -gt 0 ]; then
    sleep_until_monotonic_centiseconds "$DISPLAY_SETTLE_DEADLINE_CS" || true
    DISPLAY_SETTLE_DEADLINE_CS=""
  fi
  SUSPEND_START_SYSTEM=$(date +%s)
  is_uint "$SUSPEND_START_SYSTEM" || return 1
  SUSPEND_SECONDS=$((EXPECTED_WAKE_SYSTEM - SUSPEND_START_SYSTEM))
  # Short RTC alarms (< 5s) are unreliable on K4NT; stay awake instead.
  [ "$SUSPEND_SECONDS" -ge 5 ] || return 1
  RTC_STATE=""
  read -r RTC_STATE < "$RTC_PATH" 2>/dev/null || return 1
  [ "$RTC_STATE" = "0" ] || return 1

  # Set hardware alarm countdown to exact planned suspend duration
  RTC_ALARM_SECONDS="$SUSPEND_SECONDS"
  echo -n "$RTC_ALARM_SECONDS" > "$RTC_PATH" 2>/dev/null || return 1
  RTC_WOKE_EARLY=0
  RTC_RESUME_LATENESS_SECONDS=0
  if [ "$DEBUG_LOG" = "1" ]; then
    SUSPEND_START_PMIC=$(read_pmic_epoch 2>/dev/null)
    log_debug "RTC suspend: planned_wake_system=$EXPECTED_WAKE_SYSTEM current_system=$SUSPEND_START_SYSTEM delay=$SUSPEND_SECONDS rtc_alarm=$RTC_ALARM_SECONDS pmic=${SUSPEND_START_PMIC:-unknown} display_clock=$NEXT_DISPLAY_CLOCK"
  fi
  echo mem > "$POWER_STATE_PATH" 2>> "$LOG_FILE"
  SUSPEND_RAW_STATUS=$?
  RESUME_SYSTEM=$(date +%s)
  # BusyBox 1.7.2 echo returns fflush(stdout), i.e. -1, when the kernel
  # rejects the write (suspend aborted by a busy driver). ash treats
  # `return -1` as a fatal error that terminates the whole clock, so
  # normalize to a plain 0..255 status before it can reach `return`.
  SUSPEND_STATUS="$SUSPEND_RAW_STATUS"
  case "$SUSPEND_STATUS" in ''|*[!0-9]*) SUSPEND_STATUS=1 ;; esac
  [ "$SUSPEND_STATUS" -gt 255 ] && SUSPEND_STATUS=1
  if [ "$SUSPEND_STATUS" -ne 0 ]; then
    # The alarm stays armed after a rejected suspend; disarm it so the next
    # attempt is not blocked by the RTC_STATE check.
    echo -n 0 > "$RTC_PATH" 2>/dev/null || true
    if [ "$RTC_FAILURE_LOGGED" = "0" ]; then
      log_message "RTC suspend rejected: echo mem status=${SUSPEND_RAW_STATUS} start=$SUSPEND_START_SYSTEM resume=${RESUME_SYSTEM:-unknown} planned_wake=$EXPECTED_WAKE_SYSTEM"
    fi
    return "$SUSPEND_STATUS"
  fi
  if is_uint "$RESUME_SYSTEM" && [ "$RESUME_SYSTEM" -gt 0 ]; then
    RTC_RESUME_LATENESS_SECONDS=$((RESUME_SYSTEM - EXPECTED_WAKE_SYSTEM))
    if [ $((RESUME_SYSTEM + 1)) -lt "$EXPECTED_WAKE_SYSTEM" ]; then
      RTC_WOKE_EARLY=1
    fi

    # Calculate exact drift accrued during actual sleep time and set back system clock
    ACTUAL_SLEPT_SECONDS=$((RESUME_SYSTEM - SUSPEND_START_SYSTEM))
    if [ "$ACTUAL_SLEPT_SECONDS" -gt 0 ]; then
      is_uint "$ACCUMULATED_SLEPT_SECONDS" || ACCUMULATED_SLEPT_SECONDS=0
      ACCUMULATED_SLEPT_SECONDS=$((ACCUMULATED_SLEPT_SECONDS + ACTUAL_SLEPT_SECONDS))
      echo "$ACCUMULATED_SLEPT_SECONDS" > "$RUNTIME_DIR/accumulated_slept" 2>/dev/null || true
      if [ "$RTC_WOKE_EARLY" = "0" ] && [ "$ACTUAL_SLEPT_SECONDS" -ge 40 ]; then
        record_rtc_resume_lateness "$RTC_RESUME_LATENESS_SECONDS"
      fi
    fi
    CURRENT_VOLT=""
    [ -r "$RUNTIME_DIR/battery.volt" ] && read -r CURRENT_VOLT < "$RUNTIME_DIR/battery.volt" 2>/dev/null || true
    if [ -r "$RUNTIME_DIR/adaptive_ppm.trim" ]; then
      TRIM_VAL=""
      read -r TRIM_VAL < "$RUNTIME_DIR/adaptive_ppm.trim" 2>/dev/null || true
      is_uint "${TRIM_VAL#-}" && ADAPTIVE_PPM_TRIM="$TRIM_VAL"
    fi
    compute_effective_ppm "$CURRENT_VOLT" "$RTC_DRIFT_COMPENSATION_PPM" "$ADAPTIVE_PPM_TRIM" 0
    BASE_EFF_PPM="$EFF_PPM"
    compute_effective_ppm "$CURRENT_VOLT" "$RTC_DRIFT_COMPENSATION_PPM" "$ADAPTIVE_PPM_TRIM" "$RTC_LATE_FF_PPM"
    EFFECTIVE_PPM="$EFF_PPM"
    APPLIED_FF_PPM=$((EFFECTIVE_PPM - BASE_EFF_PPM))
    if [ "$ACTUAL_SLEPT_SECONDS" -gt 0 ] && [ "$APPLIED_FF_PPM" -ne 0 ]; then
      is_uint "${ACCUMULATED_FF_MS#-}" || ACCUMULATED_FF_MS=0
      is_uint "${ACCUMULATED_FF_REM#-}" || ACCUMULATED_FF_REM=0
      FF_ADD_NUM=$((APPLIED_FF_PPM * ACTUAL_SLEPT_SECONDS + ACCUMULATED_FF_REM))
      ACCUMULATED_FF_MS=$((ACCUMULATED_FF_MS + FF_ADD_NUM / 1000))
      ACCUMULATED_FF_REM=$((FF_ADD_NUM % 1000))
    fi
    if [ "$ACTUAL_SLEPT_SECONDS" -gt 0 ] && calc_drift_adjustment "$ACTUAL_SLEPT_SECONDS" "$EFFECTIVE_PPM"; then
      if [ "$DRIFT_ADJUST_SECONDS" -lt 0 ]; then
        adjust_system_time "$DRIFT_ADJUST_SECONDS"
        log_message "drift clock adjust: setback ${DRIFT_ADJUST_SECONDS#-}s (ppm=$EFFECTIVE_PPM, slept=${ACTUAL_SLEPT_SECONDS}s, rem=${DRIFT_REMAINDER_MS}ms)"
      elif [ "$DRIFT_ADJUST_SECONDS" -gt 0 ]; then
        adjust_system_time "$DRIFT_ADJUST_SECONDS"
        log_message "drift clock adjust: forward ${DRIFT_ADJUST_SECONDS}s (ppm=$EFFECTIVE_PPM, slept=${ACTUAL_SLEPT_SECONDS}s, rem=${DRIFT_REMAINDER_MS}ms)"
      fi
      if [ "$DRIFT_ADJUST_SECONDS" -ne 0 ]; then
        REFRESH_BOUNDARY_UPTIME_CS=""
        REFRESH_PLANNED_START_UPTIME_CS=""
      fi
    fi
  fi
  if [ "$DEBUG_LOG" = "1" ]; then
    RESUME_PMIC=$(read_pmic_epoch 2>/dev/null)
    log_debug "RTC resume: planned_wake_system=$EXPECTED_WAKE_SYSTEM actual_system=$RESUME_SYSTEM lateness=$RTC_RESUME_LATENESS_SECONDS pmic=${RESUME_PMIC:-unknown} early=$RTC_WOKE_EARLY status=$SUSPEND_STATUS"
  fi
  return "$SUSPEND_STATUS"
}
sync_finished() {
  [ -f "$SYNC_RESULT_FILE" ] && return 0
  [ -n "$SYNC_PID" ] && ! kill -0 "$SYNC_PID" 2>/dev/null
}

wait_for_event_or_minute() {
  WAIT_REASON=""
  KEY_ACTION=""

  while [ ! -f "$EXIT_FILE" ]; do
    if [ -f "$KEY_EVENT_FILE" ]; then
      KEY_ACTION=""
      read -r KEY_ACTION < "$KEY_EVENT_FILE" 2>/dev/null || true
      rm -f "$KEY_EVENT_FILE"
      WAIT_REASON="key"
      return
    fi

    if sync_finished; then
      WAIT_REASON="sync"
      return
    fi
    if next_render_finished; then
      WAIT_REASON="render"
      return
    fi

    NOW_CLOCK=$(scheduler_now 2>/dev/null)
    if ! is_uint "$NOW_CLOCK" || [ "$NOW_CLOCK" -le 0 ]; then
      NOW_CLOCK=$(date +%s)
    fi
    CLOCK_LATENESS=$((NOW_CLOCK - NEXT_DISPLAY_CLOCK))
    if [ "$CLOCK_LATENESS" -ge 60 ]; then
      cancel_next_frame_render
      # Re-anchor to the minute that is actually on the wall clock. Advancing
      # by a count of missed minutes can select the following minute instead.
      NEXT_FRAME_EPOCH=$(minute_epoch "$NOW_CLOCK")
      NEXT_DISPLAY_CLOCK="$NEXT_FRAME_EPOCH"
      log_message "virtual clock catch-up: now=$NOW_CLOCK next_target=$NEXT_FRAME_EPOCH next_display_clock=$NEXT_DISPLAY_CLOCK"
      continue
    fi
    REFRESH_LEAD_SECONDS="$RTC_WAKE_LEAD_SECONDS"
    [ "$RENDER_SERVER_READY" = "1" ] || REFRESH_LEAD_SECONDS=1
    REFRESH_REFERENCE_CLOCK=$((NEXT_DISPLAY_CLOCK - REFRESH_LEAD_SECONDS))
    if [ "$NOW_CLOCK" -ge "$REFRESH_REFERENCE_CLOCK" ]; then
      if next_render_in_progress; then
        finish_next_frame_render || true
      fi
      prepare_refresh_release "$NOW_CLOCK" || true
      if [ "$DEBUG_LOG" = "1" ]; then
        REFRESH_ACTUAL_CLOCK=$(scheduler_now 2>/dev/null)
        log_debug "refresh release: target=$NEXT_FRAME_EPOCH display_clock=$NEXT_DISPLAY_CLOCK profile=$REFRESH_PROFILE_KIND estimate_ms=$REFRESH_DURATION_MS actual_clock=${REFRESH_ACTUAL_CLOCK:-unknown} uptime=$(monotonic_stamp)"
      fi
      WAIT_REASON="minute"
      return
    fi
    IDLE_DEADLINE=$((LAST_INTERACTION_CLOCK + IDLE_SUSPEND_SECONDS))
    WAKE_CLOCK=$((NEXT_DISPLAY_CLOCK - RTC_WAKE_LEAD_SECONDS))
    # Match try_rtc_suspend's >= 5s minimum alarm requirement (WAKE_CLOCK - NOW_CLOCK >= 5).
    LATEST_SUSPEND_CLOCK=$((WAKE_CLOCK - 4))
    if [ -z "$SYNC_PID" ] && ! next_render_in_progress && \
       [ "$NOW_CLOCK" -ge "$IDLE_DEADLINE" ] && \
       [ "$NOW_CLOCK" -lt "$LATEST_SUSPEND_CLOCK" ]; then
      if try_rtc_suspend "$WAKE_CLOCK"; then
        RTC_FAILURE_LOGGED=0
        if [ "$RTC_WOKE_EARLY" = "1" ]; then
          # Give waitforkey time to publish a physical key that caused wake-up.
          pause_briefly
          if [ -f "$KEY_EVENT_FILE" ]; then
            EARLY_WAKE_COUNT_IN_MINUTE=0
            LAST_INTERACTION_CLOCK="$RESUME_SYSTEM"
            log_message "early hardware wake; awake interval restarted for ${IDLE_SUSPEND_SECONDS}s"
          else
            is_uint "$EARLY_WAKE_COUNT_IN_MINUTE" || EARLY_WAKE_COUNT_IN_MINUTE=0
            EARLY_WAKE_COUNT_IN_MINUTE=$((EARLY_WAKE_COUNT_IN_MINUTE + 1))
            if [ "$EARLY_WAKE_COUNT_IN_MINUTE" -le 1 ]; then
              # Non-key hardware interrupt (e.g. single PMIC threshold):
              # pause briefly (2s) instead of holding the CPU awake for 15s.
              LAST_INTERACTION_CLOCK=$((RESUME_SYSTEM - IDLE_SUSPEND_SECONDS + 2))
              log_message "early hardware wake (non-key); re-suspending after 2s settle"
            else
              # Repeated non-key interrupt in the same minute (e.g. persistent
              # low-battery PMIC alarm): hold awake for IDLE_SUSPEND_SECONDS to
              # prevent rapid suspend/resume thrashing.
              LAST_INTERACTION_CLOCK="$RESUME_SYSTEM"
              log_message "repeated early hardware wake (non-key #${EARLY_WAKE_COUNT_IN_MINUTE}); holding awake for ${IDLE_SUSPEND_SECONDS}s"
            fi
          fi
        fi
        continue
      fi
      if [ "$RTC_FAILURE_LOGGED" = "0" ]; then
        log_message "RTC suspend unavailable; continuing awake"
        RTC_FAILURE_LOGGED=1
      fi
      sleep 1
      continue
    fi
    if [ "$NOW_CLOCK" -ge $((NEXT_DISPLAY_CLOCK - RTC_WAKE_LEAD_SECONDS)) ]; then
      sleep_ms 20
    else
      pause_briefly
    fi
  done
  WAIT_REASON="exit"
}
handle_key_action() {
  SETTINGS_CHANGED=0
  case "$1" in
    orientation_prev)
      case "$ORIENTATION" in
        portrait) ORIENTATION=landscape_left ;;
        landscape_right) ORIENTATION=portrait ;;
        portrait_down) ORIENTATION=landscape_right ;;
        *) ORIENTATION=portrait_down ;;
      esac
      SETTINGS_CHANGED=1
      ;;
    orientation_next)
      case "$ORIENTATION" in
        portrait) ORIENTATION=landscape_right ;;
        landscape_right) ORIENTATION=portrait_down ;;
        portrait_down) ORIENTATION=landscape_left ;;
        *) ORIENTATION=portrait ;;
      esac
      SETTINGS_CHANGED=1
      ;;
    theme_toggle)
      [ "$THEME" = "light" ] && THEME=dark || THEME=light
      SETTINGS_CHANGED=1
      ;;
    hour_toggle)
      [ "$HOUR_MODE" = "24" ] && HOUR_MODE=12 || HOUR_MODE=24
      SETTINGS_CHANGED=1
      ;;
    help_toggle)
      [ "$HELP_VISIBLE" = "1" ] && HELP_VISIBLE=0 || HELP_VISIBLE=1
      ;;
    time_sync) return 2 ;;
    force_refresh) return 3 ;;
    activity) return 4 ;;
    *) return 1 ;;
  esac
  [ "$SETTINGS_CHANGED" = "1" ] && save_settings
  return 0
}
start_time_sync() {
  SYNC_REASON="${1:-manual}"
  [ -n "$SYNC_PID" ] && return 1
  rm -f "$SYNC_RESULT_FILE" "$SYNC_RESULT_TMP" "$SYNC_PID_FILE"
  flush_log_buffer
  log_message "$SYNC_REASON time synchronization requested"
  flush_log_buffer
  (
    exec 8>&- 9<&- 2>/dev/null || true
    LOG_BUFFER_ACTIVE=0
    trap 'wifi_set_enabled 0; exit 143' 1 2 15
    if time_sync_now "$SYNC_REASON"; then
      echo success > "$SYNC_RESULT_TMP"
    else
      echo failure > "$SYNC_RESULT_TMP"
    fi
    mv "$SYNC_RESULT_TMP" "$SYNC_RESULT_FILE"
  ) &
  SYNC_PID=$!
  echo "$SYNC_PID" > "$SYNC_PID_FILE"
  return 0
}
finish_time_sync() {
  SYNC_STATUS=failure
  [ -f "$SYNC_RESULT_FILE" ] && read -r SYNC_STATUS < "$SYNC_RESULT_FILE" 2>/dev/null || true
  [ -n "$SYNC_PID" ] && wait "$SYNC_PID" 2>/dev/null
  SYNC_PID=""
  rm -f "$SYNC_PID_FILE" "$SYNC_RESULT_FILE" "$SYNC_RESULT_TMP"
  wifi_set_enabled 0
  # Let wifid finish powering the radio down before the next suspend;
  # suspending while the SDIO driver is still busy can make the kernel
  # reject `echo mem`. Reuses the generic no-suspend-before deadline.
  WIFI_SETTLE_NOW_CS=$(monotonic_centiseconds 2>/dev/null) || WIFI_SETTLE_NOW_CS=""
  if is_uint "$WIFI_SETTLE_NOW_CS"; then
    WIFI_SETTLE_DEADLINE_CS=$((WIFI_SETTLE_NOW_CS + 300))
    if ! is_uint "$DISPLAY_SETTLE_DEADLINE_CS" || \
       [ "$DISPLAY_SETTLE_DEADLINE_CS" -lt "$WIFI_SETTLE_DEADLINE_CS" ]; then
      DISPLAY_SETTLE_DEADLINE_CS="$WIFI_SETTLE_DEADLINE_CS"
    fi
  fi
  [ "$SYNC_STATUS" = "success" ]
}

should_keep_displayed_frame_after_sync() {
  SYNC_CHECK_NOW="$1"
  [ "$SYNC_REASON" != "manual" ] || return 1
  is_uint "$SYNC_CHECK_NOW" && is_uint "$CURRENT_FRAME_EPOCH" || return 1
  SYNC_CHECK_MIN=$(minute_epoch "$SYNC_CHECK_NOW")
  if [ "$SYNC_CHECK_MIN" = "$CURRENT_FRAME_EPOCH" ]; then
    return 0
  fi
  # If SNTP stepped the clock backward into the final 45s of the previous
  # minute right after the top-of-the-hour full refresh (e.g. :00:09 -> :59:41),
  # keep the already-displayed :00 frame on screen instead of flashing back to
  # :59 and re-flashing :00 a few seconds later.
  SYNC_AHEAD_SECONDS=$((CURRENT_FRAME_EPOCH - SYNC_CHECK_NOW))
  if [ "$SYNC_AHEAD_SECONDS" -ge 1 ] && [ "$SYNC_AHEAD_SECONDS" -le 45 ]; then
    return 0
  fi
  return 1
}

publish_minute_frame() {
  if next_render_finished; then
    finish_next_frame_render
  fi
  META_KIND=""
  META_EPOCH=""
  META_BATTERY=""
  META_CHANGED_DIGITS=0
  [ -f "$NEXT_FRAME_META" ] && read META_KIND META_EPOCH META_BATTERY META_CHANGED_DIGITS < "$NEXT_FRAME_META"
  if [ "$NEXT_FRAME_READY" = "1" ] && [ "$META_EPOCH" = "$NEXT_FRAME_EPOCH" ] && \
     is_uint "$META_BATTERY"; then
    case "$META_KIND" in
      partial)
        NEXT_FRAME_CHANGED_DIGITS="$META_CHANGED_DIGITS"
        if display_partial_frame "$META_EPOCH"; then
          rm -f "$NEXT_FRAME_META"
          CURRENT_FRAME_BATTERY="$META_BATTERY"
          NEXT_FRAME_READY=0
          NEXT_FRAME_KIND=""
          return 0
        fi
        log_message "partial display failed; rendering full PNG fallback"
        touch "$PARTIAL_DISABLED_FILE"
        BATTERY_LEVEL="$META_BATTERY"
        CURRENT_FRAME_BATTERY="$META_BATTERY"
        if render_frame "$META_EPOCH" "$CURRENT_FRAME"; then
          display_frame "$CURRENT_FRAME" 0 "$META_EPOCH" "$META_BATTERY"
          rm -f "$NEXT_FRAME_META"
          NEXT_FRAME_READY=0
          NEXT_FRAME_KIND=""
          return 0
        fi
        ;;
      png)
        if [ -s "$NEXT_FRAME" ]; then
          display_frame "$NEXT_FRAME" 0 "$META_EPOCH" "$META_BATTERY"
          mv "$NEXT_FRAME" "$CURRENT_FRAME"
          rm -f "$NEXT_FRAME_META"
          CURRENT_FRAME_BATTERY="$META_BATTERY"
          NEXT_FRAME_READY=0
          NEXT_FRAME_KIND=""
          return 0
        fi
        ;;
    esac
  fi
  log_message "next-minute frame rejected: expected_target=$NEXT_FRAME_EPOCH ready=$NEXT_FRAME_READY kind=${META_KIND:-missing} meta_target=${META_EPOCH:-missing} meta_battery=${META_BATTERY:-missing}"
  cancel_next_frame_render
  if is_uint "$CURRENT_FRAME_BATTERY" && [ "$CURRENT_FRAME_BATTERY" -gt 0 ]; then
    BATTERY_LEVEL="$CURRENT_FRAME_BATTERY"
  else
    BATTERY_LEVEL=$(get_battery_level)
    CURRENT_FRAME_BATTERY="$BATTERY_LEVEL"
  fi
  log_message "next-minute frame missing or stale; rendering target=$NEXT_FRAME_EPOCH battery=$CURRENT_FRAME_BATTERY"
  if render_frame "$NEXT_FRAME_EPOCH" "$CURRENT_FRAME"; then
    display_frame "$CURRENT_FRAME" 0 "$NEXT_FRAME_EPOCH" "$CURRENT_FRAME_BATTERY"
    return 0
  fi
  return 1
}
main() {
  STARTUP_ORIG_PWD=$(pwd 2>/dev/null) || STARTUP_ORIG_PWD="unknown"
  STARTUP_ORIG_ENV=$(env 2>/dev/null) || STARTUP_ORIG_ENV=""
  sanitize_process_environment
  mkdir -p "$RUNTIME_DIR" "$LOG_DIR"
  restore_normal_priority
  rm -f "$EXIT_FILE" "$KEY_EVENT_FILE" "$KEY_EVENT_FILE.tmp" \
    "$CURRENT_FRAME" "$NEXT_FRAME" "$NEXT_RENDER_WORK" "$NEXT_RENDER_RESULT" \
    "$NEXT_FRAME_META" \
    "$KEY_PID_FILE" "$NEXT_RENDER_PID_FILE" "$SYNC_PID_FILE" \
    "$SYNC_RESULT_FILE" "$SYNC_RESULT_TMP" "$RENDER_SERVER_PID_FILE" \
    "$AUTO_SYNC_RESULT_FILE" "$AUTO_SYNC_RESULT_TMP" "$LOG_BUFFER_FILE" \
    "$RENDER_REQUEST_FIFO" "$RENDER_REPLY_FIFO" "$PARTIAL_DISABLED_FILE" \
    "$RUNTIME_DIR/accumulated_slept" "$RUNTIME_DIR"/render-status-*
  load_settings
  restore_persistent_adaptive_trim
  start_new_session_log
  log_message "startup: active settings: ppm=$RTC_DRIFT_COMPENSATION_PPM auto_check=$AUTO_TIME_CHECK_HOURLY auto_sync_interval=$AUTO_TIME_SYNC_INTERVAL_HOURS sync_timeout=${TIME_SYNC_TIMEOUT}s idle_suspend=${IDLE_SUSPEND_SECONDS}s wake_lead=${RTC_WAKE_LEAD_SECONDS}s partial_ms=${PARTIAL_REFRESH_DURATION_MS} full_ms=${FULL_REFRESH_DURATION_MS} settle=${BATTERY_REFRESH_SETTLE_SECONDS}s auto_drift=$AUTO_DRIFT_CALIBRATION trim=${ADAPTIVE_PPM_TRIM}ppm"
  ORIGINAL_WIFI_STATE=$(wifi_get_enabled)
  case "$ORIGINAL_WIFI_STATE" in 0|1) ;; *) ORIGINAL_WIFI_STATE="" ;; esac
  log_message "startup: original Wi-Fi state=${ORIGINAL_WIFI_STATE:-unknown}"

  log_message "startup time synchronization requested"
  if time_sync_now; then
    log_message "startup time synchronization succeeded"
    LAST_SYNC_EPOCH=$(date +%s)
    LAST_AUTO_SYNC_EPOCH=0
    LAST_AUTO_SYNC_ATTEMPT_EPOCH=0
    WIFI_FAIL_STREAK=0
    update_adaptive_drift_trim
  else
    log_message "startup time synchronization failed; continuing with system time"
    LAST_SYNC_EPOCH=0
    LAST_AUTO_SYNC_EPOCH=0
    LAST_AUTO_SYNC_ATTEMPT_EPOCH=0
    WIFI_FAIL_STREAK=0
  fi
  # time_sync_now normally turns Wi-Fi off itself. Enforce the requested
  # post-sync state on every success and failure path.
  wifi_set_enabled 0
  initialize_virtual_clock
  start_render_server || log_message "using one-shot renderer for this session"

  # Validate the first frame before hiding the Kindle UI.
  if ! render_current_frame; then
    return 1
  fi
  STARTUP_VOLT=$(get_battery_voltage)
  STARTUP_VOLT_MSG=""
  if [ -n "$STARTUP_VOLT" ]; then
    STARTUP_VOLT_MSG=" (${STARTUP_VOLT}mV)"
    echo "$STARTUP_VOLT" > "$RUNTIME_DIR/battery.volt"
  fi
  log_message "startup battery: level=${CURRENT_FRAME_BATTERY}%$STARTUP_VOLT_MSG"
  /etc/init.d/framework stop >/dev/null 2>&1
  sanitize_runtime_environment
  UI_STOPPED=1
  /usr/bin/lipc-set-prop com.lab126.powerd preventScreenSaver 1 >/dev/null 2>&1
  watch_keys &
  KEY_PID=$!
  echo "$KEY_PID" > "$KEY_PID_FILE"
  display_frame "$CURRENT_FRAME" 1 "$CURRENT_FRAME_EPOCH" "$CURRENT_FRAME_BATTERY"
  LAST_INTERACTION_CLOCK=$(scheduler_now 2>/dev/null)
  if ! is_uint "$LAST_INTERACTION_CLOCK"; then
    CLOCK_SOURCE=system
    LAST_INTERACTION_CLOCK=$(date +%s)
    NEXT_DISPLAY_CLOCK="$NEXT_FRAME_EPOCH"
  fi
  prepare_next_minute
  flush_log_buffer
  LOG_BUFFER_ACTIVE=1

  while [ ! -f "$EXIT_FILE" ]; do
    wait_for_event_or_minute "$NEXT_FRAME_EPOCH"
    [ -f "$EXIT_FILE" ] && break
    case "$WAIT_REASON" in
      key)
        EARLY_WAKE_COUNT_IN_MINUTE=0
        log_message "key event: $KEY_ACTION"
        LAST_INTERACTION_CLOCK=$(scheduler_now 2>/dev/null)
        is_uint "$LAST_INTERACTION_CLOCK" || LAST_INTERACTION_CLOCK=$(date +%s)
        handle_key_action "$KEY_ACTION"
        KEY_STATUS=$?
        if [ "$KEY_STATUS" -eq 2 ]; then
          WIFI_FAIL_STREAK=0
          cancel_next_frame_render
          start_time_sync
        elif [ "$KEY_STATUS" -eq 3 ]; then
          cancel_next_frame_render
          if render_current_frame; then
            display_frame "$CURRENT_FRAME" 1 "$CURRENT_FRAME_EPOCH" "$CURRENT_FRAME_BATTERY"
          fi
          prepare_next_minute
        elif [ "$KEY_STATUS" -eq 0 ]; then
          cancel_next_frame_render
          if render_current_frame; then
            display_frame "$CURRENT_FRAME" 0 "$CURRENT_FRAME_EPOCH" "$CURRENT_FRAME_BATTERY"
          fi
          prepare_next_minute
        fi
        flush_log_buffer
        ;;
      render)
        finish_next_frame_render
        ;;
      sync)
        if finish_time_sync; then
          log_message "$SYNC_REASON time synchronization succeeded"
          LAST_SYNC_EPOCH=$(date +%s)
          if [ "$SYNC_REASON" = "auto" ]; then
            LAST_AUTO_SYNC_EPOCH="$LAST_SYNC_EPOCH"
            LAST_AUTO_SYNC_ATTEMPT_EPOCH="$LAST_SYNC_EPOCH"
          fi
          WIFI_FAIL_STREAK=0
          update_adaptive_drift_trim

          SYSTEM_NOW=$(date +%s)
          if should_keep_displayed_frame_after_sync "$SYSTEM_NOW"; then
            # Current minute (or upcoming minute within 45s after a backward SNTP step)
            # is already on screen and this was an automatic sync or check.
            # Align virtual schedule and perform the post-sync full refresh to clear ghosting.
            NEXT_FRAME_EPOCH=$((CURRENT_FRAME_EPOCH + 60))
            NEXT_DISPLAY_CLOCK="$NEXT_FRAME_EPOCH"
            DRIFT_REMAINDER_MS=0
            REFRESH_BOUNDARY_UPTIME_CS=""
            REFRESH_PLANNED_START_UPTIME_CS=""
            log_message "virtual clock aligned: system=$SYSTEM_NOW current=$CURRENT_FRAME_EPOCH next=$NEXT_FRAME_EPOCH source=system display_clock=$NEXT_DISPLAY_CLOCK"
            if [ "$SYNC_REASON" = "auto" ]; then
              cancel_next_frame_render
              if render_current_frame; then
                display_frame "$CURRENT_FRAME" 1 "$CURRENT_FRAME_EPOCH" "$CURRENT_FRAME_BATTERY"
              fi
            fi
            prepare_next_minute
          else
            cancel_next_frame_render
            initialize_virtual_clock
            if render_current_frame; then
              display_frame "$CURRENT_FRAME" 1 "$CURRENT_FRAME_EPOCH" "$CURRENT_FRAME_BATTERY"
            fi
            LAST_INTERACTION_CLOCK=$(scheduler_now 2>/dev/null)
            is_uint "$LAST_INTERACTION_CLOCK" || LAST_INTERACTION_CLOCK=$(date +%s)
            prepare_next_minute
          fi
        else
          log_message "$SYNC_REASON time synchronization failed"
          if [ "$SYNC_REASON" = "auto" ]; then
            LAST_AUTO_SYNC_ATTEMPT_EPOCH=$(date +%s)
            is_uint "$WIFI_FAIL_STREAK" || WIFI_FAIL_STREAK=0
            WIFI_FAIL_STREAK=$((WIFI_FAIL_STREAK + 1))
          elif [ "$SYNC_REASON" = "manual" ]; then
            prepare_next_minute
          fi
        fi
        flush_log_buffer
        ;;
      minute)
        publish_minute_frame
        advance_virtual_clock
        if [ $(((CURRENT_FRAME_EPOCH / 60) % 60)) -eq 0 ]; then
          flush_log_buffer
          if truncate_log_if_oversize "$LOG_FILE" "$LOG_MAX_BYTES"; then
            log_message "log truncated at ${LOG_MAX_BYTES} bytes"
            flush_log_buffer
          fi
        fi
        prepare_next_minute
        refresh_battery_sample_after_hourly_full_refresh || true
        if [ $(((CURRENT_FRAME_EPOCH / 60) % 60)) -eq 0 ]; then
          flush_log_buffer
        fi
        ;;
    esac
  done
}
if [ "$1" != "--run" ]; then
  mkdir -p "$LOG_DIR"
  truncate_log_if_oversize "$LAUNCHER_LOG" "$LAUNCHER_LOG_MAX_BYTES"
  "$0" --run >> "$LAUNCHER_LOG" 2>&1 &
  exit 0
fi

mkdir -p "$RUNTIME_DIR" "$LOG_DIR"
if [ -f "$PID_FILE" ]; then
  OLD_PID=$(cat "$PID_FILE" 2>/dev/null)
  if [ -n "$OLD_PID" ] && kill -0 "$OLD_PID" 2>/dev/null; then
    exit 0
  fi
fi

echo $$ > "$PID_FILE"
trap cleanup 0 1 2 15
main
