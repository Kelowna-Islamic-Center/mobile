#!/bin/bash
# Tests the alerts on a running simulated watch: run.sh app-debug.apk [results folder]
# Prints PASS, FAIL or INFO lines. INFO is what the watch does and the app can't change.
# Changes the watch's settings and the app's data, so never run it on a real watch.
set -uo pipefail

APK=$1
OUT=${2:-$(dirname "$0")/../app/build/watch-test}
APP=com.kelownamasjid.kelowna_islamic_center.wear
MAIN=$APP/com.kelownamasjid.wear.ui.MainActivity
FILES=/data/user_de/0/$APP/shared_prefs
TOOLS=$(dirname "$0")/tools.py
MAX_DELAY=30
FAILED=0
CASE=setup
mkdir -p "$OUT"
: > "$OUT/summary.txt"

say() {
  printf '%-4s [%s] %s\n' "$1" "$CASE" "$2" | tee -a "$OUT/summary.txt"
  if [ "$1" = FAIL ]; then FAILED=1; fi
}
# check TEXT COMMAND...
check() {
  local text=$1
  shift
  if "$@"; then say PASS "$text"; else say FAIL "$text"; fi
}

# No pipes on the watch itself and a time limit, because adb can hang while the watch restarts
adbt() { timeout 90 adb "$@" < /dev/null; }
watch() { adbt shell "$@" 2> /dev/null | tr -d '\r'; }
as_app() { watch "run-as $APP $*"; }
put() { timeout 30 adb shell "run-as $APP sh -c 'mkdir -p $FILES; cat > $FILES/$1.xml'"; }
has() { grep -qE -- "$1" <<< "$2"; }
clock() { watch date +%s; }

top_activity() { watch dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity|ResumedActivity:' | sed -n 1p | grep -oE '[A-Za-z0-9_.]+/[A-Za-z0-9_.$]+' ; }
wakefulness() { watch dumpsys power | sed -n 's/^ *mWakefulness=//p' | sed -n 1p; }
alarms() { watch dumpsys alarm | grep -cE "Alarm\{.*$APP"; }
is_running() { has 'ServiceRecord.*AlertService' "$(watch dumpsys activity services "$APP")"; }
is_awake() { [ "$(wakefulness)" = Awake ]; }
is_asleep() { local now; now=$(wakefulness); [ -n "$now" ] && [ "$now" != Awake ]; }
shows() { has "$1" "$(top_activity)"; }
no_alert_screen() { ! shows AlertActivity; }
has_alarms() { [ "$(alarms)" -gt 0 ]; }
is_stopped() { ! is_running; }
# The player of the app that is started and uses the alarm volume
plays() { has "$APP_UID/.*state:started.*USAGE_ALARM" "$(watch dumpsys audio)"; }
is_silent() { ! plays; }

# until_true SECONDS COMMAND...
until_true() {
  local end=$((SECONDS + $1))
  shift
  while ! "$@"; do
    if [ $SECONDS -ge $end ]; then return 1; fi
    sleep 1
  done
}

screenshot() {
  local file=$OUT/$1.png
  adbt exec-out screencap -p > "$file" 2> /dev/null
  if ! python3 "$TOOLS" small-png "$file" "$file.small"; then return; fi
  # In the log too, to look at it without downloading anything
  echo "@@PNG $1"
  base64 -w 1000 "$file.small"
  echo "@@END"
  rm "$file.small"
}

wait_for_boot() {
  adbt wait-for-device
  until_true 420 booted
}
boot_id() { watch cat /proc/sys/kernel/random/boot_id; }
has_restarted() { local id; id=$(boot_id); [ -n "$id" ] && [ "$id" != "$1" ]; }
booted() { [ "$(watch getprop sys.boot_completed)" = 1 ]; }

begin() {
  CASE=$1
  echo "::group::$1"
  adbt logcat -b main,system,crash -c 2> /dev/null
}

save_log() { timeout 90 adb logcat -b main,system,crash -d -v threadtime < /dev/null > "$OUT/$CASE$1.log" 2> /dev/null; }

end() {
  save_log ""
  local crashes
  crashes=$(cat "$OUT/$CASE"*.log | grep -E -A 12 'FATAL EXCEPTION' | grep -A 8 "Process: $APP")
  if [ -n "$crashes" ]; then
    echo "$crashes"
    say FAIL "no crash"
  else
    say PASS "no crash"
  fi
  watch "dumpsys deviceidle unforce; dumpsys battery reset; settings put global low_power 0" > /dev/null
  echo "::endgroup::"
}

# Ends the app without a force stop, which would delete its alarms. Android doesn't always allow the first way.
kill_app() {
  local pid
  pid=$(watch pidof $APP)
  if [ -z "$pid" ]; then return; fi
  as_app "kill -9 $pid"
  sleep 1
  if [ "$(watch pidof $APP)" != "$pid" ]; then return; fi
  watch "input keyevent HOME; sleep 2; am kill $APP"
  sleep 1
  if [ "$(watch pidof $APP)" != "$pid" ]; then return; fi
  watch "su 0 kill -9 $pid"
  sleep 1
  if [ "$(watch pidof $APP)" = "$pid" ]; then say INFO "the app couldn't be ended"; fi
}

# arm VIBRATE|SOUND TIME [KIND:TIME...]: an athan at TIME, a whole minute. Or only test alerts, at any second.
# With PAUSED_UNTIL and ASR_AT: the athan at TIME is in a pause, the next one at ASR_AT is after it.
arm() {
  local type=$1 at=$2 last planned
  shift 2
  if [ $# -gt 0 ]; then last=${*: -1}; else last=":${ASR_AT:-$at}"; fi
  for _ in 1 2 3; do
    python3 "$TOOLS" settings "$type" ${PAUSED_UNTIL:-} | put settings
    python3 "$TOOLS" times "$at" ${ASR_AT:-} | put prayer_times
    if [ $# -gt 0 ]; then python3 "$TOOLS" plan "$@" | put alert_plan; else as_app rm -f "$FILES/alert_plan.xml"; fi
    kill_app
    watch input keyevent WAKEUP
    watch am start -W --activity-clear-task -n $MAIN > /dev/null
    sleep 3
    planned=$(as_app cat "$FILES/alert_plan.xml")
    if has "trigger&quot;:${last#*:}000" "$planned" && has_alarms; then
      if [ -z "${PAUSED_UNTIL:-}" ]; then return; fi
      if ! has "trigger&quot;:${at}000" "$planned"; then
        say PASS "the app plans the athan after the pause, not the one in it"
        return
      fi
    fi
  done
  say FAIL "the app plans the alert"
  return 1
}

next_minute() { echo $((($(clock) + $1 + 59) / 60 * 60)); }

# To the watch face, then to sleep
sleep_watch() {
  for _ in 1 2 3; do
    watch input keyevent HOME
    sleep 2
    if ! shows "$APP/"; then break; fi
  done
  watch input keyevent SLEEP
  if ! until_true 20 is_asleep; then say INFO "the watch doesn't sleep: $(wakefulness)"; fi
}

save_battery() {
  watch "dumpsys battery unplug; settings put global low_power 1"
  # Android turns the display on when the charger is gone
  sleep 2
  if is_awake; then
    watch input keyevent SLEEP
    if ! until_true 20 is_asleep; then say INFO "the watch doesn't sleep: $(wakefulness)"; fi
  fi
  # Wear OS 4 leaves it off on simulated watches
  watch dumpsys deviceidle enable deep
  watch dumpsys deviceidle force-idle deep
  check "the watch is in deep sleep and saves battery" saves_battery
  echo "deep idle: $(watch dumpsys deviceidle get deep), low power: $(watch settings get global low_power), $(wakefulness)"
}
# From 2 to 15 minutes before an alarm clock's alarm, Android goes on to the maintenance break by itself
is_deep_idle() { watch dumpsys deviceidle get deep | grep -qE '^IDLE(_MAINTENANCE)?$'; }
saves_battery() { is_deep_idle && is_asleep && [ "$(watch settings get global low_power)" = 1 ]; }

# Why the watch woke up, from its own log
wake_ups() { watch logcat -b system -d -v time | grep -E 'PowerManagerService.*Waking up' | cut -c 1-200; }

log_entry() { as_app cat "$FILES/alert_log.xml" | python3 "$TOOLS" result "$1" "$2" 2> /dev/null; }

# What the app and Android's alarms did last
why_late() { watch logcat -b main,system -d -v time | grep -E '/(Alarms|AlertScheduler|AlertService|AlertSound|AlarmManager) *\(|TIME_SET' | tail -n 25 | cut -c 1-220; }

# expect KIND TIME RESULT [EXTRA SECONDS]: waits for the alert and checks how it ran and how late
expect() {
  local found="" end=$(($2 - $(clock) + MAX_DELAY + ${4:-15} + SECONDS))
  while [ -z "$found" ] && [ $SECONDS -lt $end ]; do
    found=$(log_entry "$1" "$2")
    if [ -z "$found" ]; then sleep 1; fi
  done
  if [ -z "$found" ]; then
    say FAIL "$1 starts: nothing came"
    return 1
  fi
  local how=${found% *} delay=${found#* }
  if [ "$how" = "$3" ] && awk "BEGIN { exit !($delay + 0 <= $MAX_DELAY) }"; then
    say PASS "$1 starts: $how, delay $delay s"
  else
    say FAIL "$1 starts: $how instead of $3, delay $delay s"
  fi
  if awk "BEGIN { exit !($delay + 0 > 1) }"; then why_late; fi
}

# --- Cases ---

asleep_without_permission() {
  begin asleep
  local at shown
  watch appops set $APP SYSTEM_ALERT_WINDOW ignore
  at=$(next_minute 60)
  arm VIBRATE "$at"
  sleep_watch
  save_battery
  if expect ATHAN "$at" VIBRATED; then
    if until_true 12 is_awake; then
      say PASS "the display turns on"
    elif [ "$API" = 33 ]; then
      say INFO "the display stays off, Android 13 doesn't let the app turn it on"
    else
      say FAIL "the display turns on: $(wakefulness)"
    fi
    sleep 2
    say INFO "in front: $(top_activity)"
    shown=$(watch dumpsys notification --noredact)
    check "the notification is posted" has "NotificationRecord.*$APP.*" "$shown"
    screenshot asleep
    check_vibration
    screenshot asleep-later
    # Some watches show only a dot for the notification
    if tap_stop INFO; then
      until_true 6 is_stopped
      # By itself it ends after 30 seconds
      check "Stop ends the alert, $(($(clock) - at)) s after its start" [ $(($(clock) - at)) -lt 28 ]
      check "the service has ended" is_stopped
    fi
  fi
  end
}

# tap_stop FAIL|INFO: taps the Stop button that is showing, the notification's or the alert screen's
tap_stop() {
  local place
  place=$(screen_xml | python3 "$TOOLS" middle Stop)
  if [ -z "$place" ]; then
    say "$1" "no Stop button shows, in front: $(top_activity)"
    return 1
  fi
  echo "Stop is at $place"
  # shellcheck disable=SC2086
  watch input tap $place
}

# Android lists a vibration once it has ended, so after the first round of three seconds
check_vibration() {
  local lines
  lines=$( (watch dumpsys vibrator_manager; watch dumpsys vibrator) | grep "$APP")
  sed -n '1,3p' <<< "$lines" | cut -c 1-400
  if [ -z "$lines" ]; then
    say INFO "Android doesn't list the vibration"
  else
    check "vibrates as an alarm" has '[Uu]sage[=: ]+(USAGE_)?ALARM' "$lines"
  fi
}

# The Stop button of the alert screen fills the bottom of the screen
tap_alert_screen() {
  local size
  size=$(watch wm size | grep -oE '[0-9]+x[0-9]+' | tail -n 1)
  watch input tap $((${size%x*} / 2)) $((${size#*x} * 87 / 100))
}

sound_and_stop() {
  begin stop
  local at start
  watch appops set $APP SYSTEM_ALERT_WINDOW allow
  at=$(next_minute 60)
  arm SOUND "$at"
  sleep_watch
  save_battery
  if expect ATHAN "$at" PLAYED; then
    check "the alert screen opens" until_true 20 shows AlertActivity
    check "the display is on" until_true 5 is_awake
    sleep 3
    check "plays at the alarm volume" plays
    screenshot stop-before
    start=$SECONDS
    tap_alert_screen
    check "Stop ends the service" until_true 10 is_stopped
    check "Stop ends the sound" until_true 5 is_silent
    say INFO "ended $((SECONDS - start)) s after the tap, the athan takes 176 s"
    check "the alert screen closes" until_true 5 no_alert_screen
    screenshot stop-after
  fi
  end
}

# A pause ends between two athans. The app must stay silent for the first and come back for the second by itself.
paused() {
  begin paused
  local at asr
  watch appops set $APP SYSTEM_ALERT_WINDOW allow
  at=$(next_minute 45)
  # Both must be on the same day in Kelowna, 7 hours behind UTC
  if [ $(((at - 25200) / 86400)) != $(((at + 120 - 25200) / 86400)) ]; then at=$((at + 120)); fi
  asr=$((at + 120))
  if PAUSED_UNTIL=$((at + 60)) ASR_AT=$asr arm VIBRATE "$at"; then
    sleep_watch
    save_battery
    check "the watch sleeps before the athan in the pause" sleeps_before "$at"
    until_true 300 is_after $((at + 8))
    check "no alert runs in the pause" is_stopped
    check "the watch still sleeps" is_asleep
    wake_ups
    if expect ATHAN "$asr" VIBRATED; then
      until_true 10 shows AlertActivity
      screenshot paused
      tap_alert_screen
      until_true 10 is_stopped
    fi
    # After the other one, which proves that the list can be read
    check "the athan in the pause isn't in the list of the last alerts" [ -z "$(log_entry ATHAN "$at")" ]
  fi
  end
}
sleeps_before() { is_asleep && [ "$(clock)" -lt "$1" ]; }
is_after() { [ "$(clock)" -ge "$1" ]; }

# The app is open and in use, and may not open the alert screen
in_app() {
  begin in-app
  local at
  watch appops set $APP SYSTEM_ALERT_WINDOW ignore
  at=$(($(clock) + 45))
  arm SOUND $(((at - 7200) / 60 * 60)) "ATHAN:$at"
  say INFO "in front before: $(top_activity)"
  if expect ATHAN "$at" PLAYED; then
    sleep 1
    screenshot in-app
    say INFO "in front: $(top_activity)"
    if tap_stop FAIL; then
      check "Stop ends the service" until_true 10 is_stopped
      check "Stop ends the sound" until_true 5 is_silent
      check "the app is still open" shows "$APP/"
    fi
    screenshot in-app-after
  fi
  end
}

replaced() {
  begin replaced
  local at
  watch appops set $APP SYSTEM_ALERT_WINDOW allow
  at=$(($(clock) + 60))
  # The athan of the saved times is tomorrow's, so only the test alerts come
  arm VIBRATE $(((at - 7200) / 60 * 60)) "REMINDER:$at" "ATHAN:$((at + 10))" "REMINDER:$((at + 18))"
  sleep_watch
  if expect REMINDER "$at" VIBRATED; then
    check "the reminder's screen opens" until_true 6 shows AlertActivity
    screenshot replaced-reminder
  fi
  if expect ATHAN $((at + 10)) VIBRATED; then
    # A reminder doesn't interrupt the athan. This is also later than the first one would have ended.
    expect REMINDER $((at + 18)) NOTIFICATION
    check "the athan still runs" is_running
    check "the alert screen is still open" shows AlertActivity
    check "Stop still shows" has_stop
    say INFO "$(($(clock) - at - 10)) s after the athan's start, it vibrates for 30 s"
    screenshot replaced-athan
    check "ends by itself" until_true 40 is_stopped
  fi
  end
}

has_stop() { [ -n "$(screen_xml | python3 "$TOOLS" middle Stop)" ]; }

restart() {
  begin restart
  local at id
  watch appops set $APP SYSTEM_ALERT_WINDOW allow
  at=$(next_minute 210)
  arm VIBRATE "$at"
  watch input keyevent HOME
  sleep 2
  save_log -before
  id=$(boot_id)
  adbt reboot
  if ! until_true 300 has_restarted "$id" || ! wait_for_boot; then
    say FAIL "the watch starts again"
    end
    return
  fi
  check "sets its alarms again without being opened" until_true 120 has_alarms
  say INFO "$((at - $(clock))) s before the athan"
  # A slow start of the watch may take longer than the athan's time
  if expect ATHAN "$at" VIBRATED 120; then
    check "the alert screen opens" until_true 20 shows AlertActivity
    check "the display is on" until_true 5 is_awake
    check "Stop shows" until_true 10 has_stop
    screenshot restart
  fi
  until_true 40 is_stopped
  end
}

update() {
  begin update
  local at
  at=$(($(clock) + 60))
  arm VIBRATE $(((at - 7200) / 60 * 60)) "ATHAN:$at"
  watch input keyevent HOME
  sleep 2
  check "the update installs" adbt install -r "$APK"
  check "sets its alarms again without being opened" until_true 60 has_alarms
  if expect ATHAN "$at" VIBRATED; then
    check "the alert screen opens" until_true 20 shows AlertActivity
    check "Stop shows" until_true 10 has_stop
    screenshot update
  fi
  until_true 40 is_stopped
  end
}

dimmed() {
  begin dimmed
  local pid texts first="" changed=""
  watch settings put global ambient_enabled 1
  arm VIBRATE "$(next_minute 1800)"
  pid=$(watch pidof $APP)
  watch settings put system screen_off_timeout 10000
  if ! until_true 40 is_asleep; then watch input keyevent SLEEP; fi
  until_true 10 is_asleep
  for number in 1 2 3; do
    if [ "$number" -gt 1 ]; then sleep 60; fi
    # Before the texts, because reading them could wake the display
    screenshot "dimmed-$number"
    display_state
    texts=$(screen_xml | python3 "$TOOLS" texts)
    echo "texts: $texts"
    if ! shows "$APP/" || ! has 'Duhr|Jumuah|Asr|Fajr|Isha|Maghrib' "$texts"; then
      say INFO "picture $number isn't the app's: the watch shows $(top_activity)"
    elif [ -z "$first" ]; then
      first=$texts
    elif [ "$texts" != "$first" ]; then
      changed=yes
    else
      changed=${changed:-no}
    fi
  done
  check "the app still runs" [ "$pid" = "$(watch pidof $APP)" ]
  if [ -z "$changed" ]; then
    say INFO "the app didn't stay in front long enough to see the minutes change"
  else
    check "the minutes go on" [ "$changed" = yes ]
  fi
  watch settings put system screen_off_timeout 30000
  end
}

# Tells a display that the watch turned off from an app that drew nothing
display_state() {
  say INFO "$(wakefulness), display $(watch dumpsys display | grep -oE 'm(Global)?(Display|Screen)State=[A-Z_]+' | sort -u | tr '\n' ' ')in front: $(top_activity)"
  echo "always on: $(watch settings get secure doze_always_on), ambient: $(watch settings get global ambient_enabled)"
  echo "focus: $(watch dumpsys window | grep mCurrentFocus | tr '\n' ' ')"
}
screen_xml() { watch "uiautomator dump /sdcard/screen.xml > /dev/null; cat /sdcard/screen.xml; rm -f /sdcard/screen.xml"; }

# --- Start ---

if ! wait_for_boot; then
  say FAIL "the watch starts"
  exit 1
fi
API=$(watch getprop ro.build.version.sdk)
echo "Android API $API, $(watch getprop ro.build.fingerprint)"
# Without these HOME opens the watch's first setup
watch "settings put global device_provisioned 1; settings put secure user_setup_complete 1; settings put system setup_wizard_has_run 1"
watch pm disable-user --user 0 com.google.android.wearable.setupwizard
# The app has its times already, and must not ask the real server
watch "svc wifi disable; svc data disable"
# Not -g, that would also grant the permission that opens the alert screen
if ! adbt install -r "$APK"; then
  say FAIL "the app installs"
  exit 1
fi
if [ "$API" -ge 33 ]; then watch pm grant $APP android.permission.POST_NOTIFICATIONS; fi
APP_UID=$(as_app id -u)
if ! [[ $APP_UID =~ ^[0-9]+$ ]]; then
  say FAIL "run-as works: $APP_UID"
  exit 1
fi
watch "cmd media_session volume --stream 4 --set 5 || media volume --stream 4 --set 5" > /dev/null
watch input keyevent HOME
sleep 5
screenshot start

asleep_without_permission
sound_and_stop
paused
in_app
replaced
restart
update
if [ "$API" -ge 36 ]; then dimmed; fi

echo "=== Results, API $API ==="
cat "$OUT/summary.txt"
exit $FAILED
