// This is a generated file - do not edit.
//
// Generated from kookbox/v1/event.proto.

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

@$core.Deprecated('Use queueChangeReasonDescriptor instead')
const QueueChangeReason$json = {
  '1': 'QueueChangeReason',
  '2': [
    {'1': 'QUEUE_CHANGE_REASON_UNSPECIFIED', '2': 0},
    {'1': 'QUEUE_CHANGE_REASON_TRACK_PLAYING_CHANGED', '2': 1},
    {'1': 'QUEUE_CHANGE_REASON_TRACK_SKIPPED', '2': 2},
    {'1': 'QUEUE_CHANGE_REASON_TRACK_ERRORED', '2': 3},
    {'1': 'QUEUE_CHANGE_REASON_TRACK_VOTED', '2': 4},
    {'1': 'QUEUE_CHANGE_REASON_TRACK_REQUESTED', '2': 5},
    {'1': 'QUEUE_CHANGE_REASON_UPCOMING_TRACK_SKIPPED', '2': 6},
    {'1': 'QUEUE_CHANGE_REASON_UPCOMING_TRACK_VOTED', '2': 7},
    {'1': 'QUEUE_CHANGE_REASON_FILLER', '2': 8},
    {'1': 'QUEUE_CHANGE_REASON_UPCOMING_REPLACED_WITH_REQUEST', '2': 9},
  ],
};

/// Descriptor for `QueueChangeReason`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List queueChangeReasonDescriptor = $convert.base64Decode(
    'ChFRdWV1ZUNoYW5nZVJlYXNvbhIjCh9RVUVVRV9DSEFOR0VfUkVBU09OX1VOU1BFQ0lGSUVEEA'
    'ASLQopUVVFVUVfQ0hBTkdFX1JFQVNPTl9UUkFDS19QTEFZSU5HX0NIQU5HRUQQARIlCiFRVUVV'
    'RV9DSEFOR0VfUkVBU09OX1RSQUNLX1NLSVBQRUQQAhIlCiFRVUVVRV9DSEFOR0VfUkVBU09OX1'
    'RSQUNLX0VSUk9SRUQQAxIjCh9RVUVVRV9DSEFOR0VfUkVBU09OX1RSQUNLX1ZPVEVEEAQSJwoj'
    'UVVFVUVfQ0hBTkdFX1JFQVNPTl9UUkFDS19SRVFVRVNURUQQBRIuCipRVUVVRV9DSEFOR0VfUk'
    'VBU09OX1VQQ09NSU5HX1RSQUNLX1NLSVBQRUQQBhIsCihRVUVVRV9DSEFOR0VfUkVBU09OX1VQ'
    'Q09NSU5HX1RSQUNLX1ZPVEVEEAcSHgoaUVVFVUVfQ0hBTkdFX1JFQVNPTl9GSUxMRVIQCBI2Cj'
    'JRVUVVRV9DSEFOR0VfUkVBU09OX1VQQ09NSU5HX1JFUExBQ0VEX1dJVEhfUkVRVUVTVBAJ');

@$core.Deprecated('Use eventDescriptor instead')
const Event$json = {
  '1': 'Event',
  '2': [
    {'1': 'room_id', '3': 1, '4': 1, '5': 9, '10': 'roomId'},
    {'1': 'seq', '3': 2, '4': 1, '5': 4, '10': 'seq'},
    {'1': 'at_unix_ms', '3': 3, '4': 1, '5': 3, '10': 'atUnixMs'},
    {
      '1': 'snapshot',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Snapshot',
      '9': 0,
      '10': 'snapshot'
    },
    {
      '1': 'track_changed',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackChanged',
      '9': 0,
      '10': 'trackChanged'
    },
    {
      '1': 'queue_changed',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.QueueChanged',
      '9': 0,
      '10': 'queueChanged'
    },
    {
      '1': 'reload',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Reload',
      '9': 0,
      '10': 'reload'
    },
  ],
  '8': [
    {'1': 'body'},
  ],
};

/// Descriptor for `Event`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List eventDescriptor = $convert.base64Decode(
    'CgVFdmVudBIXCgdyb29tX2lkGAEgASgJUgZyb29tSWQSEAoDc2VxGAIgASgEUgNzZXESHAoKYX'
    'RfdW5peF9tcxgDIAEoA1IIYXRVbml4TXMSMgoIc25hcHNob3QYCiABKAsyFC5rb29rYm94LnYx'
    'LlNuYXBzaG90SABSCHNuYXBzaG90Ej8KDXRyYWNrX2NoYW5nZWQYCyABKAsyGC5rb29rYm94Ln'
    'YxLlRyYWNrQ2hhbmdlZEgAUgx0cmFja0NoYW5nZWQSPwoNcXVldWVfY2hhbmdlZBgMIAEoCzIY'
    'Lmtvb2tib3gudjEuUXVldWVDaGFuZ2VkSABSDHF1ZXVlQ2hhbmdlZBIsCgZyZWxvYWQYDSABKA'
    'syEi5rb29rYm94LnYxLlJlbG9hZEgAUgZyZWxvYWRCBgoEYm9keQ==');

@$core.Deprecated('Use snapshotDescriptor instead')
const Snapshot$json = {
  '1': 'Snapshot',
  '2': [
    {'1': 'epoch', '3': 1, '4': 1, '5': 9, '10': 'epoch'},
    {
      '1': 'now_playing',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.QueueEntry',
      '10': 'nowPlaying'
    },
    {
      '1': 'now_playing_starts_at_stream_pos_ms',
      '3': 3,
      '4': 1,
      '5': 4,
      '9': 0,
      '10': 'nowPlayingStartsAtStreamPosMs',
      '17': true
    },
    {
      '1': 'now_playing_my_rating',
      '3': 4,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'nowPlayingMyRating',
      '17': true
    },
    {
      '1': 'queue',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.QueueEntry',
      '10': 'queue'
    },
  ],
  '8': [
    {'1': '_now_playing_starts_at_stream_pos_ms'},
    {'1': '_now_playing_my_rating'},
  ],
};

/// Descriptor for `Snapshot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List snapshotDescriptor = $convert.base64Decode(
    'CghTbmFwc2hvdBIUCgVlcG9jaBgBIAEoCVIFZXBvY2gSNwoLbm93X3BsYXlpbmcYAiABKAsyFi'
    '5rb29rYm94LnYxLlF1ZXVlRW50cnlSCm5vd1BsYXlpbmcSTwojbm93X3BsYXlpbmdfc3RhcnRz'
    'X2F0X3N0cmVhbV9wb3NfbXMYAyABKARIAFIdbm93UGxheWluZ1N0YXJ0c0F0U3RyZWFtUG9zTX'
    'OIAQESNgoVbm93X3BsYXlpbmdfbXlfcmF0aW5nGAQgASgNSAFSEm5vd1BsYXlpbmdNeVJhdGlu'
    'Z4gBARIsCgVxdWV1ZRgFIAMoCzIWLmtvb2tib3gudjEuUXVldWVFbnRyeVIFcXVldWVCJgokX2'
    '5vd19wbGF5aW5nX3N0YXJ0c19hdF9zdHJlYW1fcG9zX21zQhgKFl9ub3dfcGxheWluZ19teV9y'
    'YXRpbmc=');

@$core.Deprecated('Use trackChangedDescriptor instead')
const TrackChanged$json = {
  '1': 'TrackChanged',
  '2': [
    {
      '1': 'entry',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.QueueEntry',
      '10': 'entry'
    },
    {
      '1': 'starts_at_stream_pos_ms',
      '3': 2,
      '4': 1,
      '5': 4,
      '9': 0,
      '10': 'startsAtStreamPosMs',
      '17': true
    },
    {
      '1': 'my_rating',
      '3': 3,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'myRating',
      '17': true
    },
  ],
  '8': [
    {'1': '_starts_at_stream_pos_ms'},
    {'1': '_my_rating'},
  ],
};

/// Descriptor for `TrackChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List trackChangedDescriptor = $convert.base64Decode(
    'CgxUcmFja0NoYW5nZWQSLAoFZW50cnkYASABKAsyFi5rb29rYm94LnYxLlF1ZXVlRW50cnlSBW'
    'VudHJ5EjkKF3N0YXJ0c19hdF9zdHJlYW1fcG9zX21zGAIgASgESABSE3N0YXJ0c0F0U3RyZWFt'
    'UG9zTXOIAQESIAoJbXlfcmF0aW5nGAMgASgNSAFSCG15UmF0aW5niAEBQhoKGF9zdGFydHNfYX'
    'Rfc3RyZWFtX3Bvc19tc0IMCgpfbXlfcmF0aW5n');

@$core.Deprecated('Use queueChangedDescriptor instead')
const QueueChanged$json = {
  '1': 'QueueChanged',
  '2': [
    {
      '1': 'reason',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.kookbox.v1.QueueChangeReason',
      '10': 'reason'
    },
    {'1': 'by_user_id', '3': 2, '4': 1, '5': 9, '10': 'byUserId'},
    {
      '1': 'ops',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.QueueOp',
      '10': 'ops'
    },
  ],
};

/// Descriptor for `QueueChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List queueChangedDescriptor = $convert.base64Decode(
    'CgxRdWV1ZUNoYW5nZWQSNQoGcmVhc29uGAEgASgOMh0ua29va2JveC52MS5RdWV1ZUNoYW5nZV'
    'JlYXNvblIGcmVhc29uEhwKCmJ5X3VzZXJfaWQYAiABKAlSCGJ5VXNlcklkEiUKA29wcxgDIAMo'
    'CzITLmtvb2tib3gudjEuUXVldWVPcFIDb3Bz');

@$core.Deprecated('Use queueOpDescriptor instead')
const QueueOp$json = {
  '1': 'QueueOp',
  '2': [
    {
      '1': 'insert',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.QueueInsert',
      '9': 0,
      '10': 'insert'
    },
    {
      '1': 'remove',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.QueueRemove',
      '9': 0,
      '10': 'remove'
    },
    {
      '1': 'move',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.QueueMove',
      '9': 0,
      '10': 'move'
    },
    {
      '1': 'update',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.QueueUpdate',
      '9': 0,
      '10': 'update'
    },
  ],
  '8': [
    {'1': 'op'},
  ],
};

/// Descriptor for `QueueOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List queueOpDescriptor = $convert.base64Decode(
    'CgdRdWV1ZU9wEjEKBmluc2VydBgKIAEoCzIXLmtvb2tib3gudjEuUXVldWVJbnNlcnRIAFIGaW'
    '5zZXJ0EjEKBnJlbW92ZRgLIAEoCzIXLmtvb2tib3gudjEuUXVldWVSZW1vdmVIAFIGcmVtb3Zl'
    'EisKBG1vdmUYDCABKAsyFS5rb29rYm94LnYxLlF1ZXVlTW92ZUgAUgRtb3ZlEjEKBnVwZGF0ZR'
    'gNIAEoCzIXLmtvb2tib3gudjEuUXVldWVVcGRhdGVIAFIGdXBkYXRlQgQKAm9w');

@$core.Deprecated('Use queueInsertDescriptor instead')
const QueueInsert$json = {
  '1': 'QueueInsert',
  '2': [
    {'1': 'index', '3': 1, '4': 1, '5': 13, '10': 'index'},
    {
      '1': 'entry',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.QueueEntry',
      '10': 'entry'
    },
  ],
};

/// Descriptor for `QueueInsert`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List queueInsertDescriptor = $convert.base64Decode(
    'CgtRdWV1ZUluc2VydBIUCgVpbmRleBgBIAEoDVIFaW5kZXgSLAoFZW50cnkYAiABKAsyFi5rb2'
    '9rYm94LnYxLlF1ZXVlRW50cnlSBWVudHJ5');

@$core.Deprecated('Use queueRemoveDescriptor instead')
const QueueRemove$json = {
  '1': 'QueueRemove',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
  ],
};

/// Descriptor for `QueueRemove`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List queueRemoveDescriptor = $convert
    .base64Decode('CgtRdWV1ZVJlbW92ZRIZCghlbnRyeV9pZBgBIAEoCVIHZW50cnlJZA==');

@$core.Deprecated('Use queueMoveDescriptor instead')
const QueueMove$json = {
  '1': 'QueueMove',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
    {'1': 'to_index', '3': 2, '4': 1, '5': 13, '10': 'toIndex'},
  ],
};

/// Descriptor for `QueueMove`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List queueMoveDescriptor = $convert.base64Decode(
    'CglRdWV1ZU1vdmUSGQoIZW50cnlfaWQYASABKAlSB2VudHJ5SWQSGQoIdG9faW5kZXgYAiABKA'
    '1SB3RvSW5kZXg=');

@$core.Deprecated('Use queueUpdateDescriptor instead')
const QueueUpdate$json = {
  '1': 'QueueUpdate',
  '2': [
    {
      '1': 'entry',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.QueueEntry',
      '10': 'entry'
    },
  ],
};

/// Descriptor for `QueueUpdate`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List queueUpdateDescriptor = $convert.base64Decode(
    'CgtRdWV1ZVVwZGF0ZRIsCgVlbnRyeRgBIAEoCzIWLmtvb2tib3gudjEuUXVldWVFbnRyeVIFZW'
    '50cnk=');

@$core.Deprecated('Use reloadDescriptor instead')
const Reload$json = {
  '1': 'Reload',
  '2': [
    {'1': 'server_protocol', '3': 1, '4': 1, '5': 13, '10': 'serverProtocol'},
  ],
};

/// Descriptor for `Reload`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List reloadDescriptor = $convert.base64Decode(
    'CgZSZWxvYWQSJwoPc2VydmVyX3Byb3RvY29sGAEgASgNUg5zZXJ2ZXJQcm90b2NvbA==');
