import 'package:flutter/material.dart';

import 'civic_image.dart';

/// Interactive swipeable Before / After photo comparison slider.
/// Great for verifying municipal proof-of-fix photos on mobile!
class BeforeAfterSlider extends StatefulWidget {
  final String beforeUrl;
  final String afterUrl;

  const BeforeAfterSlider({
    super.key,
    required this.beforeUrl,
    required this.afterUrl,
  });

  @override
  State<BeforeAfterSlider> createState() => _BeforeAfterSliderState();
}

class _BeforeAfterSliderState extends State<BeforeAfterSlider> {
  double _split = 0.5;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 220,
            width: double.infinity,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final splitX = constraints.maxWidth * _split;
                return GestureDetector(
                  onHorizontalDragUpdate: (details) {
                    setState(() {
                      _split = (details.localPosition.dx / constraints.maxWidth)
                          .clamp(0.05, 0.95);
                    });
                  },
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Bottom layer: AFTER (proof of fix)
                      CivicImage(
                        pathOrUrl: widget.afterUrl,
                        fit: BoxFit.cover,
                      ),
                      // Top clipped layer: BEFORE (reported photo)
                      ClipRect(
                        clipper: _LeftClipper(splitX),
                        child: CivicImage(
                          pathOrUrl: widget.beforeUrl,
                          fit: BoxFit.cover,
                        ),
                      ),
                      // Divider handle
                      Positioned(
                        left: splitX - 1.5,
                        top: 0,
                        bottom: 0,
                        child: Container(width: 3, color: Colors.white),
                      ),
                      const Positioned(
                        left: 10,
                        top: 10,
                        child: _Tag(label: 'BEFORE', color: Colors.black54),
                      ),
                      const Positioned(
                        right: 10,
                        top: 10,
                        child: _Tag(label: 'AFTER', color: Color(0xCC10B981)),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        Slider(
          value: _split,
          min: 0.05,
          max: 0.95,
          onChanged: (v) => setState(() => _split = v),
        ),
      ],
    );
  }
}

class _LeftClipper extends CustomClipper<Rect> {
  final double width;
  _LeftClipper(this.width);

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, width, size.height);

  @override
  bool shouldReclip(covariant _LeftClipper oldClipper) => oldClipper.width != width;
}

class _Tag extends StatelessWidget {
  final String label;
  final Color color;
  const _Tag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}
