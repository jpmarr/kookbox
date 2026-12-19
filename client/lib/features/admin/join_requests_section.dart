import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/api.dart';
import '../room/join_requests.dart';

class JoinRequestsSection extends ConsumerStatefulWidget {
  const JoinRequestsSection({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<JoinRequestsSection> createState() =>
      _JoinRequestsSectionState();
}

class _JoinRequestsSectionState extends ConsumerState<JoinRequestsSection> {
  late final JoinRequestsPoller _poller;

  @override
  void initState() {
    super.initState();
    final api = ref.read(apiProvider);
    final room = widget.roomId;
    _poller = JoinRequestsPoller(() => api.joinRequests(room))..open = true;
  }

  @override
  void dispose() {
    _poller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => JoinRequestsSheet(
    key: const Key('admin-join-requests'),
    roomId: widget.roomId,
    poller: _poller,
    title: false,
  );
}
