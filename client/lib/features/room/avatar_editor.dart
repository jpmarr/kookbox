import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../motion/motion_scope.dart';
import '../../platform/browser.dart';
import '../../skin/skin_scope.dart';
import '../../state/providers.dart';
import '../../theme/core_tokens.dart';
import '../../theme/tokens.dart';
import '../../ui/avatar.dart';
import '../../ui/picture_crop.dart';

enum AvatarTab { picture, icon }

class AvatarEdit {
  const AvatarEdit({
    this.icon,
    this.crop,
    this.removePicture = false,
    this.pending = false,
  });

  final Avatar? icon;
  final (ui.Image, PictureCrop)? crop;
  final bool removePicture;
  final bool pending;
}

class AvatarEditor extends ConsumerStatefulWidget {
  const AvatarEditor({
    super.key,
    required this.userId,
    required this.name,
    required this.current,
    required this.onChanged,
    this.desktop,
  });

  final String? userId;
  final String name;
  final String? current;
  final ValueChanged<AvatarEdit> onChanged;

  final bool? desktop;

  @override
  ConsumerState<AvatarEditor> createState() => _AvatarEditorState();
}

class _AvatarEditorState extends ConsumerState<AvatarEditor> {
  late final Avatar? _wasIcon = Avatar.parse(widget.current);
  late final Avatar _shownIcon = _wasIcon ?? Avatar.random();
  late final bool _hadPicture = Avatar.pictureHash(widget.current) != null;
  late Avatar? _icon = _wasIcon;
  var _tab = AvatarTab.picture;
  ui.Image? _image;
  PictureCrop? _crop;
  var _remove = false;
  var _dragging = false;
  var _loading = false;
  var _generation = 0;
  String? _error;
  final _subs = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    final browser = ref.read(browserProvider);
    _subs
      ..add(browser.fileDrops.listen(_use, onError: (_) => _fail(_unreadable)))
      ..add(browser.fileDragging.listen((d) => setState(() => _dragging = d)));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _image?.dispose();
    super.dispose();
  }

  static const _unreadable =
      "That file isn't an image this browser can open. Try a JPG or PNG.";

  void _fail(String message) {
    if (mounted) setState(() => _error = message);
  }

  void _report() => widget.onChanged(
    AvatarEdit(
      icon: _icon == _wasIcon ? null : _icon,
      crop: _image == null ? null : (_image!, _crop!),
      removePicture: _remove && _image == null,
      pending: _loading,
    ),
  );

  Future<void> _pick({required bool camera}) async {
    final file = await ref.read(browserProvider).pickImage(camera: camera);
    if (file != null) await _use(file);
  }

  Future<void> _use(PickedFile file) async {
    if (file.size > maxPictureBytes) {
      return _fail('${file.name} is over 10 MB. Try a smaller image.');
    }
    final generation = ++_generation;
    setState(() {
      _tab = AvatarTab.picture;
      _loading = true;
      _error = null;
    });
    _report();
    final ui.Image image;
    try {
      image = await decodePicture(file.bytes);
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() => _loading = false);
      _report();
      return _fail(_unreadable);
    }
    if (!mounted || generation != _generation) return image.dispose();
    setState(() {
      _image?.dispose();
      _image = image;
      _crop = PictureCrop.cover(
        Size(image.width.toDouble(), image.height.toDouble()),
      );
      _loading = false;
    });
    _report();
  }

  void _discard() {
    setState(() {
      _image?.dispose();
      _image = null;
      _crop = null;
    });
    _report();
  }

  bool get _desktop =>
      widget.desktop ??
      switch (defaultTargetPlatform) {
        TargetPlatform.macOS ||
        TargetPlatform.windows ||
        TargetPlatform.linux => true,
        _ => false,
      };

  String? get _shownKey => _remove ? _icon?.key : widget.current;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<AvatarTab>(
          key: const Key('avatar-tab'),
          segments: const [
            ButtonSegment(
              value: AvatarTab.picture,
              label: Text('Picture'),
              icon: Icon(Icons.photo_camera_outlined),
            ),
            ButtonSegment(
              value: AvatarTab.icon,
              label: Text('Icon'),
              icon: Icon(Icons.music_note),
            ),
          ],
          selected: {_tab},
          onSelectionChanged: (s) => setState(() => _tab = s.first),
        ),
        const SizedBox(height: 16),
        if (_tab == AvatarTab.picture) ..._pictureTab(t) else ..._iconTab(),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              key: const Key('avatar-error'),
              style: TextStyle(color: t.color(Tk.danger)),
            ),
          ),
      ],
    );
  }

  List<Widget> _pictureTab(ThemeTokens t) {
    final image = _image, crop = _crop;
    if (image != null && crop != null) {
      return [
        Center(
          child: PictureCropper(
            image: image,
            crop: crop,
            onChanged: (c) {
              setState(() => _crop = c);
              _report();
            },
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            const Icon(Icons.zoom_out, size: 20),
            Expanded(
              child: Slider(
                key: const Key('avatar-zoom'),
                min: 1,
                max: maxPictureZoom,
                value: crop.zoom,
                label: 'Zoom',
                onChanged: (z) {
                  setState(() => _crop = crop.zoomTo(z, 196));
                  _report();
                },
              ),
            ),
            const Icon(Icons.zoom_in, size: 20),
          ],
        ),
        Text(
          'Drag to move · pinch, scroll or slide to zoom',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('avatar-change'),
              onPressed: () => _pick(camera: false),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Change'),
            ),
            TextButton(
              key: const Key('avatar-discard'),
              onPressed: _discard,
              child: const Text('Discard'),
            ),
          ],
        ),
        if (_desktop) ...[const SizedBox(height: 12), _dropZone(t)],
      ];
    }
    return [
      Row(
        children: [
          _loading
              ? const SizedBox.square(
                  dimension: 120,
                  child: Center(child: CircularProgressIndicator()),
                )
              : AvatarBadge(
                  userId: widget.userId,
                  avatar: _shownKey,
                  name: widget.name,
                  size: 120,
                ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.tonalIcon(
                  key: const Key('avatar-camera'),
                  onPressed: () => _pick(camera: true),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Take a photo'),
                ),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  key: const Key('avatar-choose'),
                  onPressed: () => _pick(camera: false),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Choose a photo'),
                ),
                if (_hadPicture) ...[
                  const SizedBox(height: 4),
                  TextButton(
                    key: const Key('avatar-remove'),
                    style: TextButton.styleFrom(
                      foregroundColor: _remove ? null : t.color(Tk.danger),
                    ),
                    onPressed: () {
                      setState(() => _remove = !_remove);
                      _report();
                    },
                    child: Text(_remove ? 'Keep picture' : 'Remove picture'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      if (_desktop) ...[const SizedBox(height: 16), _dropZone(t)],
    ];
  }

  Widget _dropZone(ThemeTokens t) {
    final accent = t.color(Tk.accent);
    final on = t.color(Tk.onSurface);
    return AnimatedContainer(
      key: const Key('avatar-drop-zone'),
      duration: MotionScope.of(context).profile.toggle,
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: _dragging
            ? accent.withValues(alpha: .14)
            : on.withValues(alpha: .04),
        border: Border.all(
          color: _dragging ? accent : on.withValues(alpha: .28),
          width: 2,
        ),
      ),
      child: Column(
        children: [
          Text(
            _dragging ? 'Drop to use it' : 'Drop an image here',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          Text(
            'or paste it · JPG, PNG, WebP, GIF · up to 10 MB',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  List<Widget> _iconTab() => [
    if (_hadPicture && !_remove)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            AvatarBadge(
              userId: widget.userId,
              avatar: widget.current,
              name: widget.name,
              size: 48,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Icons.arrow_forward, size: 18),
            ),
            AvatarBadge(
              userId: widget.userId,
              avatar: (_icon ?? _shownIcon).key,
              name: widget.name,
              size: 48,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                "Your picture is in use. The icon shows when a picture can't load.",
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    AvatarPicker(
      value: _icon ?? _shownIcon,
      onChanged: (a) {
        setState(() => _icon = a);
        _report();
      },
    ),
  ];
}

Future<void> savePicture(
  AvatarEdit edit, {
  required Future<void> Function(Uint8List) upload,
  required Future<void> Function() remove,
}) async {
  if (edit.crop case (final image, final crop)) {
    await upload(await renderCrop(image, crop));
  } else if (edit.removePicture) {
    await remove();
  }
}
