class AppOpenAdPolicy {
  const AppOpenAdPolicy({
    this.minimumSessionCount = 3,
    this.cooldown = const Duration(hours: 4),
  });

  final int minimumSessionCount;
  final Duration cooldown;

  bool canShow({
    required int sessionCount,
    required DateTime now,
    DateTime? lastShownAt,
  }) {
    if (sessionCount < minimumSessionCount) return false;
    if (lastShownAt == null) return true;
    return now.difference(lastShownAt) >= cooldown;
  }
}
