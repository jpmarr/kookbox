// This is a generated file - do not edit.
//
// Generated from kookbox/v1/command.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

import 'command.pbenum.dart';
import 'model.pb.dart' as $0;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'command.pbenum.dart';

enum Command_Kind { joinRoom, request, search, skip, vote, notSet }

class Command extends $pb.GeneratedMessage {
  factory Command({
    $core.String? id,
    JoinRoom? joinRoom,
    Request? request,
    Search? search,
    Skip? skip,
    Vote? vote,
  }) {
    final result = Command._();
    if (id != null) result.id = id;
    if (joinRoom != null) result.joinRoom = joinRoom;
    if (request != null) result.request = request;
    if (search != null) result.search = search;
    if (skip != null) result.skip = skip;
    if (vote != null) result.vote = vote;
    return result;
  }

  Command._();

  factory Command.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Command()..mergeFromBuffer(data, registry);
  factory Command.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Command()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Command_Kind> _Command_KindByTag = {
    10: Command_Kind.joinRoom,
    11: Command_Kind.request,
    12: Command_Kind.search,
    13: Command_Kind.skip,
    14: Command_Kind.vote,
    0: Command_Kind.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Command',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Command.$_createMessage)
    ..oo(0, [10, 11, 12, 13, 14])
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOM<JoinRoom>(10, _omitFieldNames ? '' : 'joinRoom',
        subBuilder: JoinRoom.$_createMessage)
    ..aOM<Request>(11, _omitFieldNames ? '' : 'request',
        subBuilder: Request.$_createMessage)
    ..aOM<Search>(12, _omitFieldNames ? '' : 'search',
        subBuilder: Search.$_createMessage)
    ..aOM<Skip>(13, _omitFieldNames ? '' : 'skip',
        subBuilder: Skip.$_createMessage)
    ..aOM<Vote>(14, _omitFieldNames ? '' : 'vote',
        subBuilder: Vote.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Command clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Command copyWith(void Function(Command) updates) =>
      super.copyWith((message) => updates(message as Command)) as Command;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Command() / Command.new instead')
  static Command create() => Command._();
  static $pb.GeneratedMessage $_createMessage() => Command._();
  @$core.override
  Command createEmptyInstance() => Command._();
  @$core.pragma('dart2js:noInline')
  static Command getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Command>(Command.$_createMessage);
  static Command? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  Command_Kind whichKind() => _Command_KindByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  void clearKind() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(10)
  JoinRoom get joinRoom => $_getN(1);
  @$pb.TagNumber(10)
  set joinRoom(JoinRoom value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasJoinRoom() => $_has(1);
  @$pb.TagNumber(10)
  void clearJoinRoom() => $_clearField(10);
  @$pb.TagNumber(10)
  JoinRoom ensureJoinRoom() => $_ensure(1);

  @$pb.TagNumber(11)
  Request get request => $_getN(2);
  @$pb.TagNumber(11)
  set request(Request value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasRequest() => $_has(2);
  @$pb.TagNumber(11)
  void clearRequest() => $_clearField(11);
  @$pb.TagNumber(11)
  Request ensureRequest() => $_ensure(2);

  @$pb.TagNumber(12)
  Search get search => $_getN(3);
  @$pb.TagNumber(12)
  set search(Search value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasSearch() => $_has(3);
  @$pb.TagNumber(12)
  void clearSearch() => $_clearField(12);
  @$pb.TagNumber(12)
  Search ensureSearch() => $_ensure(3);

  @$pb.TagNumber(13)
  Skip get skip => $_getN(4);
  @$pb.TagNumber(13)
  set skip(Skip value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasSkip() => $_has(4);
  @$pb.TagNumber(13)
  void clearSkip() => $_clearField(13);
  @$pb.TagNumber(13)
  Skip ensureSkip() => $_ensure(4);

  @$pb.TagNumber(14)
  Vote get vote => $_getN(5);
  @$pb.TagNumber(14)
  set vote(Vote value) => $_setField(14, value);
  @$pb.TagNumber(14)
  $core.bool hasVote() => $_has(5);
  @$pb.TagNumber(14)
  void clearVote() => $_clearField(14);
  @$pb.TagNumber(14)
  Vote ensureVote() => $_ensure(5);
}

/// An empty epoch or a zero last_seq asks for a Snapshot.
class JoinRoom extends $pb.GeneratedMessage {
  factory JoinRoom({
    $core.String? roomId,
    $core.String? epoch,
    $fixnum.Int64? lastSeq,
  }) {
    final result = JoinRoom._();
    if (roomId != null) result.roomId = roomId;
    if (epoch != null) result.epoch = epoch;
    if (lastSeq != null) result.lastSeq = lastSeq;
    return result;
  }

  JoinRoom._();

  factory JoinRoom.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      JoinRoom()..mergeFromBuffer(data, registry);
  factory JoinRoom.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      JoinRoom()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'JoinRoom',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: JoinRoom.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'roomId')
    ..aOS(2, _omitFieldNames ? '' : 'epoch')
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'lastSeq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  JoinRoom clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  JoinRoom copyWith(void Function(JoinRoom) updates) =>
      super.copyWith((message) => updates(message as JoinRoom)) as JoinRoom;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use JoinRoom() / JoinRoom.new instead')
  static JoinRoom create() => JoinRoom._();
  static $pb.GeneratedMessage $_createMessage() => JoinRoom._();
  @$core.override
  JoinRoom createEmptyInstance() => JoinRoom._();
  @$core.pragma('dart2js:noInline')
  static JoinRoom getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<JoinRoom>(JoinRoom.$_createMessage);
  static JoinRoom? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get roomId => $_getSZ(0);
  @$pb.TagNumber(1)
  set roomId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRoomId() => $_has(0);
  @$pb.TagNumber(1)
  void clearRoomId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get epoch => $_getSZ(1);
  @$pb.TagNumber(2)
  set epoch($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasEpoch() => $_has(1);
  @$pb.TagNumber(2)
  void clearEpoch() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get lastSeq => $_getI64(2);
  @$pb.TagNumber(3)
  set lastSeq($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasLastSeq() => $_has(2);
  @$pb.TagNumber(3)
  void clearLastSeq() => $_clearField(3);
}

enum Request_Target { track, album, notSet }

class Request extends $pb.GeneratedMessage {
  factory Request({
    $core.String? dedication,
    $core.bool? locked,
    $core.bool? nonAutoplay,
    $0.TrackRef? track,
    $0.AlbumRef? album,
  }) {
    final result = Request._();
    if (dedication != null) result.dedication = dedication;
    if (locked != null) result.locked = locked;
    if (nonAutoplay != null) result.nonAutoplay = nonAutoplay;
    if (track != null) result.track = track;
    if (album != null) result.album = album;
    return result;
  }

  Request._();

  factory Request.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Request()..mergeFromBuffer(data, registry);
  factory Request.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Request()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Request_Target> _Request_TargetByTag = {
    10: Request_Target.track,
    11: Request_Target.album,
    0: Request_Target.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Request',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Request.$_createMessage)
    ..oo(0, [10, 11])
    ..aOS(1, _omitFieldNames ? '' : 'dedication')
    ..aOB(2, _omitFieldNames ? '' : 'locked')
    ..aOB(3, _omitFieldNames ? '' : 'nonAutoplay')
    ..aOM<$0.TrackRef>(10, _omitFieldNames ? '' : 'track',
        subBuilder: $0.TrackRef.$_createMessage)
    ..aOM<$0.AlbumRef>(11, _omitFieldNames ? '' : 'album',
        subBuilder: $0.AlbumRef.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Request clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Request copyWith(void Function(Request) updates) =>
      super.copyWith((message) => updates(message as Request)) as Request;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Request() / Request.new instead')
  static Request create() => Request._();
  static $pb.GeneratedMessage $_createMessage() => Request._();
  @$core.override
  Request createEmptyInstance() => Request._();
  @$core.pragma('dart2js:noInline')
  static Request getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Request>(Request.$_createMessage);
  static Request? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  Request_Target whichTarget() => _Request_TargetByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  void clearTarget() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.String get dedication => $_getSZ(0);
  @$pb.TagNumber(1)
  set dedication($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDedication() => $_has(0);
  @$pb.TagNumber(1)
  void clearDedication() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get locked => $_getBF(1);
  @$pb.TagNumber(2)
  set locked($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLocked() => $_has(1);
  @$pb.TagNumber(2)
  void clearLocked() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get nonAutoplay => $_getBF(2);
  @$pb.TagNumber(3)
  set nonAutoplay($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNonAutoplay() => $_has(2);
  @$pb.TagNumber(3)
  void clearNonAutoplay() => $_clearField(3);

  @$pb.TagNumber(10)
  $0.TrackRef get track => $_getN(3);
  @$pb.TagNumber(10)
  set track($0.TrackRef value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasTrack() => $_has(3);
  @$pb.TagNumber(10)
  void clearTrack() => $_clearField(10);
  @$pb.TagNumber(10)
  $0.TrackRef ensureTrack() => $_ensure(3);

  @$pb.TagNumber(11)
  $0.AlbumRef get album => $_getN(4);
  @$pb.TagNumber(11)
  set album($0.AlbumRef value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasAlbum() => $_has(4);
  @$pb.TagNumber(11)
  void clearAlbum() => $_clearField(11);
  @$pb.TagNumber(11)
  $0.AlbumRef ensureAlbum() => $_ensure(4);
}

class Search extends $pb.GeneratedMessage {
  factory Search({
    $core.String? query,
    $core.int? page,
    $core.int? pageSize,
  }) {
    final result = Search._();
    if (query != null) result.query = query;
    if (page != null) result.page = page;
    if (pageSize != null) result.pageSize = pageSize;
    return result;
  }

  Search._();

  factory Search.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Search()..mergeFromBuffer(data, registry);
  factory Search.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Search()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Search',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Search.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'query')
    ..aI(2, _omitFieldNames ? '' : 'page', fieldType: $pb.PbFieldType.OU3)
    ..aI(3, _omitFieldNames ? '' : 'pageSize', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Search clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Search copyWith(void Function(Search) updates) =>
      super.copyWith((message) => updates(message as Search)) as Search;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Search() / Search.new instead')
  static Search create() => Search._();
  static $pb.GeneratedMessage $_createMessage() => Search._();
  @$core.override
  Search createEmptyInstance() => Search._();
  @$core.pragma('dart2js:noInline')
  static Search getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Search>(Search.$_createMessage);
  static Search? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get query => $_getSZ(0);
  @$pb.TagNumber(1)
  set query($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasQuery() => $_has(0);
  @$pb.TagNumber(1)
  void clearQuery() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get page => $_getIZ(1);
  @$pb.TagNumber(2)
  set page($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPage() => $_has(1);
  @$pb.TagNumber(2)
  void clearPage() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get pageSize => $_getIZ(2);
  @$pb.TagNumber(3)
  set pageSize($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageSize() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageSize() => $_clearField(3);
}

class Skip extends $pb.GeneratedMessage {
  factory Skip({
    $core.String? entryId,
  }) {
    final result = Skip._();
    if (entryId != null) result.entryId = entryId;
    return result;
  }

  Skip._();

  factory Skip.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Skip()..mergeFromBuffer(data, registry);
  factory Skip.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Skip()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Skip',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Skip.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Skip clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Skip copyWith(void Function(Skip) updates) =>
      super.copyWith((message) => updates(message as Skip)) as Skip;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Skip() / Skip.new instead')
  static Skip create() => Skip._();
  static $pb.GeneratedMessage $_createMessage() => Skip._();
  @$core.override
  Skip createEmptyInstance() => Skip._();
  @$core.pragma('dart2js:noInline')
  static Skip getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Skip>(Skip.$_createMessage);
  static Skip? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);
}

/// The first vote on an entry opens its poll and must be a skip.
class Vote extends $pb.GeneratedMessage {
  factory Vote({
    $core.String? entryId,
    $0.VoteChoice? choice,
  }) {
    final result = Vote._();
    if (entryId != null) result.entryId = entryId;
    if (choice != null) result.choice = choice;
    return result;
  }

  Vote._();

  factory Vote.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Vote()..mergeFromBuffer(data, registry);
  factory Vote.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Vote()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Vote',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Vote.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..aE<$0.VoteChoice>(2, _omitFieldNames ? '' : 'choice',
        enumValues: $0.VoteChoice.values)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Vote clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Vote copyWith(void Function(Vote) updates) =>
      super.copyWith((message) => updates(message as Vote)) as Vote;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Vote() / Vote.new instead')
  static Vote create() => Vote._();
  static $pb.GeneratedMessage $_createMessage() => Vote._();
  @$core.override
  Vote createEmptyInstance() => Vote._();
  @$core.pragma('dart2js:noInline')
  static Vote getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Vote>(Vote.$_createMessage);
  static Vote? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);

  @$pb.TagNumber(2)
  $0.VoteChoice get choice => $_getN(1);
  @$pb.TagNumber(2)
  set choice($0.VoteChoice value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasChoice() => $_has(1);
  @$pb.TagNumber(2)
  void clearChoice() => $_clearField(2);
}

enum Result_Outcome { error, joinRoom, request, search, skip, vote, notSet }

class Result extends $pb.GeneratedMessage {
  factory Result({
    $core.String? commandId,
    Error? error,
    JoinRoomResult? joinRoom,
    RequestResult? request,
    SearchResult? search,
    SkipResult? skip,
    VoteResult? vote,
  }) {
    final result = Result._();
    if (commandId != null) result.commandId = commandId;
    if (error != null) result.error = error;
    if (joinRoom != null) result.joinRoom = joinRoom;
    if (request != null) result.request = request;
    if (search != null) result.search = search;
    if (skip != null) result.skip = skip;
    if (vote != null) result.vote = vote;
    return result;
  }

  Result._();

  factory Result.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Result()..mergeFromBuffer(data, registry);
  factory Result.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Result()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Result_Outcome> _Result_OutcomeByTag = {
    10: Result_Outcome.error,
    11: Result_Outcome.joinRoom,
    12: Result_Outcome.request,
    13: Result_Outcome.search,
    14: Result_Outcome.skip,
    15: Result_Outcome.vote,
    0: Result_Outcome.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Result',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Result.$_createMessage)
    ..oo(0, [10, 11, 12, 13, 14, 15])
    ..aOS(1, _omitFieldNames ? '' : 'commandId')
    ..aOM<Error>(10, _omitFieldNames ? '' : 'error',
        subBuilder: Error.$_createMessage)
    ..aOM<JoinRoomResult>(11, _omitFieldNames ? '' : 'joinRoom',
        subBuilder: JoinRoomResult.$_createMessage)
    ..aOM<RequestResult>(12, _omitFieldNames ? '' : 'request',
        subBuilder: RequestResult.$_createMessage)
    ..aOM<SearchResult>(13, _omitFieldNames ? '' : 'search',
        subBuilder: SearchResult.$_createMessage)
    ..aOM<SkipResult>(14, _omitFieldNames ? '' : 'skip',
        subBuilder: SkipResult.$_createMessage)
    ..aOM<VoteResult>(15, _omitFieldNames ? '' : 'vote',
        subBuilder: VoteResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Result clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Result copyWith(void Function(Result) updates) =>
      super.copyWith((message) => updates(message as Result)) as Result;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Result() / Result.new instead')
  static Result create() => Result._();
  static $pb.GeneratedMessage $_createMessage() => Result._();
  @$core.override
  Result createEmptyInstance() => Result._();
  @$core.pragma('dart2js:noInline')
  static Result getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Result>(Result.$_createMessage);
  static Result? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  Result_Outcome whichOutcome() => _Result_OutcomeByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  @$pb.TagNumber(13)
  @$pb.TagNumber(14)
  @$pb.TagNumber(15)
  void clearOutcome() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.String get commandId => $_getSZ(0);
  @$pb.TagNumber(1)
  set commandId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasCommandId() => $_has(0);
  @$pb.TagNumber(1)
  void clearCommandId() => $_clearField(1);

  @$pb.TagNumber(10)
  Error get error => $_getN(1);
  @$pb.TagNumber(10)
  set error(Error value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(10)
  void clearError() => $_clearField(10);
  @$pb.TagNumber(10)
  Error ensureError() => $_ensure(1);

  @$pb.TagNumber(11)
  JoinRoomResult get joinRoom => $_getN(2);
  @$pb.TagNumber(11)
  set joinRoom(JoinRoomResult value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasJoinRoom() => $_has(2);
  @$pb.TagNumber(11)
  void clearJoinRoom() => $_clearField(11);
  @$pb.TagNumber(11)
  JoinRoomResult ensureJoinRoom() => $_ensure(2);

  @$pb.TagNumber(12)
  RequestResult get request => $_getN(3);
  @$pb.TagNumber(12)
  set request(RequestResult value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasRequest() => $_has(3);
  @$pb.TagNumber(12)
  void clearRequest() => $_clearField(12);
  @$pb.TagNumber(12)
  RequestResult ensureRequest() => $_ensure(3);

  @$pb.TagNumber(13)
  SearchResult get search => $_getN(4);
  @$pb.TagNumber(13)
  set search(SearchResult value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasSearch() => $_has(4);
  @$pb.TagNumber(13)
  void clearSearch() => $_clearField(13);
  @$pb.TagNumber(13)
  SearchResult ensureSearch() => $_ensure(4);

  @$pb.TagNumber(14)
  SkipResult get skip => $_getN(5);
  @$pb.TagNumber(14)
  set skip(SkipResult value) => $_setField(14, value);
  @$pb.TagNumber(14)
  $core.bool hasSkip() => $_has(5);
  @$pb.TagNumber(14)
  void clearSkip() => $_clearField(14);
  @$pb.TagNumber(14)
  SkipResult ensureSkip() => $_ensure(5);

  @$pb.TagNumber(15)
  VoteResult get vote => $_getN(6);
  @$pb.TagNumber(15)
  set vote(VoteResult value) => $_setField(15, value);
  @$pb.TagNumber(15)
  $core.bool hasVote() => $_has(6);
  @$pb.TagNumber(15)
  void clearVote() => $_clearField(15);
  @$pb.TagNumber(15)
  VoteResult ensureVote() => $_ensure(6);
}

/// resumed: missed events follow; otherwise a Snapshot follows.
class JoinRoomResult extends $pb.GeneratedMessage {
  factory JoinRoomResult({
    $core.String? epoch,
    $fixnum.Int64? seq,
    $core.bool? resumed,
  }) {
    final result = JoinRoomResult._();
    if (epoch != null) result.epoch = epoch;
    if (seq != null) result.seq = seq;
    if (resumed != null) result.resumed = resumed;
    return result;
  }

  JoinRoomResult._();

  factory JoinRoomResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      JoinRoomResult()..mergeFromBuffer(data, registry);
  factory JoinRoomResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      JoinRoomResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'JoinRoomResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: JoinRoomResult.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'epoch')
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'seq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOB(3, _omitFieldNames ? '' : 'resumed')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  JoinRoomResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  JoinRoomResult copyWith(void Function(JoinRoomResult) updates) =>
      super.copyWith((message) => updates(message as JoinRoomResult))
          as JoinRoomResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use JoinRoomResult() / JoinRoomResult.new instead')
  static JoinRoomResult create() => JoinRoomResult._();
  static $pb.GeneratedMessage $_createMessage() => JoinRoomResult._();
  @$core.override
  JoinRoomResult createEmptyInstance() => JoinRoomResult._();
  @$core.pragma('dart2js:noInline')
  static JoinRoomResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<JoinRoomResult>(
          JoinRoomResult.$_createMessage);
  static JoinRoomResult? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get epoch => $_getSZ(0);
  @$pb.TagNumber(1)
  set epoch($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEpoch() => $_has(0);
  @$pb.TagNumber(1)
  void clearEpoch() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get seq => $_getI64(1);
  @$pb.TagNumber(2)
  set seq($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSeq() => $_has(1);
  @$pb.TagNumber(2)
  void clearSeq() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get resumed => $_getBF(2);
  @$pb.TagNumber(3)
  set resumed($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasResumed() => $_has(2);
  @$pb.TagNumber(3)
  void clearResumed() => $_clearField(3);
}

class RequestResult extends $pb.GeneratedMessage {
  factory RequestResult({
    $core.Iterable<$core.String>? entryIds,
  }) {
    final result = RequestResult._();
    if (entryIds != null) result.entryIds.addAll(entryIds);
    return result;
  }

  RequestResult._();

  factory RequestResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RequestResult()..mergeFromBuffer(data, registry);
  factory RequestResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RequestResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RequestResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: RequestResult.$_createMessage)
    ..pPS(1, _omitFieldNames ? '' : 'entryIds')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RequestResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RequestResult copyWith(void Function(RequestResult) updates) =>
      super.copyWith((message) => updates(message as RequestResult))
          as RequestResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RequestResult() / RequestResult.new instead')
  static RequestResult create() => RequestResult._();
  static $pb.GeneratedMessage $_createMessage() => RequestResult._();
  @$core.override
  RequestResult createEmptyInstance() => RequestResult._();
  @$core.pragma('dart2js:noInline')
  static RequestResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RequestResult>(
          RequestResult.$_createMessage);
  static RequestResult? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get entryIds => $_getList(0);
}

class SkipResult extends $pb.GeneratedMessage {
  factory SkipResult() => SkipResult._();

  SkipResult._();

  factory SkipResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SkipResult()..mergeFromBuffer(data, registry);
  factory SkipResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SkipResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SkipResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SkipResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SkipResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SkipResult copyWith(void Function(SkipResult) updates) =>
      super.copyWith((message) => updates(message as SkipResult)) as SkipResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SkipResult() / SkipResult.new instead')
  static SkipResult create() => SkipResult._();
  static $pb.GeneratedMessage $_createMessage() => SkipResult._();
  @$core.override
  SkipResult createEmptyInstance() => SkipResult._();
  @$core.pragma('dart2js:noInline')
  static SkipResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SkipResult>(SkipResult.$_createMessage);
  static SkipResult? _defaultInstance;
}

class VoteResult extends $pb.GeneratedMessage {
  factory VoteResult({
    $core.bool? started,
  }) {
    final result = VoteResult._();
    if (started != null) result.started = started;
    return result;
  }

  VoteResult._();

  factory VoteResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VoteResult()..mergeFromBuffer(data, registry);
  factory VoteResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      VoteResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'VoteResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: VoteResult.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'started')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoteResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  VoteResult copyWith(void Function(VoteResult) updates) =>
      super.copyWith((message) => updates(message as VoteResult)) as VoteResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use VoteResult() / VoteResult.new instead')
  static VoteResult create() => VoteResult._();
  static $pb.GeneratedMessage $_createMessage() => VoteResult._();
  @$core.override
  VoteResult createEmptyInstance() => VoteResult._();
  @$core.pragma('dart2js:noInline')
  static VoteResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<VoteResult>(VoteResult.$_createMessage);
  static VoteResult? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get started => $_getBF(0);
  @$pb.TagNumber(1)
  set started($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStarted() => $_has(0);
  @$pb.TagNumber(1)
  void clearStarted() => $_clearField(1);
}

class SearchResult extends $pb.GeneratedMessage {
  factory SearchResult({
    $core.Iterable<$0.Track>? tracks,
    $core.int? total,
    $core.int? page,
  }) {
    final result = SearchResult._();
    if (tracks != null) result.tracks.addAll(tracks);
    if (total != null) result.total = total;
    if (page != null) result.page = page;
    return result;
  }

  SearchResult._();

  factory SearchResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchResult()..mergeFromBuffer(data, registry);
  factory SearchResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SearchResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SearchResult.$_createMessage)
    ..pPM<$0.Track>(1, _omitFieldNames ? '' : 'tracks',
        subBuilder: $0.Track.$_createMessage)
    ..aI(2, _omitFieldNames ? '' : 'total', fieldType: $pb.PbFieldType.OU3)
    ..aI(3, _omitFieldNames ? '' : 'page', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchResult copyWith(void Function(SearchResult) updates) =>
      super.copyWith((message) => updates(message as SearchResult))
          as SearchResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SearchResult() / SearchResult.new instead')
  static SearchResult create() => SearchResult._();
  static $pb.GeneratedMessage $_createMessage() => SearchResult._();
  @$core.override
  SearchResult createEmptyInstance() => SearchResult._();
  @$core.pragma('dart2js:noInline')
  static SearchResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SearchResult>(
          SearchResult.$_createMessage);
  static SearchResult? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$0.Track> get tracks => $_getList(0);

  @$pb.TagNumber(2)
  $core.int get total => $_getIZ(1);
  @$pb.TagNumber(2)
  set total($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTotal() => $_has(1);
  @$pb.TagNumber(2)
  void clearTotal() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get page => $_getIZ(2);
  @$pb.TagNumber(3)
  set page($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPage() => $_has(2);
  @$pb.TagNumber(3)
  void clearPage() => $_clearField(3);
}

class Error extends $pb.GeneratedMessage {
  factory Error({
    ErrorCode? code,
    $fixnum.Int64? retryAtUnixMs,
    $core.String? detail,
    $core.String? source,
  }) {
    final result = Error._();
    if (code != null) result.code = code;
    if (retryAtUnixMs != null) result.retryAtUnixMs = retryAtUnixMs;
    if (detail != null) result.detail = detail;
    if (source != null) result.source = source;
    return result;
  }

  Error._();

  factory Error.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Error()..mergeFromBuffer(data, registry);
  factory Error.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Error()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Error',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Error.$_createMessage)
    ..aE<ErrorCode>(1, _omitFieldNames ? '' : 'code',
        enumValues: ErrorCode.values)
    ..aInt64(2, _omitFieldNames ? '' : 'retryAtUnixMs')
    ..aOS(3, _omitFieldNames ? '' : 'detail')
    ..aOS(4, _omitFieldNames ? '' : 'source')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Error clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Error copyWith(void Function(Error) updates) =>
      super.copyWith((message) => updates(message as Error)) as Error;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Error() / Error.new instead')
  static Error create() => Error._();
  static $pb.GeneratedMessage $_createMessage() => Error._();
  @$core.override
  Error createEmptyInstance() => Error._();
  @$core.pragma('dart2js:noInline')
  static Error getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Error>(Error.$_createMessage);
  static Error? _defaultInstance;

  @$pb.TagNumber(1)
  ErrorCode get code => $_getN(0);
  @$pb.TagNumber(1)
  set code(ErrorCode value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasCode() => $_has(0);
  @$pb.TagNumber(1)
  void clearCode() => $_clearField(1);

  /// QUOTA: when to retry. BANNED: ban expiry; unset means permanent.
  @$pb.TagNumber(2)
  $fixnum.Int64 get retryAtUnixMs => $_getI64(1);
  @$pb.TagNumber(2)
  set retryAtUnixMs($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRetryAtUnixMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearRetryAtUnixMs() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get detail => $_getSZ(2);
  @$pb.TagNumber(3)
  set detail($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDetail() => $_has(2);
  @$pb.TagNumber(3)
  void clearDetail() => $_clearField(3);

  /// UNAVAILABLE: the music source id.
  @$pb.TagNumber(4)
  $core.String get source => $_getSZ(3);
  @$pb.TagNumber(4)
  set source($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSource() => $_has(3);
  @$pb.TagNumber(4)
  void clearSource() => $_clearField(4);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
