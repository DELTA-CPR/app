// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CreatedSession _$CreatedSessionFromJson(Map<String, dynamic> json) =>
    $checkedCreate('CreatedSession', json, ($checkedConvert) {
      final val = CreatedSession(
        sessionId: $checkedConvert('sessionId', (v) => v as String),
        sessionCode: $checkedConvert('sessionCode', (v) => v as String),
        joinQrPayload: $checkedConvert('joinQrPayload', (v) => v as String),
        adminToken: $checkedConvert('adminToken', (v) => v as String),
      );
      return val;
    });

JoinedSession _$JoinedSessionFromJson(Map<String, dynamic> json) =>
    $checkedCreate('JoinedSession', json, ($checkedConvert) {
      final val = JoinedSession(
        sessionId: $checkedConvert('sessionId', (v) => v as String),
        accessToken: $checkedConvert('accessToken', (v) => v as String),
        role: $checkedConvert(
          'role',
          (v) => $enumDecode(_$SessionRoleEnumMap, v),
        ),
      );
      return val;
    });

const _$SessionRoleEnumMap = {
  SessionRole.admin: 'admin',
  SessionRole.player: 'player',
  SessionRole.pending: 'pending',
};

GameSnapshot _$GameSnapshotFromJson(Map<String, dynamic> json) =>
    $checkedCreate('GameSnapshot', json, ($checkedConvert) {
      final val = GameSnapshot(
        sessionId: $checkedConvert('sessionId', (v) => v as String),
        status: $checkedConvert('status', (v) => v as String),
        mappingVersion: $checkedConvert(
          'mappingVersion',
          (v) => (v as num).toInt(),
        ),
        config: $checkedConvert('config', (v) => v as Map<String, dynamic>),
        players: $checkedConvert(
          'players',
          (v) => (v as List<dynamic>)
              .map((e) => e as Map<String, dynamic>)
              .toList(),
        ),
        serverTime: $checkedConvert('serverTime', (v) => v as String),
        self: $checkedConvert('self', (v) => v as Map<String, dynamic>?),
        standings: $checkedConvert(
          'score',
          (v) => v == null ? const [] : readStandings(v),
        ),
        homePowerUps: $checkedConvert(
          'homePowerUps',
          (v) => v == null ? const [] : readHomePowerUps(v),
        ),
        powerUpCatalog: $checkedConvert(
          'powerUpCatalog',
          (v) => v == null ? const [] : readHomePowerUps(v),
        ),
        enabledPowerUps: $checkedConvert(
          'enabledPowerUps',
          (v) => v == null ? const [] : readEnabledPowerUps(v),
        ),
        powerUpMarkers: $checkedConvert(
          'powerUpMarkers',
          (v) => v == null ? const [] : readPickupMarkers(v),
        ),
      );
      return val;
    }, fieldKeyMap: const {'standings': 'score'});

MappingTable _$MappingTableFromJson(Map<String, dynamic> json) =>
    $checkedCreate('MappingTable', json, ($checkedConvert) {
      final val = MappingTable(
        sessionId: $checkedConvert('sessionId', (v) => v as String),
        version: $checkedConvert('version', (v) => (v as num).toInt()),
        markers: $checkedConvert(
          'markers',
          (v) => (v as List<dynamic>)
              .map((e) => MarkerMapping.fromJson(e as Map<String, dynamic>))
              .toList(),
        ),
        teams: $checkedConvert(
          'teams',
          (v) => (v as List<dynamic>)
              .map((e) => LobbyTeam.fromJson(e as Map<String, dynamic>))
              .toList(),
        ),
      );
      return val;
    });

LobbyTeam _$LobbyTeamFromJson(Map<String, dynamic> json) =>
    $checkedCreate('LobbyTeam', json, ($checkedConvert) {
      final val = LobbyTeam(
        teamId: $checkedConvert('teamId', (v) => v as String),
        name: $checkedConvert('name', (v) => v as String),
        color: $checkedConvert('color', (v) => v as String),
      );
      return val;
    });

MarkerMapping _$MarkerMappingFromJson(Map<String, dynamic> json) =>
    $checkedCreate('MarkerMapping', json, ($checkedConvert) {
      final val = MarkerMapping(
        markerId: $checkedConvert('markerId', (v) => (v as num).toInt()),
        kind: $checkedConvert(
          'kind',
          (v) => $enumDecode(_$MarkerKindEnumMap, v),
        ),
        playerId: $checkedConvert('playerId', (v) => v as String?),
        nickname: $checkedConvert('nickname', (v) => v as String?),
        spawnPointId: $checkedConvert('spawnPointId', (v) => v as String?),
        name: $checkedConvert('name', (v) => v as String?),
        teamId: $checkedConvert('teamId', (v) => v as String?),
      );
      return val;
    });

const _$MarkerKindEnumMap = {
  MarkerKind.player: 'player',
  MarkerKind.spawn: 'spawn',
};

LinkedPlayer _$LinkedPlayerFromJson(Map<String, dynamic> json) =>
    $checkedCreate('LinkedPlayer', json, ($checkedConvert) {
      final val = LinkedPlayer(
        success: $checkedConvert('success', (v) => v as bool),
        playerId: $checkedConvert('playerId', (v) => v as String),
        nickname: $checkedConvert('nickname', (v) => v as String),
        teamId: $checkedConvert('teamId', (v) => v as String),
        role: $checkedConvert(
          'role',
          (v) => $enumDecode(_$SessionRoleEnumMap, v),
        ),
        upgradedToken: $checkedConvert('upgradedToken', (v) => v as String),
      );
      return val;
    });

Map<String, dynamic> _$PlayerRegistrationRequestToJson(
  PlayerRegistrationRequest instance,
) => <String, dynamic>{
  'nickname': instance.nickname,
  'teamId': instance.teamId,
  'markerId': instance.markerId,
};
