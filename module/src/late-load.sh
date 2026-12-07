#!/system/bin/sh

set -e

MODDIR=${0%/*}
if [ "$ZYGISK_ENABLED" ]; then
  exit 0
fi

cd "$MODDIR"

# 1. Clean up any stale ReZygisk daemons cleanly before wiping TMP_PATH
killall -9 zygiskd64 zygiskd32 zygisk-ptrace64 zygisk-ptrace32 2>/dev/null || true
sleep 0.2

# 2. Patch SELinux for Android 16 late-load LKM so zygote64 can traverse /data/adb and dlopen libzygisk.so
if command -v ksud >/dev/null 2>&1; then
  ksud sepolicy patch "allow zygote adb_data_file dir { search getattr open read }" 2>/dev/null || true
  ksud sepolicy patch "allow zygote adb_data_file file { read open getattr execute map }" 2>/dev/null || true
  ksud sepolicy patch "allow zygote system_file file { read open getattr execute map }" 2>/dev/null || true
fi

if [ "$(which magisk)" ]; then
  for file in ../*; do
    if [ -d "$file" ] && [ -d "$file/zygisk" ] && ! [ -f "$file/disable" ]; then
      if [ -f "$file/post-fs-data.sh" ]; then
        cd "$file"
        log -p i -t "zygisk-sh" "Manually trigger post-fs-data.sh for $file"

        # INFO: Don't propagate errexit
        set +e

        sh "$(realpath ./post-fs-data.sh)"

        # INFO: Re-enable errexit
        set -e

        cd "$MODDIR"
      fi
    fi
  done
fi

create_sys_perm() {
  mkdir -p "$1"
  chmod 755 "$1"
  chcon u:object_r:system_file:s0 "$1"
}

export TMP_PATH=/data/adb/rezygisk
rm -rf "$TMP_PATH"

create_sys_perm "$TMP_PATH"
chcon -R u:object_r:system_file:s0 "$MODDIR/lib" "$MODDIR/lib64" 2>/dev/null || true

# INFO: We need to cleanup the module.prop to its default state before ReZygisk writes to it
#         so that it never duplicates the module status in there.
cp "$MODDIR/module.prop.bak" "$MODDIR/module.prop"

CPU_ABIS_PROP1=$(getprop ro.system.product.cpu.abilist)
CPU_ABIS_PROP2=$(getprop ro.product.cpu.abilist)

if [ "${#CPU_ABIS_PROP2}" -gt "${#CPU_ABIS_PROP1}" ]; then
  CPU_ABIS=$CPU_ABIS_PROP2
else
  CPU_ABIS=$CPU_ABIS_PROP1
fi

if [[ "$CPU_ABIS" == *"arm64-v8a"* || "$CPU_ABIS" == *"x86_64"* ]]; then
  ./bin/zygisk-ptrace64 monitor &
else
  # INFO: Device is 32-bit only
  ./bin/zygisk-ptrace32 monitor &
fi

exit 0
