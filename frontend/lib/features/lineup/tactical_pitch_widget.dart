import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/player_card.dart';
import '../../data/models/club.dart';
import '../../data/models/formation.dart';
import '../../data/models/player.dart';
import '../../data/models/sponsor.dart';

class TacticalPitchWidget extends StatelessWidget {
  const TacticalPitchWidget({
    super.key,
    required this.formation,
    required this.slots,
    required this.resolvePlayer,
    required this.resolveClub,
    required this.captainPlayerId,
    required this.topSponsor,
    required this.bottomSponsor,
    required this.onTapFilledSlot,
    required this.onTapEmptySlot,
  });

  final TacticalFormation formation;
  final Map<String, String> slots;
  final Player? Function(String playerId) resolvePlayer;
  final Club Function(String clubId) resolveClub;
  final String? captainPlayerId;
  final Sponsor? topSponsor;
  final Sponsor? bottomSponsor;
  final void Function(Player player, PitchSlot slot) onTapFilledSlot;
  final void Function(PitchSlot slot) onTapEmptySlot;

  @override
  Widget build(BuildContext context) {
    final allSlots = [...formation.pitchSlots, TacticalFormation.coachSlot];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderSoft, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _PitchSponsorBanner(
            sponsor: topSponsor,
            fallbackLabel: 'PATROCINADOR MASTER • LIGA OFICIAL',
            isTop: true,
          ),
          AspectRatio(
            aspectRatio: 0.72,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: _IlluminatedPitchPainter()),
                    ),
                    // Rótulo discreto de área técnica no canto inferior direito
                    Positioned(
                      right: 14,
                      bottom: 8,
                      child: Text(
                        'ÁREA TÉCNICA',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.55),
                          fontSize: 8,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    for (final slot in allSlots)
                      _buildPositionedSlot(constraints, slot),
                  ],
                );
              },
            ),
          ),
          _PitchSponsorBanner(
            sponsor: bottomSponsor,
            fallbackLabel: 'ESPAÇO PATROCINADOR • BORDA DO GRAMADO',
            isTop: false,
          ),
        ],
      ),
    );
  }

  Widget _buildPositionedSlot(BoxConstraints constraints, PitchSlot slot) {
    const cardWidth = 68.0;
    const cardHeight = 84.0;

    final left = (constraints.maxWidth * slot.xFraction) - (cardWidth / 2);
    final top = (constraints.maxHeight * slot.yFraction) - (cardHeight / 2);

    final playerId = slots[slot.slotId];
    final player = playerId != null ? resolvePlayer(playerId) : null;

    return Positioned(
      left: left.clamp(4.0, constraints.maxWidth - cardWidth - 4.0),
      top: top.clamp(4.0, constraints.maxHeight - cardHeight - 4.0),
      width: cardWidth,
      height: cardHeight,
      child: Center(
        child: player == null
            ? _EmptyPitchSlotButton(
                position: slot.position,
                onTap: () => onTapEmptySlot(slot),
              )
            : PlayerCard(
                player: player,
                club: resolveClub(player.clubId),
                width: cardWidth,
                isCaptain: player.id == captainPlayerId,
                onTap: () => onTapFilledSlot(player, slot),
              ),
      ),
    );
  }
}

class _PitchSponsorBanner extends StatelessWidget {
  const _PitchSponsorBanner({
    required this.sponsor,
    required this.fallbackLabel,
    required this.isTop,
  });

  final Sponsor? sponsor;
  final String fallbackLabel;
  final bool isTop;

  @override
  Widget build(BuildContext context) {
    final text = sponsor?.tagline ?? sponsor?.nome ?? fallbackLabel;
    final bannerUrl = sponsor?.bannerUrl ?? '';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: isTop ? AppColors.cardDarkBar : AppColors.electricBlue,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (bannerUrl.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: CachedNetworkImage(
                  imageUrl: bannerUrl,
                  width: 18,
                  height: 18,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Icon(
                    Icons.workspace_premium_rounded,
                    size: 14,
                    color: isTop ? AppColors.gold : Colors.white,
                  ),
                  errorWidget: (_, __, ___) => Icon(
                    Icons.workspace_premium_rounded,
                    size: 14,
                    color: isTop ? AppColors.gold : Colors.white,
                  ),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Icon(
                Icons.campaign_rounded,
                size: 14,
                color: isTop ? AppColors.gold : Colors.white,
              ),
            ),
          Flexible(
            child: Text(
              text.toUpperCase(),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.9,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyPitchSlotButton extends StatelessWidget {
  const _EmptyPitchSlotButton({
    required this.position,
    required this.onTap,
  });

  final PlayerPosition position;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 64,
        height: 76,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.20),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.85),
            width: 1.5,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.add_rounded,
                color: AppColors.pitchGreenDark,
                size: 20,
              ),
            ),
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: AppColors.electricBlue,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                position.code,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IlluminatedPitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Listras alternadas vibrantes (#16A34A e #15803D)
    const stripeCount = 10;
    final stripeH = h / stripeCount;
    for (int i = 0; i < stripeCount; i++) {
      final paint = Paint()
        ..color = i.isEven ? AppColors.pitchGreen : AppColors.pitchGreenDark;
      canvas.drawRect(Rect.fromLTWH(0, i * stripeH, w, stripeH + 0.5), paint);
    }

    // Iluminação central suave para dar sensação de estádio iluminado
    final glowPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment.center,
        radius: 0.78,
        colors: [Color(0x28FFFFFF), Color(0x00FFFFFF)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), glowPaint);

    final linePaint = Paint()
      ..color = AppColors.pitchLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7;

    const margin = 12.0;
    final fieldRect =
        Rect.fromLTWH(margin, margin, w - margin * 2, h - margin * 2);
    canvas.drawRect(fieldRect, linePaint);

    // Linha do meio-campo e círculo central
    canvas.drawLine(
      Offset(margin, h / 2),
      Offset(w - margin, h / 2),
      linePaint,
    );
    canvas.drawCircle(Offset(w / 2, h / 2), w * 0.13, linePaint);
    canvas.drawCircle(
      Offset(w / 2, h / 2),
      3,
      Paint()..color = AppColors.pitchLine,
    );

    // Grande área superior
    final boxW = w * 0.48;
    final boxH = h * 0.14;
    canvas.drawRect(
      Rect.fromLTWH((w - boxW) / 2, margin, boxW, boxH),
      linePaint,
    );

    // Grande área inferior
    canvas.drawRect(
      Rect.fromLTWH((w - boxW) / 2, h - margin - boxH, boxW, boxH),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
