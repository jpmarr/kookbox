import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/api.dart';
import '../../state/providers.dart';
import '../display/pairing_screen.dart';

final _codePattern = RegExp(r'^[0-9A-Za-z]{8}$');

String normalisePairCode(String input) =>
    input.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

enum _Stage { enter, checking, ready, approving, done, failed }

class PairPage extends ConsumerStatefulWidget {
  const PairPage({super.key});

  @override
  ConsumerState<PairPage> createState() => _PairPageState();
}

class _PairPageState extends ConsumerState<PairPage> {
  final _input = TextEditingController();
  _Stage _stage = _Stage.enter;
  String? _code;
  String? _room;
  String? _pairedRoom;
  String? _error;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    final code = ref.read(pairCodeProvider);
    if (code != null && code.isNotEmpty) _preview(code);
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  List<RoomAccess> get _rooms => [
    for (final r in ref.read(sessionProvider).rooms)
      if (r.permissions.contains('invite') && r.canGrantListener) r,
  ];

  void _restart(String? code) {
    _gen++;
    setState(() {
      _stage = _Stage.enter;
      _code = null;
      _room = null;
      _pairedRoom = null;
      _error = null;
    });
    if (code != null && code.isNotEmpty) _preview(code);
  }

  Future<void> _preview(String raw) async {
    final gen = ++_gen;
    final code = normalisePairCode(raw);
    if (!_codePattern.hasMatch(code)) {
      setState(() => _error = 'That code should be 8 letters and digits.');
      return;
    }
    setState(() {
      _stage = _Stage.checking;
      _code = code;
      _error = null;
    });
    try {
      await ref.read(apiProvider).previewPairing(code);
      if (!mounted || gen != _gen) return;
      final rooms = _rooms;
      setState(() {
        _stage = _Stage.ready;
        _room = rooms.length == 1 ? rooms.single.slug : null;
      });
    } on ApiError catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _stage = _Stage.failed;
        _error = e.status == 410 || e.status == 404
            ? 'This pairing code has expired. The screen shows a new one.'
            : e.message;
      });
    } catch (e) {
      if (mounted && gen == _gen) {
        setState(() {
          _stage = _Stage.failed;
          _error = 'Checking the code failed: $e';
        });
      }
    }
  }

  Future<void> _approve() async {
    final gen = _gen;
    final code = _code;
    final room = _room;
    if (code == null || room == null) return;
    setState(() {
      _stage = _Stage.approving;
      _error = null;
    });
    try {
      await ref.read(apiProvider).approvePairing(code, room);
      if (mounted && gen == _gen) {
        setState(() {
          _stage = _Stage.done;
          _pairedRoom = room;
        });
      }
    } on ApiError catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _stage = e.status == 410 ? _Stage.failed : _Stage.ready;
        _error = e.status == 410
            ? 'This pairing code has expired. The screen shows a new one.'
            : e.message;
      });
    } catch (e) {
      if (mounted && gen == _gen) {
        setState(() {
          _stage = _Stage.ready;
          _error = 'Approving failed: $e';
        });
      }
    }
  }

  String _roomName(String slug) {
    final r = ref.read(sessionProvider).room(slug);
    return r == null || r.name.isEmpty ? slug : r.name;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    ref.listen(pairCodeProvider, (_, next) => _restart(next));
    final rooms = _rooms;
    final error = _error == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              key: const Key('pair-error'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          );
    final body = switch (_stage) {
      _Stage.enter => [
        const Text('Enter the code shown on the screen.'),
        TextField(
          key: const Key('pair-input'),
          controller: _input,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Pairing code'),
          onSubmitted: _preview,
        ),
        ?error,
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () => _preview(_input.text),
          child: const Text('Continue'),
        ),
      ],
      _Stage.checking => [const CircularProgressIndicator()],
      _Stage.failed => [
        ?error,
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => setState(() {
            _stage = _Stage.enter;
            _error = null;
          }),
          child: const Text('Enter a code'),
        ),
      ],
      _Stage.done => [
        Text(
          'Approved. Check the screen — it may ask to confirm before it '
          'switches.',
          key: const Key('pair-done'),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () =>
              context.go('/room/${Uri.encodeComponent(_pairedRoom!)}'),
          child: const Text('Back to the room'),
        ),
      ],
      _Stage.ready || _Stage.approving =>
        rooms.isEmpty
            ? [
                const Text(
                  'You need to be allowed to invite people to a room '
                  'before you can add a display to it.',
                  key: Key('pair-no-rooms'),
                  textAlign: TextAlign.center,
                ),
              ]
            : [
                Text('Screen code ${formatPairCode(_code!)}'),
                if (rooms.length > 1) ...[
                  const SizedBox(height: 12),
                  DropdownMenu<String>(
                    key: const Key('pair-room'),
                    label: const Text('Room'),
                    initialSelection: _room,
                    enabled: _stage != _Stage.approving,
                    onSelected: (r) => setState(() => _room = r),
                    dropdownMenuEntries: [
                      for (final r in rooms)
                        DropdownMenuEntry(
                          value: r.slug,
                          label: r.name.isEmpty ? r.slug : r.name,
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                if (_room != null)
                  Text(
                    'Make this screen a display for ${_roomName(_room!)}?',
                    key: const Key('pair-question'),
                    textAlign: TextAlign.center,
                    style: text.titleMedium,
                  ),
                ?error,
                const SizedBox(height: 12),
                FilledButton(
                  key: const Key('pair-approve'),
                  onPressed: _room == null || _stage == _Stage.approving
                      ? null
                      : _approve,
                  child: const Text('Make it a display'),
                ),
              ],
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Add a display')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(mainAxisSize: MainAxisSize.min, children: body),
            ),
          ),
        ),
      ),
    );
  }
}
