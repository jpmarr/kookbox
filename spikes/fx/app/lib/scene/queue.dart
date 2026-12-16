import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'painters.dart';

class GelBox extends StatefulWidget {
  const GelBox({
    super.key,
    required this.time,
    required this.enabled,
    required this.tint,
    required this.child,
    this.radius = 18,
    this.onTap,
  });

  final ValueListenable<double> time;
  final bool enabled;
  final Color tint;
  final double radius;
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<GelBox> createState() => _GelBoxState();
}

class _GelBoxState extends State<GelBox> {
  final ui.FragmentShader _shader = Shaders.gel.fragmentShader();

  @override
  void dispose() {
    _shader.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final box = CustomPaint(
      painter: GelPainter(
        time: widget.time,
        shader: widget.enabled ? _shader : null,
        tint: widget.tint,
        radius: widget.radius,
      ),
      child: widget.child,
    );
    return widget.onTap == null ? box : GestureDetector(onTap: widget.onTap, child: box);
  }
}

const _titles = [
  ('Blue Monday', 'New Order'),
  ('Teardrop', 'Massive Attack'),
  ('Windowlicker', 'Aphex Twin'),
  ('Hey Ya!', 'OutKast'),
  ('Digital Love', 'Daft Punk'),
  ('Paper Planes', 'M.I.A.'),
  ('Unfinished Sympathy', 'Massive Attack'),
  ('Kids', 'MGMT'),
];

const _avatarColors = [Color(0xFFFF8A65), Color(0xFF4DD0E1), Color(0xFFAED581), Color(0xFFBA68C8)];

class QueueList extends StatelessWidget {
  const QueueList({super.key, required this.controller});

  final ScrollController controller;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: controller,
      itemCount: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemBuilder: (context, i) => _QueueTile(index: i),
    );
  }
}

class _QueueTile extends StatelessWidget {
  const _QueueTile({required this.index});

  final int index;

  @override
  Widget build(BuildContext context) {
    final (title, artist) = _titles[index % _titles.length];
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0x33FFFFFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x44FFFFFF)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _avatarColors[index % _avatarColors.length],
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 4, offset: Offset(0, 2))],
            ),
            alignment: Alignment.center,
            child: Text(String.fromCharCode(65 + index % 26), style: const TextStyle(color: Colors.white)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${index + 1}. $title', style: const TextStyle(color: Colors.white, fontSize: 15)),
                Text(artist, style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12)),
              ],
            ),
          ),
          if (index % 3 == 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF176),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text('for Sam!', style: TextStyle(fontSize: 11, color: Colors.black87)),
            ),
        ],
      ),
    );
  }
}
