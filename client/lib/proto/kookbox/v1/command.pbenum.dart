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

import 'package:protobuf/protobuf.dart' as $pb;

class BrowseKind extends $pb.ProtobufEnum {
  static const BrowseKind BROWSE_KIND_UNSPECIFIED =
      BrowseKind._(0, _omitEnumNames ? '' : 'BROWSE_KIND_UNSPECIFIED');
  static const BrowseKind BROWSE_KIND_ARTIST =
      BrowseKind._(1, _omitEnumNames ? '' : 'BROWSE_KIND_ARTIST');
  static const BrowseKind BROWSE_KIND_ALBUM =
      BrowseKind._(2, _omitEnumNames ? '' : 'BROWSE_KIND_ALBUM');
  static const BrowseKind BROWSE_KIND_LOOSE =
      BrowseKind._(3, _omitEnumNames ? '' : 'BROWSE_KIND_LOOSE');

  static const $core.List<BrowseKind> values = <BrowseKind>[
    BROWSE_KIND_UNSPECIFIED,
    BROWSE_KIND_ARTIST,
    BROWSE_KIND_ALBUM,
    BROWSE_KIND_LOOSE,
  ];

  static final $core.List<BrowseKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static BrowseKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const BrowseKind._(super.value, super.name);
}

class SearchFilter extends $pb.ProtobufEnum {
  static const SearchFilter SEARCH_FILTER_UNSPECIFIED =
      SearchFilter._(0, _omitEnumNames ? '' : 'SEARCH_FILTER_UNSPECIFIED');

  /// Added in the last seven days, newest first.
  static const SearchFilter SEARCH_FILTER_RECENTLY_ADDED =
      SearchFilter._(1, _omitEnumNames ? '' : 'SEARCH_FILTER_RECENTLY_ADDED');

  /// Rated at all; with an empty query, most stars first.
  static const SearchFilter SEARCH_FILTER_RATED =
      SearchFilter._(2, _omitEnumNames ? '' : 'SEARCH_FILTER_RATED');

  /// Rated exactly that many stars.
  static const SearchFilter SEARCH_FILTER_ONE_STAR =
      SearchFilter._(3, _omitEnumNames ? '' : 'SEARCH_FILTER_ONE_STAR');
  static const SearchFilter SEARCH_FILTER_TWO_STARS =
      SearchFilter._(4, _omitEnumNames ? '' : 'SEARCH_FILTER_TWO_STARS');
  static const SearchFilter SEARCH_FILTER_THREE_STARS =
      SearchFilter._(5, _omitEnumNames ? '' : 'SEARCH_FILTER_THREE_STARS');

  static const $core.List<SearchFilter> values = <SearchFilter>[
    SEARCH_FILTER_UNSPECIFIED,
    SEARCH_FILTER_RECENTLY_ADDED,
    SEARCH_FILTER_RATED,
    SEARCH_FILTER_ONE_STAR,
    SEARCH_FILTER_TWO_STARS,
    SEARCH_FILTER_THREE_STARS,
  ];

  static final $core.List<SearchFilter?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static SearchFilter? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SearchFilter._(super.value, super.name);
}

class ChartEntity extends $pb.ProtobufEnum {
  static const ChartEntity CHART_ENTITY_UNSPECIFIED =
      ChartEntity._(0, _omitEnumNames ? '' : 'CHART_ENTITY_UNSPECIFIED');
  static const ChartEntity CHART_ENTITY_TRACK =
      ChartEntity._(1, _omitEnumNames ? '' : 'CHART_ENTITY_TRACK');
  static const ChartEntity CHART_ENTITY_USER =
      ChartEntity._(2, _omitEnumNames ? '' : 'CHART_ENTITY_USER');
  static const ChartEntity CHART_ENTITY_ALBUM =
      ChartEntity._(3, _omitEnumNames ? '' : 'CHART_ENTITY_ALBUM');
  static const ChartEntity CHART_ENTITY_ARTIST =
      ChartEntity._(4, _omitEnumNames ? '' : 'CHART_ENTITY_ARTIST');

  static const $core.List<ChartEntity> values = <ChartEntity>[
    CHART_ENTITY_UNSPECIFIED,
    CHART_ENTITY_TRACK,
    CHART_ENTITY_USER,
    CHART_ENTITY_ALBUM,
    CHART_ENTITY_ARTIST,
  ];

  static final $core.List<ChartEntity?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static ChartEntity? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ChartEntity._(super.value, super.name);
}

class SearchGroupStatus extends $pb.ProtobufEnum {
  static const SearchGroupStatus SEARCH_GROUP_STATUS_UNSPECIFIED =
      SearchGroupStatus._(
          0, _omitEnumNames ? '' : 'SEARCH_GROUP_STATUS_UNSPECIFIED');
  static const SearchGroupStatus SEARCH_GROUP_STATUS_OK =
      SearchGroupStatus._(1, _omitEnumNames ? '' : 'SEARCH_GROUP_STATUS_OK');
  static const SearchGroupStatus SEARCH_GROUP_STATUS_TIMED_OUT =
      SearchGroupStatus._(
          2, _omitEnumNames ? '' : 'SEARCH_GROUP_STATUS_TIMED_OUT');
  static const SearchGroupStatus SEARCH_GROUP_STATUS_UNAVAILABLE =
      SearchGroupStatus._(
          3, _omitEnumNames ? '' : 'SEARCH_GROUP_STATUS_UNAVAILABLE');
  static const SearchGroupStatus SEARCH_GROUP_STATUS_FAILED =
      SearchGroupStatus._(
          4, _omitEnumNames ? '' : 'SEARCH_GROUP_STATUS_FAILED');

  static const $core.List<SearchGroupStatus> values = <SearchGroupStatus>[
    SEARCH_GROUP_STATUS_UNSPECIFIED,
    SEARCH_GROUP_STATUS_OK,
    SEARCH_GROUP_STATUS_TIMED_OUT,
    SEARCH_GROUP_STATUS_UNAVAILABLE,
    SEARCH_GROUP_STATUS_FAILED,
  ];

  static final $core.List<SearchGroupStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static SearchGroupStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SearchGroupStatus._(super.value, super.name);
}

class ErrorCode extends $pb.ProtobufEnum {
  static const ErrorCode ERROR_CODE_UNSPECIFIED =
      ErrorCode._(0, _omitEnumNames ? '' : 'ERROR_CODE_UNSPECIFIED');
  static const ErrorCode ERROR_CODE_DENIED =
      ErrorCode._(1, _omitEnumNames ? '' : 'ERROR_CODE_DENIED');
  static const ErrorCode ERROR_CODE_QUOTA =
      ErrorCode._(2, _omitEnumNames ? '' : 'ERROR_CODE_QUOTA');
  static const ErrorCode ERROR_CODE_BANNED =
      ErrorCode._(3, _omitEnumNames ? '' : 'ERROR_CODE_BANNED');
  static const ErrorCode ERROR_CODE_INVALID =
      ErrorCode._(4, _omitEnumNames ? '' : 'ERROR_CODE_INVALID');
  static const ErrorCode ERROR_CODE_UNAVAILABLE =
      ErrorCode._(5, _omitEnumNames ? '' : 'ERROR_CODE_UNAVAILABLE');
  static const ErrorCode ERROR_CODE_CONFLICT =
      ErrorCode._(6, _omitEnumNames ? '' : 'ERROR_CODE_CONFLICT');
  static const ErrorCode ERROR_CODE_INTERNAL =
      ErrorCode._(7, _omitEnumNames ? '' : 'ERROR_CODE_INTERNAL');

  static const $core.List<ErrorCode> values = <ErrorCode>[
    ERROR_CODE_UNSPECIFIED,
    ERROR_CODE_DENIED,
    ERROR_CODE_QUOTA,
    ERROR_CODE_BANNED,
    ERROR_CODE_INVALID,
    ERROR_CODE_UNAVAILABLE,
    ERROR_CODE_CONFLICT,
    ERROR_CODE_INTERNAL,
  ];

  static final $core.List<ErrorCode?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 7);
  static ErrorCode? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ErrorCode._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
