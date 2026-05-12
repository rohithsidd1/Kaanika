import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import 'breakdown_models.dart';
import 'breakdowns_repository.dart';

class BreakdownTreeWidget extends ConsumerWidget {
  const BreakdownTreeWidget({
    super.key,
    required this.tree,
    required this.totals,
    required this.breakdownId,
  });
  final List<BreakdownTreeNode> tree;
  final Map<String, num> totals;
  final String breakdownId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 96),
      children: [
        for (final t in tree)
          _NodeRow(
            tree: t,
            totals: totals,
            depth: 0,
            breakdownId: breakdownId,
          ),
      ],
    );
  }
}

class _NodeRow extends ConsumerStatefulWidget {
  const _NodeRow({
    required this.tree,
    required this.totals,
    required this.depth,
    required this.breakdownId,
  });
  final BreakdownTreeNode tree;
  final Map<String, num> totals;
  final int depth;
  final String breakdownId;

  @override
  ConsumerState<_NodeRow> createState() => _NodeRowState();
}

class _NodeRowState extends ConsumerState<_NodeRow> {
  bool _expanded = true;

  Color _typeColor(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return switch (widget.tree.node.type) {
      NodeType.group => s.primary,
      NodeType.formula => s.tertiary,
      NodeType.leaf => s.secondary,
    };
  }

  IconData _typeIcon() {
    return switch (widget.tree.node.type) {
      NodeType.group => Icons.folder_outlined,
      NodeType.formula => Icons.functions,
      NodeType.leaf => Icons.attach_money,
    };
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.tree.node;
    final hasChildren = widget.tree.children.isNotEmpty;
    final value = widget.tree.computeValue(widget.totals);
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: hasChildren ? () => setState(() => _expanded = !_expanded) : null,
          onLongPress: () => _showActions(context),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: EdgeInsets.only(
              left: 8.0 + widget.depth * 18.0,
              right: 8,
              top: 8,
              bottom: 8,
            ),
            child: Row(
              children: [
                if (hasChildren)
                  Icon(
                    _expanded ? Icons.expand_more : Icons.chevron_right,
                    size: 20,
                  )
                else
                  const SizedBox(width: 20),
                Icon(_typeIcon(), size: 16, color: _typeColor(context)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    n.name,
                    style: TextStyle(
                      fontWeight: n.type == NodeType.group
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
                if (n.formula != null && n.type == NodeType.formula)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      n.formula!,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                Text(
                  formatINR(value),
                  style: TextStyle(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    fontWeight: n.type == NodeType.group
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: value == null ? scheme.onSurfaceVariant : null,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.add_circle_outline, size: 18),
                  onPressed: () => _addChild(),
                  tooltip: 'Add child',
                ),
              ],
            ),
          ),
        ),
        if (hasChildren && _expanded)
          for (final c in widget.tree.children)
            _NodeRow(
              tree: c,
              totals: widget.totals,
              depth: widget.depth + 1,
              breakdownId: widget.breakdownId,
            ),
      ],
    );
  }

  Future<void> _addChild() async {
    final result = await showDialog<NodeFormResult>(
      context: context,
      builder: (_) => const NodeFormDialog(title: 'Add child'),
    );
    if (result == null) return;

    // If this node was a leaf with a value, convert it to a group when adding a child.
    if (widget.tree.node.type == NodeType.leaf && widget.tree.children.isEmpty) {
      await ref.read(breakdownsRepoProvider).updateNode(
        widget.tree.node.id,
        {'node_type': 'group', 'value': null},
      );
    }

    await ref.read(breakdownsRepoProvider).insertNode(
          breakdownId: widget.breakdownId,
          parentId: widget.tree.node.id,
          name: result.name,
          value: result.value,
          formula: result.formula,
          type: result.type,
          position: widget.tree.children.length,
        );
  }

  Future<void> _showActions(BuildContext context) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit'),
            onTap: () => Navigator.pop(context, 'edit'),
          ),
          ListTile(
            leading: Icon(Icons.delete_outline,
                color: Theme.of(context).colorScheme.error),
            title: Text('Delete',
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
            onTap: () => Navigator.pop(context, 'delete'),
          ),
        ],
      ),
    );

    if (action == 'edit') {
      final n = widget.tree.node;
      if (!context.mounted) return;
      final result = await showDialog<NodeFormResult>(
        context: context,
        builder: (_) => NodeFormDialog(
          title: 'Edit row',
          initialName: n.name,
          initialValue: n.value,
          initialFormula: n.formula,
          initialType: n.type,
        ),
      );
      if (result != null) {
        await ref.read(breakdownsRepoProvider).updateNode(n.id, {
          'name': result.name,
          'value': result.value,
          'formula': result.formula,
          'node_type': switch (result.type) {
            NodeType.group => 'group',
            NodeType.formula => 'formula',
            NodeType.leaf => 'leaf',
          },
        });
      }
    } else if (action == 'delete') {
      await ref
          .read(breakdownsRepoProvider)
          .deleteNode(widget.tree.node.id);
    }
  }
}

// ============================================================
// Add / edit row dialog
// ============================================================
class NodeFormResult {
  NodeFormResult({
    required this.name,
    this.value,
    this.formula,
    required this.type,
  });
  final String name;
  final num? value;
  final String? formula;
  final NodeType type;
}

class NodeFormDialog extends StatefulWidget {
  const NodeFormDialog({
    super.key,
    required this.title,
    this.initialName,
    this.initialValue,
    this.initialFormula,
    this.initialType,
  });
  final String title;
  final String? initialName;
  final num? initialValue;
  final String? initialFormula;
  final NodeType? initialType;

  @override
  State<NodeFormDialog> createState() => _NodeFormDialogState();
}

class _NodeFormDialogState extends State<NodeFormDialog> {
  late final TextEditingController _name;
  late final TextEditingController _value;
  late final TextEditingController _formula;
  late NodeType _type;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName ?? '');
    _value = TextEditingController(
        text: widget.initialValue == null ? '' : widget.initialValue.toString());
    _formula = TextEditingController(text: widget.initialFormula ?? '');
    _type = widget.initialType ?? NodeType.leaf;
  }

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    _formula.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 12),
              SegmentedButton<NodeType>(
                segments: const [
                  ButtonSegment(value: NodeType.leaf, label: Text('Value')),
                  ButtonSegment(value: NodeType.group, label: Text('Group')),
                  ButtonSegment(
                      value: NodeType.formula, label: Text('Formula')),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
              const SizedBox(height: 12),
              if (_type == NodeType.leaf)
                TextField(
                  controller: _value,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Value (₹)',
                    hintText: 'e.g. 50000',
                  ),
                ),
              if (_type == NodeType.formula)
                TextField(
                  controller: _formula,
                  decoration: const InputDecoration(
                    labelText: 'Formula',
                    hintText: 'e.g. Revenue * 1.07 or sum:Raw Materials',
                  ),
                ),
              if (_type == NodeType.group)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Group rows auto-sum their children.',
                    style: TextStyle(fontStyle: FontStyle.italic),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (_name.text.trim().isEmpty) return;
            Navigator.pop(
              context,
              NodeFormResult(
                name: _name.text.trim(),
                value: _type == NodeType.leaf
                    ? num.tryParse(_value.text.trim())
                    : null,
                formula: _type == NodeType.formula
                    ? (_formula.text.trim().isEmpty
                        ? null
                        : _formula.text.trim())
                    : null,
                type: _type,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
