// This is a generated file - do not edit.
//
// Generated from kookbox/v1/event.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

import 'event.pbenum.dart';
import 'model.pb.dart' as $0;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'event.pbenum.dart';

enum Event_Body {
  snapshot,
  trackChanged,
  queueChanged,
  reload,
  pollStarted,
  pollVote,
  pollEnded,
  pollCancelled,
  transportChanged,
  volumeChanged,
  stallChanged,
  banned,
  unbanned,
  policyWindow,
  progressChanged,
  themeChanged,
  presenceChanged,
  memberChanged,
  roomEventsChanged,
  myRating,
  musicAdded,
  tagsChanged,
  heldChanged,
  notSet
}

class Event extends $pb.GeneratedMessage {
  factory Event({
    $core.String? roomId,
    $fixnum.Int64? seq,
    $fixnum.Int64? atUnixMs,
    Snapshot? snapshot,
    TrackChanged? trackChanged,
    QueueChanged? queueChanged,
    Reload? reload,
    PollStarted? pollStarted,
    PollVote? pollVote,
    PollEnded? pollEnded,
    PollCancelled? pollCancelled,
    TransportChanged? transportChanged,
    VolumeChanged? volumeChanged,
    StallChanged? stallChanged,
    Banned? banned,
    Unbanned? unbanned,
    PolicyWindow? policyWindow,
    ProgressChanged? progressChanged,
    ThemeChanged? themeChanged,
    PresenceChanged? presenceChanged,
    MemberChanged? memberChanged,
    RoomEventsChanged? roomEventsChanged,
    MyRating? myRating,
    MusicAdded? musicAdded,
    TagsChanged? tagsChanged,
    HeldChanged? heldChanged,
  }) {
    final result = Event._();
    if (roomId != null) result.roomId = roomId;
    if (seq != null) result.seq = seq;
    if (atUnixMs != null) result.atUnixMs = atUnixMs;
    if (snapshot != null) result.snapshot = snapshot;
    if (trackChanged != null) result.trackChanged = trackChanged;
    if (queueChanged != null) result.queueChanged = queueChanged;
    if (reload != null) result.reload = reload;
    if (pollStarted != null) result.pollStarted = pollStarted;
    if (pollVote != null) result.pollVote = pollVote;
    if (pollEnded != null) result.pollEnded = pollEnded;
    if (pollCancelled != null) result.pollCancelled = pollCancelled;
    if (transportChanged != null) result.transportChanged = transportChanged;
    if (volumeChanged != null) result.volumeChanged = volumeChanged;
    if (stallChanged != null) result.stallChanged = stallChanged;
    if (banned != null) result.banned = banned;
    if (unbanned != null) result.unbanned = unbanned;
    if (policyWindow != null) result.policyWindow = policyWindow;
    if (progressChanged != null) result.progressChanged = progressChanged;
    if (themeChanged != null) result.themeChanged = themeChanged;
    if (presenceChanged != null) result.presenceChanged = presenceChanged;
    if (memberChanged != null) result.memberChanged = memberChanged;
    if (roomEventsChanged != null) result.roomEventsChanged = roomEventsChanged;
    if (myRating != null) result.myRating = myRating;
    if (musicAdded != null) result.musicAdded = musicAdded;
    if (tagsChanged != null) result.tagsChanged = tagsChanged;
    if (heldChanged != null) result.heldChanged = heldChanged;
    return result;
  }

  Event._();

  factory Event.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Event()..mergeFromBuffer(data, registry);
  factory Event.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Event()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Event_Body> _Event_BodyByTag = {
    10: Event_Body.snapshot,
    11: Event_Body.trackChanged,
    12: Event_Body.queueChanged,
    13: Event_Body.reload,
    14: Event_Body.pollStarted,
    15: Event_Body.pollVote,
    16: Event_Body.pollEnded,
    17: Event_Body.pollCancelled,
    18: Event_Body.transportChanged,
    19: Event_Body.volumeChanged,
    20: Event_Body.stallChanged,
    21: Event_Body.banned,
    22: Event_Body.unbanned,
    23: Event_Body.policyWindow,
    24: Event_Body.progressChanged,
    25: Event_Body.themeChanged,
    26: Event_Body.presenceChanged,
    27: Event_Body.memberChanged,
    28: Event_Body.roomEventsChanged,
    29: Event_Body.myRating,
    30: Event_Body.musicAdded,
    31: Event_Body.tagsChanged,
    32: Event_Body.heldChanged,
    0: Event_Body.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Event',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Event.$_createMessage)
    ..oo(0, [
      10,
      11,
      12,
      13,
      14,
      15,
      16,
      17,
      18,
      19,
      20,
      21,
      22,
      23,
      24,
      25,
      26,
      27,
      28,
      29,
      30,
      31,
      32
    ])
    ..aOS(1, _omitFieldNames ? '' : 'roomId')
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'seq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(3, _omitFieldNames ? '' : 'atUnixMs')
    ..aOM<Snapshot>(10, _omitFieldNames ? '' : 'snapshot',
        subBuilder: Snapshot.$_createMessage)
    ..aOM<TrackChanged>(11, _omitFieldNames ? '' : 'trackChanged',
        subBuilder: TrackChanged.$_createMessage)
    ..aOM<QueueChanged>(12, _omitFieldNames ? '' : 'queueChanged',
        subBuilder: QueueChanged.$_createMessage)
    ..aOM<Reload>(13, _omitFieldNames ? '' : 'reload',
        subBuilder: Reload.$_createMessage)
    ..aOM<PollStarted>(14, _omitFieldNames ? '' : 'pollStarted',
        subBuilder: PollStarted.$_createMessage)
    ..aOM<PollVote>(15, _omitFieldNames ? '' : 'pollVote',
        subBuilder: PollVote.$_createMessage)
    ..aOM<PollEnded>(16, _omitFieldNames ? '' : 'pollEnded',
        subBuilder: PollEnded.$_createMessage)
    ..aOM<PollCancelled>(17, _omitFieldNames ? '' : 'pollCancelled',
        subBuilder: PollCancelled.$_createMessage)
    ..aOM<TransportChanged>(18, _omitFieldNames ? '' : 'transportChanged',
        subBuilder: TransportChanged.$_createMessage)
    ..aOM<VolumeChanged>(19, _omitFieldNames ? '' : 'volumeChanged',
        subBuilder: VolumeChanged.$_createMessage)
    ..aOM<StallChanged>(20, _omitFieldNames ? '' : 'stallChanged',
        subBuilder: StallChanged.$_createMessage)
    ..aOM<Banned>(21, _omitFieldNames ? '' : 'banned',
        subBuilder: Banned.$_createMessage)
    ..aOM<Unbanned>(22, _omitFieldNames ? '' : 'unbanned',
        subBuilder: Unbanned.$_createMessage)
    ..aOM<PolicyWindow>(23, _omitFieldNames ? '' : 'policyWindow',
        subBuilder: PolicyWindow.$_createMessage)
    ..aOM<ProgressChanged>(24, _omitFieldNames ? '' : 'progressChanged',
        subBuilder: ProgressChanged.$_createMessage)
    ..aOM<ThemeChanged>(25, _omitFieldNames ? '' : 'themeChanged',
        subBuilder: ThemeChanged.$_createMessage)
    ..aOM<PresenceChanged>(26, _omitFieldNames ? '' : 'presenceChanged',
        subBuilder: PresenceChanged.$_createMessage)
    ..aOM<MemberChanged>(27, _omitFieldNames ? '' : 'memberChanged',
        subBuilder: MemberChanged.$_createMessage)
    ..aOM<RoomEventsChanged>(28, _omitFieldNames ? '' : 'roomEventsChanged',
        subBuilder: RoomEventsChanged.$_createMessage)
    ..aOM<MyRating>(29, _omitFieldNames ? '' : 'myRating',
        subBuilder: MyRating.$_createMessage)
    ..aOM<MusicAdded>(30, _omitFieldNames ? '' : 'musicAdded',
        subBuilder: MusicAdded.$_createMessage)
    ..aOM<TagsChanged>(31, _omitFieldNames ? '' : 'tagsChanged',
        subBuilder: TagsChanged.$_createMessage)
    ..aOM<HeldChanged>(32, _omitFieldNames ? '' : 'heldChanged',
        subBuilder: HeldChanged.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Event clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Event copyWith(void Function(Event) updates) =>
      super.copyWith((message) => updates(message as Event)) as Event;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Event() / Event.new instead')
  static Event create() => Event._();
  static $pb.GeneratedMessage $_createMessage() => Event._();
  @$core.override
  Event createEmptyInstance() => Event._();
  @$core.pragma('dart2js:noInline')
  static Event getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Event>(Event.$_createMessage);
  static Event? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  @$pb.TagNumber(16)
  @$pb.TagNumber(17)
  @$pb.TagNumber(18)
  @$pb.TagNumber(19)
  @$pb.TagNumber(20)
  @$pb.TagNumber(21)
  @$pb.TagNumber(22)
  @$pb.TagNumber(23)
  @$pb.TagNumber(24)
  @$pb.TagNumber(25)
  @$pb.TagNumber(26)
  @$pb.TagNumber(27)
  @$pb.TagNumber(28)
  @$pb.TagNumber(29)
  @$pb.TagNumber(30)
  @$pb.TagNumber(31)
  @$pb.TagNumber(32)
  Event_Body whichBody() => _Event_BodyByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  @$pb.TagNumber(16)
  @$pb.TagNumber(17)
  @$pb.TagNumber(18)
  @$pb.TagNumber(19)
  @$pb.TagNumber(20)
  @$pb.TagNumber(21)
  @$pb.TagNumber(22)
  @$pb.TagNumber(23)
  @$pb.TagNumber(24)
  @$pb.TagNumber(25)
  @$pb.TagNumber(26)
  @$pb.TagNumber(27)
  @$pb.TagNumber(28)
  @$pb.TagNumber(29)
  @$pb.TagNumber(30)
  @$pb.TagNumber(31)
  @$pb.TagNumber(32)
  void clearBody() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.String get roomId => $_getSZ(0);
  @$pb.TagNumber(1)
  set roomId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get seq => $_getI64(1);
  @$pb.TagNumber(2)
  set seq($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSeq() => $_has(1);
  @$pb.TagNumber(2)
  void clearSeq() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get atUnixMs => $_getI64(2);
  @$pb.TagNumber(3)
  set atUnixMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAtUnixMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearAtUnixMs() => $_clearField(3);

  @$pb.TagNumber(10)
  Snapshot get snapshot => $_getN(3);
  @$pb.TagNumber(10)
  set snapshot(Snapshot value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasSnapshot() => $_has(3);
  @$pb.TagNumber(10)
  void clearSnapshot() => $_clearField(10);
  @$pb.TagNumber(10)
  Snapshot ensureSnapshot() => $_ensure(3);

  @$pb.TagNumber(11)
  TrackChanged get trackChanged => $_getN(4);
  @$pb.TagNumber(11)
  set trackChanged(TrackChanged value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasTrackChanged() => $_has(4);
  @$pb.TagNumber(11)
  void clearTrackChanged() => $_clearField(11);
  @$pb.TagNumber(11)
  TrackChanged ensureTrackChanged() => $_ensure(4);

  @$pb.TagNumber(12)
  QueueChanged get queueChanged => $_getN(5);
  @$pb.TagNumber(12)
  set queueChanged(QueueChanged value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasQueueChanged() => $_has(5);
  @$pb.TagNumber(12)
  void clearQueueChanged() => $_clearField(12);
  @$pb.TagNumber(12)
  QueueChanged ensureQueueChanged() => $_ensure(5);

  /// Connection-scoped: empty room_id, zero seq.
  @$pb.TagNumber(13)
  Reload get reload => $_getN(6);
  @$pb.TagNumber(13)
  set reload(Reload value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasReload() => $_has(6);
  @$pb.TagNumber(13)
  void clearReload() => $_clearField(13);
  @$pb.TagNumber(13)
  Reload ensureReload() => $_ensure(6);

  @$pb.TagNumber(14)
  PollStarted get pollStarted => $_getN(7);
  @$pb.TagNumber(14)
  set pollStarted(PollStarted value) => $_setField(14, value);
  @$pb.TagNumber(14)
  $core.bool hasPollStarted() => $_has(7);
  @$pb.TagNumber(14)
  void clearPollStarted() => $_clearField(14);
  @$pb.TagNumber(14)
  PollStarted ensurePollStarted() => $_ensure(7);

  @$pb.TagNumber(15)
  PollVote get pollVote => $_getN(8);
  @$pb.TagNumber(15)
  set pollVote(PollVote value) => $_setField(15, value);
  @$pb.TagNumber(15)
  $core.bool hasPollVote() => $_has(8);
  @$pb.TagNumber(15)
  void clearPollVote() => $_clearField(15);
  @$pb.TagNumber(15)
  PollVote ensurePollVote() => $_ensure(8);

  @$pb.TagNumber(16)
  PollEnded get pollEnded => $_getN(9);
  @$pb.TagNumber(16)
  set pollEnded(PollEnded value) => $_setField(16, value);
  @$pb.TagNumber(16)
  $core.bool hasPollEnded() => $_has(9);
  @$pb.TagNumber(16)
  void clearPollEnded() => $_clearField(16);
  @$pb.TagNumber(16)
  PollEnded ensurePollEnded() => $_ensure(9);

  @$pb.TagNumber(17)
  PollCancelled get pollCancelled => $_getN(10);
  @$pb.TagNumber(17)
  set pollCancelled(PollCancelled value) => $_setField(17, value);
  @$pb.TagNumber(17)
  $core.bool hasPollCancelled() => $_has(10);
  @$pb.TagNumber(17)
  void clearPollCancelled() => $_clearField(17);
  @$pb.TagNumber(17)
  PollCancelled ensurePollCancelled() => $_ensure(10);

  @$pb.TagNumber(18)
  TransportChanged get transportChanged => $_getN(11);
  @$pb.TagNumber(18)
  set transportChanged(TransportChanged value) => $_setField(18, value);
  @$pb.TagNumber(18)
  $core.bool hasTransportChanged() => $_has(11);
  @$pb.TagNumber(18)
  void clearTransportChanged() => $_clearField(18);
  @$pb.TagNumber(18)
  TransportChanged ensureTransportChanged() => $_ensure(11);

  @$pb.TagNumber(19)
  VolumeChanged get volumeChanged => $_getN(12);
  @$pb.TagNumber(19)
  set volumeChanged(VolumeChanged value) => $_setField(19, value);
  @$pb.TagNumber(19)
  $core.bool hasVolumeChanged() => $_has(12);
  @$pb.TagNumber(19)
  void clearVolumeChanged() => $_clearField(19);
  @$pb.TagNumber(19)
  VolumeChanged ensureVolumeChanged() => $_ensure(12);

  @$pb.TagNumber(20)
  StallChanged get stallChanged => $_getN(13);
  @$pb.TagNumber(20)
  set stallChanged(StallChanged value) => $_setField(20, value);
  @$pb.TagNumber(20)
  $core.bool hasStallChanged() => $_has(13);
  @$pb.TagNumber(20)
  void clearStallChanged() => $_clearField(20);
  @$pb.TagNumber(20)
  StallChanged ensureStallChanged() => $_ensure(13);

  @$pb.TagNumber(21)
  Banned get banned => $_getN(14);
  @$pb.TagNumber(21)
  set banned(Banned value) => $_setField(21, value);
  @$pb.TagNumber(21)
  $core.bool hasBanned() => $_has(14);
  @$pb.TagNumber(21)
  void clearBanned() => $_clearField(21);
  @$pb.TagNumber(21)
  Banned ensureBanned() => $_ensure(14);

  @$pb.TagNumber(22)
  Unbanned get unbanned => $_getN(15);
  @$pb.TagNumber(22)
  set unbanned(Unbanned value) => $_setField(22, value);
  @$pb.TagNumber(22)
  $core.bool hasUnbanned() => $_has(15);
  @$pb.TagNumber(22)
  void clearUnbanned() => $_clearField(22);
  @$pb.TagNumber(22)
  Unbanned ensureUnbanned() => $_ensure(15);

  /// Per-connection: zero seq, not replayed; always the complete map.
  @$pb.TagNumber(23)
  PolicyWindow get policyWindow => $_getN(16);
  @$pb.TagNumber(23)
  set policyWindow(PolicyWindow value) => $_setField(23, value);
  @$pb.TagNumber(23)
  $core.bool hasPolicyWindow() => $_has(16);
  @$pb.TagNumber(23)
  void clearPolicyWindow() => $_clearField(23);
  @$pb.TagNumber(23)
  PolicyWindow ensurePolicyWindow() => $_ensure(16);

  /// Per-connection: zero seq; only for clients that set JoinRoom.progress. A resumed join
  /// re-sends recent ones in their place among the replayed events.
  @$pb.TagNumber(24)
  ProgressChanged get progressChanged => $_getN(17);
  @$pb.TagNumber(24)
  set progressChanged(ProgressChanged value) => $_setField(24, value);
  @$pb.TagNumber(24)
  $core.bool hasProgressChanged() => $_has(17);
  @$pb.TagNumber(24)
  void clearProgressChanged() => $_clearField(24);
  @$pb.TagNumber(24)
  ProgressChanged ensureProgressChanged() => $_ensure(17);

  @$pb.TagNumber(25)
  ThemeChanged get themeChanged => $_getN(18);
  @$pb.TagNumber(25)
  set themeChanged(ThemeChanged value) => $_setField(25, value);
  @$pb.TagNumber(25)
  $core.bool hasThemeChanged() => $_has(18);
  @$pb.TagNumber(25)
  void clearThemeChanged() => $_clearField(25);
  @$pb.TagNumber(25)
  ThemeChanged ensureThemeChanged() => $_ensure(18);

  @$pb.TagNumber(26)
  PresenceChanged get presenceChanged => $_getN(19);
  @$pb.TagNumber(26)
  set presenceChanged(PresenceChanged value) => $_setField(26, value);
  @$pb.TagNumber(26)
  $core.bool hasPresenceChanged() => $_has(19);
  @$pb.TagNumber(26)
  void clearPresenceChanged() => $_clearField(26);
  @$pb.TagNumber(26)
  PresenceChanged ensurePresenceChanged() => $_ensure(19);

  /// Zero seq, not replayed: refetch the room's members.
  @$pb.TagNumber(27)
  MemberChanged get memberChanged => $_getN(20);
  @$pb.TagNumber(27)
  set memberChanged(MemberChanged value) => $_setField(27, value);
  @$pb.TagNumber(27)
  $core.bool hasMemberChanged() => $_has(20);
  @$pb.TagNumber(27)
  void clearMemberChanged() => $_clearField(27);
  @$pb.TagNumber(27)
  MemberChanged ensureMemberChanged() => $_ensure(20);

  /// Zero seq, not replayed: refetch the room's events.
  @$pb.TagNumber(28)
  RoomEventsChanged get roomEventsChanged => $_getN(21);
  @$pb.TagNumber(28)
  set roomEventsChanged(RoomEventsChanged value) => $_setField(28, value);
  @$pb.TagNumber(28)
  $core.bool hasRoomEventsChanged() => $_has(21);
  @$pb.TagNumber(28)
  void clearRoomEventsChanged() => $_clearField(28);
  @$pb.TagNumber(28)
  RoomEventsChanged ensureRoomEventsChanged() => $_ensure(21);

  /// Per-connection: zero seq, not replayed; sent to a listener on a resumed join.
  @$pb.TagNumber(29)
  MyRating get myRating => $_getN(22);
  @$pb.TagNumber(29)
  set myRating(MyRating value) => $_setField(29, value);
  @$pb.TagNumber(29)
  $core.bool hasMyRating() => $_has(22);
  @$pb.TagNumber(29)
  void clearMyRating() => $_clearField(29);
  @$pb.TagNumber(29)
  MyRating ensureMyRating() => $_ensure(22);

  /// Zero seq, not replayed; only for clients that set JoinRoom.music_added.
  @$pb.TagNumber(30)
  MusicAdded get musicAdded => $_getN(23);
  @$pb.TagNumber(30)
  set musicAdded(MusicAdded value) => $_setField(30, value);
  @$pb.TagNumber(30)
  $core.bool hasMusicAdded() => $_has(23);
  @$pb.TagNumber(30)
  void clearMusicAdded() => $_clearField(30);
  @$pb.TagNumber(30)
  MusicAdded ensureMusicAdded() => $_ensure(23);

  /// Zero seq, not replayed; only for clients that set JoinRoom.tags: refetch tags and tagged listings.
  @$pb.TagNumber(31)
  TagsChanged get tagsChanged => $_getN(24);
  @$pb.TagNumber(31)
  set tagsChanged(TagsChanged value) => $_setField(31, value);
  @$pb.TagNumber(31)
  $core.bool hasTagsChanged() => $_has(24);
  @$pb.TagNumber(31)
  void clearTagsChanged() => $_clearField(31);
  @$pb.TagNumber(31)
  TagsChanged ensureTagsChanged() => $_ensure(24);

  @$pb.TagNumber(32)
  HeldChanged get heldChanged => $_getN(25);
  @$pb.TagNumber(32)
  set heldChanged(HeldChanged value) => $_setField(32, value);
  @$pb.TagNumber(32)
  $core.bool hasHeldChanged() => $_has(25);
  @$pb.TagNumber(32)
  void clearHeldChanged() => $_clearField(32);
  @$pb.TagNumber(32)
  HeldChanged ensureHeldChanged() => $_ensure(25);
}

/// The enclosing Event's seq is the boundary: the next event is seq + 1.
class Snapshot extends $pb.GeneratedMessage {
  factory Snapshot({
    $core.String? epoch,
    $0.QueueEntry? nowPlaying,
    $fixnum.Int64? nowPlayingStartsAtStreamPosMs,
    $core.int? nowPlayingMyRating,
    $core.Iterable<$0.QueueEntry>? queue,
    $core.bool? paused,
    $core.int? volume,
    $core.bool? stalled,
    $core.Iterable<$0.BanInfo>? bans,
    Progress? nowPlayingProgress,
    $0.ResolvedTheme? theme,
    $core.Iterable<PresentUser>? present,
    IdleBoundary? idle,
    $core.String? held,
    $core.bool? noAudioStream,
    $core.int? outputLatencyMs,
  }) {
    final result = Snapshot._();
    if (epoch != null) result.epoch = epoch;
    if (nowPlaying != null) result.nowPlaying = nowPlaying;
    if (nowPlayingStartsAtStreamPosMs != null)
      result.nowPlayingStartsAtStreamPosMs = nowPlayingStartsAtStreamPosMs;
    if (nowPlayingMyRating != null)
      result.nowPlayingMyRating = nowPlayingMyRating;
    if (queue != null) result.queue.addAll(queue);
    if (paused != null) result.paused = paused;
    if (volume != null) result.volume = volume;
    if (stalled != null) result.stalled = stalled;
    if (bans != null) result.bans.addAll(bans);
    if (nowPlayingProgress != null)
      result.nowPlayingProgress = nowPlayingProgress;
    if (theme != null) result.theme = theme;
    if (present != null) result.present.addAll(present);
    if (idle != null) result.idle = idle;
    if (held != null) result.held = held;
    if (noAudioStream != null) result.noAudioStream = noAudioStream;
    if (outputLatencyMs != null) result.outputLatencyMs = outputLatencyMs;
    return result;
  }

  Snapshot._();

  factory Snapshot.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Snapshot()..mergeFromBuffer(data, registry);
  factory Snapshot.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Snapshot()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Snapshot',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Snapshot.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'epoch')
    ..aOM<$0.QueueEntry>(2, _omitFieldNames ? '' : 'nowPlaying',
        subBuilder: $0.QueueEntry.$_createMessage)
    ..a<$fixnum.Int64>(
        3,
        _omitFieldNames ? '' : 'nowPlayingStartsAtStreamPosMs',
        $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(4, _omitFieldNames ? '' : 'nowPlayingMyRating',
        fieldType: $pb.PbFieldType.OU3)
    ..pPM<$0.QueueEntry>(5, _omitFieldNames ? '' : 'queue',
        subBuilder: $0.QueueEntry.$_createMessage)
    ..aOB(6, _omitFieldNames ? '' : 'paused')
    ..aI(7, _omitFieldNames ? '' : 'volume', fieldType: $pb.PbFieldType.OU3)
    ..aOB(8, _omitFieldNames ? '' : 'stalled')
    ..pPM<$0.BanInfo>(9, _omitFieldNames ? '' : 'bans',
        subBuilder: $0.BanInfo.$_createMessage)
    ..aOM<Progress>(10, _omitFieldNames ? '' : 'nowPlayingProgress',
        subBuilder: Progress.$_createMessage)
    ..aOM<$0.ResolvedTheme>(11, _omitFieldNames ? '' : 'theme',
        subBuilder: $0.ResolvedTheme.$_createMessage)
    ..pPM<PresentUser>(12, _omitFieldNames ? '' : 'present',
        subBuilder: PresentUser.$_createMessage)
    ..aOM<IdleBoundary>(13, _omitFieldNames ? '' : 'idle',
        subBuilder: IdleBoundary.$_createMessage)
    ..aOS(14, _omitFieldNames ? '' : 'held')
    ..aOB(15, _omitFieldNames ? '' : 'noAudioStream')
    ..aI(16, _omitFieldNames ? '' : 'outputLatencyMs',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Snapshot clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Snapshot copyWith(void Function(Snapshot) updates) =>
      super.copyWith((message) => updates(message as Snapshot)) as Snapshot;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Snapshot() / Snapshot.new instead')
  static Snapshot create() => Snapshot._();
  static $pb.GeneratedMessage $_createMessage() => Snapshot._();
  @$core.override
  Snapshot createEmptyInstance() => Snapshot._();
  @$core.pragma('dart2js:noInline')
  static Snapshot getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Snapshot>(Snapshot.$_createMessage);
  static Snapshot? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get epoch => $_getSZ(0);
  @$pb.TagNumber(1)
  set epoch($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEpoch() => $_has(0);
  @$pb.TagNumber(1)
  void clearEpoch() => $_clearField(1);

  @$pb.TagNumber(2)
  $0.QueueEntry get nowPlaying => $_getN(1);
  @$pb.TagNumber(2)
  set nowPlaying($0.QueueEntry value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasNowPlaying() => $_has(1);
  @$pb.TagNumber(2)
  void clearNowPlaying() => $_clearField(2);
  @$pb.TagNumber(2)
  $0.QueueEntry ensureNowPlaying() => $_ensure(1);

  @$pb.TagNumber(3)
  $fixnum.Int64 get nowPlayingStartsAtStreamPosMs => $_getI64(2);
  @$pb.TagNumber(3)
  set nowPlayingStartsAtStreamPosMs($fixnum.Int64 value) =>
      $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNowPlayingStartsAtStreamPosMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearNowPlayingStartsAtStreamPosMs() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get nowPlayingMyRating => $_getIZ(3);
  @$pb.TagNumber(4)
  set nowPlayingMyRating($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasNowPlayingMyRating() => $_has(3);
  @$pb.TagNumber(4)
  void clearNowPlayingMyRating() => $_clearField(4);

  @$pb.TagNumber(5)
  $pb.PbList<$0.QueueEntry> get queue => $_getList(4);

  @$pb.TagNumber(6)
  $core.bool get paused => $_getBF(5);
  @$pb.TagNumber(6)
  set paused($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasPaused() => $_has(5);
  @$pb.TagNumber(6)
  void clearPaused() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.int get volume => $_getIZ(6);
  @$pb.TagNumber(7)
  set volume($core.int value) => $_setUnsignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasVolume() => $_has(6);
  @$pb.TagNumber(7)
  void clearVolume() => $_clearField(7);

  /// The now-playing entry is stalled.
  @$pb.TagNumber(8)
  $core.bool get stalled => $_getBF(7);
  @$pb.TagNumber(8)
  set stalled($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasStalled() => $_has(7);
  @$pb.TagNumber(8)
  void clearStalled() => $_clearField(8);

  @$pb.TagNumber(9)
  $pb.PbList<$0.BanInfo> get bans => $_getList(8);

  @$pb.TagNumber(10)
  Progress get nowPlayingProgress => $_getN(9);
  @$pb.TagNumber(10)
  set nowPlayingProgress(Progress value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasNowPlayingProgress() => $_has(9);
  @$pb.TagNumber(10)
  void clearNowPlayingProgress() => $_clearField(10);
  @$pb.TagNumber(10)
  Progress ensureNowPlayingProgress() => $_ensure(9);

  @$pb.TagNumber(11)
  $0.ResolvedTheme get theme => $_getN(10);
  @$pb.TagNumber(11)
  set theme($0.ResolvedTheme value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasTheme() => $_has(10);
  @$pb.TagNumber(11)
  void clearTheme() => $_clearField(11);
  @$pb.TagNumber(11)
  $0.ResolvedTheme ensureTheme() => $_ensure(10);

  /// Users with a connection open, or whose last one closed within the reconnect grace.
  @$pb.TagNumber(12)
  $pb.PbList<PresentUser> get present => $_getList(11);

  /// Nothing is playing and the stream went idle.
  @$pb.TagNumber(13)
  IdleBoundary get idle => $_getN(12);
  @$pb.TagNumber(13)
  set idle(IdleBoundary value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasIdle() => $_has(12);
  @$pb.TagNumber(13)
  void clearIdle() => $_clearField(13);
  @$pb.TagNumber(13)
  IdleBoundary ensureIdle() => $_ensure(12);

  /// Why the next track is waiting for its player to come back; empty when it isn't.
  @$pb.TagNumber(14)
  $core.String get held => $_getSZ(13);
  @$pb.TagNumber(14)
  set held($core.String value) => $_setString(13, value);
  @$pb.TagNumber(14)
  $core.bool hasHeld() => $_has(13);
  @$pb.TagNumber(14)
  void clearHeld() => $_clearField(14);

  @$pb.TagNumber(15)
  $core.bool get noAudioStream => $_getBF(14);
  @$pb.TagNumber(15)
  set noAudioStream($core.bool value) => $_setBool(14, value);
  @$pb.TagNumber(15)
  $core.bool hasNoAudioStream() => $_has(14);
  @$pb.TagNumber(15)
  void clearNoAudioStream() => $_clearField(15);

  /// How far the room's speakers run behind the stream, when all of them do.
  @$pb.TagNumber(16)
  $core.int get outputLatencyMs => $_getIZ(15);
  @$pb.TagNumber(16)
  set outputLatencyMs($core.int value) => $_setUnsignedInt32(15, value);
  @$pb.TagNumber(16)
  $core.bool hasOutputLatencyMs() => $_has(15);
  @$pb.TagNumber(16)
  void clearOutputLatencyMs() => $_clearField(16);
}

/// Where the stream went idle and how its last entry left, for listeners who hear it late.
class IdleBoundary extends $pb.GeneratedMessage {
  factory IdleBoundary({
    $fixnum.Int64? atStreamPosMs,
    TrackEnding? ending,
    $0.QueueEntry? entry,
    Progress? progress,
  }) {
    final result = IdleBoundary._();
    if (atStreamPosMs != null) result.atStreamPosMs = atStreamPosMs;
    if (ending != null) result.ending = ending;
    if (entry != null) result.entry = entry;
    if (progress != null) result.progress = progress;
    return result;
  }

  IdleBoundary._();

  factory IdleBoundary.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      IdleBoundary()..mergeFromBuffer(data, registry);
  factory IdleBoundary.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      IdleBoundary()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'IdleBoundary',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: IdleBoundary.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'atStreamPosMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<TrackEnding>(2, _omitFieldNames ? '' : 'ending',
        subBuilder: TrackEnding.$_createMessage)
    ..aOM<$0.QueueEntry>(3, _omitFieldNames ? '' : 'entry',
        subBuilder: $0.QueueEntry.$_createMessage)
    ..aOM<Progress>(4, _omitFieldNames ? '' : 'progress',
        subBuilder: Progress.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  IdleBoundary clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  IdleBoundary copyWith(void Function(IdleBoundary) updates) =>
      super.copyWith((message) => updates(message as IdleBoundary))
          as IdleBoundary;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use IdleBoundary() / IdleBoundary.new instead')
  static IdleBoundary create() => IdleBoundary._();
  static $pb.GeneratedMessage $_createMessage() => IdleBoundary._();
  @$core.override
  IdleBoundary createEmptyInstance() => IdleBoundary._();
  @$core.pragma('dart2js:noInline')
  static IdleBoundary getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<IdleBoundary>(
          IdleBoundary.$_createMessage);
  static IdleBoundary? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get atStreamPosMs => $_getI64(0);
  @$pb.TagNumber(1)
  set atStreamPosMs($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAtStreamPosMs() => $_has(0);
  @$pb.TagNumber(1)
  void clearAtStreamPosMs() => $_clearField(1);

  @$pb.TagNumber(2)
  TrackEnding get ending => $_getN(1);
  @$pb.TagNumber(2)
  set ending(TrackEnding value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasEnding() => $_has(1);
  @$pb.TagNumber(2)
  void clearEnding() => $_clearField(2);
  @$pb.TagNumber(2)
  TrackEnding ensureEnding() => $_ensure(1);

  @$pb.TagNumber(3)
  $0.QueueEntry get entry => $_getN(2);
  @$pb.TagNumber(3)
  set entry($0.QueueEntry value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasEntry() => $_has(2);
  @$pb.TagNumber(3)
  void clearEntry() => $_clearField(3);
  @$pb.TagNumber(3)
  $0.QueueEntry ensureEntry() => $_ensure(2);

  @$pb.TagNumber(4)
  Progress get progress => $_getN(3);
  @$pb.TagNumber(4)
  set progress(Progress value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasProgress() => $_has(3);
  @$pb.TagNumber(4)
  void clearProgress() => $_clearField(4);
  @$pb.TagNumber(4)
  Progress ensureProgress() => $_ensure(3);
}

class PresentUser extends $pb.GeneratedMessage {
  factory PresentUser({
    $core.String? userId,
    $core.String? name,
    $core.String? avatar,
  }) {
    final result = PresentUser._();
    if (userId != null) result.userId = userId;
    if (name != null) result.name = name;
    if (avatar != null) result.avatar = avatar;
    return result;
  }

  PresentUser._();

  factory PresentUser.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresentUser()..mergeFromBuffer(data, registry);
  factory PresentUser.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresentUser()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PresentUser',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PresentUser.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOS(3, _omitFieldNames ? '' : 'avatar')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresentUser clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresentUser copyWith(void Function(PresentUser) updates) =>
      super.copyWith((message) => updates(message as PresentUser))
          as PresentUser;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PresentUser() / PresentUser.new instead')
  static PresentUser create() => PresentUser._();
  static $pb.GeneratedMessage $_createMessage() => PresentUser._();
  @$core.override
  PresentUser createEmptyInstance() => PresentUser._();
  @$core.pragma('dart2js:noInline')
  static PresentUser getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PresentUser>(
          PresentUser.$_createMessage);
  static PresentUser? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get avatar => $_getSZ(2);
  @$pb.TagNumber(3)
  set avatar($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAvatar() => $_has(2);
  @$pb.TagNumber(3)
  void clearAvatar() => $_clearField(3);
}

/// online with a user already present updates their name or avatar.
class PresenceChanged extends $pb.GeneratedMessage {
  factory PresenceChanged({
    PresentUser? user,
    $core.bool? online,
  }) {
    final result = PresenceChanged._();
    if (user != null) result.user = user;
    if (online != null) result.online = online;
    return result;
  }

  PresenceChanged._();

  factory PresenceChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresenceChanged()..mergeFromBuffer(data, registry);
  factory PresenceChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PresenceChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PresenceChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PresenceChanged.$_createMessage)
    ..aOM<PresentUser>(1, _omitFieldNames ? '' : 'user',
        subBuilder: PresentUser.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'online')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresenceChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PresenceChanged copyWith(void Function(PresenceChanged) updates) =>
      super.copyWith((message) => updates(message as PresenceChanged))
          as PresenceChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PresenceChanged() / PresenceChanged.new instead')
  static PresenceChanged create() => PresenceChanged._();
  static $pb.GeneratedMessage $_createMessage() => PresenceChanged._();
  @$core.override
  PresenceChanged createEmptyInstance() => PresenceChanged._();
  @$core.pragma('dart2js:noInline')
  static PresenceChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PresenceChanged>(
          PresenceChanged.$_createMessage);
  static PresenceChanged? _defaultInstance;

  @$pb.TagNumber(1)
  PresentUser get user => $_getN(0);
  @$pb.TagNumber(1)
  set user(PresentUser value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasUser() => $_has(0);
  @$pb.TagNumber(1)
  void clearUser() => $_clearField(1);
  @$pb.TagNumber(1)
  PresentUser ensureUser() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.bool get online => $_getBF(1);
  @$pb.TagNumber(2)
  set online($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasOnline() => $_has(1);
  @$pb.TagNumber(2)
  void clearOnline() => $_clearField(2);
}

class MemberChanged extends $pb.GeneratedMessage {
  factory MemberChanged({
    $core.String? userId,
  }) {
    final result = MemberChanged._();
    if (userId != null) result.userId = userId;
    return result;
  }

  MemberChanged._();

  factory MemberChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MemberChanged()..mergeFromBuffer(data, registry);
  factory MemberChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MemberChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MemberChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: MemberChanged.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MemberChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MemberChanged copyWith(void Function(MemberChanged) updates) =>
      super.copyWith((message) => updates(message as MemberChanged))
          as MemberChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MemberChanged() / MemberChanged.new instead')
  static MemberChanged create() => MemberChanged._();
  static $pb.GeneratedMessage $_createMessage() => MemberChanged._();
  @$core.override
  MemberChanged createEmptyInstance() => MemberChanged._();
  @$core.pragma('dart2js:noInline')
  static MemberChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MemberChanged>(
          MemberChanged.$_createMessage);
  static MemberChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);
}

class RoomEventsChanged extends $pb.GeneratedMessage {
  factory RoomEventsChanged() => RoomEventsChanged._();

  RoomEventsChanged._();

  factory RoomEventsChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomEventsChanged()..mergeFromBuffer(data, registry);
  factory RoomEventsChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomEventsChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomEventsChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: RoomEventsChanged.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomEventsChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomEventsChanged copyWith(void Function(RoomEventsChanged) updates) =>
      super.copyWith((message) => updates(message as RoomEventsChanged))
          as RoomEventsChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RoomEventsChanged() / RoomEventsChanged.new instead')
  static RoomEventsChanged create() => RoomEventsChanged._();
  static $pb.GeneratedMessage $_createMessage() => RoomEventsChanged._();
  @$core.override
  RoomEventsChanged createEmptyInstance() => RoomEventsChanged._();
  @$core.pragma('dart2js:noInline')
  static RoomEventsChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RoomEventsChanged>(
          RoomEventsChanged.$_createMessage);
  static RoomEventsChanged? _defaultInstance;
}

class TagsChanged extends $pb.GeneratedMessage {
  factory TagsChanged() => TagsChanged._();

  TagsChanged._();

  factory TagsChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TagsChanged()..mergeFromBuffer(data, registry);
  factory TagsChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TagsChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TagsChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: TagsChanged.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TagsChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TagsChanged copyWith(void Function(TagsChanged) updates) =>
      super.copyWith((message) => updates(message as TagsChanged))
          as TagsChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TagsChanged() / TagsChanged.new instead')
  static TagsChanged create() => TagsChanged._();
  static $pb.GeneratedMessage $_createMessage() => TagsChanged._();
  @$core.override
  TagsChanged createEmptyInstance() => TagsChanged._();
  @$core.pragma('dart2js:noInline')
  static TagsChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TagsChanged>(
          TagsChanged.$_createMessage);
  static TagsChanged? _defaultInstance;
}

/// Tracks newly in the local library; album and artist are set when they all share one.
class MusicAdded extends $pb.GeneratedMessage {
  factory MusicAdded({
    $core.int? tracks,
    $core.String? album,
    $core.String? artist,
  }) {
    final result = MusicAdded._();
    if (tracks != null) result.tracks = tracks;
    if (album != null) result.album = album;
    if (artist != null) result.artist = artist;
    return result;
  }

  MusicAdded._();

  factory MusicAdded.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MusicAdded()..mergeFromBuffer(data, registry);
  factory MusicAdded.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MusicAdded()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MusicAdded',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: MusicAdded.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'tracks', fieldType: $pb.PbFieldType.OU3)
    ..aOS(2, _omitFieldNames ? '' : 'album')
    ..aOS(3, _omitFieldNames ? '' : 'artist')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MusicAdded clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MusicAdded copyWith(void Function(MusicAdded) updates) =>
      super.copyWith((message) => updates(message as MusicAdded)) as MusicAdded;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MusicAdded() / MusicAdded.new instead')
  static MusicAdded create() => MusicAdded._();
  static $pb.GeneratedMessage $_createMessage() => MusicAdded._();
  @$core.override
  MusicAdded createEmptyInstance() => MusicAdded._();
  @$core.pragma('dart2js:noInline')
  static MusicAdded getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MusicAdded>(MusicAdded.$_createMessage);
  static MusicAdded? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get tracks => $_getIZ(0);
  @$pb.TagNumber(1)
  set tracks($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTracks() => $_has(0);
  @$pb.TagNumber(1)
  void clearTracks() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get album => $_getSZ(1);
  @$pb.TagNumber(2)
  set album($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAlbum() => $_has(1);
  @$pb.TagNumber(2)
  void clearAlbum() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get artist => $_getSZ(2);
  @$pb.TagNumber(3)
  set artist($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasArtist() => $_has(2);
  @$pb.TagNumber(3)
  void clearArtist() => $_clearField(3);
}

class ThemeChanged extends $pb.GeneratedMessage {
  factory ThemeChanged({
    $0.ResolvedTheme? theme,
  }) {
    final result = ThemeChanged._();
    if (theme != null) result.theme = theme;
    return result;
  }

  ThemeChanged._();

  factory ThemeChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ThemeChanged()..mergeFromBuffer(data, registry);
  factory ThemeChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ThemeChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ThemeChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ThemeChanged.$_createMessage)
    ..aOM<$0.ResolvedTheme>(1, _omitFieldNames ? '' : 'theme',
        subBuilder: $0.ResolvedTheme.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ThemeChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ThemeChanged copyWith(void Function(ThemeChanged) updates) =>
      super.copyWith((message) => updates(message as ThemeChanged))
          as ThemeChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ThemeChanged() / ThemeChanged.new instead')
  static ThemeChanged create() => ThemeChanged._();
  static $pb.GeneratedMessage $_createMessage() => ThemeChanged._();
  @$core.override
  ThemeChanged createEmptyInstance() => ThemeChanged._();
  @$core.pragma('dart2js:noInline')
  static ThemeChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ThemeChanged>(
          ThemeChanged.$_createMessage);
  static ThemeChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $0.ResolvedTheme get theme => $_getN(0);
  @$pb.TagNumber(1)
  set theme($0.ResolvedTheme value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasTheme() => $_has(0);
  @$pb.TagNumber(1)
  void clearTheme() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.ResolvedTheme ensureTheme() => $_ensure(0);
}

/// Unset starts_at_stream_pos_ms: the track is not on the room stream. Without an entry it is where the stream went idle.
class TrackChanged extends $pb.GeneratedMessage {
  factory TrackChanged({
    $0.QueueEntry? entry,
    $fixnum.Int64? startsAtStreamPosMs,
    $core.int? myRating,
    TrackEnding? previous,
  }) {
    final result = TrackChanged._();
    if (entry != null) result.entry = entry;
    if (startsAtStreamPosMs != null)
      result.startsAtStreamPosMs = startsAtStreamPosMs;
    if (myRating != null) result.myRating = myRating;
    if (previous != null) result.previous = previous;
    return result;
  }

  TrackChanged._();

  factory TrackChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TrackChanged()..mergeFromBuffer(data, registry);
  factory TrackChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TrackChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TrackChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: TrackChanged.$_createMessage)
    ..aOM<$0.QueueEntry>(1, _omitFieldNames ? '' : 'entry',
        subBuilder: $0.QueueEntry.$_createMessage)
    ..a<$fixnum.Int64>(
        2, _omitFieldNames ? '' : 'startsAtStreamPosMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(3, _omitFieldNames ? '' : 'myRating', fieldType: $pb.PbFieldType.OU3)
    ..aOM<TrackEnding>(4, _omitFieldNames ? '' : 'previous',
        subBuilder: TrackEnding.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TrackChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TrackChanged copyWith(void Function(TrackChanged) updates) =>
      super.copyWith((message) => updates(message as TrackChanged))
          as TrackChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TrackChanged() / TrackChanged.new instead')
  static TrackChanged create() => TrackChanged._();
  static $pb.GeneratedMessage $_createMessage() => TrackChanged._();
  @$core.override
  TrackChanged createEmptyInstance() => TrackChanged._();
  @$core.pragma('dart2js:noInline')
  static TrackChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TrackChanged>(
          TrackChanged.$_createMessage);
  static TrackChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $0.QueueEntry get entry => $_getN(0);
  @$pb.TagNumber(1)
  set entry($0.QueueEntry value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEntry() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntry() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.QueueEntry ensureEntry() => $_ensure(0);

  @$pb.TagNumber(2)
  $fixnum.Int64 get startsAtStreamPosMs => $_getI64(1);
  @$pb.TagNumber(2)
  set startsAtStreamPosMs($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasStartsAtStreamPosMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearStartsAtStreamPosMs() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get myRating => $_getIZ(2);
  @$pb.TagNumber(3)
  set myRating($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMyRating() => $_has(2);
  @$pb.TagNumber(3)
  void clearMyRating() => $_clearField(3);

  /// How the previously announced entry left the playing slot; unset if nothing was playing.
  @$pb.TagNumber(4)
  TrackEnding get previous => $_getN(3);
  @$pb.TagNumber(4)
  set previous(TrackEnding value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasPrevious() => $_has(3);
  @$pb.TagNumber(4)
  void clearPrevious() => $_clearField(4);
  @$pb.TagNumber(4)
  TrackEnding ensurePrevious() => $_ensure(3);
}

class TrackEnding extends $pb.GeneratedMessage {
  factory TrackEnding({
    $core.String? entryId,
    QueueChangeReason? reason,
    $core.String? byUserId,
    $core.String? byName,
    $core.int? elapsedMs,
  }) {
    final result = TrackEnding._();
    if (entryId != null) result.entryId = entryId;
    if (reason != null) result.reason = reason;
    if (byUserId != null) result.byUserId = byUserId;
    if (byName != null) result.byName = byName;
    if (elapsedMs != null) result.elapsedMs = elapsedMs;
    return result;
  }

  TrackEnding._();

  factory TrackEnding.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TrackEnding()..mergeFromBuffer(data, registry);
  factory TrackEnding.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TrackEnding()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TrackEnding',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: TrackEnding.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..aE<QueueChangeReason>(2, _omitFieldNames ? '' : 'reason',
        enumValues: QueueChangeReason.values)
    ..aOS(3, _omitFieldNames ? '' : 'byUserId')
    ..aOS(4, _omitFieldNames ? '' : 'byName')
    ..aI(5, _omitFieldNames ? '' : 'elapsedMs', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TrackEnding clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TrackEnding copyWith(void Function(TrackEnding) updates) =>
      super.copyWith((message) => updates(message as TrackEnding))
          as TrackEnding;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TrackEnding() / TrackEnding.new instead')
  static TrackEnding create() => TrackEnding._();
  static $pb.GeneratedMessage $_createMessage() => TrackEnding._();
  @$core.override
  TrackEnding createEmptyInstance() => TrackEnding._();
  @$core.pragma('dart2js:noInline')
  static TrackEnding getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TrackEnding>(
          TrackEnding.$_createMessage);
  static TrackEnding? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);

  /// TRACK_PLAYING_CHANGED when it played out.
  @$pb.TagNumber(2)
  QueueChangeReason get reason => $_getN(1);
  @$pb.TagNumber(2)
  set reason(QueueChangeReason value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasReason() => $_has(1);
  @$pb.TagNumber(2)
  void clearReason() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get byUserId => $_getSZ(2);
  @$pb.TagNumber(3)
  set byUserId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasByUserId() => $_has(2);
  @$pb.TagNumber(3)
  void clearByUserId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get byName => $_getSZ(3);
  @$pb.TagNumber(4)
  set byName($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasByName() => $_has(3);
  @$pb.TagNumber(4)
  void clearByName() => $_clearField(4);

  /// How much of it played; unset when the stream didn't report it.
  @$pb.TagNumber(5)
  $core.int get elapsedMs => $_getIZ(4);
  @$pb.TagNumber(5)
  set elapsedMs($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasElapsedMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearElapsedMs() => $_clearField(5);
}

/// Ops apply in order.
class QueueChanged extends $pb.GeneratedMessage {
  factory QueueChanged({
    QueueChangeReason? reason,
    $core.String? byUserId,
    $core.Iterable<QueueOp>? ops,
    $core.String? byName,
  }) {
    final result = QueueChanged._();
    if (reason != null) result.reason = reason;
    if (byUserId != null) result.byUserId = byUserId;
    if (ops != null) result.ops.addAll(ops);
    if (byName != null) result.byName = byName;
    return result;
  }

  QueueChanged._();

  factory QueueChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueChanged()..mergeFromBuffer(data, registry);
  factory QueueChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'QueueChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: QueueChanged.$_createMessage)
    ..aE<QueueChangeReason>(1, _omitFieldNames ? '' : 'reason',
        enumValues: QueueChangeReason.values)
    ..aOS(2, _omitFieldNames ? '' : 'byUserId')
    ..pPM<QueueOp>(3, _omitFieldNames ? '' : 'ops',
        subBuilder: QueueOp.$_createMessage)
    ..aOS(4, _omitFieldNames ? '' : 'byName')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueChanged copyWith(void Function(QueueChanged) updates) =>
      super.copyWith((message) => updates(message as QueueChanged))
          as QueueChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use QueueChanged() / QueueChanged.new instead')
  static QueueChanged create() => QueueChanged._();
  static $pb.GeneratedMessage $_createMessage() => QueueChanged._();
  @$core.override
  QueueChanged createEmptyInstance() => QueueChanged._();
  @$core.pragma('dart2js:noInline')
  static QueueChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<QueueChanged>(
          QueueChanged.$_createMessage);
  static QueueChanged? _defaultInstance;

  @$pb.TagNumber(1)
  QueueChangeReason get reason => $_getN(0);
  @$pb.TagNumber(1)
  set reason(QueueChangeReason value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasReason() => $_has(0);
  @$pb.TagNumber(1)
  void clearReason() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get byUserId => $_getSZ(1);
  @$pb.TagNumber(2)
  set byUserId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasByUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearByUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<QueueOp> get ops => $_getList(2);

  @$pb.TagNumber(4)
  $core.String get byName => $_getSZ(3);
  @$pb.TagNumber(4)
  set byName($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasByName() => $_has(3);
  @$pb.TagNumber(4)
  void clearByName() => $_clearField(4);
}

enum QueueOp_Op { insert, remove, move, update, notSet }

class QueueOp extends $pb.GeneratedMessage {
  factory QueueOp({
    QueueInsert? insert,
    QueueRemove? remove,
    QueueMove? move,
    QueueUpdate? update,
  }) {
    final result = QueueOp._();
    if (insert != null) result.insert = insert;
    if (remove != null) result.remove = remove;
    if (move != null) result.move = move;
    if (update != null) result.update = update;
    return result;
  }

  QueueOp._();

  factory QueueOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueOp()..mergeFromBuffer(data, registry);
  factory QueueOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueOp()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, QueueOp_Op> _QueueOp_OpByTag = {
    10: QueueOp_Op.insert,
    11: QueueOp_Op.remove,
    12: QueueOp_Op.move,
    13: QueueOp_Op.update,
    0: QueueOp_Op.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'QueueOp',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: QueueOp.$_createMessage)
    ..oo(0, [10, 11, 12, 13])
    ..aOM<QueueInsert>(10, _omitFieldNames ? '' : 'insert',
        subBuilder: QueueInsert.$_createMessage)
    ..aOM<QueueRemove>(11, _omitFieldNames ? '' : 'remove',
        subBuilder: QueueRemove.$_createMessage)
    ..aOM<QueueMove>(12, _omitFieldNames ? '' : 'move',
        subBuilder: QueueMove.$_createMessage)
    ..aOM<QueueUpdate>(13, _omitFieldNames ? '' : 'update',
        subBuilder: QueueUpdate.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueOp copyWith(void Function(QueueOp) updates) =>
      super.copyWith((message) => updates(message as QueueOp)) as QueueOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use QueueOp() / QueueOp.new instead')
  static QueueOp create() => QueueOp._();
  static $pb.GeneratedMessage $_createMessage() => QueueOp._();
  @$core.override
  QueueOp createEmptyInstance() => QueueOp._();
  @$core.pragma('dart2js:noInline')
  static QueueOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<QueueOp>(QueueOp.$_createMessage);
  static QueueOp? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  QueueOp_Op whichOp() => _QueueOp_OpByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  void clearOp() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(10)
  QueueInsert get insert => $_getN(0);
  @$pb.TagNumber(10)
  set insert(QueueInsert value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasInsert() => $_has(0);
  @$pb.TagNumber(10)
  void clearInsert() => $_clearField(10);
  @$pb.TagNumber(10)
  QueueInsert ensureInsert() => $_ensure(0);

  @$pb.TagNumber(11)
  QueueRemove get remove => $_getN(1);
  @$pb.TagNumber(11)
  set remove(QueueRemove value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasRemove() => $_has(1);
  @$pb.TagNumber(11)
  void clearRemove() => $_clearField(11);
  @$pb.TagNumber(11)
  QueueRemove ensureRemove() => $_ensure(1);

  @$pb.TagNumber(12)
  QueueMove get move => $_getN(2);
  @$pb.TagNumber(12)
  set move(QueueMove value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasMove() => $_has(2);
  @$pb.TagNumber(12)
  void clearMove() => $_clearField(12);
  @$pb.TagNumber(12)
  QueueMove ensureMove() => $_ensure(2);

  @$pb.TagNumber(13)
  QueueUpdate get update => $_getN(3);
  @$pb.TagNumber(13)
  set update(QueueUpdate value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasUpdate() => $_has(3);
  @$pb.TagNumber(13)
  void clearUpdate() => $_clearField(13);
  @$pb.TagNumber(13)
  QueueUpdate ensureUpdate() => $_ensure(3);
}

class QueueInsert extends $pb.GeneratedMessage {
  factory QueueInsert({
    $core.int? index,
    $0.QueueEntry? entry,
  }) {
    final result = QueueInsert._();
    if (index != null) result.index = index;
    if (entry != null) result.entry = entry;
    return result;
  }

  QueueInsert._();

  factory QueueInsert.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueInsert()..mergeFromBuffer(data, registry);
  factory QueueInsert.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueInsert()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'QueueInsert',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: QueueInsert.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'index', fieldType: $pb.PbFieldType.OU3)
    ..aOM<$0.QueueEntry>(2, _omitFieldNames ? '' : 'entry',
        subBuilder: $0.QueueEntry.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueInsert clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueInsert copyWith(void Function(QueueInsert) updates) =>
      super.copyWith((message) => updates(message as QueueInsert))
          as QueueInsert;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use QueueInsert() / QueueInsert.new instead')
  static QueueInsert create() => QueueInsert._();
  static $pb.GeneratedMessage $_createMessage() => QueueInsert._();
  @$core.override
  QueueInsert createEmptyInstance() => QueueInsert._();
  @$core.pragma('dart2js:noInline')
  static QueueInsert getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<QueueInsert>(
          QueueInsert.$_createMessage);
  static QueueInsert? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get index => $_getIZ(0);
  @$pb.TagNumber(1)
  set index($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIndex() => $_has(0);
  @$pb.TagNumber(1)
  void clearIndex() => $_clearField(1);

  @$pb.TagNumber(2)
  $0.QueueEntry get entry => $_getN(1);
  @$pb.TagNumber(2)
  set entry($0.QueueEntry value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasEntry() => $_has(1);
  @$pb.TagNumber(2)
  void clearEntry() => $_clearField(2);
  @$pb.TagNumber(2)
  $0.QueueEntry ensureEntry() => $_ensure(1);
}

class QueueRemove extends $pb.GeneratedMessage {
  factory QueueRemove({
    $core.String? entryId,
  }) {
    final result = QueueRemove._();
    if (entryId != null) result.entryId = entryId;
    return result;
  }

  QueueRemove._();

  factory QueueRemove.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueRemove()..mergeFromBuffer(data, registry);
  factory QueueRemove.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueRemove()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'QueueRemove',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: QueueRemove.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueRemove clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueRemove copyWith(void Function(QueueRemove) updates) =>
      super.copyWith((message) => updates(message as QueueRemove))
          as QueueRemove;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use QueueRemove() / QueueRemove.new instead')
  static QueueRemove create() => QueueRemove._();
  static $pb.GeneratedMessage $_createMessage() => QueueRemove._();
  @$core.override
  QueueRemove createEmptyInstance() => QueueRemove._();
  @$core.pragma('dart2js:noInline')
  static QueueRemove getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<QueueRemove>(
          QueueRemove.$_createMessage);
  static QueueRemove? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);
}

/// to_index is the position after the entry has been removed.
class QueueMove extends $pb.GeneratedMessage {
  factory QueueMove({
    $core.String? entryId,
    $core.int? toIndex,
  }) {
    final result = QueueMove._();
    if (entryId != null) result.entryId = entryId;
    if (toIndex != null) result.toIndex = toIndex;
    return result;
  }

  QueueMove._();

  factory QueueMove.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueMove()..mergeFromBuffer(data, registry);
  factory QueueMove.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueMove()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'QueueMove',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: QueueMove.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..aI(2, _omitFieldNames ? '' : 'toIndex', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueMove clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueMove copyWith(void Function(QueueMove) updates) =>
      super.copyWith((message) => updates(message as QueueMove)) as QueueMove;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use QueueMove() / QueueMove.new instead')
  static QueueMove create() => QueueMove._();
  static $pb.GeneratedMessage $_createMessage() => QueueMove._();
  @$core.override
  QueueMove createEmptyInstance() => QueueMove._();
  @$core.pragma('dart2js:noInline')
  static QueueMove getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<QueueMove>(QueueMove.$_createMessage);
  static QueueMove? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get toIndex => $_getIZ(1);
  @$pb.TagNumber(2)
  set toIndex($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasToIndex() => $_has(1);
  @$pb.TagNumber(2)
  void clearToIndex() => $_clearField(2);
}

class QueueUpdate extends $pb.GeneratedMessage {
  factory QueueUpdate({
    $0.QueueEntry? entry,
  }) {
    final result = QueueUpdate._();
    if (entry != null) result.entry = entry;
    return result;
  }

  QueueUpdate._();

  factory QueueUpdate.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueUpdate()..mergeFromBuffer(data, registry);
  factory QueueUpdate.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueUpdate()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'QueueUpdate',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: QueueUpdate.$_createMessage)
    ..aOM<$0.QueueEntry>(1, _omitFieldNames ? '' : 'entry',
        subBuilder: $0.QueueEntry.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueUpdate clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueUpdate copyWith(void Function(QueueUpdate) updates) =>
      super.copyWith((message) => updates(message as QueueUpdate))
          as QueueUpdate;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use QueueUpdate() / QueueUpdate.new instead')
  static QueueUpdate create() => QueueUpdate._();
  static $pb.GeneratedMessage $_createMessage() => QueueUpdate._();
  @$core.override
  QueueUpdate createEmptyInstance() => QueueUpdate._();
  @$core.pragma('dart2js:noInline')
  static QueueUpdate getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<QueueUpdate>(
          QueueUpdate.$_createMessage);
  static QueueUpdate? _defaultInstance;

  @$pb.TagNumber(1)
  $0.QueueEntry get entry => $_getN(0);
  @$pb.TagNumber(1)
  set entry($0.QueueEntry value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEntry() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntry() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.QueueEntry ensureEntry() => $_ensure(0);
}

class Reload extends $pb.GeneratedMessage {
  factory Reload({
    $core.int? serverProtocol,
  }) {
    final result = Reload._();
    if (serverProtocol != null) result.serverProtocol = serverProtocol;
    return result;
  }

  Reload._();

  factory Reload.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Reload()..mergeFromBuffer(data, registry);
  factory Reload.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Reload()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Reload',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Reload.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'serverProtocol',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Reload clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Reload copyWith(void Function(Reload) updates) =>
      super.copyWith((message) => updates(message as Reload)) as Reload;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Reload() / Reload.new instead')
  static Reload create() => Reload._();
  static $pb.GeneratedMessage $_createMessage() => Reload._();
  @$core.override
  Reload createEmptyInstance() => Reload._();
  @$core.pragma('dart2js:noInline')
  static Reload getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Reload>(Reload.$_createMessage);
  static Reload? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get serverProtocol => $_getIZ(0);
  @$pb.TagNumber(1)
  set serverProtocol($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasServerProtocol() => $_has(0);
  @$pb.TagNumber(1)
  void clearServerProtocol() => $_clearField(1);
}

class PollStarted extends $pb.GeneratedMessage {
  factory PollStarted({
    $core.String? entryId,
    $0.Poll? poll,
  }) {
    final result = PollStarted._();
    if (entryId != null) result.entryId = entryId;
    if (poll != null) result.poll = poll;
    return result;
  }

  PollStarted._();

  factory PollStarted.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PollStarted()..mergeFromBuffer(data, registry);
  factory PollStarted.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PollStarted()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PollStarted',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PollStarted.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..aOM<$0.Poll>(2, _omitFieldNames ? '' : 'poll',
        subBuilder: $0.Poll.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PollStarted clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PollStarted copyWith(void Function(PollStarted) updates) =>
      super.copyWith((message) => updates(message as PollStarted))
          as PollStarted;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PollStarted() / PollStarted.new instead')
  static PollStarted create() => PollStarted._();
  static $pb.GeneratedMessage $_createMessage() => PollStarted._();
  @$core.override
  PollStarted createEmptyInstance() => PollStarted._();
  @$core.pragma('dart2js:noInline')
  static PollStarted getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PollStarted>(
          PollStarted.$_createMessage);
  static PollStarted? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);

  @$pb.TagNumber(2)
  $0.Poll get poll => $_getN(1);
  @$pb.TagNumber(2)
  set poll($0.Poll value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasPoll() => $_has(1);
  @$pb.TagNumber(2)
  void clearPoll() => $_clearField(2);
  @$pb.TagNumber(2)
  $0.Poll ensurePoll() => $_ensure(1);
}

class PollVote extends $pb.GeneratedMessage {
  factory PollVote({
    $core.String? entryId,
    $core.String? userId,
    $0.VoteChoice? choice,
  }) {
    final result = PollVote._();
    if (entryId != null) result.entryId = entryId;
    if (userId != null) result.userId = userId;
    if (choice != null) result.choice = choice;
    return result;
  }

  PollVote._();

  factory PollVote.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PollVote()..mergeFromBuffer(data, registry);
  factory PollVote.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PollVote()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PollVote',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PollVote.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..aOS(2, _omitFieldNames ? '' : 'userId')
    ..aE<$0.VoteChoice>(3, _omitFieldNames ? '' : 'choice',
        enumValues: $0.VoteChoice.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PollVote clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PollVote copyWith(void Function(PollVote) updates) =>
      super.copyWith((message) => updates(message as PollVote)) as PollVote;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PollVote() / PollVote.new instead')
  static PollVote create() => PollVote._();
  static $pb.GeneratedMessage $_createMessage() => PollVote._();
  @$core.override
  PollVote createEmptyInstance() => PollVote._();
  @$core.pragma('dart2js:noInline')
  static PollVote getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PollVote>(PollVote.$_createMessage);
  static PollVote? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get userId => $_getSZ(1);
  @$pb.TagNumber(2)
  set userId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $0.VoteChoice get choice => $_getN(2);
  @$pb.TagNumber(3)
  set choice($0.VoteChoice value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasChoice() => $_has(2);
  @$pb.TagNumber(3)
  void clearChoice() => $_clearField(3);
}

/// Sent before the QueueChanged or TrackChanged that removes a voted-off entry.
class PollEnded extends $pb.GeneratedMessage {
  factory PollEnded({
    $core.String? entryId,
    $0.Poll? poll,
  }) {
    final result = PollEnded._();
    if (entryId != null) result.entryId = entryId;
    if (poll != null) result.poll = poll;
    return result;
  }

  PollEnded._();

  factory PollEnded.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PollEnded()..mergeFromBuffer(data, registry);
  factory PollEnded.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PollEnded()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PollEnded',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PollEnded.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..aOM<$0.Poll>(2, _omitFieldNames ? '' : 'poll',
        subBuilder: $0.Poll.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PollEnded clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PollEnded copyWith(void Function(PollEnded) updates) =>
      super.copyWith((message) => updates(message as PollEnded)) as PollEnded;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PollEnded() / PollEnded.new instead')
  static PollEnded create() => PollEnded._();
  static $pb.GeneratedMessage $_createMessage() => PollEnded._();
  @$core.override
  PollEnded createEmptyInstance() => PollEnded._();
  @$core.pragma('dart2js:noInline')
  static PollEnded getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PollEnded>(PollEnded.$_createMessage);
  static PollEnded? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);

  @$pb.TagNumber(2)
  $0.Poll get poll => $_getN(1);
  @$pb.TagNumber(2)
  set poll($0.Poll value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasPoll() => $_has(1);
  @$pb.TagNumber(2)
  void clearPoll() => $_clearField(2);
  @$pb.TagNumber(2)
  $0.Poll ensurePoll() => $_ensure(1);
}

/// Sent before the change that removes the entry, or when a filler becomes a request.
class PollCancelled extends $pb.GeneratedMessage {
  factory PollCancelled({
    $core.String? entryId,
  }) {
    final result = PollCancelled._();
    if (entryId != null) result.entryId = entryId;
    return result;
  }

  PollCancelled._();

  factory PollCancelled.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PollCancelled()..mergeFromBuffer(data, registry);
  factory PollCancelled.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PollCancelled()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PollCancelled',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PollCancelled.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PollCancelled clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PollCancelled copyWith(void Function(PollCancelled) updates) =>
      super.copyWith((message) => updates(message as PollCancelled))
          as PollCancelled;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PollCancelled() / PollCancelled.new instead')
  static PollCancelled create() => PollCancelled._();
  static $pb.GeneratedMessage $_createMessage() => PollCancelled._();
  @$core.override
  PollCancelled createEmptyInstance() => PollCancelled._();
  @$core.pragma('dart2js:noInline')
  static PollCancelled getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PollCancelled>(
          PollCancelled.$_createMessage);
  static PollCancelled? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);
}

class TransportChanged extends $pb.GeneratedMessage {
  factory TransportChanged({
    $core.bool? paused,
    $core.String? byUserId,
    $core.String? via,
    $core.String? byName,
  }) {
    final result = TransportChanged._();
    if (paused != null) result.paused = paused;
    if (byUserId != null) result.byUserId = byUserId;
    if (via != null) result.via = via;
    if (byName != null) result.byName = byName;
    return result;
  }

  TransportChanged._();

  factory TransportChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TransportChanged()..mergeFromBuffer(data, registry);
  factory TransportChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TransportChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TransportChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: TransportChanged.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'paused')
    ..aOS(2, _omitFieldNames ? '' : 'byUserId')
    ..aOS(3, _omitFieldNames ? '' : 'via')
    ..aOS(4, _omitFieldNames ? '' : 'byName')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TransportChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TransportChanged copyWith(void Function(TransportChanged) updates) =>
      super.copyWith((message) => updates(message as TransportChanged))
          as TransportChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TransportChanged() / TransportChanged.new instead')
  static TransportChanged create() => TransportChanged._();
  static $pb.GeneratedMessage $_createMessage() => TransportChanged._();
  @$core.override
  TransportChanged createEmptyInstance() => TransportChanged._();
  @$core.pragma('dart2js:noInline')
  static TransportChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TransportChanged>(
          TransportChanged.$_createMessage);
  static TransportChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get paused => $_getBF(0);
  @$pb.TagNumber(1)
  set paused($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPaused() => $_has(0);
  @$pb.TagNumber(1)
  void clearPaused() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get byUserId => $_getSZ(1);
  @$pb.TagNumber(2)
  set byUserId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasByUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearByUserId() => $_clearField(2);

  /// Set when the change was made outside kookbox, e.g. "spotify"; by_user_id is then empty.
  @$pb.TagNumber(3)
  $core.String get via => $_getSZ(2);
  @$pb.TagNumber(3)
  set via($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasVia() => $_has(2);
  @$pb.TagNumber(3)
  void clearVia() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get byName => $_getSZ(3);
  @$pb.TagNumber(4)
  set byName($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasByName() => $_has(3);
  @$pb.TagNumber(4)
  void clearByName() => $_clearField(4);
}

class VolumeChanged extends $pb.GeneratedMessage {
  factory VolumeChanged({
    $core.int? volume,
    $core.String? byUserId,
    $core.String? via,
    $core.String? byName,
  }) {
    final result = VolumeChanged._();
    if (volume != null) result.volume = volume;
    if (byUserId != null) result.byUserId = byUserId;
    if (via != null) result.via = via;
    if (byName != null) result.byName = byName;
    return result;
  }

  VolumeChanged._();

  factory VolumeChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VolumeChanged()..mergeFromBuffer(data, registry);
  factory VolumeChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VolumeChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'VolumeChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: VolumeChanged.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'volume', fieldType: $pb.PbFieldType.OU3)
    ..aOS(2, _omitFieldNames ? '' : 'byUserId')
    ..aOS(3, _omitFieldNames ? '' : 'via')
    ..aOS(4, _omitFieldNames ? '' : 'byName')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VolumeChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VolumeChanged copyWith(void Function(VolumeChanged) updates) =>
      super.copyWith((message) => updates(message as VolumeChanged))
          as VolumeChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use VolumeChanged() / VolumeChanged.new instead')
  static VolumeChanged create() => VolumeChanged._();
  static $pb.GeneratedMessage $_createMessage() => VolumeChanged._();
  @$core.override
  VolumeChanged createEmptyInstance() => VolumeChanged._();
  @$core.pragma('dart2js:noInline')
  static VolumeChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<VolumeChanged>(
          VolumeChanged.$_createMessage);
  static VolumeChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get volume => $_getIZ(0);
  @$pb.TagNumber(1)
  set volume($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasVolume() => $_has(0);
  @$pb.TagNumber(1)
  void clearVolume() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get byUserId => $_getSZ(1);
  @$pb.TagNumber(2)
  set byUserId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasByUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearByUserId() => $_clearField(2);

  /// Set when the change was made outside kookbox, e.g. "spotify"; by_user_id is then empty.
  @$pb.TagNumber(3)
  $core.String get via => $_getSZ(2);
  @$pb.TagNumber(3)
  set via($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasVia() => $_has(2);
  @$pb.TagNumber(3)
  void clearVia() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get byName => $_getSZ(3);
  @$pb.TagNumber(4)
  set byName($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasByName() => $_has(3);
  @$pb.TagNumber(4)
  void clearByName() => $_clearField(4);
}

class StallChanged extends $pb.GeneratedMessage {
  factory StallChanged({
    $core.String? entryId,
    $core.bool? stalled,
    $fixnum.Int64? atStreamPosMs,
  }) {
    final result = StallChanged._();
    if (entryId != null) result.entryId = entryId;
    if (stalled != null) result.stalled = stalled;
    if (atStreamPosMs != null) result.atStreamPosMs = atStreamPosMs;
    return result;
  }

  StallChanged._();

  factory StallChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StallChanged()..mergeFromBuffer(data, registry);
  factory StallChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StallChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StallChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: StallChanged.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..aOB(2, _omitFieldNames ? '' : 'stalled')
    ..a<$fixnum.Int64>(
        3, _omitFieldNames ? '' : 'atStreamPosMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StallChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StallChanged copyWith(void Function(StallChanged) updates) =>
      super.copyWith((message) => updates(message as StallChanged))
          as StallChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use StallChanged() / StallChanged.new instead')
  static StallChanged create() => StallChanged._();
  static $pb.GeneratedMessage $_createMessage() => StallChanged._();
  @$core.override
  StallChanged createEmptyInstance() => StallChanged._();
  @$core.pragma('dart2js:noInline')
  static StallChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<StallChanged>(
          StallChanged.$_createMessage);
  static StallChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get stalled => $_getBF(1);
  @$pb.TagNumber(2)
  set stalled($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasStalled() => $_has(1);
  @$pb.TagNumber(2)
  void clearStalled() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get atStreamPosMs => $_getI64(2);
  @$pb.TagNumber(3)
  set atStreamPosMs($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAtStreamPosMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearAtStreamPosMs() => $_clearField(3);
}

/// Empty reason: the queue no longer waits.
class HeldChanged extends $pb.GeneratedMessage {
  factory HeldChanged({
    $core.String? reason,
  }) {
    final result = HeldChanged._();
    if (reason != null) result.reason = reason;
    return result;
  }

  HeldChanged._();

  factory HeldChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      HeldChanged()..mergeFromBuffer(data, registry);
  factory HeldChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      HeldChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'HeldChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: HeldChanged.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'reason')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  HeldChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  HeldChanged copyWith(void Function(HeldChanged) updates) =>
      super.copyWith((message) => updates(message as HeldChanged))
          as HeldChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use HeldChanged() / HeldChanged.new instead')
  static HeldChanged create() => HeldChanged._();
  static $pb.GeneratedMessage $_createMessage() => HeldChanged._();
  @$core.override
  HeldChanged createEmptyInstance() => HeldChanged._();
  @$core.pragma('dart2js:noInline')
  static HeldChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<HeldChanged>(
          HeldChanged.$_createMessage);
  static HeldChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get reason => $_getSZ(0);
  @$pb.TagNumber(1)
  set reason($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasReason() => $_has(0);
  @$pb.TagNumber(1)
  void clearReason() => $_clearField(1);
}

/// At stream position at_stream_pos_ms the item had played elapsed_ms, and advances with the stream while running.
/// For an entry not on the room stream, at_stream_pos_ms is 0 and elapsed_ms advances with at_unix_ms.
class Progress extends $pb.GeneratedMessage {
  factory Progress({
    $fixnum.Int64? atStreamPosMs,
    $core.int? elapsedMs,
    $core.bool? running,
    $fixnum.Int64? atUnixMs,
  }) {
    final result = Progress._();
    if (atStreamPosMs != null) result.atStreamPosMs = atStreamPosMs;
    if (elapsedMs != null) result.elapsedMs = elapsedMs;
    if (running != null) result.running = running;
    if (atUnixMs != null) result.atUnixMs = atUnixMs;
    return result;
  }

  Progress._();

  factory Progress.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Progress()..mergeFromBuffer(data, registry);
  factory Progress.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Progress()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Progress',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Progress.$_createMessage)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'atStreamPosMs', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aI(2, _omitFieldNames ? '' : 'elapsedMs', fieldType: $pb.PbFieldType.OU3)
    ..aOB(3, _omitFieldNames ? '' : 'running')
    ..aInt64(4, _omitFieldNames ? '' : 'atUnixMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Progress clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Progress copyWith(void Function(Progress) updates) =>
      super.copyWith((message) => updates(message as Progress)) as Progress;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Progress() / Progress.new instead')
  static Progress create() => Progress._();
  static $pb.GeneratedMessage $_createMessage() => Progress._();
  @$core.override
  Progress createEmptyInstance() => Progress._();
  @$core.pragma('dart2js:noInline')
  static Progress getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Progress>(Progress.$_createMessage);
  static Progress? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get atStreamPosMs => $_getI64(0);
  @$pb.TagNumber(1)
  set atStreamPosMs($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAtStreamPosMs() => $_has(0);
  @$pb.TagNumber(1)
  void clearAtStreamPosMs() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get elapsedMs => $_getIZ(1);
  @$pb.TagNumber(2)
  set elapsedMs($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasElapsedMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearElapsedMs() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get running => $_getBF(2);
  @$pb.TagNumber(3)
  set running($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRunning() => $_has(2);
  @$pb.TagNumber(3)
  void clearRunning() => $_clearField(3);

  /// Server wall-clock time at which the stream was at at_stream_pos_ms; 0 if unknown.
  @$pb.TagNumber(4)
  $fixnum.Int64 get atUnixMs => $_getI64(3);
  @$pb.TagNumber(4)
  set atUnixMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAtUnixMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearAtUnixMs() => $_clearField(4);
}

/// The playing entry started, paused, resumed, stalled, recovered or ended on the room stream.
class ProgressChanged extends $pb.GeneratedMessage {
  factory ProgressChanged({
    $core.String? entryId,
    Progress? progress,
  }) {
    final result = ProgressChanged._();
    if (entryId != null) result.entryId = entryId;
    if (progress != null) result.progress = progress;
    return result;
  }

  ProgressChanged._();

  factory ProgressChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ProgressChanged()..mergeFromBuffer(data, registry);
  factory ProgressChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ProgressChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ProgressChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ProgressChanged.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..aOM<Progress>(2, _omitFieldNames ? '' : 'progress',
        subBuilder: Progress.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProgressChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ProgressChanged copyWith(void Function(ProgressChanged) updates) =>
      super.copyWith((message) => updates(message as ProgressChanged))
          as ProgressChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ProgressChanged() / ProgressChanged.new instead')
  static ProgressChanged create() => ProgressChanged._();
  static $pb.GeneratedMessage $_createMessage() => ProgressChanged._();
  @$core.override
  ProgressChanged createEmptyInstance() => ProgressChanged._();
  @$core.pragma('dart2js:noInline')
  static ProgressChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ProgressChanged>(
          ProgressChanged.$_createMessage);
  static ProgressChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);

  @$pb.TagNumber(2)
  Progress get progress => $_getN(1);
  @$pb.TagNumber(2)
  set progress(Progress value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasProgress() => $_has(1);
  @$pb.TagNumber(2)
  void clearProgress() => $_clearField(2);
  @$pb.TagNumber(2)
  Progress ensureProgress() => $_ensure(1);
}

/// The listener's stars for the playing entry, filled in by the gateway; unset when unrated.
class MyRating extends $pb.GeneratedMessage {
  factory MyRating({
    $core.String? entryId,
    $0.TrackRef? track,
    $core.int? stars,
  }) {
    final result = MyRating._();
    if (entryId != null) result.entryId = entryId;
    if (track != null) result.track = track;
    if (stars != null) result.stars = stars;
    return result;
  }

  MyRating._();

  factory MyRating.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MyRating()..mergeFromBuffer(data, registry);
  factory MyRating.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MyRating()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MyRating',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: MyRating.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..aOM<$0.TrackRef>(2, _omitFieldNames ? '' : 'track',
        subBuilder: $0.TrackRef.$_createMessage)
    ..aI(3, _omitFieldNames ? '' : 'stars', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MyRating clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MyRating copyWith(void Function(MyRating) updates) =>
      super.copyWith((message) => updates(message as MyRating)) as MyRating;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MyRating() / MyRating.new instead')
  static MyRating create() => MyRating._();
  static $pb.GeneratedMessage $_createMessage() => MyRating._();
  @$core.override
  MyRating createEmptyInstance() => MyRating._();
  @$core.pragma('dart2js:noInline')
  static MyRating getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MyRating>(MyRating.$_createMessage);
  static MyRating? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);

  @$pb.TagNumber(2)
  $0.TrackRef get track => $_getN(1);
  @$pb.TagNumber(2)
  set track($0.TrackRef value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTrack() => $_has(1);
  @$pb.TagNumber(2)
  void clearTrack() => $_clearField(2);
  @$pb.TagNumber(2)
  $0.TrackRef ensureTrack() => $_ensure(1);

  @$pb.TagNumber(3)
  $core.int get stars => $_getIZ(2);
  @$pb.TagNumber(3)
  set stars($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasStars() => $_has(2);
  @$pb.TagNumber(3)
  void clearStars() => $_clearField(3);
}

/// Sent before the QueueChanged that removes a banned track's entries.
class Banned extends $pb.GeneratedMessage {
  factory Banned({
    $0.BanInfo? ban,
  }) {
    final result = Banned._();
    if (ban != null) result.ban = ban;
    return result;
  }

  Banned._();

  factory Banned.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Banned()..mergeFromBuffer(data, registry);
  factory Banned.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Banned()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Banned',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Banned.$_createMessage)
    ..aOM<$0.BanInfo>(1, _omitFieldNames ? '' : 'ban',
        subBuilder: $0.BanInfo.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Banned clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Banned copyWith(void Function(Banned) updates) =>
      super.copyWith((message) => updates(message as Banned)) as Banned;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Banned() / Banned.new instead')
  static Banned create() => Banned._();
  static $pb.GeneratedMessage $_createMessage() => Banned._();
  @$core.override
  Banned createEmptyInstance() => Banned._();
  @$core.pragma('dart2js:noInline')
  static Banned getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Banned>(Banned.$_createMessage);
  static Banned? _defaultInstance;

  @$pb.TagNumber(1)
  $0.BanInfo get ban => $_getN(0);
  @$pb.TagNumber(1)
  set ban($0.BanInfo value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasBan() => $_has(0);
  @$pb.TagNumber(1)
  void clearBan() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.BanInfo ensureBan() => $_ensure(0);
}

/// Empty by_user_id: the ban expired.
class Unbanned extends $pb.GeneratedMessage {
  factory Unbanned({
    $0.BanTarget? target,
    $core.String? byUserId,
    $core.String? byName,
    $core.String? targetName,
  }) {
    final result = Unbanned._();
    if (target != null) result.target = target;
    if (byUserId != null) result.byUserId = byUserId;
    if (byName != null) result.byName = byName;
    if (targetName != null) result.targetName = targetName;
    return result;
  }

  Unbanned._();

  factory Unbanned.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Unbanned()..mergeFromBuffer(data, registry);
  factory Unbanned.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Unbanned()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Unbanned',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Unbanned.$_createMessage)
    ..aOM<$0.BanTarget>(1, _omitFieldNames ? '' : 'target',
        subBuilder: $0.BanTarget.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'byUserId')
    ..aOS(3, _omitFieldNames ? '' : 'byName')
    ..aOS(4, _omitFieldNames ? '' : 'targetName')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Unbanned clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Unbanned copyWith(void Function(Unbanned) updates) =>
      super.copyWith((message) => updates(message as Unbanned)) as Unbanned;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Unbanned() / Unbanned.new instead')
  static Unbanned create() => Unbanned._();
  static $pb.GeneratedMessage $_createMessage() => Unbanned._();
  @$core.override
  Unbanned createEmptyInstance() => Unbanned._();
  @$core.pragma('dart2js:noInline')
  static Unbanned getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Unbanned>(Unbanned.$_createMessage);
  static Unbanned? _defaultInstance;

  @$pb.TagNumber(1)
  $0.BanTarget get target => $_getN(0);
  @$pb.TagNumber(1)
  set target($0.BanTarget value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasTarget() => $_has(0);
  @$pb.TagNumber(1)
  void clearTarget() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.BanTarget ensureTarget() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get byUserId => $_getSZ(1);
  @$pb.TagNumber(2)
  set byUserId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasByUserId() => $_has(1);
  @$pb.TagNumber(2)
  void clearByUserId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get byName => $_getSZ(2);
  @$pb.TagNumber(3)
  set byName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasByName() => $_has(2);
  @$pb.TagNumber(3)
  void clearByName() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get targetName => $_getSZ(3);
  @$pb.TagNumber(4)
  set targetName($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTargetName() => $_has(3);
  @$pb.TagNumber(4)
  void clearTargetName() => $_clearField(4);
}

/// What the user's quota policies allow now, for clients that asked on JoinRoom.
class PolicyWindow extends $pb.GeneratedMessage {
  factory PolicyWindow({
    $core.Iterable<PermissionWindow>? windows,
  }) {
    final result = PolicyWindow._();
    if (windows != null) result.windows.addAll(windows);
    return result;
  }

  PolicyWindow._();

  factory PolicyWindow.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PolicyWindow()..mergeFromBuffer(data, registry);
  factory PolicyWindow.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PolicyWindow()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PolicyWindow',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PolicyWindow.$_createMessage)
    ..pPM<PermissionWindow>(1, _omitFieldNames ? '' : 'windows',
        subBuilder: PermissionWindow.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PolicyWindow clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PolicyWindow copyWith(void Function(PolicyWindow) updates) =>
      super.copyWith((message) => updates(message as PolicyWindow))
          as PolicyWindow;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PolicyWindow() / PolicyWindow.new instead')
  static PolicyWindow create() => PolicyWindow._();
  static $pb.GeneratedMessage $_createMessage() => PolicyWindow._();
  @$core.override
  PolicyWindow createEmptyInstance() => PolicyWindow._();
  @$core.pragma('dart2js:noInline')
  static PolicyWindow getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PolicyWindow>(
          PolicyWindow.$_createMessage);
  static PolicyWindow? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<PermissionWindow> get windows => $_getList(0);
}

/// For vote, the window governs starting a poll; joining one is free.
class PermissionWindow extends $pb.GeneratedMessage {
  factory PermissionWindow({
    $core.String? permission,
    $core.bool? allowed,
    $core.bool? limited,
    $core.int? remaining,
    $core.int? limit,
    $core.int? windowMinutes,
    $fixnum.Int64? resetsAtUnixMs,
    $fixnum.Int64? nextChangeAtUnixMs,
    $fixnum.Int64? retryAtUnixMs,
  }) {
    final result = PermissionWindow._();
    if (permission != null) result.permission = permission;
    if (allowed != null) result.allowed = allowed;
    if (limited != null) result.limited = limited;
    if (remaining != null) result.remaining = remaining;
    if (limit != null) result.limit = limit;
    if (windowMinutes != null) result.windowMinutes = windowMinutes;
    if (resetsAtUnixMs != null) result.resetsAtUnixMs = resetsAtUnixMs;
    if (nextChangeAtUnixMs != null)
      result.nextChangeAtUnixMs = nextChangeAtUnixMs;
    if (retryAtUnixMs != null) result.retryAtUnixMs = retryAtUnixMs;
    return result;
  }

  PermissionWindow._();

  factory PermissionWindow.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PermissionWindow()..mergeFromBuffer(data, registry);
  factory PermissionWindow.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PermissionWindow()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PermissionWindow',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PermissionWindow.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'permission')
    ..aOB(2, _omitFieldNames ? '' : 'allowed')
    ..aOB(3, _omitFieldNames ? '' : 'limited')
    ..aI(4, _omitFieldNames ? '' : 'remaining', fieldType: $pb.PbFieldType.OU3)
    ..aI(5, _omitFieldNames ? '' : 'limit', fieldType: $pb.PbFieldType.OU3)
    ..aI(6, _omitFieldNames ? '' : 'windowMinutes',
        fieldType: $pb.PbFieldType.OU3)
    ..aInt64(7, _omitFieldNames ? '' : 'resetsAtUnixMs')
    ..aInt64(8, _omitFieldNames ? '' : 'nextChangeAtUnixMs')
    ..aInt64(9, _omitFieldNames ? '' : 'retryAtUnixMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PermissionWindow clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PermissionWindow copyWith(void Function(PermissionWindow) updates) =>
      super.copyWith((message) => updates(message as PermissionWindow))
          as PermissionWindow;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PermissionWindow() / PermissionWindow.new instead')
  static PermissionWindow create() => PermissionWindow._();
  static $pb.GeneratedMessage $_createMessage() => PermissionWindow._();
  @$core.override
  PermissionWindow createEmptyInstance() => PermissionWindow._();
  @$core.pragma('dart2js:noInline')
  static PermissionWindow getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PermissionWindow>(
          PermissionWindow.$_createMessage);
  static PermissionWindow? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get permission => $_getSZ(0);
  @$pb.TagNumber(1)
  set permission($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPermission() => $_has(0);
  @$pb.TagNumber(1)
  void clearPermission() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get allowed => $_getBF(1);
  @$pb.TagNumber(2)
  set allowed($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAllowed() => $_has(1);
  @$pb.TagNumber(2)
  void clearAllowed() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get limited => $_getBF(2);
  @$pb.TagNumber(3)
  set limited($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasLimited() => $_has(2);
  @$pb.TagNumber(3)
  void clearLimited() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get remaining => $_getIZ(3);
  @$pb.TagNumber(4)
  set remaining($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRemaining() => $_has(3);
  @$pb.TagNumber(4)
  void clearRemaining() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.int get limit => $_getIZ(4);
  @$pb.TagNumber(5)
  set limit($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasLimit() => $_has(4);
  @$pb.TagNumber(5)
  void clearLimit() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.int get windowMinutes => $_getIZ(5);
  @$pb.TagNumber(6)
  set windowMinutes($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasWindowMinutes() => $_has(5);
  @$pb.TagNumber(6)
  void clearWindowMinutes() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get resetsAtUnixMs => $_getI64(6);
  @$pb.TagNumber(7)
  set resetsAtUnixMs($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasResetsAtUnixMs() => $_has(6);
  @$pb.TagNumber(7)
  void clearResetsAtUnixMs() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get nextChangeAtUnixMs => $_getI64(7);
  @$pb.TagNumber(8)
  set nextChangeAtUnixMs($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasNextChangeAtUnixMs() => $_has(7);
  @$pb.TagNumber(8)
  void clearNextChangeAtUnixMs() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get retryAtUnixMs => $_getI64(8);
  @$pb.TagNumber(9)
  set retryAtUnixMs($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasRetryAtUnixMs() => $_has(8);
  @$pb.TagNumber(9)
  void clearRetryAtUnixMs() => $_clearField(9);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
