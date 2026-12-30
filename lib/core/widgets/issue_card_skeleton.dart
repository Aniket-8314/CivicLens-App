import 'package:flutter/material.dart';

/// Pure-Flutter pulsing skeleton card shown while the Feed loads for the very
/// first time (zero external packages, smooth perceived speed).
class IssueCardSkeletonList extends StatefulWidget {
  final int count;
  const IssueCardSkeletonList({super.key, this.count = 4});

  @override
  State<IssueCardSkeletonList> createState() => _IssueCardSkeletonListState();
}

class _IssueCardSkeletonListState extends State<IssueCardSkeletonList>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final hiColor = isDark ? const Color(0xFF475569) : const Color(0xFFF1F5F9);

    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) {
        final color = Color.lerp(baseColor, hiColor, _controller.value)!;
        return Column(
          children: List.generate(
            widget.count,
            (_) => Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _Box(width: 66, height: 22, color: color, radius: 20),
                        const SizedBox(width: 8),
                        _Box(width: 78, height: 22, color: color, radius: 20),
                        const Spacer(),
                        _Box(width: 34, height: 18, color: color, radius: 6),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _Box(width: double.infinity, height: 18, color: color),
                    const SizedBox(height: 8),
                    _Box(width: 220, height: 14, color: color),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        _Box(width: 90, height: 12, color: color),
                        const Spacer(),
                        _Box(width: 58, height: 26, color: color, radius: 20),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Box extends StatelessWidget {
  final double width;
  final double height;
  final Color color;
  final double radius;

  const _Box({
    required this.width,
    required this.height,
    required this.color,
    this.radius = 8,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
