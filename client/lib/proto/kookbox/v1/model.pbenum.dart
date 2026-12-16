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

class VoteChoice extends $pb.ProtobufEnum {
  static const VoteChoice VOTE_CHOICE_UNSPECIFIED =
      VoteChoice._(0, _omitEnumNames ? '' : 'VOTE_CHOICE_UNSPECIFIED');
  static const VoteChoice VOTE_CHOICE_KEEP =
      VoteChoice._(1, _omitEnumNames ? '' : 'VOTE_CHOICE_KEEP');
  static const VoteChoice VOTE_CHOICE_SKIP =
      VoteChoice._(2, _omitEnumNames ? '' : 'VOTE_CHOICE_SKIP');

  static const $core.List<VoteChoice> values = <VoteChoice>[
    VOTE_CHOICE_UNSPECIFIED,
    VOTE_CHOICE_KEEP,
    VOTE_CHOICE_SKIP,
  ];

  static final $core.List<VoteChoice?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static VoteChoice? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const VoteChoice._(super.value, super.name);
}

class PollOutcome extends $pb.ProtobufEnum {
  static const PollOutcome POLL_OUTCOME_UNSPECIFIED =
      PollOutcome._(0, _omitEnumNames ? '' : 'POLL_OUTCOME_UNSPECIFIED');
  static const PollOutcome POLL_OUTCOME_KEPT =
      PollOutcome._(1, _omitEnumNames ? '' : 'POLL_OUTCOME_KEPT');
  static const PollOutcome POLL_OUTCOME_TIED =
      PollOutcome._(2, _omitEnumNames ? '' : 'POLL_OUTCOME_TIED');
  static const PollOutcome POLL_OUTCOME_VOTED_OFF =
      PollOutcome._(3, _omitEnumNames ? '' : 'POLL_OUTCOME_VOTED_OFF');

  static const $core.List<PollOutcome> values = <PollOutcome>[
    POLL_OUTCOME_UNSPECIFIED,
    POLL_OUTCOME_KEPT,
    POLL_OUTCOME_TIED,
    POLL_OUTCOME_VOTED_OFF,
  ];

  static final $core.List<PollOutcome?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static PollOutcome? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const PollOutcome._(super.value, super.name);
}

class Weekday extends $pb.ProtobufEnum {
  static const Weekday WEEKDAY_UNSPECIFIED =
      Weekday._(0, _omitEnumNames ? '' : 'WEEKDAY_UNSPECIFIED');
  static const Weekday WEEKDAY_MONDAY =
      Weekday._(1, _omitEnumNames ? '' : 'WEEKDAY_MONDAY');
  static const Weekday WEEKDAY_TUESDAY =
      Weekday._(2, _omitEnumNames ? '' : 'WEEKDAY_TUESDAY');
  static const Weekday WEEKDAY_WEDNESDAY =
      Weekday._(3, _omitEnumNames ? '' : 'WEEKDAY_WEDNESDAY');
  static const Weekday WEEKDAY_THURSDAY =
      Weekday._(4, _omitEnumNames ? '' : 'WEEKDAY_THURSDAY');
  static const Weekday WEEKDAY_FRIDAY =
      Weekday._(5, _omitEnumNames ? '' : 'WEEKDAY_FRIDAY');
  static const Weekday WEEKDAY_SATURDAY =
      Weekday._(6, _omitEnumNames ? '' : 'WEEKDAY_SATURDAY');
  static const Weekday WEEKDAY_SUNDAY =
      Weekday._(7, _omitEnumNames ? '' : 'WEEKDAY_SUNDAY');

  static const $core.List<Weekday> values = <Weekday>[
    WEEKDAY_UNSPECIFIED,
    WEEKDAY_MONDAY,
    WEEKDAY_TUESDAY,
    WEEKDAY_WEDNESDAY,
    WEEKDAY_THURSDAY,
    WEEKDAY_FRIDAY,
    WEEKDAY_SATURDAY,
    WEEKDAY_SUNDAY,
  ];

  static final $core.List<Weekday?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 7);
  static Weekday? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Weekday._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
