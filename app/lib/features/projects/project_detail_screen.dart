import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../core/supabase_client.dart';
import '../../widgets/loading_view.dart';
import '../breakdowns/breakdowns_repository.dart';
import 'projects_repository.dart';

class ProjectDetailScreen extends ConsumerWidget {
  const ProjectDetailScreen({super.key, required this.projectId});
  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projectAsync = ref.watch(projectByIdProvider(projectId));
    final breakdownsAsync =
        ref.watch(breakdownsForProjectProvider(projectId));

    return Scaffold(
      appBar: AppBar(
        title: projectAsync.maybeWhen(
          data: (p) => Text(p.name),
          orElse: () => const Text('Project'),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/projects'),
        ),
      ),
      body: projectAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(projectByIdProvider(projectId))),
        data: (project) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (project.description?.isNotEmpty ?? false)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(project.description!),
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                _Chip(label: 'Status: ${project.status}'),
                const SizedBox(width: 8),
                _Chip(label: 'Priority: ${project.priority}'),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Updated ${formatRelative(project.updatedAt)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Breakdowns',
                    style: Theme.of(context).textTheme.titleMedium),
                FilledButton.tonalIcon(
                  onPressed: () => _newBreakdown(context, ref),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            breakdownsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Text('Error: $e'),
              data: (list) {
                if (list.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          const Icon(Icons.account_tree_outlined, size: 36),
                          const SizedBox(height: 8),
                          const Text(
                              'No breakdowns yet. Generate one with AI or add manually.'),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: () =>
                                _generateWithAI(context, ref, projectId),
                            icon: const Icon(Icons.auto_awesome),
                            label: const Text('Generate with AI'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final b in list)
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.account_tree_outlined),
                          title: Text(b.name),
                          subtitle:
                              Text('Updated ${formatRelative(b.updatedAt)}'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context
                              .go('/projects/$projectId/breakdown/${b.id}'),
                        ),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () =>
                          _generateWithAI(context, ref, projectId),
                      icon: const Icon(Icons.auto_awesome),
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
      if (context.mounted) Navigator.of(context).pop();
      ref.invalidate(breakdownsForProjectProvider(projectId));
    } catch (e) {
      if (context.mounted) Navigator.of(context).pop();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('AI failed: $e')),
        );
      }
    }
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: s.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(color: s.onSecondaryContainer, fontSize: 12)),
    );
  }
}

class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({
    required this.title,
    required this.hint,
    this.multiline = false,
  });
  final String title;
  final String hint;
  final bool multiline;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  final _ctrl = TextEditingController();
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
