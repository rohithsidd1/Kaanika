import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/supabase_client.dart';
import '../../widgets/loading_view.dart';
import '../breakdowns/breakdowns_repository.dart';
import 'project_edit_sheet.dart';
import 'project_model.dart';
import 'project_stats_provider.dart';
import 'projects_repository.dart';
import 'widgets/finance_widgets.dart';

class ProjectDetailScreen extends ConsumerWidget {
  const ProjectDetailScreen({super.key, required this.projectId});
  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projectAsync = ref.watch(projectByIdProvider(projectId));
    final breakdownsAsync =
        ref.watch(breakdownsForProjectProvider(projectId));
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0.5,
        title: projectAsync.maybeWhen(
          data: (p) => Text(
            p.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontWeight: FontWeight.w700, letterSpacing: -0.3),
          ),
          orElse: () => const Text('Project'),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.go('/projects'),
        ),
        actions: [
          projectAsync.maybeWhen(
            data: (p) => IconButton(
              tooltip: 'Edit project',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                final result = await showModalBottomSheet<Object?>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: scheme.surface,
                  shape: const RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  builder: (_) => ProjectEditSheet(project: p),
                );
                if (result == 'deleted') {
                  // Refresh list + rollup so the deleted project disappears
                  // from the projects screen immediately.
                  ref.invalidate(projectsListProvider);
                  ref.invalidate(projectSummariesProvider);
                  if (context.mounted) context.go('/projects');
                } else if (result == true) {
                  ref.invalidate(projectByIdProvider(projectId));
                  ref.invalidate(projectsListProvider);
                  ref.invalidate(projectSummariesProvider);
                }
              },
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: projectAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(projectByIdProvider(projectId))),
        data: (project) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            // Financials derive from this project's breakdowns. If there are
            // no breakdowns yet, fall back to manual project fields.
            Consumer(builder: (context, ref, _) {
              final stats = ref.watch(projectStatsProvider(projectId));
              final revenue =
                  stats.revenue > 0 ? stats.revenue : project.clientAmount;
              final cost =
                  stats.totalCost > 0 ? stats.totalCost : project.materialCost;
              return FinancialHero(revenue: revenue, cost: cost);
            }),
            const SizedBox(height: 16),
            _MetaCard(project: project),
            if (project.description?.isNotEmpty ?? false) ...[
              const SizedBox(height: 12),
              _DescriptionCard(text: project.description!),
            ],
            const SizedBox(height: 24),
            Row(
              children: [
                Icon(Icons.account_tree_rounded,
                    size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Text('Cost breakdowns',
                    style:
                        Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            )),
                const Spacer(),
                FilledButton.tonalIcon(
                  onPressed: () => _newBreakdown(context, ref),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            breakdownsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text('Error: $e'),
              data: (list) {
                if (list.isEmpty) {
                  return _EmptyBreakdownCard(
                    onAi: () => _generateWithAI(context, ref, projectId),
                  );
                }
                return Column(
                  children: [
                    for (final b in list) ...[
                      _BreakdownTile(
                        name: b.name,
                        updatedAt: b.updatedAt,
                        onTap: () => context
                            .go('/projects/$projectId/breakdown/${b.id}'),
                        onRename: () => _renameBreakdown(context, ref, b.id, b.name),
                        onDelete: () =>
                            _deleteBreakdown(context, ref, b.id, b.name),
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 4),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _generateWithAI(context, ref, projectId),
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: const Text('Generate another with AI'),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _newBreakdown(BuildContext context, WidgetRef ref) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _TextInputDialog(
        title: 'New breakdown',
        hint: 'e.g. Cost estimate v1',
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    await ref
        .read(breakdownsRepoProvider)
        .create(projectId: projectId, name: name.trim());
    ref.invalidate(breakdownsForProjectProvider(projectId));
    ref.invalidate(projectSummariesProvider);
  }

  Future<void> _generateWithAI(
      BuildContext context, WidgetRef ref, String projectId) async {
    final prompt = await showDialog<String>(
      context: context,
      builder: (_) => const _TextInputDialog(
        title: 'Describe the breakdown',
        hint:
            'e.g. Wedding for 200 guests: catering, decoration, photography, venue',
        multiline: true,
      ),
    );
    if (prompt == null || prompt.trim().isEmpty) return;

    if (!context.mounted) return;
    // showDialog pushes onto the root navigator by default, so the pop must
    // also target the root navigator — otherwise it would pop the shell
    // route (project detail) and leave the loading dialog hanging forever.
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      await SupabaseService.client.functions.invoke(
        'ai-generate-breakdown',
        body: {'project_id': projectId, 'prompt': prompt.trim()},
      );
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      ref.invalidate(breakdownsForProjectProvider(projectId));
      ref.invalidate(projectSummariesProvider);
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('AI failed: $e')),
        );
      }
    }
  }

  Future<void> _renameBreakdown(BuildContext context, WidgetRef ref,
      String breakdownId, String currentName) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => _TextInputDialog(
        title: 'Rename breakdown',
        hint: 'e.g. Cost estimate v2',
        initial: currentName,
      ),
    );
    if (newName == null || newName.trim().isEmpty) return;
    if (newName.trim() == currentName) return;

    final messenger =
        context.mounted ? ScaffoldMessenger.maybeOf(context) : null;
    try {
      await ref
          .read(breakdownsRepoProvider)
          .updateBreakdown(breakdownId, {'name': newName.trim()});
      ref.invalidate(breakdownsForProjectProvider(projectId));
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text('Rename failed: $e')));
    }
  }

  Future<void> _deleteBreakdown(BuildContext context, WidgetRef ref,
      String breakdownId, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final errorColor = Theme.of(dialogCtx).colorScheme.error;
        return AlertDialog(
          title: const Text('Delete this breakdown?'),
          content: Text(
            '"$name" and every cost row inside it will be permanently removed. This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: errorColor),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
    if (ok != true) return;

    final messenger =
        context.mounted ? ScaffoldMessenger.maybeOf(context) : null;
    try {
      await ref.read(breakdownsRepoProvider).deleteBreakdown(breakdownId);
      ref.invalidate(breakdownsForProjectProvider(projectId));
      ref.invalidate(projectSummariesProvider);
      messenger?.showSnackBar(
        SnackBar(
          content: Text('"$name" deleted'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Delete failed: $e'),
          duration: const Duration(seconds: 6),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}

/// Compact card showing status, priority, and timeline.
class _MetaCard extends StatelessWidget {
  const _MetaCard({required this.project});
  final Project project;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final statusC = switch (project.status) {
      'active' => scheme.primary,
      'on_hold' => scheme.tertiary,
      'completed' => const Color(0xFF1B8754),
      'cancelled' => scheme.error,
      _ => scheme.outline,
    };
    final priorityC = switch (project.priority) {
      'high' => scheme.error,
      'low' => scheme.outline,
      _ => scheme.primary,
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _MetaTile(
              icon: Icons.circle,
              iconColor: statusC,
              label: 'STATUS',
              value: switch (project.status) {
                'on_hold' => 'On hold',
                _ => project.status[0].toUpperCase() +
                    project.status.substring(1),
              },
            ),
          ),
          Container(
              width: 1,
              height: 32,
              color: scheme.outlineVariant.withValues(alpha: 0.5)),
          Expanded(
            child: _MetaTile(
              icon: Icons.flag_rounded,
              iconColor: priorityC,
              label: 'PRIORITY',
              value: project.priority[0].toUpperCase() +
                  project.priority.substring(1),
            ),
          ),
          Container(
              width: 1,
              height: 32,
              color: scheme.outlineVariant.withValues(alpha: 0.5)),
          Expanded(
            child: _MetaTile(
              icon: Icons.schedule_rounded,
              iconColor: scheme.onSurfaceVariant,
              label: 'UPDATED',
              value: formatRelative(project.updatedAt),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaTile extends StatelessWidget {
  const _MetaTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
  });
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 11, color: iconColor),
              const SizedBox(width: 6),
              FieldLabel(label),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _DescriptionCard extends StatelessWidget {
  const _DescriptionCard({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FieldLabel('DESCRIPTION'),
          const SizedBox(height: 8),
          Text(
            text,
            style: TextStyle(
              fontSize: 14,
              height: 1.45,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _BreakdownTile extends StatelessWidget {
  const _BreakdownTile({
    required this.name,
    required this.updatedAt,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });
  final String name;
  final DateTime updatedAt;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(14),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.account_tree_outlined,
                    size: 18, color: scheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 14)),
                    const SizedBox(height: 2),
                    Text(
                      'Updated ${formatRelative(updatedAt)}',
                      style: TextStyle(
                          fontSize: 11.5, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'More actions',
                icon: Icon(Icons.more_vert_rounded,
                    color: scheme.onSurfaceVariant),
                onSelected: (v) {
                  if (v == 'open') onTap();
                  if (v == 'rename') onRename();
                  if (v == 'delete') onDelete();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'open',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.open_in_new_rounded),
                      title: Text('Open'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'rename',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Rename'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_outline_rounded,
                          color: scheme.error),
                      title: Text('Delete',
                          style: TextStyle(color: scheme.error)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyBreakdownCard extends StatelessWidget {
  const _EmptyBreakdownCard({required this.onAi});
  final VoidCallback onAi;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.4),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.account_tree_outlined,
                size: 28, color: scheme.primary),
          ),
          const SizedBox(height: 12),
          const Text(
            'No breakdowns yet',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          const SizedBox(height: 4),
          Text(
            'Generate a detailed cost tree with AI, or add rows manually.',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 12.5, color: scheme.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onAi,
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('Generate with AI'),
          ),
        ],
      ),
    );
  }
}

class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({
    required this.title,
    required this.hint,
    this.multiline = false,
    this.initial,
  });
  final String title;
  final String hint;
  final bool multiline;
  final String? initial;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  late final _ctrl = TextEditingController(text: widget.initial ?? '');
  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        maxLines: widget.multiline ? 4 : 1,
        decoration: InputDecoration(hintText: widget.hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          child: const Text('OK'),
        ),
      ],
    );
  }
}
