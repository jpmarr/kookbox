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
import 'event.pb.dart' as $1;
import 'model.pb.dart' as $0;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'command.pbenum.dart';

enum Command_Kind {
  joinRoom,
  request,
  search,
  skip,
  vote,
  setTransport,
  setVolume,
  ban,
  unban,
  setPolicy,
  setRoomTimeZone,
  updateRoomTheme,
  browse,
  putRoomEvent,
  deleteRoomEvent,
  listRoomEvents,
  setTrackSeasons,
  rate,
  listCharts,
  getChart,
  clearDedication,
  getStats,
  listTags,
  createTag,
  applyTags,
  tagSummary,
  renameTag,
  deleteTag,
  setTagSeasonal,
  getRoomTagFilter,
  setRoomTagFilter,
  getPolicies,
  ping,
  listSavedThemes,
  saveTheme,
  renameSavedTheme,
  deleteSavedTheme,
  notSet
}

class Command extends $pb.GeneratedMessage {
  factory Command({
    $core.String? id,
    JoinRoom? joinRoom,
    Request? request,
    Search? search,
    Skip? skip,
    Vote? vote,
    SetTransport? setTransport,
    SetVolume? setVolume,
    Ban? ban,
    Unban? unban,
    SetPolicy? setPolicy,
    SetRoomTimeZone? setRoomTimeZone,
    UpdateRoomTheme? updateRoomTheme,
    Browse? browse,
    PutRoomEvent? putRoomEvent,
    DeleteRoomEvent? deleteRoomEvent,
    ListRoomEvents? listRoomEvents,
    SetTrackSeasons? setTrackSeasons,
    Rate? rate,
    ListCharts? listCharts,
    GetChart? getChart,
    ClearDedication? clearDedication,
    GetStats? getStats,
    ListTags? listTags,
    CreateTag? createTag,
    ApplyTags? applyTags,
    TagSummary? tagSummary,
    RenameTag? renameTag,
    DeleteTag? deleteTag,
    SetTagSeasonal? setTagSeasonal,
    GetRoomTagFilter? getRoomTagFilter,
    SetRoomTagFilter? setRoomTagFilter,
    GetPolicies? getPolicies,
    Ping? ping,
    ListSavedThemes? listSavedThemes,
    SaveTheme? saveTheme,
    RenameSavedTheme? renameSavedTheme,
    DeleteSavedTheme? deleteSavedTheme,
  }) {
    final result = Command._();
    if (id != null) result.id = id;
    if (joinRoom != null) result.joinRoom = joinRoom;
    if (request != null) result.request = request;
    if (search != null) result.search = search;
    if (skip != null) result.skip = skip;
    if (vote != null) result.vote = vote;
    if (setTransport != null) result.setTransport = setTransport;
    if (setVolume != null) result.setVolume = setVolume;
    if (ban != null) result.ban = ban;
    if (unban != null) result.unban = unban;
    if (setPolicy != null) result.setPolicy = setPolicy;
    if (setRoomTimeZone != null) result.setRoomTimeZone = setRoomTimeZone;
    if (updateRoomTheme != null) result.updateRoomTheme = updateRoomTheme;
    if (browse != null) result.browse = browse;
    if (putRoomEvent != null) result.putRoomEvent = putRoomEvent;
    if (deleteRoomEvent != null) result.deleteRoomEvent = deleteRoomEvent;
    if (listRoomEvents != null) result.listRoomEvents = listRoomEvents;
    if (setTrackSeasons != null) result.setTrackSeasons = setTrackSeasons;
    if (rate != null) result.rate = rate;
    if (listCharts != null) result.listCharts = listCharts;
    if (getChart != null) result.getChart = getChart;
    if (clearDedication != null) result.clearDedication = clearDedication;
    if (getStats != null) result.getStats = getStats;
    if (listTags != null) result.listTags = listTags;
    if (createTag != null) result.createTag = createTag;
    if (applyTags != null) result.applyTags = applyTags;
    if (tagSummary != null) result.tagSummary = tagSummary;
    if (renameTag != null) result.renameTag = renameTag;
    if (deleteTag != null) result.deleteTag = deleteTag;
    if (setTagSeasonal != null) result.setTagSeasonal = setTagSeasonal;
    if (getRoomTagFilter != null) result.getRoomTagFilter = getRoomTagFilter;
    if (setRoomTagFilter != null) result.setRoomTagFilter = setRoomTagFilter;
    if (getPolicies != null) result.getPolicies = getPolicies;
    if (ping != null) result.ping = ping;
    if (listSavedThemes != null) result.listSavedThemes = listSavedThemes;
    if (saveTheme != null) result.saveTheme = saveTheme;
    if (renameSavedTheme != null) result.renameSavedTheme = renameSavedTheme;
    if (deleteSavedTheme != null) result.deleteSavedTheme = deleteSavedTheme;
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
    15: Command_Kind.setTransport,
    16: Command_Kind.setVolume,
    17: Command_Kind.ban,
    18: Command_Kind.unban,
    19: Command_Kind.setPolicy,
    20: Command_Kind.setRoomTimeZone,
    21: Command_Kind.updateRoomTheme,
    22: Command_Kind.browse,
    23: Command_Kind.putRoomEvent,
    24: Command_Kind.deleteRoomEvent,
    25: Command_Kind.listRoomEvents,
    26: Command_Kind.setTrackSeasons,
    27: Command_Kind.rate,
    29: Command_Kind.listCharts,
    30: Command_Kind.getChart,
    31: Command_Kind.clearDedication,
    32: Command_Kind.getStats,
    33: Command_Kind.listTags,
    34: Command_Kind.createTag,
    35: Command_Kind.applyTags,
    36: Command_Kind.tagSummary,
    37: Command_Kind.renameTag,
    38: Command_Kind.deleteTag,
    39: Command_Kind.setTagSeasonal,
    40: Command_Kind.getRoomTagFilter,
    41: Command_Kind.setRoomTagFilter,
    42: Command_Kind.getPolicies,
    43: Command_Kind.ping,
    44: Command_Kind.listSavedThemes,
    45: Command_Kind.saveTheme,
    46: Command_Kind.renameSavedTheme,
    47: Command_Kind.deleteSavedTheme,
    0: Command_Kind.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Command',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Command.$_createMessage)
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
      29,
      30,
      31,
      32,
      33,
      34,
      35,
      36,
      37,
      38,
      39,
      40,
      41,
      42,
      43,
      44,
      45,
      46,
      47
    ])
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
    ..aOM<SetTransport>(15, _omitFieldNames ? '' : 'setTransport',
        subBuilder: SetTransport.$_createMessage)
    ..aOM<SetVolume>(16, _omitFieldNames ? '' : 'setVolume',
        subBuilder: SetVolume.$_createMessage)
    ..aOM<Ban>(17, _omitFieldNames ? '' : 'ban',
        subBuilder: Ban.$_createMessage)
    ..aOM<Unban>(18, _omitFieldNames ? '' : 'unban',
        subBuilder: Unban.$_createMessage)
    ..aOM<SetPolicy>(19, _omitFieldNames ? '' : 'setPolicy',
        subBuilder: SetPolicy.$_createMessage)
    ..aOM<SetRoomTimeZone>(20, _omitFieldNames ? '' : 'setRoomTimeZone',
        subBuilder: SetRoomTimeZone.$_createMessage)
    ..aOM<UpdateRoomTheme>(21, _omitFieldNames ? '' : 'updateRoomTheme',
        subBuilder: UpdateRoomTheme.$_createMessage)
    ..aOM<Browse>(22, _omitFieldNames ? '' : 'browse',
        subBuilder: Browse.$_createMessage)
    ..aOM<PutRoomEvent>(23, _omitFieldNames ? '' : 'putRoomEvent',
        subBuilder: PutRoomEvent.$_createMessage)
    ..aOM<DeleteRoomEvent>(24, _omitFieldNames ? '' : 'deleteRoomEvent',
        subBuilder: DeleteRoomEvent.$_createMessage)
    ..aOM<ListRoomEvents>(25, _omitFieldNames ? '' : 'listRoomEvents',
        subBuilder: ListRoomEvents.$_createMessage)
    ..aOM<SetTrackSeasons>(26, _omitFieldNames ? '' : 'setTrackSeasons',
        subBuilder: SetTrackSeasons.$_createMessage)
    ..aOM<Rate>(27, _omitFieldNames ? '' : 'rate',
        subBuilder: Rate.$_createMessage)
    ..aOM<ListCharts>(29, _omitFieldNames ? '' : 'listCharts',
        subBuilder: ListCharts.$_createMessage)
    ..aOM<GetChart>(30, _omitFieldNames ? '' : 'getChart',
        subBuilder: GetChart.$_createMessage)
    ..aOM<ClearDedication>(31, _omitFieldNames ? '' : 'clearDedication',
        subBuilder: ClearDedication.$_createMessage)
    ..aOM<GetStats>(32, _omitFieldNames ? '' : 'getStats',
        subBuilder: GetStats.$_createMessage)
    ..aOM<ListTags>(33, _omitFieldNames ? '' : 'listTags',
        subBuilder: ListTags.$_createMessage)
    ..aOM<CreateTag>(34, _omitFieldNames ? '' : 'createTag',
        subBuilder: CreateTag.$_createMessage)
    ..aOM<ApplyTags>(35, _omitFieldNames ? '' : 'applyTags',
        subBuilder: ApplyTags.$_createMessage)
    ..aOM<TagSummary>(36, _omitFieldNames ? '' : 'tagSummary',
        subBuilder: TagSummary.$_createMessage)
    ..aOM<RenameTag>(37, _omitFieldNames ? '' : 'renameTag',
        subBuilder: RenameTag.$_createMessage)
    ..aOM<DeleteTag>(38, _omitFieldNames ? '' : 'deleteTag',
        subBuilder: DeleteTag.$_createMessage)
    ..aOM<SetTagSeasonal>(39, _omitFieldNames ? '' : 'setTagSeasonal',
        subBuilder: SetTagSeasonal.$_createMessage)
    ..aOM<GetRoomTagFilter>(40, _omitFieldNames ? '' : 'getRoomTagFilter',
        subBuilder: GetRoomTagFilter.$_createMessage)
    ..aOM<SetRoomTagFilter>(41, _omitFieldNames ? '' : 'setRoomTagFilter',
        subBuilder: SetRoomTagFilter.$_createMessage)
    ..aOM<GetPolicies>(42, _omitFieldNames ? '' : 'getPolicies',
        subBuilder: GetPolicies.$_createMessage)
    ..aOM<Ping>(43, _omitFieldNames ? '' : 'ping',
        subBuilder: Ping.$_createMessage)
    ..aOM<ListSavedThemes>(44, _omitFieldNames ? '' : 'listSavedThemes',
        subBuilder: ListSavedThemes.$_createMessage)
    ..aOM<SaveTheme>(45, _omitFieldNames ? '' : 'saveTheme',
        subBuilder: SaveTheme.$_createMessage)
    ..aOM<RenameSavedTheme>(46, _omitFieldNames ? '' : 'renameSavedTheme',
        subBuilder: RenameSavedTheme.$_createMessage)
    ..aOM<DeleteSavedTheme>(47, _omitFieldNames ? '' : 'deleteSavedTheme',
        subBuilder: DeleteSavedTheme.$_createMessage)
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
  @$pb.TagNumber(29)
  @$pb.TagNumber(30)
  @$pb.TagNumber(31)
  @$pb.TagNumber(32)
  @$pb.TagNumber(33)
  @$pb.TagNumber(34)
  @$pb.TagNumber(35)
  @$pb.TagNumber(36)
  @$pb.TagNumber(37)
  @$pb.TagNumber(38)
  @$pb.TagNumber(39)
  @$pb.TagNumber(40)
  @$pb.TagNumber(41)
  @$pb.TagNumber(42)
  @$pb.TagNumber(43)
  @$pb.TagNumber(44)
  @$pb.TagNumber(45)
  @$pb.TagNumber(46)
  @$pb.TagNumber(47)
  Command_Kind whichKind() => _Command_KindByTag[$_whichOneof(0)]!;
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
  @$pb.TagNumber(29)
  @$pb.TagNumber(30)
  @$pb.TagNumber(31)
  @$pb.TagNumber(32)
  @$pb.TagNumber(33)
  @$pb.TagNumber(34)
  @$pb.TagNumber(35)
  @$pb.TagNumber(36)
  @$pb.TagNumber(37)
  @$pb.TagNumber(38)
  @$pb.TagNumber(39)
  @$pb.TagNumber(40)
  @$pb.TagNumber(41)
  @$pb.TagNumber(42)
  @$pb.TagNumber(43)
  @$pb.TagNumber(44)
  @$pb.TagNumber(45)
  @$pb.TagNumber(46)
  @$pb.TagNumber(47)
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

  @$pb.TagNumber(15)
  SetTransport get setTransport => $_getN(6);
  @$pb.TagNumber(15)
  set setTransport(SetTransport value) => $_setField(15, value);
  @$pb.TagNumber(15)
  $core.bool hasSetTransport() => $_has(6);
  @$pb.TagNumber(15)
  void clearSetTransport() => $_clearField(15);
  @$pb.TagNumber(15)
  SetTransport ensureSetTransport() => $_ensure(6);

  @$pb.TagNumber(16)
  SetVolume get setVolume => $_getN(7);
  @$pb.TagNumber(16)
  set setVolume(SetVolume value) => $_setField(16, value);
  @$pb.TagNumber(16)
  $core.bool hasSetVolume() => $_has(7);
  @$pb.TagNumber(16)
  void clearSetVolume() => $_clearField(16);
  @$pb.TagNumber(16)
  SetVolume ensureSetVolume() => $_ensure(7);

  @$pb.TagNumber(17)
  Ban get ban => $_getN(8);
  @$pb.TagNumber(17)
  set ban(Ban value) => $_setField(17, value);
  @$pb.TagNumber(17)
  $core.bool hasBan() => $_has(8);
  @$pb.TagNumber(17)
  void clearBan() => $_clearField(17);
  @$pb.TagNumber(17)
  Ban ensureBan() => $_ensure(8);

  @$pb.TagNumber(18)
  Unban get unban => $_getN(9);
  @$pb.TagNumber(18)
  set unban(Unban value) => $_setField(18, value);
  @$pb.TagNumber(18)
  $core.bool hasUnban() => $_has(9);
  @$pb.TagNumber(18)
  void clearUnban() => $_clearField(18);
  @$pb.TagNumber(18)
  Unban ensureUnban() => $_ensure(9);

  @$pb.TagNumber(19)
  SetPolicy get setPolicy => $_getN(10);
  @$pb.TagNumber(19)
  set setPolicy(SetPolicy value) => $_setField(19, value);
  @$pb.TagNumber(19)
  $core.bool hasSetPolicy() => $_has(10);
  @$pb.TagNumber(19)
  void clearSetPolicy() => $_clearField(19);
  @$pb.TagNumber(19)
  SetPolicy ensureSetPolicy() => $_ensure(10);

  @$pb.TagNumber(20)
  SetRoomTimeZone get setRoomTimeZone => $_getN(11);
  @$pb.TagNumber(20)
  set setRoomTimeZone(SetRoomTimeZone value) => $_setField(20, value);
  @$pb.TagNumber(20)
  $core.bool hasSetRoomTimeZone() => $_has(11);
  @$pb.TagNumber(20)
  void clearSetRoomTimeZone() => $_clearField(20);
  @$pb.TagNumber(20)
  SetRoomTimeZone ensureSetRoomTimeZone() => $_ensure(11);

  @$pb.TagNumber(21)
  UpdateRoomTheme get updateRoomTheme => $_getN(12);
  @$pb.TagNumber(21)
  set updateRoomTheme(UpdateRoomTheme value) => $_setField(21, value);
  @$pb.TagNumber(21)
  $core.bool hasUpdateRoomTheme() => $_has(12);
  @$pb.TagNumber(21)
  void clearUpdateRoomTheme() => $_clearField(21);
  @$pb.TagNumber(21)
  UpdateRoomTheme ensureUpdateRoomTheme() => $_ensure(12);

  @$pb.TagNumber(22)
  Browse get browse => $_getN(13);
  @$pb.TagNumber(22)
  set browse(Browse value) => $_setField(22, value);
  @$pb.TagNumber(22)
  $core.bool hasBrowse() => $_has(13);
  @$pb.TagNumber(22)
  void clearBrowse() => $_clearField(22);
  @$pb.TagNumber(22)
  Browse ensureBrowse() => $_ensure(13);

  @$pb.TagNumber(23)
  PutRoomEvent get putRoomEvent => $_getN(14);
  @$pb.TagNumber(23)
  set putRoomEvent(PutRoomEvent value) => $_setField(23, value);
  @$pb.TagNumber(23)
  $core.bool hasPutRoomEvent() => $_has(14);
  @$pb.TagNumber(23)
  void clearPutRoomEvent() => $_clearField(23);
  @$pb.TagNumber(23)
  PutRoomEvent ensurePutRoomEvent() => $_ensure(14);

  @$pb.TagNumber(24)
  DeleteRoomEvent get deleteRoomEvent => $_getN(15);
  @$pb.TagNumber(24)
  set deleteRoomEvent(DeleteRoomEvent value) => $_setField(24, value);
  @$pb.TagNumber(24)
  $core.bool hasDeleteRoomEvent() => $_has(15);
  @$pb.TagNumber(24)
  void clearDeleteRoomEvent() => $_clearField(24);
  @$pb.TagNumber(24)
  DeleteRoomEvent ensureDeleteRoomEvent() => $_ensure(15);

  @$pb.TagNumber(25)
  ListRoomEvents get listRoomEvents => $_getN(16);
  @$pb.TagNumber(25)
  set listRoomEvents(ListRoomEvents value) => $_setField(25, value);
  @$pb.TagNumber(25)
  $core.bool hasListRoomEvents() => $_has(16);
  @$pb.TagNumber(25)
  void clearListRoomEvents() => $_clearField(25);
  @$pb.TagNumber(25)
  ListRoomEvents ensureListRoomEvents() => $_ensure(16);

  /// Deprecated: always INVALID; tag tracks with ApplyTags instead.
  @$pb.TagNumber(26)
  SetTrackSeasons get setTrackSeasons => $_getN(17);
  @$pb.TagNumber(26)
  set setTrackSeasons(SetTrackSeasons value) => $_setField(26, value);
  @$pb.TagNumber(26)
  $core.bool hasSetTrackSeasons() => $_has(17);
  @$pb.TagNumber(26)
  void clearSetTrackSeasons() => $_clearField(26);
  @$pb.TagNumber(26)
  SetTrackSeasons ensureSetTrackSeasons() => $_ensure(17);

  @$pb.TagNumber(27)
  Rate get rate => $_getN(18);
  @$pb.TagNumber(27)
  set rate(Rate value) => $_setField(27, value);
  @$pb.TagNumber(27)
  $core.bool hasRate() => $_has(18);
  @$pb.TagNumber(27)
  void clearRate() => $_clearField(27);
  @$pb.TagNumber(27)
  Rate ensureRate() => $_ensure(18);

  @$pb.TagNumber(29)
  ListCharts get listCharts => $_getN(19);
  @$pb.TagNumber(29)
  set listCharts(ListCharts value) => $_setField(29, value);
  @$pb.TagNumber(29)
  $core.bool hasListCharts() => $_has(19);
  @$pb.TagNumber(29)
  void clearListCharts() => $_clearField(29);
  @$pb.TagNumber(29)
  ListCharts ensureListCharts() => $_ensure(19);

  @$pb.TagNumber(30)
  GetChart get getChart => $_getN(20);
  @$pb.TagNumber(30)
  set getChart(GetChart value) => $_setField(30, value);
  @$pb.TagNumber(30)
  $core.bool hasGetChart() => $_has(20);
  @$pb.TagNumber(30)
  void clearGetChart() => $_clearField(30);
  @$pb.TagNumber(30)
  GetChart ensureGetChart() => $_ensure(20);

  @$pb.TagNumber(31)
  ClearDedication get clearDedication => $_getN(21);
  @$pb.TagNumber(31)
  set clearDedication(ClearDedication value) => $_setField(31, value);
  @$pb.TagNumber(31)
  $core.bool hasClearDedication() => $_has(21);
  @$pb.TagNumber(31)
  void clearClearDedication() => $_clearField(31);
  @$pb.TagNumber(31)
  ClearDedication ensureClearDedication() => $_ensure(21);

  @$pb.TagNumber(32)
  GetStats get getStats => $_getN(22);
  @$pb.TagNumber(32)
  set getStats(GetStats value) => $_setField(32, value);
  @$pb.TagNumber(32)
  $core.bool hasGetStats() => $_has(22);
  @$pb.TagNumber(32)
  void clearGetStats() => $_clearField(32);
  @$pb.TagNumber(32)
  GetStats ensureGetStats() => $_ensure(22);

  @$pb.TagNumber(33)
  ListTags get listTags => $_getN(23);
  @$pb.TagNumber(33)
  set listTags(ListTags value) => $_setField(33, value);
  @$pb.TagNumber(33)
  $core.bool hasListTags() => $_has(23);
  @$pb.TagNumber(33)
  void clearListTags() => $_clearField(33);
  @$pb.TagNumber(33)
  ListTags ensureListTags() => $_ensure(23);

  @$pb.TagNumber(34)
  CreateTag get createTag => $_getN(24);
  @$pb.TagNumber(34)
  set createTag(CreateTag value) => $_setField(34, value);
  @$pb.TagNumber(34)
  $core.bool hasCreateTag() => $_has(24);
  @$pb.TagNumber(34)
  void clearCreateTag() => $_clearField(34);
  @$pb.TagNumber(34)
  CreateTag ensureCreateTag() => $_ensure(24);

  @$pb.TagNumber(35)
  ApplyTags get applyTags => $_getN(25);
  @$pb.TagNumber(35)
  set applyTags(ApplyTags value) => $_setField(35, value);
  @$pb.TagNumber(35)
  $core.bool hasApplyTags() => $_has(25);
  @$pb.TagNumber(35)
  void clearApplyTags() => $_clearField(35);
  @$pb.TagNumber(35)
  ApplyTags ensureApplyTags() => $_ensure(25);

  @$pb.TagNumber(36)
  TagSummary get tagSummary => $_getN(26);
  @$pb.TagNumber(36)
  set tagSummary(TagSummary value) => $_setField(36, value);
  @$pb.TagNumber(36)
  $core.bool hasTagSummary() => $_has(26);
  @$pb.TagNumber(36)
  void clearTagSummary() => $_clearField(36);
  @$pb.TagNumber(36)
  TagSummary ensureTagSummary() => $_ensure(26);

  @$pb.TagNumber(37)
  RenameTag get renameTag => $_getN(27);
  @$pb.TagNumber(37)
  set renameTag(RenameTag value) => $_setField(37, value);
  @$pb.TagNumber(37)
  $core.bool hasRenameTag() => $_has(27);
  @$pb.TagNumber(37)
  void clearRenameTag() => $_clearField(37);
  @$pb.TagNumber(37)
  RenameTag ensureRenameTag() => $_ensure(27);

  @$pb.TagNumber(38)
  DeleteTag get deleteTag => $_getN(28);
  @$pb.TagNumber(38)
  set deleteTag(DeleteTag value) => $_setField(38, value);
  @$pb.TagNumber(38)
  $core.bool hasDeleteTag() => $_has(28);
  @$pb.TagNumber(38)
  void clearDeleteTag() => $_clearField(38);
  @$pb.TagNumber(38)
  DeleteTag ensureDeleteTag() => $_ensure(28);

  @$pb.TagNumber(39)
  SetTagSeasonal get setTagSeasonal => $_getN(29);
  @$pb.TagNumber(39)
  set setTagSeasonal(SetTagSeasonal value) => $_setField(39, value);
  @$pb.TagNumber(39)
  $core.bool hasSetTagSeasonal() => $_has(29);
  @$pb.TagNumber(39)
  void clearSetTagSeasonal() => $_clearField(39);
  @$pb.TagNumber(39)
  SetTagSeasonal ensureSetTagSeasonal() => $_ensure(29);

  @$pb.TagNumber(40)
  GetRoomTagFilter get getRoomTagFilter => $_getN(30);
  @$pb.TagNumber(40)
  set getRoomTagFilter(GetRoomTagFilter value) => $_setField(40, value);
  @$pb.TagNumber(40)
  $core.bool hasGetRoomTagFilter() => $_has(30);
  @$pb.TagNumber(40)
  void clearGetRoomTagFilter() => $_clearField(40);
  @$pb.TagNumber(40)
  GetRoomTagFilter ensureGetRoomTagFilter() => $_ensure(30);

  @$pb.TagNumber(41)
  SetRoomTagFilter get setRoomTagFilter => $_getN(31);
  @$pb.TagNumber(41)
  set setRoomTagFilter(SetRoomTagFilter value) => $_setField(41, value);
  @$pb.TagNumber(41)
  $core.bool hasSetRoomTagFilter() => $_has(31);
  @$pb.TagNumber(41)
  void clearSetRoomTagFilter() => $_clearField(41);
  @$pb.TagNumber(41)
  SetRoomTagFilter ensureSetRoomTagFilter() => $_ensure(31);

  @$pb.TagNumber(42)
  GetPolicies get getPolicies => $_getN(32);
  @$pb.TagNumber(42)
  set getPolicies(GetPolicies value) => $_setField(42, value);
  @$pb.TagNumber(42)
  $core.bool hasGetPolicies() => $_has(32);
  @$pb.TagNumber(42)
  void clearGetPolicies() => $_clearField(42);
  @$pb.TagNumber(42)
  GetPolicies ensureGetPolicies() => $_ensure(32);

  @$pb.TagNumber(43)
  Ping get ping => $_getN(33);
  @$pb.TagNumber(43)
  set ping(Ping value) => $_setField(43, value);
  @$pb.TagNumber(43)
  $core.bool hasPing() => $_has(33);
  @$pb.TagNumber(43)
  void clearPing() => $_clearField(43);
  @$pb.TagNumber(43)
  Ping ensurePing() => $_ensure(33);

  @$pb.TagNumber(44)
  ListSavedThemes get listSavedThemes => $_getN(34);
  @$pb.TagNumber(44)
  set listSavedThemes(ListSavedThemes value) => $_setField(44, value);
  @$pb.TagNumber(44)
  $core.bool hasListSavedThemes() => $_has(34);
  @$pb.TagNumber(44)
  void clearListSavedThemes() => $_clearField(44);
  @$pb.TagNumber(44)
  ListSavedThemes ensureListSavedThemes() => $_ensure(34);

  @$pb.TagNumber(45)
  SaveTheme get saveTheme => $_getN(35);
  @$pb.TagNumber(45)
  set saveTheme(SaveTheme value) => $_setField(45, value);
  @$pb.TagNumber(45)
  $core.bool hasSaveTheme() => $_has(35);
  @$pb.TagNumber(45)
  void clearSaveTheme() => $_clearField(45);
  @$pb.TagNumber(45)
  SaveTheme ensureSaveTheme() => $_ensure(35);

  @$pb.TagNumber(46)
  RenameSavedTheme get renameSavedTheme => $_getN(36);
  @$pb.TagNumber(46)
  set renameSavedTheme(RenameSavedTheme value) => $_setField(46, value);
  @$pb.TagNumber(46)
  $core.bool hasRenameSavedTheme() => $_has(36);
  @$pb.TagNumber(46)
  void clearRenameSavedTheme() => $_clearField(46);
  @$pb.TagNumber(46)
  RenameSavedTheme ensureRenameSavedTheme() => $_ensure(36);

  @$pb.TagNumber(47)
  DeleteSavedTheme get deleteSavedTheme => $_getN(37);
  @$pb.TagNumber(47)
  set deleteSavedTheme(DeleteSavedTheme value) => $_setField(47, value);
  @$pb.TagNumber(47)
  $core.bool hasDeleteSavedTheme() => $_has(37);
  @$pb.TagNumber(47)
  void clearDeleteSavedTheme() => $_clearField(47);
  @$pb.TagNumber(47)
  DeleteSavedTheme ensureDeleteSavedTheme() => $_ensure(37);
}

/// An empty epoch or a zero last_seq asks for a Snapshot.
/// policy_windows: the client understands PolicyWindow events.
/// progress: the client understands ProgressChanged events.
class JoinRoom extends $pb.GeneratedMessage {
  factory JoinRoom({
    $core.String? roomId,
    $core.String? epoch,
    $fixnum.Int64? lastSeq,
    $core.bool? policyWindows,
    $core.bool? progress,
    $core.bool? roomEvents,
    $core.bool? musicAdded,
    $core.bool? tags,
  }) {
    final result = JoinRoom._();
    if (roomId != null) result.roomId = roomId;
    if (epoch != null) result.epoch = epoch;
    if (lastSeq != null) result.lastSeq = lastSeq;
    if (policyWindows != null) result.policyWindows = policyWindows;
    if (progress != null) result.progress = progress;
    if (roomEvents != null) result.roomEvents = roomEvents;
    if (musicAdded != null) result.musicAdded = musicAdded;
    if (tags != null) result.tags = tags;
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
    ..aOB(4, _omitFieldNames ? '' : 'policyWindows')
    ..aOB(5, _omitFieldNames ? '' : 'progress')
    ..aOB(6, _omitFieldNames ? '' : 'roomEvents')
    ..aOB(7, _omitFieldNames ? '' : 'musicAdded')
    ..aOB(8, _omitFieldNames ? '' : 'tags')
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

  @$pb.TagNumber(4)
  $core.bool get policyWindows => $_getBF(3);
  @$pb.TagNumber(4)
  set policyWindows($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPolicyWindows() => $_has(3);
  @$pb.TagNumber(4)
  void clearPolicyWindows() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get progress => $_getBF(4);
  @$pb.TagNumber(5)
  set progress($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasProgress() => $_has(4);
  @$pb.TagNumber(5)
  void clearProgress() => $_clearField(5);

  /// Opts in to RoomEventsChanged.
  @$pb.TagNumber(6)
  $core.bool get roomEvents => $_getBF(5);
  @$pb.TagNumber(6)
  set roomEvents($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRoomEvents() => $_has(5);
  @$pb.TagNumber(6)
  void clearRoomEvents() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get musicAdded => $_getBF(6);
  @$pb.TagNumber(7)
  set musicAdded($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasMusicAdded() => $_has(6);
  @$pb.TagNumber(7)
  void clearMusicAdded() => $_clearField(7);

  /// Opts in to TagsChanged.
  @$pb.TagNumber(8)
  $core.bool get tags => $_getBF(7);
  @$pb.TagNumber(8)
  set tags($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasTags() => $_has(7);
  @$pb.TagNumber(8)
  void clearTags() => $_clearField(8);
}

enum Request_Target { track, album, notSet }

class Request extends $pb.GeneratedMessage {
  factory Request({
    $core.String? dedication,
    $core.bool? locked,
    $core.bool? nonAutoplay,
    $core.String? dedicatedToUserId,
    $0.TrackRef? track,
    $0.AlbumRef? album,
  }) {
    final result = Request._();
    if (dedication != null) result.dedication = dedication;
    if (locked != null) result.locked = locked;
    if (nonAutoplay != null) result.nonAutoplay = nonAutoplay;
    if (dedicatedToUserId != null) result.dedicatedToUserId = dedicatedToUserId;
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
    ..aOS(4, _omitFieldNames ? '' : 'dedicatedToUserId')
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

  /// A room member other than the requester; with no dedication the server writes a default one.
  @$pb.TagNumber(4)
  $core.String get dedicatedToUserId => $_getSZ(3);
  @$pb.TagNumber(4)
  set dedicatedToUserId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDedicatedToUserId() => $_has(3);
  @$pb.TagNumber(4)
  void clearDedicatedToUserId() => $_clearField(4);

  @$pb.TagNumber(10)
  $0.TrackRef get track => $_getN(4);
  @$pb.TagNumber(10)
  set track($0.TrackRef value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasTrack() => $_has(4);
  @$pb.TagNumber(10)
  void clearTrack() => $_clearField(10);
  @$pb.TagNumber(10)
  $0.TrackRef ensureTrack() => $_ensure(4);

  @$pb.TagNumber(11)
  $0.AlbumRef get album => $_getN(5);
  @$pb.TagNumber(11)
  set album($0.AlbumRef value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasAlbum() => $_has(5);
  @$pb.TagNumber(11)
  void clearAlbum() => $_clearField(11);
  @$pb.TagNumber(11)
  $0.AlbumRef ensureAlbum() => $_ensure(5);
}

class Search extends $pb.GeneratedMessage {
  factory Search({
    $core.String? query,
    $core.int? page,
    $core.int? pageSize,
    $core.String? source,
    $core.bool? merged,
    SearchFilter? filter,
    $core.String? ratedBy,
    $core.String? tag,
  }) {
    final result = Search._();
    if (query != null) result.query = query;
    if (page != null) result.page = page;
    if (pageSize != null) result.pageSize = pageSize;
    if (source != null) result.source = source;
    if (merged != null) result.merged = merged;
    if (filter != null) result.filter = filter;
    if (ratedBy != null) result.ratedBy = ratedBy;
    if (tag != null) result.tag = tag;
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
    ..aOS(4, _omitFieldNames ? '' : 'source')
    ..aOB(5, _omitFieldNames ? '' : 'merged')
    ..aE<SearchFilter>(6, _omitFieldNames ? '' : 'filter',
        enumValues: SearchFilter.values)
    ..aOS(7, _omitFieldNames ? '' : 'ratedBy')
    ..aOS(8, _omitFieldNames ? '' : 'tag')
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

  /// Pages one group: "library", or a source id ("spotify", "subsonic:home") usable in the joined room.
  /// Empty without merged searches the library.
  @$pb.TagNumber(4)
  $core.String get source => $_getSZ(3);
  @$pb.TagNumber(4)
  set source($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSource() => $_has(3);
  @$pb.TagNumber(4)
  void clearSource() => $_clearField(4);

  /// Answer with one group per usable source, library first, within the server's time budget.
  @$pb.TagNumber(5)
  $core.bool get merged => $_getBF(4);
  @$pb.TagNumber(5)
  set merged($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMerged() => $_has(4);
  @$pb.TagNumber(5)
  void clearMerged() => $_clearField(5);

  /// A filter applies to the library only; the query may then be empty.
  @$pb.TagNumber(6)
  SearchFilter get filter => $_getN(5);
  @$pb.TagNumber(6)
  set filter(SearchFilter value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasFilter() => $_has(5);
  @$pb.TagNumber(6)
  void clearFilter() => $_clearField(6);

  /// A user whose ratings the filter and Track.rating use; empty: the caller. Another user's must be public.
  /// Set without a rating filter it means SEARCH_FILTER_RATED.
  @$pb.TagNumber(7)
  $core.String get ratedBy => $_getSZ(6);
  @$pb.TagNumber(7)
  set ratedBy($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasRatedBy() => $_has(6);
  @$pb.TagNumber(7)
  void clearRatedBy() => $_clearField(7);

  /// Keeps only library tracks carrying this tag; the query may then be empty.
  @$pb.TagNumber(8)
  $core.String get tag => $_getSZ(7);
  @$pb.TagNumber(8)
  set tag($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasTag() => $_has(7);
  @$pb.TagNumber(8)
  void clearTag() => $_clearField(8);
}

/// Lists the library's artists, an artist's albums and loose tracks, or an album's tracks.
class Browse extends $pb.GeneratedMessage {
  factory Browse({
    BrowseNode? node,
    $core.int? offset,
    $core.int? limit,
    $core.String? seek,
    SearchFilter? filter,
    $core.String? ratedBy,
    $core.String? tag,
    $core.String? source,
  }) {
    final result = Browse._();
    if (node != null) result.node = node;
    if (offset != null) result.offset = offset;
    if (limit != null) result.limit = limit;
    if (seek != null) result.seek = seek;
    if (filter != null) result.filter = filter;
    if (ratedBy != null) result.ratedBy = ratedBy;
    if (tag != null) result.tag = tag;
    if (source != null) result.source = source;
    return result;
  }

  Browse._();

  factory Browse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Browse()..mergeFromBuffer(data, registry);
  factory Browse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Browse()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Browse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Browse.$_createMessage)
    ..aOM<BrowseNode>(1, _omitFieldNames ? '' : 'node',
        subBuilder: BrowseNode.$_createMessage)
    ..aI(2, _omitFieldNames ? '' : 'offset', fieldType: $pb.PbFieldType.OU3)
    ..aI(3, _omitFieldNames ? '' : 'limit', fieldType: $pb.PbFieldType.OU3)
    ..aOS(4, _omitFieldNames ? '' : 'seek')
    ..aE<SearchFilter>(5, _omitFieldNames ? '' : 'filter',
        enumValues: SearchFilter.values)
    ..aOS(6, _omitFieldNames ? '' : 'ratedBy')
    ..aOS(7, _omitFieldNames ? '' : 'tag')
    ..aOS(8, _omitFieldNames ? '' : 'source')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Browse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Browse copyWith(void Function(Browse) updates) =>
      super.copyWith((message) => updates(message as Browse)) as Browse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Browse() / Browse.new instead')
  static Browse create() => Browse._();
  static $pb.GeneratedMessage $_createMessage() => Browse._();
  @$core.override
  Browse createEmptyInstance() => Browse._();
  @$core.pragma('dart2js:noInline')
  static Browse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Browse>(Browse.$_createMessage);
  static Browse? _defaultInstance;

  /// Unset: the artists.
  @$pb.TagNumber(1)
  BrowseNode get node => $_getN(0);
  @$pb.TagNumber(1)
  set node(BrowseNode value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasNode() => $_has(0);
  @$pb.TagNumber(1)
  void clearNode() => $_clearField(1);
  @$pb.TagNumber(1)
  BrowseNode ensureNode() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.int get offset => $_getIZ(1);
  @$pb.TagNumber(2)
  set offset($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasOffset() => $_has(1);
  @$pb.TagNumber(2)
  void clearOffset() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get limit => $_getIZ(2);
  @$pb.TagNumber(3)
  set limit($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasLimit() => $_has(2);
  @$pb.TagNumber(3)
  void clearLimit() => $_clearField(3);

  /// Artists only: start at the first artist whose name sorts at or after this prefix instead of at offset.
  @$pb.TagNumber(4)
  $core.String get seek => $_getSZ(3);
  @$pb.TagNumber(4)
  set seek($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSeek() => $_has(3);
  @$pb.TagNumber(4)
  void clearSeek() => $_clearField(4);

  /// Keeps only nodes and tracks with a track the filter matches.
  @$pb.TagNumber(5)
  SearchFilter get filter => $_getN(4);
  @$pb.TagNumber(5)
  set filter(SearchFilter value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasFilter() => $_has(4);
  @$pb.TagNumber(5)
  void clearFilter() => $_clearField(5);

  /// As Search.rated_by.
  @$pb.TagNumber(6)
  $core.String get ratedBy => $_getSZ(5);
  @$pb.TagNumber(6)
  set ratedBy($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRatedBy() => $_has(5);
  @$pb.TagNumber(6)
  void clearRatedBy() => $_clearField(6);

  /// Keeps only nodes and tracks with a track carrying this tag.
  @$pb.TagNumber(7)
  $core.String get tag => $_getSZ(6);
  @$pb.TagNumber(7)
  set tag($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasTag() => $_has(6);
  @$pb.TagNumber(7)
  void clearTag() => $_clearField(7);

  /// A source id: lists one of that source's artists or albums, named by node, instead of the library. The seek,
  /// filter, rated_by and tag fields don't apply.
  @$pb.TagNumber(8)
  $core.String get source => $_getSZ(7);
  @$pb.TagNumber(8)
  set source($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasSource() => $_has(7);
  @$pb.TagNumber(8)
  void clearSource() => $_clearField(8);
}

/// An empty ARTIST id is the unknown artist. A LOOSE node is an artist's tracks without an album; its id is the artist's.
class BrowseNode extends $pb.GeneratedMessage {
  factory BrowseNode({
    BrowseKind? kind,
    $core.String? id,
  }) {
    final result = BrowseNode._();
    if (kind != null) result.kind = kind;
    if (id != null) result.id = id;
    return result;
  }

  BrowseNode._();

  factory BrowseNode.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BrowseNode()..mergeFromBuffer(data, registry);
  factory BrowseNode.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BrowseNode()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BrowseNode',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: BrowseNode.$_createMessage)
    ..aE<BrowseKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: BrowseKind.values)
    ..aOS(2, _omitFieldNames ? '' : 'id')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BrowseNode clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BrowseNode copyWith(void Function(BrowseNode) updates) =>
      super.copyWith((message) => updates(message as BrowseNode)) as BrowseNode;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use BrowseNode() / BrowseNode.new instead')
  static BrowseNode create() => BrowseNode._();
  static $pb.GeneratedMessage $_createMessage() => BrowseNode._();
  @$core.override
  BrowseNode createEmptyInstance() => BrowseNode._();
  @$core.pragma('dart2js:noInline')
  static BrowseNode getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BrowseNode>(BrowseNode.$_createMessage);
  static BrowseNode? _defaultInstance;

  @$pb.TagNumber(1)
  BrowseKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(BrowseKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get id => $_getSZ(1);
  @$pb.TagNumber(2)
  set id($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasId() => $_has(1);
  @$pb.TagNumber(2)
  void clearId() => $_clearField(2);
}

class BrowseResult extends $pb.GeneratedMessage {
  factory BrowseResult({
    $core.Iterable<LibraryNode>? nodes,
    $core.Iterable<$0.Track>? tracks,
    $core.bool? more,
    $core.int? offset,
    $core.bool? matched,
  }) {
    final result = BrowseResult._();
    if (nodes != null) result.nodes.addAll(nodes);
    if (tracks != null) result.tracks.addAll(tracks);
    if (more != null) result.more = more;
    if (offset != null) result.offset = offset;
    if (matched != null) result.matched = matched;
    return result;
  }

  BrowseResult._();

  factory BrowseResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BrowseResult()..mergeFromBuffer(data, registry);
  factory BrowseResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BrowseResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BrowseResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: BrowseResult.$_createMessage)
    ..pPM<LibraryNode>(1, _omitFieldNames ? '' : 'nodes',
        subBuilder: LibraryNode.$_createMessage)
    ..pPM<$0.Track>(2, _omitFieldNames ? '' : 'tracks',
        subBuilder: $0.Track.$_createMessage)
    ..aOB(3, _omitFieldNames ? '' : 'more')
    ..aI(4, _omitFieldNames ? '' : 'offset', fieldType: $pb.PbFieldType.OU3)
    ..aOB(5, _omitFieldNames ? '' : 'matched')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BrowseResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BrowseResult copyWith(void Function(BrowseResult) updates) =>
      super.copyWith((message) => updates(message as BrowseResult))
          as BrowseResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use BrowseResult() / BrowseResult.new instead')
  static BrowseResult create() => BrowseResult._();
  static $pb.GeneratedMessage $_createMessage() => BrowseResult._();
  @$core.override
  BrowseResult createEmptyInstance() => BrowseResult._();
  @$core.pragma('dart2js:noInline')
  static BrowseResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<BrowseResult>(
          BrowseResult.$_createMessage);
  static BrowseResult? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<LibraryNode> get nodes => $_getList(0);

  @$pb.TagNumber(2)
  $pb.PbList<$0.Track> get tracks => $_getList(1);

  @$pb.TagNumber(3)
  $core.bool get more => $_getBF(2);
  @$pb.TagNumber(3)
  set more($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMore() => $_has(2);
  @$pb.TagNumber(3)
  void clearMore() => $_clearField(3);

  /// Where the page starts in the listing.
  @$pb.TagNumber(4)
  $core.int get offset => $_getIZ(3);
  @$pb.TagNumber(4)
  set offset($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasOffset() => $_has(3);
  @$pb.TagNumber(4)
  void clearOffset() => $_clearField(4);

  /// With seek: an artist's name starts with the prefix.
  @$pb.TagNumber(5)
  $core.bool get matched => $_getBF(4);
  @$pb.TagNumber(5)
  set matched($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMatched() => $_has(4);
  @$pb.TagNumber(5)
  void clearMatched() => $_clearField(5);
}

class LibraryNode extends $pb.GeneratedMessage {
  factory LibraryNode({
    BrowseNode? ref,
    $core.String? title,
    $core.int? year,
    $fixnum.Int64? newestAddedUnixMs,
    $0.AlbumRef? album,
    $core.String? subtitle,
    $core.String? artUrl,
    $core.String? link,
  }) {
    final result = LibraryNode._();
    if (ref != null) result.ref = ref;
    if (title != null) result.title = title;
    if (year != null) result.year = year;
    if (newestAddedUnixMs != null) result.newestAddedUnixMs = newestAddedUnixMs;
    if (album != null) result.album = album;
    if (subtitle != null) result.subtitle = subtitle;
    if (artUrl != null) result.artUrl = artUrl;
    if (link != null) result.link = link;
    return result;
  }

  LibraryNode._();

  factory LibraryNode.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LibraryNode()..mergeFromBuffer(data, registry);
  factory LibraryNode.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LibraryNode()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LibraryNode',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: LibraryNode.$_createMessage)
    ..aOM<BrowseNode>(1, _omitFieldNames ? '' : 'ref',
        subBuilder: BrowseNode.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..aI(3, _omitFieldNames ? '' : 'year', fieldType: $pb.PbFieldType.OU3)
    ..aInt64(4, _omitFieldNames ? '' : 'newestAddedUnixMs')
    ..aOM<$0.AlbumRef>(5, _omitFieldNames ? '' : 'album',
        subBuilder: $0.AlbumRef.$_createMessage)
    ..aOS(6, _omitFieldNames ? '' : 'subtitle')
    ..aOS(7, _omitFieldNames ? '' : 'artUrl')
    ..aOS(8, _omitFieldNames ? '' : 'link')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LibraryNode clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LibraryNode copyWith(void Function(LibraryNode) updates) =>
      super.copyWith((message) => updates(message as LibraryNode))
          as LibraryNode;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use LibraryNode() / LibraryNode.new instead')
  static LibraryNode create() => LibraryNode._();
  static $pb.GeneratedMessage $_createMessage() => LibraryNode._();
  @$core.override
  LibraryNode createEmptyInstance() => LibraryNode._();
  @$core.pragma('dart2js:noInline')
  static LibraryNode getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<LibraryNode>(
          LibraryNode.$_createMessage);
  static LibraryNode? _defaultInstance;

  @$pb.TagNumber(1)
  BrowseNode get ref => $_getN(0);
  @$pb.TagNumber(1)
  set ref(BrowseNode value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRef() => $_has(0);
  @$pb.TagNumber(1)
  void clearRef() => $_clearField(1);
  @$pb.TagNumber(1)
  BrowseNode ensureRef() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get title => $_getSZ(1);
  @$pb.TagNumber(2)
  set title($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTitle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitle() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get year => $_getIZ(2);
  @$pb.TagNumber(3)
  set year($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasYear() => $_has(2);
  @$pb.TagNumber(3)
  void clearYear() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get newestAddedUnixMs => $_getI64(3);
  @$pb.TagNumber(4)
  set newestAddedUnixMs($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasNewestAddedUnixMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearNewestAddedUnixMs() => $_clearField(4);

  /// Set when every track of the album is from one source, so it can be requested whole.
  @$pb.TagNumber(5)
  $0.AlbumRef get album => $_getN(4);
  @$pb.TagNumber(5)
  set album($0.AlbumRef value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasAlbum() => $_has(4);
  @$pb.TagNumber(5)
  void clearAlbum() => $_clearField(5);
  @$pb.TagNumber(5)
  $0.AlbumRef ensureAlbum() => $_ensure(4);

  /// Outside the library only: an album's artist or kind, its artwork, and its page at the source.
  @$pb.TagNumber(6)
  $core.String get subtitle => $_getSZ(5);
  @$pb.TagNumber(6)
  set subtitle($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSubtitle() => $_has(5);
  @$pb.TagNumber(6)
  void clearSubtitle() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get artUrl => $_getSZ(6);
  @$pb.TagNumber(7)
  set artUrl($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasArtUrl() => $_has(6);
  @$pb.TagNumber(7)
  void clearArtUrl() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get link => $_getSZ(7);
  @$pb.TagNumber(8)
  set link($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasLink() => $_has(7);
  @$pb.TagNumber(8)
  void clearLink() => $_clearField(8);
}

enum Rate_Target { track, node, notSet }

/// Sets the caller's stars (0 clears) on a library track, or on every live library track under a node now.
class Rate extends $pb.GeneratedMessage {
  factory Rate({
    $core.int? stars,
    $0.TrackRef? nowPlaying,
    $0.TrackRef? track,
    BrowseNode? node,
  }) {
    final result = Rate._();
    if (stars != null) result.stars = stars;
    if (nowPlaying != null) result.nowPlaying = nowPlaying;
    if (track != null) result.track = track;
    if (node != null) result.node = node;
    return result;
  }

  Rate._();

  factory Rate.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Rate()..mergeFromBuffer(data, registry);
  factory Rate.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Rate()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Rate_Target> _Rate_TargetByTag = {
    10: Rate_Target.track,
    11: Rate_Target.node,
    0: Rate_Target.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Rate',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Rate.$_createMessage)
    ..oo(0, [10, 11])
    ..aI(1, _omitFieldNames ? '' : 'stars', fieldType: $pb.PbFieldType.OU3)
    ..aOM<$0.TrackRef>(2, _omitFieldNames ? '' : 'nowPlaying',
        subBuilder: $0.TrackRef.$_createMessage)
    ..aOM<$0.TrackRef>(10, _omitFieldNames ? '' : 'track',
        subBuilder: $0.TrackRef.$_createMessage)
    ..aOM<BrowseNode>(11, _omitFieldNames ? '' : 'node',
        subBuilder: BrowseNode.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Rate clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Rate copyWith(void Function(Rate) updates) =>
      super.copyWith((message) => updates(message as Rate)) as Rate;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Rate() / Rate.new instead')
  static Rate create() => Rate._();
  static $pb.GeneratedMessage $_createMessage() => Rate._();
  @$core.override
  Rate createEmptyInstance() => Rate._();
  @$core.pragma('dart2js:noInline')
  static Rate getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Rate>(Rate.$_createMessage);
  static Rate? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  Rate_Target whichTarget() => _Rate_TargetByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  void clearTarget() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.int get stars => $_getIZ(0);
  @$pb.TagNumber(1)
  set stars($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasStars() => $_has(0);
  @$pb.TagNumber(1)
  void clearStars() => $_clearField(1);

  /// The caller's now-playing track; the result reports the caller's rating of it after the change.
  @$pb.TagNumber(2)
  $0.TrackRef get nowPlaying => $_getN(1);
  @$pb.TagNumber(2)
  set nowPlaying($0.TrackRef value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasNowPlaying() => $_has(1);
  @$pb.TagNumber(2)
  void clearNowPlaying() => $_clearField(2);
  @$pb.TagNumber(2)
  $0.TrackRef ensureNowPlaying() => $_ensure(1);

  @$pb.TagNumber(10)
  $0.TrackRef get track => $_getN(2);
  @$pb.TagNumber(10)
  set track($0.TrackRef value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasTrack() => $_has(2);
  @$pb.TagNumber(10)
  void clearTrack() => $_clearField(10);
  @$pb.TagNumber(10)
  $0.TrackRef ensureTrack() => $_ensure(2);

  @$pb.TagNumber(11)
  BrowseNode get node => $_getN(3);
  @$pb.TagNumber(11)
  set node(BrowseNode value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasNode() => $_has(3);
  @$pb.TagNumber(11)
  void clearNode() => $_clearField(11);
  @$pb.TagNumber(11)
  BrowseNode ensureNode() => $_ensure(3);
}

class RateResult extends $pb.GeneratedMessage {
  factory RateResult({
    $core.int? tracks,
    $core.int? nowPlayingRating,
  }) {
    final result = RateResult._();
    if (tracks != null) result.tracks = tracks;
    if (nowPlayingRating != null) result.nowPlayingRating = nowPlayingRating;
    return result;
  }

  RateResult._();

  factory RateResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RateResult()..mergeFromBuffer(data, registry);
  factory RateResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RateResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RateResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: RateResult.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'tracks', fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'nowPlayingRating',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RateResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RateResult copyWith(void Function(RateResult) updates) =>
      super.copyWith((message) => updates(message as RateResult)) as RateResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RateResult() / RateResult.new instead')
  static RateResult create() => RateResult._();
  static $pb.GeneratedMessage $_createMessage() => RateResult._();
  @$core.override
  RateResult createEmptyInstance() => RateResult._();
  @$core.pragma('dart2js:noInline')
  static RateResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RateResult>(RateResult.$_createMessage);
  static RateResult? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get tracks => $_getIZ(0);
  @$pb.TagNumber(1)
  set tracks($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTracks() => $_has(0);
  @$pb.TagNumber(1)
  void clearTracks() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get nowPlayingRating => $_getIZ(1);
  @$pb.TagNumber(2)
  set nowPlayingRating($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNowPlayingRating() => $_has(1);
  @$pb.TagNumber(2)
  void clearNowPlayingRating() => $_clearField(2);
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

class ListCharts extends $pb.GeneratedMessage {
  factory ListCharts() => ListCharts._();

  ListCharts._();

  factory ListCharts.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListCharts()..mergeFromBuffer(data, registry);
  factory ListCharts.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListCharts()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListCharts',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ListCharts.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListCharts clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListCharts copyWith(void Function(ListCharts) updates) =>
      super.copyWith((message) => updates(message as ListCharts)) as ListCharts;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListCharts() / ListCharts.new instead')
  static ListCharts create() => ListCharts._();
  static $pb.GeneratedMessage $_createMessage() => ListCharts._();
  @$core.override
  ListCharts createEmptyInstance() => ListCharts._();
  @$core.pragma('dart2js:noInline')
  static ListCharts getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListCharts>(ListCharts.$_createMessage);
  static ListCharts? _defaultInstance;
}

class ListChartsResult extends $pb.GeneratedMessage {
  factory ListChartsResult({
    $core.Iterable<ChartInfo>? charts,
  }) {
    final result = ListChartsResult._();
    if (charts != null) result.charts.addAll(charts);
    return result;
  }

  ListChartsResult._();

  factory ListChartsResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListChartsResult()..mergeFromBuffer(data, registry);
  factory ListChartsResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListChartsResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListChartsResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ListChartsResult.$_createMessage)
    ..pPM<ChartInfo>(1, _omitFieldNames ? '' : 'charts',
        subBuilder: ChartInfo.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListChartsResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListChartsResult copyWith(void Function(ListChartsResult) updates) =>
      super.copyWith((message) => updates(message as ListChartsResult))
          as ListChartsResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListChartsResult() / ListChartsResult.new instead')
  static ListChartsResult create() => ListChartsResult._();
  static $pb.GeneratedMessage $_createMessage() => ListChartsResult._();
  @$core.override
  ListChartsResult createEmptyInstance() => ListChartsResult._();
  @$core.pragma('dart2js:noInline')
  static ListChartsResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ListChartsResult>(
          ListChartsResult.$_createMessage);
  static ListChartsResult? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<ChartInfo> get charts => $_getList(0);
}

/// Drill-down charts (those with a parent) need parent_id (a user id, or a track's library id) or parent_track.
class GetChart extends $pb.GeneratedMessage {
  factory GetChart({
    $core.String? chartId,
    $core.String? parentId,
    $0.TrackRef? parentTrack,
  }) {
    final result = GetChart._();
    if (chartId != null) result.chartId = chartId;
    if (parentId != null) result.parentId = parentId;
    if (parentTrack != null) result.parentTrack = parentTrack;
    return result;
  }

  GetChart._();

  factory GetChart.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetChart()..mergeFromBuffer(data, registry);
  factory GetChart.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetChart()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetChart',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: GetChart.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'chartId')
    ..aOS(2, _omitFieldNames ? '' : 'parentId')
    ..aOM<$0.TrackRef>(3, _omitFieldNames ? '' : 'parentTrack',
        subBuilder: $0.TrackRef.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetChart clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetChart copyWith(void Function(GetChart) updates) =>
      super.copyWith((message) => updates(message as GetChart)) as GetChart;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetChart() / GetChart.new instead')
  static GetChart create() => GetChart._();
  static $pb.GeneratedMessage $_createMessage() => GetChart._();
  @$core.override
  GetChart createEmptyInstance() => GetChart._();
  @$core.pragma('dart2js:noInline')
  static GetChart getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetChart>(GetChart.$_createMessage);
  static GetChart? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get chartId => $_getSZ(0);
  @$pb.TagNumber(1)
  set chartId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasChartId() => $_has(0);
  @$pb.TagNumber(1)
  void clearChartId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get parentId => $_getSZ(1);
  @$pb.TagNumber(2)
  set parentId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasParentId() => $_has(1);
  @$pb.TagNumber(2)
  void clearParentId() => $_clearField(2);

  /// A track parent by its public ref, for callers that only have a queue entry; it overrides parent_id.
  @$pb.TagNumber(3)
  $0.TrackRef get parentTrack => $_getN(2);
  @$pb.TagNumber(3)
  set parentTrack($0.TrackRef value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasParentTrack() => $_has(2);
  @$pb.TagNumber(3)
  void clearParentTrack() => $_clearField(3);
  @$pb.TagNumber(3)
  $0.TrackRef ensureParentTrack() => $_ensure(2);
}

class GetChartResult extends $pb.GeneratedMessage {
  factory GetChartResult({
    ChartInfo? chart,
    $core.String? title,
    $core.Iterable<ChartEntry>? entries,
    $core.String? parentAvatar,
  }) {
    final result = GetChartResult._();
    if (chart != null) result.chart = chart;
    if (title != null) result.title = title;
    if (entries != null) result.entries.addAll(entries);
    if (parentAvatar != null) result.parentAvatar = parentAvatar;
    return result;
  }

  GetChartResult._();

  factory GetChartResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetChartResult()..mergeFromBuffer(data, registry);
  factory GetChartResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetChartResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetChartResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: GetChartResult.$_createMessage)
    ..aOM<ChartInfo>(1, _omitFieldNames ? '' : 'chart',
        subBuilder: ChartInfo.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'title')
    ..pPM<ChartEntry>(3, _omitFieldNames ? '' : 'entries',
        subBuilder: ChartEntry.$_createMessage)
    ..aOS(4, _omitFieldNames ? '' : 'parentAvatar')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetChartResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetChartResult copyWith(void Function(GetChartResult) updates) =>
      super.copyWith((message) => updates(message as GetChartResult))
          as GetChartResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetChartResult() / GetChartResult.new instead')
  static GetChartResult create() => GetChartResult._();
  static $pb.GeneratedMessage $_createMessage() => GetChartResult._();
  @$core.override
  GetChartResult createEmptyInstance() => GetChartResult._();
  @$core.pragma('dart2js:noInline')
  static GetChartResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetChartResult>(
          GetChartResult.$_createMessage);
  static GetChartResult? _defaultInstance;

  @$pb.TagNumber(1)
  ChartInfo get chart => $_getN(0);
  @$pb.TagNumber(1)
  set chart(ChartInfo value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasChart() => $_has(0);
  @$pb.TagNumber(1)
  void clearChart() => $_clearField(1);
  @$pb.TagNumber(1)
  ChartInfo ensureChart() => $_ensure(0);

  /// The chart's name with the parent's name filled in.
  @$pb.TagNumber(2)
  $core.String get title => $_getSZ(1);
  @$pb.TagNumber(2)
  set title($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTitle() => $_has(1);
  @$pb.TagNumber(2)
  void clearTitle() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<ChartEntry> get entries => $_getList(2);

  /// User parents only.
  @$pb.TagNumber(4)
  $core.String get parentAvatar => $_getSZ(3);
  @$pb.TagNumber(4)
  set parentAvatar($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasParentAvatar() => $_has(3);
  @$pb.TagNumber(4)
  void clearParentAvatar() => $_clearField(4);
}

enum GetStats_Target { track, node, userId, notSet }

/// Counts what happened in the joined room to a track, a library album or artist, or a user's requests.
/// Targets nothing has happened to, including remote tracks the server has never seen, count zero.
class GetStats extends $pb.GeneratedMessage {
  factory GetStats({
    $0.TrackRef? track,
    BrowseNode? node,
    $core.String? userId,
  }) {
    final result = GetStats._();
    if (track != null) result.track = track;
    if (node != null) result.node = node;
    if (userId != null) result.userId = userId;
    return result;
  }

  GetStats._();

  factory GetStats.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetStats()..mergeFromBuffer(data, registry);
  factory GetStats.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetStats()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, GetStats_Target> _GetStats_TargetByTag = {
    10: GetStats_Target.track,
    11: GetStats_Target.node,
    12: GetStats_Target.userId,
    0: GetStats_Target.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetStats',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: GetStats.$_createMessage)
    ..oo(0, [10, 11, 12])
    ..aOM<$0.TrackRef>(10, _omitFieldNames ? '' : 'track',
        subBuilder: $0.TrackRef.$_createMessage)
    ..aOM<BrowseNode>(11, _omitFieldNames ? '' : 'node',
        subBuilder: BrowseNode.$_createMessage)
    ..aOS(12, _omitFieldNames ? '' : 'userId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetStats clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetStats copyWith(void Function(GetStats) updates) =>
      super.copyWith((message) => updates(message as GetStats)) as GetStats;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetStats() / GetStats.new instead')
  static GetStats create() => GetStats._();
  static $pb.GeneratedMessage $_createMessage() => GetStats._();
  @$core.override
  GetStats createEmptyInstance() => GetStats._();
  @$core.pragma('dart2js:noInline')
  static GetStats getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GetStats>(GetStats.$_createMessage);
  static GetStats? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  GetStats_Target whichTarget() => _GetStats_TargetByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  void clearTarget() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(10)
  $0.TrackRef get track => $_getN(0);
  @$pb.TagNumber(10)
  set track($0.TrackRef value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasTrack() => $_has(0);
  @$pb.TagNumber(10)
  void clearTrack() => $_clearField(10);
  @$pb.TagNumber(10)
  $0.TrackRef ensureTrack() => $_ensure(0);

  /// ALBUM, or ARTIST with an id: its loose tracks and the tracks of its albums, as browsed.
  @$pb.TagNumber(11)
  BrowseNode get node => $_getN(1);
  @$pb.TagNumber(11)
  set node(BrowseNode value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasNode() => $_has(1);
  @$pb.TagNumber(11)
  void clearNode() => $_clearField(11);
  @$pb.TagNumber(11)
  BrowseNode ensureNode() => $_ensure(1);

  @$pb.TagNumber(12)
  $core.String get userId => $_getSZ(2);
  @$pb.TagNumber(12)
  set userId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(12)
  $core.bool hasUserId() => $_has(2);
  @$pb.TagNumber(12)
  void clearUserId() => $_clearField(12);
}

class GetStatsResult extends $pb.GeneratedMessage {
  factory GetStatsResult({
    $core.int? played,
    $core.int? requested,
    $core.int? skipped,
    $core.int? votedOff,
  }) {
    final result = GetStatsResult._();
    if (played != null) result.played = played;
    if (requested != null) result.requested = requested;
    if (skipped != null) result.skipped = skipped;
    if (votedOff != null) result.votedOff = votedOff;
    return result;
  }

  GetStatsResult._();

  factory GetStatsResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetStatsResult()..mergeFromBuffer(data, registry);
  factory GetStatsResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetStatsResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetStatsResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: GetStatsResult.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'played', fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'requested', fieldType: $pb.PbFieldType.OU3)
    ..aI(3, _omitFieldNames ? '' : 'skipped', fieldType: $pb.PbFieldType.OU3)
    ..aI(4, _omitFieldNames ? '' : 'votedOff', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetStatsResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetStatsResult copyWith(void Function(GetStatsResult) updates) =>
      super.copyWith((message) => updates(message as GetStatsResult))
          as GetStatsResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetStatsResult() / GetStatsResult.new instead')
  static GetStatsResult create() => GetStatsResult._();
  static $pb.GeneratedMessage $_createMessage() => GetStatsResult._();
  @$core.override
  GetStatsResult createEmptyInstance() => GetStatsResult._();
  @$core.pragma('dart2js:noInline')
  static GetStatsResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetStatsResult>(
          GetStatsResult.$_createMessage);
  static GetStatsResult? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get played => $_getIZ(0);
  @$pb.TagNumber(1)
  set played($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPlayed() => $_has(0);
  @$pb.TagNumber(1)
  void clearPlayed() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get requested => $_getIZ(1);
  @$pb.TagNumber(2)
  set requested($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRequested() => $_has(1);
  @$pb.TagNumber(2)
  void clearRequested() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get skipped => $_getIZ(2);
  @$pb.TagNumber(3)
  set skipped($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSkipped() => $_has(2);
  @$pb.TagNumber(3)
  void clearSkipped() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get votedOff => $_getIZ(3);
  @$pb.TagNumber(4)
  set votedOff($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasVotedOff() => $_has(3);
  @$pb.TagNumber(4)
  void clearVotedOff() => $_clearField(4);
}

/// An unspecified parent marks a top-level chart. An entry opens each drill_to chart with itself as the parent.
class ChartInfo extends $pb.GeneratedMessage {
  factory ChartInfo({
    $core.String? id,
    $core.String? name,
    ChartEntity? entity,
    ChartEntity? parent,
    $core.Iterable<$core.String>? drillTo,
  }) {
    final result = ChartInfo._();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (entity != null) result.entity = entity;
    if (parent != null) result.parent = parent;
    if (drillTo != null) result.drillTo.addAll(drillTo);
    return result;
  }

  ChartInfo._();

  factory ChartInfo.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ChartInfo()..mergeFromBuffer(data, registry);
  factory ChartInfo.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ChartInfo()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ChartInfo',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ChartInfo.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aE<ChartEntity>(3, _omitFieldNames ? '' : 'entity',
        enumValues: ChartEntity.values)
    ..aE<ChartEntity>(4, _omitFieldNames ? '' : 'parent',
        enumValues: ChartEntity.values)
    ..pPS(5, _omitFieldNames ? '' : 'drillTo')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChartInfo clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChartInfo copyWith(void Function(ChartInfo) updates) =>
      super.copyWith((message) => updates(message as ChartInfo)) as ChartInfo;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ChartInfo() / ChartInfo.new instead')
  static ChartInfo create() => ChartInfo._();
  static $pb.GeneratedMessage $_createMessage() => ChartInfo._();
  @$core.override
  ChartInfo createEmptyInstance() => ChartInfo._();
  @$core.pragma('dart2js:noInline')
  static ChartInfo getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ChartInfo>(ChartInfo.$_createMessage);
  static ChartInfo? _defaultInstance;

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
  ChartEntity get entity => $_getN(2);
  @$pb.TagNumber(3)
  set entity(ChartEntity value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasEntity() => $_has(2);
  @$pb.TagNumber(3)
  void clearEntity() => $_clearField(3);

  @$pb.TagNumber(4)
  ChartEntity get parent => $_getN(3);
  @$pb.TagNumber(4)
  set parent(ChartEntity value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasParent() => $_has(3);
  @$pb.TagNumber(4)
  void clearParent() => $_clearField(4);

  @$pb.TagNumber(5)
  $pb.PbList<$core.String> get drillTo => $_getList(4);
}

/// Equal values share a rank. id is the user id, or the library id of a track, album or artist.
class ChartEntry extends $pb.GeneratedMessage {
  factory ChartEntry({
    $core.int? rank,
    $core.String? id,
    $core.String? name,
    $core.String? detail,
    $core.String? caption,
    $core.double? value,
    $0.TrackRef? track,
    $core.String? avatar,
    $0.Track? trackInfo,
  }) {
    final result = ChartEntry._();
    if (rank != null) result.rank = rank;
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (detail != null) result.detail = detail;
    if (caption != null) result.caption = caption;
    if (value != null) result.value = value;
    if (track != null) result.track = track;
    if (avatar != null) result.avatar = avatar;
    if (trackInfo != null) result.trackInfo = trackInfo;
    return result;
  }

  ChartEntry._();

  factory ChartEntry.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ChartEntry()..mergeFromBuffer(data, registry);
  factory ChartEntry.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ChartEntry()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ChartEntry',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ChartEntry.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'rank', fieldType: $pb.PbFieldType.OU3)
    ..aOS(2, _omitFieldNames ? '' : 'id')
    ..aOS(3, _omitFieldNames ? '' : 'name')
    ..aOS(4, _omitFieldNames ? '' : 'detail')
    ..aOS(5, _omitFieldNames ? '' : 'caption')
    ..aD(6, _omitFieldNames ? '' : 'value')
    ..aOM<$0.TrackRef>(7, _omitFieldNames ? '' : 'track',
        subBuilder: $0.TrackRef.$_createMessage)
    ..aOS(8, _omitFieldNames ? '' : 'avatar')
    ..aOM<$0.Track>(9, _omitFieldNames ? '' : 'trackInfo',
        subBuilder: $0.Track.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChartEntry clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ChartEntry copyWith(void Function(ChartEntry) updates) =>
      super.copyWith((message) => updates(message as ChartEntry)) as ChartEntry;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ChartEntry() / ChartEntry.new instead')
  static ChartEntry create() => ChartEntry._();
  static $pb.GeneratedMessage $_createMessage() => ChartEntry._();
  @$core.override
  ChartEntry createEmptyInstance() => ChartEntry._();
  @$core.pragma('dart2js:noInline')
  static ChartEntry getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ChartEntry>(ChartEntry.$_createMessage);
  static ChartEntry? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get rank => $_getIZ(0);
  @$pb.TagNumber(1)
  set rank($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRank() => $_has(0);
  @$pb.TagNumber(1)
  void clearRank() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get id => $_getSZ(1);
  @$pb.TagNumber(2)
  set id($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasId() => $_has(1);
  @$pb.TagNumber(2)
  void clearId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get name => $_getSZ(2);
  @$pb.TagNumber(3)
  set name($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasName() => $_has(2);
  @$pb.TagNumber(3)
  void clearName() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get detail => $_getSZ(3);
  @$pb.TagNumber(4)
  set detail($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasDetail() => $_has(3);
  @$pb.TagNumber(4)
  void clearDetail() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get caption => $_getSZ(4);
  @$pb.TagNumber(5)
  set caption($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasCaption() => $_has(4);
  @$pb.TagNumber(5)
  void clearCaption() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.double get value => $_getN(5);
  @$pb.TagNumber(6)
  set value($core.double value) => $_setDouble(5, value);
  @$pb.TagNumber(6)
  $core.bool hasValue() => $_has(5);
  @$pb.TagNumber(6)
  void clearValue() => $_clearField(6);

  @$pb.TagNumber(7)
  $0.TrackRef get track => $_getN(6);
  @$pb.TagNumber(7)
  set track($0.TrackRef value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasTrack() => $_has(6);
  @$pb.TagNumber(7)
  void clearTrack() => $_clearField(7);
  @$pb.TagNumber(7)
  $0.TrackRef ensureTrack() => $_ensure(6);

  /// User charts only; empty when the user has no avatar.
  @$pb.TagNumber(8)
  $core.String get avatar => $_getSZ(7);
  @$pb.TagNumber(8)
  set avatar($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasAvatar() => $_has(7);
  @$pb.TagNumber(8)
  void clearAvatar() => $_clearField(8);

  /// Track charts only.
  @$pb.TagNumber(9)
  $0.Track get trackInfo => $_getN(8);
  @$pb.TagNumber(9)
  set trackInfo($0.Track value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasTrackInfo() => $_has(8);
  @$pb.TagNumber(9)
  void clearTrackInfo() => $_clearField(9);
  @$pb.TagNumber(9)
  $0.Track ensureTrackInfo() => $_ensure(8);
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

class SetTransport extends $pb.GeneratedMessage {
  factory SetTransport({
    $core.bool? paused,
  }) {
    final result = SetTransport._();
    if (paused != null) result.paused = paused;
    return result;
  }

  SetTransport._();

  factory SetTransport.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTransport()..mergeFromBuffer(data, registry);
  factory SetTransport.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTransport()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetTransport',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetTransport.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'paused')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTransport clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTransport copyWith(void Function(SetTransport) updates) =>
      super.copyWith((message) => updates(message as SetTransport))
          as SetTransport;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SetTransport() / SetTransport.new instead')
  static SetTransport create() => SetTransport._();
  static $pb.GeneratedMessage $_createMessage() => SetTransport._();
  @$core.override
  SetTransport createEmptyInstance() => SetTransport._();
  @$core.pragma('dart2js:noInline')
  static SetTransport getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SetTransport>(
          SetTransport.$_createMessage);
  static SetTransport? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get paused => $_getBF(0);
  @$pb.TagNumber(1)
  set paused($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPaused() => $_has(0);
  @$pb.TagNumber(1)
  void clearPaused() => $_clearField(1);
}

/// volume: 0 to 100.
class SetVolume extends $pb.GeneratedMessage {
  factory SetVolume({
    $core.int? volume,
  }) {
    final result = SetVolume._();
    if (volume != null) result.volume = volume;
    return result;
  }

  SetVolume._();

  factory SetVolume.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetVolume()..mergeFromBuffer(data, registry);
  factory SetVolume.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetVolume()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetVolume',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetVolume.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'volume', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetVolume clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetVolume copyWith(void Function(SetVolume) updates) =>
      super.copyWith((message) => updates(message as SetVolume)) as SetVolume;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SetVolume() / SetVolume.new instead')
  static SetVolume create() => SetVolume._();
  static $pb.GeneratedMessage $_createMessage() => SetVolume._();
  @$core.override
  SetVolume createEmptyInstance() => SetVolume._();
  @$core.pragma('dart2js:noInline')
  static SetVolume getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetVolume>(SetVolume.$_createMessage);
  static SetVolume? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get volume => $_getIZ(0);
  @$pb.TagNumber(1)
  set volume($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasVolume() => $_has(0);
  @$pb.TagNumber(1)
  void clearVolume() => $_clearField(1);
}

/// Unset until_unix_ms: permanent. Banning again replaces the expiry.
class Ban extends $pb.GeneratedMessage {
  factory Ban({
    $0.BanTarget? target,
    $fixnum.Int64? untilUnixMs,
    $core.bool? untilRoomMidnight,
  }) {
    final result = Ban._();
    if (target != null) result.target = target;
    if (untilUnixMs != null) result.untilUnixMs = untilUnixMs;
    if (untilRoomMidnight != null) result.untilRoomMidnight = untilRoomMidnight;
    return result;
  }

  Ban._();

  factory Ban.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Ban()..mergeFromBuffer(data, registry);
  factory Ban.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Ban()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Ban',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Ban.$_createMessage)
    ..aOM<$0.BanTarget>(1, _omitFieldNames ? '' : 'target',
        subBuilder: $0.BanTarget.$_createMessage)
    ..aInt64(2, _omitFieldNames ? '' : 'untilUnixMs')
    ..aOB(3, _omitFieldNames ? '' : 'untilRoomMidnight')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Ban clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Ban copyWith(void Function(Ban) updates) =>
      super.copyWith((message) => updates(message as Ban)) as Ban;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Ban() / Ban.new instead')
  static Ban create() => Ban._();
  static $pb.GeneratedMessage $_createMessage() => Ban._();
  @$core.override
  Ban createEmptyInstance() => Ban._();
  @$core.pragma('dart2js:noInline')
  static Ban getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Ban>(Ban.$_createMessage);
  static Ban? _defaultInstance;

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
  $fixnum.Int64 get untilUnixMs => $_getI64(1);
  @$pb.TagNumber(2)
  set untilUnixMs($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUntilUnixMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearUntilUnixMs() => $_clearField(2);

  /// Ends the ban at the next midnight in the room's time zone; overrides until_unix_ms.
  @$pb.TagNumber(3)
  $core.bool get untilRoomMidnight => $_getBF(2);
  @$pb.TagNumber(3)
  set untilRoomMidnight($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUntilRoomMidnight() => $_has(2);
  @$pb.TagNumber(3)
  void clearUntilRoomMidnight() => $_clearField(3);
}

class Unban extends $pb.GeneratedMessage {
  factory Unban({
    $0.BanTarget? target,
  }) {
    final result = Unban._();
    if (target != null) result.target = target;
    return result;
  }

  Unban._();

  factory Unban.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Unban()..mergeFromBuffer(data, registry);
  factory Unban.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Unban()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Unban',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Unban.$_createMessage)
    ..aOM<$0.BanTarget>(1, _omitFieldNames ? '' : 'target',
        subBuilder: $0.BanTarget.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Unban clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Unban copyWith(void Function(Unban) updates) =>
      super.copyWith((message) => updates(message as Unban)) as Unban;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Unban() / Unban.new instead')
  static Unban create() => Unban._();
  static $pb.GeneratedMessage $_createMessage() => Unban._();
  @$core.override
  Unban createEmptyInstance() => Unban._();
  @$core.pragma('dart2js:noInline')
  static Unban getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Unban>(Unban.$_createMessage);
  static Unban? _defaultInstance;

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
}

enum SetPolicy_Scope { roomDefault, role, userId, notSet }

enum SetPolicy_Change { spec, legacy, clear_22, notSet }

/// Sets or clears the quota policy for one permission: request_track, request_album, vote or skip.
/// legacy: the legacy policy syntax, e.g. "Mon-Fri;08:00-17:30;allow,2,60|;;disallow".
class SetPolicy extends $pb.GeneratedMessage {
  factory SetPolicy({
    $core.String? permission,
    $core.bool? roomDefault,
    $core.String? role,
    $core.String? userId,
    $0.PolicySpec? spec,
    $core.String? legacy,
    $core.bool? clear_22,
  }) {
    final result = SetPolicy._();
    if (permission != null) result.permission = permission;
    if (roomDefault != null) result.roomDefault = roomDefault;
    if (role != null) result.role = role;
    if (userId != null) result.userId = userId;
    if (spec != null) result.spec = spec;
    if (legacy != null) result.legacy = legacy;
    if (clear_22 != null) result.clear_22 = clear_22;
    return result;
  }

  SetPolicy._();

  factory SetPolicy.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetPolicy()..mergeFromBuffer(data, registry);
  factory SetPolicy.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetPolicy()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, SetPolicy_Scope> _SetPolicy_ScopeByTag = {
    10: SetPolicy_Scope.roomDefault,
    11: SetPolicy_Scope.role,
    12: SetPolicy_Scope.userId,
    0: SetPolicy_Scope.notSet
  };
  static const $core.Map<$core.int, SetPolicy_Change> _SetPolicy_ChangeByTag = {
    20: SetPolicy_Change.spec,
    21: SetPolicy_Change.legacy,
    22: SetPolicy_Change.clear_22,
    0: SetPolicy_Change.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetPolicy',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetPolicy.$_createMessage)
    ..oo(0, [10, 11, 12])
    ..oo(1, [20, 21, 22])
    ..aOS(1, _omitFieldNames ? '' : 'permission')
    ..aOB(10, _omitFieldNames ? '' : 'roomDefault')
    ..aOS(11, _omitFieldNames ? '' : 'role')
    ..aOS(12, _omitFieldNames ? '' : 'userId')
    ..aOM<$0.PolicySpec>(20, _omitFieldNames ? '' : 'spec',
        subBuilder: $0.PolicySpec.$_createMessage)
    ..aOS(21, _omitFieldNames ? '' : 'legacy')
    ..aOB(22, _omitFieldNames ? '' : 'clear')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetPolicy clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetPolicy copyWith(void Function(SetPolicy) updates) =>
      super.copyWith((message) => updates(message as SetPolicy)) as SetPolicy;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SetPolicy() / SetPolicy.new instead')
  static SetPolicy create() => SetPolicy._();
  static $pb.GeneratedMessage $_createMessage() => SetPolicy._();
  @$core.override
  SetPolicy createEmptyInstance() => SetPolicy._();
  @$core.pragma('dart2js:noInline')
  static SetPolicy getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetPolicy>(SetPolicy.$_createMessage);
  static SetPolicy? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  SetPolicy_Scope whichScope() => _SetPolicy_ScopeByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  void clearScope() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(20)
  @$pb.TagNumber(21)
  @$pb.TagNumber(22)
  SetPolicy_Change whichChange() => _SetPolicy_ChangeByTag[$_whichOneof(1)]!;
  @$pb.TagNumber(20)
  @$pb.TagNumber(21)
  @$pb.TagNumber(22)
  void clearChange() => $_clearField($_whichOneof(1));

  @$pb.TagNumber(1)
  $core.String get permission => $_getSZ(0);
  @$pb.TagNumber(1)
  set permission($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPermission() => $_has(0);
  @$pb.TagNumber(1)
  void clearPermission() => $_clearField(1);

  @$pb.TagNumber(10)
  $core.bool get roomDefault => $_getBF(1);
  @$pb.TagNumber(10)
  set roomDefault($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(10)
  $core.bool hasRoomDefault() => $_has(1);
  @$pb.TagNumber(10)
  void clearRoomDefault() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.String get role => $_getSZ(2);
  @$pb.TagNumber(11)
  set role($core.String value) => $_setString(2, value);
  @$pb.TagNumber(11)
  $core.bool hasRole() => $_has(2);
  @$pb.TagNumber(11)
  void clearRole() => $_clearField(11);

  @$pb.TagNumber(12)
  $core.String get userId => $_getSZ(3);
  @$pb.TagNumber(12)
  set userId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(12)
  $core.bool hasUserId() => $_has(3);
  @$pb.TagNumber(12)
  void clearUserId() => $_clearField(12);

  @$pb.TagNumber(20)
  $0.PolicySpec get spec => $_getN(4);
  @$pb.TagNumber(20)
  set spec($0.PolicySpec value) => $_setField(20, value);
  @$pb.TagNumber(20)
  $core.bool hasSpec() => $_has(4);
  @$pb.TagNumber(20)
  void clearSpec() => $_clearField(20);
  @$pb.TagNumber(20)
  $0.PolicySpec ensureSpec() => $_ensure(4);

  @$pb.TagNumber(21)
  $core.String get legacy => $_getSZ(5);
  @$pb.TagNumber(21)
  set legacy($core.String value) => $_setString(5, value);
  @$pb.TagNumber(21)
  $core.bool hasLegacy() => $_has(5);
  @$pb.TagNumber(21)
  void clearLegacy() => $_clearField(21);

  @$pb.TagNumber(22)
  $core.bool get clear_22 => $_getBF(6);
  @$pb.TagNumber(22)
  set clear_22($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(22)
  $core.bool hasClear_22() => $_has(6);
  @$pb.TagNumber(22)
  void clearClear_22() => $_clearField(22);
}

/// Needs manage_room. preview_user_id also evaluates that person's saved policies now.
class GetPolicies extends $pb.GeneratedMessage {
  factory GetPolicies({
    $core.String? previewUserId,
  }) {
    final result = GetPolicies._();
    if (previewUserId != null) result.previewUserId = previewUserId;
    return result;
  }

  GetPolicies._();

  factory GetPolicies.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetPolicies()..mergeFromBuffer(data, registry);
  factory GetPolicies.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetPolicies()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetPolicies',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: GetPolicies.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'previewUserId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetPolicies clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetPolicies copyWith(void Function(GetPolicies) updates) =>
      super.copyWith((message) => updates(message as GetPolicies))
          as GetPolicies;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetPolicies() / GetPolicies.new instead')
  static GetPolicies create() => GetPolicies._();
  static $pb.GeneratedMessage $_createMessage() => GetPolicies._();
  @$core.override
  GetPolicies createEmptyInstance() => GetPolicies._();
  @$core.pragma('dart2js:noInline')
  static GetPolicies getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetPolicies>(
          GetPolicies.$_createMessage);
  static GetPolicies? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get previewUserId => $_getSZ(0);
  @$pb.TagNumber(1)
  set previewUserId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPreviewUserId() => $_has(0);
  @$pb.TagNumber(1)
  void clearPreviewUserId() => $_clearField(1);
}

/// Answered as soon as the server reads it, ahead of any queued commands.
class Ping extends $pb.GeneratedMessage {
  factory Ping() => Ping._();

  Ping._();

  factory Ping.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Ping()..mergeFromBuffer(data, registry);
  factory Ping.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Ping()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Ping',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Ping.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Ping clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Ping copyWith(void Function(Ping) updates) =>
      super.copyWith((message) => updates(message as Ping)) as Ping;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Ping() / Ping.new instead')
  static Ping create() => Ping._();
  static $pb.GeneratedMessage $_createMessage() => Ping._();
  @$core.override
  Ping createEmptyInstance() => Ping._();
  @$core.pragma('dart2js:noInline')
  static Ping getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Ping>(Ping.$_createMessage);
  static Ping? _defaultInstance;
}

class PingResult extends $pb.GeneratedMessage {
  factory PingResult() => PingResult._();

  PingResult._();

  factory PingResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PingResult()..mergeFromBuffer(data, registry);
  factory PingResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PingResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PingResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PingResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PingResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PingResult copyWith(void Function(PingResult) updates) =>
      super.copyWith((message) => updates(message as PingResult)) as PingResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PingResult() / PingResult.new instead')
  static PingResult create() => PingResult._();
  static $pb.GeneratedMessage $_createMessage() => PingResult._();
  @$core.override
  PingResult createEmptyInstance() => PingResult._();
  @$core.pragma('dart2js:noInline')
  static PingResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PingResult>(PingResult.$_createMessage);
  static PingResult? _defaultInstance;
}

/// time_zone and now_local as in ListRoomEventsResult.
class GetPoliciesResult extends $pb.GeneratedMessage {
  factory GetPoliciesResult({
    $core.Iterable<ScopedPolicy>? policies,
    $core.String? timeZone,
    $core.String? nowLocal,
    PolicyPreview? preview,
  }) {
    final result = GetPoliciesResult._();
    if (policies != null) result.policies.addAll(policies);
    if (timeZone != null) result.timeZone = timeZone;
    if (nowLocal != null) result.nowLocal = nowLocal;
    if (preview != null) result.preview = preview;
    return result;
  }

  GetPoliciesResult._();

  factory GetPoliciesResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetPoliciesResult()..mergeFromBuffer(data, registry);
  factory GetPoliciesResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetPoliciesResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetPoliciesResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: GetPoliciesResult.$_createMessage)
    ..pPM<ScopedPolicy>(1, _omitFieldNames ? '' : 'policies',
        subBuilder: ScopedPolicy.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'timeZone')
    ..aOS(3, _omitFieldNames ? '' : 'nowLocal')
    ..aOM<PolicyPreview>(4, _omitFieldNames ? '' : 'preview',
        subBuilder: PolicyPreview.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetPoliciesResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetPoliciesResult copyWith(void Function(GetPoliciesResult) updates) =>
      super.copyWith((message) => updates(message as GetPoliciesResult))
          as GetPoliciesResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetPoliciesResult() / GetPoliciesResult.new instead')
  static GetPoliciesResult create() => GetPoliciesResult._();
  static $pb.GeneratedMessage $_createMessage() => GetPoliciesResult._();
  @$core.override
  GetPoliciesResult createEmptyInstance() => GetPoliciesResult._();
  @$core.pragma('dart2js:noInline')
  static GetPoliciesResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetPoliciesResult>(
          GetPoliciesResult.$_createMessage);
  static GetPoliciesResult? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<ScopedPolicy> get policies => $_getList(0);

  @$pb.TagNumber(2)
  $core.String get timeZone => $_getSZ(1);
  @$pb.TagNumber(2)
  set timeZone($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTimeZone() => $_has(1);
  @$pb.TagNumber(2)
  void clearTimeZone() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get nowLocal => $_getSZ(2);
  @$pb.TagNumber(3)
  set nowLocal($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNowLocal() => $_has(2);
  @$pb.TagNumber(3)
  void clearNowLocal() => $_clearField(3);

  @$pb.TagNumber(4)
  PolicyPreview get preview => $_getN(3);
  @$pb.TagNumber(4)
  set preview(PolicyPreview value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasPreview() => $_has(3);
  @$pb.TagNumber(4)
  void clearPreview() => $_clearField(4);
  @$pb.TagNumber(4)
  PolicyPreview ensurePreview() => $_ensure(3);
}

enum ScopedPolicy_Scope { roomDefault, role, userId, notSet }

class ScopedPolicy extends $pb.GeneratedMessage {
  factory ScopedPolicy({
    $core.String? permission,
    $0.PolicySpec? spec,
    $core.bool? roomDefault,
    $core.String? role,
    $core.String? userId,
  }) {
    final result = ScopedPolicy._();
    if (permission != null) result.permission = permission;
    if (spec != null) result.spec = spec;
    if (roomDefault != null) result.roomDefault = roomDefault;
    if (role != null) result.role = role;
    if (userId != null) result.userId = userId;
    return result;
  }

  ScopedPolicy._();

  factory ScopedPolicy.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ScopedPolicy()..mergeFromBuffer(data, registry);
  factory ScopedPolicy.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ScopedPolicy()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ScopedPolicy_Scope>
      _ScopedPolicy_ScopeByTag = {
    10: ScopedPolicy_Scope.roomDefault,
    11: ScopedPolicy_Scope.role,
    12: ScopedPolicy_Scope.userId,
    0: ScopedPolicy_Scope.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ScopedPolicy',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ScopedPolicy.$_createMessage)
    ..oo(0, [10, 11, 12])
    ..aOS(1, _omitFieldNames ? '' : 'permission')
    ..aOM<$0.PolicySpec>(2, _omitFieldNames ? '' : 'spec',
        subBuilder: $0.PolicySpec.$_createMessage)
    ..aOB(10, _omitFieldNames ? '' : 'roomDefault')
    ..aOS(11, _omitFieldNames ? '' : 'role')
    ..aOS(12, _omitFieldNames ? '' : 'userId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ScopedPolicy clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ScopedPolicy copyWith(void Function(ScopedPolicy) updates) =>
      super.copyWith((message) => updates(message as ScopedPolicy))
          as ScopedPolicy;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ScopedPolicy() / ScopedPolicy.new instead')
  static ScopedPolicy create() => ScopedPolicy._();
  static $pb.GeneratedMessage $_createMessage() => ScopedPolicy._();
  @$core.override
  ScopedPolicy createEmptyInstance() => ScopedPolicy._();
  @$core.pragma('dart2js:noInline')
  static ScopedPolicy getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ScopedPolicy>(
          ScopedPolicy.$_createMessage);
  static ScopedPolicy? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  ScopedPolicy_Scope whichScope() => _ScopedPolicy_ScopeByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  void clearScope() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.String get permission => $_getSZ(0);
  @$pb.TagNumber(1)
  set permission($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPermission() => $_has(0);
  @$pb.TagNumber(1)
  void clearPermission() => $_clearField(1);

  @$pb.TagNumber(2)
  $0.PolicySpec get spec => $_getN(1);
  @$pb.TagNumber(2)
  set spec($0.PolicySpec value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSpec() => $_has(1);
  @$pb.TagNumber(2)
  void clearSpec() => $_clearField(2);
  @$pb.TagNumber(2)
  $0.PolicySpec ensureSpec() => $_ensure(1);

  @$pb.TagNumber(10)
  $core.bool get roomDefault => $_getBF(2);
  @$pb.TagNumber(10)
  set roomDefault($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(10)
  $core.bool hasRoomDefault() => $_has(2);
  @$pb.TagNumber(10)
  void clearRoomDefault() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.String get role => $_getSZ(3);
  @$pb.TagNumber(11)
  set role($core.String value) => $_setString(3, value);
  @$pb.TagNumber(11)
  $core.bool hasRole() => $_has(3);
  @$pb.TagNumber(11)
  void clearRole() => $_clearField(11);

  @$pb.TagNumber(12)
  $core.String get userId => $_getSZ(4);
  @$pb.TagNumber(12)
  set userId($core.String value) => $_setString(4, value);
  @$pb.TagNumber(12)
  $core.bool hasUserId() => $_has(4);
  @$pb.TagNumber(12)
  void clearUserId() => $_clearField(12);
}

/// sources, in window order: "user", "role" or "room" for the level that decided, or "" without the permission.
class PolicyPreview extends $pb.GeneratedMessage {
  factory PolicyPreview({
    $core.String? role,
    $1.PolicyWindow? window,
    $core.Iterable<$core.String>? sources,
  }) {
    final result = PolicyPreview._();
    if (role != null) result.role = role;
    if (window != null) result.window = window;
    if (sources != null) result.sources.addAll(sources);
    return result;
  }

  PolicyPreview._();

  factory PolicyPreview.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PolicyPreview()..mergeFromBuffer(data, registry);
  factory PolicyPreview.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PolicyPreview()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PolicyPreview',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PolicyPreview.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'role')
    ..aOM<$1.PolicyWindow>(2, _omitFieldNames ? '' : 'window',
        subBuilder: $1.PolicyWindow.$_createMessage)
    ..pPS(3, _omitFieldNames ? '' : 'sources')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PolicyPreview clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PolicyPreview copyWith(void Function(PolicyPreview) updates) =>
      super.copyWith((message) => updates(message as PolicyPreview))
          as PolicyPreview;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PolicyPreview() / PolicyPreview.new instead')
  static PolicyPreview create() => PolicyPreview._();
  static $pb.GeneratedMessage $_createMessage() => PolicyPreview._();
  @$core.override
  PolicyPreview createEmptyInstance() => PolicyPreview._();
  @$core.pragma('dart2js:noInline')
  static PolicyPreview getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PolicyPreview>(
          PolicyPreview.$_createMessage);
  static PolicyPreview? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get role => $_getSZ(0);
  @$pb.TagNumber(1)
  set role($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRole() => $_has(0);
  @$pb.TagNumber(1)
  void clearRole() => $_clearField(1);

  @$pb.TagNumber(2)
  $1.PolicyWindow get window => $_getN(1);
  @$pb.TagNumber(2)
  set window($1.PolicyWindow value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasWindow() => $_has(1);
  @$pb.TagNumber(2)
  void clearWindow() => $_clearField(2);
  @$pb.TagNumber(2)
  $1.PolicyWindow ensureWindow() => $_ensure(1);

  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get sources => $_getList(2);
}

/// Empty time_zone: the server's local zone.
class SetRoomTimeZone extends $pb.GeneratedMessage {
  factory SetRoomTimeZone({
    $core.String? timeZone,
  }) {
    final result = SetRoomTimeZone._();
    if (timeZone != null) result.timeZone = timeZone;
    return result;
  }

  SetRoomTimeZone._();

  factory SetRoomTimeZone.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetRoomTimeZone()..mergeFromBuffer(data, registry);
  factory SetRoomTimeZone.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetRoomTimeZone()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetRoomTimeZone',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetRoomTimeZone.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'timeZone')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetRoomTimeZone clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetRoomTimeZone copyWith(void Function(SetRoomTimeZone) updates) =>
      super.copyWith((message) => updates(message as SetRoomTimeZone))
          as SetRoomTimeZone;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SetRoomTimeZone() / SetRoomTimeZone.new instead')
  static SetRoomTimeZone create() => SetRoomTimeZone._();
  static $pb.GeneratedMessage $_createMessage() => SetRoomTimeZone._();
  @$core.override
  SetRoomTimeZone createEmptyInstance() => SetRoomTimeZone._();
  @$core.pragma('dart2js:noInline')
  static SetRoomTimeZone getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SetRoomTimeZone>(
          SetRoomTimeZone.$_createMessage);
  static SetRoomTimeZone? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get timeZone => $_getSZ(0);
  @$pb.TagNumber(1)
  set timeZone($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTimeZone() => $_has(0);
  @$pb.TagNumber(1)
  void clearTimeZone() => $_clearField(1);
}

enum Result_Outcome {
  error,
  joinRoom,
  request,
  search,
  skip,
  vote,
  setTransport,
  setVolume,
  ban,
  unban,
  setPolicy,
  setRoomTimeZone,
  updateRoomTheme,
  browse,
  putRoomEvent,
  deleteRoomEvent,
  listRoomEvents,
  setTrackSeasons,
  rate,
  listCharts,
  getChart,
  clearDedication,
  getStats,
  listTags,
  createTag,
  applyTags,
  tagSummary,
  renameTag,
  deleteTag,
  setTagSeasonal,
  getRoomTagFilter,
  setRoomTagFilter,
  getPolicies,
  ping,
  listSavedThemes,
  saveTheme,
  renameSavedTheme,
  deleteSavedTheme,
  notSet
}

class Result extends $pb.GeneratedMessage {
  factory Result({
    $core.String? commandId,
    Error? error,
    JoinRoomResult? joinRoom,
    RequestResult? request,
    SearchResult? search,
    SkipResult? skip,
    VoteResult? vote,
    SetTransportResult? setTransport,
    SetVolumeResult? setVolume,
    BanResult? ban,
    UnbanResult? unban,
    SetPolicyResult? setPolicy,
    SetRoomTimeZoneResult? setRoomTimeZone,
    UpdateRoomThemeResult? updateRoomTheme,
    BrowseResult? browse,
    PutRoomEventResult? putRoomEvent,
    DeleteRoomEventResult? deleteRoomEvent,
    ListRoomEventsResult? listRoomEvents,
    SetTrackSeasonsResult? setTrackSeasons,
    RateResult? rate,
    ListChartsResult? listCharts,
    GetChartResult? getChart,
    ClearDedicationResult? clearDedication,
    GetStatsResult? getStats,
    ListTagsResult? listTags,
    CreateTagResult? createTag,
    ApplyTagsResult? applyTags,
    TagSummaryResult? tagSummary,
    RenameTagResult? renameTag,
    DeleteTagResult? deleteTag,
    SetTagSeasonalResult? setTagSeasonal,
    RoomTagFilterResult? getRoomTagFilter,
    RoomTagFilterResult? setRoomTagFilter,
    GetPoliciesResult? getPolicies,
    PingResult? ping,
    ListSavedThemesResult? listSavedThemes,
    SaveThemeResult? saveTheme,
    RenameSavedThemeResult? renameSavedTheme,
    DeleteSavedThemeResult? deleteSavedTheme,
  }) {
    final result = Result._();
    if (commandId != null) result.commandId = commandId;
    if (error != null) result.error = error;
    if (joinRoom != null) result.joinRoom = joinRoom;
    if (request != null) result.request = request;
    if (search != null) result.search = search;
    if (skip != null) result.skip = skip;
    if (vote != null) result.vote = vote;
    if (setTransport != null) result.setTransport = setTransport;
    if (setVolume != null) result.setVolume = setVolume;
    if (ban != null) result.ban = ban;
    if (unban != null) result.unban = unban;
    if (setPolicy != null) result.setPolicy = setPolicy;
    if (setRoomTimeZone != null) result.setRoomTimeZone = setRoomTimeZone;
    if (updateRoomTheme != null) result.updateRoomTheme = updateRoomTheme;
    if (browse != null) result.browse = browse;
    if (putRoomEvent != null) result.putRoomEvent = putRoomEvent;
    if (deleteRoomEvent != null) result.deleteRoomEvent = deleteRoomEvent;
    if (listRoomEvents != null) result.listRoomEvents = listRoomEvents;
    if (setTrackSeasons != null) result.setTrackSeasons = setTrackSeasons;
    if (rate != null) result.rate = rate;
    if (listCharts != null) result.listCharts = listCharts;
    if (getChart != null) result.getChart = getChart;
    if (clearDedication != null) result.clearDedication = clearDedication;
    if (getStats != null) result.getStats = getStats;
    if (listTags != null) result.listTags = listTags;
    if (createTag != null) result.createTag = createTag;
    if (applyTags != null) result.applyTags = applyTags;
    if (tagSummary != null) result.tagSummary = tagSummary;
    if (renameTag != null) result.renameTag = renameTag;
    if (deleteTag != null) result.deleteTag = deleteTag;
    if (setTagSeasonal != null) result.setTagSeasonal = setTagSeasonal;
    if (getRoomTagFilter != null) result.getRoomTagFilter = getRoomTagFilter;
    if (setRoomTagFilter != null) result.setRoomTagFilter = setRoomTagFilter;
    if (getPolicies != null) result.getPolicies = getPolicies;
    if (ping != null) result.ping = ping;
    if (listSavedThemes != null) result.listSavedThemes = listSavedThemes;
    if (saveTheme != null) result.saveTheme = saveTheme;
    if (renameSavedTheme != null) result.renameSavedTheme = renameSavedTheme;
    if (deleteSavedTheme != null) result.deleteSavedTheme = deleteSavedTheme;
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
    16: Result_Outcome.setTransport,
    17: Result_Outcome.setVolume,
    18: Result_Outcome.ban,
    19: Result_Outcome.unban,
    20: Result_Outcome.setPolicy,
    21: Result_Outcome.setRoomTimeZone,
    22: Result_Outcome.updateRoomTheme,
    23: Result_Outcome.browse,
    24: Result_Outcome.putRoomEvent,
    25: Result_Outcome.deleteRoomEvent,
    26: Result_Outcome.listRoomEvents,
    27: Result_Outcome.setTrackSeasons,
    28: Result_Outcome.rate,
    30: Result_Outcome.listCharts,
    31: Result_Outcome.getChart,
    32: Result_Outcome.clearDedication,
    33: Result_Outcome.getStats,
    34: Result_Outcome.listTags,
    35: Result_Outcome.createTag,
    36: Result_Outcome.applyTags,
    37: Result_Outcome.tagSummary,
    38: Result_Outcome.renameTag,
    39: Result_Outcome.deleteTag,
    40: Result_Outcome.setTagSeasonal,
    41: Result_Outcome.getRoomTagFilter,
    42: Result_Outcome.setRoomTagFilter,
    43: Result_Outcome.getPolicies,
    44: Result_Outcome.ping,
    45: Result_Outcome.listSavedThemes,
    46: Result_Outcome.saveTheme,
    47: Result_Outcome.renameSavedTheme,
    48: Result_Outcome.deleteSavedTheme,
    0: Result_Outcome.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Result',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Result.$_createMessage)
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
      30,
      31,
      32,
      33,
      34,
      35,
      36,
      37,
      38,
      39,
      40,
      41,
      42,
      43,
      44,
      45,
      46,
      47,
      48
    ])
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
    ..aOM<SetTransportResult>(16, _omitFieldNames ? '' : 'setTransport',
        subBuilder: SetTransportResult.$_createMessage)
    ..aOM<SetVolumeResult>(17, _omitFieldNames ? '' : 'setVolume',
        subBuilder: SetVolumeResult.$_createMessage)
    ..aOM<BanResult>(18, _omitFieldNames ? '' : 'ban',
        subBuilder: BanResult.$_createMessage)
    ..aOM<UnbanResult>(19, _omitFieldNames ? '' : 'unban',
        subBuilder: UnbanResult.$_createMessage)
    ..aOM<SetPolicyResult>(20, _omitFieldNames ? '' : 'setPolicy',
        subBuilder: SetPolicyResult.$_createMessage)
    ..aOM<SetRoomTimeZoneResult>(21, _omitFieldNames ? '' : 'setRoomTimeZone',
        subBuilder: SetRoomTimeZoneResult.$_createMessage)
    ..aOM<UpdateRoomThemeResult>(22, _omitFieldNames ? '' : 'updateRoomTheme',
        subBuilder: UpdateRoomThemeResult.$_createMessage)
    ..aOM<BrowseResult>(23, _omitFieldNames ? '' : 'browse',
        subBuilder: BrowseResult.$_createMessage)
    ..aOM<PutRoomEventResult>(24, _omitFieldNames ? '' : 'putRoomEvent',
        subBuilder: PutRoomEventResult.$_createMessage)
    ..aOM<DeleteRoomEventResult>(25, _omitFieldNames ? '' : 'deleteRoomEvent',
        subBuilder: DeleteRoomEventResult.$_createMessage)
    ..aOM<ListRoomEventsResult>(26, _omitFieldNames ? '' : 'listRoomEvents',
        subBuilder: ListRoomEventsResult.$_createMessage)
    ..aOM<SetTrackSeasonsResult>(27, _omitFieldNames ? '' : 'setTrackSeasons',
        subBuilder: SetTrackSeasonsResult.$_createMessage)
    ..aOM<RateResult>(28, _omitFieldNames ? '' : 'rate',
        subBuilder: RateResult.$_createMessage)
    ..aOM<ListChartsResult>(30, _omitFieldNames ? '' : 'listCharts',
        subBuilder: ListChartsResult.$_createMessage)
    ..aOM<GetChartResult>(31, _omitFieldNames ? '' : 'getChart',
        subBuilder: GetChartResult.$_createMessage)
    ..aOM<ClearDedicationResult>(32, _omitFieldNames ? '' : 'clearDedication',
        subBuilder: ClearDedicationResult.$_createMessage)
    ..aOM<GetStatsResult>(33, _omitFieldNames ? '' : 'getStats',
        subBuilder: GetStatsResult.$_createMessage)
    ..aOM<ListTagsResult>(34, _omitFieldNames ? '' : 'listTags',
        subBuilder: ListTagsResult.$_createMessage)
    ..aOM<CreateTagResult>(35, _omitFieldNames ? '' : 'createTag',
        subBuilder: CreateTagResult.$_createMessage)
    ..aOM<ApplyTagsResult>(36, _omitFieldNames ? '' : 'applyTags',
        subBuilder: ApplyTagsResult.$_createMessage)
    ..aOM<TagSummaryResult>(37, _omitFieldNames ? '' : 'tagSummary',
        subBuilder: TagSummaryResult.$_createMessage)
    ..aOM<RenameTagResult>(38, _omitFieldNames ? '' : 'renameTag',
        subBuilder: RenameTagResult.$_createMessage)
    ..aOM<DeleteTagResult>(39, _omitFieldNames ? '' : 'deleteTag',
        subBuilder: DeleteTagResult.$_createMessage)
    ..aOM<SetTagSeasonalResult>(40, _omitFieldNames ? '' : 'setTagSeasonal',
        subBuilder: SetTagSeasonalResult.$_createMessage)
    ..aOM<RoomTagFilterResult>(41, _omitFieldNames ? '' : 'getRoomTagFilter',
        subBuilder: RoomTagFilterResult.$_createMessage)
    ..aOM<RoomTagFilterResult>(42, _omitFieldNames ? '' : 'setRoomTagFilter',
        subBuilder: RoomTagFilterResult.$_createMessage)
    ..aOM<GetPoliciesResult>(43, _omitFieldNames ? '' : 'getPolicies',
        subBuilder: GetPoliciesResult.$_createMessage)
    ..aOM<PingResult>(44, _omitFieldNames ? '' : 'ping',
        subBuilder: PingResult.$_createMessage)
    ..aOM<ListSavedThemesResult>(45, _omitFieldNames ? '' : 'listSavedThemes',
        subBuilder: ListSavedThemesResult.$_createMessage)
    ..aOM<SaveThemeResult>(46, _omitFieldNames ? '' : 'saveTheme',
        subBuilder: SaveThemeResult.$_createMessage)
    ..aOM<RenameSavedThemeResult>(47, _omitFieldNames ? '' : 'renameSavedTheme',
        subBuilder: RenameSavedThemeResult.$_createMessage)
    ..aOM<DeleteSavedThemeResult>(48, _omitFieldNames ? '' : 'deleteSavedTheme',
        subBuilder: DeleteSavedThemeResult.$_createMessage)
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
  @$pb.TagNumber(30)
  @$pb.TagNumber(31)
  @$pb.TagNumber(32)
  @$pb.TagNumber(33)
  @$pb.TagNumber(34)
  @$pb.TagNumber(35)
  @$pb.TagNumber(36)
  @$pb.TagNumber(37)
  @$pb.TagNumber(38)
  @$pb.TagNumber(39)
  @$pb.TagNumber(40)
  @$pb.TagNumber(41)
  @$pb.TagNumber(42)
  @$pb.TagNumber(43)
  @$pb.TagNumber(44)
  @$pb.TagNumber(45)
  @$pb.TagNumber(46)
  @$pb.TagNumber(47)
  @$pb.TagNumber(48)
  Result_Outcome whichOutcome() => _Result_OutcomeByTag[$_whichOneof(0)]!;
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
  @$pb.TagNumber(30)
  @$pb.TagNumber(31)
  @$pb.TagNumber(32)
  @$pb.TagNumber(33)
  @$pb.TagNumber(34)
  @$pb.TagNumber(35)
  @$pb.TagNumber(36)
  @$pb.TagNumber(37)
  @$pb.TagNumber(38)
  @$pb.TagNumber(39)
  @$pb.TagNumber(40)
  @$pb.TagNumber(41)
  @$pb.TagNumber(42)
  @$pb.TagNumber(43)
  @$pb.TagNumber(44)
  @$pb.TagNumber(45)
  @$pb.TagNumber(46)
  @$pb.TagNumber(47)
  @$pb.TagNumber(48)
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

  @$pb.TagNumber(16)
  SetTransportResult get setTransport => $_getN(7);
  @$pb.TagNumber(16)
  set setTransport(SetTransportResult value) => $_setField(16, value);
  @$pb.TagNumber(16)
  $core.bool hasSetTransport() => $_has(7);
  @$pb.TagNumber(16)
  void clearSetTransport() => $_clearField(16);
  @$pb.TagNumber(16)
  SetTransportResult ensureSetTransport() => $_ensure(7);

  @$pb.TagNumber(17)
  SetVolumeResult get setVolume => $_getN(8);
  @$pb.TagNumber(17)
  set setVolume(SetVolumeResult value) => $_setField(17, value);
  @$pb.TagNumber(17)
  $core.bool hasSetVolume() => $_has(8);
  @$pb.TagNumber(17)
  void clearSetVolume() => $_clearField(17);
  @$pb.TagNumber(17)
  SetVolumeResult ensureSetVolume() => $_ensure(8);

  @$pb.TagNumber(18)
  BanResult get ban => $_getN(9);
  @$pb.TagNumber(18)
  set ban(BanResult value) => $_setField(18, value);
  @$pb.TagNumber(18)
  $core.bool hasBan() => $_has(9);
  @$pb.TagNumber(18)
  void clearBan() => $_clearField(18);
  @$pb.TagNumber(18)
  BanResult ensureBan() => $_ensure(9);

  @$pb.TagNumber(19)
  UnbanResult get unban => $_getN(10);
  @$pb.TagNumber(19)
  set unban(UnbanResult value) => $_setField(19, value);
  @$pb.TagNumber(19)
  $core.bool hasUnban() => $_has(10);
  @$pb.TagNumber(19)
  void clearUnban() => $_clearField(19);
  @$pb.TagNumber(19)
  UnbanResult ensureUnban() => $_ensure(10);

  @$pb.TagNumber(20)
  SetPolicyResult get setPolicy => $_getN(11);
  @$pb.TagNumber(20)
  set setPolicy(SetPolicyResult value) => $_setField(20, value);
  @$pb.TagNumber(20)
  $core.bool hasSetPolicy() => $_has(11);
  @$pb.TagNumber(20)
  void clearSetPolicy() => $_clearField(20);
  @$pb.TagNumber(20)
  SetPolicyResult ensureSetPolicy() => $_ensure(11);

  @$pb.TagNumber(21)
  SetRoomTimeZoneResult get setRoomTimeZone => $_getN(12);
  @$pb.TagNumber(21)
  set setRoomTimeZone(SetRoomTimeZoneResult value) => $_setField(21, value);
  @$pb.TagNumber(21)
  $core.bool hasSetRoomTimeZone() => $_has(12);
  @$pb.TagNumber(21)
  void clearSetRoomTimeZone() => $_clearField(21);
  @$pb.TagNumber(21)
  SetRoomTimeZoneResult ensureSetRoomTimeZone() => $_ensure(12);

  @$pb.TagNumber(22)
  UpdateRoomThemeResult get updateRoomTheme => $_getN(13);
  @$pb.TagNumber(22)
  set updateRoomTheme(UpdateRoomThemeResult value) => $_setField(22, value);
  @$pb.TagNumber(22)
  $core.bool hasUpdateRoomTheme() => $_has(13);
  @$pb.TagNumber(22)
  void clearUpdateRoomTheme() => $_clearField(22);
  @$pb.TagNumber(22)
  UpdateRoomThemeResult ensureUpdateRoomTheme() => $_ensure(13);

  @$pb.TagNumber(23)
  BrowseResult get browse => $_getN(14);
  @$pb.TagNumber(23)
  set browse(BrowseResult value) => $_setField(23, value);
  @$pb.TagNumber(23)
  $core.bool hasBrowse() => $_has(14);
  @$pb.TagNumber(23)
  void clearBrowse() => $_clearField(23);
  @$pb.TagNumber(23)
  BrowseResult ensureBrowse() => $_ensure(14);

  @$pb.TagNumber(24)
  PutRoomEventResult get putRoomEvent => $_getN(15);
  @$pb.TagNumber(24)
  set putRoomEvent(PutRoomEventResult value) => $_setField(24, value);
  @$pb.TagNumber(24)
  $core.bool hasPutRoomEvent() => $_has(15);
  @$pb.TagNumber(24)
  void clearPutRoomEvent() => $_clearField(24);
  @$pb.TagNumber(24)
  PutRoomEventResult ensurePutRoomEvent() => $_ensure(15);

  @$pb.TagNumber(25)
  DeleteRoomEventResult get deleteRoomEvent => $_getN(16);
  @$pb.TagNumber(25)
  set deleteRoomEvent(DeleteRoomEventResult value) => $_setField(25, value);
  @$pb.TagNumber(25)
  $core.bool hasDeleteRoomEvent() => $_has(16);
  @$pb.TagNumber(25)
  void clearDeleteRoomEvent() => $_clearField(25);
  @$pb.TagNumber(25)
  DeleteRoomEventResult ensureDeleteRoomEvent() => $_ensure(16);

  @$pb.TagNumber(26)
  ListRoomEventsResult get listRoomEvents => $_getN(17);
  @$pb.TagNumber(26)
  set listRoomEvents(ListRoomEventsResult value) => $_setField(26, value);
  @$pb.TagNumber(26)
  $core.bool hasListRoomEvents() => $_has(17);
  @$pb.TagNumber(26)
  void clearListRoomEvents() => $_clearField(26);
  @$pb.TagNumber(26)
  ListRoomEventsResult ensureListRoomEvents() => $_ensure(17);

  @$pb.TagNumber(27)
  SetTrackSeasonsResult get setTrackSeasons => $_getN(18);
  @$pb.TagNumber(27)
  set setTrackSeasons(SetTrackSeasonsResult value) => $_setField(27, value);
  @$pb.TagNumber(27)
  $core.bool hasSetTrackSeasons() => $_has(18);
  @$pb.TagNumber(27)
  void clearSetTrackSeasons() => $_clearField(27);
  @$pb.TagNumber(27)
  SetTrackSeasonsResult ensureSetTrackSeasons() => $_ensure(18);

  @$pb.TagNumber(28)
  RateResult get rate => $_getN(19);
  @$pb.TagNumber(28)
  set rate(RateResult value) => $_setField(28, value);
  @$pb.TagNumber(28)
  $core.bool hasRate() => $_has(19);
  @$pb.TagNumber(28)
  void clearRate() => $_clearField(28);
  @$pb.TagNumber(28)
  RateResult ensureRate() => $_ensure(19);

  @$pb.TagNumber(30)
  ListChartsResult get listCharts => $_getN(20);
  @$pb.TagNumber(30)
  set listCharts(ListChartsResult value) => $_setField(30, value);
  @$pb.TagNumber(30)
  $core.bool hasListCharts() => $_has(20);
  @$pb.TagNumber(30)
  void clearListCharts() => $_clearField(30);
  @$pb.TagNumber(30)
  ListChartsResult ensureListCharts() => $_ensure(20);

  @$pb.TagNumber(31)
  GetChartResult get getChart => $_getN(21);
  @$pb.TagNumber(31)
  set getChart(GetChartResult value) => $_setField(31, value);
  @$pb.TagNumber(31)
  $core.bool hasGetChart() => $_has(21);
  @$pb.TagNumber(31)
  void clearGetChart() => $_clearField(31);
  @$pb.TagNumber(31)
  GetChartResult ensureGetChart() => $_ensure(21);

  @$pb.TagNumber(32)
  ClearDedicationResult get clearDedication => $_getN(22);
  @$pb.TagNumber(32)
  set clearDedication(ClearDedicationResult value) => $_setField(32, value);
  @$pb.TagNumber(32)
  $core.bool hasClearDedication() => $_has(22);
  @$pb.TagNumber(32)
  void clearClearDedication() => $_clearField(32);
  @$pb.TagNumber(32)
  ClearDedicationResult ensureClearDedication() => $_ensure(22);

  @$pb.TagNumber(33)
  GetStatsResult get getStats => $_getN(23);
  @$pb.TagNumber(33)
  set getStats(GetStatsResult value) => $_setField(33, value);
  @$pb.TagNumber(33)
  $core.bool hasGetStats() => $_has(23);
  @$pb.TagNumber(33)
  void clearGetStats() => $_clearField(33);
  @$pb.TagNumber(33)
  GetStatsResult ensureGetStats() => $_ensure(23);

  @$pb.TagNumber(34)
  ListTagsResult get listTags => $_getN(24);
  @$pb.TagNumber(34)
  set listTags(ListTagsResult value) => $_setField(34, value);
  @$pb.TagNumber(34)
  $core.bool hasListTags() => $_has(24);
  @$pb.TagNumber(34)
  void clearListTags() => $_clearField(34);
  @$pb.TagNumber(34)
  ListTagsResult ensureListTags() => $_ensure(24);

  @$pb.TagNumber(35)
  CreateTagResult get createTag => $_getN(25);
  @$pb.TagNumber(35)
  set createTag(CreateTagResult value) => $_setField(35, value);
  @$pb.TagNumber(35)
  $core.bool hasCreateTag() => $_has(25);
  @$pb.TagNumber(35)
  void clearCreateTag() => $_clearField(35);
  @$pb.TagNumber(35)
  CreateTagResult ensureCreateTag() => $_ensure(25);

  @$pb.TagNumber(36)
  ApplyTagsResult get applyTags => $_getN(26);
  @$pb.TagNumber(36)
  set applyTags(ApplyTagsResult value) => $_setField(36, value);
  @$pb.TagNumber(36)
  $core.bool hasApplyTags() => $_has(26);
  @$pb.TagNumber(36)
  void clearApplyTags() => $_clearField(36);
  @$pb.TagNumber(36)
  ApplyTagsResult ensureApplyTags() => $_ensure(26);

  @$pb.TagNumber(37)
  TagSummaryResult get tagSummary => $_getN(27);
  @$pb.TagNumber(37)
  set tagSummary(TagSummaryResult value) => $_setField(37, value);
  @$pb.TagNumber(37)
  $core.bool hasTagSummary() => $_has(27);
  @$pb.TagNumber(37)
  void clearTagSummary() => $_clearField(37);
  @$pb.TagNumber(37)
  TagSummaryResult ensureTagSummary() => $_ensure(27);

  @$pb.TagNumber(38)
  RenameTagResult get renameTag => $_getN(28);
  @$pb.TagNumber(38)
  set renameTag(RenameTagResult value) => $_setField(38, value);
  @$pb.TagNumber(38)
  $core.bool hasRenameTag() => $_has(28);
  @$pb.TagNumber(38)
  void clearRenameTag() => $_clearField(38);
  @$pb.TagNumber(38)
  RenameTagResult ensureRenameTag() => $_ensure(28);

  @$pb.TagNumber(39)
  DeleteTagResult get deleteTag => $_getN(29);
  @$pb.TagNumber(39)
  set deleteTag(DeleteTagResult value) => $_setField(39, value);
  @$pb.TagNumber(39)
  $core.bool hasDeleteTag() => $_has(29);
  @$pb.TagNumber(39)
  void clearDeleteTag() => $_clearField(39);
  @$pb.TagNumber(39)
  DeleteTagResult ensureDeleteTag() => $_ensure(29);

  @$pb.TagNumber(40)
  SetTagSeasonalResult get setTagSeasonal => $_getN(30);
  @$pb.TagNumber(40)
  set setTagSeasonal(SetTagSeasonalResult value) => $_setField(40, value);
  @$pb.TagNumber(40)
  $core.bool hasSetTagSeasonal() => $_has(30);
  @$pb.TagNumber(40)
  void clearSetTagSeasonal() => $_clearField(40);
  @$pb.TagNumber(40)
  SetTagSeasonalResult ensureSetTagSeasonal() => $_ensure(30);

  @$pb.TagNumber(41)
  RoomTagFilterResult get getRoomTagFilter => $_getN(31);
  @$pb.TagNumber(41)
  set getRoomTagFilter(RoomTagFilterResult value) => $_setField(41, value);
  @$pb.TagNumber(41)
  $core.bool hasGetRoomTagFilter() => $_has(31);
  @$pb.TagNumber(41)
  void clearGetRoomTagFilter() => $_clearField(41);
  @$pb.TagNumber(41)
  RoomTagFilterResult ensureGetRoomTagFilter() => $_ensure(31);

  @$pb.TagNumber(42)
  RoomTagFilterResult get setRoomTagFilter => $_getN(32);
  @$pb.TagNumber(42)
  set setRoomTagFilter(RoomTagFilterResult value) => $_setField(42, value);
  @$pb.TagNumber(42)
  $core.bool hasSetRoomTagFilter() => $_has(32);
  @$pb.TagNumber(42)
  void clearSetRoomTagFilter() => $_clearField(42);
  @$pb.TagNumber(42)
  RoomTagFilterResult ensureSetRoomTagFilter() => $_ensure(32);

  @$pb.TagNumber(43)
  GetPoliciesResult get getPolicies => $_getN(33);
  @$pb.TagNumber(43)
  set getPolicies(GetPoliciesResult value) => $_setField(43, value);
  @$pb.TagNumber(43)
  $core.bool hasGetPolicies() => $_has(33);
  @$pb.TagNumber(43)
  void clearGetPolicies() => $_clearField(43);
  @$pb.TagNumber(43)
  GetPoliciesResult ensureGetPolicies() => $_ensure(33);

  @$pb.TagNumber(44)
  PingResult get ping => $_getN(34);
  @$pb.TagNumber(44)
  set ping(PingResult value) => $_setField(44, value);
  @$pb.TagNumber(44)
  $core.bool hasPing() => $_has(34);
  @$pb.TagNumber(44)
  void clearPing() => $_clearField(44);
  @$pb.TagNumber(44)
  PingResult ensurePing() => $_ensure(34);

  @$pb.TagNumber(45)
  ListSavedThemesResult get listSavedThemes => $_getN(35);
  @$pb.TagNumber(45)
  set listSavedThemes(ListSavedThemesResult value) => $_setField(45, value);
  @$pb.TagNumber(45)
  $core.bool hasListSavedThemes() => $_has(35);
  @$pb.TagNumber(45)
  void clearListSavedThemes() => $_clearField(45);
  @$pb.TagNumber(45)
  ListSavedThemesResult ensureListSavedThemes() => $_ensure(35);

  @$pb.TagNumber(46)
  SaveThemeResult get saveTheme => $_getN(36);
  @$pb.TagNumber(46)
  set saveTheme(SaveThemeResult value) => $_setField(46, value);
  @$pb.TagNumber(46)
  $core.bool hasSaveTheme() => $_has(36);
  @$pb.TagNumber(46)
  void clearSaveTheme() => $_clearField(46);
  @$pb.TagNumber(46)
  SaveThemeResult ensureSaveTheme() => $_ensure(36);

  @$pb.TagNumber(47)
  RenameSavedThemeResult get renameSavedTheme => $_getN(37);
  @$pb.TagNumber(47)
  set renameSavedTheme(RenameSavedThemeResult value) => $_setField(47, value);
  @$pb.TagNumber(47)
  $core.bool hasRenameSavedTheme() => $_has(37);
  @$pb.TagNumber(47)
  void clearRenameSavedTheme() => $_clearField(47);
  @$pb.TagNumber(47)
  RenameSavedThemeResult ensureRenameSavedTheme() => $_ensure(37);

  @$pb.TagNumber(48)
  DeleteSavedThemeResult get deleteSavedTheme => $_getN(38);
  @$pb.TagNumber(48)
  set deleteSavedTheme(DeleteSavedThemeResult value) => $_setField(48, value);
  @$pb.TagNumber(48)
  $core.bool hasDeleteSavedTheme() => $_has(38);
  @$pb.TagNumber(48)
  void clearDeleteSavedTheme() => $_clearField(48);
  @$pb.TagNumber(48)
  DeleteSavedThemeResult ensureDeleteSavedTheme() => $_ensure(38);
}

/// resumed: missed events follow; otherwise a Snapshot follows.
class JoinRoomResult extends $pb.GeneratedMessage {
  factory JoinRoomResult({
    $core.String? epoch,
    $fixnum.Int64? seq,
    $core.bool? resumed,
    $core.String? buildId,
  }) {
    final result = JoinRoomResult._();
    if (epoch != null) result.epoch = epoch;
    if (seq != null) result.seq = seq;
    if (resumed != null) result.resumed = resumed;
    if (buildId != null) result.buildId = buildId;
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
    ..aOS(4, _omitFieldNames ? '' : 'buildId')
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

  /// Identifies the client build the server serves; empty for an unstamped build.
  @$pb.TagNumber(4)
  $core.String get buildId => $_getSZ(3);
  @$pb.TagNumber(4)
  set buildId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasBuildId() => $_has(3);
  @$pb.TagNumber(4)
  void clearBuildId() => $_clearField(4);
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

/// Allowed to the entry's requester and to moderate_dedications. A departed entry is CONFLICT.
class ClearDedication extends $pb.GeneratedMessage {
  factory ClearDedication({
    $core.String? entryId,
  }) {
    final result = ClearDedication._();
    if (entryId != null) result.entryId = entryId;
    return result;
  }

  ClearDedication._();

  factory ClearDedication.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClearDedication()..mergeFromBuffer(data, registry);
  factory ClearDedication.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClearDedication()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ClearDedication',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ClearDedication.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'entryId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClearDedication clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClearDedication copyWith(void Function(ClearDedication) updates) =>
      super.copyWith((message) => updates(message as ClearDedication))
          as ClearDedication;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ClearDedication() / ClearDedication.new instead')
  static ClearDedication create() => ClearDedication._();
  static $pb.GeneratedMessage $_createMessage() => ClearDedication._();
  @$core.override
  ClearDedication createEmptyInstance() => ClearDedication._();
  @$core.pragma('dart2js:noInline')
  static ClearDedication getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ClearDedication>(
          ClearDedication.$_createMessage);
  static ClearDedication? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get entryId => $_getSZ(0);
  @$pb.TagNumber(1)
  set entryId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasEntryId() => $_has(0);
  @$pb.TagNumber(1)
  void clearEntryId() => $_clearField(1);
}

class ClearDedicationResult extends $pb.GeneratedMessage {
  factory ClearDedicationResult() => ClearDedicationResult._();

  ClearDedicationResult._();

  factory ClearDedicationResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClearDedicationResult()..mergeFromBuffer(data, registry);
  factory ClearDedicationResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ClearDedicationResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ClearDedicationResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ClearDedicationResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClearDedicationResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ClearDedicationResult copyWith(
          void Function(ClearDedicationResult) updates) =>
      super.copyWith((message) => updates(message as ClearDedicationResult))
          as ClearDedicationResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ClearDedicationResult() / ClearDedicationResult.new instead')
  static ClearDedicationResult create() => ClearDedicationResult._();
  static $pb.GeneratedMessage $_createMessage() => ClearDedicationResult._();
  @$core.override
  ClearDedicationResult createEmptyInstance() => ClearDedicationResult._();
  @$core.pragma('dart2js:noInline')
  static ClearDedicationResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ClearDedicationResult>(
          ClearDedicationResult.$_createMessage);
  static ClearDedicationResult? _defaultInstance;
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

class SetTransportResult extends $pb.GeneratedMessage {
  factory SetTransportResult() => SetTransportResult._();

  SetTransportResult._();

  factory SetTransportResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTransportResult()..mergeFromBuffer(data, registry);
  factory SetTransportResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTransportResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetTransportResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetTransportResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTransportResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTransportResult copyWith(void Function(SetTransportResult) updates) =>
      super.copyWith((message) => updates(message as SetTransportResult))
          as SetTransportResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SetTransportResult() / SetTransportResult.new instead')
  static SetTransportResult create() => SetTransportResult._();
  static $pb.GeneratedMessage $_createMessage() => SetTransportResult._();
  @$core.override
  SetTransportResult createEmptyInstance() => SetTransportResult._();
  @$core.pragma('dart2js:noInline')
  static SetTransportResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetTransportResult>(
          SetTransportResult.$_createMessage);
  static SetTransportResult? _defaultInstance;
}

class SetVolumeResult extends $pb.GeneratedMessage {
  factory SetVolumeResult() => SetVolumeResult._();

  SetVolumeResult._();

  factory SetVolumeResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetVolumeResult()..mergeFromBuffer(data, registry);
  factory SetVolumeResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetVolumeResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetVolumeResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetVolumeResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetVolumeResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetVolumeResult copyWith(void Function(SetVolumeResult) updates) =>
      super.copyWith((message) => updates(message as SetVolumeResult))
          as SetVolumeResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SetVolumeResult() / SetVolumeResult.new instead')
  static SetVolumeResult create() => SetVolumeResult._();
  static $pb.GeneratedMessage $_createMessage() => SetVolumeResult._();
  @$core.override
  SetVolumeResult createEmptyInstance() => SetVolumeResult._();
  @$core.pragma('dart2js:noInline')
  static SetVolumeResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SetVolumeResult>(
          SetVolumeResult.$_createMessage);
  static SetVolumeResult? _defaultInstance;
}

class BanResult extends $pb.GeneratedMessage {
  factory BanResult() => BanResult._();

  BanResult._();

  factory BanResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BanResult()..mergeFromBuffer(data, registry);
  factory BanResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      BanResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'BanResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: BanResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BanResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  BanResult copyWith(void Function(BanResult) updates) =>
      super.copyWith((message) => updates(message as BanResult)) as BanResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use BanResult() / BanResult.new instead')
  static BanResult create() => BanResult._();
  static $pb.GeneratedMessage $_createMessage() => BanResult._();
  @$core.override
  BanResult createEmptyInstance() => BanResult._();
  @$core.pragma('dart2js:noInline')
  static BanResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<BanResult>(BanResult.$_createMessage);
  static BanResult? _defaultInstance;
}

class UnbanResult extends $pb.GeneratedMessage {
  factory UnbanResult() => UnbanResult._();

  UnbanResult._();

  factory UnbanResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnbanResult()..mergeFromBuffer(data, registry);
  factory UnbanResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UnbanResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UnbanResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: UnbanResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnbanResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UnbanResult copyWith(void Function(UnbanResult) updates) =>
      super.copyWith((message) => updates(message as UnbanResult))
          as UnbanResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UnbanResult() / UnbanResult.new instead')
  static UnbanResult create() => UnbanResult._();
  static $pb.GeneratedMessage $_createMessage() => UnbanResult._();
  @$core.override
  UnbanResult createEmptyInstance() => UnbanResult._();
  @$core.pragma('dart2js:noInline')
  static UnbanResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UnbanResult>(
          UnbanResult.$_createMessage);
  static UnbanResult? _defaultInstance;
}

class SetPolicyResult extends $pb.GeneratedMessage {
  factory SetPolicyResult() => SetPolicyResult._();

  SetPolicyResult._();

  factory SetPolicyResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetPolicyResult()..mergeFromBuffer(data, registry);
  factory SetPolicyResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetPolicyResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetPolicyResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetPolicyResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetPolicyResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetPolicyResult copyWith(void Function(SetPolicyResult) updates) =>
      super.copyWith((message) => updates(message as SetPolicyResult))
          as SetPolicyResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SetPolicyResult() / SetPolicyResult.new instead')
  static SetPolicyResult create() => SetPolicyResult._();
  static $pb.GeneratedMessage $_createMessage() => SetPolicyResult._();
  @$core.override
  SetPolicyResult createEmptyInstance() => SetPolicyResult._();
  @$core.pragma('dart2js:noInline')
  static SetPolicyResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SetPolicyResult>(
          SetPolicyResult.$_createMessage);
  static SetPolicyResult? _defaultInstance;
}

class SetRoomTimeZoneResult extends $pb.GeneratedMessage {
  factory SetRoomTimeZoneResult() => SetRoomTimeZoneResult._();

  SetRoomTimeZoneResult._();

  factory SetRoomTimeZoneResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetRoomTimeZoneResult()..mergeFromBuffer(data, registry);
  factory SetRoomTimeZoneResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetRoomTimeZoneResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetRoomTimeZoneResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetRoomTimeZoneResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetRoomTimeZoneResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetRoomTimeZoneResult copyWith(
          void Function(SetRoomTimeZoneResult) updates) =>
      super.copyWith((message) => updates(message as SetRoomTimeZoneResult))
          as SetRoomTimeZoneResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetRoomTimeZoneResult() / SetRoomTimeZoneResult.new instead')
  static SetRoomTimeZoneResult create() => SetRoomTimeZoneResult._();
  static $pb.GeneratedMessage $_createMessage() => SetRoomTimeZoneResult._();
  @$core.override
  SetRoomTimeZoneResult createEmptyInstance() => SetRoomTimeZoneResult._();
  @$core.pragma('dart2js:noInline')
  static SetRoomTimeZoneResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetRoomTimeZoneResult>(
          SetRoomTimeZoneResult.$_createMessage);
  static SetRoomTimeZoneResult? _defaultInstance;
}

/// Empty skin_id: the default skin. tokens_json: a JSON object of token overrides, validated strictly.
class UpdateRoomTheme extends $pb.GeneratedMessage {
  factory UpdateRoomTheme({
    $core.String? skinId,
    $core.String? tokensJson,
  }) {
    final result = UpdateRoomTheme._();
    if (skinId != null) result.skinId = skinId;
    if (tokensJson != null) result.tokensJson = tokensJson;
    return result;
  }

  UpdateRoomTheme._();

  factory UpdateRoomTheme.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateRoomTheme()..mergeFromBuffer(data, registry);
  factory UpdateRoomTheme.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateRoomTheme()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UpdateRoomTheme',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: UpdateRoomTheme.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'skinId')
    ..aOS(2, _omitFieldNames ? '' : 'tokensJson')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateRoomTheme clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateRoomTheme copyWith(void Function(UpdateRoomTheme) updates) =>
      super.copyWith((message) => updates(message as UpdateRoomTheme))
          as UpdateRoomTheme;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use UpdateRoomTheme() / UpdateRoomTheme.new instead')
  static UpdateRoomTheme create() => UpdateRoomTheme._();
  static $pb.GeneratedMessage $_createMessage() => UpdateRoomTheme._();
  @$core.override
  UpdateRoomTheme createEmptyInstance() => UpdateRoomTheme._();
  @$core.pragma('dart2js:noInline')
  static UpdateRoomTheme getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<UpdateRoomTheme>(
          UpdateRoomTheme.$_createMessage);
  static UpdateRoomTheme? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get skinId => $_getSZ(0);
  @$pb.TagNumber(1)
  set skinId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSkinId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSkinId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get tokensJson => $_getSZ(1);
  @$pb.TagNumber(2)
  set tokensJson($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTokensJson() => $_has(1);
  @$pb.TagNumber(2)
  void clearTokensJson() => $_clearField(2);
}

class UpdateRoomThemeResult extends $pb.GeneratedMessage {
  factory UpdateRoomThemeResult() => UpdateRoomThemeResult._();

  UpdateRoomThemeResult._();

  factory UpdateRoomThemeResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateRoomThemeResult()..mergeFromBuffer(data, registry);
  factory UpdateRoomThemeResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      UpdateRoomThemeResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'UpdateRoomThemeResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: UpdateRoomThemeResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateRoomThemeResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  UpdateRoomThemeResult copyWith(
          void Function(UpdateRoomThemeResult) updates) =>
      super.copyWith((message) => updates(message as UpdateRoomThemeResult))
          as UpdateRoomThemeResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use UpdateRoomThemeResult() / UpdateRoomThemeResult.new instead')
  static UpdateRoomThemeResult create() => UpdateRoomThemeResult._();
  static $pb.GeneratedMessage $_createMessage() => UpdateRoomThemeResult._();
  @$core.override
  UpdateRoomThemeResult createEmptyInstance() => UpdateRoomThemeResult._();
  @$core.pragma('dart2js:noInline')
  static UpdateRoomThemeResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<UpdateRoomThemeResult>(
          UpdateRoomThemeResult.$_createMessage);
  static UpdateRoomThemeResult? _defaultInstance;
}

/// A named look every room can pick; rooms copy it with UpdateRoomTheme. Fields as in UpdateRoomTheme.
/// Names ignore ASCII letter case. The saved-theme commands need manage_room.
class SavedTheme extends $pb.GeneratedMessage {
  factory SavedTheme({
    $core.String? name,
    $core.String? skinId,
    $core.String? tokensJson,
  }) {
    final result = SavedTheme._();
    if (name != null) result.name = name;
    if (skinId != null) result.skinId = skinId;
    if (tokensJson != null) result.tokensJson = tokensJson;
    return result;
  }

  SavedTheme._();

  factory SavedTheme.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SavedTheme()..mergeFromBuffer(data, registry);
  factory SavedTheme.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SavedTheme()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SavedTheme',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SavedTheme.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aOS(2, _omitFieldNames ? '' : 'skinId')
    ..aOS(3, _omitFieldNames ? '' : 'tokensJson')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SavedTheme clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SavedTheme copyWith(void Function(SavedTheme) updates) =>
      super.copyWith((message) => updates(message as SavedTheme)) as SavedTheme;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SavedTheme() / SavedTheme.new instead')
  static SavedTheme create() => SavedTheme._();
  static $pb.GeneratedMessage $_createMessage() => SavedTheme._();
  @$core.override
  SavedTheme createEmptyInstance() => SavedTheme._();
  @$core.pragma('dart2js:noInline')
  static SavedTheme getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SavedTheme>(SavedTheme.$_createMessage);
  static SavedTheme? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get skinId => $_getSZ(1);
  @$pb.TagNumber(2)
  set skinId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSkinId() => $_has(1);
  @$pb.TagNumber(2)
  void clearSkinId() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get tokensJson => $_getSZ(2);
  @$pb.TagNumber(3)
  set tokensJson($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTokensJson() => $_has(2);
  @$pb.TagNumber(3)
  void clearTokensJson() => $_clearField(3);
}

class ListSavedThemes extends $pb.GeneratedMessage {
  factory ListSavedThemes() => ListSavedThemes._();

  ListSavedThemes._();

  factory ListSavedThemes.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSavedThemes()..mergeFromBuffer(data, registry);
  factory ListSavedThemes.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSavedThemes()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListSavedThemes',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ListSavedThemes.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSavedThemes clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSavedThemes copyWith(void Function(ListSavedThemes) updates) =>
      super.copyWith((message) => updates(message as ListSavedThemes))
          as ListSavedThemes;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListSavedThemes() / ListSavedThemes.new instead')
  static ListSavedThemes create() => ListSavedThemes._();
  static $pb.GeneratedMessage $_createMessage() => ListSavedThemes._();
  @$core.override
  ListSavedThemes createEmptyInstance() => ListSavedThemes._();
  @$core.pragma('dart2js:noInline')
  static ListSavedThemes getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ListSavedThemes>(
          ListSavedThemes.$_createMessage);
  static ListSavedThemes? _defaultInstance;
}

class ListSavedThemesResult extends $pb.GeneratedMessage {
  factory ListSavedThemesResult({
    $core.Iterable<SavedTheme>? themes,
  }) {
    final result = ListSavedThemesResult._();
    if (themes != null) result.themes.addAll(themes);
    return result;
  }

  ListSavedThemesResult._();

  factory ListSavedThemesResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSavedThemesResult()..mergeFromBuffer(data, registry);
  factory ListSavedThemesResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListSavedThemesResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListSavedThemesResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ListSavedThemesResult.$_createMessage)
    ..pPM<SavedTheme>(1, _omitFieldNames ? '' : 'themes',
        subBuilder: SavedTheme.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSavedThemesResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListSavedThemesResult copyWith(
          void Function(ListSavedThemesResult) updates) =>
      super.copyWith((message) => updates(message as ListSavedThemesResult))
          as ListSavedThemesResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListSavedThemesResult() / ListSavedThemesResult.new instead')
  static ListSavedThemesResult create() => ListSavedThemesResult._();
  static $pb.GeneratedMessage $_createMessage() => ListSavedThemesResult._();
  @$core.override
  ListSavedThemesResult createEmptyInstance() => ListSavedThemesResult._();
  @$core.pragma('dart2js:noInline')
  static ListSavedThemesResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListSavedThemesResult>(
          ListSavedThemesResult.$_createMessage);
  static ListSavedThemesResult? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<SavedTheme> get themes => $_getList(0);
}

/// Creates the theme, or replaces the one with the same name.
class SaveTheme extends $pb.GeneratedMessage {
  factory SaveTheme({
    SavedTheme? theme,
  }) {
    final result = SaveTheme._();
    if (theme != null) result.theme = theme;
    return result;
  }

  SaveTheme._();

  factory SaveTheme.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SaveTheme()..mergeFromBuffer(data, registry);
  factory SaveTheme.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SaveTheme()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SaveTheme',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SaveTheme.$_createMessage)
    ..aOM<SavedTheme>(1, _omitFieldNames ? '' : 'theme',
        subBuilder: SavedTheme.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveTheme clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveTheme copyWith(void Function(SaveTheme) updates) =>
      super.copyWith((message) => updates(message as SaveTheme)) as SaveTheme;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SaveTheme() / SaveTheme.new instead')
  static SaveTheme create() => SaveTheme._();
  static $pb.GeneratedMessage $_createMessage() => SaveTheme._();
  @$core.override
  SaveTheme createEmptyInstance() => SaveTheme._();
  @$core.pragma('dart2js:noInline')
  static SaveTheme getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SaveTheme>(SaveTheme.$_createMessage);
  static SaveTheme? _defaultInstance;

  @$pb.TagNumber(1)
  SavedTheme get theme => $_getN(0);
  @$pb.TagNumber(1)
  set theme(SavedTheme value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasTheme() => $_has(0);
  @$pb.TagNumber(1)
  void clearTheme() => $_clearField(1);
  @$pb.TagNumber(1)
  SavedTheme ensureTheme() => $_ensure(0);
}

class SaveThemeResult extends $pb.GeneratedMessage {
  factory SaveThemeResult() => SaveThemeResult._();

  SaveThemeResult._();

  factory SaveThemeResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SaveThemeResult()..mergeFromBuffer(data, registry);
  factory SaveThemeResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SaveThemeResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SaveThemeResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SaveThemeResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveThemeResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveThemeResult copyWith(void Function(SaveThemeResult) updates) =>
      super.copyWith((message) => updates(message as SaveThemeResult))
          as SaveThemeResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SaveThemeResult() / SaveThemeResult.new instead')
  static SaveThemeResult create() => SaveThemeResult._();
  static $pb.GeneratedMessage $_createMessage() => SaveThemeResult._();
  @$core.override
  SaveThemeResult createEmptyInstance() => SaveThemeResult._();
  @$core.pragma('dart2js:noInline')
  static SaveThemeResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SaveThemeResult>(
          SaveThemeResult.$_createMessage);
  static SaveThemeResult? _defaultInstance;
}

/// CONFLICT when another theme has the new name.
class RenameSavedTheme extends $pb.GeneratedMessage {
  factory RenameSavedTheme({
    $core.String? from,
    $core.String? to,
  }) {
    final result = RenameSavedTheme._();
    if (from != null) result.from = from;
    if (to != null) result.to = to;
    return result;
  }

  RenameSavedTheme._();

  factory RenameSavedTheme.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameSavedTheme()..mergeFromBuffer(data, registry);
  factory RenameSavedTheme.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameSavedTheme()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RenameSavedTheme',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: RenameSavedTheme.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'from')
    ..aOS(2, _omitFieldNames ? '' : 'to')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameSavedTheme clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameSavedTheme copyWith(void Function(RenameSavedTheme) updates) =>
      super.copyWith((message) => updates(message as RenameSavedTheme))
          as RenameSavedTheme;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RenameSavedTheme() / RenameSavedTheme.new instead')
  static RenameSavedTheme create() => RenameSavedTheme._();
  static $pb.GeneratedMessage $_createMessage() => RenameSavedTheme._();
  @$core.override
  RenameSavedTheme createEmptyInstance() => RenameSavedTheme._();
  @$core.pragma('dart2js:noInline')
  static RenameSavedTheme getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RenameSavedTheme>(
          RenameSavedTheme.$_createMessage);
  static RenameSavedTheme? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get from => $_getSZ(0);
  @$pb.TagNumber(1)
  set from($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasFrom() => $_has(0);
  @$pb.TagNumber(1)
  void clearFrom() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get to => $_getSZ(1);
  @$pb.TagNumber(2)
  set to($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTo() => $_has(1);
  @$pb.TagNumber(2)
  void clearTo() => $_clearField(2);
}

class RenameSavedThemeResult extends $pb.GeneratedMessage {
  factory RenameSavedThemeResult() => RenameSavedThemeResult._();

  RenameSavedThemeResult._();

  factory RenameSavedThemeResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameSavedThemeResult()..mergeFromBuffer(data, registry);
  factory RenameSavedThemeResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameSavedThemeResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RenameSavedThemeResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: RenameSavedThemeResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameSavedThemeResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameSavedThemeResult copyWith(
          void Function(RenameSavedThemeResult) updates) =>
      super.copyWith((message) => updates(message as RenameSavedThemeResult))
          as RenameSavedThemeResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use RenameSavedThemeResult() / RenameSavedThemeResult.new instead')
  static RenameSavedThemeResult create() => RenameSavedThemeResult._();
  static $pb.GeneratedMessage $_createMessage() => RenameSavedThemeResult._();
  @$core.override
  RenameSavedThemeResult createEmptyInstance() => RenameSavedThemeResult._();
  @$core.pragma('dart2js:noInline')
  static RenameSavedThemeResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RenameSavedThemeResult>(
          RenameSavedThemeResult.$_createMessage);
  static RenameSavedThemeResult? _defaultInstance;
}

class DeleteSavedTheme extends $pb.GeneratedMessage {
  factory DeleteSavedTheme({
    $core.String? name,
  }) {
    final result = DeleteSavedTheme._();
    if (name != null) result.name = name;
    return result;
  }

  DeleteSavedTheme._();

  factory DeleteSavedTheme.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteSavedTheme()..mergeFromBuffer(data, registry);
  factory DeleteSavedTheme.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteSavedTheme()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteSavedTheme',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: DeleteSavedTheme.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteSavedTheme clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteSavedTheme copyWith(void Function(DeleteSavedTheme) updates) =>
      super.copyWith((message) => updates(message as DeleteSavedTheme))
          as DeleteSavedTheme;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use DeleteSavedTheme() / DeleteSavedTheme.new instead')
  static DeleteSavedTheme create() => DeleteSavedTheme._();
  static $pb.GeneratedMessage $_createMessage() => DeleteSavedTheme._();
  @$core.override
  DeleteSavedTheme createEmptyInstance() => DeleteSavedTheme._();
  @$core.pragma('dart2js:noInline')
  static DeleteSavedTheme getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<DeleteSavedTheme>(
          DeleteSavedTheme.$_createMessage);
  static DeleteSavedTheme? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);
}

class DeleteSavedThemeResult extends $pb.GeneratedMessage {
  factory DeleteSavedThemeResult() => DeleteSavedThemeResult._();

  DeleteSavedThemeResult._();

  factory DeleteSavedThemeResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteSavedThemeResult()..mergeFromBuffer(data, registry);
  factory DeleteSavedThemeResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteSavedThemeResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteSavedThemeResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: DeleteSavedThemeResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteSavedThemeResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteSavedThemeResult copyWith(
          void Function(DeleteSavedThemeResult) updates) =>
      super.copyWith((message) => updates(message as DeleteSavedThemeResult))
          as DeleteSavedThemeResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DeleteSavedThemeResult() / DeleteSavedThemeResult.new instead')
  static DeleteSavedThemeResult create() => DeleteSavedThemeResult._();
  static $pb.GeneratedMessage $_createMessage() => DeleteSavedThemeResult._();
  @$core.override
  DeleteSavedThemeResult createEmptyInstance() => DeleteSavedThemeResult._();
  @$core.pragma('dart2js:noInline')
  static DeleteSavedThemeResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteSavedThemeResult>(
          DeleteSavedThemeResult.$_createMessage);
  static DeleteSavedThemeResult? _defaultInstance;
}

/// Creates or replaces the event with the same id; patch_json is validated strictly against the room's skin.
class PutRoomEvent extends $pb.GeneratedMessage {
  factory PutRoomEvent({
    $0.RoomEvent? event,
    $core.bool? createOnly,
  }) {
    final result = PutRoomEvent._();
    if (event != null) result.event = event;
    if (createOnly != null) result.createOnly = createOnly;
    return result;
  }

  PutRoomEvent._();

  factory PutRoomEvent.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PutRoomEvent()..mergeFromBuffer(data, registry);
  factory PutRoomEvent.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PutRoomEvent()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PutRoomEvent',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PutRoomEvent.$_createMessage)
    ..aOM<$0.RoomEvent>(1, _omitFieldNames ? '' : 'event',
        subBuilder: $0.RoomEvent.$_createMessage)
    ..aOB(2, _omitFieldNames ? '' : 'createOnly')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PutRoomEvent clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PutRoomEvent copyWith(void Function(PutRoomEvent) updates) =>
      super.copyWith((message) => updates(message as PutRoomEvent))
          as PutRoomEvent;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PutRoomEvent() / PutRoomEvent.new instead')
  static PutRoomEvent create() => PutRoomEvent._();
  static $pb.GeneratedMessage $_createMessage() => PutRoomEvent._();
  @$core.override
  PutRoomEvent createEmptyInstance() => PutRoomEvent._();
  @$core.pragma('dart2js:noInline')
  static PutRoomEvent getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<PutRoomEvent>(
          PutRoomEvent.$_createMessage);
  static PutRoomEvent? _defaultInstance;

  @$pb.TagNumber(1)
  $0.RoomEvent get event => $_getN(0);
  @$pb.TagNumber(1)
  set event($0.RoomEvent value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasEvent() => $_has(0);
  @$pb.TagNumber(1)
  void clearEvent() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.RoomEvent ensureEvent() => $_ensure(0);

  /// Fails with CONFLICT when the id is taken, instead of replacing that event.
  @$pb.TagNumber(2)
  $core.bool get createOnly => $_getBF(1);
  @$pb.TagNumber(2)
  set createOnly($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCreateOnly() => $_has(1);
  @$pb.TagNumber(2)
  void clearCreateOnly() => $_clearField(2);
}

class PutRoomEventResult extends $pb.GeneratedMessage {
  factory PutRoomEventResult() => PutRoomEventResult._();

  PutRoomEventResult._();

  factory PutRoomEventResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PutRoomEventResult()..mergeFromBuffer(data, registry);
  factory PutRoomEventResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      PutRoomEventResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PutRoomEventResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: PutRoomEventResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PutRoomEventResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PutRoomEventResult copyWith(void Function(PutRoomEventResult) updates) =>
      super.copyWith((message) => updates(message as PutRoomEventResult))
          as PutRoomEventResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use PutRoomEventResult() / PutRoomEventResult.new instead')
  static PutRoomEventResult create() => PutRoomEventResult._();
  static $pb.GeneratedMessage $_createMessage() => PutRoomEventResult._();
  @$core.override
  PutRoomEventResult createEmptyInstance() => PutRoomEventResult._();
  @$core.pragma('dart2js:noInline')
  static PutRoomEventResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PutRoomEventResult>(
          PutRoomEventResult.$_createMessage);
  static PutRoomEventResult? _defaultInstance;
}

class DeleteRoomEvent extends $pb.GeneratedMessage {
  factory DeleteRoomEvent({
    $core.String? id,
  }) {
    final result = DeleteRoomEvent._();
    if (id != null) result.id = id;
    return result;
  }

  DeleteRoomEvent._();

  factory DeleteRoomEvent.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteRoomEvent()..mergeFromBuffer(data, registry);
  factory DeleteRoomEvent.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteRoomEvent()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteRoomEvent',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: DeleteRoomEvent.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteRoomEvent clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteRoomEvent copyWith(void Function(DeleteRoomEvent) updates) =>
      super.copyWith((message) => updates(message as DeleteRoomEvent))
          as DeleteRoomEvent;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use DeleteRoomEvent() / DeleteRoomEvent.new instead')
  static DeleteRoomEvent create() => DeleteRoomEvent._();
  static $pb.GeneratedMessage $_createMessage() => DeleteRoomEvent._();
  @$core.override
  DeleteRoomEvent createEmptyInstance() => DeleteRoomEvent._();
  @$core.pragma('dart2js:noInline')
  static DeleteRoomEvent getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<DeleteRoomEvent>(
          DeleteRoomEvent.$_createMessage);
  static DeleteRoomEvent? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);
}

class DeleteRoomEventResult extends $pb.GeneratedMessage {
  factory DeleteRoomEventResult() => DeleteRoomEventResult._();

  DeleteRoomEventResult._();

  factory DeleteRoomEventResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteRoomEventResult()..mergeFromBuffer(data, registry);
  factory DeleteRoomEventResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteRoomEventResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteRoomEventResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: DeleteRoomEventResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteRoomEventResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteRoomEventResult copyWith(
          void Function(DeleteRoomEventResult) updates) =>
      super.copyWith((message) => updates(message as DeleteRoomEventResult))
          as DeleteRoomEventResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use DeleteRoomEventResult() / DeleteRoomEventResult.new instead')
  static DeleteRoomEventResult create() => DeleteRoomEventResult._();
  static $pb.GeneratedMessage $_createMessage() => DeleteRoomEventResult._();
  @$core.override
  DeleteRoomEventResult createEmptyInstance() => DeleteRoomEventResult._();
  @$core.pragma('dart2js:noInline')
  static DeleteRoomEventResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteRoomEventResult>(
          DeleteRoomEventResult.$_createMessage);
  static DeleteRoomEventResult? _defaultInstance;
}

class ListRoomEvents extends $pb.GeneratedMessage {
  factory ListRoomEvents() => ListRoomEvents._();

  ListRoomEvents._();

  factory ListRoomEvents.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListRoomEvents()..mergeFromBuffer(data, registry);
  factory ListRoomEvents.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListRoomEvents()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListRoomEvents',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ListRoomEvents.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListRoomEvents clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListRoomEvents copyWith(void Function(ListRoomEvents) updates) =>
      super.copyWith((message) => updates(message as ListRoomEvents))
          as ListRoomEvents;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListRoomEvents() / ListRoomEvents.new instead')
  static ListRoomEvents create() => ListRoomEvents._();
  static $pb.GeneratedMessage $_createMessage() => ListRoomEvents._();
  @$core.override
  ListRoomEvents createEmptyInstance() => ListRoomEvents._();
  @$core.pragma('dart2js:noInline')
  static ListRoomEvents getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ListRoomEvents>(
          ListRoomEvents.$_createMessage);
  static ListRoomEvents? _defaultInstance;
}

/// time_zone names the zone the local times use: an IANA name, or a description of the server's own zone.
class ListRoomEventsResult extends $pb.GeneratedMessage {
  factory ListRoomEventsResult({
    $core.Iterable<$0.RoomEvent>? events,
    $core.Iterable<$core.String>? activeIds,
    $core.String? timeZone,
    $core.String? nowLocal,
  }) {
    final result = ListRoomEventsResult._();
    if (events != null) result.events.addAll(events);
    if (activeIds != null) result.activeIds.addAll(activeIds);
    if (timeZone != null) result.timeZone = timeZone;
    if (nowLocal != null) result.nowLocal = nowLocal;
    return result;
  }

  ListRoomEventsResult._();

  factory ListRoomEventsResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListRoomEventsResult()..mergeFromBuffer(data, registry);
  factory ListRoomEventsResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListRoomEventsResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListRoomEventsResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ListRoomEventsResult.$_createMessage)
    ..pPM<$0.RoomEvent>(1, _omitFieldNames ? '' : 'events',
        subBuilder: $0.RoomEvent.$_createMessage)
    ..pPS(2, _omitFieldNames ? '' : 'activeIds')
    ..aOS(3, _omitFieldNames ? '' : 'timeZone')
    ..aOS(4, _omitFieldNames ? '' : 'nowLocal')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListRoomEventsResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListRoomEventsResult copyWith(void Function(ListRoomEventsResult) updates) =>
      super.copyWith((message) => updates(message as ListRoomEventsResult))
          as ListRoomEventsResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use ListRoomEventsResult() / ListRoomEventsResult.new instead')
  static ListRoomEventsResult create() => ListRoomEventsResult._();
  static $pb.GeneratedMessage $_createMessage() => ListRoomEventsResult._();
  @$core.override
  ListRoomEventsResult createEmptyInstance() => ListRoomEventsResult._();
  @$core.pragma('dart2js:noInline')
  static ListRoomEventsResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListRoomEventsResult>(
          ListRoomEventsResult.$_createMessage);
  static ListRoomEventsResult? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$0.RoomEvent> get events => $_getList(0);

  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get activeIds => $_getList(1);

  @$pb.TagNumber(3)
  $core.String get timeZone => $_getSZ(2);
  @$pb.TagNumber(3)
  set timeZone($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTimeZone() => $_has(2);
  @$pb.TagNumber(3)
  void clearTimeZone() => $_clearField(3);

  /// The room's wall clock now, YYYY-MM-DDTHH:MM.
  @$pb.TagNumber(4)
  $core.String get nowLocal => $_getSZ(3);
  @$pb.TagNumber(4)
  set nowLocal($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasNowLocal() => $_has(3);
  @$pb.TagNumber(4)
  void clearNowLocal() => $_clearField(4);
}

/// Deprecated: always INVALID.
class SetTrackSeasons extends $pb.GeneratedMessage {
  factory SetTrackSeasons({
    $0.TrackRef? track,
    $core.Iterable<$0.TrackSeason>? seasons,
  }) {
    final result = SetTrackSeasons._();
    if (track != null) result.track = track;
    if (seasons != null) result.seasons.addAll(seasons);
    return result;
  }

  SetTrackSeasons._();

  factory SetTrackSeasons.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTrackSeasons()..mergeFromBuffer(data, registry);
  factory SetTrackSeasons.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTrackSeasons()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetTrackSeasons',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetTrackSeasons.$_createMessage)
    ..aOM<$0.TrackRef>(1, _omitFieldNames ? '' : 'track',
        subBuilder: $0.TrackRef.$_createMessage)
    ..pPM<$0.TrackSeason>(2, _omitFieldNames ? '' : 'seasons',
        subBuilder: $0.TrackSeason.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTrackSeasons clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTrackSeasons copyWith(void Function(SetTrackSeasons) updates) =>
      super.copyWith((message) => updates(message as SetTrackSeasons))
          as SetTrackSeasons;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SetTrackSeasons() / SetTrackSeasons.new instead')
  static SetTrackSeasons create() => SetTrackSeasons._();
  static $pb.GeneratedMessage $_createMessage() => SetTrackSeasons._();
  @$core.override
  SetTrackSeasons createEmptyInstance() => SetTrackSeasons._();
  @$core.pragma('dart2js:noInline')
  static SetTrackSeasons getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SetTrackSeasons>(
          SetTrackSeasons.$_createMessage);
  static SetTrackSeasons? _defaultInstance;

  @$pb.TagNumber(1)
  $0.TrackRef get track => $_getN(0);
  @$pb.TagNumber(1)
  set track($0.TrackRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasTrack() => $_has(0);
  @$pb.TagNumber(1)
  void clearTrack() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.TrackRef ensureTrack() => $_ensure(0);

  @$pb.TagNumber(2)
  $pb.PbList<$0.TrackSeason> get seasons => $_getList(1);
}

class SetTrackSeasonsResult extends $pb.GeneratedMessage {
  factory SetTrackSeasonsResult() => SetTrackSeasonsResult._();

  SetTrackSeasonsResult._();

  factory SetTrackSeasonsResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTrackSeasonsResult()..mergeFromBuffer(data, registry);
  factory SetTrackSeasonsResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTrackSeasonsResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetTrackSeasonsResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetTrackSeasonsResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTrackSeasonsResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTrackSeasonsResult copyWith(
          void Function(SetTrackSeasonsResult) updates) =>
      super.copyWith((message) => updates(message as SetTrackSeasonsResult))
          as SetTrackSeasonsResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetTrackSeasonsResult() / SetTrackSeasonsResult.new instead')
  static SetTrackSeasonsResult create() => SetTrackSeasonsResult._();
  static $pb.GeneratedMessage $_createMessage() => SetTrackSeasonsResult._();
  @$core.override
  SetTrackSeasonsResult createEmptyInstance() => SetTrackSeasonsResult._();
  @$core.pragma('dart2js:noInline')
  static SetTrackSeasonsResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetTrackSeasonsResult>(
          SetTrackSeasonsResult.$_createMessage);
  static SetTrackSeasonsResult? _defaultInstance;
}

/// Library tags are lowercase slugs: 1-40 letters, digits or dashes. Anyone who may search can list them; changing
/// them needs a server owner.
class ListTags extends $pb.GeneratedMessage {
  factory ListTags() => ListTags._();

  ListTags._();

  factory ListTags.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListTags()..mergeFromBuffer(data, registry);
  factory ListTags.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListTags()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListTags',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ListTags.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListTags clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListTags copyWith(void Function(ListTags) updates) =>
      super.copyWith((message) => updates(message as ListTags)) as ListTags;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListTags() / ListTags.new instead')
  static ListTags create() => ListTags._();
  static $pb.GeneratedMessage $_createMessage() => ListTags._();
  @$core.override
  ListTags createEmptyInstance() => ListTags._();
  @$core.pragma('dart2js:noInline')
  static ListTags getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListTags>(ListTags.$_createMessage);
  static ListTags? _defaultInstance;
}

class ListTagsResult extends $pb.GeneratedMessage {
  factory ListTagsResult({
    $core.Iterable<LibraryTag>? tags,
  }) {
    final result = ListTagsResult._();
    if (tags != null) result.tags.addAll(tags);
    return result;
  }

  ListTagsResult._();

  factory ListTagsResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListTagsResult()..mergeFromBuffer(data, registry);
  factory ListTagsResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ListTagsResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListTagsResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ListTagsResult.$_createMessage)
    ..pPM<LibraryTag>(1, _omitFieldNames ? '' : 'tags',
        subBuilder: LibraryTag.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListTagsResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListTagsResult copyWith(void Function(ListTagsResult) updates) =>
      super.copyWith((message) => updates(message as ListTagsResult))
          as ListTagsResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ListTagsResult() / ListTagsResult.new instead')
  static ListTagsResult create() => ListTagsResult._();
  static $pb.GeneratedMessage $_createMessage() => ListTagsResult._();
  @$core.override
  ListTagsResult createEmptyInstance() => ListTagsResult._();
  @$core.pragma('dart2js:noInline')
  static ListTagsResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ListTagsResult>(
          ListTagsResult.$_createMessage);
  static ListTagsResult? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<LibraryTag> get tags => $_getList(0);
}

/// tracks counts the tag's live library tracks.
class LibraryTag extends $pb.GeneratedMessage {
  factory LibraryTag({
    $core.String? name,
    $core.bool? seasonal,
    $core.int? tracks,
  }) {
    final result = LibraryTag._();
    if (name != null) result.name = name;
    if (seasonal != null) result.seasonal = seasonal;
    if (tracks != null) result.tracks = tracks;
    return result;
  }

  LibraryTag._();

  factory LibraryTag.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LibraryTag()..mergeFromBuffer(data, registry);
  factory LibraryTag.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      LibraryTag()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'LibraryTag',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: LibraryTag.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aOB(2, _omitFieldNames ? '' : 'seasonal')
    ..aI(3, _omitFieldNames ? '' : 'tracks', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LibraryTag clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  LibraryTag copyWith(void Function(LibraryTag) updates) =>
      super.copyWith((message) => updates(message as LibraryTag)) as LibraryTag;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use LibraryTag() / LibraryTag.new instead')
  static LibraryTag create() => LibraryTag._();
  static $pb.GeneratedMessage $_createMessage() => LibraryTag._();
  @$core.override
  LibraryTag createEmptyInstance() => LibraryTag._();
  @$core.pragma('dart2js:noInline')
  static LibraryTag getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<LibraryTag>(LibraryTag.$_createMessage);
  static LibraryTag? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get seasonal => $_getBF(1);
  @$pb.TagNumber(2)
  set seasonal($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSeasonal() => $_has(1);
  @$pb.TagNumber(2)
  void clearSeasonal() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get tracks => $_getIZ(2);
  @$pb.TagNumber(3)
  set tracks($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTracks() => $_has(2);
  @$pb.TagNumber(3)
  void clearTracks() => $_clearField(3);
}

/// A seasonal tag holds its tracks back from filler unless an active event's season tags name it. CONFLICT when the
/// tag exists.
class CreateTag extends $pb.GeneratedMessage {
  factory CreateTag({
    $core.String? name,
    $core.bool? seasonal,
  }) {
    final result = CreateTag._();
    if (name != null) result.name = name;
    if (seasonal != null) result.seasonal = seasonal;
    return result;
  }

  CreateTag._();

  factory CreateTag.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateTag()..mergeFromBuffer(data, registry);
  factory CreateTag.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateTag()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateTag',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: CreateTag.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aOB(2, _omitFieldNames ? '' : 'seasonal')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateTag clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateTag copyWith(void Function(CreateTag) updates) =>
      super.copyWith((message) => updates(message as CreateTag)) as CreateTag;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CreateTag() / CreateTag.new instead')
  static CreateTag create() => CreateTag._();
  static $pb.GeneratedMessage $_createMessage() => CreateTag._();
  @$core.override
  CreateTag createEmptyInstance() => CreateTag._();
  @$core.pragma('dart2js:noInline')
  static CreateTag getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreateTag>(CreateTag.$_createMessage);
  static CreateTag? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get seasonal => $_getBF(1);
  @$pb.TagNumber(2)
  set seasonal($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSeasonal() => $_has(1);
  @$pb.TagNumber(2)
  void clearSeasonal() => $_clearField(2);
}

class CreateTagResult extends $pb.GeneratedMessage {
  factory CreateTagResult() => CreateTagResult._();

  CreateTagResult._();

  factory CreateTagResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateTagResult()..mergeFromBuffer(data, registry);
  factory CreateTagResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      CreateTagResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreateTagResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: CreateTagResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateTagResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreateTagResult copyWith(void Function(CreateTagResult) updates) =>
      super.copyWith((message) => updates(message as CreateTagResult))
          as CreateTagResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use CreateTagResult() / CreateTagResult.new instead')
  static CreateTagResult create() => CreateTagResult._();
  static $pb.GeneratedMessage $_createMessage() => CreateTagResult._();
  @$core.override
  CreateTagResult createEmptyInstance() => CreateTagResult._();
  @$core.pragma('dart2js:noInline')
  static CreateTagResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<CreateTagResult>(
          CreateTagResult.$_createMessage);
  static CreateTagResult? _defaultInstance;
}

enum TagTarget_Target { track, node, notSet }

/// A library track, or every live library track under a node. At most 500 targets, covering at most 5000 tracks.
class TagTarget extends $pb.GeneratedMessage {
  factory TagTarget({
    $0.TrackRef? track,
    BrowseNode? node,
  }) {
    final result = TagTarget._();
    if (track != null) result.track = track;
    if (node != null) result.node = node;
    return result;
  }

  TagTarget._();

  factory TagTarget.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TagTarget()..mergeFromBuffer(data, registry);
  factory TagTarget.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TagTarget()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, TagTarget_Target> _TagTarget_TargetByTag = {
    1: TagTarget_Target.track,
    2: TagTarget_Target.node,
    0: TagTarget_Target.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TagTarget',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: TagTarget.$_createMessage)
    ..oo(0, [1, 2])
    ..aOM<$0.TrackRef>(1, _omitFieldNames ? '' : 'track',
        subBuilder: $0.TrackRef.$_createMessage)
    ..aOM<BrowseNode>(2, _omitFieldNames ? '' : 'node',
        subBuilder: BrowseNode.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TagTarget clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TagTarget copyWith(void Function(TagTarget) updates) =>
      super.copyWith((message) => updates(message as TagTarget)) as TagTarget;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TagTarget() / TagTarget.new instead')
  static TagTarget create() => TagTarget._();
  static $pb.GeneratedMessage $_createMessage() => TagTarget._();
  @$core.override
  TagTarget createEmptyInstance() => TagTarget._();
  @$core.pragma('dart2js:noInline')
  static TagTarget getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TagTarget>(TagTarget.$_createMessage);
  static TagTarget? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  TagTarget_Target whichTarget() => _TagTarget_TargetByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  void clearTarget() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $0.TrackRef get track => $_getN(0);
  @$pb.TagNumber(1)
  set track($0.TrackRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasTrack() => $_has(0);
  @$pb.TagNumber(1)
  void clearTrack() => $_clearField(1);
  @$pb.TagNumber(1)
  $0.TrackRef ensureTrack() => $_ensure(0);

  @$pb.TagNumber(2)
  BrowseNode get node => $_getN(1);
  @$pb.TagNumber(2)
  set node(BrowseNode value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasNode() => $_has(1);
  @$pb.TagNumber(2)
  void clearNode() => $_clearField(2);
  @$pb.TagNumber(2)
  BrowseNode ensureNode() => $_ensure(1);
}

/// Adds and removes tags on the targets' tracks; an added tag that doesn't exist is created, not seasonal. A track
/// carries at most 32 tags.
class ApplyTags extends $pb.GeneratedMessage {
  factory ApplyTags({
    $core.Iterable<TagTarget>? targets,
    $core.Iterable<$core.String>? add,
    $core.Iterable<$core.String>? remove,
  }) {
    final result = ApplyTags._();
    if (targets != null) result.targets.addAll(targets);
    if (add != null) result.add.addAll(add);
    if (remove != null) result.remove.addAll(remove);
    return result;
  }

  ApplyTags._();

  factory ApplyTags.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ApplyTags()..mergeFromBuffer(data, registry);
  factory ApplyTags.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ApplyTags()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ApplyTags',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ApplyTags.$_createMessage)
    ..pPM<TagTarget>(1, _omitFieldNames ? '' : 'targets',
        subBuilder: TagTarget.$_createMessage)
    ..pPS(2, _omitFieldNames ? '' : 'add')
    ..pPS(3, _omitFieldNames ? '' : 'remove')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplyTags clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplyTags copyWith(void Function(ApplyTags) updates) =>
      super.copyWith((message) => updates(message as ApplyTags)) as ApplyTags;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ApplyTags() / ApplyTags.new instead')
  static ApplyTags create() => ApplyTags._();
  static $pb.GeneratedMessage $_createMessage() => ApplyTags._();
  @$core.override
  ApplyTags createEmptyInstance() => ApplyTags._();
  @$core.pragma('dart2js:noInline')
  static ApplyTags getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ApplyTags>(ApplyTags.$_createMessage);
  static ApplyTags? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<TagTarget> get targets => $_getList(0);

  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get add => $_getList(1);

  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get remove => $_getList(2);
}

class ApplyTagsResult extends $pb.GeneratedMessage {
  factory ApplyTagsResult({
    $core.int? tracks,
  }) {
    final result = ApplyTagsResult._();
    if (tracks != null) result.tracks = tracks;
    return result;
  }

  ApplyTagsResult._();

  factory ApplyTagsResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ApplyTagsResult()..mergeFromBuffer(data, registry);
  factory ApplyTagsResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      ApplyTagsResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ApplyTagsResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: ApplyTagsResult.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'tracks', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplyTagsResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplyTagsResult copyWith(void Function(ApplyTagsResult) updates) =>
      super.copyWith((message) => updates(message as ApplyTagsResult))
          as ApplyTagsResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use ApplyTagsResult() / ApplyTagsResult.new instead')
  static ApplyTagsResult create() => ApplyTagsResult._();
  static $pb.GeneratedMessage $_createMessage() => ApplyTagsResult._();
  @$core.override
  ApplyTagsResult createEmptyInstance() => ApplyTagsResult._();
  @$core.pragma('dart2js:noInline')
  static ApplyTagsResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<ApplyTagsResult>(
          ApplyTagsResult.$_createMessage);
  static ApplyTagsResult? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get tracks => $_getIZ(0);
  @$pb.TagNumber(1)
  set tracks($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTracks() => $_has(0);
  @$pb.TagNumber(1)
  void clearTracks() => $_clearField(1);
}

/// How many tracks the targets cover, and how many of them carry each tag.
class TagSummary extends $pb.GeneratedMessage {
  factory TagSummary({
    $core.Iterable<TagTarget>? targets,
  }) {
    final result = TagSummary._();
    if (targets != null) result.targets.addAll(targets);
    return result;
  }

  TagSummary._();

  factory TagSummary.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TagSummary()..mergeFromBuffer(data, registry);
  factory TagSummary.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TagSummary()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TagSummary',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: TagSummary.$_createMessage)
    ..pPM<TagTarget>(1, _omitFieldNames ? '' : 'targets',
        subBuilder: TagTarget.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TagSummary clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TagSummary copyWith(void Function(TagSummary) updates) =>
      super.copyWith((message) => updates(message as TagSummary)) as TagSummary;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TagSummary() / TagSummary.new instead')
  static TagSummary create() => TagSummary._();
  static $pb.GeneratedMessage $_createMessage() => TagSummary._();
  @$core.override
  TagSummary createEmptyInstance() => TagSummary._();
  @$core.pragma('dart2js:noInline')
  static TagSummary getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TagSummary>(TagSummary.$_createMessage);
  static TagSummary? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<TagTarget> get targets => $_getList(0);
}

class TagSummaryResult extends $pb.GeneratedMessage {
  factory TagSummaryResult({
    $core.int? tracks,
    $core.Iterable<TagCount>? tags,
  }) {
    final result = TagSummaryResult._();
    if (tracks != null) result.tracks = tracks;
    if (tags != null) result.tags.addAll(tags);
    return result;
  }

  TagSummaryResult._();

  factory TagSummaryResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TagSummaryResult()..mergeFromBuffer(data, registry);
  factory TagSummaryResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TagSummaryResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TagSummaryResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: TagSummaryResult.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'tracks', fieldType: $pb.PbFieldType.OU3)
    ..pPM<TagCount>(2, _omitFieldNames ? '' : 'tags',
        subBuilder: TagCount.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TagSummaryResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TagSummaryResult copyWith(void Function(TagSummaryResult) updates) =>
      super.copyWith((message) => updates(message as TagSummaryResult))
          as TagSummaryResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TagSummaryResult() / TagSummaryResult.new instead')
  static TagSummaryResult create() => TagSummaryResult._();
  static $pb.GeneratedMessage $_createMessage() => TagSummaryResult._();
  @$core.override
  TagSummaryResult createEmptyInstance() => TagSummaryResult._();
  @$core.pragma('dart2js:noInline')
  static TagSummaryResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<TagSummaryResult>(
          TagSummaryResult.$_createMessage);
  static TagSummaryResult? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get tracks => $_getIZ(0);
  @$pb.TagNumber(1)
  set tracks($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTracks() => $_has(0);
  @$pb.TagNumber(1)
  void clearTracks() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<TagCount> get tags => $_getList(1);
}

class TagCount extends $pb.GeneratedMessage {
  factory TagCount({
    $core.String? name,
    $core.int? tracks,
  }) {
    final result = TagCount._();
    if (name != null) result.name = name;
    if (tracks != null) result.tracks = tracks;
    return result;
  }

  TagCount._();

  factory TagCount.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TagCount()..mergeFromBuffer(data, registry);
  factory TagCount.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TagCount()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TagCount',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: TagCount.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aI(2, _omitFieldNames ? '' : 'tracks', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TagCount clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TagCount copyWith(void Function(TagCount) updates) =>
      super.copyWith((message) => updates(message as TagCount)) as TagCount;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TagCount() / TagCount.new instead')
  static TagCount create() => TagCount._();
  static $pb.GeneratedMessage $_createMessage() => TagCount._();
  @$core.override
  TagCount createEmptyInstance() => TagCount._();
  @$core.pragma('dart2js:noInline')
  static TagCount getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TagCount>(TagCount.$_createMessage);
  static TagCount? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get tracks => $_getIZ(1);
  @$pb.TagNumber(2)
  set tracks($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTracks() => $_has(1);
  @$pb.TagNumber(2)
  void clearTracks() => $_clearField(2);
}

/// Renaming to an existing tag merges into it, keeping that tag's seasonal flag. Room events' season tags and room
/// tag filters follow; CONFLICT when a room's filter keeps filler to one of the two tags and out of the other.
class RenameTag extends $pb.GeneratedMessage {
  factory RenameTag({
    $core.String? from,
    $core.String? to,
  }) {
    final result = RenameTag._();
    if (from != null) result.from = from;
    if (to != null) result.to = to;
    return result;
  }

  RenameTag._();

  factory RenameTag.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameTag()..mergeFromBuffer(data, registry);
  factory RenameTag.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameTag()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RenameTag',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: RenameTag.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'from')
    ..aOS(2, _omitFieldNames ? '' : 'to')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameTag clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameTag copyWith(void Function(RenameTag) updates) =>
      super.copyWith((message) => updates(message as RenameTag)) as RenameTag;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RenameTag() / RenameTag.new instead')
  static RenameTag create() => RenameTag._();
  static $pb.GeneratedMessage $_createMessage() => RenameTag._();
  @$core.override
  RenameTag createEmptyInstance() => RenameTag._();
  @$core.pragma('dart2js:noInline')
  static RenameTag getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RenameTag>(RenameTag.$_createMessage);
  static RenameTag? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get from => $_getSZ(0);
  @$pb.TagNumber(1)
  set from($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasFrom() => $_has(0);
  @$pb.TagNumber(1)
  void clearFrom() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get to => $_getSZ(1);
  @$pb.TagNumber(2)
  set to($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasTo() => $_has(1);
  @$pb.TagNumber(2)
  void clearTo() => $_clearField(2);
}

class RenameTagResult extends $pb.GeneratedMessage {
  factory RenameTagResult({
    $core.bool? merged,
  }) {
    final result = RenameTagResult._();
    if (merged != null) result.merged = merged;
    return result;
  }

  RenameTagResult._();

  factory RenameTagResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameTagResult()..mergeFromBuffer(data, registry);
  factory RenameTagResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RenameTagResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RenameTagResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: RenameTagResult.$_createMessage)
    ..aOB(1, _omitFieldNames ? '' : 'merged')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameTagResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RenameTagResult copyWith(void Function(RenameTagResult) updates) =>
      super.copyWith((message) => updates(message as RenameTagResult))
          as RenameTagResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use RenameTagResult() / RenameTagResult.new instead')
  static RenameTagResult create() => RenameTagResult._();
  static $pb.GeneratedMessage $_createMessage() => RenameTagResult._();
  @$core.override
  RenameTagResult createEmptyInstance() => RenameTagResult._();
  @$core.pragma('dart2js:noInline')
  static RenameTagResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RenameTagResult>(
          RenameTagResult.$_createMessage);
  static RenameTagResult? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get merged => $_getBF(0);
  @$pb.TagNumber(1)
  set merged($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMerged() => $_has(0);
  @$pb.TagNumber(1)
  void clearMerged() => $_clearField(1);
}

/// Removes the tag from its tracks, room tag filters and room events' season tags. CONFLICT when it is the last
/// tag a room's filter keeps filler to.
class DeleteTag extends $pb.GeneratedMessage {
  factory DeleteTag({
    $core.String? name,
  }) {
    final result = DeleteTag._();
    if (name != null) result.name = name;
    return result;
  }

  DeleteTag._();

  factory DeleteTag.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteTag()..mergeFromBuffer(data, registry);
  factory DeleteTag.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteTag()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteTag',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: DeleteTag.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteTag clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteTag copyWith(void Function(DeleteTag) updates) =>
      super.copyWith((message) => updates(message as DeleteTag)) as DeleteTag;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use DeleteTag() / DeleteTag.new instead')
  static DeleteTag create() => DeleteTag._();
  static $pb.GeneratedMessage $_createMessage() => DeleteTag._();
  @$core.override
  DeleteTag createEmptyInstance() => DeleteTag._();
  @$core.pragma('dart2js:noInline')
  static DeleteTag getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteTag>(DeleteTag.$_createMessage);
  static DeleteTag? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);
}

class DeleteTagResult extends $pb.GeneratedMessage {
  factory DeleteTagResult() => DeleteTagResult._();

  DeleteTagResult._();

  factory DeleteTagResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteTagResult()..mergeFromBuffer(data, registry);
  factory DeleteTagResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      DeleteTagResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteTagResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: DeleteTagResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteTagResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteTagResult copyWith(void Function(DeleteTagResult) updates) =>
      super.copyWith((message) => updates(message as DeleteTagResult))
          as DeleteTagResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use DeleteTagResult() / DeleteTagResult.new instead')
  static DeleteTagResult create() => DeleteTagResult._();
  static $pb.GeneratedMessage $_createMessage() => DeleteTagResult._();
  @$core.override
  DeleteTagResult createEmptyInstance() => DeleteTagResult._();
  @$core.pragma('dart2js:noInline')
  static DeleteTagResult getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<DeleteTagResult>(
          DeleteTagResult.$_createMessage);
  static DeleteTagResult? _defaultInstance;
}

class SetTagSeasonal extends $pb.GeneratedMessage {
  factory SetTagSeasonal({
    $core.String? name,
    $core.bool? seasonal,
  }) {
    final result = SetTagSeasonal._();
    if (name != null) result.name = name;
    if (seasonal != null) result.seasonal = seasonal;
    return result;
  }

  SetTagSeasonal._();

  factory SetTagSeasonal.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTagSeasonal()..mergeFromBuffer(data, registry);
  factory SetTagSeasonal.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTagSeasonal()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetTagSeasonal',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetTagSeasonal.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aOB(2, _omitFieldNames ? '' : 'seasonal')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTagSeasonal clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTagSeasonal copyWith(void Function(SetTagSeasonal) updates) =>
      super.copyWith((message) => updates(message as SetTagSeasonal))
          as SetTagSeasonal;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SetTagSeasonal() / SetTagSeasonal.new instead')
  static SetTagSeasonal create() => SetTagSeasonal._();
  static $pb.GeneratedMessage $_createMessage() => SetTagSeasonal._();
  @$core.override
  SetTagSeasonal createEmptyInstance() => SetTagSeasonal._();
  @$core.pragma('dart2js:noInline')
  static SetTagSeasonal getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SetTagSeasonal>(
          SetTagSeasonal.$_createMessage);
  static SetTagSeasonal? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get seasonal => $_getBF(1);
  @$pb.TagNumber(2)
  set seasonal($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSeasonal() => $_has(1);
  @$pb.TagNumber(2)
  void clearSeasonal() => $_clearField(2);
}

class SetTagSeasonalResult extends $pb.GeneratedMessage {
  factory SetTagSeasonalResult() => SetTagSeasonalResult._();

  SetTagSeasonalResult._();

  factory SetTagSeasonalResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTagSeasonalResult()..mergeFromBuffer(data, registry);
  factory SetTagSeasonalResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetTagSeasonalResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetTagSeasonalResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetTagSeasonalResult.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTagSeasonalResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetTagSeasonalResult copyWith(void Function(SetTagSeasonalResult) updates) =>
      super.copyWith((message) => updates(message as SetTagSeasonalResult))
          as SetTagSeasonalResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated(
      'Use SetTagSeasonalResult() / SetTagSeasonalResult.new instead')
  static SetTagSeasonalResult create() => SetTagSeasonalResult._();
  static $pb.GeneratedMessage $_createMessage() => SetTagSeasonalResult._();
  @$core.override
  SetTagSeasonalResult createEmptyInstance() => SetTagSeasonalResult._();
  @$core.pragma('dart2js:noInline')
  static SetTagSeasonalResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetTagSeasonalResult>(
          SetTagSeasonalResult.$_createMessage);
  static SetTagSeasonalResult? _defaultInstance;
}

/// Needs room management.
class GetRoomTagFilter extends $pb.GeneratedMessage {
  factory GetRoomTagFilter() => GetRoomTagFilter._();

  GetRoomTagFilter._();

  factory GetRoomTagFilter.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetRoomTagFilter()..mergeFromBuffer(data, registry);
  factory GetRoomTagFilter.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GetRoomTagFilter()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GetRoomTagFilter',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: GetRoomTagFilter.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRoomTagFilter clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GetRoomTagFilter copyWith(void Function(GetRoomTagFilter) updates) =>
      super.copyWith((message) => updates(message as GetRoomTagFilter))
          as GetRoomTagFilter;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GetRoomTagFilter() / GetRoomTagFilter.new instead')
  static GetRoomTagFilter create() => GetRoomTagFilter._();
  static $pb.GeneratedMessage $_createMessage() => GetRoomTagFilter._();
  @$core.override
  GetRoomTagFilter createEmptyInstance() => GetRoomTagFilter._();
  @$core.pragma('dart2js:noInline')
  static GetRoomTagFilter getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<GetRoomTagFilter>(
          GetRoomTagFilter.$_createMessage);
  static GetRoomTagFilter? _defaultInstance;
}

/// Filler is drawn only from tracks with any of the only tags (any track when empty) and never from tracks with any
/// of the never tags; requests are not filtered. Tags must exist, appear once, and number at most 32 per list.
class SetRoomTagFilter extends $pb.GeneratedMessage {
  factory SetRoomTagFilter({
    $core.Iterable<$core.String>? only,
    $core.Iterable<$core.String>? never,
  }) {
    final result = SetRoomTagFilter._();
    if (only != null) result.only.addAll(only);
    if (never != null) result.never.addAll(never);
    return result;
  }

  SetRoomTagFilter._();

  factory SetRoomTagFilter.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetRoomTagFilter()..mergeFromBuffer(data, registry);
  factory SetRoomTagFilter.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SetRoomTagFilter()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetRoomTagFilter',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SetRoomTagFilter.$_createMessage)
    ..pPS(1, _omitFieldNames ? '' : 'only')
    ..pPS(2, _omitFieldNames ? '' : 'never')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetRoomTagFilter clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetRoomTagFilter copyWith(void Function(SetRoomTagFilter) updates) =>
      super.copyWith((message) => updates(message as SetRoomTagFilter))
          as SetRoomTagFilter;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SetRoomTagFilter() / SetRoomTagFilter.new instead')
  static SetRoomTagFilter create() => SetRoomTagFilter._();
  static $pb.GeneratedMessage $_createMessage() => SetRoomTagFilter._();
  @$core.override
  SetRoomTagFilter createEmptyInstance() => SetRoomTagFilter._();
  @$core.pragma('dart2js:noInline')
  static SetRoomTagFilter getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SetRoomTagFilter>(
          SetRoomTagFilter.$_createMessage);
  static SetRoomTagFilter? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get only => $_getList(0);

  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get never => $_getList(1);
}

/// matching counts the library tracks the room could draw as filler now, ignoring its shuffle cycle and queue.
class RoomTagFilterResult extends $pb.GeneratedMessage {
  factory RoomTagFilterResult({
    $core.Iterable<$core.String>? only,
    $core.Iterable<$core.String>? never,
    $core.int? matching,
  }) {
    final result = RoomTagFilterResult._();
    if (only != null) result.only.addAll(only);
    if (never != null) result.never.addAll(never);
    if (matching != null) result.matching = matching;
    return result;
  }

  RoomTagFilterResult._();

  factory RoomTagFilterResult.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomTagFilterResult()..mergeFromBuffer(data, registry);
  factory RoomTagFilterResult.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      RoomTagFilterResult()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RoomTagFilterResult',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: RoomTagFilterResult.$_createMessage)
    ..pPS(1, _omitFieldNames ? '' : 'only')
    ..pPS(2, _omitFieldNames ? '' : 'never')
    ..aI(3, _omitFieldNames ? '' : 'matching', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomTagFilterResult clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RoomTagFilterResult copyWith(void Function(RoomTagFilterResult) updates) =>
      super.copyWith((message) => updates(message as RoomTagFilterResult))
          as RoomTagFilterResult;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core
      .Deprecated('Use RoomTagFilterResult() / RoomTagFilterResult.new instead')
  static RoomTagFilterResult create() => RoomTagFilterResult._();
  static $pb.GeneratedMessage $_createMessage() => RoomTagFilterResult._();
  @$core.override
  RoomTagFilterResult createEmptyInstance() => RoomTagFilterResult._();
  @$core.pragma('dart2js:noInline')
  static RoomTagFilterResult getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RoomTagFilterResult>(
          RoomTagFilterResult.$_createMessage);
  static RoomTagFilterResult? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get only => $_getList(0);

  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get never => $_getList(1);

  @$pb.TagNumber(3)
  $core.int get matching => $_getIZ(2);
  @$pb.TagNumber(3)
  set matching($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasMatching() => $_has(2);
  @$pb.TagNumber(3)
  void clearMatching() => $_clearField(3);
}

/// Non-merged searches also fill tracks, total and page from their single group.
class SearchResult extends $pb.GeneratedMessage {
  factory SearchResult({
    $core.Iterable<$0.Track>? tracks,
    $core.int? total,
    $core.int? page,
    $core.Iterable<SearchGroup>? groups,
  }) {
    final result = SearchResult._();
    if (tracks != null) result.tracks.addAll(tracks);
    if (total != null) result.total = total;
    if (page != null) result.page = page;
    if (groups != null) result.groups.addAll(groups);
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
    ..pPM<SearchGroup>(4, _omitFieldNames ? '' : 'groups',
        subBuilder: SearchGroup.$_createMessage)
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

  @$pb.TagNumber(4)
  $pb.PbList<SearchGroup> get groups => $_getList(3);
}

class SearchGroup extends $pb.GeneratedMessage {
  factory SearchGroup({
    $core.String? source,
    $core.String? label,
    $core.Iterable<$0.Track>? tracks,
    $core.bool? more,
    SearchGroupStatus? status,
    $core.String? detail,
    $core.Iterable<LibraryNode>? nodes,
  }) {
    final result = SearchGroup._();
    if (source != null) result.source = source;
    if (label != null) result.label = label;
    if (tracks != null) result.tracks.addAll(tracks);
    if (more != null) result.more = more;
    if (status != null) result.status = status;
    if (detail != null) result.detail = detail;
    if (nodes != null) result.nodes.addAll(nodes);
    return result;
  }

  SearchGroup._();

  factory SearchGroup.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchGroup()..mergeFromBuffer(data, registry);
  factory SearchGroup.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SearchGroup()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SearchGroup',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: SearchGroup.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'source')
    ..aOS(2, _omitFieldNames ? '' : 'label')
    ..pPM<$0.Track>(3, _omitFieldNames ? '' : 'tracks',
        subBuilder: $0.Track.$_createMessage)
    ..aOB(4, _omitFieldNames ? '' : 'more')
    ..aE<SearchGroupStatus>(5, _omitFieldNames ? '' : 'status',
        enumValues: SearchGroupStatus.values)
    ..aOS(6, _omitFieldNames ? '' : 'detail')
    ..pPM<LibraryNode>(7, _omitFieldNames ? '' : 'nodes',
        subBuilder: LibraryNode.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchGroup clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SearchGroup copyWith(void Function(SearchGroup) updates) =>
      super.copyWith((message) => updates(message as SearchGroup))
          as SearchGroup;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SearchGroup() / SearchGroup.new instead')
  static SearchGroup create() => SearchGroup._();
  static $pb.GeneratedMessage $_createMessage() => SearchGroup._();
  @$core.override
  SearchGroup createEmptyInstance() => SearchGroup._();
  @$core.pragma('dart2js:noInline')
  static SearchGroup getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SearchGroup>(
          SearchGroup.$_createMessage);
  static SearchGroup? _defaultInstance;

  /// "library" or a source id; page it with Search.source.
  @$pb.TagNumber(1)
  $core.String get source => $_getSZ(0);
  @$pb.TagNumber(1)
  set source($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get label => $_getSZ(1);
  @$pb.TagNumber(2)
  set label($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLabel() => $_has(1);
  @$pb.TagNumber(2)
  void clearLabel() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<$0.Track> get tracks => $_getList(2);

  @$pb.TagNumber(4)
  $core.bool get more => $_getBF(3);
  @$pb.TagNumber(4)
  set more($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMore() => $_has(3);
  @$pb.TagNumber(4)
  void clearMore() => $_clearField(4);

  @$pb.TagNumber(5)
  SearchGroupStatus get status => $_getN(4);
  @$pb.TagNumber(5)
  set status(SearchGroupStatus value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasStatus() => $_has(4);
  @$pb.TagNumber(5)
  void clearStatus() => $_clearField(5);

  /// Why the source can't answer, for UNAVAILABLE.
  @$pb.TagNumber(6)
  $core.String get detail => $_getSZ(5);
  @$pb.TagNumber(6)
  set detail($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasDetail() => $_has(5);
  @$pb.TagNumber(6)
  void clearDetail() => $_clearField(6);

  /// Matching artists, then albums, on the first page only; open them with Browse.source.
  @$pb.TagNumber(7)
  $pb.PbList<LibraryNode> get nodes => $_getList(6);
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
