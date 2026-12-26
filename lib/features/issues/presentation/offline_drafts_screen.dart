import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_provider.dart';
import '../data/issues_repository.dart';
import '../models/issue_models.dart';

/// Displays drafts stored in SQLite (`offline_drafts` table).
/// Survives app restarts and in-place Android updates!
class OfflineDraftsScreen extends ConsumerStatefulWidget {
  const OfflineDraftsScreen({super.key});

  @override
  ConsumerState<OfflineDraftsScreen> createState() => _OfflineDraftsScreenState();
}

class _OfflineDraftsScreenState extends ConsumerState<OfflineDraftsScreen> {
  List<OfflineDraft> _drafts = [];
  bool _loading = true;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await ref.read(issuesRepositoryProvider).getOfflineDrafts();
    if (mounted) {
      setState(() {
        _drafts = rows;
        _loading = false;
      });
    }
  }

  Future<void> _syncAll() async {
    setState(() => _syncing = true);
    final isLoggedIn = ref.read(authProvider).isLoggedIn;
    final synced =
        await ref.read(issuesRepositoryProvider).syncOfflineDrafts(isLoggedIn: isLoggedIn);
    await _load();
    if (mounted) {
      setState(() => _syncing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Synced $synced draft(s).')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline Drafts'),
        actions: [
          if (_drafts.isNotEmpty)
            IconButton(
              icon: _syncing
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_upload_rounded),
              onPressed: _syncing ? null : _syncAll,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _drafts.isEmpty
              ? const Center(child: Text('No offline drafts queued.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _drafts.length,
                  itemBuilder: (_, i) {
                    final d = _drafts[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: d.localImagePath != null && File(d.localImagePath!).existsSync()
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.file(
                                  File(d.localImagePath!),
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : const Icon(Icons.drafts_outlined),
                        title: Text(d.title),
                        subtitle: Text(
                          d.lastError != null
                              ? '${d.category} • Error: ${d.lastError}'
                              : '${d.category} • Pending upload',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            if (d.id != null) {
                              await ref
                                  .read(issuesRepositoryProvider)
                                  .deleteOfflineDraft(d.id!);
                              _load();
                            }
                          },
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
