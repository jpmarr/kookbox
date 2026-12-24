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
    {'1': 'QUEUE_CHANGE_REASON_TRACK_BANNED', '2': 10},
    {'1': 'QUEUE_CHANGE_REASON_DEDICATION_CLEARED', '2': 11},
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
    'JRVUVVRV9DSEFOR0VfUkVBU09OX1VQQ09NSU5HX1JFUExBQ0VEX1dJVEhfUkVRVUVTVBAJEiQK'
    'IFFVRVVFX0NIQU5HRV9SRUFTT05fVFJBQ0tfQkFOTkVEEAoSKgomUVVFVUVfQ0hBTkdFX1JFQV'
    'NPTl9ERURJQ0FUSU9OX0NMRUFSRUQQCw==');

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
    {
      '1': 'poll_started',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PollStarted',
      '9': 0,
      '10': 'pollStarted'
    },
    {
      '1': 'poll_vote',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PollVote',
      '9': 0,
      '10': 'pollVote'
    },
    {
      '1': 'poll_ended',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PollEnded',
      '9': 0,
      '10': 'pollEnded'
    },
    {
      '1': 'poll_cancelled',
      '3': 17,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PollCancelled',
      '9': 0,
      '10': 'pollCancelled'
    },
    {
      '1': 'transport_changed',
      '3': 18,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TransportChanged',
      '9': 0,
      '10': 'transportChanged'
    },
    {
      '1': 'volume_changed',
      '3': 19,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.VolumeChanged',
      '9': 0,
      '10': 'volumeChanged'
    },
    {
      '1': 'stall_changed',
      '3': 20,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.StallChanged',
      '9': 0,
      '10': 'stallChanged'
    },
    {
      '1': 'banned',
      '3': 21,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Banned',
      '9': 0,
      '10': 'banned'
    },
    {
      '1': 'unbanned',
      '3': 22,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Unbanned',
      '9': 0,
      '10': 'unbanned'
    },
    {
      '1': 'policy_window',
      '3': 23,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PolicyWindow',
      '9': 0,
      '10': 'policyWindow'
    },
    {
      '1': 'progress_changed',
      '3': 24,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ProgressChanged',
      '9': 0,
      '10': 'progressChanged'
    },
    {
      '1': 'theme_changed',
      '3': 25,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ThemeChanged',
      '9': 0,
      '10': 'themeChanged'
    },
    {
      '1': 'presence_changed',
      '3': 26,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PresenceChanged',
      '9': 0,
      '10': 'presenceChanged'
    },
    {
      '1': 'member_changed',
      '3': 27,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.MemberChanged',
      '9': 0,
      '10': 'memberChanged'
    },
    {
      '1': 'room_events_changed',
      '3': 28,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.RoomEventsChanged',
      '9': 0,
      '10': 'roomEventsChanged'
    },
    {
      '1': 'my_rating',
      '3': 29,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.MyRating',
      '9': 0,
      '10': 'myRating'
    },
    {
      '1': 'music_added',
      '3': 30,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.MusicAdded',
      '9': 0,
      '10': 'musicAdded'
    },
    {
      '1': 'tags_changed',
      '3': 31,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TagsChanged',
      '9': 0,
      '10': 'tagsChanged'
    },
    {
      '1': 'held_changed',
      '3': 32,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.HeldChanged',
      '9': 0,
      '10': 'heldChanged'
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
    'syEi5rb29rYm94LnYxLlJlbG9hZEgAUgZyZWxvYWQSPAoMcG9sbF9zdGFydGVkGA4gASgLMhcu'
    'a29va2JveC52MS5Qb2xsU3RhcnRlZEgAUgtwb2xsU3RhcnRlZBIzCglwb2xsX3ZvdGUYDyABKA'
    'syFC5rb29rYm94LnYxLlBvbGxWb3RlSABSCHBvbGxWb3RlEjYKCnBvbGxfZW5kZWQYECABKAsy'
    'FS5rb29rYm94LnYxLlBvbGxFbmRlZEgAUglwb2xsRW5kZWQSQgoOcG9sbF9jYW5jZWxsZWQYES'
    'ABKAsyGS5rb29rYm94LnYxLlBvbGxDYW5jZWxsZWRIAFINcG9sbENhbmNlbGxlZBJLChF0cmFu'
    'c3BvcnRfY2hhbmdlZBgSIAEoCzIcLmtvb2tib3gudjEuVHJhbnNwb3J0Q2hhbmdlZEgAUhB0cm'
    'Fuc3BvcnRDaGFuZ2VkEkIKDnZvbHVtZV9jaGFuZ2VkGBMgASgLMhkua29va2JveC52MS5Wb2x1'
    'bWVDaGFuZ2VkSABSDXZvbHVtZUNoYW5nZWQSPwoNc3RhbGxfY2hhbmdlZBgUIAEoCzIYLmtvb2'
    'tib3gudjEuU3RhbGxDaGFuZ2VkSABSDHN0YWxsQ2hhbmdlZBIsCgZiYW5uZWQYFSABKAsyEi5r'
    'b29rYm94LnYxLkJhbm5lZEgAUgZiYW5uZWQSMgoIdW5iYW5uZWQYFiABKAsyFC5rb29rYm94Ln'
    'YxLlVuYmFubmVkSABSCHVuYmFubmVkEj8KDXBvbGljeV93aW5kb3cYFyABKAsyGC5rb29rYm94'
    'LnYxLlBvbGljeVdpbmRvd0gAUgxwb2xpY3lXaW5kb3cSSAoQcHJvZ3Jlc3NfY2hhbmdlZBgYIA'
    'EoCzIbLmtvb2tib3gudjEuUHJvZ3Jlc3NDaGFuZ2VkSABSD3Byb2dyZXNzQ2hhbmdlZBI/Cg10'
    'aGVtZV9jaGFuZ2VkGBkgASgLMhgua29va2JveC52MS5UaGVtZUNoYW5nZWRIAFIMdGhlbWVDaG'
    'FuZ2VkEkgKEHByZXNlbmNlX2NoYW5nZWQYGiABKAsyGy5rb29rYm94LnYxLlByZXNlbmNlQ2hh'
    'bmdlZEgAUg9wcmVzZW5jZUNoYW5nZWQSQgoObWVtYmVyX2NoYW5nZWQYGyABKAsyGS5rb29rYm'
    '94LnYxLk1lbWJlckNoYW5nZWRIAFINbWVtYmVyQ2hhbmdlZBJPChNyb29tX2V2ZW50c19jaGFu'
    'Z2VkGBwgASgLMh0ua29va2JveC52MS5Sb29tRXZlbnRzQ2hhbmdlZEgAUhFyb29tRXZlbnRzQ2'
    'hhbmdlZBIzCglteV9yYXRpbmcYHSABKAsyFC5rb29rYm94LnYxLk15UmF0aW5nSABSCG15UmF0'
    'aW5nEjkKC211c2ljX2FkZGVkGB4gASgLMhYua29va2JveC52MS5NdXNpY0FkZGVkSABSCm11c2'
    'ljQWRkZWQSPAoMdGFnc19jaGFuZ2VkGB8gASgLMhcua29va2JveC52MS5UYWdzQ2hhbmdlZEgA'
    'Ugt0YWdzQ2hhbmdlZBI8CgxoZWxkX2NoYW5nZWQYICABKAsyFy5rb29rYm94LnYxLkhlbGRDaG'
    'FuZ2VkSABSC2hlbGRDaGFuZ2VkQgYKBGJvZHk=');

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
    {'1': 'paused', '3': 6, '4': 1, '5': 8, '10': 'paused'},
    {
      '1': 'volume',
      '3': 7,
      '4': 1,
      '5': 13,
      '9': 2,
      '10': 'volume',
      '17': true
    },
    {'1': 'stalled', '3': 8, '4': 1, '5': 8, '10': 'stalled'},
    {
      '1': 'bans',
      '3': 9,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.BanInfo',
      '10': 'bans'
    },
    {
      '1': 'now_playing_progress',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Progress',
      '9': 3,
      '10': 'nowPlayingProgress',
      '17': true
    },
    {
      '1': 'theme',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ResolvedTheme',
      '10': 'theme'
    },
    {
      '1': 'present',
      '3': 12,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.PresentUser',
      '10': 'present'
    },
    {
      '1': 'idle',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.IdleBoundary',
      '10': 'idle'
    },
    {'1': 'held', '3': 14, '4': 1, '5': 9, '10': 'held'},
    {'1': 'no_audio_stream', '3': 15, '4': 1, '5': 8, '10': 'noAudioStream'},
    {
      '1': 'output_latency_ms',
      '3': 16,
      '4': 1,
      '5': 13,
      '10': 'outputLatencyMs'
    },
  ],
  '8': [
    {'1': '_now_playing_starts_at_stream_pos_ms'},
    {'1': '_now_playing_my_rating'},
    {'1': '_volume'},
    {'1': '_now_playing_progress'},
  ],
};

/// Descriptor for `Snapshot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List snapshotDescriptor = $convert.base64Decode(
    'CghTbmFwc2hvdBIUCgVlcG9jaBgBIAEoCVIFZXBvY2gSNwoLbm93X3BsYXlpbmcYAiABKAsyFi'
    '5rb29rYm94LnYxLlF1ZXVlRW50cnlSCm5vd1BsYXlpbmcSTwojbm93X3BsYXlpbmdfc3RhcnRz'
    'X2F0X3N0cmVhbV9wb3NfbXMYAyABKARIAFIdbm93UGxheWluZ1N0YXJ0c0F0U3RyZWFtUG9zTX'
    'OIAQESNgoVbm93X3BsYXlpbmdfbXlfcmF0aW5nGAQgASgNSAFSEm5vd1BsYXlpbmdNeVJhdGlu'
    'Z4gBARIsCgVxdWV1ZRgFIAMoCzIWLmtvb2tib3gudjEuUXVldWVFbnRyeVIFcXVldWUSFgoGcG'
    'F1c2VkGAYgASgIUgZwYXVzZWQSGwoGdm9sdW1lGAcgASgNSAJSBnZvbHVtZYgBARIYCgdzdGFs'
    'bGVkGAggASgIUgdzdGFsbGVkEicKBGJhbnMYCSADKAsyEy5rb29rYm94LnYxLkJhbkluZm9SBG'
    'JhbnMSSwoUbm93X3BsYXlpbmdfcHJvZ3Jlc3MYCiABKAsyFC5rb29rYm94LnYxLlByb2dyZXNz'
    'SANSEm5vd1BsYXlpbmdQcm9ncmVzc4gBARIvCgV0aGVtZRgLIAEoCzIZLmtvb2tib3gudjEuUm'
    'Vzb2x2ZWRUaGVtZVIFdGhlbWUSMQoHcHJlc2VudBgMIAMoCzIXLmtvb2tib3gudjEuUHJlc2Vu'
    'dFVzZXJSB3ByZXNlbnQSLAoEaWRsZRgNIAEoCzIYLmtvb2tib3gudjEuSWRsZUJvdW5kYXJ5Ug'
    'RpZGxlEhIKBGhlbGQYDiABKAlSBGhlbGQSJgoPbm9fYXVkaW9fc3RyZWFtGA8gASgIUg1ub0F1'
    'ZGlvU3RyZWFtEioKEW91dHB1dF9sYXRlbmN5X21zGBAgASgNUg9vdXRwdXRMYXRlbmN5TXNCJg'
    'okX25vd19wbGF5aW5nX3N0YXJ0c19hdF9zdHJlYW1fcG9zX21zQhgKFl9ub3dfcGxheWluZ19t'
    'eV9yYXRpbmdCCQoHX3ZvbHVtZUIXChVfbm93X3BsYXlpbmdfcHJvZ3Jlc3M=');

@$core.Deprecated('Use idleBoundaryDescriptor instead')
const IdleBoundary$json = {
  '1': 'IdleBoundary',
  '2': [
    {'1': 'at_stream_pos_ms', '3': 1, '4': 1, '5': 4, '10': 'atStreamPosMs'},
    {
      '1': 'ending',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackEnding',
      '10': 'ending'
    },
    {
      '1': 'entry',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.QueueEntry',
      '10': 'entry'
    },
    {
      '1': 'progress',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Progress',
      '10': 'progress'
    },
  ],
};

/// Descriptor for `IdleBoundary`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List idleBoundaryDescriptor = $convert.base64Decode(
    'CgxJZGxlQm91bmRhcnkSJwoQYXRfc3RyZWFtX3Bvc19tcxgBIAEoBFINYXRTdHJlYW1Qb3NNcx'
    'IvCgZlbmRpbmcYAiABKAsyFy5rb29rYm94LnYxLlRyYWNrRW5kaW5nUgZlbmRpbmcSLAoFZW50'
    'cnkYAyABKAsyFi5rb29rYm94LnYxLlF1ZXVlRW50cnlSBWVudHJ5EjAKCHByb2dyZXNzGAQgAS'
    'gLMhQua29va2JveC52MS5Qcm9ncmVzc1IIcHJvZ3Jlc3M=');

@$core.Deprecated('Use presentUserDescriptor instead')
const PresentUser$json = {
  '1': 'PresentUser',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '10': 'userId'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'avatar', '3': 3, '4': 1, '5': 9, '10': 'avatar'},
  ],
};

/// Descriptor for `PresentUser`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presentUserDescriptor = $convert.base64Decode(
    'CgtQcmVzZW50VXNlchIXCgd1c2VyX2lkGAEgASgJUgZ1c2VySWQSEgoEbmFtZRgCIAEoCVIEbm'
    'FtZRIWCgZhdmF0YXIYAyABKAlSBmF2YXRhcg==');

@$core.Deprecated('Use presenceChangedDescriptor instead')
const PresenceChanged$json = {
  '1': 'PresenceChanged',
  '2': [
    {
      '1': 'user',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.PresentUser',
      '10': 'user'
    },
    {'1': 'online', '3': 2, '4': 1, '5': 8, '10': 'online'},
  ],
};

/// Descriptor for `PresenceChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presenceChangedDescriptor = $convert.base64Decode(
    'Cg9QcmVzZW5jZUNoYW5nZWQSKwoEdXNlchgBIAEoCzIXLmtvb2tib3gudjEuUHJlc2VudFVzZX'
    'JSBHVzZXISFgoGb25saW5lGAIgASgIUgZvbmxpbmU=');

@$core.Deprecated('Use memberChangedDescriptor instead')
const MemberChanged$json = {
  '1': 'MemberChanged',
  '2': [
    {'1': 'user_id', '3': 1, '4': 1, '5': 9, '10': 'userId'},
  ],
};

/// Descriptor for `MemberChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List memberChangedDescriptor = $convert
    .base64Decode('Cg1NZW1iZXJDaGFuZ2VkEhcKB3VzZXJfaWQYASABKAlSBnVzZXJJZA==');

@$core.Deprecated('Use roomEventsChangedDescriptor instead')
const RoomEventsChanged$json = {
  '1': 'RoomEventsChanged',
};

/// Descriptor for `RoomEventsChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List roomEventsChangedDescriptor =
    $convert.base64Decode('ChFSb29tRXZlbnRzQ2hhbmdlZA==');

@$core.Deprecated('Use tagsChangedDescriptor instead')
const TagsChanged$json = {
  '1': 'TagsChanged',
};

/// Descriptor for `TagsChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tagsChangedDescriptor =
    $convert.base64Decode('CgtUYWdzQ2hhbmdlZA==');

@$core.Deprecated('Use musicAddedDescriptor instead')
const MusicAdded$json = {
  '1': 'MusicAdded',
  '2': [
    {'1': 'tracks', '3': 1, '4': 1, '5': 13, '10': 'tracks'},
    {'1': 'album', '3': 2, '4': 1, '5': 9, '10': 'album'},
    {'1': 'artist', '3': 3, '4': 1, '5': 9, '10': 'artist'},
  ],
};

/// Descriptor for `MusicAdded`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List musicAddedDescriptor = $convert.base64Decode(
    'CgpNdXNpY0FkZGVkEhYKBnRyYWNrcxgBIAEoDVIGdHJhY2tzEhQKBWFsYnVtGAIgASgJUgVhbG'
    'J1bRIWCgZhcnRpc3QYAyABKAlSBmFydGlzdA==');

@$core.Deprecated('Use themeChangedDescriptor instead')
const ThemeChanged$json = {
  '1': 'ThemeChanged',
  '2': [
    {
      '1': 'theme',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.ResolvedTheme',
      '10': 'theme'
    },
  ],
};

/// Descriptor for `ThemeChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List themeChangedDescriptor = $convert.base64Decode(
    'CgxUaGVtZUNoYW5nZWQSLwoFdGhlbWUYASABKAsyGS5rb29rYm94LnYxLlJlc29sdmVkVGhlbW'
    'VSBXRoZW1l');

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
    {
      '1': 'previous',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackEnding',
      '10': 'previous'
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
    'UG9zTXOIAQESIAoJbXlfcmF0aW5nGAMgASgNSAFSCG15UmF0aW5niAEBEjMKCHByZXZpb3VzGA'
    'QgASgLMhcua29va2JveC52MS5UcmFja0VuZGluZ1IIcHJldmlvdXNCGgoYX3N0YXJ0c19hdF9z'
    'dHJlYW1fcG9zX21zQgwKCl9teV9yYXRpbmc=');

@$core.Deprecated('Use trackEndingDescriptor instead')
const TrackEnding$json = {
  '1': 'TrackEnding',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
    {
      '1': 'reason',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.kookbox.v1.QueueChangeReason',
      '10': 'reason'
    },
    {'1': 'by_user_id', '3': 3, '4': 1, '5': 9, '10': 'byUserId'},
    {'1': 'by_name', '3': 4, '4': 1, '5': 9, '10': 'byName'},
    {
      '1': 'elapsed_ms',
      '3': 5,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'elapsedMs',
      '17': true
    },
  ],
  '8': [
    {'1': '_elapsed_ms'},
  ],
};

/// Descriptor for `TrackEnding`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List trackEndingDescriptor = $convert.base64Decode(
    'CgtUcmFja0VuZGluZxIZCghlbnRyeV9pZBgBIAEoCVIHZW50cnlJZBI1CgZyZWFzb24YAiABKA'
    '4yHS5rb29rYm94LnYxLlF1ZXVlQ2hhbmdlUmVhc29uUgZyZWFzb24SHAoKYnlfdXNlcl9pZBgD'
    'IAEoCVIIYnlVc2VySWQSFwoHYnlfbmFtZRgEIAEoCVIGYnlOYW1lEiIKCmVsYXBzZWRfbXMYBS'
    'ABKA1IAFIJZWxhcHNlZE1ziAEBQg0KC19lbGFwc2VkX21z');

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
    {'1': 'by_name', '3': 4, '4': 1, '5': 9, '10': 'byName'},
  ],
};

/// Descriptor for `QueueChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List queueChangedDescriptor = $convert.base64Decode(
    'CgxRdWV1ZUNoYW5nZWQSNQoGcmVhc29uGAEgASgOMh0ua29va2JveC52MS5RdWV1ZUNoYW5nZV'
    'JlYXNvblIGcmVhc29uEhwKCmJ5X3VzZXJfaWQYAiABKAlSCGJ5VXNlcklkEiUKA29wcxgDIAMo'
    'CzITLmtvb2tib3gudjEuUXVldWVPcFIDb3BzEhcKB2J5X25hbWUYBCABKAlSBmJ5TmFtZQ==');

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

@$core.Deprecated('Use pollStartedDescriptor instead')
const PollStarted$json = {
  '1': 'PollStarted',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
    {
      '1': 'poll',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Poll',
      '10': 'poll'
    },
  ],
};

/// Descriptor for `PollStarted`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pollStartedDescriptor = $convert.base64Decode(
    'CgtQb2xsU3RhcnRlZBIZCghlbnRyeV9pZBgBIAEoCVIHZW50cnlJZBIkCgRwb2xsGAIgASgLMh'
    'Aua29va2JveC52MS5Qb2xsUgRwb2xs');

@$core.Deprecated('Use pollVoteDescriptor instead')
const PollVote$json = {
  '1': 'PollVote',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
    {'1': 'user_id', '3': 2, '4': 1, '5': 9, '10': 'userId'},
    {
      '1': 'choice',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.kookbox.v1.VoteChoice',
      '10': 'choice'
    },
  ],
};

/// Descriptor for `PollVote`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pollVoteDescriptor = $convert.base64Decode(
    'CghQb2xsVm90ZRIZCghlbnRyeV9pZBgBIAEoCVIHZW50cnlJZBIXCgd1c2VyX2lkGAIgASgJUg'
    'Z1c2VySWQSLgoGY2hvaWNlGAMgASgOMhYua29va2JveC52MS5Wb3RlQ2hvaWNlUgZjaG9pY2U=');

@$core.Deprecated('Use pollEndedDescriptor instead')
const PollEnded$json = {
  '1': 'PollEnded',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
    {
      '1': 'poll',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Poll',
      '10': 'poll'
    },
  ],
};

/// Descriptor for `PollEnded`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pollEndedDescriptor = $convert.base64Decode(
    'CglQb2xsRW5kZWQSGQoIZW50cnlfaWQYASABKAlSB2VudHJ5SWQSJAoEcG9sbBgCIAEoCzIQLm'
    'tvb2tib3gudjEuUG9sbFIEcG9sbA==');

@$core.Deprecated('Use pollCancelledDescriptor instead')
const PollCancelled$json = {
  '1': 'PollCancelled',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
  ],
};

/// Descriptor for `PollCancelled`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pollCancelledDescriptor = $convert
    .base64Decode('Cg1Qb2xsQ2FuY2VsbGVkEhkKCGVudHJ5X2lkGAEgASgJUgdlbnRyeUlk');

@$core.Deprecated('Use transportChangedDescriptor instead')
const TransportChanged$json = {
  '1': 'TransportChanged',
  '2': [
    {'1': 'paused', '3': 1, '4': 1, '5': 8, '10': 'paused'},
    {'1': 'by_user_id', '3': 2, '4': 1, '5': 9, '10': 'byUserId'},
    {'1': 'via', '3': 3, '4': 1, '5': 9, '10': 'via'},
    {'1': 'by_name', '3': 4, '4': 1, '5': 9, '10': 'byName'},
  ],
};

/// Descriptor for `TransportChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List transportChangedDescriptor = $convert.base64Decode(
    'ChBUcmFuc3BvcnRDaGFuZ2VkEhYKBnBhdXNlZBgBIAEoCFIGcGF1c2VkEhwKCmJ5X3VzZXJfaW'
    'QYAiABKAlSCGJ5VXNlcklkEhAKA3ZpYRgDIAEoCVIDdmlhEhcKB2J5X25hbWUYBCABKAlSBmJ5'
    'TmFtZQ==');

@$core.Deprecated('Use volumeChangedDescriptor instead')
const VolumeChanged$json = {
  '1': 'VolumeChanged',
  '2': [
    {'1': 'volume', '3': 1, '4': 1, '5': 13, '10': 'volume'},
    {'1': 'by_user_id', '3': 2, '4': 1, '5': 9, '10': 'byUserId'},
    {'1': 'via', '3': 3, '4': 1, '5': 9, '10': 'via'},
    {'1': 'by_name', '3': 4, '4': 1, '5': 9, '10': 'byName'},
  ],
};

/// Descriptor for `VolumeChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List volumeChangedDescriptor = $convert.base64Decode(
    'Cg1Wb2x1bWVDaGFuZ2VkEhYKBnZvbHVtZRgBIAEoDVIGdm9sdW1lEhwKCmJ5X3VzZXJfaWQYAi'
    'ABKAlSCGJ5VXNlcklkEhAKA3ZpYRgDIAEoCVIDdmlhEhcKB2J5X25hbWUYBCABKAlSBmJ5TmFt'
    'ZQ==');

@$core.Deprecated('Use stallChangedDescriptor instead')
const StallChanged$json = {
  '1': 'StallChanged',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
    {'1': 'stalled', '3': 2, '4': 1, '5': 8, '10': 'stalled'},
    {
      '1': 'at_stream_pos_ms',
      '3': 3,
      '4': 1,
      '5': 4,
      '9': 0,
      '10': 'atStreamPosMs',
      '17': true
    },
  ],
  '8': [
    {'1': '_at_stream_pos_ms'},
  ],
};

/// Descriptor for `StallChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stallChangedDescriptor = $convert.base64Decode(
    'CgxTdGFsbENoYW5nZWQSGQoIZW50cnlfaWQYASABKAlSB2VudHJ5SWQSGAoHc3RhbGxlZBgCIA'
    'EoCFIHc3RhbGxlZBIsChBhdF9zdHJlYW1fcG9zX21zGAMgASgESABSDWF0U3RyZWFtUG9zTXOI'
    'AQFCEwoRX2F0X3N0cmVhbV9wb3NfbXM=');

@$core.Deprecated('Use heldChangedDescriptor instead')
const HeldChanged$json = {
  '1': 'HeldChanged',
  '2': [
    {'1': 'reason', '3': 1, '4': 1, '5': 9, '10': 'reason'},
  ],
};

/// Descriptor for `HeldChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List heldChangedDescriptor = $convert
    .base64Decode('CgtIZWxkQ2hhbmdlZBIWCgZyZWFzb24YASABKAlSBnJlYXNvbg==');

@$core.Deprecated('Use progressDescriptor instead')
const Progress$json = {
  '1': 'Progress',
  '2': [
    {'1': 'at_stream_pos_ms', '3': 1, '4': 1, '5': 4, '10': 'atStreamPosMs'},
    {'1': 'elapsed_ms', '3': 2, '4': 1, '5': 13, '10': 'elapsedMs'},
    {'1': 'running', '3': 3, '4': 1, '5': 8, '10': 'running'},
    {'1': 'at_unix_ms', '3': 4, '4': 1, '5': 3, '10': 'atUnixMs'},
  ],
};

/// Descriptor for `Progress`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List progressDescriptor = $convert.base64Decode(
    'CghQcm9ncmVzcxInChBhdF9zdHJlYW1fcG9zX21zGAEgASgEUg1hdFN0cmVhbVBvc01zEh0KCm'
    'VsYXBzZWRfbXMYAiABKA1SCWVsYXBzZWRNcxIYCgdydW5uaW5nGAMgASgIUgdydW5uaW5nEhwK'
    'CmF0X3VuaXhfbXMYBCABKANSCGF0VW5peE1z');

@$core.Deprecated('Use progressChangedDescriptor instead')
const ProgressChanged$json = {
  '1': 'ProgressChanged',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
    {
      '1': 'progress',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Progress',
      '10': 'progress'
    },
  ],
};

/// Descriptor for `ProgressChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List progressChangedDescriptor = $convert.base64Decode(
    'Cg9Qcm9ncmVzc0NoYW5nZWQSGQoIZW50cnlfaWQYASABKAlSB2VudHJ5SWQSMAoIcHJvZ3Jlc3'
    'MYAiABKAsyFC5rb29rYm94LnYxLlByb2dyZXNzUghwcm9ncmVzcw==');

@$core.Deprecated('Use myRatingDescriptor instead')
const MyRating$json = {
  '1': 'MyRating',
  '2': [
    {'1': 'entry_id', '3': 1, '4': 1, '5': 9, '10': 'entryId'},
    {
      '1': 'track',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.TrackRef',
      '10': 'track'
    },
    {'1': 'stars', '3': 3, '4': 1, '5': 13, '9': 0, '10': 'stars', '17': true},
  ],
  '8': [
    {'1': '_stars'},
  ],
};

/// Descriptor for `MyRating`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List myRatingDescriptor = $convert.base64Decode(
    'CghNeVJhdGluZxIZCghlbnRyeV9pZBgBIAEoCVIHZW50cnlJZBIqCgV0cmFjaxgCIAEoCzIULm'
    'tvb2tib3gudjEuVHJhY2tSZWZSBXRyYWNrEhkKBXN0YXJzGAMgASgNSABSBXN0YXJziAEBQggK'
    'Bl9zdGFycw==');

@$core.Deprecated('Use bannedDescriptor instead')
const Banned$json = {
  '1': 'Banned',
  '2': [
    {
      '1': 'ban',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.BanInfo',
      '10': 'ban'
    },
  ],
};

/// Descriptor for `Banned`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List bannedDescriptor = $convert.base64Decode(
    'CgZCYW5uZWQSJQoDYmFuGAEgASgLMhMua29va2JveC52MS5CYW5JbmZvUgNiYW4=');

@$core.Deprecated('Use unbannedDescriptor instead')
const Unbanned$json = {
  '1': 'Unbanned',
  '2': [
    {
      '1': 'target',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.BanTarget',
      '10': 'target'
    },
    {'1': 'by_user_id', '3': 2, '4': 1, '5': 9, '10': 'byUserId'},
    {'1': 'by_name', '3': 3, '4': 1, '5': 9, '10': 'byName'},
    {'1': 'target_name', '3': 4, '4': 1, '5': 9, '10': 'targetName'},
  ],
};

/// Descriptor for `Unbanned`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List unbannedDescriptor = $convert.base64Decode(
    'CghVbmJhbm5lZBItCgZ0YXJnZXQYASABKAsyFS5rb29rYm94LnYxLkJhblRhcmdldFIGdGFyZ2'
    'V0EhwKCmJ5X3VzZXJfaWQYAiABKAlSCGJ5VXNlcklkEhcKB2J5X25hbWUYAyABKAlSBmJ5TmFt'
    'ZRIfCgt0YXJnZXRfbmFtZRgEIAEoCVIKdGFyZ2V0TmFtZQ==');

@$core.Deprecated('Use policyWindowDescriptor instead')
const PolicyWindow$json = {
  '1': 'PolicyWindow',
  '2': [
    {
      '1': 'windows',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.kookbox.v1.PermissionWindow',
      '10': 'windows'
    },
  ],
};

/// Descriptor for `PolicyWindow`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List policyWindowDescriptor = $convert.base64Decode(
    'CgxQb2xpY3lXaW5kb3cSNgoHd2luZG93cxgBIAMoCzIcLmtvb2tib3gudjEuUGVybWlzc2lvbl'
    'dpbmRvd1IHd2luZG93cw==');

@$core.Deprecated('Use permissionWindowDescriptor instead')
const PermissionWindow$json = {
  '1': 'PermissionWindow',
  '2': [
    {'1': 'permission', '3': 1, '4': 1, '5': 9, '10': 'permission'},
    {'1': 'allowed', '3': 2, '4': 1, '5': 8, '10': 'allowed'},
    {'1': 'limited', '3': 3, '4': 1, '5': 8, '10': 'limited'},
    {'1': 'remaining', '3': 4, '4': 1, '5': 13, '10': 'remaining'},
    {'1': 'limit', '3': 5, '4': 1, '5': 13, '10': 'limit'},
    {'1': 'window_minutes', '3': 6, '4': 1, '5': 13, '10': 'windowMinutes'},
    {
      '1': 'resets_at_unix_ms',
      '3': 7,
      '4': 1,
      '5': 3,
      '9': 0,
      '10': 'resetsAtUnixMs',
      '17': true
    },
    {
      '1': 'next_change_at_unix_ms',
      '3': 8,
      '4': 1,
      '5': 3,
      '9': 1,
      '10': 'nextChangeAtUnixMs',
      '17': true
    },
    {
      '1': 'retry_at_unix_ms',
      '3': 9,
      '4': 1,
      '5': 3,
      '9': 2,
      '10': 'retryAtUnixMs',
      '17': true
    },
  ],
  '8': [
    {'1': '_resets_at_unix_ms'},
    {'1': '_next_change_at_unix_ms'},
    {'1': '_retry_at_unix_ms'},
  ],
};

/// Descriptor for `PermissionWindow`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List permissionWindowDescriptor = $convert.base64Decode(
    'ChBQZXJtaXNzaW9uV2luZG93Eh4KCnBlcm1pc3Npb24YASABKAlSCnBlcm1pc3Npb24SGAoHYW'
    'xsb3dlZBgCIAEoCFIHYWxsb3dlZBIYCgdsaW1pdGVkGAMgASgIUgdsaW1pdGVkEhwKCXJlbWFp'
    'bmluZxgEIAEoDVIJcmVtYWluaW5nEhQKBWxpbWl0GAUgASgNUgVsaW1pdBIlCg53aW5kb3dfbW'
    'ludXRlcxgGIAEoDVINd2luZG93TWludXRlcxIuChFyZXNldHNfYXRfdW5peF9tcxgHIAEoA0gA'
    'Ug5yZXNldHNBdFVuaXhNc4gBARI3ChZuZXh0X2NoYW5nZV9hdF91bml4X21zGAggASgDSAFSEm'
    '5leHRDaGFuZ2VBdFVuaXhNc4gBARIsChByZXRyeV9hdF91bml4X21zGAkgASgDSAJSDXJldHJ5'
    'QXRVbml4TXOIAQFCFAoSX3Jlc2V0c19hdF91bml4X21zQhkKF19uZXh0X2NoYW5nZV9hdF91bm'
    'l4X21zQhMKEV9yZXRyeV9hdF91bml4X21z');
