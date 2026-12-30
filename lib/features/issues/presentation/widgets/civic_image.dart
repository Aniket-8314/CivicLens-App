import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Displays either a local on-device photo (`Image.file`) in standalone mode
/// OR a remote `http(s)://` image (`CachedNetworkImage`) in FastAPI mode.
class CivicImage extends StatelessWidget {
  final String pathOrUrl;
  final BoxFit fit;
  final double? height;
  final double? width;

  /// Optional decode target to keep scrolling smooth & cut RAM usage on feeds.
  final int? memCacheWidth;

  const CivicImage({
    super.key,
    required this.pathOrUrl,
    this.fit = BoxFit.cover,
    this.height,
    this.width,
    this.memCacheWidth = 900,
  });

  bool get _isRemote =>
      pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://');

  @override
  Widget build(BuildContext context) {
    if (_isRemote) {
      return CachedNetworkImage(
        imageUrl: pathOrUrl,
        fit: fit,
        height: height,
        width: width,
        memCacheWidth: memCacheWidth,
        fadeInDuration: const Duration(milliseconds: 180),
        placeholder: (_, __) => Container(
          height: height,
          width: width,
          color: Colors.grey.withValues(alpha: 0.12),
          child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
        errorWidget: (_, __, ___) => Container(
          height: height,
          width: width,
          color: Colors.grey.withValues(alpha: 0.12),
          child: const Icon(Icons.broken_image_outlined, size: 32),
        ),
      );
    }

    final file = File(pathOrUrl);
    if (!file.existsSync()) {
      return Container(
        height: height,
        width: width,
        color: Colors.grey.withValues(alpha: 0.12),
        child: const Icon(Icons.broken_image_outlined, size: 32),
      );
    }

    return Image.file(
      file,
      fit: fit,
      height: height,
      width: width,
    );
  }
}
