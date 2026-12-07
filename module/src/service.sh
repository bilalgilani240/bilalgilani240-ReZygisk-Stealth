#!/system/bin/sh

set -e

DEBUG=@DEBUG@

MODDIR=${0%/*}

if [ "$ZYGISK_ENABLED" ]; then
  sed -i "s|^description=|description=[❌ Disable Magisk's built-in Zygisk] |" "$MODDIR/module.prop"

  exit 0
fi

cd "$MODDIR"

# Ensure SELinux contexts allow zygote64 to dlopen ReZygisk on late-load LKM (GhostLock)
chcon -R u:object_r:system_file:s0 "$MODDIR/lib" "$MODDIR/lib64" "/data/adb/rezygisk" 2>/dev/null || true

# If post-fs-data was skipped (late-load LKM exploit or hot reboot), start ReZygisk daemon now
if ! pgrep -x "zygiskd64" >/dev/null 2>&1 && [ -f "$MODDIR/post-fs-data.sh" ]; then
  set +e
  sh "$MODDIR/post-fs-data.sh"
  set -e
fi

if [ "$(which magisk)" ]; then
  for file in ../*; do
    if [ -d "$file" ] && [ -d "$file/zygisk" ] && ! [ -f "$file/disable" ]; then
      if [ -f "$file/service.sh" ]; then
        cd "$file"
        log -p i -t "zygisk-sh" "Manually trigger service.sh for $file"

        # INFO: Don't propagate errexit
        set +e

        sh "$(realpath ./service.sh)" &

        # INFO: Re-enable errexit
        set -e

        cd "$MODDIR"
      fi
    fi
  done
fi

exit 0
