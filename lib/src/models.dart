import 'package:json_annotation/json_annotation.dart';

part 'models.g.dart';

/// Roles granted by the backend; pending credentials cannot open the hub.
enum SessionRole { admin, player, pending }

/// REST response when an administrator creates a session.
@JsonSerializable(createToJson: false, checked: true)
class CreatedSession {
  /// Creates the session credentials returned by the server.
  const CreatedSession({
    required this.sessionId,
    required this.sessionCode,
    required this.joinQrPayload,
    required this.adminToken,
  });

  /// Parses the API's camelCase contract.
  factory CreatedSession.fromJson(Map<String, dynamic> json) =>
      _$CreatedSessionFromJson(json);

  /// Opaque server session identifier.
  final String sessionId;

  /// Human-readable joining code supplied by the server.
  final String sessionCode;

  /// Reserved for future QR display; not rendered in this version.
  final String joinQrPayload;

  /// Session-scoped administrator credential.
  final String adminToken;
}

/// REST response granting pending access, not a player credential.
@JsonSerializable(createToJson: false, checked: true)
class JoinedSession {
  /// Creates pending session access from a successful join.
  const JoinedSession({
    required this.sessionId,
    required this.accessToken,
    required this.role,
  });

  /// Parses the API's camelCase response.
  factory JoinedSession.fromJson(Map<String, dynamic> json) =>
      _$JoinedSessionFromJson(json);

  /// Session to which the pending credential belongs.
  final String sessionId;

  /// Authorizes device linking only, not hub connections.
  final String accessToken;

  /// Role explicitly returned by the backend.
  final SessionRole role;
}

typedef TeamResult = ({String teamId, int points});

List<TeamResult> readStandings(Object? score) {
  final rows = score is Map ? score['teams'] : null;
  final result = <TeamResult>[];
  if (rows is List) {
    for (final row in rows) {
      if (row case {'teamId': final String id, 'eliminations': final int points}
          when points >= 0) {
        result.add((teamId: id, points: points));
      }
    }
  }
  return result..sort((a, b) {
    final byScore = b.points.compareTo(a.points);
    return byScore == 0 ? a.teamId.compareTo(b.teamId) : byScore;
  });
}

/// Current state returned by GetGameState; an unlinked admin has no self.
@JsonSerializable(createToJson: false, checked: true)
class GameSnapshot {
  /// Creates the state visible to the authenticated administrator.
  const GameSnapshot({
    required this.sessionId,
    required this.status,
    required this.mappingVersion,
    required this.config,
    required this.players,
    required this.serverTime,
    this.self,
    this.standings = const [],
  });

  /// Parses a GetGameState response.
  factory GameSnapshot.fromJson(Map<String, dynamic> json) =>
      _$GameSnapshotFromJson(json);

  /// Session owning this snapshot.
  final String sessionId;

  @JsonKey(name: 'score', fromJson: readStandings)
  final List<TeamResult> standings;

  /// Server phase: lobby, running, or ended.
  final String status;

  /// Mapping version required by this snapshot.
  final int mappingVersion;

  /// Server configuration, retained without editing in this phase.
  final Map<String, dynamic> config;

  /// Player states visible under the session's visibility policy.
  final List<Map<String, dynamic>> players;

  /// Server timestamp in ISO 8601 UTC format.
  final String serverTime;

  /// Null until the administrator is also linked to a player.
  final Map<String, dynamic>? self;
}

/// Versioned lookup retained for initial reads and reconnect recovery.
@JsonSerializable(createToJson: false, checked: true)
class MappingTable {
  /// Creates a versioned, session-scoped mapping cache.
  const MappingTable({
    required this.sessionId,
    required this.version,
    required this.markers,
    required this.teams,
  });

  /// Parses a GetMappingTable response.
  factory MappingTable.fromJson(Map<String, dynamic> json) =>
      _$MappingTableFromJson(json);

  /// Session owning these mappings.
  final String sessionId;

  /// Monotonically increasing server revision.
  final int version;

  /// Player and spawn marker records; detection is deferred.
  final List<MarkerMapping> markers;

  /// Teams referenced by the marker records.
  final List<LobbyTeam> teams;
}

/// Team identity as returned by the server's mapping table.
@JsonSerializable(createToJson: false, checked: true)
class LobbyTeam {
  /// Creates a team for display and roster selection.
  const LobbyTeam({
    required this.teamId,
    required this.name,
    required this.color,
  });

  /// Parses the backend TeamInfo contract.
  factory LobbyTeam.fromJson(Map<String, dynamic> json) =>
      _$LobbyTeamFromJson(json);

  /// Stable team identifier within a session.
  final String teamId;

  /// Display name chosen at session creation.
  final String name;

  /// Server-supplied hexadecimal color.
  final String color;
}

/// Distinguishes player entries from spawn entries in the mapping table.
enum MarkerKind { player, spawn }

/// A single marker per player, matching the implemented backend contract.
@JsonSerializable(createToJson: false, checked: true)
class MarkerMapping {
  /// Creates a player or spawn point mapping.
  const MarkerMapping({
    required this.markerId,
    required this.kind,
    this.playerId,
    this.nickname,
    this.spawnPointId,
    this.name,
    this.teamId,
  });

  /// Parses the implemented MarkerMapping contract.
  factory MarkerMapping.fromJson(Map<String, dynamic> json) =>
      _$MarkerMappingFromJson(json);

  /// Marker associated with this entry.
  final int markerId;

  /// Determines which identity fields apply.
  final MarkerKind kind;

  /// Player identity for player entries.
  final String? playerId;

  /// Player display name.
  final String? nickname;

  /// Spawn identity for spawn entries.
  final String? spawnPointId;

  /// Spawn display name.
  final String? name;

  /// Assigned team, or null for a neutral spawn.
  final String? teamId;
}

/// Credentials live only for the current app session and are never displayed.
class SessionAccess {
  /// Retains the bootstrap response for the current app lifetime.
  const SessionAccess({
    required this.sessionId,
    required this.sessionCode,
    required this.token,
    required this.role,
    this.joinQrPayload,
    this.player,
  });

  /// Session used to validate incoming snapshots.
  final String sessionId;

  /// Code entered by the user or generated by the server.
  final String sessionCode;

  /// Secret credential; never persisted, logged, or placed in routes.
  final String token;

  /// Authority granted by the backend.
  final SessionRole role;

  /// Whether this credential permits administrator operations.
  bool get isAdmin => role == SessionRole.admin;

  /// Whether the backend permits a live hub connection.
  bool get canConnect => role != SessionRole.pending;

  /// Optional creation metadata retained for future QR support.
  final String? joinQrPayload;

  /// Identity returned by successful device linking, if completed.
  final LinkedPlayer? player;
}

/// Authenticated player identity and replacement credential from device-link.
@JsonSerializable(createToJson: false, checked: true)
class LinkedPlayer {
  /// Creates the response from a successful marker-ID sign-in.
  const LinkedPlayer({
    required this.success,
    required this.playerId,
    required this.nickname,
    required this.teamId,
    required this.role,
    required this.upgradedToken,
  });

  /// Parses the backend DeviceLinkResponse contract.
  factory LinkedPlayer.fromJson(Map<String, dynamic> json) =>
      _$LinkedPlayerFromJson(json);

  /// Whether the backend accepted the device link.
  final bool success;

  /// Registered player ID associated with this device.
  final String playerId;

  /// Registered display name.
  final String nickname;

  /// Assigned team ID.
  final String teamId;

  /// Player role, or admin when the host links their own player.
  final SessionRole role;

  /// Replaces the pending or unlinked admin credential.
  final String upgradedToken;
}

/// Single-marker registration submitted by a connected host.
@JsonSerializable(createFactory: false)
class PlayerRegistrationRequest {
  /// Creates the RegisterPlayer request without any camera input.
  const PlayerRegistrationRequest({
    required this.nickname,
    required this.teamId,
    required this.markerId,
  });

  /// Serializes the backend's camelCase argument shape.
  Map<String, dynamic> toJson() => _$PlayerRegistrationRequestToJson(this);

  /// Trimmed nickname, 1–32 characters.
  final String nickname;

  /// Existing team within the current lobby.
  final String teamId;

  /// Marker ID; the server validates its configured dictionary range.
  final int markerId;
}
