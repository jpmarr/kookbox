import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/api.dart';

Future<void> showJoinSettings(BuildContext context, String roomId) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => JoinSettingsSheet(roomId: roomId),
    );

class JoinSettingsSheet extends ConsumerStatefulWidget {
  const JoinSettingsSheet({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<JoinSettingsSheet> createState() => _JoinSettingsSheetState();
}

class _JoinSettingsSheetState extends ConsumerState<JoinSettingsSheet> {
  JoinSettings? _settings;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await ref.read(apiProvider).joinSettings(widget.roomId);
      if (mounted) setState(() => _settings = s);
    } catch (e) {
      if (mounted) setState(() => _error = 'Loading the settings failed: $e');
    }
  }

  Future<void> _save(
    JoinSettings next, {
    JoinMode? mode,
    bool? approval,
  }) async {
    final before = _settings;
    setState(() {
      _settings = next;
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(apiProvider)
          .setJoinSettings(widget.roomId, mode: mode, approval: approval);
    } catch (e) {
      if (mounted) {
        setState(() {
          _settings = before;
          _error = 'Saving failed: $e';
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final s = _settings;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Join QR on the display', style: text.titleLarge),
            const SizedBox(height: 12),
            if (s == null && _error == null)
              const Center(child: CircularProgressIndicator())
            else if (s != null) ...[
              SegmentedButton<JoinMode>(
                key: const Key('join-mode'),
                segments: const [
                  ButtonSegment(
                    value: JoinMode.rotating,
                    icon: Icon(Icons.autorenew),
                    label: Text('Rotating'),
                  ),
                  ButtonSegment(
                    value: JoinMode.frozen,
                    icon: Icon(Icons.ac_unit),
                    label: Text('Frozen'),
                  ),
                  ButtonSegment(
                    value: JoinMode.hidden,
                    icon: Icon(Icons.visibility_off),
                    label: Text('Hidden'),
                  ),
                ],
                selected: {s.mode},
                onSelectionChanged: _saving
                    ? null
                    : (m) => _save(
                        JoinSettings(mode: m.single, approval: s.approval),
                        mode: m.single,
                      ),
              ),
              const SizedBox(height: 8),
              Text(switch (s.mode) {
                JoinMode.rotating =>
                  'The code changes every couple of minutes.',
                JoinMode.frozen => 'The code stays the same for up to a day.',
                JoinMode.hidden => 'The display shows no join code.',
              }, style: text.bodySmall),
              SwitchListTile(
                key: const Key('join-approval'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Approve new listeners'),
                subtitle: const Text(
                  'People who scan the display wait until someone lets them in.',
                ),
                value: s.approval,
                onChanged: _saving
                    ? null
                    : (v) => _save(
                        JoinSettings(mode: s.mode, approval: v),
                        approval: v,
                      ),
              ),
            ],
            if (_error != null)
              Text(
                _error!,
                key: const Key('join-settings-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    );
  }
}
