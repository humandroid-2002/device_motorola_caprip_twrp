#!/system/bin/sh

LOG=/tmp/fox_ui_watchdog.log
exec >>"$LOG" 2>&1
echo "=== fox_ui_watchdog start: $(date) ==="

sleep 20

echo "=== props after 20s ==="
getprop

echo "=== ps after 20s ==="
ps -A

echo "=== recovery log tail after 20s ==="
tail -n 200 /tmp/recovery.log 2>/dev/null

dmesg > /tmp/fox_ui_watchdog.dmesg 2>/dev/null

setprop crypto.ready 1
setprop ro.crypto.state encrypted
setprop ro.crypto.type file

if [ "$(getprop sys.usb.state)" != "adb" ]; then
    setprop sys.usb.config none
    sleep 1
    setprop sys.usb.config adb
fi

sleep 15
cp /tmp/recovery.log /tmp/fox_ui_watchdog.recovery.log 2>/dev/null

if ! grep -q "Set page: 'main'\|Set page: 'reapply_settings'" /tmp/recovery.log 2>/dev/null; then
    if [ ! -e /tmp/fox_ui_watchdog.restarted ]; then
        touch /tmp/fox_ui_watchdog.restarted
        echo "=== main UI not detected; restarting recovery ==="
        kill -9 $(pidof recovery) 2>/dev/null
    else
        echo "=== main UI not detected; already restarted once, leaving recovery alone ==="
    fi
else
    echo "=== main UI detected; watchdog done ==="
fi

echo "=== fox_ui_watchdog end: $(date) ==="
