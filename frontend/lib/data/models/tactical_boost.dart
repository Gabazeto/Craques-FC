enum TacticalBoostType {
  muralhaDefensiva,
  ataqueTotal,
  bolaParada,
}

class TacticalBoost {
  const TacticalBoost({
    required this.id,
    required this.type,
    required this.title,
    required this.subtitle,
    required this.bonusRule,
    this.sponsorName,
    this.isVipOnly = false,
  });

  final String id;
  final TacticalBoostType type;
  final String title;
  final String subtitle;
  final String bonusRule;
  final String? sponsorName;
  final bool isVipOnly;
}
