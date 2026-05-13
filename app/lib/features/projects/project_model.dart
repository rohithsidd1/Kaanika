class Project {
  Project({
    required this.id,
    required this.name,
    this.description,
    required this.status,
    required this.priority,
    this.startDate,
    this.endDate,
    this.clientAmount,
    this.materialCost,
    this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String? description;
  final String status;
  final String priority;
  final DateTime? startDate;
  final DateTime? endDate;
  final num? clientAmount;
  final num? materialCost;
  final String? createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Difference between client revenue and material cost.
  /// Returns null if either side is missing — we don't pretend zero.
  num? get profit {
    if (clientAmount == null || materialCost == null) return null;
    return clientAmount! - materialCost!;
  }

  /// Profit / revenue, expressed as a fraction. Null when undefined.
  double? get margin {
    final p = profit;
    final r = clientAmount;
    if (p == null || r == null || r == 0) return null;
    return p / r;
  }

  factory Project.fromJson(Map<String, dynamic> j) => Project(
        id: j['id'] as String,
        name: j['name'] as String,
        description: j['description'] as String?,
        status: j['status'] as String? ?? 'active',
        priority: j['priority'] as String? ?? 'medium',
        startDate: j['start_date'] == null
            ? null
            : DateTime.parse(j['start_date'] as String),
        endDate: j['end_date'] == null
            ? null
            : DateTime.parse(j['end_date'] as String),
        clientAmount: j['client_amount'] == null
            ? null
            : (j['client_amount'] as num),
        materialCost: j['material_cost'] == null
            ? null
            : (j['material_cost'] as num),
        createdBy: j['created_by'] as String?,
        createdAt: DateTime.parse(j['created_at'] as String),
        updatedAt: DateTime.parse(j['updated_at'] as String),
      );
}
