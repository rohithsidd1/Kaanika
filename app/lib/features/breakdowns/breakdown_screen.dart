import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../widgets/loading_view.dart';
import 'breakdown_tree_widget.dart';
import 'breakdowns_repository.dart';

class BreakdownScreen extends ConsumerWidget {
  const BreakdownScreen({super.key, required this.breakdownId});
  final String breakdownId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bdAsync = ref.watch(breakdownProvider(breakdownId));
    final nodesAsync = ref.watch(breakdownNodesStreamProvider(breakdownId));

    return Scaffold(
      appBar: AppBar(
        title: bdAsync.maybeWhen(
          data: (b) => Text(b.name),
          orElse: () => const Text('Breakdown'),
        ),
      ),
      body: nodesAsync.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(error: e),
        data: (nodes) {
          final tree = buildTree(nodes);
          final totals = computeNamedTotals(tree);
          final grandTotal = totals.values.isEmpty
              ? null
              : tree
                  .map((t) => t.computeValue(totals))
                  .whereType<num>()
                  .fold<num>(0, (a, b) => a + b);

          return Column(
            children: [
              if (grandTotal != null)
                Container(
                  padding: const EdgeInsets.all(16),
                  margin: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.summarize),
                      const SizedBox(width: 12),
                      Text(
                        'Total: ${formatINR(grandTotal)}',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: tree.isEmpty
                    ? const EmptyView(
                        title: 'Empty breakdown',
                        subtitle: 'Tap + to add the first row.',
                      )
                    : BreakdownTreeWidget(
                        tree: tree,
                        totals: totals,
                        breakdownId: breakdownId,
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addRootNode(context, ref),
        child: const Icon(Icons.add),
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
          formula: result.formula,
          type: result.type,
        );
  }
}
