#!/bin/bash
set -e

SRC="$1"
DST="$2"
PREFIX="$3"

if [ -z "$SRC" ] || [ -z "$DST" ] || [ -z "$PREFIX" ]; then
    echo "Usage: $0 <src_dir> <dst_dir> <prefix>"
    exit 1
fi

MODULE_ALIASES_FILE="${MODULE_ALIASES_FILE:-module-aliases.txt}"

if [ ! -f "$MODULE_ALIASES_FILE" ]; then
    echo "ERROR: $MODULE_ALIASES_FILE non trovato!"
    exit 1
fi

declare -A MODULE_ALIASES=()
while IFS=: read -r from to; do
    [ -z "$from" ] && continue
    case "$from" in
        \#*) continue ;;
    esac
    MODULE_ALIASES["$from"]="$to"
done < "$MODULE_ALIASES_FILE"

module_target() {
    local name="$1"
    if [[ "$name" == *.ko ]]; then
        printf '%s\n' "${MODULE_ALIASES[$name]:-$name}"
    else
        local ko_name="${name}.ko"
        if [ -n "${MODULE_ALIASES[$ko_name]:-}" ]; then
            printf '%s\n' "${MODULE_ALIASES[$ko_name]%.ko}"
        else
            printf '%s\n' "$name"
        fi
    fi
}

mkdir -p "$DST"

# Copy .ko files applying the LineageOS TARGET_MODULE_ALIASES mapping
while IFS= read -r -d '' ko; do
    base=$(basename "$ko")
    target=$(module_target "$base")
    cp -f "$ko" "$DST/$target"
done < <(find "$SRC" -type f -name "*.ko" -print0)

# modules.blocklist from no-load.txt
[ -f no-load.txt ] && cp -f no-load.txt "$DST/modules.blocklist"

# Rewrite modules.dep with prefix and aliased module names
if [ -f "$SRC/modules.dep" ]; then
    : > "$DST/modules.dep"
    while IFS= read -r line; do
        [ -z "$line" ] && continue

        mod="${line%%:*}"
        deps="${line#*:}"

        mod_base=$(basename "$mod")
        new="$PREFIX/$(module_target "$mod_base")"

        dep_out=""
        for d in $deps; do
            dep_base=$(basename "$d")
            dep_out="$dep_out $PREFIX/$(module_target "$dep_base")"
        done

        printf '%s:%s\n' "$new" "$dep_out" >> "$DST/modules.dep"
    done < "$SRC/modules.dep"
fi

# Rewrite modules.alias with aliased module names
if [ -f "$SRC/modules.alias" ]; then
    : > "$DST/modules.alias"
    while IFS= read -r line; do
        case "$line" in
            \#*|"")
                printf '%s\n' "$line" >> "$DST/modules.alias"
                continue
                ;;
        esac

        read -r -a fields <<< "$line"
        if [ "${#fields[@]}" -ge 3 ]; then
            printf 'alias %s %s\n' "${fields[1]}" "$(module_target "${fields[2]}")" >> "$DST/modules.alias"
        else
            printf '%s\n' "$line" >> "$DST/modules.alias"
        fi
    done < "$SRC/modules.alias"
fi

# Rewrite modules.softdep with aliased module names
if [ -f "$SRC/modules.softdep" ]; then
    : > "$DST/modules.softdep"
    while IFS= read -r line; do
        case "$line" in
            \#*|"")
                printf '%s\n' "$line" >> "$DST/modules.softdep"
                continue
                ;;
        esac

        read -r -a fields <<< "$line"
        out=""
        for token in "${fields[@]}"; do
            mapped=$(module_target "$token")
            if [ -z "$out" ]; then
                out="$mapped"
            else
                out="$out $mapped"
            fi
        done
        printf '%s\n' "$out" >> "$DST/modules.softdep"
    done < "$SRC/modules.softdep"
fi

# Create modules.load with aliased module names
out="$DST/modules.load"
: > "$out"

src_load=""
if [ -f "$SRC/modules.load" ]; then
    src_load="$SRC/modules.load"
elif [ -f "$SRC/modules.order" ]; then
    src_load="$SRC/modules.order"
fi

if [ -n "$src_load" ]; then
    while IFS= read -r line; do
        case "$line" in
            ""|\#*) continue ;;
        esac
        base=$(basename "$line")
        printf '%s\n' "$(module_target "$base")" >> "$out"
    done < "$src_load"
fi

VENDOR_RAMDISK_DIR="vendor_ramdisk/lib/modules"
RECOVERY_LIST="modules-load-recovery.txt"

echo ""
echo ">>> Creazione $VENDOR_RAMDISK_DIR ..."
mkdir -p "$VENDOR_RAMDISK_DIR"

if [ ! -f "$RECOVERY_LIST" ]; then
    echo "ERROR: $RECOVERY_LIST non trovato!"
    exit 1
fi

# Lista dei moduli effettivamente presenti come .ko (SRC o DST)
RECOVERY_PRESENT="$(mktemp)"

while IFS= read -r mod; do
    [ -z "$mod" ] && continue

    target=$(module_target "$mod")

    if [ -f "$SRC/$mod" ]; then
        cp -f "$SRC/$mod" "$VENDOR_RAMDISK_DIR/$target"
        echo "  [SRC] $target"
        echo "$target" >> "$RECOVERY_PRESENT"
    elif [ -f "$DST/$target" ]; then
        cp -f "$DST/$target" "$VENDOR_RAMDISK_DIR/$target"
        echo "  [DST] $target"
        echo "$target" >> "$RECOVERY_PRESENT"
    else
        echo "  SKIP: $mod (not found .ko)"
    fi
done < "$RECOVERY_LIST"

echo ""
echo ">>> Generazione metadata per $VENDOR_RAMDISK_DIR ..."

VR_PREFIX="/lib/modules"

# Lista basename per i confronti con alias/softdep
RECOVERY_BASENAMES="$(mktemp)"
while IFS= read -r mod; do
    [ -z "$mod" ] && continue
    echo "${mod%.ko}"
done < "$RECOVERY_PRESENT" > "$RECOVERY_BASENAMES"

# --- modules.load (VUOTO) ---
: > "$VENDOR_RAMDISK_DIR/modules.load"

# --- modules.load.recovery ---
: > "$VENDOR_RAMDISK_DIR/modules.load.recovery"

while IFS= read -r mod; do
    [ -z "$mod" ] && continue
    echo "$mod" >> "$VENDOR_RAMDISK_DIR/modules.load.recovery"
done < "$RECOVERY_PRESENT"

# --- modules.dep (modules.load.recovery order, path /lib/modules/) ---
: > "$VENDOR_RAMDISK_DIR/modules.dep"
while IFS= read -r mod; do
    [ -z "$mod" ] && continue

    # Cerca la riga per questo modulo nel vendor modules.dep
    line=$(grep -E "^/vendor/lib/modules/${mod}:" "$DST/modules.dep" 2>/dev/null || true)
    if [ -z "$line" ]; then
        line=$(grep -E "/${mod}:" "$DST/modules.dep" 2>/dev/null | head -n1 || true)
    fi

    if [ -n "$line" ]; then
        deps=$(echo "$line" | cut -d: -f2-)
        dep_out=""
        for d in $deps; do
            dep_base=$(basename "$d")
            if grep -qxF "$dep_base" "$RECOVERY_PRESENT"; then
                dep_out="$dep_out $VR_PREFIX/$dep_base"
            fi
        done
        echo "$VR_PREFIX/$mod:$dep_out" >> "$VENDOR_RAMDISK_DIR/modules.dep"
    else
        echo "  WARN: nessuna riga per $mod nel vendor modules.dep"
    fi
done < "$RECOVERY_PRESENT"

# --- modules.alias (stripped, with header) ---
: > "$VENDOR_RAMDISK_DIR/modules.alias"
if [ -f "$DST/modules.alias" ]; then
    echo "# Aliases extracted from modules themselves." >> "$VENDOR_RAMDISK_DIR/modules.alias"
    while IFS= read -r line; do
        case "$line" in
            \#*|"") continue ;;
        esac
        mod=$(echo "$line" | awk '{print $NF}')
        if grep -qxF "$mod" "$RECOVERY_BASENAMES"; then
            pattern=$(echo "$line" | awk '{print $2}')
            echo "alias $pattern $mod" >> "$VENDOR_RAMDISK_DIR/modules.alias"
        fi
    done < "$DST/modules.alias"
fi

# --- modules.softdep (Stripped) ---
: > "$VENDOR_RAMDISK_DIR/modules.softdep"
if [ -f "$DST/modules.softdep" ]; then
    echo "# Soft dependencies extracted from modules themselves." >> "$VENDOR_RAMDISK_DIR/modules.softdep"
    while IFS= read -r line; do
        case "$line" in
            \#*|"") continue ;;
        esac
        mod=$(echo "$line" | awk '{print $2}')
        if grep -qxF "$mod" "$RECOVERY_BASENAMES"; then
            new_line=$(echo "$line" | sed -E "s#(^|[[:space:]])[^[:space:]]*/([^/[:space:]]+\.ko)#\1$VR_PREFIX/\2#g")
            echo "$new_line" >> "$VENDOR_RAMDISK_DIR/modules.softdep"
        fi
    done < "$DST/modules.softdep"
fi

rm -f "$RECOVERY_BASENAMES" "$RECOVERY_PRESENT"

echo ""
echo ">>> Contenuto $VENDOR_RAMDISK_DIR:"
ls -la "$VENDOR_RAMDISK_DIR"
