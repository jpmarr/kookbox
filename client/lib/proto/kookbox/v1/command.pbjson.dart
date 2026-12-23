// This is a generated file - do not edit.
//
// Generated from kookbox/v1/command.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use browseKindDescriptor instead')
const BrowseKind$json = {
  '1': 'BrowseKind',
  '2': [
    {'1': 'BROWSE_KIND_UNSPECIFIED', '2': 0},
    {'1': 'BROWSE_KIND_ARTIST', '2': 1},
    {'1': 'BROWSE_KIND_ALBUM', '2': 2},
    {'1': 'BROWSE_KIND_LOOSE', '2': 3},
  ],
};

/// Descriptor for `BrowseKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List browseKindDescriptor = $convert.base64Decode(
    'CgpCcm93c2VLaW5kEhsKF0JST1dTRV9LSU5EX1VOU1BFQ0lGSUVEEAASFgoSQlJPV1NFX0tJTk'
    'RfQVJUSVNUEAESFQoRQlJPV1NFX0tJTkRfQUxCVU0QAhIVChFCUk9XU0VfS0lORF9MT09TRRAD');

@$core.Deprecated('Use searchFilterDescriptor instead')
const SearchFilter$json = {
  '1': 'SearchFilter',
  '2': [
    {'1': 'SEARCH_FILTER_UNSPECIFIED', '2': 0},
    {'1': 'SEARCH_FILTER_RECENTLY_ADDED', '2': 1},
    {'1': 'SEARCH_FILTER_RATED', '2': 2},
    {'1': 'SEARCH_FILTER_ONE_STAR', '2': 3},
    {'1': 'SEARCH_FILTER_TWO_STARS', '2': 4},
    {'1': 'SEARCH_FILTER_THREE_STARS', '2': 5},
  ],
};

/// Descriptor for `SearchFilter`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List searchFilterDescriptor = $convert.base64Decode(
    'CgxTZWFyY2hGaWx0ZXISHQoZU0VBUkNIX0ZJTFRFUl9VTlNQRUNJRklFRBAAEiAKHFNFQVJDSF'
    '9GSUxURVJfUkVDRU5UTFlfQURERUQQARIXChNTRUFSQ0hfRklMVEVSX1JBVEVEEAISGgoWU0VB'
    'UkNIX0ZJTFRFUl9PTkVfU1RBUhADEhsKF1NFQVJDSF9GSUxURVJfVFdPX1NUQVJTEAQSHQoZU0'
    'VBUkNIX0ZJTFRFUl9USFJFRV9TVEFSUxAF');

@$core.Deprecated('Use chartEntityDescriptor instead')
const ChartEntity$json = {
  '1': 'ChartEntity',
  '2': [
    {'1': 'CHART_ENTITY_UNSPECIFIED', '2': 0},
    {'1': 'CHART_ENTITY_TRACK', '2': 1},
    {'1': 'CHART_ENTITY_USER', '2': 2},
    {'1': 'CHART_ENTITY_ALBUM', '2': 3},
    {'1': 'CHART_ENTITY_ARTIST', '2': 4},
  ],
};

/// Descriptor for `ChartEntity`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List chartEntityDescriptor = $convert.base64Decode(
    'CgtDaGFydEVudGl0eRIcChhDSEFSVF9FTlRJVFlfVU5TUEVDSUZJRUQQABIWChJDSEFSVF9FTl'
    'RJVFlfVFJBQ0sQARIVChFDSEFSVF9FTlRJVFlfVVNFUhACEhYKEkNIQVJUX0VOVElUWV9BTEJV'
    'TRADEhcKE0NIQVJUX0VOVElUWV9BUlRJU1QQBA==');

@$core.Deprecated('Use searchGroupStatusDescriptor instead')
const SearchGroupStatus$json = {
  '1': 'SearchGroupStatus',
  '2': [
    {'1': 'SEARCH_GROUP_STATUS_UNSPECIFIED', '2': 0},
    {'1': 'SEARCH_GROUP_STATUS_OK', '2': 1},
    {'1': 'SEARCH_GROUP_STATUS_TIMED_OUT', '2': 2},
    {'1': 'SEARCH_GROUP_STATUS_UNAVAILABLE', '2': 3},
    {'1': 'SEARCH_GROUP_STATUS_FAILED', '2': 4},
  ],
};

/// Descriptor for `SearchGroupStatus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List searchGroupStatusDescriptor = $convert.base64Decode(
    'ChFTZWFyY2hHcm91cFN0YXR1cxIjCh9TRUFSQ0hfR1JPVVBfU1RBVFVTX1VOU1BFQ0lGSUVEEA'
    'ASGgoWU0VBUkNIX0dST1VQX1NUQVRVU19PSxABEiEKHVNFQVJDSF9HUk9VUF9TVEFUVVNfVElN'
    'RURfT1VUEAISIwofU0VBUkNIX0dST1VQX1NUQVRVU19VTkFWQUlMQUJMRRADEh4KGlNFQVJDSF'
    '9HUk9VUF9TVEFUVVNfRkFJTEVEEAQ=');

@$core.Deprecated('Use errorCodeDescriptor instead')
const ErrorCode$json = {
  '1': 'ErrorCode',
  '2': [
    {'1': 'ERROR_CODE_UNSPECIFIED', '2': 0},
    {'1': 'ERROR_CODE_DENIED', '2': 1},
    {'1': 'ERROR_CODE_QUOTA', '2': 2},
    {'1': 'ERROR_CODE_BANNED', '2': 3},
    {'1': 'ERROR_CODE_INVALID', '2': 4},
    {'1': 'ERROR_CODE_UNAVAILABLE', '2': 5},
    {'1': 'ERROR_CODE_CONFLICT', '2': 6},
    {'1': 'ERROR_CODE_INTERNAL', '2': 7},
  ],
};

/// Descriptor for `ErrorCode`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List errorCodeDescriptor = $convert.base64Decode(
    'CglFcnJvckNvZGUSGgoWRVJST1JfQ09ERV9VTlNQRUNJRklFRBAAEhUKEUVSUk9SX0NPREVfRE'
    'VOSUVEEAESFAoQRVJST1JfQ09ERV9RVU9UQRACEhUKEUVSUk9SX0NPREVfQkFOTkVEEAMSFgoS'
    'RVJST1JfQ09ERV9JTlZBTElEEAQSGgoWRVJST1JfQ09ERV9VTkFWQUlMQUJMRRAFEhcKE0VSUk'
    '9SX0NPREVfQ09ORkxJQ1QQBhIXChNFUlJPUl9DT0RFX0lOVEVSTkFMEAc=');

@$core.Deprecated('Use commandDescriptor instead')
const Command$json = {
  '1': 'Command',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'join_room',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.JoinRoom',
      '9': 0,
      '10': 'joinRoom'
    },
    {
      '1': 'request',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Request',
      '9': 0,
      '10': 'request'
    },
    {
      '1': 'search',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Search',
      '9': 0,
      '10': 'search'
    },
    {
      '1': 'skip',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Skip',
      '9': 0,
      '10': 'skip'
    },
    {
      '1': 'vote',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Vote',
      '9': 0,
      '10': 'vote'
    },
    {
      '1': 'set_transport',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetTransport',
      '9': 0,
      '10': 'setTransport'
    },
    {
      '1': 'set_volume',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetVolume',
      '9': 0,
      '10': 'setVolume'
    },
    {
      '1': 'ban',
      '3': 17,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Ban',
      '9': 0,
      '10': 'ban'
    },
    {
      '1': 'unban',
      '3': 18,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Unban',
      '9': 0,
      '10': 'unban'
    },
    {
      '1': 'set_policy',
      '3': 19,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetPolicy',
      '9': 0,
      '10': 'setPolicy'
    },
    {
      '1': 'set_room_time_zone',
      '3': 20,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetRoomTimeZone',
      '9': 0,
      '10': 'setRoomTimeZone'
    },
    {
      '1': 'update_room_theme',
      '3': 21,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.UpdateRoomTheme',
      '9': 0,
      '10': 'updateRoomTheme'
    },
    {
      '1': 'browse',
      '3': 22,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Browse',
      '9': 0,
      '10': 'browse'
    },
    {
      '1': 'put_room_event',
      '3': 23,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PutRoomEvent',
      '9': 0,
      '10': 'putRoomEvent'
    },
    {
      '1': 'delete_room_event',
      '3': 24,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.DeleteRoomEvent',
      '9': 0,
      '10': 'deleteRoomEvent'
    },
    {
      '1': 'list_room_events',
      '3': 25,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ListRoomEvents',
      '9': 0,
      '10': 'listRoomEvents'
    },
    {
      '1': 'set_track_seasons',
      '3': 26,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetTrackSeasons',
      '9': 0,
      '10': 'setTrackSeasons'
    },
    {
      '1': 'rate',
      '3': 27,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Rate',
      '9': 0,
      '10': 'rate'
    },
    {
      '1': 'list_charts',
      '3': 29,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ListCharts',
      '9': 0,
      '10': 'listCharts'
    },
    {
      '1': 'get_chart',
      '3': 30,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.GetChart',
      '9': 0,
      '10': 'getChart'
    },
    {
      '1': 'clear_dedication',
      '3': 31,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ClearDedication',
      '9': 0,
      '10': 'clearDedication'
    },
    {
      '1': 'get_stats',
      '3': 32,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.GetStats',
      '9': 0,
      '10': 'getStats'
    },
    {
      '1': 'list_tags',
      '3': 33,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ListTags',
      '9': 0,
      '10': 'listTags'
    },
    {
      '1': 'create_tag',
      '3': 34,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.CreateTag',
      '9': 0,
      '10': 'createTag'
    },
    {
      '1': 'apply_tags',
      '3': 35,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ApplyTags',
      '9': 0,
      '10': 'applyTags'
    },
    {
      '1': 'tag_summary',
      '3': 36,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TagSummary',
      '9': 0,
      '10': 'tagSummary'
    },
    {
      '1': 'rename_tag',
      '3': 37,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.RenameTag',
      '9': 0,
      '10': 'renameTag'
    },
    {
      '1': 'delete_tag',
      '3': 38,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.DeleteTag',
      '9': 0,
      '10': 'deleteTag'
    },
    {
      '1': 'set_tag_seasonal',
      '3': 39,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetTagSeasonal',
      '9': 0,
      '10': 'setTagSeasonal'
    },
    {
      '1': 'get_room_tag_filter',
      '3': 40,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.GetRoomTagFilter',
      '9': 0,
      '10': 'getRoomTagFilter'
    },
    {
      '1': 'set_room_tag_filter',
      '3': 41,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetRoomTagFilter',
      '9': 0,
      '10': 'setRoomTagFilter'
    },
    {
      '1': 'get_policies',
      '3': 42,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.GetPolicies',
      '9': 0,
      '10': 'getPolicies'
    },
    {
      '1': 'ping',
      '3': 43,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Ping',
      '9': 0,
      '10': 'ping'
    },
    {
      '1': 'list_saved_themes',
      '3': 44,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ListSavedThemes',
      '9': 0,
      '10': 'listSavedThemes'
    },
    {
      '1': 'save_theme',
      '3': 45,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SaveTheme',
      '9': 0,
      '10': 'saveTheme'
    },
    {
      '1': 'rename_saved_theme',
      '3': 46,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.RenameSavedTheme',
      '9': 0,
      '10': 'renameSavedTheme'
    },
    {
      '1': 'delete_saved_theme',
      '3': 47,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.DeleteSavedTheme',
      '9': 0,
      '10': 'deleteSavedTheme'
    },
  ],
  '8': [
    {'1': 'kind'},
  ],
};

/// Descriptor for `Command`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commandDescriptor = $convert.base64Decode(
    'CgdDb21tYW5kEg4KAmlkGAEgASgJUgJpZBIzCglqb2luX3Jvb20YCiABKAsyFC5rb29rYm94Ln'
    'YxLkpvaW5Sb29tSABSCGpvaW5Sb29tEi8KB3JlcXVlc3QYCyABKAsyEy5rb29rYm94LnYxLlJl'
    'cXVlc3RIAFIHcmVxdWVzdBIsCgZzZWFyY2gYDCABKAsyEi5rb29rYm94LnYxLlNlYXJjaEgAUg'
    'ZzZWFyY2gSJgoEc2tpcBgNIAEoCzIQLmtvb2tib3gudjEuU2tpcEgAUgRza2lwEiYKBHZvdGUY'
    'DiABKAsyEC5rb29rYm94LnYxLlZvdGVIAFIEdm90ZRI/Cg1zZXRfdHJhbnNwb3J0GA8gASgLMh'
    'gua29va2JveC52MS5TZXRUcmFuc3BvcnRIAFIMc2V0VHJhbnNwb3J0EjYKCnNldF92b2x1bWUY'
    'ECABKAsyFS5rb29rYm94LnYxLlNldFZvbHVtZUgAUglzZXRWb2x1bWUSIwoDYmFuGBEgASgLMg'
    '8ua29va2JveC52MS5CYW5IAFIDYmFuEikKBXVuYmFuGBIgASgLMhEua29va2JveC52MS5VbmJh'
    'bkgAUgV1bmJhbhI2CgpzZXRfcG9saWN5GBMgASgLMhUua29va2JveC52MS5TZXRQb2xpY3lIAF'
    'IJc2V0UG9saWN5EkoKEnNldF9yb29tX3RpbWVfem9uZRgUIAEoCzIbLmtvb2tib3gudjEuU2V0'
    'Um9vbVRpbWVab25lSABSD3NldFJvb21UaW1lWm9uZRJJChF1cGRhdGVfcm9vbV90aGVtZRgVIA'
    'EoCzIbLmtvb2tib3gudjEuVXBkYXRlUm9vbVRoZW1lSABSD3VwZGF0ZVJvb21UaGVtZRIsCgZi'
    'cm93c2UYFiABKAsyEi5rb29rYm94LnYxLkJyb3dzZUgAUgZicm93c2USQAoOcHV0X3Jvb21fZX'
    'ZlbnQYFyABKAsyGC5rb29rYm94LnYxLlB1dFJvb21FdmVudEgAUgxwdXRSb29tRXZlbnQSSQoR'
    'ZGVsZXRlX3Jvb21fZXZlbnQYGCABKAsyGy5rb29rYm94LnYxLkRlbGV0ZVJvb21FdmVudEgAUg'
    '9kZWxldGVSb29tRXZlbnQSRgoQbGlzdF9yb29tX2V2ZW50cxgZIAEoCzIaLmtvb2tib3gudjEu'
    'TGlzdFJvb21FdmVudHNIAFIObGlzdFJvb21FdmVudHMSSQoRc2V0X3RyYWNrX3NlYXNvbnMYGi'
    'ABKAsyGy5rb29rYm94LnYxLlNldFRyYWNrU2Vhc29uc0gAUg9zZXRUcmFja1NlYXNvbnMSJgoE'
    'cmF0ZRgbIAEoCzIQLmtvb2tib3gudjEuUmF0ZUgAUgRyYXRlEjkKC2xpc3RfY2hhcnRzGB0gAS'
    'gLMhYua29va2JveC52MS5MaXN0Q2hhcnRzSABSCmxpc3RDaGFydHMSMwoJZ2V0X2NoYXJ0GB4g'
    'ASgLMhQua29va2JveC52MS5HZXRDaGFydEgAUghnZXRDaGFydBJIChBjbGVhcl9kZWRpY2F0aW'
    '9uGB8gASgLMhsua29va2JveC52MS5DbGVhckRlZGljYXRpb25IAFIPY2xlYXJEZWRpY2F0aW9u'
    'EjMKCWdldF9zdGF0cxggIAEoCzIULmtvb2tib3gudjEuR2V0U3RhdHNIAFIIZ2V0U3RhdHMSMw'
    'oJbGlzdF90YWdzGCEgASgLMhQua29va2JveC52MS5MaXN0VGFnc0gAUghsaXN0VGFncxI2Cgpj'
    'cmVhdGVfdGFnGCIgASgLMhUua29va2JveC52MS5DcmVhdGVUYWdIAFIJY3JlYXRlVGFnEjYKCm'
    'FwcGx5X3RhZ3MYIyABKAsyFS5rb29rYm94LnYxLkFwcGx5VGFnc0gAUglhcHBseVRhZ3MSOQoL'
    'dGFnX3N1bW1hcnkYJCABKAsyFi5rb29rYm94LnYxLlRhZ1N1bW1hcnlIAFIKdGFnU3VtbWFyeR'
    'I2CgpyZW5hbWVfdGFnGCUgASgLMhUua29va2JveC52MS5SZW5hbWVUYWdIAFIJcmVuYW1lVGFn'
    'EjYKCmRlbGV0ZV90YWcYJiABKAsyFS5rb29rYm94LnYxLkRlbGV0ZVRhZ0gAUglkZWxldGVUYW'
    'cSRgoQc2V0X3RhZ19zZWFzb25hbBgnIAEoCzIaLmtvb2tib3gudjEuU2V0VGFnU2Vhc29uYWxI'
    'AFIOc2V0VGFnU2Vhc29uYWwSTQoTZ2V0X3Jvb21fdGFnX2ZpbHRlchgoIAEoCzIcLmtvb2tib3'
    'gudjEuR2V0Um9vbVRhZ0ZpbHRlckgAUhBnZXRSb29tVGFnRmlsdGVyEk0KE3NldF9yb29tX3Rh'
    'Z19maWx0ZXIYKSABKAsyHC5rb29rYm94LnYxLlNldFJvb21UYWdGaWx0ZXJIAFIQc2V0Um9vbV'
    'RhZ0ZpbHRlchI8CgxnZXRfcG9saWNpZXMYKiABKAsyFy5rb29rYm94LnYxLkdldFBvbGljaWVz'
    'SABSC2dldFBvbGljaWVzEiYKBHBpbmcYKyABKAsyEC5rb29rYm94LnYxLlBpbmdIAFIEcGluZx'
    'JJChFsaXN0X3NhdmVkX3RoZW1lcxgsIAEoCzIbLmtvb2tib3gudjEuTGlzdFNhdmVkVGhlbWVz'
    'SABSD2xpc3RTYXZlZFRoZW1lcxI2CgpzYXZlX3RoZW1lGC0gASgLMhUua29va2JveC52MS5TYX'
    'ZlVGhlbWVIAFIJc2F2ZVRoZW1lEkwKEnJlbmFtZV9zYXZlZF90aGVtZRguIAEoCzIcLmtvb2ti'
    'b3gudjEuUmVuYW1lU2F2ZWRUaGVtZUgAUhByZW5hbWVTYXZlZFRoZW1lEkwKEmRlbGV0ZV9zYX'
    'ZlZF90aGVtZRgvIAEoCzIcLmtvb2tib3gudjEuRGVsZXRlU2F2ZWRUaGVtZUgAUhBkZWxldGVT'
    'YXZlZFRoZW1lQgYKBGtpbmQ=');

@$core.Deprecated('Use joinRoomDescriptor instead')
const JoinRoom$json = {
  '1': 'JoinRoom',
  '2': [
    {'1': 'room_id', '3': 1, '4': 1, '5': 9, '10': 'roomId'},
    {'1': 'epoch', '3': 2, '4': 1, '5': 9, '10': 'epoch'},
    {'1': 'last_seq', '3': 3, '4': 1, '5': 4, '10': 'lastSeq'},
    {'1': 'policy_windows', '3': 4, '4': 1, '5': 8, '10': 'policyWindows'},
    {'1': 'progress', '3': 5, '4': 1, '5': 8, '10': 'progress'},
    {'1': 'room_events', '3': 6, '4': 1, '5': 8, '10': 'roomEvents'},
    {'1': 'music_added', '3': 7, '4': 1, '5': 8, '10': 'musicAdded'},
    {'1': 'tags', '3': 8, '4': 1, '5': 8, '10': 'tags'},
  ],
};

/// Descriptor for `JoinRoom`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List joinRoomDescriptor = $convert.base64Decode(
    'CghKb2luUm9vbRIXCgdyb29tX2lkGAEgASgJUgZyb29tSWQSFAoFZXBvY2gYAiABKAlSBWVwb2'
    'NoEhkKCGxhc3Rfc2VxGAMgASgEUgdsYXN0U2VxEiUKDnBvbGljeV93aW5kb3dzGAQgASgIUg1w'
    'b2xpY3lXaW5kb3dzEhoKCHByb2dyZXNzGAUgASgIUghwcm9ncmVzcxIfCgtyb29tX2V2ZW50cx'
    'gGIAEoCFIKcm9vbUV2ZW50cxIfCgttdXNpY19hZGRlZBgHIAEoCFIKbXVzaWNBZGRlZBISCgR0'
    'YWdzGAggASgIUgR0YWdz');

@$core.Deprecated('Use requestDescriptor instead')
const Request$json = {
  '1': 'Request',
  '2': [
    {'1': 'dedication', '3': 1, '4': 1, '5': 9, '10': 'dedication'},
    {'1': 'locked', '3': 2, '4': 1, '5': 8, '10': 'locked'},
    {'1': 'non_autoplay', '3': 3, '4': 1, '5': 8, '10': 'nonAutoplay'},
    {
      '1': 'dedicated_to_user_id',
      '3': 4,
      '4': 1,
      '5': 9,
      '10': 'dedicatedToUserId'
    },
    {
      '1': 'track',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackRef',
      '9': 0,
      '10': 'track'
    },
    {
      '1': 'album',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.AlbumRef',
      '9': 0,
      '10': 'album'
    },
  ],
  '8': [
    {'1': 'target'},
  ],
};

/// Descriptor for `Request`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List requestDescriptor = $convert.base64Decode(
    'CgdSZXF1ZXN0Eh4KCmRlZGljYXRpb24YASABKAlSCmRlZGljYXRpb24SFgoGbG9ja2VkGAIgAS'
    'gIUgZsb2NrZWQSIQoMbm9uX2F1dG9wbGF5GAMgASgIUgtub25BdXRvcGxheRIvChRkZWRpY2F0'
    'ZWRfdG9fdXNlcl9pZBgEIAEoCVIRZGVkaWNhdGVkVG9Vc2VySWQSLAoFdHJhY2sYCiABKAsyFC'
    '5rb29rYm94LnYxLlRyYWNrUmVmSABSBXRyYWNrEiwKBWFsYnVtGAsgASgLMhQua29va2JveC52'
    'MS5BbGJ1bVJlZkgAUgVhbGJ1bUIICgZ0YXJnZXQ=');

@$core.Deprecated('Use searchDescriptor instead')
const Search$json = {
  '1': 'Search',
  '2': [
    {'1': 'query', '3': 1, '4': 1, '5': 9, '10': 'query'},
    {'1': 'page', '3': 2, '4': 1, '5': 13, '10': 'page'},
    {'1': 'page_size', '3': 3, '4': 1, '5': 13, '10': 'pageSize'},
    {'1': 'source', '3': 4, '4': 1, '5': 9, '10': 'source'},
    {'1': 'merged', '3': 5, '4': 1, '5': 8, '10': 'merged'},
    {
      '1': 'filter',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.kookbox.v1.SearchFilter',
      '10': 'filter'
    },
    {'1': 'rated_by', '3': 7, '4': 1, '5': 9, '10': 'ratedBy'},
    {'1': 'tag', '3': 8, '4': 1, '5': 9, '10': 'tag'},
  ],
};

/// Descriptor for `Search`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchDescriptor = $convert.base64Decode(
    'CgZTZWFyY2gSFAoFcXVlcnkYASABKAlSBXF1ZXJ5EhIKBHBhZ2UYAiABKA1SBHBhZ2USGwoJcG'
    'FnZV9zaXplGAMgASgNUghwYWdlU2l6ZRIWCgZzb3VyY2UYBCABKAlSBnNvdXJjZRIWCgZtZXJn'
    'ZWQYBSABKAhSBm1lcmdlZBIwCgZmaWx0ZXIYBiABKA4yGC5rb29rYm94LnYxLlNlYXJjaEZpbH'
    'RlclIGZmlsdGVyEhkKCHJhdGVkX2J5GAcgASgJUgdyYXRlZEJ5EhAKA3RhZxgIIAEoCVIDdGFn');

@$core.Deprecated('Use browseDescriptor instead')
const Browse$json = {
  '1': 'Browse',
  '2': [
    {
      '1': 'node',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.BrowseNode',
      '10': 'node'
    },
    {'1': 'offset', '3': 2, '4': 1, '5': 13, '10': 'offset'},
    {'1': 'limit', '3': 3, '4': 1, '5': 13, '10': 'limit'},
    {'1': 'seek', '3': 4, '4': 1, '5': 9, '10': 'seek'},
    {
      '1': 'filter',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.kookbox.v1.SearchFilter',
      '10': 'filter'
    },
    {'1': 'rated_by', '3': 6, '4': 1, '5': 9, '10': 'ratedBy'},
    {'1': 'tag', '3': 7, '4': 1, '5': 9, '10': 'tag'},
    {'1': 'source', '3': 8, '4': 1, '5': 9, '10': 'source'},
  ],
};

/// Descriptor for `Browse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List browseDescriptor = $convert.base64Decode(
    'CgZCcm93c2USKgoEbm9kZRgBIAEoCzIWLmtvb2tib3gudjEuQnJvd3NlTm9kZVIEbm9kZRIWCg'
    'ZvZmZzZXQYAiABKA1SBm9mZnNldBIUCgVsaW1pdBgDIAEoDVIFbGltaXQSEgoEc2VlaxgEIAEo'
    'CVIEc2VlaxIwCgZmaWx0ZXIYBSABKA4yGC5rb29rYm94LnYxLlNlYXJjaEZpbHRlclIGZmlsdG'
    'VyEhkKCHJhdGVkX2J5GAYgASgJUgdyYXRlZEJ5EhAKA3RhZxgHIAEoCVIDdGFnEhYKBnNvdXJj'
    'ZRgIIAEoCVIGc291cmNl');

@$core.Deprecated('Use browseNodeDescriptor instead')
const BrowseNode$json = {
  '1': 'BrowseNode',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.kookbox.v1.BrowseKind',
      '10': 'kind'
    },
    {'1': 'id', '3': 2, '4': 1, '5': 9, '10': 'id'},
  ],
};

/// Descriptor for `BrowseNode`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List browseNodeDescriptor = $convert.base64Decode(
    'CgpCcm93c2VOb2RlEioKBGtpbmQYASABKA4yFi5rb29rYm94LnYxLkJyb3dzZUtpbmRSBGtpbm'
    'QSDgoCaWQYAiABKAlSAmlk');

@$core.Deprecated('Use browseResultDescriptor instead')
const BrowseResult$json = {
  '1': 'BrowseResult',
  '2': [
    {
      '1': 'nodes',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.LibraryNode',
      '10': 'nodes'
    },
    {
      '1': 'tracks',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.Track',
      '10': 'tracks'
    },
    {'1': 'more', '3': 3, '4': 1, '5': 8, '10': 'more'},
    {'1': 'offset', '3': 4, '4': 1, '5': 13, '10': 'offset'},
    {'1': 'matched', '3': 5, '4': 1, '5': 8, '10': 'matched'},
  ],
};

/// Descriptor for `BrowseResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List browseResultDescriptor = $convert.base64Decode(
    'CgxCcm93c2VSZXN1bHQSLQoFbm9kZXMYASADKAsyFy5rb29rYm94LnYxLkxpYnJhcnlOb2RlUg'
    'Vub2RlcxIpCgZ0cmFja3MYAiADKAsyES5rb29rYm94LnYxLlRyYWNrUgZ0cmFja3MSEgoEbW9y'
    'ZRgDIAEoCFIEbW9yZRIWCgZvZmZzZXQYBCABKA1SBm9mZnNldBIYCgdtYXRjaGVkGAUgASgIUg'
    'dtYXRjaGVk');

@$core.Deprecated('Use libraryNodeDescriptor instead')
const LibraryNode$json = {
  '1': 'LibraryNode',
  '2': [
    {
      '1': 'ref',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.BrowseNode',
      '10': 'ref'
    },
    {'1': 'title', '3': 2, '4': 1, '5': 9, '10': 'title'},
    {'1': 'year', '3': 3, '4': 1, '5': 13, '10': 'year'},
    {
      '1': 'newest_added_unix_ms',
      '3': 4,
      '4': 1,
      '5': 3,
      '10': 'newestAddedUnixMs'
    },
    {
      '1': 'album',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.AlbumRef',
      '10': 'album'
    },
    {'1': 'subtitle', '3': 6, '4': 1, '5': 9, '10': 'subtitle'},
    {'1': 'art_url', '3': 7, '4': 1, '5': 9, '10': 'artUrl'},
    {'1': 'link', '3': 8, '4': 1, '5': 9, '10': 'link'},
  ],
};

/// Descriptor for `LibraryNode`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List libraryNodeDescriptor = $convert.base64Decode(
    'CgtMaWJyYXJ5Tm9kZRIoCgNyZWYYASABKAsyFi5rb29rYm94LnYxLkJyb3dzZU5vZGVSA3JlZh'
    'IUCgV0aXRsZRgCIAEoCVIFdGl0bGUSEgoEeWVhchgDIAEoDVIEeWVhchIvChRuZXdlc3RfYWRk'
    'ZWRfdW5peF9tcxgEIAEoA1IRbmV3ZXN0QWRkZWRVbml4TXMSKgoFYWxidW0YBSABKAsyFC5rb2'
    '9rYm94LnYxLkFsYnVtUmVmUgVhbGJ1bRIaCghzdWJ0aXRsZRgGIAEoCVIIc3VidGl0bGUSFwoH'
    'YXJ0X3VybBgHIAEoCVIGYXJ0VXJsEhIKBGxpbmsYCCABKAlSBGxpbms=');

@$core.Deprecated('Use rateDescriptor instead')
const Rate$json = {
  '1': 'Rate',
  '2': [
    {'1': 'stars', '3': 1, '4': 1, '5': 13, '10': 'stars'},
    {
      '1': 'now_playing',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackRef',
      '10': 'nowPlaying'
    },
    {
      '1': 'track',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackRef',
      '9': 0,
      '10': 'track'
    },
    {
      '1': 'node',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.BrowseNode',
      '9': 0,
      '10': 'node'
    },
  ],
  '8': [
    {'1': 'target'},
  ],
};

/// Descriptor for `Rate`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rateDescriptor = $convert.base64Decode(
    'CgRSYXRlEhQKBXN0YXJzGAEgASgNUgVzdGFycxI1Cgtub3dfcGxheWluZxgCIAEoCzIULmtvb2'
    'tib3gudjEuVHJhY2tSZWZSCm5vd1BsYXlpbmcSLAoFdHJhY2sYCiABKAsyFC5rb29rYm94LnYx'
    'LlRyYWNrUmVmSABSBXRyYWNrEiwKBG5vZGUYCyABKAsyFi5rb29rYm94LnYxLkJyb3dzZU5vZG'
    'VIAFIEbm9kZUIICgZ0YXJnZXQ=');

@$core.Deprecated('Use rateResultDescriptor instead')
const RateResult$json = {
  '1': 'RateResult',
  '2': [
    {'1': 'tracks', '3': 1, '4': 1, '5': 13, '10': 'tracks'},
    {
      '1': 'now_playing_rating',
      '3': 2,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'nowPlayingRating',
      '17': true
    },
  ],
  '8': [
    {'1': '_now_playing_rating'},
  ],
};

/// Descriptor for `RateResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rateResultDescriptor = $convert.base64Decode(
    'CgpSYXRlUmVzdWx0EhYKBnRyYWNrcxgBIAEoDVIGdHJhY2tzEjEKEm5vd19wbGF5aW5nX3JhdG'
    'luZxgCIAEoDUgAUhBub3dQbGF5aW5nUmF0aW5niAEBQhUKE19ub3dfcGxheWluZ19yYXRpbmc=');

@$core.Deprecated('Use skipDescriptor instead')
const Skip$json = {
  '1': 'Skip',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
  ],
};

/// Descriptor for `Skip`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List skipDescriptor =
    $convert.base64Decode('CgRTa2lwEhkKCGVudHJ5X2lkGAEgASgJUgdlbnRyeUlk');

@$core.Deprecated('Use listChartsDescriptor instead')
const ListCharts$json = {
  '1': 'ListCharts',
};

/// Descriptor for `ListCharts`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listChartsDescriptor =
    $convert.base64Decode('CgpMaXN0Q2hhcnRz');

@$core.Deprecated('Use listChartsResultDescriptor instead')
const ListChartsResult$json = {
  '1': 'ListChartsResult',
  '2': [
    {
      '1': 'charts',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.ChartInfo',
      '10': 'charts'
    },
  ],
};

/// Descriptor for `ListChartsResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listChartsResultDescriptor = $convert.base64Decode(
    'ChBMaXN0Q2hhcnRzUmVzdWx0Ei0KBmNoYXJ0cxgBIAMoCzIVLmtvb2tib3gudjEuQ2hhcnRJbm'
    'ZvUgZjaGFydHM=');

@$core.Deprecated('Use getChartDescriptor instead')
const GetChart$json = {
  '1': 'GetChart',
  '2': [
    {'1': 'chart_id', '3': 1, '4': 1, '5': 9, '10': 'chartId'},
    {'1': 'parent_id', '3': 2, '4': 1, '5': 9, '10': 'parentId'},
    {
      '1': 'parent_track',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackRef',
      '10': 'parentTrack'
    },
  ],
};

/// Descriptor for `GetChart`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getChartDescriptor = $convert.base64Decode(
    'CghHZXRDaGFydBIZCghjaGFydF9pZBgBIAEoCVIHY2hhcnRJZBIbCglwYXJlbnRfaWQYAiABKA'
    'lSCHBhcmVudElkEjcKDHBhcmVudF90cmFjaxgDIAEoCzIULmtvb2tib3gudjEuVHJhY2tSZWZS'
    'C3BhcmVudFRyYWNr');

@$core.Deprecated('Use getChartResultDescriptor instead')
const GetChartResult$json = {
  '1': 'GetChartResult',
  '2': [
    {
      '1': 'chart',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ChartInfo',
      '10': 'chart'
    },
    {'1': 'title', '3': 2, '4': 1, '5': 9, '10': 'title'},
    {
      '1': 'entries',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.ChartEntry',
      '10': 'entries'
    },
    {'1': 'parent_avatar', '3': 4, '4': 1, '5': 9, '10': 'parentAvatar'},
  ],
};

/// Descriptor for `GetChartResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getChartResultDescriptor = $convert.base64Decode(
    'Cg5HZXRDaGFydFJlc3VsdBIrCgVjaGFydBgBIAEoCzIVLmtvb2tib3gudjEuQ2hhcnRJbmZvUg'
    'VjaGFydBIUCgV0aXRsZRgCIAEoCVIFdGl0bGUSMAoHZW50cmllcxgDIAMoCzIWLmtvb2tib3gu'
    'djEuQ2hhcnRFbnRyeVIHZW50cmllcxIjCg1wYXJlbnRfYXZhdGFyGAQgASgJUgxwYXJlbnRBdm'
    'F0YXI=');

@$core.Deprecated('Use getStatsDescriptor instead')
const GetStats$json = {
  '1': 'GetStats',
  '2': [
    {
      '1': 'track',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackRef',
      '9': 0,
      '10': 'track'
    },
    {
      '1': 'node',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.BrowseNode',
      '9': 0,
      '10': 'node'
    },
    {'1': 'user_id', '3': 12, '4': 1, '5': 9, '9': 0, '10': 'userId'},
  ],
  '8': [
    {'1': 'target'},
  ],
};

/// Descriptor for `GetStats`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getStatsDescriptor = $convert.base64Decode(
    'CghHZXRTdGF0cxIsCgV0cmFjaxgKIAEoCzIULmtvb2tib3gudjEuVHJhY2tSZWZIAFIFdHJhY2'
    'sSLAoEbm9kZRgLIAEoCzIWLmtvb2tib3gudjEuQnJvd3NlTm9kZUgAUgRub2RlEhkKB3VzZXJf'
    'aWQYDCABKAlIAFIGdXNlcklkQggKBnRhcmdldA==');

@$core.Deprecated('Use getStatsResultDescriptor instead')
const GetStatsResult$json = {
  '1': 'GetStatsResult',
  '2': [
    {'1': 'played', '3': 1, '4': 1, '5': 13, '10': 'played'},
    {'1': 'requested', '3': 2, '4': 1, '5': 13, '10': 'requested'},
    {'1': 'skipped', '3': 3, '4': 1, '5': 13, '10': 'skipped'},
    {'1': 'voted_off', '3': 4, '4': 1, '5': 13, '10': 'votedOff'},
  ],
};

/// Descriptor for `GetStatsResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getStatsResultDescriptor = $convert.base64Decode(
    'Cg5HZXRTdGF0c1Jlc3VsdBIWCgZwbGF5ZWQYASABKA1SBnBsYXllZBIcCglyZXF1ZXN0ZWQYAi'
    'ABKA1SCXJlcXVlc3RlZBIYCgdza2lwcGVkGAMgASgNUgdza2lwcGVkEhsKCXZvdGVkX29mZhgE'
    'IAEoDVIIdm90ZWRPZmY=');

@$core.Deprecated('Use chartInfoDescriptor instead')
const ChartInfo$json = {
  '1': 'ChartInfo',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'entity',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.kookbox.v1.ChartEntity',
      '10': 'entity'
    },
    {
      '1': 'parent',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.kookbox.v1.ChartEntity',
      '10': 'parent'
    },
    {'1': 'drill_to', '3': 5, '4': 3, '5': 9, '10': 'drillTo'},
  ],
};

/// Descriptor for `ChartInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List chartInfoDescriptor = $convert.base64Decode(
    'CglDaGFydEluZm8SDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSLwoGZW50aX'
    'R5GAMgASgOMhcua29va2JveC52MS5DaGFydEVudGl0eVIGZW50aXR5Ei8KBnBhcmVudBgEIAEo'
    'DjIXLmtvb2tib3gudjEuQ2hhcnRFbnRpdHlSBnBhcmVudBIZCghkcmlsbF90bxgFIAMoCVIHZH'
    'JpbGxUbw==');

@$core.Deprecated('Use chartEntryDescriptor instead')
const ChartEntry$json = {
  '1': 'ChartEntry',
  '2': [
    {'1': 'rank', '3': 1, '4': 1, '5': 13, '10': 'rank'},
    {'1': 'id', '3': 2, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 3, '4': 1, '5': 9, '10': 'name'},
    {'1': 'detail', '3': 4, '4': 1, '5': 9, '10': 'detail'},
    {'1': 'caption', '3': 5, '4': 1, '5': 9, '10': 'caption'},
    {'1': 'value', '3': 6, '4': 1, '5': 1, '10': 'value'},
    {
      '1': 'track',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackRef',
      '10': 'track'
    },
    {'1': 'avatar', '3': 8, '4': 1, '5': 9, '10': 'avatar'},
    {
      '1': 'track_info',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Track',
      '10': 'trackInfo'
    },
  ],
};

/// Descriptor for `ChartEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List chartEntryDescriptor = $convert.base64Decode(
    'CgpDaGFydEVudHJ5EhIKBHJhbmsYASABKA1SBHJhbmsSDgoCaWQYAiABKAlSAmlkEhIKBG5hbW'
    'UYAyABKAlSBG5hbWUSFgoGZGV0YWlsGAQgASgJUgZkZXRhaWwSGAoHY2FwdGlvbhgFIAEoCVIH'
    'Y2FwdGlvbhIUCgV2YWx1ZRgGIAEoAVIFdmFsdWUSKgoFdHJhY2sYByABKAsyFC5rb29rYm94Ln'
    'YxLlRyYWNrUmVmUgV0cmFjaxIWCgZhdmF0YXIYCCABKAlSBmF2YXRhchIwCgp0cmFja19pbmZv'
    'GAkgASgLMhEua29va2JveC52MS5UcmFja1IJdHJhY2tJbmZv');

@$core.Deprecated('Use voteDescriptor instead')
const Vote$json = {
  '1': 'Vote',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
    {
      '1': 'choice',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.kookbox.v1.VoteChoice',
      '10': 'choice'
    },
  ],
};

/// Descriptor for `Vote`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List voteDescriptor = $convert.base64Decode(
    'CgRWb3RlEhkKCGVudHJ5X2lkGAEgASgJUgdlbnRyeUlkEi4KBmNob2ljZRgCIAEoDjIWLmtvb2'
    'tib3gudjEuVm90ZUNob2ljZVIGY2hvaWNl');

@$core.Deprecated('Use setTransportDescriptor instead')
const SetTransport$json = {
  '1': 'SetTransport',
  '2': [
    {'1': 'paused', '3': 1, '4': 1, '5': 8, '10': 'paused'},
  ],
};

/// Descriptor for `SetTransport`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setTransportDescriptor = $convert
    .base64Decode('CgxTZXRUcmFuc3BvcnQSFgoGcGF1c2VkGAEgASgIUgZwYXVzZWQ=');

@$core.Deprecated('Use setVolumeDescriptor instead')
const SetVolume$json = {
  '1': 'SetVolume',
  '2': [
    {'1': 'volume', '3': 1, '4': 1, '5': 13, '10': 'volume'},
  ],
};

/// Descriptor for `SetVolume`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setVolumeDescriptor =
    $convert.base64Decode('CglTZXRWb2x1bWUSFgoGdm9sdW1lGAEgASgNUgZ2b2x1bWU=');

@$core.Deprecated('Use banDescriptor instead')
const Ban$json = {
  '1': 'Ban',
  '2': [
    {
      '1': 'target',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.BanTarget',
      '10': 'target'
    },
    {
      '1': 'until_unix_ms',
      '3': 2,
      '4': 1,
      '5': 3,
      '9': 0,
      '10': 'untilUnixMs',
      '17': true
    },
    {
      '1': 'until_room_midnight',
      '3': 3,
      '4': 1,
      '5': 8,
      '10': 'untilRoomMidnight'
    },
  ],
  '8': [
    {'1': '_until_unix_ms'},
  ],
};

/// Descriptor for `Ban`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List banDescriptor = $convert.base64Decode(
    'CgNCYW4SLQoGdGFyZ2V0GAEgASgLMhUua29va2JveC52MS5CYW5UYXJnZXRSBnRhcmdldBInCg'
    '11bnRpbF91bml4X21zGAIgASgDSABSC3VudGlsVW5peE1ziAEBEi4KE3VudGlsX3Jvb21fbWlk'
    'bmlnaHQYAyABKAhSEXVudGlsUm9vbU1pZG5pZ2h0QhAKDl91bnRpbF91bml4X21z');

@$core.Deprecated('Use unbanDescriptor instead')
const Unban$json = {
  '1': 'Unban',
  '2': [
    {
      '1': 'target',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.BanTarget',
      '10': 'target'
    },
  ],
};

/// Descriptor for `Unban`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unbanDescriptor = $convert.base64Decode(
    'CgVVbmJhbhItCgZ0YXJnZXQYASABKAsyFS5rb29rYm94LnYxLkJhblRhcmdldFIGdGFyZ2V0');

@$core.Deprecated('Use setPolicyDescriptor instead')
const SetPolicy$json = {
  '1': 'SetPolicy',
  '2': [
    {'1': 'permission', '3': 1, '4': 1, '5': 9, '10': 'permission'},
    {'1': 'room_default', '3': 10, '4': 1, '5': 8, '9': 0, '10': 'roomDefault'},
    {'1': 'role', '3': 11, '4': 1, '5': 9, '9': 0, '10': 'role'},
    {'1': 'user_id', '3': 12, '4': 1, '5': 9, '9': 0, '10': 'userId'},
    {
      '1': 'spec',
      '3': 20,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PolicySpec',
      '9': 1,
      '10': 'spec'
    },
    {'1': 'legacy', '3': 21, '4': 1, '5': 9, '9': 1, '10': 'legacy'},
    {'1': 'clear', '3': 22, '4': 1, '5': 8, '9': 1, '10': 'clear'},
  ],
  '8': [
    {'1': 'scope'},
    {'1': 'change'},
  ],
};

/// Descriptor for `SetPolicy`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setPolicyDescriptor = $convert.base64Decode(
    'CglTZXRQb2xpY3kSHgoKcGVybWlzc2lvbhgBIAEoCVIKcGVybWlzc2lvbhIjCgxyb29tX2RlZm'
    'F1bHQYCiABKAhIAFILcm9vbURlZmF1bHQSFAoEcm9sZRgLIAEoCUgAUgRyb2xlEhkKB3VzZXJf'
    'aWQYDCABKAlIAFIGdXNlcklkEiwKBHNwZWMYFCABKAsyFi5rb29rYm94LnYxLlBvbGljeVNwZW'
    'NIAVIEc3BlYxIYCgZsZWdhY3kYFSABKAlIAVIGbGVnYWN5EhYKBWNsZWFyGBYgASgISAFSBWNs'
    'ZWFyQgcKBXNjb3BlQggKBmNoYW5nZQ==');

@$core.Deprecated('Use getPoliciesDescriptor instead')
const GetPolicies$json = {
  '1': 'GetPolicies',
  '2': [
    {'1': 'preview_user_id', '3': 1, '4': 1, '5': 9, '10': 'previewUserId'},
  ],
};

/// Descriptor for `GetPolicies`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getPoliciesDescriptor = $convert.base64Decode(
    'CgtHZXRQb2xpY2llcxImCg9wcmV2aWV3X3VzZXJfaWQYASABKAlSDXByZXZpZXdVc2VySWQ=');

@$core.Deprecated('Use pingDescriptor instead')
const Ping$json = {
  '1': 'Ping',
};

/// Descriptor for `Ping`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pingDescriptor = $convert.base64Decode('CgRQaW5n');

@$core.Deprecated('Use pingResultDescriptor instead')
const PingResult$json = {
  '1': 'PingResult',
};

/// Descriptor for `PingResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pingResultDescriptor =
    $convert.base64Decode('CgpQaW5nUmVzdWx0');

@$core.Deprecated('Use getPoliciesResultDescriptor instead')
const GetPoliciesResult$json = {
  '1': 'GetPoliciesResult',
  '2': [
    {
      '1': 'policies',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.ScopedPolicy',
      '10': 'policies'
    },
    {'1': 'time_zone', '3': 2, '4': 1, '5': 9, '10': 'timeZone'},
    {'1': 'now_local', '3': 3, '4': 1, '5': 9, '10': 'nowLocal'},
    {
      '1': 'preview',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PolicyPreview',
      '10': 'preview'
    },
  ],
};

/// Descriptor for `GetPoliciesResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getPoliciesResultDescriptor = $convert.base64Decode(
    'ChFHZXRQb2xpY2llc1Jlc3VsdBI0Cghwb2xpY2llcxgBIAMoCzIYLmtvb2tib3gudjEuU2NvcG'
    'VkUG9saWN5Ughwb2xpY2llcxIbCgl0aW1lX3pvbmUYAiABKAlSCHRpbWVab25lEhsKCW5vd19s'
    'b2NhbBgDIAEoCVIIbm93TG9jYWwSMwoHcHJldmlldxgEIAEoCzIZLmtvb2tib3gudjEuUG9saW'
    'N5UHJldmlld1IHcHJldmlldw==');

@$core.Deprecated('Use scopedPolicyDescriptor instead')
const ScopedPolicy$json = {
  '1': 'ScopedPolicy',
  '2': [
    {'1': 'permission', '3': 1, '4': 1, '5': 9, '10': 'permission'},
    {
      '1': 'spec',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PolicySpec',
      '10': 'spec'
    },
    {'1': 'room_default', '3': 10, '4': 1, '5': 8, '9': 0, '10': 'roomDefault'},
    {'1': 'role', '3': 11, '4': 1, '5': 9, '9': 0, '10': 'role'},
    {'1': 'user_id', '3': 12, '4': 1, '5': 9, '9': 0, '10': 'userId'},
  ],
  '8': [
    {'1': 'scope'},
  ],
};

/// Descriptor for `ScopedPolicy`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List scopedPolicyDescriptor = $convert.base64Decode(
    'CgxTY29wZWRQb2xpY3kSHgoKcGVybWlzc2lvbhgBIAEoCVIKcGVybWlzc2lvbhIqCgRzcGVjGA'
    'IgASgLMhYua29va2JveC52MS5Qb2xpY3lTcGVjUgRzcGVjEiMKDHJvb21fZGVmYXVsdBgKIAEo'
    'CEgAUgtyb29tRGVmYXVsdBIUCgRyb2xlGAsgASgJSABSBHJvbGUSGQoHdXNlcl9pZBgMIAEoCU'
    'gAUgZ1c2VySWRCBwoFc2NvcGU=');

@$core.Deprecated('Use policyPreviewDescriptor instead')
const PolicyPreview$json = {
  '1': 'PolicyPreview',
  '2': [
    {'1': 'role', '3': 1, '4': 1, '5': 9, '10': 'role'},
    {
      '1': 'window',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PolicyWindow',
      '10': 'window'
    },
    {'1': 'sources', '3': 3, '4': 3, '5': 9, '10': 'sources'},
  ],
};

/// Descriptor for `PolicyPreview`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List policyPreviewDescriptor = $convert.base64Decode(
    'Cg1Qb2xpY3lQcmV2aWV3EhIKBHJvbGUYASABKAlSBHJvbGUSMAoGd2luZG93GAIgASgLMhgua2'
    '9va2JveC52MS5Qb2xpY3lXaW5kb3dSBndpbmRvdxIYCgdzb3VyY2VzGAMgAygJUgdzb3VyY2Vz');

@$core.Deprecated('Use setRoomTimeZoneDescriptor instead')
const SetRoomTimeZone$json = {
  '1': 'SetRoomTimeZone',
  '2': [
    {'1': 'time_zone', '3': 1, '4': 1, '5': 9, '10': 'timeZone'},
  ],
};

/// Descriptor for `SetRoomTimeZone`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setRoomTimeZoneDescriptor = $convert.base64Decode(
    'Cg9TZXRSb29tVGltZVpvbmUSGwoJdGltZV96b25lGAEgASgJUgh0aW1lWm9uZQ==');

@$core.Deprecated('Use resultDescriptor instead')
const Result$json = {
  '1': 'Result',
  '2': [
    {'1': 'command_id', '3': 1, '4': 1, '5': 9, '10': 'commandId'},
    {
      '1': 'error',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Error',
      '9': 0,
      '10': 'error'
    },
    {
      '1': 'join_room',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.JoinRoomResult',
      '9': 0,
      '10': 'joinRoom'
    },
    {
      '1': 'request',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.RequestResult',
      '9': 0,
      '10': 'request'
    },
    {
      '1': 'search',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SearchResult',
      '9': 0,
      '10': 'search'
    },
    {
      '1': 'skip',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SkipResult',
      '9': 0,
      '10': 'skip'
    },
    {
      '1': 'vote',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.VoteResult',
      '9': 0,
      '10': 'vote'
    },
    {
      '1': 'set_transport',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetTransportResult',
      '9': 0,
      '10': 'setTransport'
    },
    {
      '1': 'set_volume',
      '3': 17,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetVolumeResult',
      '9': 0,
      '10': 'setVolume'
    },
    {
      '1': 'ban',
      '3': 18,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.BanResult',
      '9': 0,
      '10': 'ban'
    },
    {
      '1': 'unban',
      '3': 19,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.UnbanResult',
      '9': 0,
      '10': 'unban'
    },
    {
      '1': 'set_policy',
      '3': 20,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetPolicyResult',
      '9': 0,
      '10': 'setPolicy'
    },
    {
      '1': 'set_room_time_zone',
      '3': 21,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetRoomTimeZoneResult',
      '9': 0,
      '10': 'setRoomTimeZone'
    },
    {
      '1': 'update_room_theme',
      '3': 22,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.UpdateRoomThemeResult',
      '9': 0,
      '10': 'updateRoomTheme'
    },
    {
      '1': 'browse',
      '3': 23,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.BrowseResult',
      '9': 0,
      '10': 'browse'
    },
    {
      '1': 'put_room_event',
      '3': 24,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PutRoomEventResult',
      '9': 0,
      '10': 'putRoomEvent'
    },
    {
      '1': 'delete_room_event',
      '3': 25,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.DeleteRoomEventResult',
      '9': 0,
      '10': 'deleteRoomEvent'
    },
    {
      '1': 'list_room_events',
      '3': 26,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ListRoomEventsResult',
      '9': 0,
      '10': 'listRoomEvents'
    },
    {
      '1': 'set_track_seasons',
      '3': 27,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetTrackSeasonsResult',
      '9': 0,
      '10': 'setTrackSeasons'
    },
    {
      '1': 'rate',
      '3': 28,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.RateResult',
      '9': 0,
      '10': 'rate'
    },
    {
      '1': 'list_charts',
      '3': 30,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ListChartsResult',
      '9': 0,
      '10': 'listCharts'
    },
    {
      '1': 'get_chart',
      '3': 31,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.GetChartResult',
      '9': 0,
      '10': 'getChart'
    },
    {
      '1': 'clear_dedication',
      '3': 32,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ClearDedicationResult',
      '9': 0,
      '10': 'clearDedication'
    },
    {
      '1': 'get_stats',
      '3': 33,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.GetStatsResult',
      '9': 0,
      '10': 'getStats'
    },
    {
      '1': 'list_tags',
      '3': 34,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ListTagsResult',
      '9': 0,
      '10': 'listTags'
    },
    {
      '1': 'create_tag',
      '3': 35,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.CreateTagResult',
      '9': 0,
      '10': 'createTag'
    },
    {
      '1': 'apply_tags',
      '3': 36,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ApplyTagsResult',
      '9': 0,
      '10': 'applyTags'
    },
    {
      '1': 'tag_summary',
      '3': 37,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TagSummaryResult',
      '9': 0,
      '10': 'tagSummary'
    },
    {
      '1': 'rename_tag',
      '3': 38,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.RenameTagResult',
      '9': 0,
      '10': 'renameTag'
    },
    {
      '1': 'delete_tag',
      '3': 39,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.DeleteTagResult',
      '9': 0,
      '10': 'deleteTag'
    },
    {
      '1': 'set_tag_seasonal',
      '3': 40,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SetTagSeasonalResult',
      '9': 0,
      '10': 'setTagSeasonal'
    },
    {
      '1': 'get_room_tag_filter',
      '3': 41,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.RoomTagFilterResult',
      '9': 0,
      '10': 'getRoomTagFilter'
    },
    {
      '1': 'set_room_tag_filter',
      '3': 42,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.RoomTagFilterResult',
      '9': 0,
      '10': 'setRoomTagFilter'
    },
    {
      '1': 'get_policies',
      '3': 43,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.GetPoliciesResult',
      '9': 0,
      '10': 'getPolicies'
    },
    {
      '1': 'ping',
      '3': 44,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PingResult',
      '9': 0,
      '10': 'ping'
    },
    {
      '1': 'list_saved_themes',
      '3': 45,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ListSavedThemesResult',
      '9': 0,
      '10': 'listSavedThemes'
    },
    {
      '1': 'save_theme',
      '3': 46,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SaveThemeResult',
      '9': 0,
      '10': 'saveTheme'
    },
    {
      '1': 'rename_saved_theme',
      '3': 47,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.RenameSavedThemeResult',
      '9': 0,
      '10': 'renameSavedTheme'
    },
    {
      '1': 'delete_saved_theme',
      '3': 48,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.DeleteSavedThemeResult',
      '9': 0,
      '10': 'deleteSavedTheme'
    },
  ],
  '8': [
    {'1': 'outcome'},
  ],
};

/// Descriptor for `Result`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List resultDescriptor = $convert.base64Decode(
    'CgZSZXN1bHQSHQoKY29tbWFuZF9pZBgBIAEoCVIJY29tbWFuZElkEikKBWVycm9yGAogASgLMh'
    'Eua29va2JveC52MS5FcnJvckgAUgVlcnJvchI5Cglqb2luX3Jvb20YCyABKAsyGi5rb29rYm94'
    'LnYxLkpvaW5Sb29tUmVzdWx0SABSCGpvaW5Sb29tEjUKB3JlcXVlc3QYDCABKAsyGS5rb29rYm'
    '94LnYxLlJlcXVlc3RSZXN1bHRIAFIHcmVxdWVzdBIyCgZzZWFyY2gYDSABKAsyGC5rb29rYm94'
    'LnYxLlNlYXJjaFJlc3VsdEgAUgZzZWFyY2gSLAoEc2tpcBgOIAEoCzIWLmtvb2tib3gudjEuU2'
    'tpcFJlc3VsdEgAUgRza2lwEiwKBHZvdGUYDyABKAsyFi5rb29rYm94LnYxLlZvdGVSZXN1bHRI'
    'AFIEdm90ZRJFCg1zZXRfdHJhbnNwb3J0GBAgASgLMh4ua29va2JveC52MS5TZXRUcmFuc3Bvcn'
    'RSZXN1bHRIAFIMc2V0VHJhbnNwb3J0EjwKCnNldF92b2x1bWUYESABKAsyGy5rb29rYm94LnYx'
    'LlNldFZvbHVtZVJlc3VsdEgAUglzZXRWb2x1bWUSKQoDYmFuGBIgASgLMhUua29va2JveC52MS'
    '5CYW5SZXN1bHRIAFIDYmFuEi8KBXVuYmFuGBMgASgLMhcua29va2JveC52MS5VbmJhblJlc3Vs'
    'dEgAUgV1bmJhbhI8CgpzZXRfcG9saWN5GBQgASgLMhsua29va2JveC52MS5TZXRQb2xpY3lSZX'
    'N1bHRIAFIJc2V0UG9saWN5ElAKEnNldF9yb29tX3RpbWVfem9uZRgVIAEoCzIhLmtvb2tib3gu'
    'djEuU2V0Um9vbVRpbWVab25lUmVzdWx0SABSD3NldFJvb21UaW1lWm9uZRJPChF1cGRhdGVfcm'
    '9vbV90aGVtZRgWIAEoCzIhLmtvb2tib3gudjEuVXBkYXRlUm9vbVRoZW1lUmVzdWx0SABSD3Vw'
    'ZGF0ZVJvb21UaGVtZRIyCgZicm93c2UYFyABKAsyGC5rb29rYm94LnYxLkJyb3dzZVJlc3VsdE'
    'gAUgZicm93c2USRgoOcHV0X3Jvb21fZXZlbnQYGCABKAsyHi5rb29rYm94LnYxLlB1dFJvb21F'
    'dmVudFJlc3VsdEgAUgxwdXRSb29tRXZlbnQSTwoRZGVsZXRlX3Jvb21fZXZlbnQYGSABKAsyIS'
    '5rb29rYm94LnYxLkRlbGV0ZVJvb21FdmVudFJlc3VsdEgAUg9kZWxldGVSb29tRXZlbnQSTAoQ'
    'bGlzdF9yb29tX2V2ZW50cxgaIAEoCzIgLmtvb2tib3gudjEuTGlzdFJvb21FdmVudHNSZXN1bH'
    'RIAFIObGlzdFJvb21FdmVudHMSTwoRc2V0X3RyYWNrX3NlYXNvbnMYGyABKAsyIS5rb29rYm94'
    'LnYxLlNldFRyYWNrU2Vhc29uc1Jlc3VsdEgAUg9zZXRUcmFja1NlYXNvbnMSLAoEcmF0ZRgcIA'
    'EoCzIWLmtvb2tib3gudjEuUmF0ZVJlc3VsdEgAUgRyYXRlEj8KC2xpc3RfY2hhcnRzGB4gASgL'
    'Mhwua29va2JveC52MS5MaXN0Q2hhcnRzUmVzdWx0SABSCmxpc3RDaGFydHMSOQoJZ2V0X2NoYX'
    'J0GB8gASgLMhoua29va2JveC52MS5HZXRDaGFydFJlc3VsdEgAUghnZXRDaGFydBJOChBjbGVh'
    'cl9kZWRpY2F0aW9uGCAgASgLMiEua29va2JveC52MS5DbGVhckRlZGljYXRpb25SZXN1bHRIAF'
    'IPY2xlYXJEZWRpY2F0aW9uEjkKCWdldF9zdGF0cxghIAEoCzIaLmtvb2tib3gudjEuR2V0U3Rh'
    'dHNSZXN1bHRIAFIIZ2V0U3RhdHMSOQoJbGlzdF90YWdzGCIgASgLMhoua29va2JveC52MS5MaX'
    'N0VGFnc1Jlc3VsdEgAUghsaXN0VGFncxI8CgpjcmVhdGVfdGFnGCMgASgLMhsua29va2JveC52'
    'MS5DcmVhdGVUYWdSZXN1bHRIAFIJY3JlYXRlVGFnEjwKCmFwcGx5X3RhZ3MYJCABKAsyGy5rb2'
    '9rYm94LnYxLkFwcGx5VGFnc1Jlc3VsdEgAUglhcHBseVRhZ3MSPwoLdGFnX3N1bW1hcnkYJSAB'
    'KAsyHC5rb29rYm94LnYxLlRhZ1N1bW1hcnlSZXN1bHRIAFIKdGFnU3VtbWFyeRI8CgpyZW5hbW'
    'VfdGFnGCYgASgLMhsua29va2JveC52MS5SZW5hbWVUYWdSZXN1bHRIAFIJcmVuYW1lVGFnEjwK'
    'CmRlbGV0ZV90YWcYJyABKAsyGy5rb29rYm94LnYxLkRlbGV0ZVRhZ1Jlc3VsdEgAUglkZWxldG'
    'VUYWcSTAoQc2V0X3RhZ19zZWFzb25hbBgoIAEoCzIgLmtvb2tib3gudjEuU2V0VGFnU2Vhc29u'
    'YWxSZXN1bHRIAFIOc2V0VGFnU2Vhc29uYWwSUAoTZ2V0X3Jvb21fdGFnX2ZpbHRlchgpIAEoCz'
    'IfLmtvb2tib3gudjEuUm9vbVRhZ0ZpbHRlclJlc3VsdEgAUhBnZXRSb29tVGFnRmlsdGVyElAK'
    'E3NldF9yb29tX3RhZ19maWx0ZXIYKiABKAsyHy5rb29rYm94LnYxLlJvb21UYWdGaWx0ZXJSZX'
    'N1bHRIAFIQc2V0Um9vbVRhZ0ZpbHRlchJCCgxnZXRfcG9saWNpZXMYKyABKAsyHS5rb29rYm94'
    'LnYxLkdldFBvbGljaWVzUmVzdWx0SABSC2dldFBvbGljaWVzEiwKBHBpbmcYLCABKAsyFi5rb2'
    '9rYm94LnYxLlBpbmdSZXN1bHRIAFIEcGluZxJPChFsaXN0X3NhdmVkX3RoZW1lcxgtIAEoCzIh'
    'Lmtvb2tib3gudjEuTGlzdFNhdmVkVGhlbWVzUmVzdWx0SABSD2xpc3RTYXZlZFRoZW1lcxI8Cg'
    'pzYXZlX3RoZW1lGC4gASgLMhsua29va2JveC52MS5TYXZlVGhlbWVSZXN1bHRIAFIJc2F2ZVRo'
    'ZW1lElIKEnJlbmFtZV9zYXZlZF90aGVtZRgvIAEoCzIiLmtvb2tib3gudjEuUmVuYW1lU2F2ZW'
    'RUaGVtZVJlc3VsdEgAUhByZW5hbWVTYXZlZFRoZW1lElIKEmRlbGV0ZV9zYXZlZF90aGVtZRgw'
    'IAEoCzIiLmtvb2tib3gudjEuRGVsZXRlU2F2ZWRUaGVtZVJlc3VsdEgAUhBkZWxldGVTYXZlZF'
    'RoZW1lQgkKB291dGNvbWU=');

@$core.Deprecated('Use joinRoomResultDescriptor instead')
const JoinRoomResult$json = {
  '1': 'JoinRoomResult',
  '2': [
    {'1': 'epoch', '3': 1, '4': 1, '5': 9, '10': 'epoch'},
    {'1': 'seq', '3': 2, '4': 1, '5': 4, '10': 'seq'},
    {'1': 'resumed', '3': 3, '4': 1, '5': 8, '10': 'resumed'},
    {'1': 'build_id', '3': 4, '4': 1, '5': 9, '10': 'buildId'},
  ],
};

/// Descriptor for `JoinRoomResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List joinRoomResultDescriptor = $convert.base64Decode(
    'Cg5Kb2luUm9vbVJlc3VsdBIUCgVlcG9jaBgBIAEoCVIFZXBvY2gSEAoDc2VxGAIgASgEUgNzZX'
    'ESGAoHcmVzdW1lZBgDIAEoCFIHcmVzdW1lZBIZCghidWlsZF9pZBgEIAEoCVIHYnVpbGRJZA==');

@$core.Deprecated('Use requestResultDescriptor instead')
const RequestResult$json = {
  '1': 'RequestResult',
  '2': [
    {'1': 'entry_ids', '3': 1, '4': 3, '5': 9, '10': 'entryIds'},
  ],
};

/// Descriptor for `RequestResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List requestResultDescriptor = $convert.base64Decode(
    'Cg1SZXF1ZXN0UmVzdWx0EhsKCWVudHJ5X2lkcxgBIAMoCVIIZW50cnlJZHM=');

@$core.Deprecated('Use skipResultDescriptor instead')
const SkipResult$json = {
  '1': 'SkipResult',
};

/// Descriptor for `SkipResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List skipResultDescriptor =
    $convert.base64Decode('CgpTa2lwUmVzdWx0');

@$core.Deprecated('Use clearDedicationDescriptor instead')
const ClearDedication$json = {
  '1': 'ClearDedication',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
  ],
};

/// Descriptor for `ClearDedication`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List clearDedicationDescriptor = $convert.base64Decode(
    'Cg9DbGVhckRlZGljYXRpb24SGQoIZW50cnlfaWQYASABKAlSB2VudHJ5SWQ=');

@$core.Deprecated('Use clearDedicationResultDescriptor instead')
const ClearDedicationResult$json = {
  '1': 'ClearDedicationResult',
};

/// Descriptor for `ClearDedicationResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List clearDedicationResultDescriptor =
    $convert.base64Decode('ChVDbGVhckRlZGljYXRpb25SZXN1bHQ=');

@$core.Deprecated('Use voteResultDescriptor instead')
const VoteResult$json = {
  '1': 'VoteResult',
  '2': [
    {'1': 'started', '3': 1, '4': 1, '5': 8, '10': 'started'},
  ],
};

/// Descriptor for `VoteResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List voteResultDescriptor = $convert
    .base64Decode('CgpWb3RlUmVzdWx0EhgKB3N0YXJ0ZWQYASABKAhSB3N0YXJ0ZWQ=');

@$core.Deprecated('Use setTransportResultDescriptor instead')
const SetTransportResult$json = {
  '1': 'SetTransportResult',
};

/// Descriptor for `SetTransportResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setTransportResultDescriptor =
    $convert.base64Decode('ChJTZXRUcmFuc3BvcnRSZXN1bHQ=');

@$core.Deprecated('Use setVolumeResultDescriptor instead')
const SetVolumeResult$json = {
  '1': 'SetVolumeResult',
};

/// Descriptor for `SetVolumeResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setVolumeResultDescriptor =
    $convert.base64Decode('Cg9TZXRWb2x1bWVSZXN1bHQ=');

@$core.Deprecated('Use banResultDescriptor instead')
const BanResult$json = {
  '1': 'BanResult',
};

/// Descriptor for `BanResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List banResultDescriptor =
    $convert.base64Decode('CglCYW5SZXN1bHQ=');

@$core.Deprecated('Use unbanResultDescriptor instead')
const UnbanResult$json = {
  '1': 'UnbanResult',
};

/// Descriptor for `UnbanResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unbanResultDescriptor =
    $convert.base64Decode('CgtVbmJhblJlc3VsdA==');

@$core.Deprecated('Use setPolicyResultDescriptor instead')
const SetPolicyResult$json = {
  '1': 'SetPolicyResult',
};

/// Descriptor for `SetPolicyResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setPolicyResultDescriptor =
    $convert.base64Decode('Cg9TZXRQb2xpY3lSZXN1bHQ=');

@$core.Deprecated('Use setRoomTimeZoneResultDescriptor instead')
const SetRoomTimeZoneResult$json = {
  '1': 'SetRoomTimeZoneResult',
};

/// Descriptor for `SetRoomTimeZoneResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setRoomTimeZoneResultDescriptor =
    $convert.base64Decode('ChVTZXRSb29tVGltZVpvbmVSZXN1bHQ=');

@$core.Deprecated('Use updateRoomThemeDescriptor instead')
const UpdateRoomTheme$json = {
  '1': 'UpdateRoomTheme',
  '2': [
    {'1': 'skin_id', '3': 1, '4': 1, '5': 9, '10': 'skinId'},
    {'1': 'tokens_json', '3': 2, '4': 1, '5': 9, '10': 'tokensJson'},
  ],
};

/// Descriptor for `UpdateRoomTheme`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateRoomThemeDescriptor = $convert.base64Decode(
    'Cg9VcGRhdGVSb29tVGhlbWUSFwoHc2tpbl9pZBgBIAEoCVIGc2tpbklkEh8KC3Rva2Vuc19qc2'
    '9uGAIgASgJUgp0b2tlbnNKc29u');

@$core.Deprecated('Use updateRoomThemeResultDescriptor instead')
const UpdateRoomThemeResult$json = {
  '1': 'UpdateRoomThemeResult',
};

/// Descriptor for `UpdateRoomThemeResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateRoomThemeResultDescriptor =
    $convert.base64Decode('ChVVcGRhdGVSb29tVGhlbWVSZXN1bHQ=');

@$core.Deprecated('Use savedThemeDescriptor instead')
const SavedTheme$json = {
  '1': 'SavedTheme',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'skin_id', '3': 2, '4': 1, '5': 9, '10': 'skinId'},
    {'1': 'tokens_json', '3': 3, '4': 1, '5': 9, '10': 'tokensJson'},
  ],
};

/// Descriptor for `SavedTheme`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List savedThemeDescriptor = $convert.base64Decode(
    'CgpTYXZlZFRoZW1lEhIKBG5hbWUYASABKAlSBG5hbWUSFwoHc2tpbl9pZBgCIAEoCVIGc2tpbk'
    'lkEh8KC3Rva2Vuc19qc29uGAMgASgJUgp0b2tlbnNKc29u');

@$core.Deprecated('Use listSavedThemesDescriptor instead')
const ListSavedThemes$json = {
  '1': 'ListSavedThemes',
};

/// Descriptor for `ListSavedThemes`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSavedThemesDescriptor =
    $convert.base64Decode('Cg9MaXN0U2F2ZWRUaGVtZXM=');

@$core.Deprecated('Use listSavedThemesResultDescriptor instead')
const ListSavedThemesResult$json = {
  '1': 'ListSavedThemesResult',
  '2': [
    {
      '1': 'themes',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.SavedTheme',
      '10': 'themes'
    },
  ],
};

/// Descriptor for `ListSavedThemesResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSavedThemesResultDescriptor = $convert.base64Decode(
    'ChVMaXN0U2F2ZWRUaGVtZXNSZXN1bHQSLgoGdGhlbWVzGAEgAygLMhYua29va2JveC52MS5TYX'
    'ZlZFRoZW1lUgZ0aGVtZXM=');

@$core.Deprecated('Use saveThemeDescriptor instead')
const SaveTheme$json = {
  '1': 'SaveTheme',
  '2': [
    {
      '1': 'theme',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.SavedTheme',
      '10': 'theme'
    },
  ],
};

/// Descriptor for `SaveTheme`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List saveThemeDescriptor = $convert.base64Decode(
    'CglTYXZlVGhlbWUSLAoFdGhlbWUYASABKAsyFi5rb29rYm94LnYxLlNhdmVkVGhlbWVSBXRoZW'
    '1l');

@$core.Deprecated('Use saveThemeResultDescriptor instead')
const SaveThemeResult$json = {
  '1': 'SaveThemeResult',
};

/// Descriptor for `SaveThemeResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List saveThemeResultDescriptor =
    $convert.base64Decode('Cg9TYXZlVGhlbWVSZXN1bHQ=');

@$core.Deprecated('Use renameSavedThemeDescriptor instead')
const RenameSavedTheme$json = {
  '1': 'RenameSavedTheme',
  '2': [
    {'1': 'from', '3': 1, '4': 1, '5': 9, '10': 'from'},
    {'1': 'to', '3': 2, '4': 1, '5': 9, '10': 'to'},
  ],
};

/// Descriptor for `RenameSavedTheme`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renameSavedThemeDescriptor = $convert.base64Decode(
    'ChBSZW5hbWVTYXZlZFRoZW1lEhIKBGZyb20YASABKAlSBGZyb20SDgoCdG8YAiABKAlSAnRv');

@$core.Deprecated('Use renameSavedThemeResultDescriptor instead')
const RenameSavedThemeResult$json = {
  '1': 'RenameSavedThemeResult',
};

/// Descriptor for `RenameSavedThemeResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renameSavedThemeResultDescriptor =
    $convert.base64Decode('ChZSZW5hbWVTYXZlZFRoZW1lUmVzdWx0');

@$core.Deprecated('Use deleteSavedThemeDescriptor instead')
const DeleteSavedTheme$json = {
  '1': 'DeleteSavedTheme',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
  ],
};

/// Descriptor for `DeleteSavedTheme`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteSavedThemeDescriptor = $convert
    .base64Decode('ChBEZWxldGVTYXZlZFRoZW1lEhIKBG5hbWUYASABKAlSBG5hbWU=');

@$core.Deprecated('Use deleteSavedThemeResultDescriptor instead')
const DeleteSavedThemeResult$json = {
  '1': 'DeleteSavedThemeResult',
};

/// Descriptor for `DeleteSavedThemeResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteSavedThemeResultDescriptor =
    $convert.base64Decode('ChZEZWxldGVTYXZlZFRoZW1lUmVzdWx0');

@$core.Deprecated('Use putRoomEventDescriptor instead')
const PutRoomEvent$json = {
  '1': 'PutRoomEvent',
  '2': [
    {
      '1': 'event',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.RoomEvent',
      '10': 'event'
    },
    {'1': 'create_only', '3': 2, '4': 1, '5': 8, '10': 'createOnly'},
  ],
};

/// Descriptor for `PutRoomEvent`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List putRoomEventDescriptor = $convert.base64Decode(
    'CgxQdXRSb29tRXZlbnQSKwoFZXZlbnQYASABKAsyFS5rb29rYm94LnYxLlJvb21FdmVudFIFZX'
    'ZlbnQSHwoLY3JlYXRlX29ubHkYAiABKAhSCmNyZWF0ZU9ubHk=');

@$core.Deprecated('Use putRoomEventResultDescriptor instead')
const PutRoomEventResult$json = {
  '1': 'PutRoomEventResult',
};

/// Descriptor for `PutRoomEventResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List putRoomEventResultDescriptor =
    $convert.base64Decode('ChJQdXRSb29tRXZlbnRSZXN1bHQ=');

@$core.Deprecated('Use deleteRoomEventDescriptor instead')
const DeleteRoomEvent$json = {
  '1': 'DeleteRoomEvent',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
  ],
};

/// Descriptor for `DeleteRoomEvent`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteRoomEventDescriptor =
    $convert.base64Decode('Cg9EZWxldGVSb29tRXZlbnQSDgoCaWQYASABKAlSAmlk');

@$core.Deprecated('Use deleteRoomEventResultDescriptor instead')
const DeleteRoomEventResult$json = {
  '1': 'DeleteRoomEventResult',
};

/// Descriptor for `DeleteRoomEventResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteRoomEventResultDescriptor =
    $convert.base64Decode('ChVEZWxldGVSb29tRXZlbnRSZXN1bHQ=');

@$core.Deprecated('Use listRoomEventsDescriptor instead')
const ListRoomEvents$json = {
  '1': 'ListRoomEvents',
};

/// Descriptor for `ListRoomEvents`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listRoomEventsDescriptor =
    $convert.base64Decode('Cg5MaXN0Um9vbUV2ZW50cw==');

@$core.Deprecated('Use listRoomEventsResultDescriptor instead')
const ListRoomEventsResult$json = {
  '1': 'ListRoomEventsResult',
  '2': [
    {
      '1': 'events',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.RoomEvent',
      '10': 'events'
    },
    {'1': 'active_ids', '3': 2, '4': 3, '5': 9, '10': 'activeIds'},
    {'1': 'time_zone', '3': 3, '4': 1, '5': 9, '10': 'timeZone'},
    {'1': 'now_local', '3': 4, '4': 1, '5': 9, '10': 'nowLocal'},
  ],
};

/// Descriptor for `ListRoomEventsResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listRoomEventsResultDescriptor = $convert.base64Decode(
    'ChRMaXN0Um9vbUV2ZW50c1Jlc3VsdBItCgZldmVudHMYASADKAsyFS5rb29rYm94LnYxLlJvb2'
    '1FdmVudFIGZXZlbnRzEh0KCmFjdGl2ZV9pZHMYAiADKAlSCWFjdGl2ZUlkcxIbCgl0aW1lX3pv'
    'bmUYAyABKAlSCHRpbWVab25lEhsKCW5vd19sb2NhbBgEIAEoCVIIbm93TG9jYWw=');

@$core.Deprecated('Use setTrackSeasonsDescriptor instead')
const SetTrackSeasons$json = {
  '1': 'SetTrackSeasons',
  '2': [
    {
      '1': 'track',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackRef',
      '10': 'track'
    },
    {
      '1': 'seasons',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.TrackSeason',
      '10': 'seasons'
    },
  ],
};

/// Descriptor for `SetTrackSeasons`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setTrackSeasonsDescriptor = $convert.base64Decode(
    'Cg9TZXRUcmFja1NlYXNvbnMSKgoFdHJhY2sYASABKAsyFC5rb29rYm94LnYxLlRyYWNrUmVmUg'
    'V0cmFjaxIxCgdzZWFzb25zGAIgAygLMhcua29va2JveC52MS5UcmFja1NlYXNvblIHc2Vhc29u'
    'cw==');

@$core.Deprecated('Use setTrackSeasonsResultDescriptor instead')
const SetTrackSeasonsResult$json = {
  '1': 'SetTrackSeasonsResult',
};

/// Descriptor for `SetTrackSeasonsResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setTrackSeasonsResultDescriptor =
    $convert.base64Decode('ChVTZXRUcmFja1NlYXNvbnNSZXN1bHQ=');

@$core.Deprecated('Use listTagsDescriptor instead')
const ListTags$json = {
  '1': 'ListTags',
};

/// Descriptor for `ListTags`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listTagsDescriptor =
    $convert.base64Decode('CghMaXN0VGFncw==');

@$core.Deprecated('Use listTagsResultDescriptor instead')
const ListTagsResult$json = {
  '1': 'ListTagsResult',
  '2': [
    {
      '1': 'tags',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.LibraryTag',
      '10': 'tags'
    },
  ],
};

/// Descriptor for `ListTagsResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listTagsResultDescriptor = $convert.base64Decode(
    'Cg5MaXN0VGFnc1Jlc3VsdBIqCgR0YWdzGAEgAygLMhYua29va2JveC52MS5MaWJyYXJ5VGFnUg'
    'R0YWdz');

@$core.Deprecated('Use libraryTagDescriptor instead')
const LibraryTag$json = {
  '1': 'LibraryTag',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'seasonal', '3': 2, '4': 1, '5': 8, '10': 'seasonal'},
    {'1': 'tracks', '3': 3, '4': 1, '5': 13, '10': 'tracks'},
  ],
};

/// Descriptor for `LibraryTag`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List libraryTagDescriptor = $convert.base64Decode(
    'CgpMaWJyYXJ5VGFnEhIKBG5hbWUYASABKAlSBG5hbWUSGgoIc2Vhc29uYWwYAiABKAhSCHNlYX'
    'NvbmFsEhYKBnRyYWNrcxgDIAEoDVIGdHJhY2tz');

@$core.Deprecated('Use createTagDescriptor instead')
const CreateTag$json = {
  '1': 'CreateTag',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'seasonal', '3': 2, '4': 1, '5': 8, '10': 'seasonal'},
  ],
};

/// Descriptor for `CreateTag`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createTagDescriptor = $convert.base64Decode(
    'CglDcmVhdGVUYWcSEgoEbmFtZRgBIAEoCVIEbmFtZRIaCghzZWFzb25hbBgCIAEoCFIIc2Vhc2'
    '9uYWw=');

@$core.Deprecated('Use createTagResultDescriptor instead')
const CreateTagResult$json = {
  '1': 'CreateTagResult',
};

/// Descriptor for `CreateTagResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createTagResultDescriptor =
    $convert.base64Decode('Cg9DcmVhdGVUYWdSZXN1bHQ=');

@$core.Deprecated('Use tagTargetDescriptor instead')
const TagTarget$json = {
  '1': 'TagTarget',
  '2': [
    {
      '1': 'track',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackRef',
      '9': 0,
      '10': 'track'
    },
    {
      '1': 'node',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.BrowseNode',
      '9': 0,
      '10': 'node'
    },
  ],
  '8': [
    {'1': 'target'},
  ],
};

/// Descriptor for `TagTarget`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tagTargetDescriptor = $convert.base64Decode(
    'CglUYWdUYXJnZXQSLAoFdHJhY2sYASABKAsyFC5rb29rYm94LnYxLlRyYWNrUmVmSABSBXRyYW'
    'NrEiwKBG5vZGUYAiABKAsyFi5rb29rYm94LnYxLkJyb3dzZU5vZGVIAFIEbm9kZUIICgZ0YXJn'
    'ZXQ=');

@$core.Deprecated('Use applyTagsDescriptor instead')
const ApplyTags$json = {
  '1': 'ApplyTags',
  '2': [
    {
      '1': 'targets',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.TagTarget',
      '10': 'targets'
    },
    {'1': 'add', '3': 2, '4': 3, '5': 9, '10': 'add'},
    {'1': 'remove', '3': 3, '4': 3, '5': 9, '10': 'remove'},
  ],
};

/// Descriptor for `ApplyTags`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List applyTagsDescriptor = $convert.base64Decode(
    'CglBcHBseVRhZ3MSLwoHdGFyZ2V0cxgBIAMoCzIVLmtvb2tib3gudjEuVGFnVGFyZ2V0Ugd0YX'
    'JnZXRzEhAKA2FkZBgCIAMoCVIDYWRkEhYKBnJlbW92ZRgDIAMoCVIGcmVtb3Zl');

@$core.Deprecated('Use applyTagsResultDescriptor instead')
const ApplyTagsResult$json = {
  '1': 'ApplyTagsResult',
  '2': [
    {'1': 'tracks', '3': 1, '4': 1, '5': 13, '10': 'tracks'},
  ],
};

/// Descriptor for `ApplyTagsResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List applyTagsResultDescriptor = $convert
    .base64Decode('Cg9BcHBseVRhZ3NSZXN1bHQSFgoGdHJhY2tzGAEgASgNUgZ0cmFja3M=');

@$core.Deprecated('Use tagSummaryDescriptor instead')
const TagSummary$json = {
  '1': 'TagSummary',
  '2': [
    {
      '1': 'targets',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.TagTarget',
      '10': 'targets'
    },
  ],
};

/// Descriptor for `TagSummary`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tagSummaryDescriptor = $convert.base64Decode(
    'CgpUYWdTdW1tYXJ5Ei8KB3RhcmdldHMYASADKAsyFS5rb29rYm94LnYxLlRhZ1RhcmdldFIHdG'
    'FyZ2V0cw==');

@$core.Deprecated('Use tagSummaryResultDescriptor instead')
const TagSummaryResult$json = {
  '1': 'TagSummaryResult',
  '2': [
    {'1': 'tracks', '3': 1, '4': 1, '5': 13, '10': 'tracks'},
    {
      '1': 'tags',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.TagCount',
      '10': 'tags'
    },
  ],
};

/// Descriptor for `TagSummaryResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tagSummaryResultDescriptor = $convert.base64Decode(
    'ChBUYWdTdW1tYXJ5UmVzdWx0EhYKBnRyYWNrcxgBIAEoDVIGdHJhY2tzEigKBHRhZ3MYAiADKA'
    'syFC5rb29rYm94LnYxLlRhZ0NvdW50UgR0YWdz');

@$core.Deprecated('Use tagCountDescriptor instead')
const TagCount$json = {
  '1': 'TagCount',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'tracks', '3': 2, '4': 1, '5': 13, '10': 'tracks'},
  ],
};

/// Descriptor for `TagCount`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tagCountDescriptor = $convert.base64Decode(
    'CghUYWdDb3VudBISCgRuYW1lGAEgASgJUgRuYW1lEhYKBnRyYWNrcxgCIAEoDVIGdHJhY2tz');

@$core.Deprecated('Use renameTagDescriptor instead')
const RenameTag$json = {
  '1': 'RenameTag',
  '2': [
    {'1': 'from', '3': 1, '4': 1, '5': 9, '10': 'from'},
    {'1': 'to', '3': 2, '4': 1, '5': 9, '10': 'to'},
  ],
};

/// Descriptor for `RenameTag`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renameTagDescriptor = $convert.base64Decode(
    'CglSZW5hbWVUYWcSEgoEZnJvbRgBIAEoCVIEZnJvbRIOCgJ0bxgCIAEoCVICdG8=');

@$core.Deprecated('Use renameTagResultDescriptor instead')
const RenameTagResult$json = {
  '1': 'RenameTagResult',
  '2': [
    {'1': 'merged', '3': 1, '4': 1, '5': 8, '10': 'merged'},
  ],
};

/// Descriptor for `RenameTagResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renameTagResultDescriptor = $convert
    .base64Decode('Cg9SZW5hbWVUYWdSZXN1bHQSFgoGbWVyZ2VkGAEgASgIUgZtZXJnZWQ=');

@$core.Deprecated('Use deleteTagDescriptor instead')
const DeleteTag$json = {
  '1': 'DeleteTag',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
  ],
};

/// Descriptor for `DeleteTag`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteTagDescriptor =
    $convert.base64Decode('CglEZWxldGVUYWcSEgoEbmFtZRgBIAEoCVIEbmFtZQ==');

@$core.Deprecated('Use deleteTagResultDescriptor instead')
const DeleteTagResult$json = {
  '1': 'DeleteTagResult',
};

/// Descriptor for `DeleteTagResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteTagResultDescriptor =
    $convert.base64Decode('Cg9EZWxldGVUYWdSZXN1bHQ=');

@$core.Deprecated('Use setTagSeasonalDescriptor instead')
const SetTagSeasonal$json = {
  '1': 'SetTagSeasonal',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'seasonal', '3': 2, '4': 1, '5': 8, '10': 'seasonal'},
  ],
};

/// Descriptor for `SetTagSeasonal`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setTagSeasonalDescriptor = $convert.base64Decode(
    'Cg5TZXRUYWdTZWFzb25hbBISCgRuYW1lGAEgASgJUgRuYW1lEhoKCHNlYXNvbmFsGAIgASgIUg'
    'hzZWFzb25hbA==');

@$core.Deprecated('Use setTagSeasonalResultDescriptor instead')
const SetTagSeasonalResult$json = {
  '1': 'SetTagSeasonalResult',
};

/// Descriptor for `SetTagSeasonalResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setTagSeasonalResultDescriptor =
    $convert.base64Decode('ChRTZXRUYWdTZWFzb25hbFJlc3VsdA==');

@$core.Deprecated('Use getRoomTagFilterDescriptor instead')
const GetRoomTagFilter$json = {
  '1': 'GetRoomTagFilter',
};

/// Descriptor for `GetRoomTagFilter`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getRoomTagFilterDescriptor =
    $convert.base64Decode('ChBHZXRSb29tVGFnRmlsdGVy');

@$core.Deprecated('Use setRoomTagFilterDescriptor instead')
const SetRoomTagFilter$json = {
  '1': 'SetRoomTagFilter',
  '2': [
    {'1': 'only', '3': 1, '4': 3, '5': 9, '10': 'only'},
    {'1': 'never', '3': 2, '4': 3, '5': 9, '10': 'never'},
  ],
};

/// Descriptor for `SetRoomTagFilter`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setRoomTagFilterDescriptor = $convert.base64Decode(
    'ChBTZXRSb29tVGFnRmlsdGVyEhIKBG9ubHkYASADKAlSBG9ubHkSFAoFbmV2ZXIYAiADKAlSBW'
    '5ldmVy');

@$core.Deprecated('Use roomTagFilterResultDescriptor instead')
const RoomTagFilterResult$json = {
  '1': 'RoomTagFilterResult',
  '2': [
    {'1': 'only', '3': 1, '4': 3, '5': 9, '10': 'only'},
    {'1': 'never', '3': 2, '4': 3, '5': 9, '10': 'never'},
    {'1': 'matching', '3': 3, '4': 1, '5': 13, '10': 'matching'},
  ],
};

/// Descriptor for `RoomTagFilterResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List roomTagFilterResultDescriptor = $convert.base64Decode(
    'ChNSb29tVGFnRmlsdGVyUmVzdWx0EhIKBG9ubHkYASADKAlSBG9ubHkSFAoFbmV2ZXIYAiADKA'
    'lSBW5ldmVyEhoKCG1hdGNoaW5nGAMgASgNUghtYXRjaGluZw==');

@$core.Deprecated('Use searchResultDescriptor instead')
const SearchResult$json = {
  '1': 'SearchResult',
  '2': [
    {
      '1': 'tracks',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.Track',
      '10': 'tracks'
    },
    {'1': 'total', '3': 2, '4': 1, '5': 13, '10': 'total'},
    {'1': 'page', '3': 3, '4': 1, '5': 13, '10': 'page'},
    {
      '1': 'groups',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.SearchGroup',
      '10': 'groups'
    },
  ],
};

/// Descriptor for `SearchResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchResultDescriptor = $convert.base64Decode(
    'CgxTZWFyY2hSZXN1bHQSKQoGdHJhY2tzGAEgAygLMhEua29va2JveC52MS5UcmFja1IGdHJhY2'
    'tzEhQKBXRvdGFsGAIgASgNUgV0b3RhbBISCgRwYWdlGAMgASgNUgRwYWdlEi8KBmdyb3VwcxgE'
    'IAMoCzIXLmtvb2tib3gudjEuU2VhcmNoR3JvdXBSBmdyb3Vwcw==');

@$core.Deprecated('Use searchGroupDescriptor instead')
const SearchGroup$json = {
  '1': 'SearchGroup',
  '2': [
    {'1': 'source', '3': 1, '4': 1, '5': 9, '10': 'source'},
    {'1': 'label', '3': 2, '4': 1, '5': 9, '10': 'label'},
    {
      '1': 'tracks',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.Track',
      '10': 'tracks'
    },
    {'1': 'more', '3': 4, '4': 1, '5': 8, '10': 'more'},
    {
      '1': 'status',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.kookbox.v1.SearchGroupStatus',
      '10': 'status'
    },
    {'1': 'detail', '3': 6, '4': 1, '5': 9, '10': 'detail'},
    {
      '1': 'nodes',
      '3': 7,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.LibraryNode',
      '10': 'nodes'
    },
  ],
};

/// Descriptor for `SearchGroup`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchGroupDescriptor = $convert.base64Decode(
    'CgtTZWFyY2hHcm91cBIWCgZzb3VyY2UYASABKAlSBnNvdXJjZRIUCgVsYWJlbBgCIAEoCVIFbG'
    'FiZWwSKQoGdHJhY2tzGAMgAygLMhEua29va2JveC52MS5UcmFja1IGdHJhY2tzEhIKBG1vcmUY'
    'BCABKAhSBG1vcmUSNQoGc3RhdHVzGAUgASgOMh0ua29va2JveC52MS5TZWFyY2hHcm91cFN0YX'
    'R1c1IGc3RhdHVzEhYKBmRldGFpbBgGIAEoCVIGZGV0YWlsEi0KBW5vZGVzGAcgAygLMhcua29v'
    'a2JveC52MS5MaWJyYXJ5Tm9kZVIFbm9kZXM=');

@$core.Deprecated('Use errorDescriptor instead')
const Error$json = {
  '1': 'Error',
  '2': [
    {
      '1': 'code',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.kookbox.v1.ErrorCode',
      '10': 'code'
    },
    {
      '1': 'retry_at_unix_ms',
      '3': 2,
      '4': 1,
      '5': 3,
      '9': 0,
      '10': 'retryAtUnixMs',
      '17': true
    },
    {'1': 'detail', '3': 3, '4': 1, '5': 9, '10': 'detail'},
    {'1': 'source', '3': 4, '4': 1, '5': 9, '10': 'source'},
  ],
  '8': [
    {'1': '_retry_at_unix_ms'},
  ],
};

/// Descriptor for `Error`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List errorDescriptor = $convert.base64Decode(
    'CgVFcnJvchIpCgRjb2RlGAEgASgOMhUua29va2JveC52MS5FcnJvckNvZGVSBGNvZGUSLAoQcm'
    'V0cnlfYXRfdW5peF9tcxgCIAEoA0gAUg1yZXRyeUF0VW5peE1ziAEBEhYKBmRldGFpbBgDIAEo'
    'CVIGZGV0YWlsEhYKBnNvdXJjZRgEIAEoCVIGc291cmNlQhMKEV9yZXRyeV9hdF91bml4X21z');
