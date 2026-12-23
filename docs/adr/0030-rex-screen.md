# Hand a single Screen Sharing connection to Rex

A server's vnc loopback address points at the wrong machine on a phone. Keep the foreground rule of ADR 0022 for Apple Screen Sharing. For the holder in Rex use the selected ADR 0028 route from the operating Mac and the phone's browser. Require a full block and a unique connected app in its session at delivery and again before forwarding. Ignore inherited Rex targeting and use the holder's local Unix server.

## Viewer boundary

Use the upstream [noVNC 1.7.0 distribution](https://github.com/novnc/noVNC/tree/63107bd06d9e1f6136ff21aeda8cd62cbf0d433e) and its credential dialog. LICENSE.txt covers MPL 2.0 core and UI scripts, BSD HTML and CSS, OFL fonts and CC BY-SA images. Use the MIT [wsproto 1.2.0](https://pypi.org/project/wsproto/1.2.0/) and [h11 0.16.0](https://pypi.org/project/h11/0.16.0/) wheels for system Python 3.9. Keep those two unchanged wheels including licenses for offline tests.

Install per `dockhand here --help`. Run `dockhand here screen --check-viewer` to repeat all three SHA-256 checks before use. Load only verified bytes, without a runtime installer. Never serve a filesystem directory. Send Rex a one-use invitation. Require the server PID and holder UID on each loopback connection. Bind the browser's first loopback authority because Rex can remap the port. Require that exact Origin and a separate in-memory 256-bit path for the WebSocket.

Close the listener on upgrade. Verify ownership of the selected SOCKS peer before sending the target. Only the chosen Mac on TCP 5900 receives viewer traffic. Allow 90 seconds for a mobile page load, 10 seconds for setup and cap an abandoned stream at one hour. No automatic reconnect. Close on cancellation, timeout, refusal or either side ending.

## Evidence

Replay offline with `. scripts/moon-path && moon test --target native service/holder_wbtest.mbt cmd/main/holder_wbtest.mbt`. Two simulated clients share a label. A separate isolated Chromium run loaded the pinned archive and answered a mock RFB greeting through SOCKS5.

In a separate read-only check the controller ran the viewer check in 0.17 s and the Tailhopper probe from ADR 0028 in 0.34 s (RFB 003.889). With a verified block and nonexistent full client ID the command below refused in 0.25 s without opening a viewer.

The controller measured 22.9 seconds from page load to connection and separately obtained user confirmation of login. Switching away ended the browser connection in the same second the Mac recorded a lock. Do not infer unlock or persistence from transport or change automatic locking. Only the controller repeats the paired trial with `dockhand here screen "$FQDN" --tailhopper "$CONFIG" --client "$CLIENT" --block "$BLOCK"`. Observe request, page, WebSocket and greeting separately.
