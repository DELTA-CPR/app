# Game of Tag — session frontend

Flutter session creation and code-based joining, using the REST/SignalR contract
in the sibling backend project (`../be/AGENTS/SignalR_API_Spec.md`).

## Run

Set the backend origin when launching the app:

```sh
flutter pub get
flutter run --dart-define=BACKEND_BASE_URL=https://your-backend-host:port
```

There is no default server address. Without one, requests show a configuration
error. Use an address reachable from the target device: localhost on a phone or
emulator is not the development computer. Use a trusted HTTPS certificate;
this app does not bypass certificate validation or enable cleartext traffic.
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
- Hosts register players with a nickname, team, and one manually entered marker ID.
- Players enter that marker ID after joining. Device-link exchanges their pending
  token for a player token, then connects to SignalR. Hosts can also sign in as players.
- Hosts can release another player's device link so that player can sign in again.

Tokens are kept in memory only, excluded from routes and displayed text, and
cleared on leaving. Restarting the app returns to the welcome screen. Leaving
is local; it does not delete the server lobby or implement an undocumented logout
endpoint. A linked player who leaves may need the host to release their device
link before signing in again. No email/password authentication, computer vision,
or camera gameplay is included.

Starting a match applies the app's 10-second automatic respawn rule. The
lobby shows the server-authoritative player state, counts down an elimination,
and returns the player when the server reports the respawn. The server remains
responsible for timing and can still reject shots while a player is respawning.

JSON models follow the API's camelCase names, overriding the generic snake_case
rule for this integration. An unlinked administrator may have a null `self` in
the game snapshot. Team and player display uses the implemented single-marker
mapping contract rather than the older two-marker proposal.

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
