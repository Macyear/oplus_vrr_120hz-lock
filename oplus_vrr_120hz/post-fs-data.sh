#!/system/bin/sh
# Oplus VRR 120Hz Lock - post-fs-data stage.
# Runs before system_server parses oplus_vrr_config.json, so the patched config
# is in place when ColorOS reads it.
#
# The patched file is DERIVED FROM THE LIVE STOCK FILE on every boot, so a ROM
# update (Pipa Helper > Updates) is never shadowed by a stale copy.
# The stock file itself is never written to - only bind-mounted over.
MODDIR=${0%/*}
LOG=/data/local/tmp/vrr_module.log
DST=/my_product/etc/oplus_vrr_config.json
BAK=/data/local/tmp/oplus_vrr_config.original.json
WORK=/data/local/tmp/oplus_vrr_config.work.json
SED=/data/adb/ksu/bin/busybox

echo "[$(date +%H:%M:%S)] === post-fs-data begin ===" >> "$LOG"

if [ ! -f "$DST" ]; then
  echo "[$(date +%H:%M:%S)] ERROR: missing target $DST" >> "$LOG"
  exit 0
fi

# 1) drop a leftover bind mount, so we always read the real stock file
if grep -q " $DST " /proc/mounts 2>/dev/null; then
  umount "$DST" 2>/dev/null
  echo "[$(date +%H:%M:%S)] unmounted leftover bind" >> "$LOG"
fi

# 2) backup the stock config (every boot, so it follows ROM updates)
if cp -f "$DST" "$BAK" 2>/dev/null; then
  echo "[$(date +%H:%M:%S)] stock config backed up -> $BAK ($(stat -c %s "$BAK" 2>/dev/null) bytes)" >> "$LOG"
fi

# 3) derive the patched copy from the live stock file
cp -f "$DST" "$WORK" 2>/dev/null
if [ -f "$WORK" ] && [ -x "$SED" ]; then
  "$SED" -i 's/\("touch_idle"[[:space:]]*:[[:space:]]*\)true/\1false/' "$WORK"
  "$SED" -i 's/\("touch_frame_change"[[:space:]]*:[[:space:]]*\)true/\1false/' "$WORK"
fi

# 4) fallback: the copy shipped inside the module
if ! grep -q '"touch_idle":[[:space:]]*false' "$WORK" 2>/dev/null; then
  cp -f "$MODDIR/oplus_vrr_config.json" "$WORK" 2>/dev/null
  echo "[$(date +%H:%M:%S)] derive failed, using the module copy" >> "$LOG"
fi

# 5) take over only when the stock file still carries the touch-idle switch
if grep -q '"touch_idle"' "$DST" 2>/dev/null; then
  if mount --bind "$WORK" "$DST" 2>/dev/null; then
    echo "[$(date +%H:%M:%S)] bind mount OK, $(grep -m1 touch_idle "$DST" | tr -d ' \r')" >> "$LOG"
  else
    echo "[$(date +%H:%M:%S)] bind mount FAILED" >> "$LOG"
  fi
else
  echo "[$(date +%H:%M:%S)] skip: target has no touch_idle key" >> "$LOG"
fi
