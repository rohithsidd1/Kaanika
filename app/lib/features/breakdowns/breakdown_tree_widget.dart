import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../projects/project_stats_provider.dart';
import '../projects/widgets/finance_widgets.dart';
import 'breakdown_models.dart';
import 'breakdowns_repository.dart';

class BreakdownTreeWidget extends ConsumerWidget {
  const BreakdownTreeWidget({
    super.key,
    required this.tree,
    required this.totals,
    required this.breakdownId,
    required this.quantity,
  });
  final List<BreakdownTreeNode> tree;
  final Map<String, num> totals;
  final String breakdownId;
  final int quantity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        for (int i = 0; i < tree.length; i++) ...[
          _RootSection(
            tree: tree[i],
            totals: totals,
            breakdownId: breakdownId,
            quantity: quantity,
          ),
          if (i != tree.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

/// A root-level group/leaf/formula rendered as a self-contained card.
/// Revenue and Cost sections get semantic tinting; everything else stays neutral.
class _RootSection extends ConsumerStatefulWidget {
  const _RootSection({
    required this.tree,
    required this.totals,
    required this.breakdownId,
    required this.quantity,
  });
  final BreakdownTreeNode tree;
  final Map<String, num> totals;
  final String breakdownId;
  final int quantity;

  @override
  ConsumerState<_RootSection> createState() => _RootSectionState();
}

class _RootSectionState extends ConsumerState<_RootSection> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final n = widget.tree.node;
    final kind =
        n.type == NodeType.group ? classifySection(n.name) : SectionKind.other;

    final value = widget.tree.computeValue(widget.totals);
    final accent = switch (kind) {
      SectionKind.revenue => scheme.primary,
      SectionKind.cost => scheme.tertiary,
      SectionKind.other => (n.type == NodeType.formula)
          ? profitColor(context, value)
          : scheme.onSurfaceVariant,
    };
    final softTint = switch (kind) {
      SectionKind.revenue => scheme.primary.withValues(alpha: 0.10),
      SectionKind.cost => scheme.tertiary.withValues(alpha: 0.10),
      SectionKind.other =>
        scheme.surfaceContainerHighest.withValues(alpha: 0.5),
    };

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border:
            Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _NodeRow(
            tree: widget.tree,
            totals: widget.totals,
            depth: 0,
            breakdownId: widget.breakdownId,
            quantity: widget.quantity,
            expanded: _expanded,
            onExpand: () => setState(() => _expanded = !_expanded),
            accent: accent,
            headerTint: softTint,
            isRoot: true,
          ),
          if (widget.tree.children.isNotEmpty && _expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Column(
                children: [
                  for (final c in widget.tree.children)
                    _NodeRow(
                      tree: c,
                      totals: widget.totals,
                      depth: 1,
                      breakdownId: widget.breakdownId,
                      quantity: widget.quantity,
                      accent: accent,
                      isRoot: false,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _NodeRow extends ConsumerStatefulWidget {
  const _NodeRow({
    required this.tree,
    required this.totals,
    required this.depth,
    required this.breakdownId,
    required this.quantity,
    required this.accent,
    this.headerTint,
    this.expanded,
    this.onExpand,
    required this.isRoot,
  });
  final BreakdownTreeNode tree;
  final Map<String, num> totals;
  final int depth;
  final String breakdownId;
  final int quantity;
  final Color accent;
  final Color? headerTint;
  final bool? expanded;
  final VoidCallback? onExpand;
  final bool isRoot;

  @override
  ConsumerState<_NodeRow> createState() => _NodeRowState();
}

class _NodeRowState extends ConsumerState<_NodeRow> {
  bool _localExpanded = true;

  bool get _isExpanded => widget.expanded ?? _localExpanded;

  void _toggle() {
    if (widget.onExpand != null) {
      widget.onExpand!();
    } else {
      setState(() => _localExpanded = !_localExpanded);
    }
  }

  IconData _typeIcon() {
    return switch (widget.tree.node.type) {
      NodeType.group => Icons.folder_rounded,
      NodeType.formula => Icons.functions_rounded,
      NodeType.leaf => Icons.circle,
    };
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.tree.node;
    final hasChildren = widget.tree.children.isNotEmpty;
    final value = widget.tree.computeValue(widget.totals);
    final scheme = Theme.of(context).colorScheme;

    final isFormula = n.type == NodeType.formula;
    final valueColor = isFormula
        ? profitColor(context, value)
        : (value == null ? scheme.onSurfaceVariant : scheme.onSurface);

    final isPerPiece =
        n.type == NodeType.leaf && n.valuePerPiece != null;

    final row = InkWell(
      onTap: hasChildren ? _toggle : _edit,
      onLongPress: () => _showActions(context),
      borderRadius: BorderRadius.circular(widget.isRoot ? 16 : 10),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          widget.isRoot ? 14 : 12,
          widget.isRoot ? 14 : 10,
          8,
          widget.isRoot ? 14 : 10,
        ),
        child: Row(
          children: [
            if (hasChildren && widget.isRoot)
              Icon(
                _isExpanded
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.chevron_right_rounded,
                size: 22,
                color: scheme.onSurfaceVariant,
              ),
            if (hasChildren && widget.isRoot) const SizedBox(width: 4),
            Container(
              width: widget.isRoot ? 28 : 20,
              height: widget.isRoot ? 28 : 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: widget.accent
                    .withValues(alpha: widget.isRoot ? 0.18 : 0.0),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                _typeIcon(),
                size: widget.isRoot ? 14 : (n.type == NodeType.leaf ? 6 : 13),
                color: widget.accent,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    n.name,
                    style: TextStyle(
                      fontSize: widget.isRoot ? 15 : 13.5,
                      fontWeight:
                          widget.isRoot ? FontWeight.w700 : FontWeight.w500,
                      letterSpacing: widget.isRoot ? -0.2 : 0,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (isFormula && n.formula != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      n.formula!,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                  if (isPerPiece) ...[
                    const SizedBox(height: 2),
                    Text(
                      '${formatMoney(n.valuePerPiece)} × ${widget.quantity} pcs',
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (isPerPiece)
                  Text(
                    '${formatMoney(n.valuePerPiece)}/pc',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                Text(
                  formatMoney(value),
                  style: TextStyle(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    fontWeight:
                        widget.isRoot ? FontWeight.w800 : FontWeight.w600,
                    fontSize: widget.isRoot ? 16 : 14,
                    color: valueColor,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 4),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.edit_outlined,
                  size: 17, color: scheme.onSurfaceVariant),
              onPressed: _edit,
              tooltip: 'Edit row',
            ),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.add_circle_outline_rounded,
                  size: 18, color: scheme.onSurfaceVariant),
              onPressed: _addChild,
              tooltip: 'Add child',
            ),
          ],
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.isRoot && widget.headerTint != null)
          Container(
            decoration: BoxDecoration(
              color: widget.headerTint,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
              ),
            ),
            child: row,
          )
        else
          row,
        if (hasChildren && _isExpanded && !widget.isRoot)
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Column(
              children: [
                for (final c in widget.tree.children)
                  _NodeRow(
                    tree: c,
                    totals: widget.totals,
                    depth: widget.depth + 1,
                    breakdownId: widget.breakdownId,
                    quantity: widget.quantity,
                    accent: widget.accent,
                    isRoot: false,
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _edit() async {
    final n = widget.tree.node;
    final result = await showDialog<NodeFormResult>(
      context: context,
      builder: (_) => NodeFormDialog(
        title: 'Edit row',
        initialName: n.name,
        initialValue: n.value,
        initialValuePerPiece: n.valuePerPiece,
        initialFormula: n.formula,
        initialType: n.type,
      ),
    );
    if (result == null) return;
    await ref.read(breakdownsRepoProvider).updateNode(n.id, {
      'name': result.name,
      'value': result.value,
      'value_per_piece': result.valuePerPiece,
      'formula': result.formula,
      'node_type': switch (result.type) {
        NodeType.group => 'group',
        NodeType.formula => 'formula',
        NodeType.leaf => 'leaf',
      },
    });
    ref.invalidate(projectSummariesProvider);
  }

  Future<void> _addChild() async {
    final result = await showDialog<NodeFormResult>(
      context: context,
      builder: (_) => const NodeFormDialog(title: 'Add child'),
    );
    if (result == null) return;

    // If this node was a leaf with a value, convert it to a group when adding a child.
    if (widget.tree.node.type == NodeType.leaf &&
        widget.tree.children.isEmpty) {
      await ref.read(breakdownsRepoProvider).updateNode(
        widget.tree.node.id,
        {'node_type': 'group', 'value': null, 'value_per_piece': null},
      );
    }

    await ref.read(breakdownsRepoProvider).insertNode(
          breakdownId: widget.breakdownId,
          parentId: widget.tree.node.id,
          name: result.name,
          value: result.value,
          valuePerPiece: result.valuePerPiece,
          formula: result.formula,
          type: result.type,
          position: widget.tree.children.length,
        );
    ref.invalidate(projectSummariesProvider);
  }

  Future<void> _showActions(BuildContext context) async {
    final scheme = Theme.of(context).colorScheme;
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit row'),
              onTap: () => Navigator.pop(context, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.add_circle_outline_rounded),
              title: const Text('Add child row'),
              onTap: () => Navigator.pop(context, 'add'),
            ),
            ListTile(
              leading:
                  Icon(Icons.delete_outline_rounded, color: scheme.error),
              title: Text('Delete',
                  style: TextStyle(color: scheme.error)),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );

    if (!mounted) return;
    if (action == 'edit') {
      await _edit();
    } else if (action == 'add') {
      await _addChild();
    } else if (action == 'delete') {
      await ref
          .read(breakdownsRepoProvider)
          .deleteNode(widget.tree.node.id);
      ref.invalidate(projectSummariesProvider);
    }
  }
}

// ============================================================
// Add / edit row dialog
// ============================================================

/// Cost kind for a leaf node — fixed lump sum or per-piece cost.
enum _LeafKind { fixed, perPiece }

class NodeFormResult {
  NodeFormResult({
    required this.name,
    this.value,
    this.valuePerPiece,
    this.formula,
    required this.type,
  });
  final String name;
  final num? value;
  final num? valuePerPiece;
  final String? formula;
  final NodeType type;
}

class NodeFormDialog extends StatefulWidget {
  const NodeFormDialog({
    super.key,
    required this.title,
    this.initialName,
    this.initialValue,
    this.initialValuePerPiece,
    this.initialFormula,
    this.initialType,
  });
  final String title;
  final String? initialName;
  final num? initialValue;
  final num? initialValuePerPiece;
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
  late _LeafKind _leafKind;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName ?? '');
    _type = widget.initialType ?? NodeType.leaf;
    _leafKind = widget.initialValuePerPiece != null
        ? _LeafKind.perPiece
        : _LeafKind.fixed;
    _value = TextEditingController(
      text: _leafKind == _LeafKind.perPiece
          ? (widget.initialValuePerPiece?.toString() ?? '')
          : (widget.initialValue?.toString() ?? ''),
    );
    _formula = TextEditingController(text: widget.initialFormula ?? '');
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
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  border: OutlineInputBorder(),
                ),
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
              if (_type == NodeType.leaf) ...[
                SegmentedButton<_LeafKind>(
                  segments: const [
                    ButtonSegment(
                      value: _LeafKind.perPiece,
                      label: Text('Per piece'),
                      icon: Icon(Icons.repeat_rounded, size: 14),
                    ),
                    ButtonSegment(
                      value: _LeafKind.fixed,
                      label: Text('Fixed'),
                      icon: Icon(Icons.lock_outline_rounded, size: 14),
                    ),
                  ],
                  selected: {_leafKind},
                  onSelectionChanged: (s) =>
                      setState(() => _leafKind = s.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _value,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: _leafKind == _LeafKind.perPiece
                        ? 'Cost per piece'
                        : 'Fixed cost',
                    prefixText: '₹  ',
                    suffixText: _leafKind == _LeafKind.perPiece ? '/pc' : null,
                    hintText: _leafKind == _LeafKind.perPiece
                        ? 'e.g. 120 (multiplied by quantity)'
                        : 'e.g. 5000 (one-time)',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
              if (_type == NodeType.formula)
                TextField(
                  controller: _formula,
                  decoration: const InputDecoration(
                    labelText: 'Formula',
                    hintText: 'e.g. Revenue - Cost',
                    border: OutlineInputBorder(),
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
            num? value;
            num? valuePerPiece;
            if (_type == NodeType.leaf) {
              final parsed = num.tryParse(_value.text.trim());
              if (_leafKind == _LeafKind.perPiece) {
                valuePerPiece = parsed;
              } else {
                value = parsed;
              }
            }
            Navigator.pop(
              context,
              NodeFormResult(
                name: _name.text.trim(),
                value: value,
                valuePerPiece: valuePerPiece,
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
