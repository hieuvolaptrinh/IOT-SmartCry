class AppSettingsLocalEntity {
  const AppSettingsLocalEntity({
    required this.id,
    required this.notificationsEnabled,
    required this.selectedChildId,
  });

  final int id;
  final bool notificationsEnabled;
  final int? selectedChildId;
}
