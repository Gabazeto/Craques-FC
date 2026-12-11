class ScoutEvent {
  const ScoutEvent({
    required this.code,
    required this.label,
    required this.quantity,
    required this.unitPoints,
  });

  final String code;
  final String label;
  final int quantity;
  final double unitPoints;

  double get totalPoints => quantity * unitPoints;
}

class LivePlayerMatchStats {
  const LivePlayerMatchStats({
    required this.playerId,
    required this.matchLabel,
    required this.matchMinute,
    required this.isLive,
    required this.scouts,
  });

  final String playerId;
  final String matchLabel;
  final String matchMinute;
  final bool isLive;
  final List<ScoutEvent> scouts;

  double get baseScore =>
      scouts.fold<double>(0.0, (sum, item) => sum + item.totalPoints);
}
