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
  ],
};

/// Descriptor for `Track`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List trackDescriptor = $convert.base64Decode(
    'CgVUcmFjaxImCgNyZWYYASABKAsyFC5rb29rYm94LnYxLlRyYWNrUmVmUgNyZWYSFAoFdGl0bG'
    'UYAiABKAlSBXRpdGxlEhYKBmFydGlzdBgDIAEoCVIGYXJ0aXN0EhQKBWFsYnVtGAQgASgJUgVh'
    'bGJ1bRIfCgtkdXJhdGlvbl9tcxgFIAEoDVIKZHVyYXRpb25NcxIXCgdhcnRfdXJsGAYgASgJUg'
    'ZhcnRVcmw=');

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
  ],
  '8': [
    {'1': '_requested_by_name'},
  ],
};

/// Descriptor for `QueueEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List queueEntryDescriptor = $convert.base64Decode(
    'CgpRdWV1ZUVudHJ5Eg4KAmlkGAEgASgJUgJpZBInCgV0cmFjaxgCIAEoCzIRLmtvb2tib3gudj'
    'EuVHJhY2tSBXRyYWNrEi8KFHJlcXVlc3RlZF9ieV91c2VyX2lkGAMgASgJUhFyZXF1ZXN0ZWRC'
    'eVVzZXJJZBIeCgpkZWRpY2F0aW9uGAQgASgJUgpkZWRpY2F0aW9uEhYKBmxvY2tlZBgFIAEoCF'
    'IGbG9ja2VkEiEKDG5vbl9hdXRvcGxheRgGIAEoCFILbm9uQXV0b3BsYXkSJAoEcG9sbBgHIAEo'
    'CzIQLmtvb2tib3gudjEuUG9sbFIEcG9sbBIvChFyZXF1ZXN0ZWRfYnlfbmFtZRgIIAEoCUgAUg'
    '9yZXF1ZXN0ZWRCeU5hbWWIAQFCFAoSX3JlcXVlc3RlZF9ieV9uYW1l');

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
  ],
};

/// Descriptor for `Poll`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pollDescriptor = $convert.base64Decode(
    'CgRQb2xsEisKEnN0YXJ0ZWRfYnlfdXNlcl9pZBgBIAEoCVIPc3RhcnRlZEJ5VXNlcklkEiUKD2'
    'VuZHNfYXRfdW5peF9tcxgCIAEoA1IMZW5kc0F0VW5peE1zEh8KC2R1cmF0aW9uX21zGAMgASgN'
    'UgpkdXJhdGlvbk1zEiIKDWtlZXBfdXNlcl9pZHMYBCADKAlSC2tlZXBVc2VySWRzEiIKDXNraX'
    'BfdXNlcl9pZHMYBSADKAlSC3NraXBVc2VySWRzEjEKB291dGNvbWUYBiABKA4yFy5rb29rYm94'
    'LnYxLlBvbGxPdXRjb21lUgdvdXRjb21l');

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
  ],
  '8': [
    {'1': '_until_unix_ms'},
  ],
};

/// Descriptor for `BanInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List banInfoDescriptor = $convert.base64Decode(
    'CgdCYW5JbmZvEi0KBnRhcmdldBgBIAEoCzIVLmtvb2tib3gudjEuQmFuVGFyZ2V0UgZ0YXJnZX'
    'QSJwoNdW50aWxfdW5peF9tcxgCIAEoA0gAUgt1bnRpbFVuaXhNc4gBARIcCgpieV91c2VyX2lk'
    'GAMgASgJUghieVVzZXJJZEIQCg5fdW50aWxfdW5peF9tcw==');
