import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../motion/motion_profile.dart';
import '../../../motion/motion_scope.dart';

class _Rows {
  const _Rows(this.key, this.count, this.builder);

  final Object key;
  final int count;
  final IndexedWidgetBuilder builder;
}

/// Even rows enter from the left and odd ones from the right, staggered; the
/// rows they replace leave the opposite way. Changing [chartKey] plays it;
/// new rows under the same key update in place.
class ChartList extends StatefulWidget {
  const ChartList({
    super.key,
    required this.chartKey,
    required this.itemCount,
    required this.itemBuilder,
    required this.itemExtent,
    this.padding = EdgeInsets.zero,
    this.onEntered,
  });

  final Object chartKey;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double itemExtent;
  final EdgeInsets padding;

  /// Called once the rows of a new chart have landed.
  final VoidCallback? onEntered;

  @override
  State<ChartList> createState() => ChartListState();
}

class ChartListState extends State<ChartList> with TickerProviderStateMixin {
  late _Rows _rows = _Rows(
    widget.chartKey,
    widget.itemCount,
    widget.itemBuilder,
  );
  _Rows? _leaving;
  late final _enter = AnimationController(
    vsync: this,
    value: _rows.count > 0 ? 0 : 1,
  );
  late final _exit = AnimationController(vsync: this);
  var _scroll = ScrollController();
  ScrollController? _leavingScroll;
  var _visible = 1;
  late MotionProfile _motion;

  /// Whether a new chart's rows are still moving.
  bool get animating => _enter.isAnimating || _exit.isAnimating;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _rows.count > 0) _play();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = MotionScope.of(context).profile;
  }

  @override
  void didUpdateWidget(ChartList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _Rows(widget.chartKey, widget.itemCount, widget.itemBuilder);
    if (widget.chartKey == _rows.key) {
      _rows = next;
      return;
    }
    final retired = [_scroll, ?_leavingScroll];
    _leaving = null;
    _leavingScroll = null;
    if (_rows.count > 0 && !_motion.reduced) {
      _leaving = _rows;
      _leavingScroll = ScrollController(
        initialScrollOffset: _scroll.hasClients ? _scroll.offset : 0,
      );
      _exit
        ..duration = _motion.standard
        ..forward(from: 0).whenCompleteOrCancel(() {
          if (mounted && _exit.isCompleted) setState(() => _leaving = null);
        });
    }
    _rows = next;
    _scroll = ScrollController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final c in retired) {
        c.dispose();
      }
    });
    _play();
  }

  void _play() {
    final n = math.max(1, math.min(_rows.count, _visible));
    _enter.duration = _motion.reduced
        ? _motion.fade
        : _motion.standard + _motion.stagger * (n - 1);
    final key = _rows.key;
    _enter.forward(from: 0).whenComplete(() {
      if (mounted && key == _rows.key) widget.onEntered?.call();
    });
  }

  @override
  void dispose() {
    _enter.dispose();
    _exit.dispose();
    _scroll.dispose();
    _leavingScroll?.dispose();
    super.dispose();
  }

  double _enterAt(int i) {
    final t = _enter.value;
    if (t >= 1 || i >= _visible) return 1;
    final total = _enter.duration?.inMicroseconds ?? 0;
    if (total == 0) return t;
    final start = (_motion.stagger * i).inMicroseconds / total;
    final end = math.min(1.0, start + _motion.standard.inMicroseconds / total);
    return Interval(start, end, curve: _motion.enter).transform(t);
  }

  Widget _list(
    _Rows rows,
    ScrollController controller,
    Widget Function(int i, Widget row) wrap,
  ) => ListView.builder(
    key: ValueKey(('chart-list', rows.key)),
    controller: controller,
    padding: widget.padding,
    itemExtent: widget.itemExtent,
    itemCount: rows.count,
    itemBuilder: (context, i) => wrap(i, rows.builder(context, i)),
  );

  @override
  Widget build(BuildContext context) {
    final reduced = _motion.reduced;
    return LayoutBuilder(
      builder: (context, box) {
        _visible = math.max(
          1,
          ((box.maxHeight - widget.padding.top) / widget.itemExtent).ceil(),
        );
        final leaving = _leaving;
        final leavingScroll = _leavingScroll;
        return ClipRect(
          child: Stack(
            children: [
              if (leaving != null && leavingScroll != null)
                IgnorePointer(
                  child: _list(
                    leaving,
                    leavingScroll,
                    (i, row) => AnimatedBuilder(
                      animation: _exit,
                      builder: (context, child) => FractionalTranslation(
                        translation: Offset(
                          (i.isEven ? 1 : -1) *
                              _motion.move.transform(_exit.value),
                          0,
                        ),
                        child: child,
                      ),
                      child: row,
                    ),
                  ),
                ),
              _list(
                _rows,
                _scroll,
                (i, row) => AnimatedBuilder(
                  animation: _enter,
                  builder: (context, child) {
                    final p = _enterAt(i);
                    if (reduced) return Opacity(opacity: p, child: child);
                    return FractionalTranslation(
                      translation: Offset((i.isEven ? -1 : 1) * (1 - p), 0),
                      child: child,
                    );
                  },
                  child: row,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
