// This is a generated file - do not edit.
//
// Generated from kookbox/v1/model.proto.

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

@$core.Deprecated('Use voteChoiceDescriptor instead')
const VoteChoice$json = {
  '1': 'VoteChoice',
  '2': [
    {'1': 'VOTE_CHOICE_UNSPECIFIED', '2': 0},
    {'1': 'VOTE_CHOICE_KEEP', '2': 1},
    {'1': 'VOTE_CHOICE_SKIP', '2': 2},
  ],
};

/// Descriptor for `VoteChoice`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List voteChoiceDescriptor = $convert.base64Decode(
    'CgpWb3RlQ2hvaWNlEhsKF1ZPVEVfQ0hPSUNFX1VOU1BFQ0lGSUVEEAASFAoQVk9URV9DSE9JQ0'
    'VfS0VFUBABEhQKEFZPVEVfQ0hPSUNFX1NLSVAQAg==');

@$core.Deprecated('Use pollOutcomeDescriptor instead')
const PollOutcome$json = {
  '1': 'PollOutcome',
  '2': [
    {'1': 'POLL_OUTCOME_UNSPECIFIED', '2': 0},
    {'1': 'POLL_OUTCOME_KEPT', '2': 1},
    {'1': 'POLL_OUTCOME_TIED', '2': 2},
    {'1': 'POLL_OUTCOME_VOTED_OFF', '2': 3},
  ],
};

/// Descriptor for `PollOutcome`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List pollOutcomeDescriptor = $convert.base64Decode(
    'CgtQb2xsT3V0Y29tZRIcChhQT0xMX09VVENPTUVfVU5TUEVDSUZJRUQQABIVChFQT0xMX09VVE'
    'NPTUVfS0VQVBABEhUKEVBPTExfT1VUQ09NRV9USUVEEAISGgoWUE9MTF9PVVRDT01FX1ZPVEVE'
    'X09GRhAD');

@$core.Deprecated('Use weekdayDescriptor instead')
const Weekday$json = {
  '1': 'Weekday',
  '2': [
    {'1': 'WEEKDAY_UNSPECIFIED', '2': 0},
    {'1': 'WEEKDAY_MONDAY', '2': 1},
    {'1': 'WEEKDAY_TUESDAY', '2': 2},
    {'1': 'WEEKDAY_WEDNESDAY', '2': 3},
    {'1': 'WEEKDAY_THURSDAY', '2': 4},
    {'1': 'WEEKDAY_FRIDAY', '2': 5},
    {'1': 'WEEKDAY_SATURDAY', '2': 6},
    {'1': 'WEEKDAY_SUNDAY', '2': 7},
  ],
};

/// Descriptor for `Weekday`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List weekdayDescriptor = $convert.base64Decode(
    'CgdXZWVrZGF5EhcKE1dFRUtEQVlfVU5TUEVDSUZJRUQQABISCg5XRUVLREFZX01PTkRBWRABEh'
    'MKD1dFRUtEQVlfVFVFU0RBWRACEhUKEVdFRUtEQVlfV0VETkVTREFZEAMSFAoQV0VFS0RBWV9U'
    'SFVSU0RBWRAEEhIKDldFRUtEQVlfRlJJREFZEAUSFAoQV0VFS0RBWV9TQVRVUkRBWRAGEhIKDl'
    'dFRUtEQVlfU1VOREFZEAc=');

@$core.Deprecated('Use trackRefDescriptor instead')
const TrackRef$json = {
  '1': 'TrackRef',
  '2': [
    {'1': 'source', '3': 1, '4': 1, '5': 9, '10': 'source'},
    {'1': 'id', '3': 2, '4': 1, '5': 9, '10': 'id'},
  ],
};

/// Descriptor for `TrackRef`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List trackRefDescriptor = $convert.base64Decode(
    'CghUcmFja1JlZhIWCgZzb3VyY2UYASABKAlSBnNvdXJjZRIOCgJpZBgCIAEoCVICaWQ=');

@$core.Deprecated('Use albumRefDescriptor instead')
const AlbumRef$json = {
  '1': 'AlbumRef',
  '2': [
    {'1': 'source', '3': 1, '4': 1, '5': 9, '10': 'source'},
    {'1': 'id', '3': 2, '4': 1, '5': 9, '10': 'id'},
  ],
};

/// Descriptor for `AlbumRef`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List albumRefDescriptor = $convert.base64Decode(
    'CghBbGJ1bVJlZhIWCgZzb3VyY2UYASABKAlSBnNvdXJjZRIOCgJpZBgCIAEoCVICaWQ=');

@$core.Deprecated('Use trackDescriptor instead')
const Track$json = {
  '1': 'Track',
  '2': [
    {
      '1': 'ref',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackRef',
      '10': 'ref'
    },
    {'1': 'title', '3': 2, '4': 1, '5': 9, '10': 'title'},
    {'1': 'artist', '3': 3, '4': 1, '5': 9, '10': 'artist'},
    {'1': 'album', '3': 4, '4': 1, '5': 9, '10': 'album'},
    {'1': 'duration_ms', '3': 5, '4': 1, '5': 13, '10': 'durationMs'},
    {'1': 'art_url', '3': 6, '4': 1, '5': 9, '10': 'artUrl'},
    {'1': 'link', '3': 7, '4': 1, '5': 9, '10': 'link'},
    {'1': 'also_on', '3': 8, '4': 3, '5': 9, '10': 'alsoOn'},
    {
      '1': 'added_unix_ms',
      '3': 9,
      '4': 1,
      '5': 3,
      '9': 0,
      '10': 'addedUnixMs',
      '17': true
    },
    {
      '1': 'rating',
      '3': 10,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'rating',
      '17': true
    },
    {'1': 'tags', '3': 11, '4': 3, '5': 9, '10': 'tags'},
  ],
  '8': [
    {'1': '_added_unix_ms'},
    {'1': '_rating'},
  ],
};

/// Descriptor for `Track`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List trackDescriptor = $convert.base64Decode(
    'CgVUcmFjaxImCgNyZWYYASABKAsyFC5rb29rYm94LnYxLlRyYWNrUmVmUgNyZWYSFAoFdGl0bG'
    'UYAiABKAlSBXRpdGxlEhYKBmFydGlzdBgDIAEoCVIGYXJ0aXN0EhQKBWFsYnVtGAQgASgJUgVh'
    'bGJ1bRIfCgtkdXJhdGlvbl9tcxgFIAEoDVIKZHVyYXRpb25NcxIXCgdhcnRfdXJsGAYgASgJUg'
    'ZhcnRVcmwSEgoEbGluaxgHIAEoCVIEbGluaxIXCgdhbHNvX29uGAggAygJUgZhbHNvT24SJwoN'
    'YWRkZWRfdW5peF9tcxgJIAEoA0gAUgthZGRlZFVuaXhNc4gBARIbCgZyYXRpbmcYCiABKA1IAV'
    'IGcmF0aW5niAEBEhIKBHRhZ3MYCyADKAlSBHRhZ3NCEAoOX2FkZGVkX3VuaXhfbXNCCQoHX3Jh'
    'dGluZw==');

@$core.Deprecated('Use queueEntryDescriptor instead')
const QueueEntry$json = {
  '1': 'QueueEntry',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'track',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Track',
      '10': 'track'
    },
    {
      '1': 'requested_by_user_id',
      '3': 3,
      '4': 1,
      '5': 9,
      '10': 'requestedByUserId'
    },
    {'1': 'dedication', '3': 4, '4': 1, '5': 9, '10': 'dedication'},
    {'1': 'locked', '3': 5, '4': 1, '5': 8, '10': 'locked'},
    {'1': 'non_autoplay', '3': 6, '4': 1, '5': 8, '10': 'nonAutoplay'},
    {
      '1': 'poll',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Poll',
      '10': 'poll'
    },
    {
      '1': 'requested_by_name',
      '3': 8,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'requestedByName',
      '17': true
    },
    {
      '1': 'dedicated_to_user_id',
      '3': 9,
      '4': 1,
      '5': 9,
      '10': 'dedicatedToUserId'
    },
    {
      '1': 'dedicated_to_name',
      '3': 10,
      '4': 1,
      '5': 9,
      '9': 1,
      '10': 'dedicatedToName',
      '17': true
    },
    {
      '1': 'requested_by_avatar',
      '3': 11,
      '4': 1,
      '5': 9,
      '9': 2,
      '10': 'requestedByAvatar',
      '17': true
    },
    {
      '1': 'dedicated_to_avatar',
      '3': 12,
      '4': 1,
      '5': 9,
      '9': 3,
      '10': 'dedicatedToAvatar',
      '17': true
    },
  ],
  '8': [
    {'1': '_requested_by_name'},
    {'1': '_dedicated_to_name'},
    {'1': '_requested_by_avatar'},
    {'1': '_dedicated_to_avatar'},
  ],
};

/// Descriptor for `QueueEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List queueEntryDescriptor = $convert.base64Decode(
    'CgpRdWV1ZUVudHJ5Eg4KAmlkGAEgASgJUgJpZBInCgV0cmFjaxgCIAEoCzIRLmtvb2tib3gudj'
    'EuVHJhY2tSBXRyYWNrEi8KFHJlcXVlc3RlZF9ieV91c2VyX2lkGAMgASgJUhFyZXF1ZXN0ZWRC'
    'eVVzZXJJZBIeCgpkZWRpY2F0aW9uGAQgASgJUgpkZWRpY2F0aW9uEhYKBmxvY2tlZBgFIAEoCF'
    'IGbG9ja2VkEiEKDG5vbl9hdXRvcGxheRgGIAEoCFILbm9uQXV0b3BsYXkSJAoEcG9sbBgHIAEo'
    'CzIQLmtvb2tib3gudjEuUG9sbFIEcG9sbBIvChFyZXF1ZXN0ZWRfYnlfbmFtZRgIIAEoCUgAUg'
    '9yZXF1ZXN0ZWRCeU5hbWWIAQESLwoUZGVkaWNhdGVkX3RvX3VzZXJfaWQYCSABKAlSEWRlZGlj'
    'YXRlZFRvVXNlcklkEi8KEWRlZGljYXRlZF90b19uYW1lGAogASgJSAFSD2RlZGljYXRlZFRvTm'
    'FtZYgBARIzChNyZXF1ZXN0ZWRfYnlfYXZhdGFyGAsgASgJSAJSEXJlcXVlc3RlZEJ5QXZhdGFy'
    'iAEBEjMKE2RlZGljYXRlZF90b19hdmF0YXIYDCABKAlIA1IRZGVkaWNhdGVkVG9BdmF0YXKIAQ'
    'FCFAoSX3JlcXVlc3RlZF9ieV9uYW1lQhQKEl9kZWRpY2F0ZWRfdG9fbmFtZUIWChRfcmVxdWVz'
    'dGVkX2J5X2F2YXRhckIWChRfZGVkaWNhdGVkX3RvX2F2YXRhcg==');

@$core.Deprecated('Use pollDescriptor instead')
const Poll$json = {
  '1': 'Poll',
  '2': [
    {
      '1': 'started_by_user_id',
      '3': 1,
      '4': 1,
      '5': 9,
      '10': 'startedByUserId'
    },
    {'1': 'ends_at_unix_ms', '3': 2, '4': 1, '5': 3, '10': 'endsAtUnixMs'},
    {'1': 'duration_ms', '3': 3, '4': 1, '5': 13, '10': 'durationMs'},
    {'1': 'keep_user_ids', '3': 4, '4': 3, '5': 9, '10': 'keepUserIds'},
    {'1': 'skip_user_ids', '3': 5, '4': 3, '5': 9, '10': 'skipUserIds'},
    {
      '1': 'outcome',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.kookbox.v1.PollOutcome',
      '10': 'outcome'
    },
    {'1': 'started_by_name', '3': 7, '4': 1, '5': 9, '10': 'startedByName'},
  ],
};

/// Descriptor for `Poll`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pollDescriptor = $convert.base64Decode(
    'CgRQb2xsEisKEnN0YXJ0ZWRfYnlfdXNlcl9pZBgBIAEoCVIPc3RhcnRlZEJ5VXNlcklkEiUKD2'
    'VuZHNfYXRfdW5peF9tcxgCIAEoA1IMZW5kc0F0VW5peE1zEh8KC2R1cmF0aW9uX21zGAMgASgN'
    'UgpkdXJhdGlvbk1zEiIKDWtlZXBfdXNlcl9pZHMYBCADKAlSC2tlZXBVc2VySWRzEiIKDXNraX'
    'BfdXNlcl9pZHMYBSADKAlSC3NraXBVc2VySWRzEjEKB291dGNvbWUYBiABKA4yFy5rb29rYm94'
    'LnYxLlBvbGxPdXRjb21lUgdvdXRjb21lEiYKD3N0YXJ0ZWRfYnlfbmFtZRgHIAEoCVINc3Rhcn'
    'RlZEJ5TmFtZQ==');

@$core.Deprecated('Use banTargetDescriptor instead')
const BanTarget$json = {
  '1': 'BanTarget',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '9': 0, '10': 'userId'},
    {
      '1': 'track',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackRef',
      '9': 0,
      '10': 'track'
    },
  ],
  '8': [
    {'1': 'target'},
  ],
};

/// Descriptor for `BanTarget`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List banTargetDescriptor = $convert.base64Decode(
    'CglCYW5UYXJnZXQSGQoHdXNlcl9pZBgBIAEoCUgAUgZ1c2VySWQSLAoFdHJhY2sYAiABKAsyFC'
    '5rb29rYm94LnYxLlRyYWNrUmVmSABSBXRyYWNrQggKBnRhcmdldA==');

@$core.Deprecated('Use banInfoDescriptor instead')
const BanInfo$json = {
  '1': 'BanInfo',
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
    {'1': 'by_user_id', '3': 3, '4': 1, '5': 9, '10': 'byUserId'},
    {'1': 'by_name', '3': 4, '4': 1, '5': 9, '10': 'byName'},
    {'1': 'target_name', '3': 5, '4': 1, '5': 9, '10': 'targetName'},
  ],
  '8': [
    {'1': '_until_unix_ms'},
  ],
};

/// Descriptor for `BanInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List banInfoDescriptor = $convert.base64Decode(
    'CgdCYW5JbmZvEi0KBnRhcmdldBgBIAEoCzIVLmtvb2tib3gudjEuQmFuVGFyZ2V0UgZ0YXJnZX'
    'QSJwoNdW50aWxfdW5peF9tcxgCIAEoA0gAUgt1bnRpbFVuaXhNc4gBARIcCgpieV91c2VyX2lk'
    'GAMgASgJUghieVVzZXJJZBIXCgdieV9uYW1lGAQgASgJUgZieU5hbWUSHwoLdGFyZ2V0X25hbW'
    'UYBSABKAlSCnRhcmdldE5hbWVCEAoOX3VudGlsX3VuaXhfbXM=');

@$core.Deprecated('Use policySpecDescriptor instead')
const PolicySpec$json = {
  '1': 'PolicySpec',
  '2': [
    {
      '1': 'rules',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.PolicyRule',
      '10': 'rules'
    },
  ],
};

/// Descriptor for `PolicySpec`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List policySpecDescriptor = $convert.base64Decode(
    'CgpQb2xpY3lTcGVjEiwKBXJ1bGVzGAEgAygLMhYua29va2JveC52MS5Qb2xpY3lSdWxlUgVydW'
    'xlcw==');

@$core.Deprecated('Use policyRuleDescriptor instead')
const PolicyRule$json = {
  '1': 'PolicyRule',
  '2': [
    {
      '1': 'days',
      '3': 1,
      '4': 3,
      '5': 14,
      '6': '.kookbox.v1.Weekday',
      '10': 'days'
    },
    {
      '1': 'from_minute',
      '3': 2,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'fromMinute',
      '17': true
    },
    {
      '1': 'to_minute',
      '3': 3,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'toMinute',
      '17': true
    },
    {'1': 'deny', '3': 4, '4': 1, '5': 8, '10': 'deny'},
    {
      '1': 'quota_count',
      '3': 5,
      '4': 1,
      '5': 13,
      '9': 2,
      '10': 'quotaCount',
      '17': true
    },
    {
      '1': 'quota_window_minutes',
      '3': 6,
      '4': 1,
      '5': 13,
      '9': 3,
      '10': 'quotaWindowMinutes',
      '17': true
    },
  ],
  '8': [
    {'1': '_from_minute'},
    {'1': '_to_minute'},
    {'1': '_quota_count'},
    {'1': '_quota_window_minutes'},
  ],
};

/// Descriptor for `PolicyRule`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List policyRuleDescriptor = $convert.base64Decode(
    'CgpQb2xpY3lSdWxlEicKBGRheXMYASADKA4yEy5rb29rYm94LnYxLldlZWtkYXlSBGRheXMSJA'
    'oLZnJvbV9taW51dGUYAiABKA1IAFIKZnJvbU1pbnV0ZYgBARIgCgl0b19taW51dGUYAyABKA1I'
    'AVIIdG9NaW51dGWIAQESEgoEZGVueRgEIAEoCFIEZGVueRIkCgtxdW90YV9jb3VudBgFIAEoDU'
    'gCUgpxdW90YUNvdW50iAEBEjUKFHF1b3RhX3dpbmRvd19taW51dGVzGAYgASgNSANSEnF1b3Rh'
    'V2luZG93TWludXRlc4gBAUIOCgxfZnJvbV9taW51dGVCDAoKX3RvX21pbnV0ZUIOCgxfcXVvdG'
    'FfY291bnRCFwoVX3F1b3RhX3dpbmRvd19taW51dGVz');

@$core.Deprecated('Use tokenValueDescriptor instead')
const TokenValue$json = {
  '1': 'TokenValue',
  '2': [
    {'1': 'color', '3': 1, '4': 1, '5': 9, '9': 0, '10': 'color'},
    {'1': 'number', '3': 2, '4': 1, '5': 1, '9': 0, '10': 'number'},
    {'1': 'choice', '3': 3, '4': 1, '5': 9, '9': 0, '10': 'choice'},
    {'1': 'flag', '3': 4, '4': 1, '5': 8, '9': 0, '10': 'flag'},
  ],
  '8': [
    {'1': 'value'},
  ],
};

/// Descriptor for `TokenValue`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tokenValueDescriptor = $convert.base64Decode(
    'CgpUb2tlblZhbHVlEhYKBWNvbG9yGAEgASgJSABSBWNvbG9yEhgKBm51bWJlchgCIAEoAUgAUg'
    'ZudW1iZXISGAoGY2hvaWNlGAMgASgJSABSBmNob2ljZRIUCgRmbGFnGAQgASgISABSBGZsYWdC'
    'BwoFdmFsdWU=');

@$core.Deprecated('Use resolvedThemeDescriptor instead')
const ResolvedTheme$json = {
  '1': 'ResolvedTheme',
  '2': [
    {'1': 'skin_id', '3': 1, '4': 1, '5': 9, '10': 'skinId'},
    {
      '1': 'tokens',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.ResolvedTheme.TokensEntry',
      '10': 'tokens'
    },
    {'1': 'fx', '3': 3, '4': 3, '5': 9, '10': 'fx'},
    {'1': 'active_event_id', '3': 4, '4': 1, '5': 9, '10': 'activeEventId'},
    {'1': 'room_tokens_json', '3': 5, '4': 1, '5': 9, '10': 'roomTokensJson'},
    {
      '1': 'library_limit',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.LibraryLimit',
      '10': 'libraryLimit'
    },
  ],
  '3': [ResolvedTheme_TokensEntry$json],
};

@$core.Deprecated('Use resolvedThemeDescriptor instead')
const ResolvedTheme_TokensEntry$json = {
  '1': 'TokensEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {
      '1': 'value',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TokenValue',
      '10': 'value'
    },
  ],
  '7': {'7': true},
};

/// Descriptor for `ResolvedTheme`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List resolvedThemeDescriptor = $convert.base64Decode(
    'Cg1SZXNvbHZlZFRoZW1lEhcKB3NraW5faWQYASABKAlSBnNraW5JZBI9CgZ0b2tlbnMYAiADKA'
    'syJS5rb29rYm94LnYxLlJlc29sdmVkVGhlbWUuVG9rZW5zRW50cnlSBnRva2VucxIOCgJmeBgD'
    'IAMoCVICZngSJgoPYWN0aXZlX2V2ZW50X2lkGAQgASgJUg1hY3RpdmVFdmVudElkEigKEHJvb2'
    '1fdG9rZW5zX2pzb24YBSABKAlSDnJvb21Ub2tlbnNKc29uEj0KDWxpYnJhcnlfbGltaXQYBiAB'
    'KAsyGC5rb29rYm94LnYxLkxpYnJhcnlMaW1pdFIMbGlicmFyeUxpbWl0GlEKC1Rva2Vuc0VudH'
    'J5EhAKA2tleRgBIAEoCVIDa2V5EiwKBXZhbHVlGAIgASgLMhYua29va2JveC52MS5Ub2tlblZh'
    'bHVlUgV2YWx1ZToCOAE=');

@$core.Deprecated('Use libraryLimitDescriptor instead')
const LibraryLimit$json = {
  '1': 'LibraryLimit',
  '2': [
    {'1': 'event_name', '3': 1, '4': 1, '5': 9, '10': 'eventName'},
    {'1': 'only_tags', '3': 2, '4': 3, '5': 9, '10': 'onlyTags'},
    {'1': 'never_tags', '3': 3, '4': 3, '5': 9, '10': 'neverTags'},
    {
      '1': 'library_search_only',
      '3': 4,
      '4': 1,
      '5': 8,
      '10': 'librarySearchOnly'
    },
  ],
};

/// Descriptor for `LibraryLimit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List libraryLimitDescriptor = $convert.base64Decode(
    'CgxMaWJyYXJ5TGltaXQSHQoKZXZlbnRfbmFtZRgBIAEoCVIJZXZlbnROYW1lEhsKCW9ubHlfdG'
    'FncxgCIAMoCVIIb25seVRhZ3MSHQoKbmV2ZXJfdGFncxgDIAMoCVIJbmV2ZXJUYWdzEi4KE2xp'
    'YnJhcnlfc2VhcmNoX29ubHkYBCABKAhSEWxpYnJhcnlTZWFyY2hPbmx5');

@$core.Deprecated('Use monthDayDescriptor instead')
const MonthDay$json = {
  '1': 'MonthDay',
  '2': [
    {'1': 'month', '3': 1, '4': 1, '5': 13, '10': 'month'},
    {'1': 'day', '3': 2, '4': 1, '5': 13, '10': 'day'},
  ],
};

/// Descriptor for `MonthDay`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List monthDayDescriptor = $convert.base64Decode(
    'CghNb250aERheRIUCgVtb250aBgBIAEoDVIFbW9udGgSEAoDZGF5GAIgASgNUgNkYXk=');

@$core.Deprecated('Use yearlyWindowDescriptor instead')
const YearlyWindow$json = {
  '1': 'YearlyWindow',
  '2': [
    {
      '1': 'start',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.MonthDay',
      '10': 'start'
    },
    {
      '1': 'end',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.MonthDay',
      '10': 'end'
    },
  ],
};

/// Descriptor for `YearlyWindow`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List yearlyWindowDescriptor = $convert.base64Decode(
    'CgxZZWFybHlXaW5kb3cSKgoFc3RhcnQYASABKAsyFC5rb29rYm94LnYxLk1vbnRoRGF5UgVzdG'
    'FydBImCgNlbmQYAiABKAsyFC5rb29rYm94LnYxLk1vbnRoRGF5UgNlbmQ=');

@$core.Deprecated('Use eventSpanDescriptor instead')
const EventSpan$json = {
  '1': 'EventSpan',
  '2': [
    {'1': 'starts_at_unix_ms', '3': 1, '4': 1, '5': 3, '10': 'startsAtUnixMs'},
    {'1': 'ends_at_unix_ms', '3': 2, '4': 1, '5': 3, '10': 'endsAtUnixMs'},
    {'1': 'starts_local', '3': 3, '4': 1, '5': 9, '10': 'startsLocal'},
    {'1': 'ends_local', '3': 4, '4': 1, '5': 9, '10': 'endsLocal'},
  ],
};

/// Descriptor for `EventSpan`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List eventSpanDescriptor = $convert.base64Decode(
    'CglFdmVudFNwYW4SKQoRc3RhcnRzX2F0X3VuaXhfbXMYASABKANSDnN0YXJ0c0F0VW5peE1zEi'
    'UKD2VuZHNfYXRfdW5peF9tcxgCIAEoA1IMZW5kc0F0VW5peE1zEiEKDHN0YXJ0c19sb2NhbBgD'
    'IAEoCVILc3RhcnRzTG9jYWwSHQoKZW5kc19sb2NhbBgEIAEoCVIJZW5kc0xvY2Fs');

@$core.Deprecated('Use roomEventDescriptor instead')
const RoomEvent$json = {
  '1': 'RoomEvent',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'priority', '3': 3, '4': 1, '5': 5, '10': 'priority'},
    {'1': 'enabled', '3': 4, '4': 1, '5': 8, '10': 'enabled'},
    {'1': 'patch_json', '3': 5, '4': 1, '5': 9, '10': 'patchJson'},
    {'1': 'fx', '3': 6, '4': 3, '5': 9, '10': 'fx'},
    {'1': 'season_tags', '3': 7, '4': 3, '5': 9, '10': 'seasonTags'},
    {'1': 'season_share', '3': 8, '4': 1, '5': 13, '10': 'seasonShare'},
    {
      '1': 'once',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.EventSpan',
      '9': 0,
      '10': 'once'
    },
    {
      '1': 'yearly',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.YearlyWindow',
      '9': 0,
      '10': 'yearly'
    },
    {'1': 'only_tags', '3': 11, '4': 3, '5': 9, '10': 'onlyTags'},
    {'1': 'never_tags', '3': 12, '4': 3, '5': 9, '10': 'neverTags'},
    {'1': 'limit_library', '3': 13, '4': 1, '5': 8, '10': 'limitLibrary'},
    {
      '1': 'library_search_only',
      '3': 14,
      '4': 1,
      '5': 8,
      '10': 'librarySearchOnly'
    },
  ],
  '8': [
    {'1': 'schedule'},
  ],
};

/// Descriptor for `RoomEvent`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List roomEventDescriptor = $convert.base64Decode(
    'CglSb29tRXZlbnQSDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSGgoIcHJpb3'
    'JpdHkYAyABKAVSCHByaW9yaXR5EhgKB2VuYWJsZWQYBCABKAhSB2VuYWJsZWQSHQoKcGF0Y2hf'
    'anNvbhgFIAEoCVIJcGF0Y2hKc29uEg4KAmZ4GAYgAygJUgJmeBIfCgtzZWFzb25fdGFncxgHIA'
    'MoCVIKc2Vhc29uVGFncxIhCgxzZWFzb25fc2hhcmUYCCABKA1SC3NlYXNvblNoYXJlEisKBG9u'
    'Y2UYCSABKAsyFS5rb29rYm94LnYxLkV2ZW50U3BhbkgAUgRvbmNlEjIKBnllYXJseRgKIAEoCz'
    'IYLmtvb2tib3gudjEuWWVhcmx5V2luZG93SABSBnllYXJseRIbCglvbmx5X3RhZ3MYCyADKAlS'
    'CG9ubHlUYWdzEh0KCm5ldmVyX3RhZ3MYDCADKAlSCW5ldmVyVGFncxIjCg1saW1pdF9saWJyYX'
    'J5GA0gASgIUgxsaW1pdExpYnJhcnkSLgoTbGlicmFyeV9zZWFyY2hfb25seRgOIAEoCFIRbGli'
    'cmFyeVNlYXJjaE9ubHlCCgoIc2NoZWR1bGU=');

@$core.Deprecated('Use trackSeasonDescriptor instead')
const TrackSeason$json = {
  '1': 'TrackSeason',
  '2': [
    {'1': 'tag', '3': 1, '4': 1, '5': 9, '10': 'tag'},
    {
      '1': 'window',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.YearlyWindow',
      '10': 'window'
    },
  ],
};

/// Descriptor for `TrackSeason`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List trackSeasonDescriptor = $convert.base64Decode(
    'CgtUcmFja1NlYXNvbhIQCgN0YWcYASABKAlSA3RhZxIwCgZ3aW5kb3cYAiABKAsyGC5rb29rYm'
    '94LnYxLlllYXJseVdpbmRvd1IGd2luZG93');
