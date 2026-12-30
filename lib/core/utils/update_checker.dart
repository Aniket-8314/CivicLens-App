import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';

class UpdateInfo {
  final String latestVersion;
  final String releaseNotes;
  final String downloadUrl;

  const UpdateInfo({
    required this.latestVersion,
    required this.releaseNotes,
    required this.downloadUrl,
  });
}

/// Free in-app update checker powered by GitHub Releases.
///
/// Enable by passing `--dart-define=UPDATE_REPO=owner/repo` (or adding
/// `"UPDATE_REPO": "owner/repo"` inside your gitignored `env.json`).
/// Never throws or blocks the app when offline or disabled.
class UpdateChecker {
  UpdateChecker._();

  /// Compares semantic versions like `1.2.1` vs `v1.3.0`.
  /// Returns `true` when [remote] is strictly newer than [current].
  static bool isNewerVersion(String current, String remote) {
    List<int> parse(String v) => v
        .trim()
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+')[0]
        .split('-')[0]
        .split('.')
        .map((part) => int.tryParse(part) ?? 0)
        .toList();

    final c = parse(current);
    final r = parse(remote);
    final maxLen = c.length > r.length ? c.length : r.length;

    for (var i = 0; i < maxLen; i++) {
      final cv = i < c.length ? c[i] : 0;
      final rv = i < r.length ? r[i] : 0;
      if (rv > cv) return true;
      if (rv < cv) return false;
    }
    return false;
  }

  /// Accepts only strict `https://` download URLs from release metadata.
  static bool isSafeHttpsUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  static Future<UpdateInfo?> checkForUpdate({String? repoOverride}) async {
    final repo = (repoOverride ?? AppConfig.updateRepo).trim();
    if (repo.isEmpty || !repo.contains('/')) return null;

    try {
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 8),
        headers: {'Accept': 'application/vnd.github+json'},
      ));
      final res = await dio.get('https://api.github.com/repos/$repo/releases/latest');
      final data = res.data;
      if (data is! Map<String, dynamic>) return null;

      final tag = (data['tag_name'] as String?) ?? '';
      if (!isNewerVersion(AppConfig.appVersion, tag)) return null;

      // Prefer the first `.apk` release asset URL; fall back to the release page.
      String downloadUrl = (data['html_url'] as String?) ?? '';
      final assets = (data['assets'] as List?) ?? const [];
      for (final asset in assets.whereType<Map<String, dynamic>>()) {
        final name = (asset['name'] as String?) ?? '';
        final url = (asset['browser_download_url'] as String?) ?? '';
        if (name.toLowerCase().endsWith('.apk') && url.isNotEmpty) {
          downloadUrl = url;
          break;
        }
      }
      if (!isSafeHttpsUrl(downloadUrl)) return null;

      return UpdateInfo(
        latestVersion: tag.replaceFirst(RegExp(r'^[vV]'), ''),
        releaseNotes: ((data['body'] as String?) ?? '').trim(),
        downloadUrl: downloadUrl,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> showUpdateDialog(BuildContext context, UpdateInfo info) async {
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Update Available (v${info.latestVersion})'),
        content: Text(
          info.releaseNotes.isEmpty
              ? 'A newer version of CivicLens is ready. Installing it keeps your login, settings, and offline drafts safe.'
              : '${info.releaseNotes}\n\nYour login, settings, and offline drafts will stay safe.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.download_rounded, size: 18),
            label: const Text('Download'),
            onPressed: () async {
              Navigator.pop(context);
              if (isSafeHttpsUrl(info.downloadUrl)) {
                await launchUrl(
                  Uri.parse(info.downloadUrl),
                  mode: LaunchMode.externalApplication,
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
