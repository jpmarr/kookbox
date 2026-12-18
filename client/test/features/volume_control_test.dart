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
      answerAll();
      async.flushMicrotasks();
      expect(v.shown.value, 80, reason: 'the reply can beat the room update');
      v.sync(80);
      expect(v.shown.value, 80);
      v.sync(40);
      expect(v.shown.value, 40, reason: 'released once the room caught up');
    });
  });

  test('releases a confirmed value if the room update never comes', () {
    fakeAsync((async) {
      final v = control()..sync(50);
      v.end(70);
      answerAll();
      async.flushMicrotasks();
      expect(v.shown.value, 70);
      async.elapse(const Duration(seconds: 2));
      expect(v.shown.value, 50);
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

  test('an older release never ends a newer drag at the same value', () {
    fakeAsync((async) {
      final v = control()..sync(50);
      v.drag(70);
      v.end(70);
      async.elapse(const Duration(milliseconds: 200));
      v.drag(80);
      v.drag(70);
      answerAll();
      async.flushMicrotasks();
      v.sync(20);
      expect(v.shown.value, 70, reason: 'the second drag is still held');
    });
  });

  test('a cancelled drag shows the room again', () {
    fakeAsync((async) {
      final v = control()..sync(50);
      v.drag(75);
      v.cancel();
      expect(v.shown.value, 50);
      v.sync(60);
      expect(v.shown.value, 60);
      async.elapse(const Duration(milliseconds: 300));
      expect(sent, [75]);
    });
  });

  test('an echo seen before the reply is not held over a newer value', () {
    fakeAsync((async) {
      final v = control()..sync(50);
      v.drag(80);
      v.sync(80);
      v.sync(40);
      v.end(80);
      answerAll();
      async.flushMicrotasks();
      expect(sent, [80]);
      expect(v.shown.value, 40);
    });
  });
}
