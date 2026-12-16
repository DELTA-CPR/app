# Game of Tag — session frontend

Flutter session creation and code-based joining, using the REST/SignalR contract
in the sibling backend project (`../be/AGENTS/SignalR_API_Spec.md`).

## Run

Set the backend origin when launching the app:

```sh
flutter pub get
flutter run --dart-define=BACKEND_BASE_URL=https://your-backend-host:port
```

Release builds default to the production API at `https://gameoftag.slavetraders.tech`. A release or profile override must use HTTPS. Debug builds require an explicit origin and support HTTP on Android loopback for USB forwarding. Use an address reachable from the target device and a trusted certificate for HTTPS.

The welcome screen links to the [public privacy notice and game terms](https://gameoftag.slavetraders.tech/privacy.html).

For web, the backend must allow the frontend origin through CORS.

The sibling backend now implements session creation, joining, JWT credentials,
and SignalR. It needs PostgreSQL and JWT configuration as described in
`../be/AGENTS/HITS_AND_SCORE.md`. Its launch profiles use HTTP port 5165 and
HTTPS port 7266. There is no runtime mock backend, and this frontend does not
change backend code. The current backend has no CORS configuration, so a web
deployment needs CORS configured separately.

## Supported flows

- Create: `POST /api/sessions` with `{}` to select the backend's default blue
  and red teams. Expects
  `sessionId`, `sessionCode`, `joinQrPayload`, and `adminToken`.
- Join: `POST /api/sessions/join` with `{ "sessionCode": "..." }`. Expects
  `sessionId`, a pending `accessToken`, and `role: "pending"`. Codes must be
  4–16 characters after trimming; the backend normalizes letter case.
- Admin lobby: connect to `/hubs/game` using the token provider, fetch
  `GetGameState`, and fetch `GetMappingTable` when absent or version differs.
  Subscribe before connecting; refresh after reconnect and lobby changes.
- Connection failures can be retried without creating another lobby.
- Hosts register players with a nickname, team, and a DICT_4X4_50 marker ID (0–49). The host can print each player’s card from the roster.
- Players scan the host’s QR code or type the lobby code, then photograph their ArUco card or enter its ID. Device-link exchanges their pending
  token for a player token, then connects to SignalR. Hosts can also sign in as players.
- Hosts can release another player's device link so that player can sign in again.

Tokens are kept in memory only, excluded from routes and displayed text, and
cleared on leaving. Restarting the app returns to the welcome screen. Leaving
is local; it does not delete the server lobby or implement an undocumented logout
endpoint. A linked player who leaves may need the host to release their device
link before signing in again.

Hosts can register named, team-assigned homes in the lobby and print or remove their ArUco markers. Home IDs must be distinct from player marker IDs. Eliminated players can use **Scan home to respawn** in the lobby or gameplay screen to return immediately at their own team's home (or a neutral spawn).

Hosts can edit Match settings before starting. The automatic respawn delay defaults to 10 seconds. Leave match duration blank for an unlimited match. The
lobby shows the server-authoritative player state, counts down an elimination,
and returns the player when the server reports the respawn. The server remains
responsible for timing and can still reject shots while a player is respawning.

JSON models follow the API's camelCase names, overriding the generic snake_case
rule for this integration. An unlinked administrator may have a null `self` in
the game snapshot. Team and player display uses the implemented single-marker
mapping contract rather than the older two-marker proposal.

## Android USB demo

Start the sibling backend with its Compose configuration and a private environment file.
For a loopback-only demo use `API_PORT=127.0.0.1:5187` in that file. Connect each Android phone (Android 7 or later) with USB debugging enabled and run the following for its device serial:

```sh
adb -s SERIAL reverse tcp:5187 tcp:5187
flutter run -d SERIAL --dart-define=BACKEND_BASE_URL=http://127.0.0.1:5187
```

Print the reusable deck (IDs 0–49) from the welcome screen on A4 at actual size. Each page contains one 198 mm square marker with a 6 mm white margin on each side. In each new lobby, scan the existing card during registration to assign it to the current player. Create a lobby on the host phone. Print the lobby QR or scan it from the host’s display. Register one player on each team, print their individual ArUco cards, and sign in on each device. On the host, use **Start match**. After the match starts, open **Otevřít hru**, aim the camera at a player wearing their ArUco marker and press **Výstřel**. The app displays the server’s hit confirmation or rejection. The camera also reads registration and sign-in cards.

To exercise two Flutter clients against an isolated running API, run:

```sh
flutter test test/live_demo_test.dart --dart-define=DEMO_TEST_ORIGIN=http://127.0.0.1:5187
```

## Dependencies and verification

- `http`: REST bootstrap and injectable HTTP transport.
- `signalr_netcore`: authenticated hub transport and automatic reconnection.
- `go_router`: guarded welcome, join, and lobby navigation.
- `material_ui`: Material widgets for the installed Flutter SDK.
- `json_annotation` / `json_serializable` / `build_runner`: checked response models.

```sh
dart run build_runner build -d
dart format .
flutter analyze
flutter test
```

Tests use injected fake services and HTTP clients. They cover bootstrap contracts,
error messages, pending-role restrictions, reconnect synchronization, retry,
credential cleanup, duplicate submission prevention, and large-text layouts.

## Separate detector target

The merged camera detector is preserved separately. Run flutter run -t lib/detector_main.dart to launch it. See DETECTOR.md for its setup and tests.

Home scans are confirmed by the server through `ConfirmSpawn`; the countdown remains visible, and shooting stays disabled until refreshed server state allows it. A scan that returns after automatic respawn is ignored. `respawnAt` is the automatic deadline, not a restriction on scanning.

The lobby creator can toggle **Allow base-scan respawn** before starting. Automatic respawn remains 10 seconds either way. Missing bases produce a warning but do not prevent starting. The backend persists `allowBaseScanRespawn` (default true); apply the BaseScanToggle migration when upgrading.
