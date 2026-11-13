class ChildLocalEntity {
  const ChildLocalEntity({
    required this.id,
    required this.name,
    required this.dateOfBirth,
    required this.gender,
    required this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String name;
  final DateTime? dateOfBirth;
  final String? gender;
  final String notes;
  final DateTime createdAt;
  final DateTime updatedAt;
}
