# Keep System Settings in the holder’s session

Keep ADR 0022 foreground delivery unchanged. Over SSH, check the real and effective UID, home, console, GUI domain and completed login from ADR 0027. Require a single active console row. Keep all actions outside HTTP and the store. Address the system app by absolute path after checking its bundle and executable. Accept only fixed destinations.

## Handoff

A locked holder can queue navigation without a bridge. On 27.2 the owner timed `/usr/bin/open -b com.apple.systempreferences 'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture'` at 0.04 s. Two processes appeared and the application still reported false. Compare with `dockhand mac desktop status` and `dockhand mac settings open sharing` on an authorized test Mac. Check the resulting page visually after unlocking. A zero exit proves only request acceptance.

Keep trials independent of release per ADR 0023. Replay offline with `. scripts/moon-path && moon test --target native cmd/main/settings_wbtest.mbt service/holder_wbtest.mbt`.
