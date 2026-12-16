# Compact Home Edition manager smoke test. Runs after the existing editor regression tests.
# Screenshots are attached to the same UI test report for visual comparison.
compact_wait() {
    for _compact_i in $(seq 1 15); do
        screen | grep -q -F "$1" && return 0
        crashed && return 1
        sleep 1
    done
    fail "Compact Home screen missing: $1"
    return 1
}

adb shell am force-stop "$PACKAGE"
adb logcat -c
adb shell pm grant "$PACKAGE" android.permission.POST_NOTIFICATIONS >/dev/null 2>&1 || true
adb shell am start -n "$PACKAGE/app.editors.manager.ui.activities.main.MainActivity" >/dev/null
# Complete the real first-launch onboarding if this is the first visit to the manager.
for _compact_i in $(seq 1 12); do
    screen | grep -q -F 'text="Buat dokumen"' && break
    if [ -n "$(center 'text="SKIP"')" ]; then tap_text "SKIP"; sleep 2; fi
    if [ -n "$(center 'text="Get Started"')" ]; then tap_text "Get Started"; sleep 2; fi
    sleep 1
done
if compact_wait 'text="Buat dokumen"'; then
    expect 'text="Word"'
    expect 'text="Excel"'
    expect 'text="PowerPoint"'
    expect 'text="Jelajahi perangkat"'
    expect 'content-desc="Home"'
    shot "compact-home"
    tap_desc "Recent"
    compact_wait 'text="Dokumen yang terakhir Anda buka."'
    shot "compact-recent"
    tap_desc "Setting"
    compact_wait 'text="Sesuaikan pengalaman Anda."'
    expect 'text="Tema"'
    expect 'text="Warna dinamis"'
    expect 'text="Bahasa"'
    shot "compact-setting"
    tap_desc "Home"
    compact_wait 'text="Buat dokumen"'
fi
