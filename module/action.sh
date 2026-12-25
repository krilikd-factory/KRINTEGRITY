MODPATH="${0%/*}"

# Launch WebUI from Magisk app then exit, same convention as PlayIntegrityFork upstream
if [ "$MMRL" != "true" ] && [[ -n "$MAGISKTMP" || "$TMPDIR" = *"magisk"* || "$_" = *"magisk"* ]]; then
    if pm path io.github.a13e300.ksuwebui >/dev/null 2>&1; then
        echo "- Launching WebUI in KsuWebUIStandalone ..."
        am start -n "io.github.a13e300.ksuwebui/.WebUIActivity" -e id "krintegrity"
        exit 0
    fi
    if pm path com.dergoogler.mmrl.wx >/dev/null 2>&1; then
        echo "- Launching WebUI in WebUI X ..."
        am start -n "com.dergoogler.mmrl.wx/.ui.webui.WebUIActivity" -e MODULE_ID "krintegrity" \
            || am start -n "com.dergoogler.mmrl.wx/.ui.webui.activity.ExistingProcessWebUIActivity" -e MODULE_ID "krintegrity"
        exit 0
    fi
fi

if [ -n "$ASH_STANDALONE" ]; then
    set +o standalone
    unset ASH_STANDALONE
fi

[ -f "$MODPATH/skipmatchdevice" ] || MATCHFLAG=-m
sh "$MODPATH/autopif4.sh" $MATCHFLAG || exit 1
echo -e "\nKRINTEGRITY: device props matched. Reboot to apply."

if [ "$APATCH" = "true" ] && [ "$MMRL" != "true" ]; then
    echo -e "\nClosing dialog in 20 seconds ..."
    sleep 20
fi
