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
  ],
};

/// Descriptor for `QueueEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List queueEntryDescriptor = $convert.base64Decode(
    'CgpRdWV1ZUVudHJ5Eg4KAmlkGAEgASgJUgJpZBInCgV0cmFjaxgCIAEoCzIRLmtvb2tib3gudj'
    'EuVHJhY2tSBXRyYWNrEi8KFHJlcXVlc3RlZF9ieV91c2VyX2lkGAMgASgJUhFyZXF1ZXN0ZWRC'
    'eVVzZXJJZBIeCgpkZWRpY2F0aW9uGAQgASgJUgpkZWRpY2F0aW9uEhYKBmxvY2tlZBgFIAEoCF'
    'IGbG9ja2VkEiEKDG5vbl9hdXRvcGxheRgGIAEoCFILbm9uQXV0b3BsYXk=');
