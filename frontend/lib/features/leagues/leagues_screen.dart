import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/league.dart';
import '../../providers/market_provider.dart';

class LeaguesScreen extends ConsumerWidget {
  const LeaguesScreen({super.key});

  Future<void> _showCreatePrivateLeagueDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final controller = TextEditingController();
    final createdName = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: AppColors.surfaceCard,
          title: const Text(
            'Criar Liga Privada',
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: AppColors.textPrimary,
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Ex: Liga dos Craques 2026',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text(
                'Cancelar',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(controller.text),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.electricBlue,
                foregroundColor: Colors.white,
              ),
              child: const Text('Criar Liga'),
            ),
          ],
        );
      },
    );
    controller.dispose();

    if (createdName != null && context.mounted) {
      final league =
          ref.read(leaguesProvider.notifier).createPrivateLeague(createdName);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Liga "${league.nome}" criada! Código: ${league.codigoConvite}',
            ),
            backgroundColor: AppColors.cardDarkBar,
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allLeagues = ref.watch(leaguesProvider);
    final selectedComp = ref.watch(selectedCompetitionProvider);
    final sponsored = allLeagues
        .where(
          (l) =>
              l.tipo == LeagueType.patrocinada &&
              l.competitionId == selectedComp.id,
        )
        .toList();
    final myLeagues =
        allLeagues.where((l) => l.tipo != LeagueType.patrocinada).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        // Seção 1: Ligas Patrocinadas em Destaque
        const Row(
          children: [
            Icon(Icons.emoji_events_rounded, color: AppColors.goldDark, size: 20),
            SizedBox(width: 6),
            Text(
              'Ligas Patrocinadas',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final league in sponsored) ...[
          _SponsoredLeagueCard(
            league: league,
            onToggleJoin: () => ref
                .read(leaguesProvider.notifier)
                .toggleJoinSponsored(league.id),
          ),
          const SizedBox(height: 14),
        ],

        // Seção 2: Minhas Ligas + Botão Criar Liga
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Minhas Ligas',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => _showCreatePrivateLeagueDialog(context, ref),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.electricBlue,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Criar Liga'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final league in myLeagues) ...[
          _PrivateLeagueCard(league: league),
          const SizedBox(height: 14),
        ],
      ],
    );
  }
}

class _SponsoredLeagueCard extends StatelessWidget {
  const _SponsoredLeagueCard({
    required this.league,
    required this.onToggleJoin,
  });

  final League league;
  final VoidCallback onToggleJoin;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.gold,
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Banner da marca patrocinadora
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1E3A8A), Color(0xFF1D4ED8)],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.gold,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'PATROCINADA • ${league.patrocinadorNome ?? ''}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${league.membersCount} times',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  league.nome,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (league.premioDescricao != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(
                        Icons.workspace_premium_rounded,
                        size: 16,
                        color: AppColors.goldSoft,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          league.premioDescricao!,
                          style: const TextStyle(
                            color: AppColors.goldSoft,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: onToggleJoin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: league.joined
                        ? Colors.white
                        : AppColors.pitchGreen,
                    foregroundColor: league.joined
                        ? AppColors.electricBlue
                        : Colors.white,
                  ),
                  child: Text(
                    league.joined ? 'Inscrito na Liga' : 'Participar Grátis',
                  ),
                ),
              ],
            ),
          ),
          _StandingsList(standings: league.standings),
        ],
      ),
    );
  }
}

class _PrivateLeagueCard extends StatelessWidget {
  const _PrivateLeagueCard({required this.league});

  final League league;

  Future<void> _copyInvite(BuildContext context) async {
    final inviteLink = 'https://craquefc.app/convite/${league.codigoConvite}';
    await Clipboard.setData(ClipboardData(text: inviteLink));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Convite copiado: $inviteLink'),
          backgroundColor: AppColors.cardDarkBar,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        league.nome,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${league.membersCount} participantes • Código: ${league.codigoConvite}',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _copyInvite(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.electricBlue,
                    side: const BorderSide(color: AppColors.electricBlue),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.share_rounded, size: 16),
                  label: const Text('Convidar'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          _StandingsList(standings: league.standings),
        ],
      ),
    );
  }
}

class _StandingsList extends StatelessWidget {
  const _StandingsList({required this.standings});

  final List<LeagueStanding> standings;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        children: [
          for (final row in standings)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 3),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: row.isCurrentUser
                    ? AppColors.electricBlueSoft
                    : AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: row.isCurrentUser
                      ? AppColors.electricBlue.withValues(alpha: 0.45)
                      : AppColors.borderSoft,
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 26,
                    child: Text(
                      '${row.position}º',
                      style: AppTheme.numericStyle.copyWith(
                        color: row.position == 1
                            ? AppColors.goldDark
                            : AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.teamName,
                          style: TextStyle(
                            color: row.isCurrentUser
                                ? AppColors.electricBlue
                                : AppColors.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          row.managerName,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${AppFormatters.score(row.points)} pts',
                    style: AppTheme.numericStyle.copyWith(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
