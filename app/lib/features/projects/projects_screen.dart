import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../widgets/loading_view.dart';
import 'project_model.dart';
import 'project_stats_provider.dart';
import 'projects_repository.dart';
import 'widgets/finance_widgets.dart';

class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projectsAsync = ref.watch(projectsListProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        title: const Text('Projects',
            style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.3)),
        scrolledUnderElevation: 0.5,
        backgroundColor: scheme.surface,
        actions: [
          IconButton(
            onPressed: () => ref.invalidate(projectsListProvider),
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateSheet(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New project'),
      ),
      body: projectsAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(projectsListProvider),
        ),
        data: (projects) {
          if (projects.isEmpty) {
            return EmptyView(
              title: 'No projects yet',
              subtitle: 'Create your first project to get started.',
              action: FilledButton.icon(
                onPressed: () => _showCreateSheet(context, ref),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New project'),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(projectsListProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                _PortfolioHeader(projects: projects),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Text('All projects',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurfaceVariant,
                              letterSpacing: 0.2,
                            )),
                    const Spacer(),
                    Text(
                      '${projects.length} total',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < projects.length; i++) ...[
                  _ProjectCard(project: projects[i]),
                  if (i != projects.length - 1) const SizedBox(height: 10),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showCreateSheet(BuildContext context, WidgetRef ref) async {
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _CreateProjectSheet(),
    );
    if (created == true) ref.invalidate(projectsListProvider);
  }
}

/// Top-of-list summary card: aggregate revenue / cost / profit across all
/// projects. Reads from [projectSummariesProvider] so numbers stay in sync
/// with whatever the breakdowns roll up to.
class _PortfolioHeader extends ConsumerWidget {
  const _PortfolioHeader({required this.projects});
  final List<Project> projects;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final summaries =
        ref.watch(projectSummariesProvider).valueOrNull ?? const {};

    num revenue = 0;
    num cost = 0;
    var activeCount = 0;

    for (final p in projects) {
      final s = summaries[p.id];
      if (s != null) {
        revenue += s.revenue;
        cost += s.totalCost;
      } else {
        // RPC hasn't replied yet — fall back to whatever's on the project.
        if (p.clientAmount != null) revenue += p.clientAmount!;
        if (p.materialCost != null) cost += p.materialCost!;
      }
      if (p.status == 'active') activeCount++;
    }

    final hasFinancials = revenue > 0 || cost > 0;
    final profit = hasFinancials ? revenue - cost : null;
    final margin = (revenue > 0 && profit != null) ? profit / revenue : null;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer.withValues(alpha: 0.55),
            scheme.surfaceContainerHigh,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.account_balance_wallet_outlined,
                    size: 16, color: scheme.primary),
              ),
              const SizedBox(width: 10),
              const FieldLabel('PORTFOLIO'),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$activeCount active · ${projects.length} total',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            hasFinancials ? 'Net profit' : 'Add amounts to track P&L',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                hasFinancials
                    ? formatMoneySigned(profit, compact: false)
                    : '—',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: profitColor(context, profit),
                  height: 1.1,
                ),
              ),
              if (margin != null) ...[
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: ProfitPill(profit: profit, margin: margin),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: MoneyBlock(
                  label: 'REVENUE',
                  value: hasFinancials ? revenue : null,
                  color: scheme.onSurface,
                  fontSize: 17,
                ),
              ),
              Container(
                width: 1,
                height: 32,
                color: scheme.outlineVariant.withValues(alpha: 0.6),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: MoneyBlock(
                  label: 'COST',
                  value: hasFinancials ? cost : null,
                  color: scheme.onSurface,
                  fontSize: 17,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProjectCard extends ConsumerWidget {
  const _ProjectCard({required this.project});
  final Project project;

  Color _statusColor(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return switch (project.status) {
      'active' => s.primary,
      'on_hold' => s.tertiary,
      'completed' => const Color(0xFF1B8754),
      'cancelled' => s.error,
      _ => s.outline,
    };
  }

  String _statusLabel() {
    return switch (project.status) {
      'on_hold' => 'On hold',
      _ => project.status[0].toUpperCase() + project.status.substring(1),
    };
  }

  IconData _priorityIcon() {
    return switch (project.priority) {
      'high' => Icons.priority_high_rounded,
      'low' => Icons.south_rounded,
      _ => Icons.drag_handle_rounded,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final statusC = _statusColor(context);
    final stats = ref.watch(projectStatsProvider(project.id));
    final revenue = stats.revenue > 0
        ? stats.revenue
        : project.clientAmount; // fallback for unloaded RPC
    final cost = stats.totalCost > 0
        ? stats.totalCost
        : project.materialCost;
    final hasFinancials =
        (revenue ?? 0) > 0 || (cost ?? 0) > 0;
    final profit = (revenue != null && cost != null)
        ? revenue - cost
        : (hasFinancials ? (revenue ?? 0) - (cost ?? 0) : null);

    return Material(
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: InkWell(
        onTap: () => context.go('/projects/${project.id}'),
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 28,
                    decoration: BoxDecoration(
                      color: statusC,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          project.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(Icons.circle, size: 6, color: statusC),
                            const SizedBox(width: 5),
                            Text(
                              _statusLabel(),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: statusC,
                              ),
                            ),
                            Text(
                              '  ·  ${formatRelative(project.updatedAt)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (project.priority == 'high')
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(_priorityIcon(),
                          size: 14, color: scheme.error),
                    ),
                  Icon(Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant),
                ],
              ),
              if (project.description?.isNotEmpty ?? false) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 18),
                  child: Text(
                    project.description!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: hasFinancials
                    ? Row(
                        children: [
                          Expanded(
                            child: MoneyBlock(
                              label: 'REVENUE',
                              value: revenue,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: MoneyBlock(
                              label: 'COST',
                              value: cost,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FieldLabel(
                                  profit == null
                                      ? 'PROFIT'
                                      : (profit >= 0 ? 'PROFIT' : 'LOSS'),
                                  color: profitColor(context, profit),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  formatMoneySigned(profit, compact: true),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: profitColor(context, profit),
                                    height: 1.1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Icon(Icons.info_outline_rounded,
                              size: 14, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 8),
                          Text(
                            'Add revenue & cost to track profit',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateProjectSheet extends ConsumerStatefulWidget {
  const _CreateProjectSheet();

  @override
  ConsumerState<_CreateProjectSheet> createState() =>
      _CreateProjectSheetState();
}

class _CreateProjectSheetState extends ConsumerState<_CreateProjectSheet> {
  final _name = TextEditingController();
  final _desc = TextEditingController();
  final _client = TextEditingController();
  final _cost = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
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
      await ref.read(projectsRepoProvider).create(
            name: _name.text.trim(),
            description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
            clientAmount: _parseAmount(_client.text),
            materialCost: _parseAmount(_cost.text),
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final scheme = Theme.of(context).colorScheme;
    final client = _parseAmount(_client.text);
    final cost = _parseAmount(_cost.text);
    final profit =
        (client != null && cost != null) ? client - cost : null;

    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 6, bottom: 14),
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text('New project',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    )),
            const SizedBox(height: 4),
            Text(
              'Quote, cost and profit can be tracked as you go.',
              style: TextStyle(
                fontSize: 12.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Project name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _desc,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 18),
            const FieldLabel('FINANCIALS'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _client,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Client pays',
                      prefixText: '₹  ',
                      border: OutlineInputBorder(),
                      helperText: 'Revenue',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _cost,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Raw material',
                      prefixText: '₹  ',
                      border: OutlineInputBorder(),
                      helperText: 'Cost',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: profit == null
                  ? const SizedBox.shrink()
                  : Container(
                      key: ValueKey(profit),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: profitSurface(context, profit),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            profit >= 0
                                ? Icons.trending_up
                                : Icons.trending_down,
                            color: profitColor(context, profit),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            profit >= 0 ? 'Estimated profit' : 'Estimated loss',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: profitColor(context, profit),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            formatMoneySigned(profit, compact: false),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              color: profitColor(context, profit),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create project',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ],
        ),
      ),
    );
  }
}
