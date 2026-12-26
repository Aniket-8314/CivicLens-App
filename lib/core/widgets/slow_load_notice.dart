import 'dart:async';

import 'package:flutter/material.dart';

/// Shows a normal spinner immediately, then gently adds a friendly
/// "Waking up server..." message if loading takes longer than [delay]
/// (ideal for free-tier cloud cold starts).
class SlowLoadNotice extends StatefulWidget {
  final String message;
  final Duration delay;

  const SlowLoadNotice({
    super.key,
    this.message = 'Waking up server… almost ready.',
    this.delay = const Duration(seconds: 4),
  });

  @override
  State<SlowLoadNotice> createState() => _SlowLoadNoticeState();
}

class _SlowLoadNoticeState extends State<SlowLoadNotice> {
  Timer? _timer;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        if (_slow) ...[
          const SizedBox(height: 14),
          Text(
            widget.message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ],
    );
  }
}
