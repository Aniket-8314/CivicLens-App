import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_client.dart';
import '../../../core/storage/camera_recovery.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_strings.dart';
import '../../../core/utils/image_utils.dart';
import '../../../core/utils/sla_utils.dart';
import '../../../core/widgets/slow_load_notice.dart';
import '../../auth/models/user_model.dart';
import '../../auth/providers/auth_provider.dart';
import '../../map/providers/map_focus_provider.dart';
import '../data/issues_repository.dart';
import '../models/issue_models.dart';
import 'widgets/before_after_slider.dart';
import 'widgets/civic_image.dart';
import 'widgets/photo_viewer_screen.dart';

/// Complete Issue Detail screen mirroring `IssueDetailModal.jsx` + mobile polish:
/// - Interactive Before / After photo slider
/// - "Open Directions" in Google Maps
/// - Reporter Confirm Fix / Reopen actions
/// - Assigned Field Worker / Authority Status Update + Proof-of-Fix camera upload
/// - Authority multi-worker crew assignment modal
/// - Status Timeline & Community Comments
class IssueDetailScreen extends ConsumerStatefulWidget {
  final int issueId;

  const IssueDetailScreen({super.key, required this.issueId});

  @override
  ConsumerState<IssueDetailScreen> createState() => _IssueDetailScreenState();
}

class _IssueDetailScreenState extends ConsumerState<IssueDetailScreen> {
  final _commentCtrl = TextEditingController();
  IssueModel? _issue;
  List<TimelineEventModel> _timeline = [];
  List<CommentModel> _comments = [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final repo = ref.read(issuesRepositoryProvider);
    try {
      final results = await Future.wait([
        repo.fetchSingleIssue(widget.issueId),
        repo.fetchTimeline(widget.issueId),
        repo.fetchComments(widget.issueId),
      ]);
      if (mounted) {
        final loadedIssue = results[0] as IssueModel;
        setState(() {
          _issue = loadedIssue;
          _timeline = results[1] as List<TimelineEventModel>;
          _comments = results[2] as List<CommentModel>;
        });
        _restoreRecoveredProofIfAny(loadedIssue);
      }
    } catch (e) {
      if (mounted) setState(() => _error = parseApiError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _shareIssue(IssueModel issue) async {
    final mapsLink = 'https://www.google.com/maps/search/?api=1&query=${issue.latitude},${issue.longitude}';
    final text = 'CivicLens #${issue.id}: ${issue.title}\n'
        'Category: ${issue.category} | Status: ${issue.status}\n'
        '${issue.landmark != null && issue.landmark!.isNotEmpty ? 'Landmark: ${issue.landmark}\n' : ''}'
        'Location: $mapsLink';
    await Share.share(text, subject: 'CivicLens Issue #${issue.id}');
  }

  Future<void> _flagIssue(IssueModel issue) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Flag / Report Spam'),
        content: TextField(
          controller: reasonCtrl,
          maxLines: 2,
          decoration: const InputDecoration(
            hintText: 'Reason (spam, duplicate, offensive content...)',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Flag')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final reason = reasonCtrl.text.trim().isEmpty ? 'Flagged for moderation review' : reasonCtrl.text.trim();
    if (ref.read(authProvider).isLoggedIn) {
      try {
        final created = await ref
            .read(issuesRepositoryProvider)
            .addComment(issue.id, '[FLAGGED] $reason');
        if (mounted) setState(() => _comments.add(created));
      } catch (_) {}
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thank you — this issue has been flagged for review.')),
      );
    }
  }

  Future<void> _openDirections(IssueModel issue) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${issue.latitude},${issue.longitude}',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open Maps app.')),
        );
      }
    }
  }

  Future<void> _upvote() async {
    final issue = _issue;
    if (issue == null) return;
    try {
      final updated = await ref.read(issuesRepositoryProvider).toggleUpvote(issue.id);
      if (mounted) setState(() => _issue = updated);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(parseApiError(e))));
      }
    }
  }

  Future<void> _postComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty || _issue == null) return;
    setState(() => _busy = true);
    try {
      final created = await ref.read(issuesRepositoryProvider).addComment(_issue!.id, text);
      _commentCtrl.clear();
      if (mounted) setState(() => _comments.add(created));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(parseApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _withdrawIssue(IssueModel issue) async {
    final noteCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Withdraw Issue?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This hides the report from the public feed while keeping an audit record.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'Reason (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Withdraw'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(issuesRepositoryProvider).withdrawIssue(
            issue.id,
            note: noteCtrl.text,
          );
      HapticFeedback.mediumImpact();
      await _loadAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Issue withdrawn.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(parseApiError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _adminDeleteIssue(IssueModel issue) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Delete Issue #${issue.id}?'),
        content: const Text(
          'Admin moderation: this permanently removes the issue and its comments/timeline. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.dangerRed),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(issuesRepositoryProvider).deleteIssue(issue.id);
      HapticFeedback.heavyImpact();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Issue #${issue.id} deleted permanently.')),
        );
        if (context.canPop()) context.pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(parseApiError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmOrReopen({required bool reopen}) async {
    final noteCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(reopen ? 'Reopen Issue' : 'Confirm Fix'),
        content: TextField(
          controller: noteCtrl,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: reopen ? 'Why is it not fixed yet?' : 'Optional feedback note',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(reopen ? 'Reopen' : 'Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || _issue == null) return;

    setState(() => _busy = true);
    try {
      final repo = ref.read(issuesRepositoryProvider);
      if (reopen) {
        await repo.reopenIssue(_issue!.id, note: noteCtrl.text);
      } else {
        await repo.confirmFix(_issue!.id, note: noteCtrl.text);
      }
      await _loadAll();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(parseApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreRecoveredProofIfAny(IssueModel issue) async {
    final recovered = ref.read(recoveredCameraProvider);
    if (recovered == null || recovered.target != 'issue_detail') return;
    final issueId = (recovered.formState['issue_id'] as num?)?.toInt();
    if (issueId != issue.id) return;
    ref.read(recoveredCameraProvider.notifier).state = null;

    try {
      final compressed = await ImageUtils.compressAndStripExif(
        File(recovered.filePath),
        savePermanently: true,
      );
      if (!mounted) return;
      await _openStatusUpdateSheet(
        issue,
        initialStatus: (recovered.formState['status'] as String?) ?? issue.status,
        initialNote: (recovered.formState['note'] as String?) ?? '',
        initialProofFile: compressed,
      );
    } catch (_) {}
  }

  Future<void> _openStatusUpdateSheet(
    IssueModel issue, {
    String? initialStatus,
    String? initialNote,
    File? initialProofFile,
  }) async {
    String selectedStatus = initialStatus ?? issue.status;
    final noteCtrl = TextEditingController(text: initialNote ?? '');
    File? proofFile = initialProofFile;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Update Status', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: selectedStatus,
                decoration: const InputDecoration(labelText: 'New Status'),
                items: kIssueStatuses
                    .map((st) => DropdownMenuItem(value: st, child: Text(st)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setSheetState(() => selectedStatus = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Resolution / Progress Note',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.camera_alt_outlined),
                label: Text(proofFile == null ? 'Attach Proof-of-Fix Photo' : 'Proof Photo Attached'),
                onPressed: () async {
                  final prefs = ref.read(sharedPreferencesProvider);
                  await CameraRecovery.savePendingIssueDetail(
                    prefs,
                    issueId: issue.id,
                    status: selectedStatus,
                    note: noteCtrl.text,
                  );
                  XFile? picked;
                  CameraRecovery.externalPickerActive = true;
                  try {
                    picked = await ImagePicker().pickImage(
                      source: ImageSource.camera,
                      maxWidth: 1600,
                      maxHeight: 1600,
                      imageQuality: 85,
                    );
                  } finally {
                    CameraRecovery.externalPickerActive = false;
                    await CameraRecovery.clearPending(prefs);
                  }
                  if (picked == null) return;
                  final compressed = await ImageUtils.compressAndStripExif(
                    File(picked.path),
                    savePermanently: true,
                  );
                  if (sheetCtx.mounted) {
                    setSheetState(() => proofFile = compressed);
                  }
                },
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(sheetCtx);
                  setState(() => _busy = true);
                  try {
                    final repo = ref.read(issuesRepositoryProvider);
                    String? proofUrl;
                    if (proofFile != null) {
                      proofUrl = await repo.uploadImage(proofFile!);
                    }
                    await repo.updateStatus(
                      issueId: issue.id,
                      status: selectedStatus,
                      note: noteCtrl.text,
                      proofImageUrl: proofUrl,
                    );
                    await _loadAll();
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(parseApiError(e))));
                    }
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
                child: const Text('Save Status Update'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAssignCrewSheet(IssueModel issue) async {
    List<UserModel> staff = [];
    try {
      staff = await ref.read(authRepositoryProvider).listFieldWorkers();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(parseApiError(e))));
      }
      return;
    }

    final selectedIds = issue.assignedWorkers.map((w) => w.id).toSet();
    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Assign Field Crew', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView(
                    shrinkWrap: true,
                    children: staff
                        .map(
                          (member) => CheckboxListTile(
                            title: Text(member.fullName),
                            subtitle: Text(member.role),
                            value: selectedIds.contains(member.id),
                            onChanged: (checked) {
                              setSheetState(() {
                                if (checked == true) {
                                  selectedIds.add(member.id);
                                } else {
                                  selectedIds.remove(member.id);
                                }
                              });
                            },
                          ),
                        )
                        .toList(),
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () async {
                    Navigator.pop(sheetCtx);
                    setState(() => _busy = true);
                    try {
                      await ref.read(issuesRepositoryProvider).assignCrew(
                            issueId: issue.id,
                            workerIds: selectedIds.toList(),
                          );
                      await _loadAll();
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(parseApiError(e))));
                      }
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
                  child: const Text('Save Crew Assignment'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final auth = ref.watch(authProvider);
    final issue = _issue;

    final isReporter =
        issue != null && auth.user != null && issue.reporterId == auth.user!.id;
    final isAssignedWorker = issue != null &&
        auth.user != null &&
        auth.isFieldWorker &&
        (issue.assignedToId == auth.user!.id ||
            issue.assignedWorkers.any((w) => w.id == auth.user!.id));
    final canUpdateStatus = issue != null &&
        issue.status != 'Withdrawn' &&
        (auth.isAuthority || isAssignedWorker);
    final canWithdraw = isReporter &&
        issue.status == 'Reported' &&
        issue.assignedToId == null &&
        issue.assignedWorkers.isEmpty;
    final canAdminDelete = issue != null && auth.user?.isAdmin == true;

    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          onTap: issue == null
              ? null
              : () async {
                  await Clipboard.setData(ClipboardData(text: '#${issue.id}'));
                  HapticFeedback.lightImpact();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Copied Issue ID #${issue.id}')),
                    );
                  }
                },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(issue == null ? 'Issue Details' : 'Issue #${issue.id}'),
              if (issue != null) ...[
                const SizedBox(width: 6),
                const Icon(Icons.copy_rounded, size: 15),
              ],
            ],
          ),
        ),
        actions: [
          if (issue != null) ...[
            IconButton(
              icon: const Icon(Icons.share_rounded),
              tooltip: s.shareIssue,
              onPressed: () => _shareIssue(issue),
            ),
            IconButton(
              icon: const Icon(Icons.directions_rounded),
              tooltip: 'Open in Google Maps',
              onPressed: () => _openDirections(issue),
            ),
            IconButton(
              icon: const Icon(Icons.flag_outlined),
              tooltip: s.flagIssue,
              onPressed: () => _flagIssue(issue),
            ),
          ],
        ],
      ),
      body: _loading
          ? Center(child: SlowLoadNotice(message: s.wakingServer))
          : _error != null || issue == null
              ? Center(child: Text(_error ?? 'Issue not found.'))
              : RefreshIndicator(
                  onRefresh: _loadAll,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_busy) const LinearProgressIndicator(),
                      if (issue.imageUrl != null && issue.proofImageUrl != null) ...[
                        Row(
                          children: [
                            Text(
                              s.beforeAfter,
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            const Spacer(),
                            TextButton(
                              onPressed: () => PhotoViewerScreen.open(
                                context,
                                issue.imageUrl!,
                                title: 'Before Photo',
                              ),
                              child: const Text('Zoom Before'),
                            ),
                            TextButton(
                              onPressed: () => PhotoViewerScreen.open(
                                context,
                                issue.proofImageUrl!,
                                title: 'After Photo',
                              ),
                              child: const Text('Zoom After'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        BeforeAfterSlider(
                          beforeUrl: issue.imageUrl!,
                          afterUrl: issue.proofImageUrl!,
                        ),
                      ] else if (issue.imageUrl != null)
                        GestureDetector(
                          onTap: () => PhotoViewerScreen.open(
                            context,
                            issue.imageUrl!,
                            title: 'Issue Photo',
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: CivicImage(
                              pathOrUrl: issue.imageUrl!,
                              height: 220,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Chip(
                            label: Text(issue.category),
                            avatar: Icon(AppTheme.categoryIcon(issue.category), size: 16),
                          ),
                          Chip(
                            label: Text(
                              issue.status,
                              style: const TextStyle(color: Colors.white),
                            ),
                            backgroundColor: AppTheme.statusColor(issue.status),
                          ),
                          Chip(label: Text('Severity ${issue.severity}/5')),
                          Chip(
                            label: Text(
                              SlaUtils.formatRemaining(
                                issue.slaDueAt,
                                status: issue.status,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        issue.title,
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(issue.description),
                      if (issue.landmark != null && issue.landmark!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(Icons.place_outlined, size: 18),
                            const SizedBox(width: 6),
                            Expanded(child: Text(issue.landmark!)),
                          ],
                        ),
                      ],
                      if (issue.assignedWorkers.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          'Crew: ${issue.assignedWorkers.map((w) => w.fullName).join(', ')}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                      if (issue.resolutionNote != null &&
                          issue.resolutionNote!.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Card(
                          color: AppTheme.successGreen.withOpacity(0.1),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text('Resolution Note: ${issue.resolutionNote}'),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            onPressed: _upvote,
                            icon: Icon(issue.hasUpvoted
                                ? Icons.thumb_up_rounded
                                : Icons.thumb_up_outlined),
                            label: Text('Upvote (${issue.upvoteCount})'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              ref.read(mapFocusProvider.notifier).focusIssue(issue);
                              if (context.canPop()) context.pop();
                            },
                            icon: const Icon(Icons.map_outlined),
                            label: Text(s.showOnMap),
                          ),
                          if (canUpdateStatus)
                            OutlinedButton.icon(
                              onPressed: () => _openStatusUpdateSheet(issue),
                              icon: const Icon(Icons.edit_note_rounded),
                              label: const Text('Update Status'),
                            ),
                          if (auth.isAuthority && issue.status != 'Withdrawn')
                            OutlinedButton.icon(
                              onPressed: () => _openAssignCrewSheet(issue),
                              icon: const Icon(Icons.groups_rounded),
                              label: const Text('Assign Crew'),
                            ),
                          if (canWithdraw)
                            OutlinedButton.icon(
                              onPressed: () => _withdrawIssue(issue),
                              icon: const Icon(Icons.undo_rounded),
                              label: const Text('Withdraw'),
                            ),
                          if (canAdminDelete)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.dangerRed,
                                side: const BorderSide(color: AppTheme.dangerRed),
                              ),
                              onPressed: () => _adminDeleteIssue(issue),
                              icon: const Icon(Icons.delete_forever_rounded),
                              label: const Text('Delete (Admin)'),
                            ),
                          if (issue.status == 'Resolved' && isReporter)
                            OutlinedButton.icon(
                              onPressed: () => _confirmOrReopen(reopen: false),
                              icon: const Icon(Icons.verified_outlined),
                              label: Text(s.confirmFix),
                            ),
                          if (issue.status == 'Resolved' &&
                              (isReporter || auth.isAuthority))
                            OutlinedButton.icon(
                              onPressed: () => _confirmOrReopen(reopen: true),
                              icon: const Icon(Icons.replay_rounded),
                              label: Text(s.reopenIssue),
                            ),
                        ],
                      ),
                      const Divider(height: 32),
                      Text(
                        s.timeline,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      ..._timeline.map(
                        (ev) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.circle,
                            size: 12,
                            color: AppTheme.statusColor(ev.newStatus),
                          ),
                          title: Text('${ev.newStatus} • ${ev.actorName}'),
                          subtitle: ev.note == null ? null : Text(ev.note!),
                          trailing: Text(
                            SlaUtils.timeAgo(ev.createdAt),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ),
                      const Divider(height: 32),
                      Text(
                        '${s.comments} (${_comments.length})',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      ..._comments.map(
                        (c) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            title: Row(
                              children: [
                                Text(c.authorName,
                                    style: const TextStyle(fontWeight: FontWeight.w700)),
                                if (c.authorIsAuthority) ...[
                                  const SizedBox(width: 6),
                                  const Icon(Icons.verified_rounded,
                                      size: 15, color: AppTheme.accentBlue),
                                ],
                              ],
                            ),
                            subtitle: Text(c.content),
                            trailing: Text(
                              SlaUtils.timeAgo(c.createdAt),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ),
                      ),
                      if (auth.isLoggedIn) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _commentCtrl,
                                decoration: InputDecoration(hintText: s.addComment),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filled(
                              onPressed: _busy ? null : _postComment,
                              icon: const Icon(Icons.send_rounded),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }
}
