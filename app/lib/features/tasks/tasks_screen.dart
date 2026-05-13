import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/loading_view.dart';
import 'task_detail_sheet.dart';
import 'tasks_repository.dart';
import 'widgets/task_card.dart';

class TasksScreen extends ConsumerWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksAsync = ref.watch(tasksStreamProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tasks'),
        actions: [
          IconButton(
            tooltip: 'Quick add',
            onPressed: () => _quickAdd(context, ref),
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: tasksAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (tasks) => _KanbanBoard(tasks: tasks),
      ),
    );
  }

  Future<void> _quickAdd(BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => const TaskDetailSheet(initialStatus: TaskStatus.todo),
    );
  }
}

class _KanbanBoard extends ConsumerWidget {
  const _KanbanBoard({required this.tasks});
  final List<Task> tasks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final byStatus = <TaskStatus, List<Task>>{
      for (final s in TaskStatus.values) s: [],
    };
    for (final t in tasks) {
      byStatus[t.status]!.add(t);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final status in TaskStatus.values)
            _KanbanColumn(
              status: status,
              tasks: byStatus[status]!,
            ),
        ],
      ),
    );
  }
}

class _KanbanColumn extends ConsumerStatefulWidget {
  const _KanbanColumn({required this.status, required this.tasks});
  final TaskStatus status;
  final List<Task> tasks;

  @override
  ConsumerState<_KanbanColumn> createState() => _KanbanColumnState();
}

class _KanbanColumnState extends ConsumerState<_KanbanColumn> {
  bool _hoveringDrop = false;

  Color _accent(BuildContext context) {
    return switch (widget.status) {
      TaskStatus.backlog => Theme.of(context).colorScheme.outline,
      TaskStatus.todo => const Color(0xFF6366F1),
      TaskStatus.doing => const Color(0xFFF59E0B),
      TaskStatus.review => const Color(0xFF8B5CF6),
      TaskStatus.done => const Color(0xFF10B981),
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = _accent(context);

    return DragTarget<Task>(
      onWillAcceptWithDetails: (d) => d.data.status != widget.status,
      onAcceptWithDetails: (d) async {
        setState(() => _hoveringDrop = false);
        await ref
            .read(tasksRepoProvider)
            .updateStatus(d.data.id, widget.status);
      },
      onMove: (_) {
        if (!_hoveringDrop) setState(() => _hoveringDrop = true);
      },
      onLeave: (_) => setState(() => _hoveringDrop = false),
      builder: (context, candidate, rejected) {
        return Container(
          width: 280,
          margin: const EdgeInsets.only(right: 10),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _hoveringDrop ? accent : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 8, 6),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration:
                          BoxDecoration(shape: BoxShape.circle, color: accent),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      widget.status.label,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${widget.tasks.length}',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      iconSize: 18,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      icon: const Icon(Icons.add),
                      onPressed: () => _addToColumn(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Cards
              Expanded(
                child: widget.tasks.isEmpty
                    ? _EmptyDropZone(label: widget.status.label)
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                        itemCount: widget.tasks.length,
                        itemBuilder: (_, i) {
                          final t = widget.tasks[i];
                          return LongPressDraggable<Task>(
                            data: t,
                            delay: const Duration(milliseconds: 200),
                            feedback: Material(
                              color: Colors.transparent,
                              child: SizedBox(
                                width: 264,
                                child: Opacity(
                                  opacity: 0.92,
                                  child: TaskCard(task: t, onTap: () {}),
                                ),
                              ),
                            ),
                            childWhenDragging: Opacity(
                              opacity: 0.3,
                              child: TaskCard(task: t, onTap: () {}),
                            ),
                            child: TaskCard(
                              task: t,
                              onTap: () => _openDetail(context, t),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _addToColumn(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => TaskDetailSheet(initialStatus: widget.status),
    );
  }

  Future<void> _openDetail(BuildContext context, Task t) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => TaskDetailSheet(task: t),
    );
  }
}

class _EmptyDropZone extends StatelessWidget {
  const _EmptyDropZone({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'Drop tasks here\nor tap + to add',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color:
                    Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
              ),
        ),
      ),
    );
  }
}
