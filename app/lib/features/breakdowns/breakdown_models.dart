/// Breakdown — represents a single order/scenario for a gifting project.
/// Tracks: quantity of pieces ordered, what the client pays per piece (revenue
/// side), and a tree of raw-material / fixed costs (cost side). All P&L is
/// derived from these three things.
class Breakdown {
  Breakdown({
    required this.id,
    required this.projectId,
    required this.name,
    this.quantity = 1,
    this.pricePerPiece,
    required this.createdAt,
    required this.updatedAt,
  });
  final String id;
  final String projectId;
  final String name;
  final int quantity;
  final num? pricePerPiece;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// What the client pays in total: quantity × price/piece.
  num? get revenue {
    if (pricePerPiece == null) return null;
    return quantity * pricePerPiece!;
  }

  factory Breakdown.fromJson(Map<String, dynamic> j) => Breakdown(
        id: j['id'] as String,
        projectId: j['project_id'] as String,
        name: j['name'] as String? ?? 'Breakdown',
        quantity: (j['quantity'] as num?)?.toInt() ?? 1,
        pricePerPiece: j['price_per_piece'] == null
            ? null
            : (j['price_per_piece'] as num),
        createdAt: DateTime.parse(j['created_at'] as String),
        updatedAt: DateTime.parse(j['updated_at'] as String),
      );
}

enum NodeType { leaf, group, formula }

NodeType _parseType(String? s) {
  return switch (s) {
    'group' => NodeType.group,
    'formula' => NodeType.formula,
    _ => NodeType.leaf,
  };
}

String _nodeTypeName(NodeType t) {
  return switch (t) {
    NodeType.group => 'group',
    NodeType.formula => 'formula',
    NodeType.leaf => 'leaf',
  };
}

/// Whether this leaf is priced per-piece (multiplied by breakdown.quantity)
/// or as a fixed lump sum. Determined by which value field is set:
///   value_per_piece → perPiece
///   value           → fixed
enum CostKind { fixed, perPiece }

class BreakdownNode {
  BreakdownNode({
    required this.id,
    required this.breakdownId,
    this.parentId,
    required this.name,
    this.value,
    this.valuePerPiece,
    this.formula,
    required this.type,
    required this.position,
  });

  final String id;
  final String breakdownId;
  final String? parentId;
  final String name;

  /// Fixed lump-sum value (e.g. one-time design fee).
  final num? value;

  /// Per-piece cost — total = value_per_piece * breakdown.quantity.
  final num? valuePerPiece;

  final String? formula;
  final NodeType type;
  final int position;

  CostKind get costKind =>
      valuePerPiece != null ? CostKind.perPiece : CostKind.fixed;

  factory BreakdownNode.fromJson(Map<String, dynamic> j) => BreakdownNode(
        id: j['id'] as String,
        breakdownId: j['breakdown_id'] as String,
        parentId: j['parent_id'] as String?,
        name: j['name'] as String,
        value: j['value'] == null ? null : (j['value'] as num),
        valuePerPiece: j['value_per_piece'] == null
            ? null
            : (j['value_per_piece'] as num),
        formula: j['formula'] as String?,
        type: _parseType(j['node_type'] as String?),
        position: (j['position'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toUpdateJson() => {
        'name': name,
        'value': value,
        'value_per_piece': valuePerPiece,
        'formula': formula,
        'node_type': _nodeTypeName(type),
        'position': position,
      };
}

/// Materialized tree node + the breakdown's quantity (needed to compute
/// per-piece × quantity totals).
class BreakdownTreeNode {
  BreakdownTreeNode({
    required this.node,
    required this.quantity,
    this.children = const [],
  });
  final BreakdownNode node;
  final int quantity;
  final List<BreakdownTreeNode> children;

  /// The total ₹ this node contributes to overall cost.
  /// - leaf with value_per_piece: value_per_piece * quantity
  /// - leaf with value:           value (fixed)
  /// - group: sum of children
  /// - formula: evaluated arithmetic
  num? computeValue(Map<String, num> namedTotals) {
    switch (node.type) {
      case NodeType.leaf:
        if (node.valuePerPiece != null) return node.valuePerPiece! * quantity;
        return node.value;
      case NodeType.group:
        num sum = 0;
        var any = false;
        for (final c in children) {
          final v = c.computeValue(namedTotals);
          if (v != null) {
            sum += v;
            any = true;
          }
        }
        return any ? sum : null;
      case NodeType.formula:
        return _evalFormula(node.formula, namedTotals);
    }
  }
}

/// Aggregated P&L for a breakdown.
class BreakdownEconomics {
  BreakdownEconomics({
    required this.quantity,
    required this.pricePerPiece,
    required this.revenue,
    required this.totalCost,
    required this.perPieceCost,
    required this.fixedCost,
  });

  final int quantity;
  final num? pricePerPiece;
  final num? revenue;
  final num totalCost;
  final num perPieceCost; // cost per single piece (raw materials only)
  final num fixedCost; // fixed costs (one-time, not per-piece)

  num? get profit {
    if (revenue == null) return null;
    return revenue! - totalCost;
  }

  /// Profit / revenue, as a fraction. Null if revenue is missing or zero.
  double? get margin {
    final p = profit;
    if (p == null || revenue == null || revenue == 0) return null;
    return p / revenue!;
  }

  /// Total cost per piece (per-piece cost + fixed cost amortised).
  num? get costPerPiece {
    if (quantity == 0) return null;
    return totalCost / quantity;
  }

  /// Profit per piece — what we make on each unit sold.
  num? get profitPerPiece {
    if (pricePerPiece == null) return null;
    return pricePerPiece! - (costPerPiece ?? 0);
  }
}

/// Walk the tree and classify every leaf as cost (per-piece or fixed) or as
/// legacy revenue (a leaf inside a group named "Revenue"/"Income"/etc.).
/// Legacy support is critical because older AI-generated breakdowns put
/// revenue inside the tree; new ones use breakdown.price_per_piece instead.
bool _isLegacyRevenueGroup(String name) {
  final n = name.toLowerCase();
  return n.contains('revenue') ||
      n.contains('income') ||
      n.contains('client pay') ||
      n.contains('sales');
}

BreakdownEconomics computeEconomics({
  required Breakdown breakdown,
  required List<BreakdownTreeNode> tree,
  required Map<String, num> namedTotals,
}) {
  num perPiece = 0;
  num fixed = 0;
  num? legacyRevenue;

  void walkLeaves(BreakdownTreeNode t, bool inRevenueSection) {
    if (t.node.type == NodeType.leaf) {
      if (inRevenueSection) {
        // Leaf inside a legacy "Revenue" group — count as revenue, not cost.
        if (t.node.value != null) {
          legacyRevenue = (legacyRevenue ?? 0) + t.node.value!;
        }
      } else {
        if (t.node.valuePerPiece != null) {
          perPiece += t.node.valuePerPiece!;
        } else if (t.node.value != null) {
          fixed += t.node.value!;
        }
      }
    }
    final childrenInRevenue = inRevenueSection ||
        (t.node.type == NodeType.group && _isLegacyRevenueGroup(t.node.name));
    for (final c in t.children) {
      walkLeaves(c, childrenInRevenue);
    }
  }

  for (final r in tree) {
    walkLeaves(r, false);
  }

  final totalCost = perPiece * breakdown.quantity + fixed;
  // Prefer modern breakdown.revenue (quantity × price). Fall back to a
  // legacy Revenue-group sum if that's all we have.
  final revenue = breakdown.revenue ?? legacyRevenue;

  return BreakdownEconomics(
    quantity: breakdown.quantity,
    pricePerPiece: breakdown.pricePerPiece,
    revenue: revenue,
    totalCost: totalCost,
    perPieceCost: perPiece,
    fixedCost: fixed,
  );
}

num? _evalFormula(String? formula, Map<String, num> totals) {
  if (formula == null || formula.trim().isEmpty) return null;
  final f = formula.trim();

  // Special form: "sum:NodeName" — sum of named node's value
  if (f.startsWith('sum:')) {
    final key = f.substring(4).trim();
    return totals[key];
  }

  // Replace named refs with their numeric values, then evaluate basic arithmetic.
  // CRITICAL: replace longest names first, otherwise "Revenue" is substituted
  // inside "Total Revenue" and the expression becomes unparseable.
  final keys = totals.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  var expr = f;
  for (final k in keys) {
    expr = expr.replaceAll(k, totals[k]!.toString());
  }
  return _evalArithmetic(expr);
}

num? _evalArithmetic(String s) {
  s = s.replaceAll(' ', '');
  if (s.isEmpty) return null;
  try {
    return _parseExpr(_Tokenizer(s));
  } catch (_) {
    return null;
  }
}

class _Tokenizer {
  _Tokenizer(this.s);
  final String s;
  int i = 0;
  String? peek() => i < s.length ? s[i] : null;
  String next() => s[i++];
}

num _parseExpr(_Tokenizer t) {
  var v = _parseTerm(t);
  while (true) {
    final p = t.peek();
    if (p == '+') {
      t.next();
      v = v + _parseTerm(t);
    } else if (p == '-') {
      t.next();
      v = v - _parseTerm(t);
    } else {
      break;
    }
  }
  return v;
}

num _parseTerm(_Tokenizer t) {
  var v = _parseFactor(t);
  while (true) {
    final p = t.peek();
    if (p == '*') {
      t.next();
      v = v * _parseFactor(t);
    } else if (p == '/') {
      t.next();
      v = v / _parseFactor(t);
    } else {
      break;
    }
  }
  return v;
}

num _parseFactor(_Tokenizer t) {
  if (t.peek() == '(') {
    t.next();
    final v = _parseExpr(t);
    if (t.peek() == ')') t.next();
    return v;
  }
  final sb = StringBuffer();
  if (t.peek() == '-' || t.peek() == '+') sb.write(t.next());
  while (t.peek() != null && RegExp(r'[0-9.]').hasMatch(t.peek()!)) {
    sb.write(t.next());
  }
  return num.parse(sb.toString());
}
