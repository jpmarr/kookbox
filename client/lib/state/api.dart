import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/browser.dart';
import 'providers.dart';

DateTime? parseTime(Object? v) => switch (v) {
  final String s => DateTime.tryParse(s),
  final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
  _ => null,
};

/// How far the server clock is ahead of this one, from a `serverNow` field.
Duration serverOffset(DateTime? serverNow) =>
    serverNow?.difference(clock.now()) ?? Duration.zero;

String _room(String slug) => '/api/rooms/${Uri.encodeComponent(slug)}';

class PairingCode {
  const PairingCode({
    required this.code,
    required this.pollToken,
    required this.url,
    required this.expiresAt,
  });

  final String code;
  final String pollToken;
  final String url;
  final DateTime? expiresAt;
}

enum JoinMode {
  rotating,
  frozen,
  hidden;

  static JoinMode parse(Object? v) =>
      values.firstWhere((m) => m.name == v, orElse: () => rotating);
}

class JoinSettings {
  const JoinSettings({this.mode = JoinMode.rotating, this.approval = false});

  final JoinMode mode;
  final bool approval;
}

class JoinCode {
  const JoinCode({
    required this.mode,
    this.approval = false,
    this.url,
    this.expiresAt,
    this.rotatesAt,
    this.serverNow,
  });

  final JoinMode mode;
  final bool approval;
  final String? url;
  final DateTime? expiresAt;
  final DateTime? rotatesAt;
  final DateTime? serverNow;

  /// The same code with its times moved onto a clock [by] behind the server's.
  JoinCode shifted(Duration by) => JoinCode(
    mode: mode,
    approval: approval,
    url: url,
    expiresAt: expiresAt?.subtract(by),
    rotatesAt: rotatesAt?.subtract(by),
  );

  bool expired(DateTime now) => expiresAt != null && !now.isBefore(expiresAt!);
}

class JoinRequest {
  const JoinRequest({
    this.id,
    required this.userId,
    required this.name,
    this.avatar,
    this.createdAt,
  });

  final Object? id;
  final String userId;
  final String name;
  final String? avatar;
  final DateTime? createdAt;
}

class Handoff {
  const Handoff({required this.url, required this.expiresAt, this.serverNow});

  final String url;
  final DateTime? expiresAt;
  final DateTime? serverNow;

  DateTime? get localExpiresAt => expiresAt?.subtract(serverOffset(serverNow));
}

class HandoffPreview {
  const HandoffPreview({required this.userId, required this.name, this.avatar});

  final String userId;
  final String name;
  final String? avatar;
}

class DeviceInfo {
  const DeviceInfo({
    required this.id,
    required this.label,
    this.lastSeenAt,
    this.current = false,
  });

  final String id;
  final String label;
  final DateTime? lastSeenAt;
  final bool current;
}

class PasskeyInfo {
  const PasskeyInfo({
    required this.id,
    required this.name,
    this.createdAt,
    this.lastUsedAt,
    this.otherAddress,
  });

  final String id;
  final String name;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;
  final String? otherAddress;

  static PasskeyInfo fromJson(Map<Object?, Object?> b) => PasskeyInfo(
    id: b['id'] as String? ?? '',
    name: b['name'] as String? ?? '',
    createdAt: parseTime(b['createdAt']),
    lastUsedAt: parseTime(b['lastUsedAt']),
    otherAddress: b['otherAddress'] as String?,
  );
}

/// Fetch ahead of the tap: Safari refuses WebAuthn once a network round trip
/// separates it from the gesture.
class PasskeyCeremony {
  const PasskeyCeremony(this.json, this.expiresAt);

  final Map<String, Object?> json;
  final DateTime expiresAt;

  bool get fresh =>
      clock.now().isBefore(expiresAt.subtract(const Duration(seconds: 30)));

  Map<String, Object?> get options =>
      (json['options'] as Map? ?? const {}).cast<String, Object?>();
  String get id => json['ceremony'] as String? ?? '';
}

enum SourceHealth { ready, configured, unavailable, checking, off }

class MusicSourceStatus {
  const MusicSourceStatus({
    required this.id,
    required this.label,
    required this.status,
    this.detail = '',
  });

  final String id;
  final String label;
  final SourceHealth status;
  final String detail;
}

enum SpeakerState { free, busy, tv, playing, starting, paused, unknown }

class SonosSpeaker {
  const SonosSpeaker({
    required this.uuid,
    required this.name,
    this.size = 1,
    this.pair = false,
    this.state = SpeakerState.unknown,
    this.chosen = false,
    this.room = '',
  });

  final String uuid;
  final String name;
  final int size;
  final bool pair;
  final SpeakerState state;
  final bool chosen;

  /// The other room that plays on it.
  final String room;
}

class RoomSpeaker {
  const RoomSpeaker({
    this.problem = '',
    this.fixed = false,
    this.missing = '',
    this.speakers = const [],
  });

  final String problem;
  final bool fixed;

  /// The chosen speaker's name when it can't be found.
  final String missing;
  final List<SonosSpeaker> speakers;
}

class SpotifyStatus {
  const SpotifyStatus({
    this.configured = true,
    this.clientId = '',
    this.clientIdFromEnv = false,
    this.linked = false,
    this.relinkNeeded = false,
    this.extraScopes = const [],
    this.expiresAt,
    this.quotaUntil,
    this.termsAcked = false,
    this.termsVersion = '',
    this.policyUrl = '',
    this.redirectUri = '',
    this.linkHere = false,
    this.linkFrom = '',
    this.playlistsGranted = false,
  });

  final bool configured;
  final String clientId;

  /// Whether KOOKBOX_SPOTIFY_CLIENT_ID sets the client ID, so the app can't change it.
  final bool clientIdFromEnv;
  final bool linked;
  final bool relinkNeeded;
  final List<String> extraScopes;
  final DateTime? expiresAt;
  final DateTime? quotaUntil;
  final bool termsAcked;
  final String termsVersion;
  final String policyUrl;
  final String redirectUri;

  /// Whether a link started from this page can complete.
  final bool linkHere;

  /// The origin to open Kookbox at to link Spotify.
  final String linkFrom;

  /// Whether the link lets Kookbox read the account's playlists.
  final bool playlistsGranted;

  bool expiresSoon(DateTime now) =>
      expiresAt != null &&
      expiresAt!.difference(now) < const Duration(days: 14);
}

class SpotifyPlaylist {
  const SpotifyPlaylist({
    required this.id,
    required this.name,
    this.owner = '',
    this.collaborative = false,
    this.tracks = 0,
    this.importable = false,
  });

  final String id;
  final String name;
  final String owner;
  final bool collaborative;
  final int tracks;

  /// Whether Spotify shares its tracks: the account owns it or collaborates on it.
  final bool importable;
}

class SpotifyPlaylistPage {
  const SpotifyPlaylistPage(this.playlists, {this.more = false, this.next = 0});

  final List<SpotifyPlaylist> playlists;
  final bool more;

  final int next;
}

enum PlaylistImportState { idle, running, done, failed, cancelled }

class PlaylistImport {
  const PlaylistImport({
    this.id = 0,
    this.state = PlaylistImportState.idle,
    this.playlist = '',
    this.tags = const [],
    this.total = 0,
    this.done = 0,
    this.added = 0,
    this.existing = 0,
    this.skipped = 0,
    this.untagged = 0,
    this.error = '',
  });

  factory PlaylistImport.fromJson(Map<Object?, Object?> m) => PlaylistImport(
    id: (m['id'] as num?)?.toInt() ?? 0,
    state: PlaylistImportState.values.firstWhere(
      (s) => s.name == m['state'],
      orElse: () => PlaylistImportState.idle,
    ),
    playlist: m['playlist'] as String? ?? '',
    tags: [
      for (final t in m['tags'] as List? ?? const [])
        if (t is String) t,
    ],
    total: (m['total'] as num?)?.toInt() ?? 0,
    done: (m['done'] as num?)?.toInt() ?? 0,
    added: (m['added'] as num?)?.toInt() ?? 0,
    existing: (m['existing'] as num?)?.toInt() ?? 0,
    skipped: (m['skipped'] as num?)?.toInt() ?? 0,
    untagged: (m['untagged'] as num?)?.toInt() ?? 0,
    error: m['error'] as String? ?? '',
  );

  final int id;
  final PlaylistImportState state;
  final String playlist;
  final List<String> tags;
  final int total;
  final int done;
  final int added;
  final int existing;
  final int skipped;
  final int untagged;
  final String error;

  bool get running => state == PlaylistImportState.running;
}

class RoomSpotify {
  const RoomSpotify({
    this.configured = true,
    this.available = false,
    this.reason = '',
    this.canManage = false,
    this.venueUse = false,
    this.enabled,
    this.deviceId,
    this.deviceName,
  });

  final bool configured;
  final bool available;
  final String reason;
  final bool canManage;
  final bool venueUse;

  /// Null unless the caller is the server owner.
  final bool? enabled;
  final String? deviceId;
  final String? deviceName;
}

class SpotifyDevice {
  const SpotifyDevice({
    required this.id,
    required this.name,
    this.type = '',
    this.active = false,
  });

  final String id;
  final String name;
  final String type;
  final bool active;
}

class RoomMember {
  const RoomMember({
    required this.userId,
    required this.name,
    this.avatar,
    this.description = '',
    this.role = '',
    this.permissions = const [],
    this.overrides = const {},
    this.display = false,
    this.former = false,
    this.publicRatings = false,
    this.manage,
  });

  factory RoomMember.fromJson(Map<Object?, Object?> m) {
    final overrides = m['overrides'];
    final manage = m['manage'];
    return RoomMember(
      userId: m['userId'] as String? ?? '',
      name: m['name'] as String? ?? '',
      avatar: m['avatar'] as String?,
      description: m['description'] as String? ?? '',
      role: m['role'] as String? ?? '',
      permissions: [
        for (final p in m['permissions'] as List? ?? const []) p as String,
      ],
      overrides: {
        if (overrides is Map)
          for (final e in overrides.entries)
            if (e.value is bool) e.key as String: e.value as bool,
      },
      display: m['display'] == true,
      former: m['former'] == true,
      publicRatings: m['publicRatings'] == true,
      manage: manage is Map ? MemberManage.fromJson(manage) : null,
    );
  }

  final String userId;
  final String name;
  final String? avatar;
  final String description;

  /// Other listeners may filter the library by this member's ratings.
  final bool publicRatings;

  final String role;
  final List<String> permissions;

  /// Per-permission allow (true) or deny (false) on top of the role.
  final Map<String, bool> overrides;
  final bool display;

  /// No longer a member, but still banned from the room.
  final bool former;

  final MemberManage? manage;
}

class MemberManage {
  const MemberManage({
    this.ban = false,
    this.edit = false,
    this.roles = const [],
    this.grantable = const [],
  });

  factory MemberManage.fromJson(Map<Object?, Object?> m) => MemberManage(
    ban: m['ban'] == true,
    edit: m['edit'] == true,
    roles: [for (final r in m['roles'] as List? ?? const []) r as String],
    grantable: [
      for (final p in m['grantable'] as List? ?? const []) p as String,
    ],
  );

  final bool ban;
  final bool edit;

  final List<String> roles;

  /// Permissions the caller may allow as overrides.
  final List<String> grantable;
}

class KookboxApi {
  KookboxApi(this._browser);

  final Browser _browser;

  Future<ApiResponse> _call(
    String method,
    String path, [
    Map<String, Object?>? body,
    Set<int> ok = const {200},
  ]) async {
    final res = await _browser.api(method, path, body);
    if (!ok.contains(res.status)) {
      throw ApiError(res.status, apiErrorMessage(res), res.body);
    }
    return res;
  }

  Future<PairingCode> startPairing() async {
    final b = (await _call('POST', '/api/display/pair', const {})).body;
    return PairingCode(
      code: b['code'] as String? ?? '',
      pollToken: b['pollToken'] as String? ?? '',
      url: b['url'] as String? ?? '',
      expiresAt: parseTime(b['expiresAt']),
    );
  }

  /// Returns the paired room once approved, or null while still waiting.
  Future<String?> claimPairing(
    String pollToken, {
    required String as,
    bool replace = false,
  }) async {
    final res = await _call(
      'POST',
      '/api/display/pair/claim',
      {'pollToken': pollToken, 'replace': replace, 'as': as},
      const {200, 202},
    );
    return res.status == 200 ? res.body['room'] as String? ?? '' : null;
  }

  Future<DateTime?> previewPairing(String code) async {
    final b = (await _call('POST', '/api/display/pair/preview', {
      'code': code,
    })).body;
    return parseTime(b['expiresAt']);
  }

  Future<void> approvePairing(String code, String room) => _call(
    'POST',
    '/api/display/pair/approve',
    {'code': code, 'room': room},
    const {200, 204},
  );

  Future<JoinCode> joinCode(String room) async {
    final b = (await _call('POST', '${_room(room)}/join-code', const {})).body;
    return JoinCode(
      mode: JoinMode.parse(b['mode']),
      approval: b['approval'] == true,
      url: b['url'] as String?,
      expiresAt: parseTime(b['expiresAt']),
      rotatesAt: parseTime(b['rotatesAt']),
      serverNow: parseTime(b['serverNow']),
    );
  }

  Future<JoinSettings> joinSettings(String room) async {
    final b = (await _call('GET', '${_room(room)}/join-settings')).body;
    return JoinSettings(
      mode: JoinMode.parse(b['mode']),
      approval: b['approval'] == true,
    );
  }

  Future<void> setJoinSettings(String room, {JoinMode? mode, bool? approval}) =>
      _call(
        'PUT',
        '${_room(room)}/join-settings',
        {'mode': ?mode?.name, 'approval': ?approval},
        const {200, 204},
      );

  Future<String> newStreamLink(String room) async {
    final b = (await _call('POST', '${_room(room)}/stream-key', const {})).body;
    return b['url'] as String? ?? '';
  }

  Future<List<JoinRequest>> joinRequests(String room) async {
    final b = (await _call('GET', '${_room(room)}/join-requests')).body;
    return [
      for (final r in b['requests'] as List? ?? const [])
        if (r is Map)
          JoinRequest(
            id: r['id'],
            userId: r['userId'] as String? ?? '',
            name: r['name'] as String? ?? '',
            avatar: r['avatar'] as String?,
            createdAt: parseTime(r['createdAt']),
          ),
    ];
  }

  Future<List<RoomMember>> members(String room) async {
    final b = (await _call('GET', '${_room(room)}/members')).body;
    return [
      for (final m in b['members'] as List? ?? const [])
        if (m is Map) RoomMember.fromJson(m),
    ];
  }

  /// A null override value clears that override.
  Future<void> setMember(
    String room,
    String user, {
    String? role,
    Map<String, bool?>? overrides,
  }) => _call(
    'PUT',
    '${_room(room)}/members/${Uri.encodeComponent(user)}',
    {'role': ?role, 'overrides': ?overrides},
    const {200, 204},
  );

  Future<void> removeMember(String room, String user) => _call(
    'DELETE',
    '${_room(room)}/members/${Uri.encodeComponent(user)}',
    null,
    const {200, 204},
  );

  /// Null fields are left alone; an empty avatar clears it.
  Future<void> updateProfile({
    String? name,
    String? avatar,
    String? description,
    bool? publicRatings,
  }) => _call('PUT', '/api/me/profile', {
    'name': ?name,
    'avatar': ?avatar,
    'description': ?description,
    'publicRatings': ?publicRatings,
  });

  Future<void> setPicture(Uint8List image) =>
      _call('POST', '/api/me/picture', {'data': base64Encode(image)});

  Future<void> removePicture() => _call('DELETE', '/api/me/picture');

  Future<void> removeMemberPicture(String room, String userId) => _call(
    'DELETE',
    '${_room(room)}/members/${Uri.encodeComponent(userId)}/picture',
  );

  Future<void> decideJoinRequest(
    String room,
    JoinRequest request,
    bool approve,
  ) => _call(
    'POST',
    '${_room(room)}/join-requests/${Uri.encodeComponent(request.userId)}',
    {'approve': approve, 'id': request.id},
    const {200, 204},
  );

  Future<Handoff> createHandoff() async {
    final b = (await _call('POST', '/api/me/handoff', const {})).body;
    return Handoff(
      url: b['url'] as String? ?? '',
      expiresAt: parseTime(b['expiresAt']),
      serverNow: parseTime(b['serverNow']),
    );
  }

  Future<HandoffPreview> previewHandoff(String token) async {
    final b = (await _call('POST', '/api/handoff/preview', {
      'token': token,
    })).body;
    return HandoffPreview(
      userId: b['userId'] as String? ?? '',
      name: b['name'] as String? ?? '',
      avatar: b['avatar'] as String?,
    );
  }

  /// The owner a forced owner link signs in as; null for any other link.
  Future<HandoffPreview?> previewInvite(String token) async {
    final b = (await _call('POST', '/api/join/preview', {'token': token})).body;
    if (b['signInAs'] case final Map<String, Object?> o) {
      return HandoffPreview(
        userId: o['userId'] as String? ?? '',
        name: o['name'] as String? ?? '',
        avatar: o['avatar'] as String?,
      );
    }
    return null;
  }

  /// Null when the server has passkeys off.
  Future<PasskeyCeremony?> beginPasskeySignIn() async {
    final res = await _call('POST', '/api/passkey/begin', const {}, const {
      200,
      404,
    });
    return res.status == 404 ? null : _ceremony(res.body);
  }

  Future<PasskeyCeremony> beginPasskeyRegistration() async => _ceremony(
    (await _call('POST', '/api/me/passkeys/register/begin', const {})).body,
  );

  PasskeyCeremony _ceremony(Map<String, Object?> b) {
    final ttl = parseTime(b['expiresAt'])
        ?.difference(parseTime(b['serverNow']) ?? clock.now());
    final life = ttl == null || ttl.isNegative
        ? const Duration(minutes: 5)
        : ttl;
    return PasskeyCeremony(b, clock.now().add(life));
  }

  Future<PasskeyInfo> finishPasskeyRegistration(
    PasskeyCeremony ceremony,
    Map<String, Object?> credential,
    String name,
  ) async {
    final b = (await _call(
      'POST',
      '/api/me/passkeys/register/finish',
      {'ceremony': ceremony.id, 'credential': credential, 'name': name},
      const {201},
    )).body;
    return PasskeyInfo.fromJson(b);
  }

  Future<List<PasskeyInfo>> passkeys() async {
    final b = (await _call('GET', '/api/me/passkeys')).body;
    return [
      for (final p in b['passkeys'] as List? ?? const [])
        if (p is Map) PasskeyInfo.fromJson(p),
    ];
  }

  Future<void> renamePasskey(String id, String name) => _call(
    'PUT',
    '/api/me/passkeys/${Uri.encodeComponent(id)}',
    {'name': name},
    const {204},
  );

  Future<void> removePasskey(String id) => _call(
    'DELETE',
    '/api/me/passkeys/${Uri.encodeComponent(id)}',
    null,
    const {204},
  );

  Future<List<DeviceInfo>> devices() async {
    final b = (await _call('GET', '/api/me/devices')).body;
    return [
      for (final d in b['devices'] as List? ?? const [])
        if (d is Map)
          DeviceInfo(
            id: d['id'] as String? ?? '',
            label: d['label'] as String? ?? '',
            lastSeenAt: parseTime(d['lastSeenAt']),
            current: d['current'] == true,
          ),
    ];
  }

  Future<List<MusicSourceStatus>> musicSources() async {
    final b = (await _call('GET', '/api/sources')).body;
    return [
      for (final s in b['sources'] as List? ?? const [])
        if (s is Map)
          MusicSourceStatus(
            id: s['id'] as String? ?? '',
            label: s['label'] as String? ?? '',
            status:
                SourceHealth.values.asNameMap()[s['status']] ??
                SourceHealth.unavailable,
            detail: s['detail'] as String? ?? '',
          ),
    ];
  }

  Future<SpotifyStatus> spotifyStatus() async {
    final b = (await _call('GET', '/api/spotify')).body;
    return SpotifyStatus(
      configured: b['configured'] != false,
      clientId: b['clientId'] as String? ?? '',
      clientIdFromEnv: b['clientIdFromEnv'] == true,
      linked: b['linked'] == true,
      relinkNeeded: b['relinkNeeded'] == true,
      extraScopes: [
        for (final s in b['extraScopes'] as List? ?? const [])
          if (s is String) s,
      ],
      expiresAt: parseTime(b['expiresAt']),
      quotaUntil: parseTime(b['quotaUntil']),
      termsAcked: b['termsAcked'] == true,
      termsVersion: b['termsVersion'] as String? ?? '',
      policyUrl: b['policyUrl'] as String? ?? '',
      redirectUri: b['redirectUri'] as String? ?? '',
      linkHere: b['linkHere'] == true,
      linkFrom: b['linkFrom'] as String? ?? '',
      playlistsGranted: b['playlistsGranted'] == true,
    );
  }

  Future<SpotifyPlaylistPage> spotifyPlaylists({int offset = 0}) async {
    final b = (await _call(
      'GET',
      '/api/spotify/playlists?offset=$offset',
    )).body;
    return SpotifyPlaylistPage(
      [
        for (final p in b['playlists'] as List? ?? const [])
          if (p is Map)
            SpotifyPlaylist(
              id: p['id'] as String? ?? '',
              name: p['name'] as String? ?? '',
              owner: p['owner'] as String? ?? '',
              collaborative: p['collaborative'] == true,
              tracks: (p['tracks'] as num?)?.toInt() ?? 0,
              importable: p['importable'] == true,
            ),
      ],
      more: b['more'] == true,
      next: (b['next'] as num?)?.toInt() ?? 0,
    );
  }

  /// Starts importing a playlist, by id or link, tagging every track with [tags].
  Future<PlaylistImport> importSpotifyPlaylist(
    String playlist,
    List<String> tags,
  ) async => PlaylistImport.fromJson(
    (await _call(
      'POST',
      '/api/spotify/imports',
      {'playlist': playlist, 'tags': tags},
      const {202},
    )).body,
  );

  Future<PlaylistImport> importSpotifyAlbum(String albumId) async =>
      PlaylistImport.fromJson(
        (await _call(
          'POST',
          '/api/spotify/imports',
          {'album': albumId},
          const {202},
        )).body,
      );

  Future<PlaylistImport> spotifyImport() async => PlaylistImport.fromJson(
    (await _call('GET', '/api/spotify/imports/current')).body,
  );

  Future<void> cancelSpotifyImport(int id) => _call(
    'DELETE',
    '/api/spotify/imports/current?id=$id',
    null,
    const {204, 409},
  );

  Future<void> acknowledgeSpotifyTerms() =>
      _call('POST', '/api/spotify/terms', const {}, const {204});

  Future<String> beginSpotifyLink() async =>
      (await _call('POST', '/api/spotify/link', const {})).body['url']
          as String? ??
      '';

  Future<void> unlinkSpotify() =>
      _call('DELETE', '/api/spotify', null, const {204});

  /// Saves the Spotify app's client ID; an empty one turns Spotify off. Either unlinks Spotify.
  Future<void> setSpotifyClientId(String id) =>
      _call('PUT', '/api/spotify/client', {'clientId': id}, const {204});

  /// Null when the server has Spotify switched off.
  Future<RoomSpeaker> roomSpeaker(String room, {bool look = false}) async {
    final b = (await _call(
      'GET',
      '${_room(room)}/speaker${look ? '?look=1' : ''}',
    )).body;
    return RoomSpeaker(
      problem: b['problem'] as String? ?? '',
      fixed: b['fixed'] == true,
      missing: b['missing'] as String? ?? '',
      speakers: [
        for (final s in b['speakers'] as List? ?? const [])
          if (s is Map)
            SonosSpeaker(
              uuid: s['uuid'] as String? ?? '',
              name: s['name'] as String? ?? '',
              size: (s['size'] as num?)?.toInt() ?? 1,
              pair: s['pair'] == true,
              state:
                  SpeakerState.values.asNameMap()[s['state']] ??
                  SpeakerState.unknown,
              chosen: s['chosen'] == true,
              room: s['room'] as String? ?? '',
            ),
      ],
    );
  }

  Future<void> setRoomSpeaker(String room, String uuid) =>
      _call('PUT', '${_room(room)}/speaker', {'uuid': uuid}, const {204});

  Future<RoomSpotify?> roomSpotify(String room) async {
    final res = await _call('GET', '${_room(room)}/spotify', null, const {
      200,
      404,
    });
    if (res.status == 404) return null;
    final b = res.body;
    return RoomSpotify(
      configured: b['configured'] != false,
      available: b['available'] == true,
      reason: b['reason'] as String? ?? '',
      canManage: b['canManage'] == true,
      venueUse: b['venueUse'] == true,
      enabled: b['enabled'] as bool?,
      deviceId: b['deviceId'] as String?,
      deviceName: b['deviceName'] as String?,
    );
  }

  Future<List<SpotifyDevice>> spotifyDevices(String room) async {
    final b = (await _call('GET', '${_room(room)}/spotify/devices')).body;
    return [
      for (final d in b['devices'] as List? ?? const [])
        if (d is Map)
          SpotifyDevice(
            id: d['id'] as String? ?? '',
            name: d['name'] as String? ?? '',
            type: d['type'] as String? ?? '',
            active: d['active'] == true,
          ),
    ];
  }

  Future<void> setRoomSpotify(
    String room, {
    SpotifyDevice? device,
    bool? enabled,
    bool? venueUse,
  }) => _call(
    'PUT',
    '${_room(room)}/spotify',
    {
      'deviceId': ?device?.id,
      'deviceName': ?device?.name,
      'enabled': ?enabled,
      'venueUse': ?venueUse,
    },
    const {204},
  );

  Future<void> revokeDevice(String id) => _call(
    'DELETE',
    '/api/me/devices/${Uri.encodeComponent(id)}',
    null,
    const {204},
  );
}

/// Spotify availability for a room. It refreshes every minute so guests see the host's changes.
final roomSpotifyProvider = FutureProvider.autoDispose
    .family<RoomSpotify?, String>((ref, room) async {
      final refresh = Timer(const Duration(minutes: 1), ref.invalidateSelf);
      ref.onDispose(refresh.cancel);
      try {
        return await ref.read(apiProvider).roomSpotify(room);
      } on ApiError {
        return null;
      }
    });

final roomMembersProvider = FutureProvider.autoDispose
    .family<Map<String, RoomMember>, String>(retry: _noRetryWhenForbidden, (
      ref,
      room,
    ) async {
      try {
        final members = await ref.read(apiProvider).members(room);
        return {for (final m in members) m.userId: m};
      } on ApiError catch (e) {
        if (e.status == 403) rethrow;
        return const {};
      }
    });

final apiProvider = Provider<KookboxApi>(
  (ref) => KookboxApi(ref.read(browserProvider)),
);

Duration? _noRetryWhenForbidden(int count, Object error) =>
    error is ApiError && error.status == 403
    ? null
    : ProviderContainer.defaultRetry(count, error);
