#!/system/bin/sh
# Optional: keep re-asserting the 120Hz global vote (enable by touching the file enable_watchdog)
LOG=/data/local/tmp/vrr_module.log
echo "[$(date +%H:%M:%S)] watchdog started" >> "$LOG"
while true; do
  /system/bin/service call oplusscreenmode 4 i32 1 i32 3 >/dev/null 2>&1
  sleep 3
done
