import 'package:flutter/material.dart';

import 'civic_image.dart';

/// Full-screen pinch-to-zoom viewer for inspecting issue & proof-of-fix photos.
class PhotoViewerScreen extends StatelessWidget {
  final String pathOrUrl;
  final String title;

  const PhotoViewerScreen({
    super.key,
    required this.pathOrUrl,
    this.title = 'Photo Preview',
  });

  static void open(BuildContext context, String pathOrUrl, {String title = 'Photo Preview'}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotoViewerScreen(pathOrUrl: pathOrUrl, title: title),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(title),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.8,
          maxScale: 5.0,
          child: CivicImage(
            pathOrUrl: pathOrUrl,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}
