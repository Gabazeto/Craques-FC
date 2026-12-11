abstract final class AppFormatters {
  static String currency(double value) {
    return 'C\$ ${value.toStringAsFixed(2)}';
  }

  static String score(double value, {bool showPlus = false}) {
    final prefix = showPlus && value > 0 ? '+' : '';
    return '$prefix${value.toStringAsFixed(2)}';
  }

  static String variation(double value) {
    if (value > 0) return '+${value.toStringAsFixed(2)}';
    return value.toStringAsFixed(2);
  }

  static String countdownCompact(Duration duration) {
    if (duration.isNegative || duration == Duration.zero) {
      return 'Fechado';
    }
    final days = duration.inDays.toString().padLeft(2, '0');
    final hours = duration.inHours.remainder(24).toString().padLeft(2, '0');
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');

    if (duration.inDays > 0) {
      return '${days}d ${hours}h ${minutes}m';
    }
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$hours:$minutes:$seconds';
  }
}
