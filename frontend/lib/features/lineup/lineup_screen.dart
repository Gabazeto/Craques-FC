import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/player_card.dart';
import '../../core/widgets/player_status_badge.dart';
import '../../data/mock/app_defaults.dart';
import '../../data/models/club.dart';
import '../../data/models/formation.dart';
import '../../data/models/player.dart';
import '../../data/models/sponsor.dart';
import '../../data/models/tactical_boost.dart';
import '../../providers/market_provider.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/team_provider.dart';
import 'tactical_pitch_widget.dart';

class LineupScreen extends ConsumerWidget {
  const LineupScreen({super.key});

  void _showSnack(BuildContext context, ActionFeedback feedback) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(feedback.message),
        backgroundColor:
            feedback.success ? AppColors.cardDarkBar : AppColors.alertRed,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _openMarketForPosition(WidgetRef ref, PlayerPosition position) {
    ref.read(marketPositionFilterProvider.notifier).state = position;
    ref.read(marketFilterProvider.notifier).setPosition(position);
    ref.read(activeTabProvider.notifier).state = AppTab.market;
  }

  void _openPlayerSheet(
    BuildContext context,
    WidgetRef ref,
    Player player,
    TeamState team,
  ) {
    final clubs = ref.read(clubsCatalogProvider);
    final club = clubs.firstWhere(
      (c) => c.id == player.clubId,
      orElse: () => Club(
        id: player.clubId,
        nome: 'Clube',
        sigla: 'CLU',
        corPrimaria: AppColors.electricBlue,
        corSecundaria: Colors.white,
      ),
    );
    final isCaptain = team.captainPlayerId == player.id;
    final canBeCaptain = player.posicao != PlayerPosition.tec;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.borderSoft,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isCaptain || player.emAlta
                            ? AppColors.gold
                            : AppColors.borderSoft,
                        width: 2,
                      ),
                    ),
                    child: PlayerPhotoBox(
                      player: player,
                      club: club,
                      width: 68,
                      height: 68,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          player.nome,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            ClubCrestBadge(club: club, size: 20),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.electricBlueSoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${club.sigla} • ${player.posicao.label}',
                                style: const TextStyle(
                                  color: AppColors.electricBlue,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            PlayerStatusBadge(status: player.status),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _SheetMetricBox(
                    label: 'Preço',
                    value: AppFormatters.currency(player.preco),
                    valueColor: AppColors.pitchGreenDark,
                  ),
                  const SizedBox(width: 10),
                  _SheetMetricBox(
                    label: 'Média',
                    value: AppFormatters.score(player.mediaPontos),
                  ),
                  const SizedBox(width: 10),
                  _SheetMetricBox(
                    label: 'Última',
                    value: AppFormatters.score(player.ultimaPontuacao),
                    valueColor: player.ultimaPontuacao >= 0
                        ? AppColors.pitchGreenDark
                        : AppColors.alertRed,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  if (canBeCaptain) ...[
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: isCaptain
                            ? null
                            : () {
                                final res = ref
                                    .read(teamProvider.notifier)
                                    .setCaptain(player.id);
                                Navigator.of(ctx).pop();
                                _showSnack(context, res);
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.gold,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: AppColors.goldSoft,
                          disabledForegroundColor: AppColors.goldDark,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                        label: Text(
                          isCaptain
                              ? 'Capitão (2x)'
                              : 'Definir como Capitão (2x)',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        final res =
                            ref.read(teamProvider.notifier).sellPlayer(player);
                        Navigator.of(ctx).pop();
                        _showSnack(context, res);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.alertRed,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.sell_rounded, size: 18),
                      label: const Text(
                        'Vender Jogador',
                        style: TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final team = ref.watch(teamProvider);
    final clubs = ref.watch(clubsCatalogProvider);
    final sponsors = ref.watch(sponsorsProvider);
    final topSponsor = sponsors
        .where((s) => s.ativo && s.localExibicao == SponsorPlacement.campoTopo)
        .firstOrNull;
    final bottomSponsor = sponsors
        .where((s) => s.ativo && s.localExibicao == SponsorPlacement.campoBase)
        .firstOrNull;
    final boostSponsor = sponsors
        .where((s) => s.ativo && s.localExibicao == SponsorPlacement.boost)
        .firstOrNull;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        // Barra de Formação + Contagem de Escalados
        Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final formation in TacticalFormation.values) ...[
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(formation.label),
                          selected: team.formation == formation,
                          selectedColor: AppColors.electricBlue,
                          backgroundColor: AppColors.surfaceCard,
                          checkmarkColor: Colors.white,
                          side: BorderSide(
                            color: team.formation == formation
                                ? AppColors.electricBlue
                                : AppColors.borderSoft,
                          ),
                          labelStyle: TextStyle(
                            color: team.formation == formation
                                ? Colors.white
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                          onSelected: (_) {
                            final feedback = ref
                                .read(teamProvider.notifier)
                                .setFormation(formation);
                            _showSnack(context, feedback);
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surfaceCard,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.borderSoft),
              ),
              child: Text(
                '${team.slots.length}/12 escalados',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Gramado Tático Iluminado com Cards Colecionáveis
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: TacticalPitchWidget(
              formation: team.formation,
              slots: team.slots,
              resolvePlayer: team.resolvePlayer,
              resolveClub: (clubId) => clubs.firstWhere(
                (c) => c.id == clubId,
                orElse: () => Club(
                  id: clubId,
                  nome: 'Clube',
                  sigla: 'CLU',
                  corPrimaria: AppColors.electricBlue,
                  corSecundaria: Colors.white,
                ),
              ),
              captainPlayerId: team.captainPlayerId,
              topSponsor: topSponsor,
              bottomSponsor: bottomSponsor,
              onTapFilledSlot: (player, _) =>
                  _openPlayerSheet(context, ref, player, team),
              onTapEmptySlot: (slot) =>
                  _openMarketForPosition(ref, slot.position),
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Seção Boost Tático da Rodada
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.flash_on_rounded,
                      size: 18,
                      color: AppColors.goldDark,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'Boost Tático da Rodada',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    if (boostSponsor != null) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.goldSoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            boostSponsor.nome,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.goldDark,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 118,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: AppDefaults.tacticalBoosts.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final boost = AppDefaults.tacticalBoosts[index];
                      final isSelected = team.selectedBoostId == boost.id;
                      return _TacticalBoostCard(
                        boost: boost,
                        isSelected: isSelected,
                        onTap: () {
                          final res = ref
                              .read(teamProvider.notifier)
                              .selectBoost(boost);
                          _showSnack(context, res);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TacticalBoostCard extends StatelessWidget {
  const _TacticalBoostCard({
    required this.boost,
    required this.isSelected,
    required this.onTap,
  });

  final TacticalBoost boost;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 215,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.electricBlueSoft
              : AppColors.surfaceCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppColors.electricBlue : AppColors.borderSoft,
            width: isSelected ? 1.8 : 1,
          ),
          boxShadow: const [
            BoxShadow(
              color: AppColors.cardShadow,
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isSelected
                      ? Icons.check_circle_rounded
                      : Icons.auto_awesome_rounded,
                  size: 16,
                  color: isSelected ? AppColors.electricBlue : AppColors.goldDark,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    boost.title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isSelected
                          ? AppColors.electricBlue
                          : AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (boost.isVipOnly)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.gold,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'VIP',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              boost.subtitle,
              style: const TextStyle(
                color: AppColors.pitchGreenDark,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            Text(
              boost.sponsorName != null
                  ? 'Patrocínio: ${boost.sponsorName}'
                  : boost.bonusRule,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetMetricBox extends StatelessWidget {
  const _SheetMetricBox({
    required this.label,
    required this.value,
    this.valueColor = AppColors.textPrimary,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.borderSoft),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: AppTheme.numericStyle.copyWith(
                color: valueColor,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
