import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// A server instant as a local wall-clock time, with the weekday when it isn't today.
String wallClock(BuildContext context, int serverMs, int? serverOffsetMs) {
  final at = DateTime.fromMillisecondsSinceEpoch(
    serverMs - (serverOffsetMs ?? 0),
  );
  final now = clock.now();
  final time = MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay.fromDateTime(at),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  final sameDay =
      at.year == now.year && at.month == now.month && at.day == now.day;
  return sameDay ? time : '${_weekdays[at.weekday - 1]} $time';
}
