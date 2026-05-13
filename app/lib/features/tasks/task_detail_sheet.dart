import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../auth/auth_providers.dart';
import '../auth/members_repository.dart';
import 'tasks_repository.dart';
import 'widgets/member_avatar.dart';

class TaskDetailSheet extends ConsumerStatefulWidget {
  const TaskDetailSheet({super.key, this.task, this.initialStatus});
  final Task? task;
  final TaskStatus? initialStatus;

  @override
  ConsumerState<TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends ConsumerState<TaskDetailSheet> {
  late final TextEditingController _title;
  late final TextEditingController _desc;
  late final TextEditingController _tagInput;
  late TaskStatus _status;
  late TaskPriority _priority;
  // Multi-assignee: a Set so toggling is O(1) and order is irrelevant for UI.
  Set<String> _assigneeIds = {};
  DateTime? _due;
  List<String> _tags = [];
  bool _saving = false;

  bool get _isNew => widget.task == null;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    _title = TextEditingController(text: t?.title ?? '');
    _desc = TextEditingController(text: t?.description ?? '');
    _tagInput = TextEditingController();
    _status = t?.status ?? widget.initialStatus ?? TaskStatus.todo;
    _priority = t?.priority ?? TaskPriority.medium;
    _assigneeIds = {...(t?.assigneeIds ?? const [])};
    _due = t?.dueDate;
    _tags = [...(t?.tags ?? const [])];
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _tagInput.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(tasksRepoProvider);
      final ids = _assigneeIds.toList();
      if (_isNew) {
        await repo.create(
          title: _title.text.trim(),
          description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
          status: _status,
          priority: _priority,
          assigneeIds: ids,
          dueDate: _due,
          tags: _tags,
        );
      } else {
        await repo.update(widget.task!.id, {
          'title': _title.text.trim(),
          'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
          'status': _status.db,
          'priority': _priority.db,
          'assignee_ids': ids,
          // Keep legacy single column in sync for any old reader.
          'assignee_id': ids.isEmpty ? null : ids.first,
          'due_date': _due?.toIso8601String().split('T').first,
          'tags': _tags,
        });
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    if (widget.task == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final errorColor = Theme.of(dialogCtx).colorScheme.error;
        return AlertDialog(
          title: const Text('Delete this task?'),
          content: const Text('This cannot be undone.'),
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
    await ref.read(tasksRepoProvider).delete(widget.task!.id);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _pickAssignees() async {
    final members = await ref.read(allMembersProvider.future);
    if (!mounted) return;
    // Make a working copy so cancel doesn't apply changes.
    final working = {..._assigneeIds};
    final saved = await showModalBottomSheet<Set<String>?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (innerCtx, setSheetState) {
          final scheme = Theme.of(innerCtx).colorScheme;
          return SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
                  child: Row(
                    children: [
                      Icon(Icons.group_outlined, color: scheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('Assign to',
                            style: Theme.of(innerCtx)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700)),
                      ),
                      if (working.isNotEmpty)
                        TextButton(
                          onPressed: () =>
                              setSheetState(() => working.clear()),
                          child: const Text('Clear'),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Pick one or more teammates. Their avatars show on the task card.',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    children: [
                      for (final m in members)
                        CheckboxListTile(
                          value: working.contains(m.id),
                          onChanged: (v) {
                            setSheetState(() {
                              if (v == true) {
                                working.add(m.id);
                              } else {
                                working.remove(m.id);
                              }
                            });
                          },
                          controlAffinity: ListTileControlAffinity.trailing,
                          secondary: MemberAvatar(
                              member: m, size: 32, showTooltip: false),
                          title: Text(m.displayName),
                          subtitle: Text(m.email),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(sheetCtx).pop(),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: () =>
                              Navigator.of(sheetCtx).pop(working),
                          icon: const Icon(Icons.check_rounded),
                          label: Text(
                            working.isEmpty
                                ? 'Unassign'
                                : 'Save (${working.length})',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (saved != null) {
      setState(() => _assigneeIds = saved);
    }
  }

  void _addTagFromInput() {
    final t = _tagInput.text.trim();
    if (t.isEmpty) return;
    if (!_tags.contains(t)) setState(() => _tags.add(t));
    _tagInput.clear();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final allMembers =
        ref.watch(allMembersProvider).valueOrNull ?? const <Member>[];
    final assignees = <Member?>[];
    for (final id in _assigneeIds) {
      Member? found;
      for (final m in allMembers) {
        if (m.id == id) {
          found = m;
          break;
        }
      }
      assignees.add(found);
    }

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Column(
            children: [
              // Grab handle
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isNew ? 'New task' : 'Edit task',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    if (!_isNew)
                      IconButton(
                        tooltip: 'Delete',
                        onPressed: _delete,
                        icon: Icon(Icons.delete_outline, color: scheme.error),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  children: [
                    TextField(
                      controller: _title,
                      autofocus: _isNew,
                      style: Theme.of(context).textTheme.titleMedium,
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        hintText: 'What needs to be done?',
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _desc,
                      minLines: 3,
                      maxLines: 8,
                      decoration: const InputDecoration(
                        labelText: 'Description',
                        alignLabelWithHint: true,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ─── Status ───
                    const _SectionLabel('Status'),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SegmentedButton<TaskStatus>(
                        segments: [
                          for (final s in TaskStatus.values)
                            ButtonSegment(value: s, label: Text(s.label)),
                        ],
                        selected: {_status},
                        onSelectionChanged: (s) =>
                            setState(() => _status = s.first),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ─── Priority ───
                    const _SectionLabel('Priority'),
                    SegmentedButton<TaskPriority>(
                      segments: [
                        for (final p in TaskPriority.values)
                          ButtonSegment(value: p, label: Text(p.label)),
                      ],
                      selected: {_priority},
                      onSelectionChanged: (s) =>
                          setState(() => _priority = s.first),
                    ),
                    const SizedBox(height: 20),

                    // ─── Assignees (multi) ───
                    const _SectionLabel('Assignees'),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _pickAssignees,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            if (assignees.isEmpty)
                              const MemberAvatar(
                                  size: 32, showTooltip: false)
                            else
                              MemberAvatarStack(
                                members: assignees,
                                size: 32,
                                maxVisible: 4,
                              ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    assignees.isEmpty
                                        ? 'Unassigned'
                                        : '${assignees.length} '
                                            '${assignees.length == 1 ? "teammate" : "teammates"}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          fontWeight: assignees.isEmpty
                                              ? FontWeight.w400
                                              : FontWeight.w600,
                                        ),
                                  ),
                                  Text(
                                    assignees.isEmpty
                                        ? 'Tap to assign one or more'
                                        : assignees
                                            .map((m) =>
                                                m?.displayName ?? 'Unknown')
                                            .join(', '),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                            color: scheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right,
                                color: scheme.onSurfaceVariant),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ─── Due date ───
                    const _SectionLabel('Due date'),
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () async {
                        final d = await showDatePicker(
                          context: context,
                          firstDate:
                              DateTime.now().subtract(const Duration(days: 1)),
                          lastDate:
                              DateTime.now().add(const Duration(days: 365 * 3)),
                          initialDate: _due ?? DateTime.now(),
                        );
                        if (d != null) setState(() => _due = d);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_today_outlined, size: 18),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(_due == null
                                  ? 'No due date'
                                  : formatDate(_due)),
                            ),
                            if (_due != null)
                              IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () => setState(() => _due = null),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ─── Tags ───
                    const _SectionLabel('Tags'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in _tags)
                          Chip(
                            label: Text(t),
                            onDeleted: () =>
                                setState(() => _tags.remove(t)),
                            visualDensity: VisualDensity.compact,
                          ),
                        SizedBox(
                          width: 140,
                          child: TextField(
                            controller: _tagInput,
                            decoration: const InputDecoration(
                              hintText: '+ add tag',
                              isDense: true,
                            ),
                            onSubmitted: (_) => _addTagFromInput(),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                )
                              : const Icon(Icons.check),
                          label: Text(_isNew ? 'Create task' : 'Save changes'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  // ignore: unused_element_parameter
  const _SectionLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              letterSpacing: 1.2,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}
