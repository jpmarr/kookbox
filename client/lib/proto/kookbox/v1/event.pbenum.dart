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

import 'package:protobuf/protobuf.dart' as $pb;

class QueueChangeReason extends $pb.ProtobufEnum {
  static const QueueChangeReason QUEUE_CHANGE_REASON_UNSPECIFIED =
      QueueChangeReason._(
          0, _omitEnumNames ? '' : 'QUEUE_CHANGE_REASON_UNSPECIFIED');
  static const QueueChangeReason QUEUE_CHANGE_REASON_TRACK_PLAYING_CHANGED =
      QueueChangeReason._(
          1, _omitEnumNames ? '' : 'QUEUE_CHANGE_REASON_TRACK_PLAYING_CHANGED');
  static const QueueChangeReason QUEUE_CHANGE_REASON_TRACK_SKIPPED =
      QueueChangeReason._(
          2, _omitEnumNames ? '' : 'QUEUE_CHANGE_REASON_TRACK_SKIPPED');
  static const QueueChangeReason QUEUE_CHANGE_REASON_TRACK_ERRORED =
      QueueChangeReason._(
          3, _omitEnumNames ? '' : 'QUEUE_CHANGE_REASON_TRACK_ERRORED');
  static const QueueChangeReason QUEUE_CHANGE_REASON_TRACK_VOTED =
      QueueChangeReason._(
          4, _omitEnumNames ? '' : 'QUEUE_CHANGE_REASON_TRACK_VOTED');
  static const QueueChangeReason QUEUE_CHANGE_REASON_TRACK_REQUESTED =
      QueueChangeReason._(
          5, _omitEnumNames ? '' : 'QUEUE_CHANGE_REASON_TRACK_REQUESTED');
  static const QueueChangeReason QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED =
      QueueChangeReason._(6,
          _omitEnumNames ? '' : 'QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED');
  static const QueueChangeReason QUEUE_CHANGE_REASON_UPCOMING_TRACK_VOTED =
      QueueChangeReason._(
          7, _omitEnumNames ? '' : 'QUEUE_CHANGE_REASON_UPCOMING_TRACK_VOTED');
  static const QueueChangeReason QUEUE_CHANGE_REASON_FILLER =
      QueueChangeReason._(
          8, _omitEnumNames ? '' : 'QUEUE_CHANGE_REASON_FILLER');
  static const QueueChangeReason
      QUEUE_CHANGE_REASON_UPCOMING_REPLACED_WITH_REQUEST = QueueChangeReason._(
          9,
          _omitEnumNames
              ? ''
              : 'QUEUE_CHANGE_REASON_UPCOMING_REPLACED_WITH_REQUEST');
  static const QueueChangeReason QUEUE_CHANGE_REASON_TRACK_BANNED =
      QueueChangeReason._(
          10, _omitEnumNames ? '' : 'QUEUE_CHANGE_REASON_TRACK_BANNED');
  static const QueueChangeReason QUEUE_CHANGE_REASON_DEDICATION_CLEARED =
      QueueChangeReason._(
          11, _omitEnumNames ? '' : 'QUEUE_CHANGE_REASON_DEDICATION_CLEARED');

  static const $core.List<QueueChangeReason> values = <QueueChangeReason>[
    QUEUE_CHANGE_REASON_UNSPECIFIED,
    QUEUE_CHANGE_REASON_TRACK_PLAYING_CHANGED,
    QUEUE_CHANGE_REASON_TRACK_SKIPPED,
    QUEUE_CHANGE_REASON_TRACK_ERRORED,
    QUEUE_CHANGE_REASON_TRACK_VOTED,
    QUEUE_CHANGE_REASON_TRACK_REQUESTED,
    QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED,
    QUEUE_CHANGE_REASON_UPCOMING_TRACK_VOTED,
    QUEUE_CHANGE_REASON_FILLER,
    QUEUE_CHANGE_REASON_UPCOMING_REPLACED_WITH_REQUEST,
    QUEUE_CHANGE_REASON_TRACK_BANNED,
    QUEUE_CHANGE_REASON_DEDICATION_CLEARED,
  ];

  static final $core.List<QueueChangeReason?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 11);
  static QueueChangeReason? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const QueueChangeReason._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
