import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../theme/core_tokens.dart';
import '../../ui/avatar.dart';

export '../../ui/ambient_art.dart';

class Wordmark extends StatelessWidget {
  const Wordmark({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final base = Theme.of(context).textTheme.titleLarge;
    return Semantics(
      label: 'kookbox',
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          style: base?.copyWith(fontSize: 21, letterSpacing: -.2),
          children: [
            TextSpan(
              text: 'kook',
              style: TextStyle(
                fontWeight: FontWeight.w400,
                fontVariations: const [FontVariation('wght', 400)],
                color: t.color(Tk.onSurface).withValues(alpha: .72),
              ),
            ),
            TextSpan(
              text: '|',
              style: TextStyle(
                fontWeight: FontWeight.w300,
                fontVariations: const [FontVariation('wght', 300)],
                color: t.color(Tk.accent),
              ),
            ),
            TextSpan(
              text: 'BOX',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontVariations: const [FontVariation('wght', 800)],
                color: t.color(Tk.onSurface),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const headerShortHeight = 480.0;
const headerShortMinWidth = 560.0;

class RoomHeader extends StatelessWidget {
  const RoomHeader({
    super.key,
    required this.roomId,
    required this.tabs,
    required this.menu,
    this.name,
    this.avatar,
    this.userId,
    this.onProfile,
  });

  final String roomId;
  final TabBarData tabs;
  final Widget menu;
  final String? name, avatar, userId;
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final muted = t.color(Tk.onSurface).withValues(alpha: .65);
    final lead = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Wordmark(),
          const SizedBox(width: 12),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: t.color(Tk.avatar('green')),
              boxShadow: [
                BoxShadow(color: t.color(Tk.avatar('green')), blurRadius: 8),
              ],
            ),
          ),
        ],
      ),
    );
    final room = Text(
      roomId,
      key: const Key('room-name'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(color: muted),
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        menu,
        if (name != null)
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: _ProfileButton(
              onPressed: onProfile,
              child: AvatarBadge(
                userId: userId,
                avatar: avatar,
                name: name!,
                size: 34,
              ),
            ),
          ),
      ],
    );
    final widest = tabs.tabs.indexed.fold(
      0,
      (best, e) => e.$2.$2.length > tabs.tabs[best].$2.length ? e.$1 : best,
    );
    return IconTheme.merge(
      data: IconThemeData(color: muted, size: 22),
      child: _HeaderLayout(
        short: MediaQuery.sizeOf(context).height < headerShortHeight,
        nameFloor: MediaQuery.textScalerOf(context).scale(48),
        children: [
          lead,
          room,
          KeyedSubtree(
            key: const Key('view-tabs'),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: context.skin.tabBar(context, tabs),
            ),
          ),
          actions,
          ExcludeFocus(
            child: TickerMode(
              enabled: false,
              child: context.skin.tabBar(
                context,
                TabBarData(tabs: tabs.tabs, selected: widest, onSelect: (_) {}),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Children: lead, name, tabs, actions, then an unpainted probe — the tab
/// bar at its widest selection — that decides whether the tabs fit inline.
class _HeaderLayout extends MultiChildRenderObjectWidget {
  const _HeaderLayout({
    required this.short,
    required this.nameFloor,
    required super.children,
  });

  final bool short;
  final double nameFloor;

  @override
  MultiChildRenderObjectElement createElement() => _HeaderLayoutElement(this);

  @override
  _RenderHeader createRenderObject(BuildContext context) =>
      _RenderHeader(short, nameFloor);

  @override
  void updateRenderObject(BuildContext context, _RenderHeader render) => render
    ..short = short
    ..nameFloor = nameFloor;
}

class _HeaderLayoutElement extends MultiChildRenderObjectElement {
  _HeaderLayoutElement(super.widget);

  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) =>
      children.take(4).forEach(visitor);
}

class _HeaderParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderHeader extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _HeaderParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _HeaderParentData> {
  _RenderHeader(this._short, this._nameFloor);

  static const _pad = 12.0, _gap = 12.0, _nameGap = 6.0;

  bool _short;
  set short(bool v) {
    if (v == _short) return;
    _short = v;
    markNeedsLayout();
  }

  double _nameFloor;
  set nameFloor(double v) {
    if (v == _nameFloor) return;
    _nameFloor = v;
    markNeedsLayout();
  }

  List<RenderBox> get _shown => getChildrenAsList().take(4).toList();

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _HeaderParentData) {
      child.parentData = _HeaderParentData();
    }
  }

  @override
  void performLayout() {
    final [lead, name, tabs, actions, probe] = getChildrenAsList();
    final width = constraints.maxWidth;
    final w = width - 2 * _pad;
    Size measure(RenderBox child) {
      child.layout(const BoxConstraints(), parentUsesSize: true);
      return child.size;
    }

    final probeW = measure(probe).width;
    final actionsW = measure(actions).width;
    final roomFloor =
        measure(lead).width + _nameGap + min(measure(name).width, _nameFloor);
    final side = max(actionsW, roomFloor);
    final fits = probeW + 2 * (_gap + side) <= w;
    final inline = fits || _short && width >= headerShortMinWidth;

    void layoutRoom(double slot) {
      lead.layout(BoxConstraints(maxWidth: max(0, slot)), parentUsesSize: true);
      name.layout(
        BoxConstraints(maxWidth: max(0, slot - lead.size.width - _nameGap)),
        parentUsesSize: true,
      );
    }

    void place(RenderBox child, double x, double y) =>
        (child.parentData! as _HeaderParentData).offset = Offset(x, y);

    if (inline) {
      final tabsMax = fits
          ? w - 2 * (_gap + side)
          : min(width / 2, w - 2 * (_gap + actionsW));
      tabs.layout(
        BoxConstraints(maxWidth: max(0, tabsMax)),
        parentUsesSize: true,
      );
      layoutRoom((w - tabs.size.width) / 2 - _gap);
      final h = [
        lead,
        name,
        tabs,
        actions,
      ].map((c) => c.size.height).reduce(max);
      double mid(RenderBox c) => 6 + (h - c.size.height) / 2;
      place(lead, _pad, mid(lead));
      place(name, _pad + lead.size.width + _nameGap, mid(name));
      place(tabs, (width - tabs.size.width) / 2, mid(tabs));
      place(actions, width - _pad - actionsW, mid(actions));
      size = constraints.constrain(Size(width, 6 + h + 4));
    } else {
      layoutRoom(w - 8 - actionsW);
      tabs.layout(BoxConstraints(maxWidth: max(0, w)), parentUsesSize: true);
      final h = [lead, name, actions].map((c) => c.size.height).reduce(max);
      double mid(RenderBox c) => 6 + (h - c.size.height) / 2;
      place(lead, _pad, mid(lead));
      place(name, _pad + lead.size.width + _nameGap, mid(name));
      place(actions, width - _pad - actionsW, mid(actions));
      place(tabs, (width - tabs.size.width) / 2, 6 + h + 6);
      size = constraints.constrain(
        Size(width, 6 + h + 6 + tabs.size.height + 2),
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in _shown) {
      context.paintChild(
        child,
        (child.parentData! as _HeaderParentData).offset + offset,
      );
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in _shown.reversed) {
      final offset = (child.parentData! as _HeaderParentData).offset;
      final hit = result.addWithPaintOffset(
        offset: offset,
        position: position,
        hitTest: (result, p) => child.hitTest(result, position: p),
      );
      if (hit) return true;
    }
    return false;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) =>
      _shown.forEach(visitor);
}

class _ProfileButton extends StatelessWidget {
  const _ProfileButton({required this.onPressed, required this.child});

  final VoidCallback? onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Profile settings',
    child: Semantics(
      button: true,
      label: 'Profile settings',
      child: InkWell(
        key: const Key('profile-button'),
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: Padding(padding: const EdgeInsets.all(5), child: child),
      ),
    ),
  );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
    child: Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        letterSpacing: 1.6,
        color: context.tokens.color(Tk.onSurface).withValues(alpha: .5),
      ),
    ),
  );
}
