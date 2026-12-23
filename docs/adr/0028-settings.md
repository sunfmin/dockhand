# Keep System Settings in the holder’s session

Keep ADR 0022 foreground delivery unchanged. Over SSH, check the real and effective UID, home, console, GUI domain and completed login from ADR 0027. Require a single active console row. Keep all actions outside HTTP and the store. Address the system app by absolute path after checking its bundle and executable. Accept only fixed destinations.

## Handoff

A locked holder can queue navigation without a bridge. On 27.2 the owner timed `/usr/bin/open -b com.apple.systempreferences 'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture'` at 0.04 s. Two processes appeared and the application still reported false. Compare with `dockhand mac desktop status` and `dockhand mac settings open sharing` on an authorized test Mac. Check the resulting page visually after unlocking. A zero exit proves only request acceptance.

Keep trials independent of release per ADR 0023. Replay offline with `. scripts/moon-path && moon test --target native cmd/main/settings_wbtest.mbt service/holder_wbtest.mbt`.

## Act on one control

Press only the unique exposed Dock animation switch in the focused system window. Use the caller’s effective native AX access. A Peekaboo bundle row disagreed with local recording status in the control session. AX needs neither a screenshot nor synthesized events. A missing lock key remained unknown even after a visible unlock on 27.2. Compare `/usr/sbin/ioreg -a -l -d 1` privately before and after unlocking. Require the completed holder session plus frontmost, modal, visibility and hit checks. Fail closed when the window number from the private _AXUIElementGetWindow symbol is unavailable.

Compare `plutil -p /System/Library/ExtensionKit/Extensions/DesktopSettings.appex/Contents/Resources/Localizable.loctable` against the focused AX labels. Match only English and Simplified Chinese. Bind a one-minute review to the session, process starts, window number, tree path, identifier and value. Reacquire the same element before AXPress. AX cannot make observation and action atomic. Never retry a press on uncertain readback. On a disposable login replay the change and undo from `dockhand mac settings --help`. Verify both visually and repeat with a sheet open.

## Recheck the same client

A path record cannot prove effective access. On 27.2 the holder granted two executables separately. Both paths had auth_value 2. The same diagnostic reported false over SSH and true under the GUI login. Compare `dockhand mac settings handoff ScreenCapture "$exe"` and `dockhand mac permission ScreenCapture "$exe"` with the app’s own diagnostic in each context. Read only a unique system row of client_type 1. Leave gaps unavailable. Never substitute a bundle or request wider access.

The holder verified screen-recording and remote-desktop visually. Replay both with `dockhand mac settings open PAGE`. Remote Desktop had no Add button. Leave confirmation and cancellation to the holder.
