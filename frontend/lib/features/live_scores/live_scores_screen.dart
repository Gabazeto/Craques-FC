import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/player_card.dart';
import '../../data/models/club.dart';
import '../../data/models/player.dart';
import '../../data/models/scout.dart';
import '../../providers/market_provider.dart';
import '../../providers/team_provider.dart';

class LiveScoresScreen extends ConsumerWidget {
  const LiveScoresScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final team = ref.watch(teamProvider);
    final clubs = ref.watch(clubsCatalogProvider);
    final liveMap = ref.watch(liveStatsProvider);
    final isRealtime = ref.read(liveStatsProvider.notifier).isRealtimeConnected;
    final fielded = team.fieldedPlayers;
    final scoreSummary = team.computeLiveScore(liveMap);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        // Banner de Placar Total Parcial
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderSoft),
            boxShadow: const [
              BoxShadow(
                color: AppColors.cardShadow,
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(
                      color: AppColors.pitchGreen,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isRealtime
                        ? 'SUPABASE REALTIME • PARCIAIS AO VIVO'
                        : 'PARCIAIS DA RODADA • TEMPO REAL',
                    style: const TextStyle(
                      color: AppColors.pitchGreenDark,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.7,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        team.teamName,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${AppFormatters.score(scoreSummary.grandTotal)} pts',
                        style: AppTheme.numericStyle.copyWith(
                          fontSize: 30,
                          color: scoreSummary.grandTotal >= 0
                              ? AppColors.pitchGreenDark
                              : AppColors.alertRed,
                        ),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: fielded.isEmpty
                        ? null
                        : () {
                            final target = fielded.first;
                            ref
                                .read(liveStatsProvider.notifier)
                                .simulateLiveUpdate(target.id);
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Scout ao vivo: +1.5 Desarme para ${target.nome}!',
                                  ),
                                  backgroundColor: AppColors.cardDarkBar,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.electricBlue,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.bolt_rounded, size: 17),
                    label: const Text('Simular Scout'),
                  ),
                ],
              ),
              if (team.activeBoost != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.goldSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.flash_on_rounded,
                        size: 15,
                        color: AppColors.goldDark,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Boost ${team.activeBoost!.title}: +${AppFormatters.score(scoreSummary.boostBonusTotal)} pts bônus',
                          style: const TextStyle(
                            color: AppColors.goldDark,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        Text(
          'Atletas Escalados (${fielded.length}/12)',
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),

        for (final player in fielded) ...[
          _LivePlayerCard(
            player: player,
            club: clubs.firstWhere(
              (c) => c.id == player.clubId,
              orElse: () => Club(
                id: player.clubId,
                nome: 'Clube',
                sigla: 'CLU',
                corPrimaria: AppColors.electricBlue,
                corSecundaria: Colors.white,
              ),
            ),
            stats: liveMap[player.id],
            isCaptain: team.captainPlayerId == player.id,
            captainMultiplier: team.captainMultiplier,
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _LivePlayerCard extends StatelessWidget {
  const _LivePlayerCard({
    required this.player,
    required this.club,
    required this.stats,
    required this.isCaptain,
    required this.captainMultiplier,
  });

  final Player player;
  final Club club;
  final LivePlayerMatchStats? stats;
  final bool isCaptain;
  final double captainMultiplier;

  @override
  Widget build(BuildContext context) {
    final baseScore = stats?.baseScore ?? 0.0;
    final effectiveScore =
        isCaptain ? baseScore * captainMultiplier : baseScore;
    final scoreColor =
        effectiveScore >= 0 ? AppColors.pitchGreenDark : AppColors.alertRed;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isCaptain ? AppColors.gold : AppColors.borderSoft,
          width: isCaptain ? 1.8 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    PlayerPhotoBox(
                      player: player,
                      club: club,
                      width: 48,
                      height: 48,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    if (isCaptain)
                      Positioned(
                        right: -5,
                        top: -5,
                        child: Container(
                          width: 19,
                          height: 19,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.gold,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: const Text(
                            'C',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        player.nome,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          ClubCrestBadge(club: club, size: 16),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              stats == null
                                  ? '${club.sigla} • ${player.posicao.code} • Aguardando partida'
                                  : '${club.sigla} • ${stats!.matchLabel} (${stats!.matchMinute})',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: (stats?.isLive ?? false)
                                    ? AppColors.pitchGreenDark
                                    : AppColors.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      AppFormatters.score(effectiveScore, showPlus: true),
                      style: AppTheme.numericStyle.copyWith(
                        fontSize: 20,
                        color: scoreColor,
                      ),
                    ),
                    if (isCaptain)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.goldSoft,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Cap 2x (${AppFormatters.score(baseScore)})',
                          style: const TextStyle(
                            color: AppColors.goldDark,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            if (stats != null && stats!.scouts.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final scout in stats!.scouts)
                    _ScoutChip(scout: scout),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ScoutChip extends StatelessWidget {
  const _ScoutChip({required this.scout});

  final ScoutEvent scout;

  @override
  Widget build(BuildContext context) {
    final isPositive = scout.totalPoints >= 0;
    final fg = isPositive ? AppColors.pitchGreenDark : AppColors.alertRed;
    final bg = isPositive ? AppColors.pitchGreenSoft : AppColors.alertRedSoft;
    final qtyPrefix = scout.quantity > 1 ? '${scout.quantity}x ' : '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Text(
        '${AppFormatters.score(scout.totalPoints, showPlus: true)} $qtyPrefix${scout.label}',
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
