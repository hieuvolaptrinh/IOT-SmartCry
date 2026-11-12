enum BabyCryReason {
  cry,
  bellyPain,
  hungry,
  lonelyScared,
  tiredDiscomfort,
  burping,
  coldHot,
  discomfort,
  other,
  tired,
}

extension BabyCryReasonLabel on BabyCryReason {
  String get label => switch (this) {
    BabyCryReason.cry => 'Phát hiện tiếng khóc',
    BabyCryReason.bellyPain => 'Đau bụng',
    BabyCryReason.hungry => 'Đói',
    BabyCryReason.lonelyScared => 'Sợ hãi / Cần dỗ',
    BabyCryReason.tiredDiscomfort => 'Mệt / Khó chịu',
    BabyCryReason.burping => 'Cần ợ hơi',
    BabyCryReason.coldHot => 'Nóng hoặc lạnh',
    BabyCryReason.discomfort => 'Khó chịu',
    BabyCryReason.tired => 'Mệt',
    BabyCryReason.other => 'Nguyên nhân khác',
  };

  String get code => switch (this) {
    BabyCryReason.cry => 'cry',
    BabyCryReason.bellyPain => 'belly_pain',
    BabyCryReason.hungry => 'hungry',
    BabyCryReason.lonelyScared => 'lonely_scared',
    BabyCryReason.tiredDiscomfort => 'tired_discomfort',
    BabyCryReason.burping => 'burping',
    BabyCryReason.coldHot => 'cold_hot',
    BabyCryReason.discomfort => 'discomfort',
    BabyCryReason.other => 'other',
    BabyCryReason.tired => 'tired',
  };

  static BabyCryReason fromCode(String code) => BabyCryReason.values.firstWhere(
    (value) => value.code == code,
    orElse: () => BabyCryReason.other,
  );
}
