#!/system/bin/sh
LOG=/data/local/tmp/vrr_module.log
umount /my_product/etc/oplus_vrr_config.json 2>/dev/null
echo "[$(date +%H:%M:%S)] unmounted vrr config bind" >> "$LOG"
