// This is a generated file - do not edit.
//
// Generated from kookbox/v1/envelope.proto.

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

@$core.Deprecated('Use protocolVersionDescriptor instead')
const ProtocolVersion$json = {
  '1': 'ProtocolVersion',
  '2': [
    {'1': 'PROTOCOL_VERSION_UNSPECIFIED', '2': 0},
    {'1': 'PROTOCOL_VERSION_V1', '2': 1},
  ],
};

/// Descriptor for `ProtocolVersion`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List protocolVersionDescriptor = $convert.base64Decode(
    'Cg9Qcm90b2NvbFZlcnNpb24SIAocUFJPVE9DT0xfVkVSU0lPTl9VTlNQRUNJRklFRBAAEhcKE1'
    'BST1RPQ09MX1ZFUlNJT05fVjEQAQ==');

@$core.Deprecated('Use envelopeDescriptor instead')
const Envelope$json = {
  '1': 'Envelope',
  '2': [
    {'1': 'protocol', '3': 1, '4': 1, '5': 13, '10': 'protocol'},
    {
      '1': 'command',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Command',
      '9': 0,
      '10': 'command'
    },
    {
      '1': 'result',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Result',
      '9': 0,
      '10': 'result'
    },
    {
      '1': 'event',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.kookbox.v1.Event',
      '9': 0,
      '10': 'event'
    },
  ],
  '8': [
    {'1': 'body'},
  ],
};

/// Descriptor for `Envelope`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List envelopeDescriptor = $convert.base64Decode(
    'CghFbnZlbG9wZRIaCghwcm90b2NvbBgBIAEoDVIIcHJvdG9jb2wSLwoHY29tbWFuZBgKIAEoCz'
    'ITLmtvb2tib3gudjEuQ29tbWFuZEgAUgdjb21tYW5kEiwKBnJlc3VsdBgLIAEoCzISLmtvb2ti'
    'b3gudjEuUmVzdWx0SABSBnJlc3VsdBIpCgVldmVudBgMIAEoCzIRLmtvb2tib3gudjEuRXZlbn'
    'RIAFIFZXZlbnRCBgoEYm9keQ==');
