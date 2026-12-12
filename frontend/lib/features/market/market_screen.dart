import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/player_card.dart';
import '../../core/widgets/player_status_badge.dart';
import '../../data/models/club.dart';
import '../../data/models/player.dart';
import '../../providers/market_provider.dart';
import '../../providers/team_provider.dart';

class MarketScreen extends ConsumerStatefulWidget {
  const MarketScreen({super.key});

  @override
  ConsumerState<MarketScreen> createState() => _MarketScreenState();
}

class _MarketScreenState extends ConsumerState<MarketScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showFeedback(ActionFeedback feedback) {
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

  @override
  Widget build(BuildContext context) {
    final team = ref.watch(teamProvider);
    final filter = ref.watch(marketFilterProvider);
    final catalogState = ref.watch(playersCatalogProvider);
    final players = ref.watch(filteredPlayersProvider);
    final clubs = ref.watch(activeCompetitionClubsProvider);
    final selectedClubInComp = clubs.any((c) => c.id == filter.clubId)
        ? filter.clubId
        : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        // Barra superior do Mercado com botão Recarregar Jogadores
        Row(
          children: [
            const Expanded(
              child: Text(
                'Mercado de Atletas',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: catalogState.isLoading
                  ? null
                  : () => ref.read(playersCatalogProvider.notifier).reload(),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.electricBlue,
                side: const BorderSide(color: AppColors.electricBlue),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: catalogState.isLoading
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.electricBlue,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded, size: 17),
              label: const Text(
                'Recarregar Jogadores',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        if (catalogState.errorMessage != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.alertRedSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.alertRed.withValues(alpha: 0.35),
              ),
            ),
            child: Text(
              catalogState.errorMessage!,
              style: const TextStyle(
                color: AppColors.alertRed,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),

        // Busca por nome
        TextField(
          controller: _searchController,
          onChanged: (value) =>
              ref.read(marketFilterProvider.notifier).setSearch(value),
          decoration: InputDecoration(
            hintText: 'Buscar atleta por nome...',
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: AppColors.textMuted,
            ),
            suffixIcon: filter.searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () {
                      _searchController.clear();
                      ref.read(marketFilterProvider.notifier).setSearch('');
                    },
                  )
                : null,
          ),
        ),
        const SizedBox(height: 10),

        // Filtro por Posição
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _PositionChip(
                label: 'Todos',
                selected: filter.position == null,
                onTap: () =>
                    ref.read(marketFilterProvider.notifier).setPosition(null),
              ),
              for (final pos in PlayerPosition.values) ...[
                const SizedBox(width: 6),
                _PositionChip(
                  label:
                      '${pos.code} (${team.countForPosition(pos)}/${team.formation.limitFor(pos)})',
                  selected: filter.position == pos,
                  onTap: () => ref
                      .read(marketFilterProvider.notifier)
                      .setPosition(filter.position == pos ? null : pos),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Filtro por Clube + Toggle "Apenas Prováveis"
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String?>(
                key: ValueKey(selectedClubInComp),
                initialValue: selectedClubInComp,
                isExpanded: true,
                dropdownColor: AppColors.surfaceCard,
                decoration: const InputDecoration(
                  labelText: 'Clube',
                  labelStyle: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      'Todos os clubes',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  for (final club in clubs)
                    DropdownMenuItem<String?>(
                      value: club.id,
                      child: Text(
                        '${club.sigla} • ${club.nome}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (clubId) =>
                    ref.read(marketFilterProvider.notifier).setClub(clubId),
              ),
            ),
            const SizedBox(width: 10),
            FilterChip(
              label: const Text('Apenas Prováveis'),
              selected: filter.onlyProbable,
              selectedColor: AppColors.pitchGreenSoft,
              backgroundColor: AppColors.surfaceCard,
              checkmarkColor: AppColors.pitchGreenDark,
              side: BorderSide(
                color: filter.onlyProbable
                    ? AppColors.pitchGreen
                    : AppColors.borderSoft,
              ),
              labelStyle: TextStyle(
                color: filter.onlyProbable
                    ? AppColors.pitchGreenDark
                    : AppColors.textSecondary,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
              onSelected: (value) => ref
                  .read(marketFilterProvider.notifier)
                  .toggleOnlyProbable(value),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Faixa de Preço Máximo
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.borderSoft),
          ),
          child: Row(
            children: [
              const Text(
                'Preço máx:',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Expanded(
                child: Slider(
                  value: filter.maxPrice,
                  min: 5.0,
                  max: 20.0,
                  divisions: 15,
                  activeColor: AppColors.electricBlue,
                  inactiveColor: AppColors.borderSoft,
                  onChanged: (v) =>
                      ref.read(marketFilterProvider.notifier).setMaxPrice(v),
                ),
              ),
              Text(
                AppFormatters.currency(filter.maxPrice),
                style: AppTheme.numericStyle.copyWith(
                  fontSize: 12,
                  color: AppColors.electricBlue,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                '${players.length} atleta(s) disponíveis',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                _searchController.clear();
                ref.read(marketFilterProvider.notifier).reset();
              },
              child: const Text(
                'Limpar filtros',
                style: TextStyle(
                  color: AppColors.electricBlue,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),

        if (catalogState.isLoading && players.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.electricBlue),
            ),
          )
        else if (players.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(
              child: Text(
                'Nenhum atleta carregado para os filtros atuais.',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          )
        else
          for (final player in players) ...[
            _MarketPlayerCard(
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
              isFielded: team.isPlayerFielded(player.id),
              canAfford: team.cashBalance + 0.001 >= player.preco,
              positionHasSlot:
                  team.firstAvailableSlotFor(player.posicao) != null,
              onBuy: () {
                final feedback =
                    ref.read(teamProvider.notifier).buyPlayer(player);
                _showFeedback(feedback);
              },
              onSell: () {
                final feedback =
                    ref.read(teamProvider.notifier).sellPlayer(player);
                _showFeedback(feedback);
              },
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

class _PositionChip extends StatelessWidget {
  const _PositionChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: AppColors.electricBlue,
      backgroundColor: AppColors.surfaceCard,
      checkmarkColor: Colors.white,
      side: BorderSide(
        color: selected ? AppColors.electricBlue : AppColors.borderSoft,
      ),
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppColors.textPrimary,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _MarketPlayerCard extends StatelessWidget {
  const _MarketPlayerCard({
    required this.player,
    required this.club,
    required this.isFielded,
    required this.canAfford,
    required this.positionHasSlot,
    required this.onBuy,
    required this.onSell,
  });

  final Player player;
  final Club club;
  final bool isFielded;
  final bool canAfford;
  final bool positionHasSlot;
  final VoidCallback onBuy;
  final VoidCallback onSell;

  @override
  Widget build(BuildContext context) {
    final varPositive = player.variacaoPreco >= 0;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isFielded
              ? AppColors.pitchGreen
              : (player.emAlta ? AppColors.gold : AppColors.borderSoft),
          width: (isFielded || player.emAlta) ? 1.6 : 1,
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
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            // Foto real do jogador + badge do clube
            Stack(
              clipBehavior: Clip.none,
              children: [
                PlayerPhotoBox(
                  player: player,
                  club: club,
                  width: 54,
                  height: 54,
                  borderRadius: BorderRadius.circular(12),
                ),
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: club.corPrimaria,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: Colors.white, width: 1.2),
                    ),
                    child: Text(
                      club.sigla,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 8,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          player.nome,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.electricBlueSoft,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          player.posicao.code,
                          style: const TextStyle(
                            color: AppColors.electricBlue,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (player.emAlta) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.goldSoft,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'EM ALTA',
                            style: TextStyle(
                              color: AppColors.goldDark,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      PlayerStatusBadge(status: player.status),
                      Text(
                        'Méd ${AppFormatters.score(player.mediaPontos)}',
                        style: AppTheme.numericStyle.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        'Últ ${AppFormatters.score(player.ultimaPontuacao)}',
                        style: AppTheme.numericStyle.copyWith(
                          color: player.ultimaPontuacao >= 0
                              ? AppColors.pitchGreenDark
                              : AppColors.alertRed,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  AppFormatters.currency(player.preco),
                  style: AppTheme.numericStyle.copyWith(
                    color: AppColors.textPrimary,
                    fontSize: 14.5,
                  ),
                ),
                Text(
                  AppFormatters.variation(player.variacaoPreco),
                  style: AppTheme.numericStyle.copyWith(
                    color: varPositive
                        ? AppColors.pitchGreenDark
                        : AppColors.alertRed,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 6),
                if (isFielded)
                  SizedBox(
                    height: 32,
                    child: ElevatedButton(
                      onPressed: onSell,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.alertRed,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        'Vender',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  )
                else
                  SizedBox(
                    height: 32,
                    child: ElevatedButton(
                      onPressed: onBuy,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: (canAfford && positionHasSlot)
                            ? AppColors.pitchGreen
                            : AppColors.borderSoft,
                        foregroundColor: (canAfford && positionHasSlot)
                            ? Colors.white
                            : AppColors.textSecondary,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Text(
                        'Comprar',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
