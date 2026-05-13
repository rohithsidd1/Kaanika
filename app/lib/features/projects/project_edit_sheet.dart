import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/supabase_client.dart';
import 'project_model.dart';
import 'project_stats_provider.dart';
import 'projects_repository.dart';
import 'widgets/finance_widgets.dart';

class ProjectEditSheet extends ConsumerStatefulWidget {
  const ProjectEditSheet({super.key, required this.project});
  final Project project;

  @override
  ConsumerState<ProjectEditSheet> createState() => _ProjectEditSheetState();
}

class _ProjectEditSheetState extends ConsumerState<ProjectEditSheet> {
  late final TextEditingController _name;
  late final TextEditingController _desc;
  late final TextEditingController _client;
  late final TextEditingController _cost;
  late String _status;
  late String _priority;
  DateTime? _start;
  DateTime? _end;
  bool _saving = false;
  bool _rewriting = false;

  static const _statuses = ['active', 'on_hold', 'completed', 'cancelled'];
  static const _priorities = ['low', 'medium', 'high'];

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.project.name);
    _desc = TextEditingController(text: widget.project.description ?? '');
    _client = TextEditingController(
      text: widget.project.clientAmount == null
          ? ''
          : widget.project.clientAmount!
              .toStringAsFixed(widget.project.clientAmount! % 1 == 0 ? 0 : 2),
    );
    _cost = TextEditingController(
      text: widget.project.materialCost == null
          ? ''
          : widget.project.materialCost!
              .toStringAsFixed(widget.project.materialCost! % 1 == 0 ? 0 : 2),
    );
    _status = widget.project.status;
    _priority = widget.project.priority;
    _start = widget.project.startDate;
    _end = widget.project.endDate;
    _client.addListener(() => setState(() {}));
    _cost.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    _client.dispose();
    _cost.dispose();
    super.dispose();
  }

  num? _parseAmount(String s) {
    final cleaned = s.replaceAll(',', '').replaceAll('₹', '').trim();
    if (cleaned.isEmpty) return null;
    return num.tryParse(cleaned);
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return;
    setState(() => _saving = true);
    try {
      await ref.read(projectsRepoProvider).update(widget.project.id, {
        'name': _name.text.trim(),
        'description':
            _desc.text.trim().isEmpty ? null : _desc.text.trim(),
        'status': _status,
        'priority': _priority,
        'start_date': _start?.toIso8601String().split('T').first,
        'end_date': _end?.toIso8601String().split('T').first,
        'client_amount': _parseAmount(_client.text),
        'material_cost': _parseAmount(_cost.text),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _aiRewriteDescription() async {
    final hint = _name.text.trim();
    if (hint.isEmpty) return;
    setState(() => _rewriting = true);
    try {
      final res = await SupabaseService.client.functions.invoke(
        'ai-rewrite-text',
        body: {
          'kind': 'project_description',
          'name': hint,
          'current': _desc.text.trim(),
        },
      );
      final data = res.data;
      if (data is Map && data['text'] is String) {
        setState(() => _desc.text = data['text'] as String);
      } else if (data is Map && data['error'] != null) {
        throw Exception(data['error']);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('AI rewrite failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _rewriting = false);
    }
  }

  Future<void> _delete() async {
    // CRITICAL: use the dialog builder's context (dialogCtx) for the dialog's
    // own buttons. If we use `this.context` from the State, a re-paint or
    // realtime invalidation that briefly detaches the State will make the
    // tap-handler throw "widget unmounted" — and the dialog never closes.
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final errorColor = Theme.of(dialogCtx).colorScheme.error;
        return AlertDialog(
          title: const Text('Delete this project?'),
          content: const Text(
            'All breakdowns, tasks, and data inside this project will be removed. This cannot be undone.',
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

    // Capture before the await — `context` becomes unsafe after.
    final messenger = mounted ? ScaffoldMessenger.maybeOf(context) : null;

    try {
      await ref.read(projectsRepoProvider).delete(widget.project.id);
      // Refresh anything that might still show the deleted project.
      ref.invalidate(projectsListProvider);
      if (mounted) Navigator.of(context).pop('deleted');
    } catch (e) {
      if (messenger != null) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Delete failed: $e'),
            duration: const Duration(seconds: 8),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final client = _parseAmount(_client.text);
    final cost = _parseAmount(_cost.text);
    final hasFinancials = client != null || cost != null;
    final profit =
        (client != null && cost != null) ? client - cost : null;
    final margin =
        (profit != null && client != null && client != 0) ? profit / client : null;

    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.97,
      expand: false,
      builder: (context, controller) {
        return Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Column(
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(top: 10, bottom: 6),
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Edit project',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                              )),
                    ),
                    IconButton(
                      tooltip: 'Delete project',
                      onPressed: _delete,
                      icon:
                          Icon(Icons.delete_outline_rounded, color: scheme.error),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  children: [
                    // ── Financial summary preview (sticky-feeling top section)
                    _FinancialEditorCard(
                      revenue: client,
                      cost: cost,
                      profit: profit,
                      margin: margin,
                      hasAny: hasFinancials,
                      clientCtrl: _client,
                      costCtrl: _cost,
                      breakdownCount: ref
                              .watch(projectStatsProvider(widget.project.id))
                              .breakdownCount,
                    ),
                    const SizedBox(height: 22),
                    const FieldLabel('PROJECT'),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _name,
                      style: Theme.of(context).textTheme.titleMedium,
                      decoration: const InputDecoration(
                        labelText: 'Project name',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Stack(
                      alignment: Alignment.topRight,
                      children: [
                        TextField(
                          controller: _desc,
                          minLines: 4,
                          maxLines: 10,
                          decoration: const InputDecoration(
                            labelText: 'Description',
                            border: OutlineInputBorder(),
                            alignLabelWithHint: true,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 6, right: 6),
                          child: TextButton.icon(
                            onPressed:
                                _rewriting ? null : _aiRewriteDescription,
                            icon: _rewriting
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.auto_awesome_rounded,
                                    size: 16),
                            label: Text(
                              _rewriting ? 'AI…' : 'Rewrite',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    const FieldLabel('STATUS'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final s in _statuses)
                          ChoiceChip(
                            label: Text(switch (s) {
                              'on_hold' => 'On hold',
                              _ => s[0].toUpperCase() + s.substring(1),
                            }),
                            selected: _status == s,
                            onSelected: (_) => setState(() => _status = s),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const FieldLabel('PRIORITY'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final p in _priorities)
                          ChoiceChip(
                            label: Text(p[0].toUpperCase() + p.substring(1)),
                            selected: _priority == p,
                            onSelected: (_) => setState(() => _priority = p),
                          ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    const FieldLabel('TIMELINE'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _DateButton(
                            label: 'Start',
                            value: _start,
                            onPick: (d) => setState(() => _start = d),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _DateButton(
                            label: 'End',
                            value: _end,
                            onPick: (d) => setState(() => _end = d),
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
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2),
                                )
                              : const Icon(Icons.check_rounded),
                          label: const Text('Save changes',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 14)),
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

/// Top section of the edit sheet: financial inputs + live profit/loss preview.
class _FinancialEditorCard extends StatelessWidget {
  const _FinancialEditorCard({
    required this.revenue,
    required this.cost,
    required this.profit,
    required this.margin,
    required this.hasAny,
    required this.clientCtrl,
    required this.costCtrl,
    this.breakdownCount = 0,
  });
  final num? revenue;
  final num? cost;
  final num? profit;
  final double? margin;
  final bool hasAny;
  // When the project has breakdowns, these inputs are a fallback only —
  // the actual revenue/cost come from rolling up the breakdowns.
  final int breakdownCount;
  final TextEditingController clientCtrl;
  final TextEditingController costCtrl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.surfaceContainerHigh,
            scheme.surfaceContainerLow,
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.calculate_outlined,
                  size: 16, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              const FieldLabel('FINANCIALS'),
              const Spacer(),
              if (profit != null)
                ProfitPill(profit: profit, margin: margin),
            ],
          ),
          if (breakdownCount > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome_rounded,
                      size: 14, color: scheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Auto-synced from $breakdownCount '
                      '${breakdownCount == 1 ? "breakdown" : "breakdowns"}. '
                      'Numbers below are a manual fallback.',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: !hasAny
                ? Padding(
                    key: const ValueKey('hint'),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'Enter what the client pays and what raw materials cost. Profit updates live.',
                      style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                          height: 1.4),
                    ),
                  )
                : Column(
                    key: ValueKey('summary_${profit?.toString() ?? "x"}'),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profit == null
                            ? 'Awaiting both values'
                            : (profit! >= 0 ? 'Profit' : 'Loss'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        profit == null
                            ? '—'
                            : formatMoneySigned(profit, compact: false),
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: profitColor(context, profit),
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: clientCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Client pays',
                    helperText: 'Revenue',
                    prefixText: '₹  ',
                    filled: true,
                    fillColor: scheme.surface,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: costCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Raw material',
                    helperText: 'Cost',
                    prefixText: '₹  ',
                    filled: true,
                    fillColor: scheme.surface,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DateButton extends StatelessWidget {
  const _DateButton({required this.label, this.value, required this.onPick});
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          firstDate: DateTime.now().subtract(const Duration(days: 365 * 5)),
          lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
          initialDate: value ?? DateTime.now(),
        );
        if (d != null) onPick(d);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FieldLabel(label.toUpperCase()),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.calendar_today_rounded,
                    size: 14, color: scheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(value == null ? 'Pick date' : formatDate(value),
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w600)),
                ),
                if (value != null)
                  GestureDetector(
                    onTap: () => onPick(null),
                    child: Icon(Icons.close_rounded,
                        size: 16, color: scheme.onSurfaceVariant),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
