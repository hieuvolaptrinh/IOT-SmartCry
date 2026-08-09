enum BabyCryReason {
  bellyPain,
  burping,
  coldHot,
  discomfort,
  hungry,
  other,
  tired,
}

extension BabyCryReasonLabel on BabyCryReason {
  String get label => switch (this) {
    BabyCryReason.bellyPain => 'Đau bụng',
    BabyCryReason.burping => 'Cần ợ hơi',
    BabyCryReason.coldHot => 'Nóng hoặc lạnh',
    BabyCryReason.discomfort => 'Khó chịu',
    BabyCryReason.hungry => 'Đói',
    BabyCryReason.other => 'Nguyên nhân khác',
    BabyCryReason.tired => 'Mệt',
  };

  String get code => switch (this) {
    BabyCryReason.bellyPain => 'belly_pain',
    BabyCryReason.burping => 'burping',
    BabyCryReason.coldHot => 'cold_hot',
    BabyCryReason.discomfort => 'discomfort',
    BabyCryReason.hungry => 'hungry',
    BabyCryReason.other => 'other',
    BabyCryReason.tired => 'tired',
  };

  static BabyCryReason fromCode(String code) => BabyCryReason.values.firstWhere(
    (value) => value.code == code,
    orElse: () => BabyCryReason.other,
  );
}
