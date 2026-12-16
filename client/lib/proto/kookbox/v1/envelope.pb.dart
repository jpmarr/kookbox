// This is a generated file - do not edit.
//
// Generated from kookbox/v1/envelope.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'command.pb.dart' as $0;
import 'event.pb.dart' as $1;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'envelope.pbenum.dart';

enum Envelope_Body { command, result, event, notSet }

/// Field numbers 1 (protocol) and 12 (event) are frozen across major versions.
class Envelope extends $pb.GeneratedMessage {
  factory Envelope({
    $core.int? protocol,
    $0.Command? command,
    $0.Result? result,
    $1.Event? event,
  }) {
    final result$ = Envelope._();
    if (protocol != null) result$.protocol = protocol;
    if (command != null) result$.command = command;
    if (result != null) result$.result = result;
    if (event != null) result$.event = event;
    return result$;
  }

  Envelope._();

  factory Envelope.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Envelope()..mergeFromBuffer(data, registry);
  factory Envelope.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Envelope()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Envelope_Body> _Envelope_BodyByTag = {
    10: Envelope_Body.command,
    11: Envelope_Body.result,
    12: Envelope_Body.event,
    0: Envelope_Body.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Envelope',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'kookbox.v1'),
      createEmptyInstance: Envelope.$_createMessage)
    ..oo(0, [10, 11, 12])
    ..aI(1, _omitFieldNames ? '' : 'protocol', fieldType: $pb.PbFieldType.OU3)
    ..aOM<$0.Command>(10, _omitFieldNames ? '' : 'command',
        subBuilder: $0.Command.$_createMessage)
    ..aOM<$0.Result>(11, _omitFieldNames ? '' : 'result',
        subBuilder: $0.Result.$_createMessage)
    ..aOM<$1.Event>(12, _omitFieldNames ? '' : 'event',
        subBuilder: $1.Event.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Envelope clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Envelope copyWith(void Function(Envelope) updates) =>
      super.copyWith((message) => updates(message as Envelope)) as Envelope;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Envelope() / Envelope.new instead')
  static Envelope create() => Envelope._();
  static $pb.GeneratedMessage $_createMessage() => Envelope._();
  @$core.override
  Envelope createEmptyInstance() => Envelope._();
  @$core.pragma('dart2js:noInline')
  static Envelope getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Envelope>(Envelope.$_createMessage);
  static Envelope? _defaultInstance;

  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  Envelope_Body whichBody() => _Envelope_BodyByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(10)
  @$pb.TagNumber(11)
  @$pb.TagNumber(12)
  void clearBody() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $core.int get protocol => $_getIZ(0);
  @$pb.TagNumber(1)
  set protocol($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasProtocol() => $_has(0);
  @$pb.TagNumber(1)
  void clearProtocol() => $_clearField(1);

  @$pb.TagNumber(10)
  $0.Command get command => $_getN(1);
  @$pb.TagNumber(10)
  set command($0.Command value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasCommand() => $_has(1);
  @$pb.TagNumber(10)
  void clearCommand() => $_clearField(10);
  @$pb.TagNumber(10)
  $0.Command ensureCommand() => $_ensure(1);

  @$pb.TagNumber(11)
  $0.Result get result => $_getN(2);
  @$pb.TagNumber(11)
  set result($0.Result value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasResult() => $_has(2);
  @$pb.TagNumber(11)
  void clearResult() => $_clearField(11);
  @$pb.TagNumber(11)
  $0.Result ensureResult() => $_ensure(2);

  @$pb.TagNumber(12)
  $1.Event get event => $_getN(3);
  @$pb.TagNumber(12)
  set event($1.Event value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasEvent() => $_has(3);
  @$pb.TagNumber(12)
  void clearEvent() => $_clearField(12);
  @$pb.TagNumber(12)
  $1.Event ensureEvent() => $_ensure(3);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
