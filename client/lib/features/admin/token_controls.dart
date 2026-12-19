import 'package:material_ui/material_ui.dart';

import '../../skin/skin.dart';
import '../../skin/skin_scope.dart';
import '../../theme/contrast.dart';
import '../../theme/core_tokens.dart';
import '../../theme/tokens.dart';
import 'admin_ui.dart';
import 'color_picker.dart';
import 'sound_choice.dart';

const _swatchRim = Color(
  0x66FFFFFF,
); // style-guard: fixed chrome over any picked colour
const _swatchShadow = Color(
  0x66000000,
); // style-guard: fixed chrome over any picked colour

/// Null resets the token to what it inherits.
typedef TokenChanged = void Function(String key, Object? json);

const _groups = [
  ('Mode', ['brightness']),
  ('Palette', ['color.', 'art.']),
  ('Shape & gel', ['radius.', 'space.', 'elevation', 'rule.', 'gel.']),
  ('Background shader', ['bg.']),
  ('Avatars', ['avatar.']),
  ('Sound', ['sound.']),
];

String tokenGroup(String key) {
  for (final (name, prefixes) in _groups) {
    if (prefixes.any(key.startsWith)) return name;
  }
  return 'Other';
}

List<(String, List<TokenSpec>)> groupedSpecs(Skin skin) {
  final out = <String, List<TokenSpec>>{
    for (final (name, _) in _groups) name: [],
    'Other': [],
  };
  for (final s in skin.schema.specs.values) {
    out[tokenGroup(s.key)]!.add(s);
  }
  return [
    for (final MapEntry(:key, :value) in out.entries)
      if (value.isNotEmpty) (key, value),
  ];
}

Object? tokenJson(Object value) =>
    value is Color ? formatHexColor(value) : value;

class TokenEditor extends StatelessWidget {
  const TokenEditor({
    super.key,
    required this.skin,
    required this.tokens,
    required this.overridden,
    required this.onChanged,
    this.errors = const {},
    this.failures = const [],
    this.enabled = true,
    this.groups,
    this.onInvalid,
  });

  final Skin skin;
  final ThemeTokens tokens;
  final Set<String> overridden;
  final TokenChanged onChanged;
  final Map<String, String> errors;
  final List<ContrastResult> failures;
  final bool enabled;

  /// Only these groups, when set.
  final Set<String>? groups;

  /// Told when a typed value can't be used yet, and when it can again.
  final void Function(String key, bool invalid)? onInvalid;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (name, specs) in groupedSpecs(skin))
        if (groups == null || groups!.contains(name))
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AdminPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionTitle(
                    name,
                    trailing: _Count(
                      specs.length,
                      specs.where((s) => overridden.contains(s.key)).length,
                    ),
                  ),
                  for (final s in specs)
                    TokenRow(
                      key: Key('token-${s.key}'),
                      spec: s,
                      value: tokens[s.key]!,
                      overridden: overridden.contains(s.key),
                      enabled: enabled,
                      error: errors[s.key],
                      failures: [
                        for (final f in failures)
                          if (f.pair.keys.contains(s.key)) f,
                      ],
                      tokens: tokens,
                      onChanged: (v) => onChanged(s.key, v),
                      onInvalid: onInvalid == null
                          ? null
                          : (bad) => onInvalid!(s.key, bad),
                    ),
                ],
              ),
            ),
          ),
    ],
  );
}

class _Count extends StatelessWidget {
  const _Count(this.total, this.changed);

  final int total, changed;

  @override
  Widget build(BuildContext context) => Text(
    changed == 0 ? '$total' : '$total · $changed changed',
    style: TextStyle(
      fontSize: 12,
      color: context.tokens.color(Tk.onSurface).withValues(alpha: .6),
    ),
  );
}

class TokenRow extends StatelessWidget {
  const TokenRow({
    super.key,
    required this.spec,
    required this.value,
    required this.overridden,
    required this.onChanged,
    required this.tokens,
    this.enabled = true,
    this.error,
    this.failures = const [],
    this.onInvalid,
  });

  final TokenSpec spec;
  final Object value;
  final bool overridden, enabled;
  final ValueChanged<Object?> onChanged;
  final ThemeTokens tokens;
  final String? error;
  final List<ContrastResult> failures;
  final ValueChanged<bool>? onInvalid;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => _row(
      context,
      stacked: box.maxWidth < 440 && (value is double || value is String),
    ),
  );

  Widget _row(BuildContext context, {required bool stacked}) {
    final t = context.tokens;
    final ink = t.color(Tk.onSurface);
    final accent = t.color(Tk.accent);
    final problem = t.color(Tk.danger);
    final notes = [?error, for (final f in failures) '$f'];
    final suggestion = failures.isEmpty || spec.type != TokenType.color
        ? null
        : suggestPassing(failures.first.pair, failures.first.tokens, spec.key);
    return Container(
      margin: const EdgeInsets.only(top: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: overridden ? ink.withValues(alpha: .05) : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          SizedBox(width: 34, child: _lead(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        tokenLabel(spec.key),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (overridden)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
                Text(
                  spec.key,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: ink.withValues(alpha: .5),
                  ),
                ),
                for (final n in notes)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '⚠ $n',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color.lerp(problem, ink, .3),
                      ),
                    ),
                  ),
                if (suggestion != null && enabled)
                  TextButton(
                    key: Key('suggest-${spec.key}'),
                    style: TextButton.styleFrom(
                      foregroundColor: ink,
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => onChanged(formatHexColor(suggestion)),
                    child: Text('Try ${formatHexColor(suggestion)}'),
                  ),
                if (stacked) _control(context, fill: true),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (!stacked) _control(context),
          IconButton(
            key: Key('reset-${spec.key}'),
            tooltip: 'Reset',
            visualDensity: VisualDensity.compact,
            onPressed: overridden && enabled ? () => onChanged(null) : null,
            icon: Icon(
              Icons.restart_alt,
              size: 18,
              color: overridden ? accent : ink.withValues(alpha: .3),
            ),
          ),
        ],
      ),
    );
  }

  Widget _lead(BuildContext context) {
    final v = value;
    if (v is Color) {
      return Semantics(
        button: true,
        label: 'Pick ${tokenLabel(spec.key)}',
        child: GestureDetector(
          key: Key('swatch-${spec.key}'),
          onTap: enabled
              ? () async {
                  final picked = await pickColor(
                    context,
                    v,
                    tokenLabel(spec.key),
                  );
                  if (picked != null) onChanged(formatHexColor(picked));
                }
              : null,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: v,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: _swatchRim, width: 1.5),
              boxShadow: const [BoxShadow(color: _swatchShadow, blurRadius: 6)],
            ),
          ),
        ),
      );
    }
    if (spec.key.startsWith('sound.')) {
      return const Icon(Icons.notifications_active_outlined, size: 18);
    }
    return Icon(switch (spec.type) {
      TokenType.number => Icons.tune,
      TokenType.flag => Icons.toggle_on_outlined,
      _ => Icons.list,
    }, size: 18);
  }

  Widget _control(BuildContext context, {bool fill = false}) => switch (value) {
    final Color c => _HexField(
      key: Key('hex-${spec.key}'),
      value: formatHexColor(c),
      enabled: enabled,
      onChanged: onChanged,
      onInvalid: onInvalid,
    ),
    final double n => SizedBox(
      width: fill ? double.infinity : 210,
      child: Row(
        children: [
          Expanded(
            child: Slider(
              key: Key('slider-${spec.key}'),
              value: n.clamp(spec.min!, spec.max!),
              min: spec.min!,
              max: spec.max!,
              onChanged: enabled
                  ? (v) => onChanged(
                      double.parse(
                        v.toStringAsFixed(spec.max! - spec.min! > 4 ? 0 : 2),
                      ),
                    )
                  : null,
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              n == n.roundToDouble() && spec.max! - spec.min! > 4
                  ? n.toStringAsFixed(0)
                  : n.toStringAsFixed(2),
              textAlign: TextAlign.end,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ],
      ),
    ),
    final bool b => Switch(
      key: Key('switch-${spec.key}'),
      value: b,
      onChanged: enabled ? onChanged : null,
    ),
    final String s when spec.choices.contains(soundOff) => SoundChoice(
      key: Key('choice-${spec.key}'),
      tokenKey: spec.key,
      value: s,
      choices: spec.choices,
      volume: tokens[Tk.soundVolume] as double? ?? 1,
      fill: fill,
      onChanged: enabled ? onChanged : null,
    ),
    final String s => SegmentedButton<String>(
      key: Key('choice-${spec.key}'),
      showSelectedIcon: false,
      segments: [
        for (final c in spec.choices) ButtonSegment(value: c, label: Text(c)),
      ],
      selected: {s},
      onSelectionChanged: enabled ? (v) => onChanged(v.single) : null,
    ),
    _ => const SizedBox.shrink(),
  };
}

class _HexField extends StatefulWidget {
  const _HexField({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.onInvalid,
  });

  final String value;
  final ValueChanged<Object?> onChanged;
  final bool enabled;
  final ValueChanged<bool>? onInvalid;

  @override
  State<_HexField> createState() => _HexFieldState();
}

class _HexFieldState extends State<_HexField> {
  late final _c = TextEditingController(text: widget.value);
  final _focus = FocusNode();
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _invalid) {
        _c.text = widget.value;
        _mark(false);
      }
    });
  }

  void _mark(bool invalid) {
    if (invalid == _invalid) return;
    setState(() => _invalid = invalid);
    widget.onInvalid?.call(invalid);
  }

  @override
  void didUpdateWidget(_HexField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _c.text != widget.value) _c.text = widget.value;
  }

  @override
  void dispose() {
    if (_invalid) {
      final report = widget.onInvalid;
      WidgetsBinding.instance.addPostFrameCallback((_) => report?.call(false));
    }
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit(String s) {
    final c = parseHexColor(s.trim());
    _mark(c == null);
    if (c != null) widget.onChanged(formatHexColor(c));
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 112,
    child: TextField(
      controller: _c,
      focusNode: _focus,
      enabled: widget.enabled,
      style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        border: const OutlineInputBorder(),
        errorText: _invalid ? '#RRGGBB' : null,
      ),
      onChanged: _commit,
      onSubmitted: (_) {
        _c.text = widget.value;
        _mark(false);
      },
    ),
  );
}
