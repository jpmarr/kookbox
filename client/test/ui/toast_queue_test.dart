import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kookbox_client/skin/skin.dart';
import 'package:kookbox_client/ui/toast_queue.dart';

ToastData info(String m, {String? tag}) => ToastData(m, tag: tag);
ToastData vote(String m, {String? tag}) =>
    ToastData(m, kind: ToastKind.vote, tag: tag);

String? shown(ToastQueue q) => q.current?.data.message;

List<String?> drain(ToastQueue q, FakeAsync async) => [
  for (; q.current != null; async.elapse(toastDuration(q.current!.data)))
    shown(q),
];

void main() {
  test('shows one toast at a time for 2 s, then the next', () {
    fakeAsync((async) {
      final q = ToastQueue();
      q.show(info('a'));
      q.show(info('b'));
      expect(shown(q), 'a');
      async.elapse(const Duration(milliseconds: 1999));
      expect(shown(q), 'a');
      async.elapse(const Duration(milliseconds: 1));
      expect(shown(q), 'b');
      async.elapse(toastShort);
      expect(q.current, isNull);
    });
  });

  test('toasts with actions and errors stay 6 s', () {
    fakeAsync((async) {
      final q = ToastQueue();
      q.show(ToastData('e', kind: ToastKind.error));
      async.elapse(const Duration(seconds: 5));
      expect(shown(q), 'e');
      async.elapse(const Duration(seconds: 1));
      expect(q.current, isNull);
      q.show(ToastData('v', actions: [ToastAction('Keep', () {})]));
      async.elapse(const Duration(seconds: 5));
      expect(shown(q), 'v');
      async.elapse(const Duration(seconds: 1));
      expect(q.current, isNull);
    });
  });

  test('hovering pauses and keeps the time that was left', () {
    fakeAsync((async) {
      final q = ToastQueue();
      q.show(info('a'));
      async.elapse(const Duration(milliseconds: 1500));
      q.pause();
      async.elapse(const Duration(seconds: 30));
      expect(shown(q), 'a');
      q.resume();
      async.elapse(const Duration(milliseconds: 499));
      expect(shown(q), 'a');
      async.elapse(const Duration(milliseconds: 1));
      expect(q.current, isNull);
    });
  });

  test('a dismiss clears the hover pause for the next toast', () {
    fakeAsync((async) {
      final q = ToastQueue();
      q.show(info('a'));
      q.show(info('b'));
      q.pause();
      q.dismiss(q.current!.id);
      expect(shown(q), 'b');
      expect(q.paused, isFalse);
      async.elapse(toastShort);
      expect(q.current, isNull);
    });
  });

  test('vote toasts jump the queue but keep their own order', () {
    fakeAsync((async) {
      final q = ToastQueue();
      q.show(info('a'));
      q.show(info('b'));
      q.show(vote('v1'));
      q.show(vote('v2'));
      final order = drain(q, async);
      expect(order, ['a', 'v1', 'v2', 'b']);
    });
  });

  test('"n of m" counts since the queue was last empty', () {
    fakeAsync((async) {
      final q = ToastQueue();
      q.show(info('a'));
      expect(q.current!.data.count, 0);
      q.show(info('b'));
      q.show(info('c'));
      expect((q.current!.data.position, q.current!.data.count), (1, 3));
      async.elapse(toastShort);
      expect((q.current!.data.position, q.current!.data.count), (2, 3));
      async.elapse(toastShort * 2);
      expect(q.current, isNull);
      q.show(info('d'));
      expect(q.current!.data.count, 0);
    });
  });

  test('a tag replaces the waiting or showing toast in place', () {
    fakeAsync((async) {
      final q = ToastQueue();
      q.show(info('a'));
      q.show(vote('old', tag: 'poll:x'));
      q.show(vote('new', tag: 'poll:x'));
      expect(q.pending, 1);
      async.elapse(toastShort);
      expect(shown(q), 'new');
      async.elapse(const Duration(seconds: 1));
      q.show(vote('newer', tag: 'poll:x'));
      expect(shown(q), 'newer');
      async.elapse(const Duration(milliseconds: 1999));
      expect(shown(q), 'newer');
    });
  });

  test('retract drops a tag whether waiting or showing', () {
    fakeAsync((async) {
      final q = ToastQueue();
      q.show(vote('v', tag: 'poll:x'));
      q.show(info('a'));
      q.retract('poll:x');
      expect(shown(q), 'a');
      q.show(vote('w', tag: 'poll:y'));
      q.retract('poll:y');
      expect(q.pending, 0);
    });
  });

  test('clearScope drops one room’s toasts', () {
    fakeAsync((async) {
      final q = ToastQueue();
      q.show(info('room'), scope: 'main');
      q.show(info('other'));
      q.show(info('room 2'), scope: 'main');
      q.clearScope('main');
      expect(shown(q), 'other');
      expect(q.pending, 0);
    });
  });

  test('the backlog is capped, dropping the oldest info first', () {
    fakeAsync((async) {
      final q = ToastQueue();
      q.show(info('showing'));
      q.show(vote('v'));
      for (var i = 0; i < 10; i++) {
        q.show(info('$i'));
      }
      expect(q.pending, toastBacklog);
      final order = drain(q, async);
      expect(order, ['showing', 'v', '3', '4', '5', '6', '7', '8', '9']);
    });
  });

  test('a leaving page cannot clear the inset the next page claimed', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final inset = container.read(toastInsetProvider.notifier);
    final oldPage = Object(), newPage = Object();
    inset.claim(oldPage, 96);
    inset.claim(newPage, 80);
    inset.release(oldPage);
    expect(container.read(toastInsetProvider), 80);
    inset.release(newPage);
    expect(container.read(toastInsetProvider), 0);
  });
}
