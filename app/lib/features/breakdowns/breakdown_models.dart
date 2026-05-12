class Breakdown {
  Breakdown({
    required this.id,
    required this.projectId,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
  });
  final String id;
  final String projectId;
  final String name;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Breakdown.fromJson(Map<String, dynamic> j) => Breakdown(
        id: j['id'] as String,
        projectId: j['project_id'] as String,
        name: j['name'] as String? ?? 'Breakdown',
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

class BreakdownNode {
  BreakdownNode({
    required this.id,
    required this.breakdownId,
    this.parentId,
    required this.name,
    this.value,
    this.formula,
    required this.type,
    required this.position,
  });

  final String id;
  final String breakdownId;
  final String? parentId;
  final String name;
  final num? value;
  final String? formula;
  final NodeType type;
  final int position;

  factory BreakdownNode.fromJson(Map<String, dynamic> j) => BreakdownNode(
        id: j['id'] as String,
        breakdownId: j['breakdown_id'] as String,
        parentId: j['parent_id'] as String?,
        name: j['name'] as String,
        value: j['value'] == null ? null : (j['value'] as num),
        formula: j['formula'] as String?,
        type: _parseType(j['node_type'] as String?),
        position: (j['position'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toUpdateJson() => {
        'name': name,
        'value': value,
        'formula': formula,
        'node_type': _nodeTypeName(type),
        'position': position,
      };
}

/// Materialized tree node with computed value.
class BreakdownTreeNode {
  BreakdownTreeNode({required this.node, this.children = const []});
  final BreakdownNode node;
  final List<BreakdownTreeNode> children;

  /// Computed total — sums leaves, recurses into groups, leaves formulas as raw value for now.
  num? computeValue(Map<String, num> namedTotals) {
    switch (node.type) {
      case NodeType.leaf:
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

num? _evalFormula(String? formula, Map<String, num> totals) {
  if (formula == null || formula.trim().isEmpty) return null;
  final f = formula.trim();

  // Special form: "sum:NodeName" — sum of named node's value
  if (f.startsWith('sum:')) {
    final key = f.substring(4).trim();
    return totals[key];
  }

  // Replace named refs with their numeric values, then evaluate basic arithmetic.
  var expr = f;
  totals.forEach((k, v) {
    expr = expr.replaceAll(k, v.toString());
  });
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
