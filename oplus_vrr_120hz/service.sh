#!/system/bin/sh
# Oplus VRR 120Hz Lock - service stage (late_start): apply the global 120Hz vote.
# The binder service may not be registered yet at this point, so retry until the
# call really succeeds (Parcel ... 00000001) instead of firing a fixed number of times.
MODDIR=${0%/*}
LOG=/data/local/tmp/vrr_module.log
echo "[$(date +%H:%M:%S)] === service stage begin ===" >> "$LOG"

n=0
OK=0
while [ $n -lt 90 ]; do
  R=$(/system/bin/service call oplusscreenmode 4 i32 1 i32 3 2>&1)
  case "$R" in
    *00000001*)
      OK=1
      echo "[$(date +%H:%M:%S)] vote #$n OK -> $R" >> "$LOG"
      break
      ;;
    *)
      echo "[$(date +%H:%M:%S)] vote #$n not ready -> $R" >> "$LOG"
      ;;
  esac
  n=$((n+1))
  sleep 2
done
echo "[$(date +%H:%M:%S)] service stage vote result OK=$OK (attempts=$n)" >> "$LOG"

if [ -f "$MODDIR/enable_watchdog" ]; then
  echo "[$(date +%H:%M:%S)] starting watchdog" >> "$LOG"
  sh "$MODDIR/watchdog.sh" >/dev/null 2>&1 &
fi
