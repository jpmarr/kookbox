import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'browser.dart';

bool passkeysSupported() =>
    web.window.isSecureContext &&
    globalContext.has('PublicKeyCredential') &&
    web.window.navigator.has('credentials');

Future<Map<String, Object?>> createPasskey(Map<String, Object?> options) =>
    _run(
      () {
        final js = _options(options, ['excludeCredentials'])
          ..getProperty<JSObject>('user'.toJS)
              .setProperty('id'.toJS, _bytes((options['user'] as Map?)?['id']));
        return web.window.navigator.credentials
            .create(
              web.CredentialCreationOptions(
                publicKey: js as web.PublicKeyCredentialCreationOptions,
              ),
            )
            .toDart;
      },
      (cred) {
        final res = cred.response as web.AuthenticatorAttestationResponse;
        var transports = const <String>[];
        try {
          transports = [for (final t in res.getTransports().toDart) t.toDart];
        } catch (_) {}
        return {
          'clientDataJSON': _b64(res.clientDataJSON),
          'attestationObject': _b64(res.attestationObject),
          'transports': transports,
        };
      },
    );

Future<Map<String, Object?>> getPasskey(Map<String, Object?> options) => _run(
  () => web.window.navigator.credentials
      .get(
        web.CredentialRequestOptions(
          publicKey: _options(options, [
            'allowCredentials',
          ]) as web.PublicKeyCredentialRequestOptions,
        ),
      )
      .toDart,
  (cred) {
    final res = cred.response as web.AuthenticatorAssertionResponse;
    final handle = res.userHandle;
    return {
      'clientDataJSON': _b64(res.clientDataJSON),
      'authenticatorData': _b64(res.authenticatorData),
      'signature': _b64(res.signature),
      'userHandle': ?(handle == null ? null : _b64(handle)),
    };
  },
);

Future<Map<String, Object?>> _run(
  Future<web.Credential?> Function() call,
  Map<String, Object?> Function(web.PublicKeyCredential) response,
) async {
  if (!passkeysSupported()) {
    throw const PasskeyException(PasskeyFailure.unsupported);
  }
  final Future<web.Credential?> pending;
  try {
    pending = call();
  } catch (e) {
    throw _failure(e);
  }
  final web.Credential? cred;
  try {
    cred = await pending;
  } catch (e) {
    throw _failure(e);
  }
  if (cred == null) throw const PasskeyException(PasskeyFailure.cancelled);
  final pk = cred as web.PublicKeyCredential;
  final Object? extensions;
  try {
    extensions = pk.getClientExtensionResults().dartify();
  } catch (_) {
    return _json(pk, response(pk), const {});
  }
  return _json(pk, response(pk), extensions is Map ? extensions : const {});
}

Map<String, Object?> _json(
  web.PublicKeyCredential pk,
  Map<String, Object?> response,
  Map<Object?, Object?> extensions,
) => {
  'id': _b64(pk.rawId),
  'rawId': _b64(pk.rawId),
  'type': 'public-key',
  'authenticatorAttachment': ?pk.authenticatorAttachment,
  'response': response,
  'clientExtensionResults': extensions,
};

PasskeyException _failure(Object e) {
  final s = '$e';
  if (s.contains('NotAllowedError') || s.contains('AbortError')) {
    return const PasskeyException(PasskeyFailure.cancelled);
  }
  if (s.contains('InvalidStateError')) {
    return const PasskeyException(PasskeyFailure.alreadyRegistered);
  }
  if (s.contains('NotSupportedError') || s.contains('SecurityError')) {
    return const PasskeyException(PasskeyFailure.unsupported);
  }
  return const PasskeyException(PasskeyFailure.failed);
}

JSObject _options(Map<String, Object?> options, List<String> descriptorLists) {
  final js = options.jsify() as JSObject;
  js.setProperty('challenge'.toJS, _bytes(options['challenge']));
  for (final key in descriptorLists) {
    final list = options[key];
    if (list is! List) continue;
    final arr = js.getProperty<JSArray<JSObject>>(key.toJS).toDart;
    for (var i = 0; i < list.length; i++) {
      arr[i].setProperty('id'.toJS, _bytes((list[i] as Map?)?['id']));
    }
  }
  return js;
}

JSArrayBuffer _bytes(Object? b64url) {
  final s = b64url as String? ?? '';
  return Uint8List.fromList(base64Url.decode(base64Url.normalize(s)))
      .buffer
      .toJS;
}

String _b64(JSArrayBuffer buf) =>
    base64Url.encode(buf.toDart.asUint8List()).replaceAll('=', '');
