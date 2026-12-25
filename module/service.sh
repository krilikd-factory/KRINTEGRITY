#!/system/bin/sh
# Scaffold: waits for boot and does nothing yet. Components are merged here later.
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 1; done
