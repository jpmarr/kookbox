// This is a generated file - do not edit.
//
// Generated from kookbox/v1/model.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

import 'model.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'model.pbenum.dart';

class TrackRef extends $pb.GeneratedMessage {
  factory TrackRef({
    $core.String? source,
    $core.String? id,
  }) {
    final result = TrackRef._();
    if (source != null) result.source = source;
    if (id != null) result.id = id;
    return result;
  }

  TrackRef._();

  factory TrackRef.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TrackRef()..mergeFromBuffer(data, registry);
  factory TrackRef.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TrackRef()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TrackRef',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: TrackRef.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'source')
    ..aOS(2, _omitFieldNames ? '' : 'id')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TrackRef clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TrackRef copyWith(void Function(TrackRef) updates) =>
      super.copyWith((message) => updates(message as TrackRef)) as TrackRef;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TrackRef() / TrackRef.new instead')
  static TrackRef create() => TrackRef._();
  static $pb.GeneratedMessage $_createMessage() => TrackRef._();
  @$core.override
  TrackRef createEmptyInstance() => TrackRef._();
  @$core.pragma('dart2js:noInline')
  static TrackRef getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TrackRef>(TrackRef.$_createMessage);
  static TrackRef? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get source => $_getSZ(0);
  @$pb.TagNumber(1)
  set source($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get id => $_getSZ(1);
  @$pb.TagNumber(2)
  set id($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasId() => $_has(1);
  @$pb.TagNumber(2)
  void clearId() => $_clearField(2);
}

class AlbumRef extends $pb.GeneratedMessage {
  factory AlbumRef({
    $core.String? source,
    $core.String? id,
  }) {
    final result = AlbumRef._();
    if (source != null) result.source = source;
    if (id != null) result.id = id;
    return result;
  }

  AlbumRef._();

  factory AlbumRef.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AlbumRef()..mergeFromBuffer(data, registry);
  factory AlbumRef.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      AlbumRef()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AlbumRef',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: AlbumRef.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'source')
    ..aOS(2, _omitFieldNames ? '' : 'id')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AlbumRef clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AlbumRef copyWith(void Function(AlbumRef) updates) =>
      super.copyWith((message) => updates(message as AlbumRef)) as AlbumRef;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use AlbumRef() / AlbumRef.new instead')
  static AlbumRef create() => AlbumRef._();
  static $pb.GeneratedMessage $_createMessage() => AlbumRef._();
  @$core.override
  AlbumRef createEmptyInstance() => AlbumRef._();
  @$core.pragma('dart2js:noInline')
  static AlbumRef getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AlbumRef>(AlbumRef.$_createMessage);
  static AlbumRef? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get source => $_getSZ(0);
  @$pb.TagNumber(1)
  set source($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get id => $_getSZ(1);
  @$pb.TagNumber(2)
  set id($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasId() => $_has(1);
  @$pb.TagNumber(2)
  void clearId() => $_clearField(2);
}

class Track extends $pb.GeneratedMessage {
  factory Track({
    TrackRef? ref,
    $core.String? title,
    $core.String? artist,
    $core.String? album,
    $core.int? durationMs,
    $core.String? artUrl,
    $core.String? link,
    $core.Iterable<$core.String>? alsoOn,
    $fixnum.Int64? addedUnixMs,
  }) {
    final result = Track._();
    if (ref != null) result.ref = ref;
    if (title != null) result.title = title;
    if (artist != null) result.artist = artist;
    if (album != null) result.album = album;
    if (durationMs != null) result.durationMs = durationMs;
    if (artUrl != null) result.artUrl = artUrl;
    if (link != null) result.link = link;
    if (alsoOn != null) result.alsoOn.addAll(alsoOn);
    if (addedUnixMs != null) result.addedUnixMs = addedUnixMs;
    return result;
  }

  Track._();

  factory Track.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Track()..mergeFromBuffer(data, registry);
  factory Track.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Track()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Track',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Track.$_createMessage)
    ..aOM<TrackRef>(1, _omitFieldNames ? '' : 'ref',
        subBuilder: TrackRef.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..aOS(3, _omitFieldNames ? '' : 'artist')
    ..aOS(4, _omitFieldNames ? '' : 'album')
    ..aI(5, _omitFieldNames ? '' : 'durationMs', fieldType: $pb.PbFieldType.OU3)
    ..aOS(6, _omitFieldNames ? '' : 'artUrl')
    ..aOS(7, _omitFieldNames ? '' : 'link')
    ..pPS(8, _omitFieldNames ? '' : 'alsoOn')
    ..aInt64(9, _omitFieldNames ? '' : 'addedUnixMs')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Track clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Track copyWith(void Function(Track) updates) =>
      super.copyWith((message) => updates(message as Track)) as Track;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Track() / Track.new instead')
  static Track create() => Track._();
  static $pb.GeneratedMessage $_createMessage() => Track._();
  @$core.override
  Track createEmptyInstance() => Track._();
  @$core.pragma('dart2js:noInline')
  static Track getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Track>(Track.$_createMessage);
  static Track? _defaultInstance;

  @$pb.TagNumber(1)
  TrackRef get ref => $_getN(0);
  @$pb.TagNumber(1)
  set ref(TrackRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRef() => $_has(0);
  @$pb.TagNumber(1)
  void clearRef() => $_clearField(1);
  @$pb.TagNumber(1)
  TrackRef ensureRef() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get title => $_getSZ(1);
  @$pb.TagNumber(2)
  set title($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTitle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitle() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get artist => $_getSZ(2);
  @$pb.TagNumber(3)
  set artist($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasArtist() => $_has(2);
  @$pb.TagNumber(3)
  void clearArtist() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get album => $_getSZ(3);
  @$pb.TagNumber(4)
  set album($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAlbum() => $_has(3);
  @$pb.TagNumber(4)
  void clearAlbum() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.int get durationMs => $_getIZ(4);
  @$pb.TagNumber(5)
  set durationMs($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasDurationMs() => $_has(4);
  @$pb.TagNumber(5)
  void clearDurationMs() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get artUrl => $_getSZ(5);
  @$pb.TagNumber(6)
  set artUrl($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasArtUrl() => $_has(5);
  @$pb.TagNumber(6)
  void clearArtUrl() => $_clearField(6);

  /// The track's page on its source, for sources whose terms require attribution.
  @$pb.TagNumber(7)
  $core.String get link => $_getSZ(6);
  @$pb.TagNumber(7)
  set link($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasLink() => $_has(6);
  @$pb.TagNumber(7)
  void clearLink() => $_clearField(7);

  /// Other sources in the same search with this recording (same ISRC).
  @$pb.TagNumber(8)
  $pb.PbList<$core.String> get alsoOn => $_getList(7);

  /// Library tracks only.
  @$pb.TagNumber(9)
  $fixnum.Int64 get addedUnixMs => $_getI64(8);
  @$pb.TagNumber(9)
  set addedUnixMs($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasAddedUnixMs() => $_has(8);
  @$pb.TagNumber(9)
  void clearAddedUnixMs() => $_clearField(9);
}

class QueueEntry extends $pb.GeneratedMessage {
  factory QueueEntry({
    $core.String? id,
    Track? track,
    $core.String? requestedByUserId,
    $core.String? dedication,
    $core.bool? locked,
    $core.bool? nonAutoplay,
    Poll? poll,
    $core.String? requestedByName,
  }) {
    final result = QueueEntry._();
    if (id != null) result.id = id;
    if (track != null) result.track = track;
    if (requestedByUserId != null) result.requestedByUserId = requestedByUserId;
    if (dedication != null) result.dedication = dedication;
    if (locked != null) result.locked = locked;
    if (nonAutoplay != null) result.nonAutoplay = nonAutoplay;
    if (poll != null) result.poll = poll;
    if (requestedByName != null) result.requestedByName = requestedByName;
    return result;
  }

  QueueEntry._();

  factory QueueEntry.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueEntry()..mergeFromBuffer(data, registry);
  factory QueueEntry.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      QueueEntry()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'QueueEntry',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: QueueEntry.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOM<Track>(2, _omitFieldNames ? '' : 'track',
        subBuilder: Track.$_createMessage)
    ..aOS(3, _omitFieldNames ? '' : 'requestedByUserId')
    ..aOS(4, _omitFieldNames ? '' : 'dedication')
    ..aOB(5, _omitFieldNames ? '' : 'locked')
    ..aOB(6, _omitFieldNames ? '' : 'nonAutoplay')
    ..aOM<Poll>(7, _omitFieldNames ? '' : 'poll',
        subBuilder: Poll.$_createMessage)
    ..aOS(8, _omitFieldNames ? '' : 'requestedByName')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueEntry clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  QueueEntry copyWith(void Function(QueueEntry) updates) =>
      super.copyWith((message) => updates(message as QueueEntry)) as QueueEntry;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use QueueEntry() / QueueEntry.new instead')
  static QueueEntry create() => QueueEntry._();
  static $pb.GeneratedMessage $_createMessage() => QueueEntry._();
  @$core.override
  QueueEntry createEmptyInstance() => QueueEntry._();
  @$core.pragma('dart2js:noInline')
  static QueueEntry getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<QueueEntry>(QueueEntry.$_createMessage);
  static QueueEntry? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  Track get track => $_getN(1);
  @$pb.TagNumber(2)
  set track(Track value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTrack() => $_has(1);
  @$pb.TagNumber(2)
  void clearTrack() => $_clearField(2);
  @$pb.TagNumber(2)
  Track ensureTrack() => $_ensure(1);

  /// Empty for shuffle fillers.
  @$pb.TagNumber(3)
  $core.String get requestedByUserId => $_getSZ(2);
  @$pb.TagNumber(3)
  set requestedByUserId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRequestedByUserId() => $_has(2);
  @$pb.TagNumber(3)
  void clearRequestedByUserId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get dedication => $_getSZ(3);
  @$pb.TagNumber(4)
  set dedication($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDedication() => $_has(3);
  @$pb.TagNumber(4)
  void clearDedication() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get locked => $_getBF(4);
  @$pb.TagNumber(5)
  set locked($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasLocked() => $_has(4);
  @$pb.TagNumber(5)
  void clearLocked() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get nonAutoplay => $_getBF(5);
  @$pb.TagNumber(6)
  set nonAutoplay($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasNonAutoplay() => $_has(5);
  @$pb.TagNumber(6)
  void clearNonAutoplay() => $_clearField(6);

  @$pb.TagNumber(7)
  Poll get poll => $_getN(6);
  @$pb.TagNumber(7)
  set poll(Poll value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasPoll() => $_has(6);
  @$pb.TagNumber(7)
  void clearPoll() => $_clearField(7);
  @$pb.TagNumber(7)
  Poll ensurePoll() => $_ensure(6);

  @$pb.TagNumber(8)
  $core.String get requestedByName => $_getSZ(7);
  @$pb.TagNumber(8)
  set requestedByName($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasRequestedByName() => $_has(7);
  @$pb.TagNumber(8)
  void clearRequestedByName() => $_clearField(8);
}

/// Clients count down to ends_at_unix_ms; there are no tick events.
class Poll extends $pb.GeneratedMessage {
  factory Poll({
    $core.String? startedByUserId,
    $fixnum.Int64? endsAtUnixMs,
    $core.int? durationMs,
    $core.Iterable<$core.String>? keepUserIds,
    $core.Iterable<$core.String>? skipUserIds,
    PollOutcome? outcome,
  }) {
    final result = Poll._();
    if (startedByUserId != null) result.startedByUserId = startedByUserId;
    if (endsAtUnixMs != null) result.endsAtUnixMs = endsAtUnixMs;
    if (durationMs != null) result.durationMs = durationMs;
    if (keepUserIds != null) result.keepUserIds.addAll(keepUserIds);
    if (skipUserIds != null) result.skipUserIds.addAll(skipUserIds);
    if (outcome != null) result.outcome = outcome;
    return result;
  }

  Poll._();

  factory Poll.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Poll()..mergeFromBuffer(data, registry);
  factory Poll.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Poll()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Poll',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Poll.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'startedByUserId')
    ..aInt64(2, _omitFieldNames ? '' : 'endsAtUnixMs')
    ..aI(3, _omitFieldNames ? '' : 'durationMs', fieldType: $pb.PbFieldType.OU3)
    ..pPS(4, _omitFieldNames ? '' : 'keepUserIds')
    ..pPS(5, _omitFieldNames ? '' : 'skipUserIds')
    ..aE<PollOutcome>(6, _omitFieldNames ? '' : 'outcome',
        enumValues: PollOutcome.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Poll clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Poll copyWith(void Function(Poll) updates) =>
      super.copyWith((message) => updates(message as Poll)) as Poll;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Poll() / Poll.new instead')
  static Poll create() => Poll._();
  static $pb.GeneratedMessage $_createMessage() => Poll._();
  @$core.override
  Poll createEmptyInstance() => Poll._();
  @$core.pragma('dart2js:noInline')
  static Poll getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Poll>(Poll.$_createMessage);
  static Poll? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get startedByUserId => $_getSZ(0);
  @$pb.TagNumber(1)
  set startedByUserId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStartedByUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearStartedByUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get endsAtUnixMs => $_getI64(1);
  @$pb.TagNumber(2)
  set endsAtUnixMs($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEndsAtUnixMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearEndsAtUnixMs() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get durationMs => $_getIZ(2);
  @$pb.TagNumber(3)
  set durationMs($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDurationMs() => $_has(2);
  @$pb.TagNumber(3)
  void clearDurationMs() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<$core.String> get keepUserIds => $_getList(3);

  @$pb.TagNumber(5)
  $pb.PbList<$core.String> get skipUserIds => $_getList(4);

  /// Unspecified while the poll runs.
  @$pb.TagNumber(6)
  PollOutcome get outcome => $_getN(5);
  @$pb.TagNumber(6)
  set outcome(PollOutcome value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasOutcome() => $_has(5);
  @$pb.TagNumber(6)
  void clearOutcome() => $_clearField(6);
}

enum BanTarget_Target { userId, track, notSet }

class BanTarget extends $pb.GeneratedMessage {
  factory BanTarget({
    $core.String? userId,
    TrackRef? track,
  }) {
    final result = BanTarget._();
    if (userId != null) result.userId = userId;
    if (track != null) result.track = track;
    return result;
  }

  BanTarget._();

  factory BanTarget.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BanTarget()..mergeFromBuffer(data, registry);
  factory BanTarget.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BanTarget()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, BanTarget_Target> _BanTarget_TargetByTag = {
    1: BanTarget_Target.userId,
    2: BanTarget_Target.track,
    0: BanTarget_Target.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BanTarget',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: BanTarget.$_createMessage)
    ..oo(0, [1, 2])
    ..aOS(1, _omitFieldNames ? '' : 'userId')
    ..aOM<TrackRef>(2, _omitFieldNames ? '' : 'track',
        subBuilder: TrackRef.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BanTarget clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BanTarget copyWith(void Function(BanTarget) updates) =>
      super.copyWith((message) => updates(message as BanTarget)) as BanTarget;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use BanTarget() / BanTarget.new instead')
  static BanTarget create() => BanTarget._();
  static $pb.GeneratedMessage $_createMessage() => BanTarget._();
  @$core.override
  BanTarget createEmptyInstance() => BanTarget._();
  @$core.pragma('dart2js:noInline')
  static BanTarget getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BanTarget>(BanTarget.$_createMessage);
  static BanTarget? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  BanTarget_Target whichTarget() => _BanTarget_TargetByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  void clearTarget() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.String get userId => $_getSZ(0);
  @$pb.TagNumber(1)
  set userId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearUserId() => $_clearField(1);

  @$pb.TagNumber(2)
  TrackRef get track => $_getN(1);
  @$pb.TagNumber(2)
  set track(TrackRef value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTrack() => $_has(1);
  @$pb.TagNumber(2)
  void clearTrack() => $_clearField(2);
  @$pb.TagNumber(2)
  TrackRef ensureTrack() => $_ensure(1);
}

/// Unset until_unix_ms: permanent.
class BanInfo extends $pb.GeneratedMessage {
  factory BanInfo({
    BanTarget? target,
    $fixnum.Int64? untilUnixMs,
    $core.String? byUserId,
  }) {
    final result = BanInfo._();
    if (target != null) result.target = target;
    if (untilUnixMs != null) result.untilUnixMs = untilUnixMs;
    if (byUserId != null) result.byUserId = byUserId;
    return result;
  }

  BanInfo._();

  factory BanInfo.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BanInfo()..mergeFromBuffer(data, registry);
  factory BanInfo.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BanInfo()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BanInfo',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: BanInfo.$_createMessage)
    ..aOM<BanTarget>(1, _omitFieldNames ? '' : 'target',
        subBuilder: BanTarget.$_createMessage)
    ..aInt64(2, _omitFieldNames ? '' : 'untilUnixMs')
    ..aOS(3, _omitFieldNames ? '' : 'byUserId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BanInfo clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BanInfo copyWith(void Function(BanInfo) updates) =>
      super.copyWith((message) => updates(message as BanInfo)) as BanInfo;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use BanInfo() / BanInfo.new instead')
  static BanInfo create() => BanInfo._();
  static $pb.GeneratedMessage $_createMessage() => BanInfo._();
  @$core.override
  BanInfo createEmptyInstance() => BanInfo._();
  @$core.pragma('dart2js:noInline')
  static BanInfo getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BanInfo>(BanInfo.$_createMessage);
  static BanInfo? _defaultInstance;

  @$pb.TagNumber(1)
  BanTarget get target => $_getN(0);
  @$pb.TagNumber(1)
  set target(BanTarget value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasTarget() => $_has(0);
  @$pb.TagNumber(1)
  void clearTarget() => $_clearField(1);
  @$pb.TagNumber(1)
  BanTarget ensureTarget() => $_ensure(0);

  @$pb.TagNumber(2)
  $fixnum.Int64 get untilUnixMs => $_getI64(1);
  @$pb.TagNumber(2)
  set untilUnixMs($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUntilUnixMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearUntilUnixMs() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get byUserId => $_getSZ(2);
  @$pb.TagNumber(3)
  set byUserId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasByUserId() => $_has(2);
  @$pb.TagNumber(3)
  void clearByUserId() => $_clearField(3);
}

class PolicySpec extends $pb.GeneratedMessage {
  factory PolicySpec({
    $core.Iterable<PolicyRule>? rules,
  }) {
    final result = PolicySpec._();
    if (rules != null) result.rules.addAll(rules);
    return result;
  }

  PolicySpec._();

  factory PolicySpec.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PolicySpec()..mergeFromBuffer(data, registry);
  factory PolicySpec.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PolicySpec()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PolicySpec',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PolicySpec.$_createMessage)
    ..pPM<PolicyRule>(1, _omitFieldNames ? '' : 'rules',
        subBuilder: PolicyRule.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PolicySpec clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PolicySpec copyWith(void Function(PolicySpec) updates) =>
      super.copyWith((message) => updates(message as PolicySpec)) as PolicySpec;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PolicySpec() / PolicySpec.new instead')
  static PolicySpec create() => PolicySpec._();
  static $pb.GeneratedMessage $_createMessage() => PolicySpec._();
  @$core.override
  PolicySpec createEmptyInstance() => PolicySpec._();
  @$core.pragma('dart2js:noInline')
  static PolicySpec getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PolicySpec>(PolicySpec.$_createMessage);
  static PolicySpec? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<PolicyRule> get rules => $_getList(0);
}

/// No days: every day. Minutes run from local midnight; unset from and to: the whole day.
/// A to at or before from runs past midnight. quota_count and quota_window_minutes go together.
class PolicyRule extends $pb.GeneratedMessage {
  factory PolicyRule({
    $core.Iterable<Weekday>? days,
    $core.int? fromMinute,
    $core.int? toMinute,
    $core.bool? deny,
    $core.int? quotaCount,
    $core.int? quotaWindowMinutes,
  }) {
    final result = PolicyRule._();
    if (days != null) result.days.addAll(days);
    if (fromMinute != null) result.fromMinute = fromMinute;
    if (toMinute != null) result.toMinute = toMinute;
    if (deny != null) result.deny = deny;
    if (quotaCount != null) result.quotaCount = quotaCount;
    if (quotaWindowMinutes != null)
      result.quotaWindowMinutes = quotaWindowMinutes;
    return result;
  }

  PolicyRule._();

  factory PolicyRule.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PolicyRule()..mergeFromBuffer(data, registry);
  factory PolicyRule.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PolicyRule()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PolicyRule',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PolicyRule.$_createMessage)
    ..pc<Weekday>(1, _omitFieldNames ? '' : 'days', $pb.PbFieldType.KE,
        valueOf: Weekday.valueOf,
        enumValues: Weekday.values,
        defaultEnumValue: Weekday.WEEKDAY_UNSPECIFIED)
    ..aI(2, _omitFieldNames ? '' : 'fromMinute', fieldType: $pb.PbFieldType.OU3)
    ..aI(3, _omitFieldNames ? '' : 'toMinute', fieldType: $pb.PbFieldType.OU3)
    ..aOB(4, _omitFieldNames ? '' : 'deny')
    ..aI(5, _omitFieldNames ? '' : 'quotaCount', fieldType: $pb.PbFieldType.OU3)
    ..aI(6, _omitFieldNames ? '' : 'quotaWindowMinutes',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PolicyRule clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PolicyRule copyWith(void Function(PolicyRule) updates) =>
      super.copyWith((message) => updates(message as PolicyRule)) as PolicyRule;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PolicyRule() / PolicyRule.new instead')
  static PolicyRule create() => PolicyRule._();
  static $pb.GeneratedMessage $_createMessage() => PolicyRule._();
  @$core.override
  PolicyRule createEmptyInstance() => PolicyRule._();
  @$core.pragma('dart2js:noInline')
  static PolicyRule getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PolicyRule>(PolicyRule.$_createMessage);
  static PolicyRule? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Weekday> get days => $_getList(0);

  @$pb.TagNumber(2)
  $core.int get fromMinute => $_getIZ(1);
  @$pb.TagNumber(2)
  set fromMinute($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasFromMinute() => $_has(1);
  @$pb.TagNumber(2)
  void clearFromMinute() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get toMinute => $_getIZ(2);
  @$pb.TagNumber(3)
  set toMinute($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasToMinute() => $_has(2);
  @$pb.TagNumber(3)
  void clearToMinute() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get deny => $_getBF(3);
  @$pb.TagNumber(4)
  set deny($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDeny() => $_has(3);
  @$pb.TagNumber(4)
  void clearDeny() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.int get quotaCount => $_getIZ(4);
  @$pb.TagNumber(5)
  set quotaCount($core.int value) => $_setUnsignedInt32(4, value);
  @$pb.TagNumber(5)
  $core.bool hasQuotaCount() => $_has(4);
  @$pb.TagNumber(5)
  void clearQuotaCount() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.int get quotaWindowMinutes => $_getIZ(5);
  @$pb.TagNumber(6)
  set quotaWindowMinutes($core.int value) => $_setUnsignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasQuotaWindowMinutes() => $_has(5);
  @$pb.TagNumber(6)
  void clearQuotaWindowMinutes() => $_clearField(6);
}

enum TokenValue_Value { color, number, choice, flag, notSet }

/// color: #AARRGGBB.
class TokenValue extends $pb.GeneratedMessage {
  factory TokenValue({
    $core.String? color,
    $core.double? number,
    $core.String? choice,
    $core.bool? flag,
  }) {
    final result = TokenValue._();
    if (color != null) result.color = color;
    if (number != null) result.number = number;
    if (choice != null) result.choice = choice;
    if (flag != null) result.flag = flag;
    return result;
  }

  TokenValue._();

  factory TokenValue.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TokenValue()..mergeFromBuffer(data, registry);
  factory TokenValue.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TokenValue()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, TokenValue_Value> _TokenValue_ValueByTag = {
    1: TokenValue_Value.color,
    2: TokenValue_Value.number,
    3: TokenValue_Value.choice,
    4: TokenValue_Value.flag,
    0: TokenValue_Value.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TokenValue',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: TokenValue.$_createMessage)
    ..oo(0, [1, 2, 3, 4])
    ..aOS(1, _omitFieldNames ? '' : 'color')
    ..aD(2, _omitFieldNames ? '' : 'number')
    ..aOS(3, _omitFieldNames ? '' : 'choice')
    ..aOB(4, _omitFieldNames ? '' : 'flag')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TokenValue clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TokenValue copyWith(void Function(TokenValue) updates) =>
      super.copyWith((message) => updates(message as TokenValue)) as TokenValue;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TokenValue() / TokenValue.new instead')
  static TokenValue create() => TokenValue._();
  static $pb.GeneratedMessage $_createMessage() => TokenValue._();
  @$core.override
  TokenValue createEmptyInstance() => TokenValue._();
  @$core.pragma('dart2js:noInline')
  static TokenValue getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TokenValue>(TokenValue.$_createMessage);
  static TokenValue? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  TokenValue_Value whichValue() => _TokenValue_ValueByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  void clearValue() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.String get color => $_getSZ(0);
  @$pb.TagNumber(1)
  set color($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasColor() => $_has(0);
  @$pb.TagNumber(1)
  void clearColor() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.double get number => $_getN(1);
  @$pb.TagNumber(2)
  set number($core.double value) => $_setDouble(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNumber() => $_has(1);
  @$pb.TagNumber(2)
  void clearNumber() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get choice => $_getSZ(2);
  @$pb.TagNumber(3)
  set choice($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasChoice() => $_has(2);
  @$pb.TagNumber(3)
  void clearChoice() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get flag => $_getBF(3);
  @$pb.TagNumber(4)
  set flag($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFlag() => $_has(3);
  @$pb.TagNumber(4)
  void clearFlag() => $_clearField(4);
}

/// Skin defaults, then the room theme, then active events by priority. fx is sorted; empty active_event_id: none.
class ResolvedTheme extends $pb.GeneratedMessage {
  factory ResolvedTheme({
    $core.String? skinId,
    $core.Iterable<$core.MapEntry<$core.String, TokenValue>>? tokens,
    $core.Iterable<$core.String>? fx,
    $core.String? activeEventId,
  }) {
    final result = ResolvedTheme._();
    if (skinId != null) result.skinId = skinId;
    if (tokens != null) result.tokens.addEntries(tokens);
    if (fx != null) result.fx.addAll(fx);
    if (activeEventId != null) result.activeEventId = activeEventId;
    return result;
  }

  ResolvedTheme._();

  factory ResolvedTheme.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResolvedTheme()..mergeFromBuffer(data, registry);
  factory ResolvedTheme.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ResolvedTheme()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ResolvedTheme',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ResolvedTheme.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'skinId')
    ..m<$core.String, TokenValue>(2, _omitFieldNames ? '' : 'tokens',
        entryClassName: 'ResolvedTheme.TokensEntry',
        keyFieldType: $pb.PbFieldType.OS,
        valueFieldType: $pb.PbFieldType.OM,
        valueCreator: TokenValue.$_createMessage,
        valueDefaultOrMaker: TokenValue.getDefault,
        packageName: const $pb.PackageName('kookbox.v1'))
    ..pPS(3, _omitFieldNames ? '' : 'fx')
    ..aOS(4, _omitFieldNames ? '' : 'activeEventId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResolvedTheme clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ResolvedTheme copyWith(void Function(ResolvedTheme) updates) =>
      super.copyWith((message) => updates(message as ResolvedTheme))
          as ResolvedTheme;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ResolvedTheme() / ResolvedTheme.new instead')
  static ResolvedTheme create() => ResolvedTheme._();
  static $pb.GeneratedMessage $_createMessage() => ResolvedTheme._();
  @$core.override
  ResolvedTheme createEmptyInstance() => ResolvedTheme._();
  @$core.pragma('dart2js:noInline')
  static ResolvedTheme getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ResolvedTheme>(
          ResolvedTheme.$_createMessage);
  static ResolvedTheme? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get skinId => $_getSZ(0);
  @$pb.TagNumber(1)
  set skinId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSkinId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSkinId() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbMap<$core.String, TokenValue> get tokens => $_getMap(1);

  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get fx => $_getList(2);

  @$pb.TagNumber(4)
  $core.String get activeEventId => $_getSZ(3);
  @$pb.TagNumber(4)
  set activeEventId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasActiveEventId() => $_has(3);
  @$pb.TagNumber(4)
  void clearActiveEventId() => $_clearField(4);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
