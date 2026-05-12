import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../widgets/loading_view.dart';
import 'tasks_repository.dart';

class TasksScreen extends ConsumerWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksAsync = ref.watch(tasksStreamProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tasks'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: tasksAsync.maybeWhen(
            data: (_) => const SizedBox.shrink(),
            orElse: () => const LinearProgressIndicator(minHeight: 2),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateSheet(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('New task'),
      ),
      body: tasksAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (tasks) {
          if (tasks.isEmpty) {
            return EmptyView(
              title: 'No tasks yet',
              subtitle: 'Tasks sync instantly to all teammates.',
              action: FilledButton.icon(
                onPressed: () => _showCreateSheet(context, ref),
                icon: const Icon(Icons.add),
                label: const Text('New task'),
              ),
            );
          }
          final byStatus = {
            'todo': tasks.where((t) => t.status == 'todo').toList(),
            'doing': tasks.where((t) => t.status == 'doing').toList(),
            'done': tasks.where((t) => t.status == 'done').toList(),
          };
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              _Section(label: 'To do', tasks: byStatus['todo']!),
              _Section(label: 'In progress', tasks: byStatus['doing']!),
              _Section(label: 'Done', tasks: byStatus['done']!),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showCreateSheet(BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => const _CreateTaskSheet(),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.label, required this.tasks});
  final String label;
  final List<Task> tasks;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 0, 8),
            child: Text(
              '$label · ${tasks.length}',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
          for (final t in tasks) _TaskTile(task: t),
        ],
      ),
    );
  }
}

class _TaskTile extends ConsumerWidget {
  const _TaskTile({required this.task});
  final Task task;

  String _nextStatus(String current) => switch (current) {
        'todo' => 'doing',
        'doing' => 'done',
        _ => 'todo',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = task.status == 'done';
    return Card(
      child: ListTile(
        leading: IconButton(
          icon: Icon(
            done ? Icons.check_circle : Icons.radio_button_unchecked,
            color: done ? Colors.green : null,
          ),
          onPressed: () => ref.read(tasksRepoProvider).update(
              task.id, {'status': _nextStatus(task.status)}),
        ),
        title: Text(
          task.title,
          style: TextStyle(
            decoration: done ? TextDecoration.lineThrough : null,
            color: done ? Theme.of(context).colorScheme.onSurfaceVariant : null,
          ),
        ),
        subtitle: task.dueDate != null
            ? Text('Due ${formatDate(task.dueDate)}')
            : null,
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, size: 20),
          onPressed: () => ref.read(tasksRepoProvider).delete(task.id),
        ),
      ),
    );
  }
}

class _CreateTaskSheet extends ConsumerStatefulWidget {
  const _CreateTaskSheet();
  @override
  ConsumerState<_CreateTaskSheet> createState() => _CreateTaskSheetState();
}

class _CreateTaskSheetState extends ConsumerState<_CreateTaskSheet> {
  final _title = TextEditingController();
  DateTime? _due;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(tasksRepoProvider)
          .create(title: _title.text.trim(), dueDate: _due);
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('New task', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _title,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Title'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  _due == null ? 'No due date' : 'Due ${formatDate(_due)}',
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    firstDate: DateTime.now().subtract(const Duration(days: 1)),
                    lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                    initialDate: _due ?? DateTime.now(),
                  );
                  if (d != null) setState(() => _due = d);
                },
                icon: const Icon(Icons.calendar_today, size: 16),
                label: const Text('Pick date'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Create'),
          ),
        ],
      ),
    );
  }
}
