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
    $core.int? rating,
    $core.Iterable<$core.String>? tags,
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
    if (rating != null) result.rating = rating;
    if (tags != null) result.tags.addAll(tags);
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
    ..aI(10, _omitFieldNames ? '' : 'rating', fieldType: $pb.PbFieldType.OU3)
    ..pPS(11, _omitFieldNames ? '' : 'tags')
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

  /// Library tracks only: the caller's stars, or rated_by's when the listing asked for them; unset when unrated.
  @$pb.TagNumber(10)
  $core.int get rating => $_getIZ(9);
  @$pb.TagNumber(10)
  set rating($core.int value) => $_setUnsignedInt32(9, value);
  @$pb.TagNumber(10)
  $core.bool hasRating() => $_has(9);
  @$pb.TagNumber(10)
  void clearRating() => $_clearField(10);

  /// Library tracks only: the track's library tags, sorted.
  @$pb.TagNumber(11)
  $pb.PbList<$core.String> get tags => $_getList(10);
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
    $core.String? dedicatedToUserId,
    $core.String? dedicatedToName,
    $core.String? requestedByAvatar,
    $core.String? dedicatedToAvatar,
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
    if (dedicatedToUserId != null) result.dedicatedToUserId = dedicatedToUserId;
    if (dedicatedToName != null) result.dedicatedToName = dedicatedToName;
    if (requestedByAvatar != null) result.requestedByAvatar = requestedByAvatar;
    if (dedicatedToAvatar != null) result.dedicatedToAvatar = dedicatedToAvatar;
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
    ..aOS(9, _omitFieldNames ? '' : 'dedicatedToUserId')
    ..aOS(10, _omitFieldNames ? '' : 'dedicatedToName')
    ..aOS(11, _omitFieldNames ? '' : 'requestedByAvatar')
    ..aOS(12, _omitFieldNames ? '' : 'dedicatedToAvatar')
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

  @$pb.TagNumber(9)
  $core.String get dedicatedToUserId => $_getSZ(8);
  @$pb.TagNumber(9)
  set dedicatedToUserId($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasDedicatedToUserId() => $_has(8);
  @$pb.TagNumber(9)
  void clearDedicatedToUserId() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.String get dedicatedToName => $_getSZ(9);
  @$pb.TagNumber(10)
  set dedicatedToName($core.String value) => $_setString(9, value);
  @$pb.TagNumber(10)
  $core.bool hasDedicatedToName() => $_has(9);
  @$pb.TagNumber(10)
  void clearDedicatedToName() => $_clearField(10);

  /// Avatar keys as stored on the user; unset when the user has none.
  @$pb.TagNumber(11)
  $core.String get requestedByAvatar => $_getSZ(10);
  @$pb.TagNumber(11)
  set requestedByAvatar($core.String value) => $_setString(10, value);
  @$pb.TagNumber(11)
  $core.bool hasRequestedByAvatar() => $_has(10);
  @$pb.TagNumber(11)
  void clearRequestedByAvatar() => $_clearField(11);

  @$pb.TagNumber(12)
  $core.String get dedicatedToAvatar => $_getSZ(11);
  @$pb.TagNumber(12)
  set dedicatedToAvatar($core.String value) => $_setString(11, value);
  @$pb.TagNumber(12)
  $core.bool hasDedicatedToAvatar() => $_has(11);
  @$pb.TagNumber(12)
  void clearDedicatedToAvatar() => $_clearField(12);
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
    $core.String? startedByName,
  }) {
    final result = Poll._();
    if (startedByUserId != null) result.startedByUserId = startedByUserId;
    if (endsAtUnixMs != null) result.endsAtUnixMs = endsAtUnixMs;
    if (durationMs != null) result.durationMs = durationMs;
    if (keepUserIds != null) result.keepUserIds.addAll(keepUserIds);
    if (skipUserIds != null) result.skipUserIds.addAll(skipUserIds);
    if (outcome != null) result.outcome = outcome;
    if (startedByName != null) result.startedByName = startedByName;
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
    ..aOS(7, _omitFieldNames ? '' : 'startedByName')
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

  @$pb.TagNumber(7)
  $core.String get startedByName => $_getSZ(6);
  @$pb.TagNumber(7)
  set startedByName($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasStartedByName() => $_has(6);
  @$pb.TagNumber(7)
  void clearStartedByName() => $_clearField(7);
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
    $core.String? byName,
    $core.String? targetName,
  }) {
    final result = BanInfo._();
    if (target != null) result.target = target;
    if (untilUnixMs != null) result.untilUnixMs = untilUnixMs;
    if (byUserId != null) result.byUserId = byUserId;
    if (byName != null) result.byName = byName;
    if (targetName != null) result.targetName = targetName;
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
    ..aOS(4, _omitFieldNames ? '' : 'byName')
    ..aOS(5, _omitFieldNames ? '' : 'targetName')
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

  @$pb.TagNumber(4)
  $core.String get byName => $_getSZ(3);
  @$pb.TagNumber(4)
  set byName($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasByName() => $_has(3);
  @$pb.TagNumber(4)
  void clearByName() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get targetName => $_getSZ(4);
  @$pb.TagNumber(5)
  set targetName($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasTargetName() => $_has(4);
  @$pb.TagNumber(5)
  void clearTargetName() => $_clearField(5);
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
/// room_tokens_json: the room's own overrides without events, for editing.
class ResolvedTheme extends $pb.GeneratedMessage {
  factory ResolvedTheme({
    $core.String? skinId,
    $core.Iterable<$core.MapEntry<$core.String, TokenValue>>? tokens,
    $core.Iterable<$core.String>? fx,
    $core.String? activeEventId,
    $core.String? roomTokensJson,
    LibraryLimit? libraryLimit,
  }) {
    final result = ResolvedTheme._();
    if (skinId != null) result.skinId = skinId;
    if (tokens != null) result.tokens.addEntries(tokens);
    if (fx != null) result.fx.addAll(fx);
    if (activeEventId != null) result.activeEventId = activeEventId;
    if (roomTokensJson != null) result.roomTokensJson = roomTokensJson;
    if (libraryLimit != null) result.libraryLimit = libraryLimit;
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
    ..aOS(5, _omitFieldNames ? '' : 'roomTokensJson')
    ..aOM<LibraryLimit>(6, _omitFieldNames ? '' : 'libraryLimit',
        subBuilder: LibraryLimit.$_createMessage)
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

  @$pb.TagNumber(5)
  $core.String get roomTokensJson => $_getSZ(4);
  @$pb.TagNumber(5)
  set roomTokensJson($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRoomTokensJson() => $_has(4);
  @$pb.TagNumber(5)
  void clearRoomTokensJson() => $_clearField(5);

  /// How active events limit what may be requested; unset: no limit.
  @$pb.TagNumber(6)
  LibraryLimit get libraryLimit => $_getN(5);
  @$pb.TagNumber(6)
  set libraryLimit(LibraryLimit value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasLibraryLimit() => $_has(5);
  @$pb.TagNumber(6)
  void clearLibraryLimit() => $_clearField(6);
  @$pb.TagNumber(6)
  LibraryLimit ensureLibraryLimit() => $_ensure(5);
}

/// Tags are set when the library is limited to them: any of only_tags (when set) and none of never_tags.
class LibraryLimit extends $pb.GeneratedMessage {
  factory LibraryLimit({
    $core.String? eventName,
    $core.Iterable<$core.String>? onlyTags,
    $core.Iterable<$core.String>? neverTags,
    $core.bool? librarySearchOnly,
  }) {
    final result = LibraryLimit._();
    if (eventName != null) result.eventName = eventName;
    if (onlyTags != null) result.onlyTags.addAll(onlyTags);
    if (neverTags != null) result.neverTags.addAll(neverTags);
    if (librarySearchOnly != null) result.librarySearchOnly = librarySearchOnly;
    return result;
  }

  LibraryLimit._();

  factory LibraryLimit.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LibraryLimit()..mergeFromBuffer(data, registry);
  factory LibraryLimit.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LibraryLimit()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LibraryLimit',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: LibraryLimit.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'eventName')
    ..pPS(2, _omitFieldNames ? '' : 'onlyTags')
    ..pPS(3, _omitFieldNames ? '' : 'neverTags')
    ..aOB(4, _omitFieldNames ? '' : 'librarySearchOnly')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LibraryLimit clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LibraryLimit copyWith(void Function(LibraryLimit) updates) =>
      super.copyWith((message) => updates(message as LibraryLimit))
          as LibraryLimit;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use LibraryLimit() / LibraryLimit.new instead')
  static LibraryLimit create() => LibraryLimit._();
  static $pb.GeneratedMessage $_createMessage() => LibraryLimit._();
  @$core.override
  LibraryLimit createEmptyInstance() => LibraryLimit._();
  @$core.pragma('dart2js:noInline')
  static LibraryLimit getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<LibraryLimit>(
          LibraryLimit.$_createMessage);
  static LibraryLimit? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get eventName => $_getSZ(0);
  @$pb.TagNumber(1)
  set eventName($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEventName() => $_has(0);
  @$pb.TagNumber(1)
  void clearEventName() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get onlyTags => $_getList(1);

  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get neverTags => $_getList(2);

  /// Only the library is searched, and tracks outside it can't be requested.
  @$pb.TagNumber(4)
  $core.bool get librarySearchOnly => $_getBF(3);
  @$pb.TagNumber(4)
  set librarySearchOnly($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasLibrarySearchOnly() => $_has(3);
  @$pb.TagNumber(4)
  void clearLibrarySearchOnly() => $_clearField(4);
}

/// A day each year; February 29 is not allowed.
class MonthDay extends $pb.GeneratedMessage {
  factory MonthDay({
    $core.int? month,
    $core.int? day,
  }) {
    final result = MonthDay._();
    if (month != null) result.month = month;
    if (day != null) result.day = day;
    return result;
  }

  MonthDay._();

  factory MonthDay.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MonthDay()..mergeFromBuffer(data, registry);
  factory MonthDay.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MonthDay()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MonthDay',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: MonthDay.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'month', fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'day', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MonthDay clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MonthDay copyWith(void Function(MonthDay) updates) =>
      super.copyWith((message) => updates(message as MonthDay)) as MonthDay;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MonthDay() / MonthDay.new instead')
  static MonthDay create() => MonthDay._();
  static $pb.GeneratedMessage $_createMessage() => MonthDay._();
  @$core.override
  MonthDay createEmptyInstance() => MonthDay._();
  @$core.pragma('dart2js:noInline')
  static MonthDay getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<MonthDay>(MonthDay.$_createMessage);
  static MonthDay? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get month => $_getIZ(0);
  @$pb.TagNumber(1)
  set month($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMonth() => $_has(0);
  @$pb.TagNumber(1)
  void clearMonth() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get day => $_getIZ(1);
  @$pb.TagNumber(2)
  set day($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDay() => $_has(1);
  @$pb.TagNumber(2)
  void clearDay() => $_clearField(2);
}

/// Inclusive days in the room's time zone; wraps the new year when end comes before start.
class YearlyWindow extends $pb.GeneratedMessage {
  factory YearlyWindow({
    MonthDay? start,
    MonthDay? end,
  }) {
    final result = YearlyWindow._();
    if (start != null) result.start = start;
    if (end != null) result.end = end;
    return result;
  }

  YearlyWindow._();

  factory YearlyWindow.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      YearlyWindow()..mergeFromBuffer(data, registry);
  factory YearlyWindow.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      YearlyWindow()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'YearlyWindow',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: YearlyWindow.$_createMessage)
    ..aOM<MonthDay>(1, _omitFieldNames ? '' : 'start',
        subBuilder: MonthDay.$_createMessage)
    ..aOM<MonthDay>(2, _omitFieldNames ? '' : 'end',
        subBuilder: MonthDay.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  YearlyWindow clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  YearlyWindow copyWith(void Function(YearlyWindow) updates) =>
      super.copyWith((message) => updates(message as YearlyWindow))
          as YearlyWindow;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use YearlyWindow() / YearlyWindow.new instead')
  static YearlyWindow create() => YearlyWindow._();
  static $pb.GeneratedMessage $_createMessage() => YearlyWindow._();
  @$core.override
  YearlyWindow createEmptyInstance() => YearlyWindow._();
  @$core.pragma('dart2js:noInline')
  static YearlyWindow getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<YearlyWindow>(
          YearlyWindow.$_createMessage);
  static YearlyWindow? _defaultInstance;

  @$pb.TagNumber(1)
  MonthDay get start => $_getN(0);
  @$pb.TagNumber(1)
  set start(MonthDay value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasStart() => $_has(0);
  @$pb.TagNumber(1)
  void clearStart() => $_clearField(1);
  @$pb.TagNumber(1)
  MonthDay ensureStart() => $_ensure(0);

  @$pb.TagNumber(2)
  MonthDay get end => $_getN(1);
  @$pb.TagNumber(2)
  set end(MonthDay value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasEnd() => $_has(1);
  @$pb.TagNumber(2)
  void clearEnd() => $_clearField(2);
  @$pb.TagNumber(2)
  MonthDay ensureEnd() => $_ensure(1);
}

/// The local fields are wall-clock YYYY-MM-DDTHH:MM in the room's time zone; when set on a put they win over the
/// instants. A skipped time resolves to the clock change, a repeated one to its first occurrence. The end is exclusive.
class EventSpan extends $pb.GeneratedMessage {
  factory EventSpan({
    $fixnum.Int64? startsAtUnixMs,
    $fixnum.Int64? endsAtUnixMs,
    $core.String? startsLocal,
    $core.String? endsLocal,
  }) {
    final result = EventSpan._();
    if (startsAtUnixMs != null) result.startsAtUnixMs = startsAtUnixMs;
    if (endsAtUnixMs != null) result.endsAtUnixMs = endsAtUnixMs;
    if (startsLocal != null) result.startsLocal = startsLocal;
    if (endsLocal != null) result.endsLocal = endsLocal;
    return result;
  }

  EventSpan._();

  factory EventSpan.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EventSpan()..mergeFromBuffer(data, registry);
  factory EventSpan.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      EventSpan()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'EventSpan',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: EventSpan.$_createMessage)
    ..aInt64(1, _omitFieldNames ? '' : 'startsAtUnixMs')
    ..aInt64(2, _omitFieldNames ? '' : 'endsAtUnixMs')
    ..aOS(3, _omitFieldNames ? '' : 'startsLocal')
    ..aOS(4, _omitFieldNames ? '' : 'endsLocal')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EventSpan clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  EventSpan copyWith(void Function(EventSpan) updates) =>
      super.copyWith((message) => updates(message as EventSpan)) as EventSpan;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use EventSpan() / EventSpan.new instead')
  static EventSpan create() => EventSpan._();
  static $pb.GeneratedMessage $_createMessage() => EventSpan._();
  @$core.override
  EventSpan createEmptyInstance() => EventSpan._();
  @$core.pragma('dart2js:noInline')
  static EventSpan getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<EventSpan>(EventSpan.$_createMessage);
  static EventSpan? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get startsAtUnixMs => $_getI64(0);
  @$pb.TagNumber(1)
  set startsAtUnixMs($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStartsAtUnixMs() => $_has(0);
  @$pb.TagNumber(1)
  void clearStartsAtUnixMs() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get endsAtUnixMs => $_getI64(1);
  @$pb.TagNumber(2)
  set endsAtUnixMs($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEndsAtUnixMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearEndsAtUnixMs() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get startsLocal => $_getSZ(2);
  @$pb.TagNumber(3)
  set startsLocal($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasStartsLocal() => $_has(2);
  @$pb.TagNumber(3)
  void clearStartsLocal() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get endsLocal => $_getSZ(3);
  @$pb.TagNumber(4)
  set endsLocal($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasEndsLocal() => $_has(3);
  @$pb.TagNumber(4)
  void clearEndsLocal() => $_clearField(4);
}

enum RoomEvent_Schedule { once, yearly, notSet }

/// An event overlay. While active, patch_json overrides room tokens (higher priority wins), fx are added, and
/// tracks held back by a seasonal library tag join the filler when season_tags names it; season_share (0-100) is how
/// often a filler draw prefers tracks carrying any of season_tags. only_tags, when set, replaces the room's own Only
/// filler tags and never_tags adds to its Never tags; limit_library applies both lists to the library and requests too.
/// The highest-priority active event with either list supplies both and limit_library; library_search_only holds while
/// any active event sets it.
class RoomEvent extends $pb.GeneratedMessage {
  factory RoomEvent({
    $core.String? id,
    $core.String? name,
    $core.int? priority,
    $core.bool? enabled,
    $core.String? patchJson,
    $core.Iterable<$core.String>? fx,
    $core.Iterable<$core.String>? seasonTags,
    $core.int? seasonShare,
    EventSpan? once,
    YearlyWindow? yearly,
    $core.Iterable<$core.String>? onlyTags,
    $core.Iterable<$core.String>? neverTags,
    $core.bool? limitLibrary,
    $core.bool? librarySearchOnly,
  }) {
    final result = RoomEvent._();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (priority != null) result.priority = priority;
    if (enabled != null) result.enabled = enabled;
    if (patchJson != null) result.patchJson = patchJson;
    if (fx != null) result.fx.addAll(fx);
    if (seasonTags != null) result.seasonTags.addAll(seasonTags);
    if (seasonShare != null) result.seasonShare = seasonShare;
    if (once != null) result.once = once;
    if (yearly != null) result.yearly = yearly;
    if (onlyTags != null) result.onlyTags.addAll(onlyTags);
    if (neverTags != null) result.neverTags.addAll(neverTags);
    if (limitLibrary != null) result.limitLibrary = limitLibrary;
    if (librarySearchOnly != null) result.librarySearchOnly = librarySearchOnly;
    return result;
  }

  RoomEvent._();

  factory RoomEvent.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomEvent()..mergeFromBuffer(data, registry);
  factory RoomEvent.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomEvent()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, RoomEvent_Schedule>
      _RoomEvent_ScheduleByTag = {
    9: RoomEvent_Schedule.once,
    10: RoomEvent_Schedule.yearly,
    0: RoomEvent_Schedule.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomEvent',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: RoomEvent.$_createMessage)
    ..oo(0, [9, 10])
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aI(3, _omitFieldNames ? '' : 'priority')
    ..aOB(4, _omitFieldNames ? '' : 'enabled')
    ..aOS(5, _omitFieldNames ? '' : 'patchJson')
    ..pPS(6, _omitFieldNames ? '' : 'fx')
    ..pPS(7, _omitFieldNames ? '' : 'seasonTags')
    ..aI(8, _omitFieldNames ? '' : 'seasonShare',
        fieldType: $pb.PbFieldType.OU3)
    ..aOM<EventSpan>(9, _omitFieldNames ? '' : 'once',
        subBuilder: EventSpan.$_createMessage)
    ..aOM<YearlyWindow>(10, _omitFieldNames ? '' : 'yearly',
        subBuilder: YearlyWindow.$_createMessage)
    ..pPS(11, _omitFieldNames ? '' : 'onlyTags')
    ..pPS(12, _omitFieldNames ? '' : 'neverTags')
    ..aOB(13, _omitFieldNames ? '' : 'limitLibrary')
    ..aOB(14, _omitFieldNames ? '' : 'librarySearchOnly')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomEvent clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomEvent copyWith(void Function(RoomEvent) updates) =>
      super.copyWith((message) => updates(message as RoomEvent)) as RoomEvent;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RoomEvent() / RoomEvent.new instead')
  static RoomEvent create() => RoomEvent._();
  static $pb.GeneratedMessage $_createMessage() => RoomEvent._();
  @$core.override
  RoomEvent createEmptyInstance() => RoomEvent._();
  @$core.pragma('dart2js:noInline')
  static RoomEvent getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomEvent>(RoomEvent.$_createMessage);
  static RoomEvent? _defaultInstance;

  @$pb.TagNumber(9)
  @$pb.TagNumber(10)
  RoomEvent_Schedule whichSchedule() =>
      _RoomEvent_ScheduleByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(9)
  @$pb.TagNumber(10)
  void clearSchedule() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get priority => $_getIZ(2);
  @$pb.TagNumber(3)
  set priority($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPriority() => $_has(2);
  @$pb.TagNumber(3)
  void clearPriority() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get enabled => $_getBF(3);
  @$pb.TagNumber(4)
  set enabled($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasEnabled() => $_has(3);
  @$pb.TagNumber(4)
  void clearEnabled() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get patchJson => $_getSZ(4);
  @$pb.TagNumber(5)
  set patchJson($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPatchJson() => $_has(4);
  @$pb.TagNumber(5)
  void clearPatchJson() => $_clearField(5);

  @$pb.TagNumber(6)
  $pb.PbList<$core.String> get fx => $_getList(5);

  @$pb.TagNumber(7)
  $pb.PbList<$core.String> get seasonTags => $_getList(6);

  @$pb.TagNumber(8)
  $core.int get seasonShare => $_getIZ(7);
  @$pb.TagNumber(8)
  set seasonShare($core.int value) => $_setUnsignedInt32(7, value);
  @$pb.TagNumber(8)
  $core.bool hasSeasonShare() => $_has(7);
  @$pb.TagNumber(8)
  void clearSeasonShare() => $_clearField(8);

  @$pb.TagNumber(9)
  EventSpan get once => $_getN(8);
  @$pb.TagNumber(9)
  set once(EventSpan value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasOnce() => $_has(8);
  @$pb.TagNumber(9)
  void clearOnce() => $_clearField(9);
  @$pb.TagNumber(9)
  EventSpan ensureOnce() => $_ensure(8);

  @$pb.TagNumber(10)
  YearlyWindow get yearly => $_getN(9);
  @$pb.TagNumber(10)
  set yearly(YearlyWindow value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasYearly() => $_has(9);
  @$pb.TagNumber(10)
  void clearYearly() => $_clearField(10);
  @$pb.TagNumber(10)
  YearlyWindow ensureYearly() => $_ensure(9);

  @$pb.TagNumber(11)
  $pb.PbList<$core.String> get onlyTags => $_getList(10);

  @$pb.TagNumber(12)
  $pb.PbList<$core.String> get neverTags => $_getList(11);

  @$pb.TagNumber(13)
  $core.bool get limitLibrary => $_getBF(12);
  @$pb.TagNumber(13)
  set limitLibrary($core.bool value) => $_setBool(12, value);
  @$pb.TagNumber(13)
  $core.bool hasLimitLibrary() => $_has(12);
  @$pb.TagNumber(13)
  void clearLimitLibrary() => $_clearField(13);

  @$pb.TagNumber(14)
  $core.bool get librarySearchOnly => $_getBF(13);
  @$pb.TagNumber(14)
  set librarySearchOnly($core.bool value) => $_setBool(13, value);
  @$pb.TagNumber(14)
  $core.bool hasLibrarySearchOnly() => $_has(13);
  @$pb.TagNumber(14)
  void clearLibrarySearchOnly() => $_clearField(14);
}

/// Deprecated: seasonal tracks are library tags marked seasonal; SetTrackSeasons is rejected.
class TrackSeason extends $pb.GeneratedMessage {
  factory TrackSeason({
    $core.String? tag,
    YearlyWindow? window,
  }) {
    final result = TrackSeason._();
    if (tag != null) result.tag = tag;
    if (window != null) result.window = window;
    return result;
  }

  TrackSeason._();

  factory TrackSeason.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TrackSeason()..mergeFromBuffer(data, registry);
  factory TrackSeason.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TrackSeason()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TrackSeason',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: TrackSeason.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'tag')
    ..aOM<YearlyWindow>(2, _omitFieldNames ? '' : 'window',
        subBuilder: YearlyWindow.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TrackSeason clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TrackSeason copyWith(void Function(TrackSeason) updates) =>
      super.copyWith((message) => updates(message as TrackSeason))
          as TrackSeason;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TrackSeason() / TrackSeason.new instead')
  static TrackSeason create() => TrackSeason._();
  static $pb.GeneratedMessage $_createMessage() => TrackSeason._();
  @$core.override
  TrackSeason createEmptyInstance() => TrackSeason._();
  @$core.pragma('dart2js:noInline')
  static TrackSeason getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TrackSeason>(
          TrackSeason.$_createMessage);
  static TrackSeason? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get tag => $_getSZ(0);
  @$pb.TagNumber(1)
  set tag($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTag() => $_has(0);
  @$pb.TagNumber(1)
  void clearTag() => $_clearField(1);

  @$pb.TagNumber(2)
  YearlyWindow get window => $_getN(1);
  @$pb.TagNumber(2)
  set window(YearlyWindow value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasWindow() => $_has(1);
  @$pb.TagNumber(2)
  void clearWindow() => $_clearField(2);
  @$pb.TagNumber(2)
  YearlyWindow ensureWindow() => $_ensure(1);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
