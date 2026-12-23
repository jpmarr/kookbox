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
    required this.tabs,
    required this.menu,
    this.listen,
    this.name,
    this.avatar,
    this.userId,
    this.onProfile,
  });

  final TabBarData tabs;
  final Widget? listen;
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
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?listen,
        menu,
        if (name != null)
          _ProfileButton(
            onPressed: onProfile,
            child: AvatarBadge(
              userId: userId,
              avatar: avatar,
              name: name!,
              size: 34,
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
        children: [
          lead,
          KeyedSubtree(
            key: const Key('view-tabs'),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: context.skin.tabBar(context, tabs),
            ),
          ),
          actions,
          ExcludeFocus(
            child: context.skin.tabBar(
              context,
              TabBarData(tabs: tabs.tabs, selected: widest, onSelect: (_) {}),
            ),
          ),
        ],
      ),
    );
  }
}

/// Children: lead, tabs, actions, then an unpainted probe — the tab bar at
/// its widest selection — that decides whether the tabs fit inline.
class _HeaderLayout extends MultiChildRenderObjectWidget {
  const _HeaderLayout({required this.short, required super.children});

  final bool short;

  @override
  MultiChildRenderObjectElement createElement() => _HeaderLayoutElement(this);

  @override
  _RenderHeader createRenderObject(BuildContext context) =>
      _RenderHeader(short);

  @override
  void updateRenderObject(BuildContext context, _RenderHeader render) =>
      render.short = short;
}

class _HeaderLayoutElement extends MultiChildRenderObjectElement {
  _HeaderLayoutElement(super.widget);

  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) =>
      children.take(3).forEach(visitor);
}

class _HeaderParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderHeader extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _HeaderParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _HeaderParentData> {
  _RenderHeader(this._short);

  static const _pad = 12.0, _gap = 12.0, _tight = 8.0, _minScale = .8;

  bool _short;
  set short(bool v) {
    if (v == _short) return;
    _short = v;
    markNeedsLayout();
  }

  List<RenderBox> get _shown => getChildrenAsList().take(3).toList();

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _HeaderParentData) {
      child.parentData = _HeaderParentData();
    }
  }

  @override
  void performLayout() {
    final [lead, tabs, actions, probe] = getChildrenAsList();
    final width = constraints.maxWidth;
    Size measure(RenderBox child) {
      child.layout(const BoxConstraints(), parentUsesSize: true);
      return child.size;
    }

    final probeW = measure(probe).width;
    final actionsW = measure(actions).width;
    final leadW = measure(lead).width;
    final side = max(actionsW, leadW);
    final centred = probeW + 2 * (_pad + _gap + side) <= width;
    final between = width - leadW - actionsW - 4 * _tight;
    final squeezed = !centred && between >= probeW * _minScale;
    final short = _short && width >= headerShortMinWidth;
    final pad = squeezed ? _tight : _pad;
    final w = width - 2 * pad;

    void place(RenderBox child, double x, double y) =>
        (child.parentData! as _HeaderParentData).offset = Offset(x, y);

    if (centred || squeezed || short) {
      final tabsMax = centred
          ? w - 2 * (_gap + side)
          : squeezed
          ? between
          : min(width / 2, w - 2 * (_gap + actionsW));
      tabs.layout(
        BoxConstraints(maxWidth: max(0, tabsMax)),
        parentUsesSize: true,
      );
      lead.layout(
        BoxConstraints(
          maxWidth: centred || squeezed
              ? leadW
              : max(0, (w - tabs.size.width) / 2 - _gap),
        ),
        parentUsesSize: true,
      );
      final h = [lead, tabs, actions].map((c) => c.size.height).reduce(max);
      double mid(RenderBox c) => 6 + (h - c.size.height) / 2;
      final tabsX = squeezed
          ? pad + leadW + _tight + (between - tabs.size.width) / 2
          : (width - tabs.size.width) / 2;
      place(lead, pad, mid(lead));
      place(tabs, tabsX, mid(tabs));
      place(actions, width - pad - actionsW, mid(actions));
      size = constraints.constrain(Size(width, 6 + h + 4));
    } else {
      lead.layout(
        BoxConstraints(maxWidth: max(0, w - 8 - actionsW)),
        parentUsesSize: true,
      );
      tabs.layout(BoxConstraints(maxWidth: max(0, w)), parentUsesSize: true);
      final h = [lead, actions].map((c) => c.size.height).reduce(max);
      double mid(RenderBox c) => 6 + (h - c.size.height) / 2;
      place(lead, pad, mid(lead));
      place(actions, width - pad - actionsW, mid(actions));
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
        child: Padding(padding: const EdgeInsets.all(3), child: child),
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
