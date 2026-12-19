import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'easing.dart';

enum MorphSlot { art, title, artist }

/// The tags of one tile layout; [partner] is the layout it morphs into.
class MorphGroup {
  MorphGroup();

  MorphGroup? partner;
  final _tags = <MorphSlot, RenderMorphTag>{};

  RenderMorphTag? operator [](MorphSlot slot) {
    final tag = _tags[slot];
    return tag != null && tag.attached && tag.hasSize ? tag : null;
  }

  bool _pairs(MorphSlot slot) => this[slot] != null && partner?[slot] != null;
}

class MorphScope extends InheritedWidget {
  const MorphScope({super.key, required this.group, required super.child});

  final MorphGroup group;

  static MorphGroup? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MorphScope>()?.group;

  @override
  bool updateShouldNotify(MorphScope old) => !identical(old.group, group);
}

/// Marks an element that moves between layouts during a track change.
class MorphTag extends SingleChildRenderObjectWidget {
  const MorphTag({
    super.key,
    required this.slot,
    this.alpha = 1,
    this.chars,
    required Widget super.child,
  });

  final MorphSlot slot;

  /// The opacity its layout draws it at, which the tag cannot see.
  final double alpha;

  /// Only the leading characters of the text move; the rest stays put.
  final int? chars;

  @override
  RenderMorphTag createRenderObject(BuildContext context) =>
      RenderMorphTag(slot, chars, MorphScope.of(context), alpha: alpha);

  @override
  void updateRenderObject(BuildContext context, RenderMorphTag renderObject) =>
      renderObject
        ..slot = slot
        ..alpha = alpha
        ..chars = chars
        ..group = MorphScope.of(context);
}

class RenderMorphTag extends RenderProxyBox {
  RenderMorphTag(this._slot, this._chars, this._group, {required this.alpha});

  double alpha;
  MorphSlot _slot;
  int? _chars;
  MorphGroup? _group;

  set slot(MorphSlot v) {
    if (v == _slot) return;
    _unregister();
    _slot = v;
    _register();
  }

  set chars(int? v) {
    if (v == _chars) return;
    _chars = v;
    markNeedsPaint();
  }

  set group(MorphGroup? v) {
    if (identical(v, _group)) return;
    _unregister();
    _group = v;
    _register();
    markNeedsPaint();
  }

  void _register() {
    if (attached) _group?._tags[_slot] = this;
  }

  void _unregister() {
    if (identical(_group?._tags[_slot], this)) _group!._tags.remove(_slot);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _register();
  }

  @override
  void detach() {
    _unregister();
    super.detach();
  }

  RenderParagraph? get _paragraph {
    RenderObject? node = child;
    while (node != null && node is! RenderParagraph) {
      RenderObject? next;
      node.visitChildren((c) => next ??= c);
      node = next;
    }
    return node as RenderParagraph?;
  }

  Rect _range(int end) {
    final p = _paragraph;
    if (p == null || !p.hasSize) return Offset.zero & size;
    final boxes = p.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: end),
    );
    if (boxes.isEmpty) return Offset.zero & size;
    var r = boxes.first.toRect();
    for (final b in boxes.skip(1)) {
      r = r.expandToInclude(b.toRect());
    }
    final at = MatrixUtils.transformRect(p.getTransformTo(this), r);
    return at.intersect(Offset.zero & size);
  }

  /// The part that moves, in local coordinates.
  Rect get moving => _chars == null ? Offset.zero & size : _range(_chars!);

  /// The drawn width of the whole text, so a follower can track its end.
  double get textWidth {
    final p = _paragraph;
    if (p == null) return size.width;
    return _range(p.text.toPlainText().length).width;
  }

  bool get _hidden => _group?._pairs(_slot) ?? false;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_hidden) return super.paint(context, offset);
    if (_chars == null) return;
    final rest = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(moving);
    context.pushClipPath(
      needsCompositing,
      offset,
      Offset.zero & size,
      rest,
      super.paint,
    );
  }

  void paintMoving(PaintingContext context, Offset offset) {
    if (_chars == null) return super.paint(context, offset);
    context.pushClipRect(needsCompositing, offset, moving, super.paint);
  }
}

/// Paints each tagged element of [from] on its way to where [to] draws it.
class MorphLayer extends LeafRenderObjectWidget {
  const MorphLayer({
    super.key,
    required this.from,
    required this.to,
    required this.progress,
  });

  final MorphGroup from, to;
  final double progress;

  @override
  RenderMorphLayer createRenderObject(BuildContext context) =>
      RenderMorphLayer(from, to, progress);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderMorphLayer renderObject,
  ) => renderObject
    ..from = from
    ..to = to
    ..progress = progress;
}

class RenderMorphLayer extends RenderBox {
  RenderMorphLayer(this._from, this._to, this._progress);

  MorphGroup _from, _to;
  double _progress;

  set from(MorphGroup v) {
    if (identical(v, _from)) return;
    _from = v;
    markNeedsPaint();
  }

  set to(MorphGroup v) {
    if (identical(v, _to)) return;
    _to = v;
    markNeedsPaint();
  }

  set progress(double v) {
    if (v == _progress) return;
    _progress = v;
    markNeedsPaint();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  Rect _rect(RenderMorphTag tag, Rect local) =>
      MatrixUtils.transformRect(tag.getTransformTo(this), local);

  @override
  void paint(PaintingContext context, Offset offset) {
    final k = KookCurves.inOutSine.transform(_progress.clamp(0.0, 1.0));
    final moves = <MorphSlot, Morph>{};
    for (final slot in MorphSlot.values) {
      final a = _from[slot], b = _to[slot];
      if (a == null || b == null) continue;
      moves[slot] = Morph(
        from: _rect(a, a.moving),
        to: _rect(b, b.moving),
        fromWidth: slot == MorphSlot.title ? a.textWidth : 0,
        toWidth: slot == MorphSlot.title ? b.textWidth : 0,
        fromAlpha: a.alpha,
        toAlpha: b.alpha,
      );
    }
    final placed = placeMorphs(moves, k);
    for (final MapEntry(key: slot, value: at) in placed.entries) {
      final a = _from[slot]!;
      final m = moves[slot]!;
      final local = a.moving;
      final transform = Matrix4.translationValues(at.dx, at.dy, 0)
        ..scaleByDouble(at.scale, at.scale, 1, 1)
        ..translateByDouble(-local.left, -local.top, 0, 1);
      final alpha = ui.lerpDouble(m.fromAlpha, m.toAlpha, k)!;
      context.pushOpacity(
        offset,
        (alpha.clamp(0.0, 1.0) * 255).round(),
        (c, o) => c.pushTransform(
          needsCompositing,
          o,
          transform,
          (c, o) => a.paintMoving(c, o),
        ),
      );
    }
  }
}

class Morph {
  const Morph({
    required this.from,
    required this.to,
    this.fromWidth = 0,
    this.toWidth = 0,
    this.fromAlpha = 1,
    this.toAlpha = 1,
  });

  final Rect from, to;
  final double fromWidth, toWidth, fromAlpha, toAlpha;
}

/// Where each element's moving part sits at progress [k], already eased.
Map<MorphSlot, ({double dx, double dy, double scale})> placeMorphs(
  Map<MorphSlot, Morph> moves,
  double k,
) {
  final out = <MorphSlot, ({double dx, double dy, double scale})>{};
  for (final MapEntry(key: slot, value: m) in moves.entries) {
    out[slot] = (
      dx: ui.lerpDouble(m.from.left, m.to.left, k)!,
      dy: ui.lerpDouble(m.from.top, m.to.top, k)!,
      scale: m.from.height <= 0
          ? 1
          : ui.lerpDouble(1, m.to.height / m.from.height, k)!,
    );
  }
  final title = moves[MorphSlot.title], t = out[MorphSlot.title];
  final artist = out[MorphSlot.artist], a = moves[MorphSlot.artist];
  if (title != null && t != null && artist != null && a != null) {
    final follow =
        t.dx +
        ui.lerpDouble(title.fromWidth, title.toWidth, k)! +
        (a.to.left - (title.to.left + title.toWidth));
    out[MorphSlot.artist] = (
      dx:
          artist.dx +
          KookCurves.inOutSine.transform(k) * math.max(0.0, follow - artist.dx),
      dy: artist.dy,
      scale: artist.scale,
    );
  }
  return out;
}
