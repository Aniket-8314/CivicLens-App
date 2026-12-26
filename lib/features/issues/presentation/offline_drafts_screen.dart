import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/app_strings.dart';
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

  Future<void> _editDraft(OfflineDraft draft) async {
    final titleCtrl = TextEditingController(text: draft.title);
    final descCtrl = TextEditingController(text: draft.description);
    final landmarkCtrl = TextEditingController(text: draft.landmark ?? '');
    var category = draft.category;
    var severity = draft.severity;

    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(ref.read(appStringsProvider).editDraft),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: landmarkCtrl,
                  decoration: const InputDecoration(labelText: 'Landmark'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: kIssueCategories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => category = v);
                  },
                ),
                Slider(
                  value: severity.toDouble(),
                  min: 1,
                  max: 5,
                  divisions: 4,
                  label: 'Severity $severity',
                  onChanged: (v) => setDialogState(() => severity = v.round()),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );

    if (saved == true && draft.id != null) {
      await ref.read(issuesRepositoryProvider).updateOfflineDraft(
            OfflineDraft(
              id: draft.id,
              title: titleCtrl.text.trim(),
              description: descCtrl.text.trim(),
              category: category,
              severity: severity,
              locationContext: draft.locationContext,
              landmark: landmarkCtrl.text.trim().isEmpty ? null : landmarkCtrl.text.trim(),
              reporterContact: draft.reporterContact,
              latitude: draft.latitude,
              longitude: draft.longitude,
              localImagePath: draft.localImagePath,
              status: 'pending',
              createdAt: draft.createdAt,
            ),
          );
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.offlineDrafts),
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
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              tooltip: s.editDraft,
                              onPressed: () => _editDraft(d),
                            ),
                            IconButton(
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
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
