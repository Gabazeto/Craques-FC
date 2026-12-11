import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/formatters.dart';
import 'data/models/competition.dart';
import 'features/leagues/leagues_screen.dart';
import 'features/lineup/lineup_screen.dart';
import 'features/live_scores/live_scores_screen.dart';
import 'features/market/market_screen.dart';
import 'providers/auth_provider.dart';
import 'providers/market_provider.dart';
import 'providers/navigation_provider.dart';
import 'providers/team_provider.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  late Timer _countdownTimer;
  Duration _remaining = Duration.zero;

  @override
  void initState() {
    super.initState();
    _syncRemaining();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) _syncRemaining();
    });
  }

  void _syncRemaining() {
    final closesAt = ref.read(teamProvider).marketClosesAt;
    setState(() {
      _remaining = closesAt.difference(DateTime.now());
    });
  }

  @override
  void dispose() {
    _countdownTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeTab = ref.watch(activeTabProvider);
    final team = ref.watch(teamProvider);
    final liveMap = ref.watch(liveStatsProvider);
    final roundState = ref.watch(roundControlProvider);
    final authState = ref.watch(authProvider);
    final competitions = ref.watch(activeCompetitionsProvider);
    final selectedComp = ref.watch(selectedCompetitionProvider);
    final liveSummary = team.computeLiveScore(liveMap);
    final isWide = MediaQuery.sizeOf(context).width >= 760;

    final body = switch (activeTab) {
      AppTab.lineup => const LineupScreen(),
      AppTab.market => const MarketScreen(),
      AppTab.liveScores => const LiveScoresScreen(),
      AppTab.leagues => const LeaguesScreen(),
    };

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Cabeçalho Superior Fixo
            _FixedCraqueHeader(
              team: team,
              remaining: _remaining,
              livePartialScore: liveSummary.grandTotal,
              roundState: roundState,
              competitions: competitions,
              selectedCompetition: selectedComp,
              onSelectCompetition: (compId) {
                ref.read(selectedCompetitionIdProvider.notifier).state = compId;
                ref.read(marketFilterProvider.notifier).setClub(null);
              },
              canSwitchToEditor: authState.user?.role.isEditor ?? false,
              onSwitchToEditor: () => ref
                  .read(authProvider.notifier)
                  .toggleEditorPreviewMode(false),
              onSignOut: () => ref.read(authProvider.notifier).signOut(),
            ),
            Expanded(
              child: isWide
                  ? Row(
                      children: [
                        NavigationRail(
                          backgroundColor: AppColors.surfaceCard,
                          selectedIndex: activeTab.indexValue,
                          onDestinationSelected: (index) {
                            ref.read(activeTabProvider.notifier).state =
                                AppTab.values[index];
                          },
                          labelType: NavigationRailLabelType.all,
                          indicatorColor: AppColors.electricBlueSoft,
                          selectedIconTheme: const IconThemeData(
                            color: AppColors.electricBlue,
                          ),
                          selectedLabelTextStyle: const TextStyle(
                            color: AppColors.electricBlue,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                          unselectedIconTheme: const IconThemeData(
                            color: AppColors.textMuted,
                          ),
                          unselectedLabelTextStyle: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          destinations: const [
                            NavigationRailDestination(
                              icon: Icon(Icons.sports_soccer_outlined),
                              selectedIcon: Icon(Icons.sports_soccer_rounded),
                              label: Text('Meu Time'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.storefront_outlined),
                              selectedIcon: Icon(Icons.storefront_rounded),
                              label: Text('Mercado'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.bolt_outlined),
                              selectedIcon: Icon(Icons.bolt_rounded),
                              label: Text('Ao Vivo'),
                            ),
                            NavigationRailDestination(
                              icon: Icon(Icons.emoji_events_outlined),
                              selectedIcon: Icon(Icons.emoji_events_rounded),
                              label: Text('Ligas'),
                            ),
                          ],
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(child: body),
                      ],
                    )
                  : body,
            ),
          ],
        ),
      ),
      bottomNavigationBar: isWide
          ? null
          : Container(
              decoration: const BoxDecoration(
                color: AppColors.surfaceCard,
                border: Border(
                  top: BorderSide(color: AppColors.borderSoft),
                ),
              ),
              child: NavigationBar(
                backgroundColor: AppColors.surfaceCard,
                indicatorColor: AppColors.electricBlueSoft,
                selectedIndex: activeTab.indexValue,
                onDestinationSelected: (index) {
                  ref.read(activeTabProvider.notifier).state =
                      AppTab.values[index];
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.sports_soccer_outlined),
                    selectedIcon: Icon(Icons.sports_soccer_rounded,
                        color: AppColors.electricBlue),
                    label: 'Meu Time',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.storefront_outlined),
                    selectedIcon: Icon(Icons.storefront_rounded,
                        color: AppColors.electricBlue),
                    label: 'Mercado',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.bolt_outlined),
                    selectedIcon:
                        Icon(Icons.bolt_rounded, color: AppColors.electricBlue),
                    label: 'Ao Vivo',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.emoji_events_outlined),
                    selectedIcon: Icon(Icons.emoji_events_rounded,
                        color: AppColors.electricBlue),
                    label: 'Ligas',
                  ),
                ],
              ),
            ),
    );
  }
}

class _FixedCraqueHeader extends StatelessWidget {
  const _FixedCraqueHeader({
    required this.team,
    required this.remaining,
    required this.livePartialScore,
    required this.roundState,
    required this.competitions,
    required this.selectedCompetition,
    required this.onSelectCompetition,
    required this.canSwitchToEditor,
    required this.onSwitchToEditor,
    required this.onSignOut,
  });

  final TeamState team;
  final Duration remaining;
  final double livePartialScore;
  final RoundControlState roundState;
  final List<Competition> competitions;
  final Competition selectedCompetition;
  final ValueChanged<String> onSelectCompetition;
  final bool canSwitchToEditor;
  final VoidCallback onSwitchToEditor;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final isCompactScreen = MediaQuery.sizeOf(context).width < 620;

    final statusPill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: roundState.isMarketOpen
            ? AppColors.pitchGreenSoft
            : AppColors.goldSoft,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: (roundState.isMarketOpen
                  ? AppColors.pitchGreen
                  : AppColors.gold)
              .withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: roundState.isMarketOpen
                  ? AppColors.pitchGreen
                  : AppColors.goldDark,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              roundState.isMarketOpen
                  ? 'Mercado Aberto • Fecha em ${AppFormatters.countdownCompact(remaining)}'
                  : roundState.statusLabel,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: roundState.isMarketOpen
                    ? AppColors.pitchGreenDark
                    : AppColors.goldDark,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );

    final competitionDropdown = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 230),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.electricBlueSoft,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: AppColors.electricBlue.withValues(alpha: 0.25),
          ),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: selectedCompetition.id,
            isDense: true,
            isExpanded: true,
            dropdownColor: AppColors.surfaceCard,
            icon: const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: AppColors.electricBlue,
            ),
            style: const TextStyle(
              color: AppColors.electricBlue,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
            items: [
              for (final comp in competitions)
                DropdownMenuItem<String>(
                  value: comp.id,
                  child: Text(
                    '🏆 ${comp.displayLabel}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (val) {
              if (val != null) onSelectCompetition(val);
            },
          ),
        ),
      ),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.surfaceCard,
        border: Border(
          bottom: BorderSide(color: AppColors.borderSoft, width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Linha 1: Logo CraqueFC + Seletor de Campeonatos + Ações
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.electricBlue, Color(0xFF2563EB)],
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.sports_soccer_rounded,
                  color: Colors.white,
                  size: 17,
                ),
              ),
              const SizedBox(width: 7),
              const Text(
                'Craque',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  letterSpacing: -0.4,
                ),
              ),
              const Text(
                'FC',
                style: TextStyle(
                  color: AppColors.electricBlue,
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(width: 8),
              if (!isCompactScreen) ...[
                Flexible(child: competitionDropdown),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: statusPill,
                  ),
                ),
              ] else
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: competitionDropdown,
                  ),
                ),
              if (canSwitchToEditor) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: onSwitchToEditor,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.goldSoft,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.gold),
                    ),
                    child: const Text(
                      'Editor',
                      style: TextStyle(
                        color: AppColors.goldDark,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Sair da conta',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                onPressed: onSignOut,
                icon: const Icon(
                  Icons.logout_rounded,
                  size: 18,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          if (isCompactScreen) ...[
            const SizedBox(height: 6),
            statusPill,
          ],
          const SizedBox(height: 10),

          // Linha 2: Barra com 4 métricas principais
          Row(
            children: [
              _HeaderMetricCell(
                label: 'Saldo',
                value: AppFormatters.currency(team.cashBalance),
                valueColor: AppColors.pitchGreenDark,
              ),
              const SizedBox(width: 6),
              _HeaderMetricCell(
                label: 'Preço do Time',
                value: AppFormatters.currency(team.teamPrice),
                valueColor: AppColors.textPrimary,
              ),
              const SizedBox(width: 6),
              _HeaderMetricCell(
                label: 'Última',
                value: '${AppFormatters.score(team.lastRoundScore)} pts',
                valueColor: AppColors.electricBlue,
              ),
              const SizedBox(width: 6),
              _HeaderMetricCell(
                label: 'Parcial Ao Vivo',
                value: '${AppFormatters.score(livePartialScore)} pts',
                valueColor: livePartialScore >= 0
                    ? AppColors.pitchGreenDark
                    : AppColors.alertRed,
                highlight: true,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderMetricCell extends StatelessWidget {
  const _HeaderMetricCell({
    required this.label,
    required this.value,
    required this.valueColor,
    this.highlight = false,
  });

  final String label;
  final String value;
  final Color valueColor;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        decoration: BoxDecoration(
          color: highlight ? AppColors.pitchGreenSoft : AppColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: highlight
                ? AppColors.pitchGreen.withValues(alpha: 0.35)
                : AppColors.borderSoft,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.numericStyle.copyWith(
                fontSize: 12,
                color: valueColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
