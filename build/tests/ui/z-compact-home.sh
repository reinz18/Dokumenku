# Compact Home Edition manager smoke test. Runs after existing editor regression tests.
# Screenshots are attached to the same UI test report for visual comparison.
compact_wait() {
    for _compact_i in $(seq 1 20); do
        screen | grep -q -F "$1" && return 0
        if crashed; then fail "the app crashed before: $1"; return 1; fi
        sleep 1
    done
    fail "Compact Home screen missing: $1"
    return 1
}

# Verify that the navigation selection follows the destination after transition.
compact_selected() {
    screen | grep -F "content-desc=\"$1\"" | grep -q 'selected="true"' ||
        fail "Compact navigation did not select: $1"
}

# Match the actual on-screen capitalization (onboarding uses capitalize()).
# Only tap an identified onboarding control; do not bypass the Home assertions.
compact_dismiss_onboarding() {
    for _compact_label in "Skip" "SKIP" "Lewati" "Get started" "Get Started" "Mulai"; do
        if [ -n "$(center "text=\"$_compact_label\"")" ]; then
            shot "compact-onboarding"
            tap_text "$_compact_label"
            return 0
        fi
    done
    return 1
}

adb shell am force-stop "$PACKAGE"
adb logcat -c
adb shell pm grant "$PACKAGE" android.permission.POST_NOTIFICATIONS >/dev/null 2>&1 || true
adb shell am start -n "$PACKAGE/app.editors.manager.ui.activities.main.MainActivity" >/dev/null
# Complete the real first-launch onboarding if this is the first visit to the manager.
for _compact_i in $(seq 1 12); do
    screen | grep -q -F 'Buat dokumen' && break
    if compact_dismiss_onboarding; then sleep 2; fi
    crashed && break
    sleep 1
done

# Verify actual content on each screen, not just activity startup.
# Text substrings also work when Compose merges clickable-row accessibility labels.
if compact_wait 'Buat dokumen'; then
    shot "compact-home"
    expect 'Word'
    expect 'Excel'
    expect 'PowerPoint'
    expect 'Jelajahi perangkat'
    expect 'content-desc="Home"'
    compact_selected 'Home'
    tap_desc "Recent"
    if compact_wait 'Dokumen yang terakhir Anda buka.'; then
        shot "compact-recent"
        expect 'content-desc="Recent"'
        compact_selected 'Recent'
        tap_desc "Setting"
        if compact_wait 'Sesuaikan pengalaman Anda.'; then
            shot "compact-setting"
            expect 'Tema'
            expect 'Warna dinamis'
            expect 'Bahasa'
            expect 'content-desc="Setting"'
            compact_selected 'Setting'
            tap_desc "Home"
            if compact_wait 'Buat dokumen'; then compact_selected 'Home'; fi
        fi
    fi
fi
