#!/system/bin/sh
# Oplus VRR 120Hz Lock - boot-completed stage: re-assert the vote once the system is fully up
LOG=/data/local/tmp/vrr_module.log
echo "[$(date +%H:%M:%S)] === boot-completed begin ===" >> "$LOG"
sleep 8
R=$(/system/bin/service call oplusscreenmode 4 i32 1 i32 3 2>&1)
echo "[$(date +%H:%M:%S)] boot-completed vote -> $R" >> "$LOG"
