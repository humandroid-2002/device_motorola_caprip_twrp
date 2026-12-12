#!/system/bin/sh

LOG=/tmp/force_usb_peripheral.log
exec >>"$LOG" 2>&1
echo "=== force_usb_peripheral start $(date) ==="
ls -l /sys/class/udc /sys/class/usb_role /sys/class/typec 2>/dev/null

wait_udc() {
    local i=1
    while [ "$i" -le 50 ]; do
        for u in /sys/class/udc/*; do
            [ -e "$u" ] && return 0
        done
        sleep 0.2
        i=$((i + 1))
    done
    return 1
}

force_mode() {
    local u m
    for u in /sys/class/udc/*; do
        m="$u/device/../mode"
        [ -e "$m" ] || continue
        [ "$(cat "$m" 2>/dev/null)" = "peripheral" ] || echo peripheral > "$m" 2>/dev/null
    done
}

force_roles() {
    local r t
    for r in /sys/class/usb_role/*/role; do
        [ -e "$r" ] && echo device > "$r" 2>/dev/null
    done
    for t in /sys/class/typec/port*/data_role; do
        [ -e "$t" ] && echo device > "$t" 2>/dev/null
    done
    for t in /sys/class/typec/port*/role; do
        [ -e "$t" ] && echo sink > "$t" 2>/dev/null
    done
}

wait_udc
force_roles
force_mode
for u in /sys/class/udc/*; do
    echo "udc $u mode=$(cat "$u/device/../mode" 2>/dev/null)"
done
for r in /sys/class/usb_role/*/role; do
    echo "usb_role $r=$(cat "$r" 2>/dev/null)"
done
for t in /sys/class/typec/port*/data_role /sys/class/typec/port*/role; do
    echo "typec $t=$(cat "$t" 2>/dev/null)"
done
setprop sys.usb.config adb

i=1
while [ "$i" -le 30 ]; do
    sleep 2
    force_mode
    i=$((i + 1))
done

echo "=== force_usb_peripheral end $(date) ==="
