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
    0: Event_Body.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Event',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Event.$_createMessage)
    ..oo(0, [10, 11, 12, 13, 14, 15, 16, 17])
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
  Event_Body whichBody() => _Event_BodyByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  @$pb.TagNumber(16)
  @$pb.TagNumber(17)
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
}

/// The enclosing Event's seq is the boundary: the next event is seq + 1.
class Snapshot extends $pb.GeneratedMessage {
  factory Snapshot({
    $core.String? epoch,
    $0.QueueEntry? nowPlaying,
    $fixnum.Int64? nowPlayingStartsAtStreamPosMs,
    $core.int? nowPlayingMyRating,
    $core.Iterable<$0.QueueEntry>? queue,
  }) {
    final result = Snapshot._();
    if (epoch != null) result.epoch = epoch;
    if (nowPlaying != null) result.nowPlaying = nowPlaying;
    if (nowPlayingStartsAtStreamPosMs != null)
      result.nowPlayingStartsAtStreamPosMs = nowPlayingStartsAtStreamPosMs;
    if (nowPlayingMyRating != null)
      result.nowPlayingMyRating = nowPlayingMyRating;
    if (queue != null) result.queue.addAll(queue);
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
}

/// Unset starts_at_stream_pos_ms: the track is not on the room stream.
class TrackChanged extends $pb.GeneratedMessage {
  factory TrackChanged({
    $0.QueueEntry? entry,
    $fixnum.Int64? startsAtStreamPosMs,
    $core.int? myRating,
  }) {
    final result = TrackChanged._();
    if (entry != null) result.entry = entry;
    if (startsAtStreamPosMs != null)
      result.startsAtStreamPosMs = startsAtStreamPosMs;
    if (myRating != null) result.myRating = myRating;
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
}

/// Ops apply in order.
class QueueChanged extends $pb.GeneratedMessage {
  factory QueueChanged({
    QueueChangeReason? reason,
    $core.String? byUserId,
    $core.Iterable<QueueOp>? ops,
  }) {
    final result = QueueChanged._();
    if (reason != null) result.reason = reason;
    if (byUserId != null) result.byUserId = byUserId;
    if (ops != null) result.ops.addAll(ops);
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

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
