import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool get crossOriginIsolated => web.window.crossOriginIsolated;

String get userAgent => web.window.navigator.userAgent;

double get nowMs => web.window.performance.now();

bool get documentHidden => web.document.hidden;

void onVisibilityChange(void Function(bool hidden) callback) {
  web.document.addEventListener(
    'visibilitychange',
    ((web.Event _) => callback(web.document.hidden)).toJS,
  );
}

Future<int> postJson(String url, String body) async {
  final response = await web.window
      .fetch(
        url.toJS,
        web.RequestInit(
          method: 'POST',
          body: body.toJS,
          headers: {'Content-Type': 'application/json'}.jsify()! as web.HeadersInit,
        ),
      )
      .toDart;
  return response.status;
}
