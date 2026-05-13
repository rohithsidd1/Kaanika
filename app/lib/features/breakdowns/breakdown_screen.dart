import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/loading_view.dart';
import '../projects/project_stats_provider.dart';
import '../projects/widgets/finance_widgets.dart';
import 'ai_edit_sheet.dart';
import 'breakdown_models.dart';
import 'breakdown_tree_widget.dart';
import 'breakdowns_repository.dart';

class BreakdownScreen extends ConsumerWidget {
  const BreakdownScreen({super.key, required this.breakdownId});
  final String breakdownId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bdAsync = ref.watch(breakdownStreamProvider(breakdownId));
    final nodesAsync = ref.watch(breakdownNodesStreamProvider(breakdownId));
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0.5,
        title: bdAsync.maybeWhen(
          data: (b) => Text(b.name,
              style: const TextStyle(
                  fontWeight: FontWeight.w700, letterSpacing: -0.3)),
          orElse: () => const Text('Breakdown'),
        ),
        actions: [
          bdAsync.maybeWhen(
            data: (b) => Row(
              children: [
                IconButton(
                  tooltip: 'Edit order',
                  icon: const Icon(Icons.tune_rounded),
                  onPressed: () => _editOrder(context, ref, b),
                ),
                IconButton(
                  tooltip: 'Edit with AI',
                  icon: const Icon(Icons.auto_awesome_rounded),
                  onPressed: () => showAiEditSheet(
                    context: context,
                    ref: ref,
                    breakdownId: breakdownId,
                    projectId: b.projectId,
                  ),
                ),
                const SizedBox(width: 4),
              ],
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: bdAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (breakdown) => nodesAsync.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(error: e),
          data: (nodes) {
            final tree = buildTree(nodes, quantity: breakdown.quantity);
            final totals = computeNamedTotals(tree);
            final econ = computeEconomics(
              breakdown: breakdown,
              tree: tree,
              namedTotals: totals,
            );

            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: _OrderHeader(
                      breakdown: breakdown,
                      onTap: () => _editOrder(context, ref, breakdown),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: _PnLCard(econ: econ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Row(
                      children: [
                        Icon(Icons.list_alt_rounded,
                            size: 16, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 6),
                        Text('Cost breakdown',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.1,
                                )),
                        const Spacer(),
                        FilledButton.tonalIcon(
                          onPressed: () => _addRootNode(context, ref),
                          icon: const Icon(Icons.add_rounded, size: 16),
                          label: const Text('Add row'),
                        ),
                      ],
                    ),
                  ),
                ),
                if (tree.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyCostState(
                      onAdd: () => _addRootNode(context, ref),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 96),
                    sliver: SliverToBoxAdapter(
                      child: BreakdownTreeWidget(
                        tree: tree,
                        totals: totals,
                        breakdownId: breakdownId,
                        quantity: breakdown.quantity,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addRootNode(context, ref),
        child: const Icon(Icons.add_rounded),
      ),
    );
  }

  Future<void> _addRootNode(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<NodeFormResult>(
      context: context,
      builder: (_) => const NodeFormDialog(title: 'Add row'),
    );
    if (result == null) return;
    await ref.read(breakdownsRepoProvider).insertNode(
          breakdownId: breakdownId,
          parentId: null,
          name: result.name,
          value: result.value,
          valuePerPiece: result.valuePerPiece,
          formula: result.formula,
          type: result.type,
        );
    ref.invalidate(projectSummariesProvider);
  }

  Future<void> _editOrder(
      BuildContext context, WidgetRef ref, Breakdown breakdown) async {
    final scheme = Theme.of(context).colorScheme;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _EditOrderSheet(breakdown: breakdown),
    );
  }
}

// ────────────────────────────────────────────────────────────
// Order header — quantity × price/piece = revenue
// ────────────────────────────────────────────────────────────
class _OrderHeader extends StatelessWidget {
  const _OrderHeader({required this.breakdown, required this.onTap});
  final Breakdown breakdown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasPrice = breakdown.pricePerPiece != null;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
            border:
                Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.inventory_2_outlined,
                    size: 16, color: scheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FieldLabel('ORDER'),
                    const SizedBox(height: 4),
                    if (!hasPrice)
                      Text(
                        'Tap to set quantity & price/piece',
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      )
                    else
                      Row(
                        children: [
                          _Pill(
                            label: '${breakdown.quantity} pcs',
                            icon: Icons.numbers_rounded,
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.close_rounded,
                              size: 12, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 6),
                          _Pill(
                            label: '${formatMoney(breakdown.pricePerPiece)}/pc',
                            icon: Icons.attach_money_rounded,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.icon});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: scheme.onSurfaceVariant),
          const SizedBox(width: 3),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────
// P&L card — revenue, cost, profit, margin
// ────────────────────────────────────────────────────────────
class _PnLCard extends StatelessWidget {
  const _PnLCard({required this.econ});
  final BreakdownEconomics econ;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final profit = econ.profit;
    final pColor = profitColor(context, profit);

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer.withValues(alpha: 0.55),
            scheme.surfaceContainerHigh,
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const FieldLabel('PROFIT & LOSS'),
              const Spacer(),
              if (econ.margin != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: pColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${formatPercent(econ.margin)} margin',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: pColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            econ.profit == null ? '—' : formatMoneySigned(profit),
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: pColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            econ.profit == null
                ? 'Add price per piece to see net profit'
                : 'net profit on this order',
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  label: 'REVENUE',
                  big: formatMoney(econ.revenue),
                  small: econ.pricePerPiece == null
                      ? '—'
                      : '${formatMoney(econ.pricePerPiece)}/pc',
                ),
              ),
              _Divider(),
              Expanded(
                child: _Stat(
                  label: 'COST',
                  big: formatMoney(econ.totalCost),
                  small: econ.quantity == 0
                      ? '—'
                      : '${formatMoney(econ.costPerPiece)}/pc',
                ),
              ),
              _Divider(),
              Expanded(
                child: _Stat(
                  label: 'PROFIT / PC',
                  big: econ.profitPerPiece == null
                      ? '—'
                      : formatMoneySigned(econ.profitPerPiece),
                  small: '${econ.quantity} pcs',
                  color: profitColor(context, econ.profitPerPiece),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.big,
    required this.small,
    this.color,
  });
  final String label;
  final String big;
  final String small;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label),
        const SizedBox(height: 4),
        Text(
          big,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: color ?? scheme.onSurface,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          small,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            color: scheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 36,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.5),
    );
  }
}

// ────────────────────────────────────────────────────────────
// Empty cost state
// ────────────────────────────────────────────────────────────
class _EmptyCostState extends StatelessWidget {
  const _EmptyCostState({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.primaryContainer,
              ),
              child: Icon(Icons.account_tree_outlined,
                  color: scheme.onPrimaryContainer, size: 32),
            ),
            const SizedBox(height: 14),
            Text('No cost rows yet',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Add per-piece raw materials (e.g. ₹50/pc) or fixed costs.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add row'),
            ),
            const SizedBox(height: 8),
            Text(
              'Tip: tap the ✨ icon to generate the whole list with AI',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────
// Edit order sheet (quantity + price/piece)
// ────────────────────────────────────────────────────────────
class _EditOrderSheet extends ConsumerStatefulWidget {
  const _EditOrderSheet({required this.breakdown});
  final Breakdown breakdown;
  @override
  ConsumerState<_EditOrderSheet> createState() => _EditOrderSheetState();
}

class _EditOrderSheetState extends ConsumerState<_EditOrderSheet> {
  late final TextEditingController _name;
  late final TextEditingController _qty;
  late final TextEditingController _price;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.breakdown.name);
    _qty = TextEditingController(text: '${widget.breakdown.quantity}');
    _price = TextEditingController(
        text: widget.breakdown.pricePerPiece?.toString() ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final qty = int.tryParse(_qty.text.trim()) ?? widget.breakdown.quantity;
    final price = _price.text.trim().isEmpty
        ? null
        : num.tryParse(_price.text.trim());
    setState(() => _saving = true);
    try {
      await ref.read(breakdownsRepoProvider).updateBreakdown(
        widget.breakdown.id,
        {
          'name': _name.text.trim().isEmpty ? 'Breakdown' : _name.text.trim(),
          'quantity': qty < 1 ? 1 : qty,
          'price_per_piece': price,
        },
      );
      ref.invalidate(projectSummariesProvider);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final qty = int.tryParse(_qty.text.trim()) ?? widget.breakdown.quantity;
    final price = num.tryParse(_price.text.trim());
    final revenue = (price != null) ? price * qty : null;

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.tune_rounded, color: scheme.primary),
                      const SizedBox(width: 8),
                      Text('Edit order',
                          style: Theme.of(context).textTheme.titleLarge),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _name,
                    decoration:
                        const InputDecoration(labelText: 'Breakdown name'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _qty,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Quantity (pieces)',
                            prefixIcon: Icon(Icons.numbers_rounded, size: 18),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _price,
                          keyboardType:
                              const TextInputType.numberWithOptions(
                                  decimal: true),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Price / piece (₹)',
                            prefixIcon:
                                Icon(Icons.attach_money_rounded, size: 18),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.payments_rounded,
                            color: scheme.primary, size: 18),
                        const SizedBox(width: 10),
                        const FieldLabel('REVENUE'),
                        const Spacer(),
                        Text(
                          revenue == null ? '—' : formatMoney(revenue),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.check_rounded),
                          label: const Text('Save'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
