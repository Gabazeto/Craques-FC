import 'package:flutter/material.dart';
import '../../data/models/player.dart';
import '../theme/app_colors.dart';

class PlayerStatusBadge extends StatelessWidget {
  const PlayerStatusBadge({
    super.key,
    required this.status,
    this.compact = false,
  });

  final PlayerStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final (Color fg, Color bg, IconData icon, String label) = switch (status) {
      PlayerStatus.provavel => (
          AppColors.pitchGreenDark,
          AppColors.pitchGreenSoft,
          Icons.check_circle_rounded,
          'Provável',
        ),
      PlayerStatus.duvida => (
          AppColors.goldDark,
          AppColors.goldSoft,
          Icons.help_rounded,
          'Dúvida',
        ),
      PlayerStatus.suspenso => (
          AppColors.alertRed,
          AppColors.alertRedSoft,
          Icons.block_rounded,
          'Suspenso',
        ),
      PlayerStatus.machucado => (
          AppColors.alertRed,
          AppColors.alertRedSoft,
          Icons.medical_services_rounded,
          'Machucado',
        ),
      PlayerStatus.transferido => (
          AppColors.textSecondary,
          AppColors.surfaceSubtle,
          Icons.swap_horiz_rounded,
          'Transferido',
        ),
    };

    if (compact) {
      return Tooltip(
        message: label,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: Border.all(color: fg.withValues(alpha: 0.5)),
          ),
          child: Icon(icon, size: 11, color: fg),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
