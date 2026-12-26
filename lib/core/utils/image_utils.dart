import 'dart:io';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../config/app_config.dart';

/// Compresses an image to JPEG and strips EXIF metadata (camera/GPS privacy),
/// matching `frontend/src/utils/imageCompression.js`.
///
/// Offline Safety:
/// Stores the compressed copy inside the app's permanent `documents/draft_photos/`
/// directory instead of `/cache` so Android won't delete it before offline sync
/// or during an app update.
class ImageUtils {
  ImageUtils._();

  static Future<File> compressAndStripExif(
    File sourceFile, {
    int maxWidth = 1280,
    int maxHeight = 1280,
    int quality = 78,
    bool savePermanently = false,
  }) async {
    final targetDir = savePermanently
        ? Directory(p.join((await getApplicationDocumentsDirectory()).path, 'draft_photos'))
        : await getTemporaryDirectory();

    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final fileName = 'cl_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final targetPath = p.join(targetDir.path, fileName);

    final result = await FlutterImageCompress.compressAndGetFile(
      sourceFile.absolute.path,
      targetPath,
      minWidth: maxWidth,
      minHeight: maxHeight,
      quality: quality,
      format: CompressFormat.jpeg,
      keepExif: false, // Privacy: strips raw EXIF camera + GPS tags
    );

    final outputFile = result == null
        ? (savePermanently ? await sourceFile.copy(targetPath) : sourceFile)
        : File(result.path);

    // Client-side size guard matching backend MAX_IMAGE_BYTES (5 MB).
    final byteCount = await outputFile.length();
    if (byteCount > AppConfig.maxImageBytes) {
      final mb = (byteCount / (1024 * 1024)).toStringAsFixed(1);
      throw Exception('Image is too large ($mb MB). Please choose a smaller photo (max 5 MB).');
    }
    return outputFile;
  }
}
