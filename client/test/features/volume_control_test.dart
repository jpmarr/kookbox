import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/features/room/volume_control.dart';

void main() {
  late List<int> sent;
  late List<Completer<bool>> replies;

  VolumeControl control() {
    sent = [];
    replies = [];
    return VolumeControl((v) {
      sent.add(v);
      final c = Completer<bool>();
      replies.add(c);
      return c.future;
    });
  }

  void answerAll() {
    for (final c in replies) {
      if (!c.isCompleted) c.complete(true);
    }
  }

  test('shows the room volume until dragged', () {
    final v = control()..sync(50);
    expect(v.shown.value, 50);
    v.sync(60);
    expect(v.shown.value, 60);
    expect(sent, isEmpty);
  });

  test('throttles a drag and always sends the final value', () {
    fakeAsync((async) {
      final v = control()..sync(50);
      v.drag(51);
      v.drag(55);
      v.drag(58);
      expect(sent, [51]);
      async.elapse(const Duration(milliseconds: 150));
      expect(sent, [51, 58]);
      v.drag(60);
      async.elapse(const Duration(milliseconds: 50));
      v.end(62);
      expect(sent, [51, 58, 62]);
      answerAll();
      async.elapse(const Duration(milliseconds: 300));
      expect(sent, [51, 58, 62]);
    });
  });

  test('does not resend a final value already sent', () {
    fakeAsync((async) {
      final v = control()..sync(50);
      v.drag(70);
      v.end(70);
      async.flushMicrotasks();
      expect(sent, [70]);
    });
  });

  test('holds the dragged value over remote changes until the send lands', () {
    fakeAsync((async) {
      final v = control()..sync(50);
      v.drag(80);
      v.sync(20);
      expect(v.shown.value, 80);
      v.end(80);
      async.flushMicrotasks();
      expect(v.shown.value, 80);
      v.sync(80);
      answerAll();
      async.flushMicrotasks();
      expect(v.shown.value, 80);
      v.sync(40);
      expect(v.shown.value, 40);
    });
  });

  test('falls back to the room value when the send fails', () {
    fakeAsync((async) {
      final v = control()..sync(50);
      v.drag(90);
      v.end(90);
      replies.single.complete(false);
      async.flushMicrotasks();
      expect(v.shown.value, 50);
    });
  });
}
