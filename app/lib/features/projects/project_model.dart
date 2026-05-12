class Project {
  Project({
    required this.id,
    required this.name,
    this.description,
    required this.status,
    required this.priority,
    this.startDate,
    this.endDate,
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
  final String? createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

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
        createdBy: j['created_by'] as String?,
        createdAt: DateTime.parse(j['created_at'] as String),
        updatedAt: DateTime.parse(j['updated_at'] as String),
      );
}
