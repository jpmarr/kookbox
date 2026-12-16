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

import 'package:protobuf/protobuf.dart' as $pb;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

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
  }) {
    final result = Track._();
    if (ref != null) result.ref = ref;
    if (title != null) result.title = title;
    if (artist != null) result.artist = artist;
    if (album != null) result.album = album;
    if (durationMs != null) result.durationMs = durationMs;
    if (artUrl != null) result.artUrl = artUrl;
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
}

class QueueEntry extends $pb.GeneratedMessage {
  factory QueueEntry({
    $core.String? id,
    Track? track,
    $core.String? requestedByUserId,
    $core.String? dedication,
    $core.bool? locked,
    $core.bool? nonAutoplay,
  }) {
    final result = QueueEntry._();
    if (id != null) result.id = id;
    if (track != null) result.track = track;
    if (requestedByUserId != null) result.requestedByUserId = requestedByUserId;
    if (dedication != null) result.dedication = dedication;
    if (locked != null) result.locked = locked;
    if (nonAutoplay != null) result.nonAutoplay = nonAutoplay;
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
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
