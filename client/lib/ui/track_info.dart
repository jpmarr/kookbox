import '../protocol/protocol.dart';

String describeTrack(Track t) =>
    [t.artist, t.album].where((s) => s.isNotEmpty).join(' · ');

String requester(QueueEntry e) {
  final id = e.requestedByUserId;
  if (id.isEmpty) return 'shuffle';
  if (e.hasRequestedByName()) return 'requested by ${e.requestedByName}';
  final i = id.indexOf(':');
  return 'requested by ${i < 0 ? 'someone' : id.substring(i + 1)}';
}

String requesterName(QueueEntry e) {
  final id = e.requestedByUserId;
  if (e.hasRequestedByName() && e.requestedByName.trim().isNotEmpty) {
    return e.requestedByName.trim();
  }
  return id.substring(id.indexOf(':') + 1);
}

String? recipientName(QueueEntry e) {
  final id = e.dedicatedToUserId;
  if (id.isEmpty) return null;
  if (e.hasDedicatedToName() && e.dedicatedToName.trim().isNotEmpty) {
    return e.dedicatedToName.trim();
  }
  return id.substring(id.indexOf(':') + 1);
}

String formatClock(int ms) {
  final s = ms ~/ 1000;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}
