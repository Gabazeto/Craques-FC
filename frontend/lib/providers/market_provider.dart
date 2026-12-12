import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/mock/app_defaults.dart';
import '../data/models/club.dart';
import '../data/models/competition.dart';
import '../data/models/league.dart';
import '../data/models/player.dart';
import '../data/models/scout.dart';
import '../data/models/sponsor.dart';
import '../data/services/api_football_sync_service.dart';
import '../data/services/supabase_service.dart';
import 'team_provider.dart';

final supabaseServiceProvider = Provider<SupabaseBackendService>(
  (ref) => SupabaseBackendService(),
);

final apiFootballSyncServiceProvider = Provider<ApiFootballSyncService>(
  (ref) => ApiFootballSyncService(),
);

/// Campeonatos disponíveis (`competitions`) com Gauchão 2027 ativo por padrão.
class CompetitionsNotifier extends StateNotifier<List<Competition>> {
  CompetitionsNotifier(this._service, this._ref)
      : super(AppDefaults.competitions) {
    _load();
  }

  final SupabaseBackendService _service;
  final Ref _ref;

  Future<void> _load() async {
    final items = await _service.fetchCompetitions();
    if (mounted) state = items;
  }

  Future<void> toggleActive(String competitionId, bool ativo) async {
    state = [
      for (final c in state)
        if (c.id == competitionId) c.copyWith(ativo: ativo) else c,
    ];
    await _service.setCompetitionActive(
      competitionId: competitionId,
      ativo: ativo,
    );
  }

  Future<SyncGauchaoResult> syncGauchao({
    int apiLeagueId = 477,
    int targetSeason = 2027,
    String competitionName = 'Gauchão 2027',
    String? directApiKey,
    RosterSyncMethod syncMethod = RosterSyncMethod.recentFixtures,
    DataProviderType provider = DataProviderType.apiFootball,
    String sportmonksKey = '',
    String footballDataKey = '',
    void Function(double progress, String statusText)? onProgress,
  }) async {
    final cleanKey = directApiKey?.trim() ?? '';
    final useDirect =
        cleanKey.isNotEmpty || provider != DataProviderType.apiFootball;
    if (useDirect) {
      final res = await _ref.read(apiFootballSyncServiceProvider).syncDirectly(
            apiKey: cleanKey,
            apiLeagueId: apiLeagueId,
            targetSeason: targetSeason,
            competitionName: competitionName,
            syncMethod: syncMethod,
            provider: provider,
            sportmonksKey: sportmonksKey,
            footballDataKey: footballDataKey,
            existingClubs: _ref.read(clubsCatalogProvider),
            existingPlayers: _ref.read(playersCatalogProvider).players,
            onProgress: onProgress,
          );
      if (res.success) {
        if (res.syncedClubs.isNotEmpty) {
          _ref.read(clubsCatalogProvider.notifier).setClubs(res.syncedClubs);
        }
        if (res.syncedPlayers.isNotEmpty) {
          _ref
              .read(playersCatalogProvider.notifier)
              .setDirectSyncedPlayers(res.syncedPlayers);
        } else {
          await _ref.read(playersCatalogProvider.notifier).reload();
        }
        final nextTimes = Map<String, DateTime>.from(
          _ref.read(clubSyncTimestampsProvider),
        );
        final now = DateTime.now();
        for (final club in res.syncedClubs) {
          nextTimes[club.id] = now;
        }
        _ref.read(clubSyncTimestampsProvider.notifier).state = nextTimes;
        _ref.read(marketFilterProvider.notifier).setClub(null);
        await _load();
      }
      return res;
    }

    final res = await _service.syncGauchao(
      apiLeagueId: apiLeagueId,
      targetSeason: targetSeason,
      competitionName: competitionName,
      syncMethod: syncMethod.apiValue,
      provider: provider.apiValue,
    );
    if (res.success) {
      await _load();
      await _ref.read(playersCatalogProvider.notifier).reload();
      _ref.read(marketFilterProvider.notifier).setClub(null);
    }
    return res;
  }
}

final clubSyncTimestampsProvider = StateProvider<Map<String, DateTime>>(
  (ref) => const {},
);

final competitionsProvider =
    StateNotifierProvider<CompetitionsNotifier, List<Competition>>(
  (ref) => CompetitionsNotifier(ref.watch(supabaseServiceProvider), ref),
);

final selectedCompetitionIdProvider = StateProvider<String>(
  (ref) => AppDefaults.defaultCompetitionId,
);

final activeCompetitionsProvider = Provider<List<Competition>>((ref) {
  final all = ref.watch(competitionsProvider);
  final active = all.where((c) => c.ativo).toList();
  return active.isEmpty ? all : active;
});

final selectedCompetitionProvider = Provider<Competition>((ref) {
  final selectedId = ref.watch(selectedCompetitionIdProvider);
  final active = ref.watch(activeCompetitionsProvider);
  return active.firstWhere(
    (c) => c.id == selectedId,
    orElse: () => active.first,
  );
});

/// Clubes carregados diretamente da tabela `clubs` ou de `GET /api/players`.
class ClubsCatalogNotifier extends StateNotifier<List<Club>> {
  ClubsCatalogNotifier() : super(const []);

  void setClubs(List<Club> clubs) {
    state = clubs;
  }
}

final clubsCatalogProvider =
    StateNotifierProvider<ClubsCatalogNotifier, List<Club>>(
  (ref) => ClubsCatalogNotifier(),
);

final activeCompetitionClubsProvider = Provider<List<Club>>((ref) {
  final comp = ref.watch(selectedCompetitionProvider);
  final allClubs = ref.watch(clubsCatalogProvider);
  final filtered =
      allClubs.where((c) => c.competitionId == comp.id).toList();
  return filtered.isEmpty ? allClubs : filtered;
});

/// Patrocinadores dinâmicos da tabela `sponsors`.
class SponsorsNotifier extends StateNotifier<List<Sponsor>> {
  SponsorsNotifier(this._service) : super(AppDefaults.sponsors) {
    _load();
  }

  final SupabaseBackendService _service;

  Future<void> _load() async {
    final items = await _service.fetchActiveSponsors();
    if (mounted) state = items;
  }

  Future<void> upsertSponsor(Sponsor sponsor) async {
    final idx = state.indexWhere((s) => s.id == sponsor.id);
    if (idx >= 0) {
      final next = List<Sponsor>.from(state);
      next[idx] = sponsor;
      state = next;
    } else {
      state = [sponsor, ...state];
    }
    await _service.upsertSponsor(sponsor);
  }
}

final sponsorsProvider = StateNotifierProvider<SponsorsNotifier, List<Sponsor>>(
  (ref) => SponsorsNotifier(ref.watch(supabaseServiceProvider)),
);

/// Estado do catálogo de jogadores carregado dinamicamente (sem lista fixa mockada).
class PlayersCatalogState {
  const PlayersCatalogState({
    this.players = const [],
    this.isLoading = false,
    this.errorMessage,
  });

  final List<Player> players;
  final bool isLoading;
  final String? errorMessage;

  PlayersCatalogState copyWith({
    List<Player>? players,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return PlayersCatalogState(
      players: players ?? this.players,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class PlayersCatalogNotifier extends StateNotifier<PlayersCatalogState> {
  PlayersCatalogNotifier(this._service, this._ref)
      : super(const PlayersCatalogState(isLoading: true)) {
    reload();
  }

  final SupabaseBackendService _service;
  final Ref _ref;

  Future<void> reload() async {
    if (!mounted) return;
    state = state.copyWith(isLoading: true, clearError: true);

    final payload = await _service.fetchCatalog();
    if (!mounted) return;

    if (payload.clubs.isNotEmpty) {
      _ref.read(clubsCatalogProvider.notifier).setClubs(payload.clubs);
    }

    if (payload.errorMessage != null && payload.players.isEmpty) {
      state = state.copyWith(
        players: const [],
        isLoading: false,
        errorMessage: payload.errorMessage,
      );
      return;
    }

    state = state.copyWith(
      players: payload.players,
      isLoading: false,
      clearError: true,
    );

    // Preenche escalação inicial com atletas reais do campeonato ativo
    final compClubs = _ref.read(activeCompetitionClubsProvider);
    final compClubIds = compClubs.map((c) => c.id).toSet();
    final compPlayers = compClubIds.isEmpty
        ? payload.players
        : payload.players.where((p) => compClubIds.contains(p.clubId)).toList();

    _ref.read(teamProvider.notifier).autoPopulateIfEmpty(compPlayers);
  }

  void setDirectSyncedPlayers(List<Player> synced) {
    state = state.copyWith(
      players: synced,
      isLoading: false,
      clearError: true,
    );
    _ref.read(teamProvider.notifier).autoPopulateIfEmpty(synced);
  }

  Future<void> updatePlayerEditorFields({
    required String playerId,
    PlayerStatus? status,
    bool? emAlta,
  }) async {
    Player? updatedPlayer;
    final nextAtivo = status == null ? null : status != PlayerStatus.transferido;
    final nextPlayers = [
      for (final p in state.players)
        if (p.id == playerId)
          updatedPlayer = p.copyWith(
            status: status,
            emAlta: emAlta,
            ativo: nextAtivo,
            ultimaAtualizacao: DateTime.now(),
          )
        else
          p,
    ];
    state = state.copyWith(players: nextPlayers);

    if (updatedPlayer != null) {
      _ref.read(teamProvider.notifier).updateCachedPlayer(updatedPlayer);
      await _service.updatePlayerStatus(
        playerId: playerId,
        status: updatedPlayer.status,
        emAlta: updatedPlayer.emAlta,
        ativo: updatedPlayer.ativo,
      );
    }
  }

  /// Marca jogadores antigos/inativos/duvidosos ou não relacionados como `ativo = false` / `transferido`.
  Future<int> cleanOutdatedPlayersForClub(String clubId) async {
    final outdatedIds = <String>[];
    final nextPlayers = <Player>[];
    final now = DateTime.now();

    for (final p in state.players) {
      if (p.clubId == clubId &&
          (!p.ativo ||
              p.status == PlayerStatus.transferido ||
              p.status == PlayerStatus.machucado)) {
        outdatedIds.add(p.id);
        nextPlayers.add(
          p.copyWith(
            ativo: false,
            status: PlayerStatus.transferido,
            ultimaAtualizacao: now,
          ),
        );
      } else {
        nextPlayers.add(p);
      }
    }

    state = state.copyWith(players: nextPlayers);
    if (outdatedIds.isNotEmpty) {
      await _service.markPlayersInactive(outdatedIds);
    }
    final nextTimes = Map<String, DateTime>.from(
      _ref.read(clubSyncTimestampsProvider),
    )..[clubId] = now;
    _ref.read(clubSyncTimestampsProvider.notifier).state = nextTimes;
    await _ref.read(apiFootballSyncServiceProvider).saveClubSyncTimestamps(nextTimes);
    return outdatedIds.length;
  }

  Future<void> removePlayerFromClub(String playerId) async {
    final now = DateTime.now();
    state = state.copyWith(
      players: [
        for (final p in state.players)
          if (p.id == playerId)
            p.copyWith(
              ativo: false,
              status: PlayerStatus.transferido,
              ultimaAtualizacao: now,
            )
          else
            p,
      ],
    );
    await _service.markPlayersInactive([playerId]);
  }

  Future<void> addOrActivatePlayerInClub(Player player) async {
    final activePlayer = player.copyWith(
      ativo: true,
      status: PlayerStatus.provavel,
      ultimaAtualizacao: DateTime.now(),
    );
    final idx = state.players.indexWhere(
      (p) =>
          p.id == activePlayer.id ||
          (activePlayer.apiExternalId != null &&
              p.apiExternalId == activePlayer.apiExternalId),
    );
    final next = List<Player>.from(state.players);
    if (idx >= 0) {
      next[idx] = activePlayer;
    } else {
      next.insert(0, activePlayer);
    }
    state = state.copyWith(players: next);
    await _service.upsertManualPlayer(activePlayer);
  }
}

final playersCatalogProvider =
    StateNotifierProvider<PlayersCatalogNotifier, PlayersCatalogState>(
  (ref) => PlayersCatalogNotifier(ref.watch(supabaseServiceProvider), ref),
);

/// Filtros da tela de Mercado de Atletas.
class MarketFilterState {
  const MarketFilterState({
    this.searchQuery = '',
    this.position,
    this.clubId,
    this.onlyProbable = false,
    this.maxPrice = 20.0,
  });

  final String searchQuery;
  final PlayerPosition? position;
  final String? clubId;
  final bool onlyProbable;
  final double maxPrice;

  MarketFilterState copyWith({
    String? searchQuery,
    PlayerPosition? position,
    bool clearPosition = false,
    String? clubId,
    bool clearClub = false,
    bool? onlyProbable,
    double? maxPrice,
  }) {
    return MarketFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      position: clearPosition ? null : (position ?? this.position),
      clubId: clearClub ? null : (clubId ?? this.clubId),
      onlyProbable: onlyProbable ?? this.onlyProbable,
      maxPrice: maxPrice ?? this.maxPrice,
    );
  }
}

class MarketFilterNotifier extends StateNotifier<MarketFilterState> {
  MarketFilterNotifier() : super(const MarketFilterState());

  void setSearch(String query) => state = state.copyWith(searchQuery: query);
  void setPosition(PlayerPosition? pos) => state = state.copyWith(
        position: pos,
        clearPosition: pos == null,
      );
  void setClub(String? clubId) => state = state.copyWith(
        clubId: clubId,
        clearClub: clubId == null,
      );
  void toggleOnlyProbable(bool value) =>
      state = state.copyWith(onlyProbable: value);
  void setMaxPrice(double maxPrice) =>
      state = state.copyWith(maxPrice: maxPrice);
  void reset() => state = const MarketFilterState();
}

final marketFilterProvider =
    StateNotifierProvider<MarketFilterNotifier, MarketFilterState>(
  (ref) => MarketFilterNotifier(),
);

final filteredPlayersProvider = Provider<List<Player>>((ref) {
  final filter = ref.watch(marketFilterProvider);
  final catalogState = ref.watch(playersCatalogProvider);
  final compClubs = ref.watch(activeCompetitionClubsProvider);
  final compClubIds = compClubs.map((c) => c.id).toSet();
  final query = filter.searchQuery.trim().toLowerCase();

  final filtered = catalogState.players.where((p) {
    if (!p.ativo || p.status == PlayerStatus.transferido) return false;
    if (compClubIds.isNotEmpty && !compClubIds.contains(p.clubId)) {
      return false;
    }
    if (filter.position != null && p.posicao != filter.position) return false;
    if (filter.clubId != null && p.clubId != filter.clubId) return false;
    if (filter.onlyProbable && p.status != PlayerStatus.provavel) return false;
    if (p.preco > filter.maxPrice + 0.001) return false;
    if (query.isNotEmpty && !p.nome.toLowerCase().contains(query)) {
      return false;
    }
    return true;
  }).toList();

  filtered.sort((a, b) => b.mediaPontos.compareTo(a.mediaPontos));
  return filtered;
});

/// Parciais ao vivo conectadas ao Supabase Realtime (`player_round_stats`).
class LiveStatsNotifier extends StateNotifier<Map<String, LivePlayerMatchStats>> {
  LiveStatsNotifier(this._service) : super(AppDefaults.initialLiveStats) {
    _channel = _service.subscribeToRoundStats(
      onStatsUpdate: (playerId, updated) {
        if (mounted) {
          state = {...state, playerId: updated};
        }
      },
    );
  }

  final SupabaseBackendService _service;
  RealtimeChannel? _channel;

  bool get isRealtimeConnected => _service.isConfigured;

  void simulateLiveUpdate(String playerId) {
    final current = state[playerId];
    const newScout = ScoutEvent(
      code: 'DS',
      label: 'Desarme',
      quantity: 1,
      unitPoints: 1.5,
    );

    if (current == null) {
      state = {
        ...state,
        playerId: LivePlayerMatchStats(
          playerId: playerId,
          matchLabel: 'JOGO AO VIVO',
          matchMinute: '84\' 2ºT',
          isLive: true,
          scouts: const [newScout],
        ),
      };
      return;
    }

    final updatedScouts = List<ScoutEvent>.from(current.scouts);
    final dsIndex = updatedScouts.indexWhere((s) => s.code == 'DS');
    if (dsIndex >= 0) {
      final existing = updatedScouts[dsIndex];
      updatedScouts[dsIndex] = ScoutEvent(
        code: existing.code,
        label: existing.label,
        quantity: existing.quantity + 1,
        unitPoints: existing.unitPoints,
      );
    } else {
      updatedScouts.add(newScout);
    }

    state = {
      ...state,
      playerId: LivePlayerMatchStats(
        playerId: current.playerId,
        matchLabel: current.matchLabel,
        matchMinute: '86\' 2ºT',
        isLive: true,
        scouts: updatedScouts,
      ),
    };
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }
}

final liveStatsProvider =
    StateNotifierProvider<LiveStatsNotifier, Map<String, LivePlayerMatchStats>>(
  (ref) => LiveStatsNotifier(ref.watch(supabaseServiceProvider)),
);

/// Ligas Patrocinadas e Privadas.
class LeaguesNotifier extends StateNotifier<List<League>> {
  LeaguesNotifier(this._service) : super(AppDefaults.leagues) {
    _load();
  }

  final SupabaseBackendService _service;

  Future<void> _load() async {
    final items = await _service.fetchLeagues();
    if (mounted) state = items;
  }

  void toggleJoinSponsored(String leagueId) {
    state = [
      for (final league in state)
        if (league.id == leagueId)
          league.copyWith(
            joined: !league.joined,
            membersCount: league.joined
                ? league.membersCount - 1
                : league.membersCount + 1,
          )
        else
          league,
    ];
  }

  League createPrivateLeague(String nome) {
    final clean = nome.trim();
    final leagueName = clean.isEmpty ? 'Nova Liga CraqueFC' : clean;
    final suffix = (1000 + state.length * 137).toString();
    final code = 'CRQ-$suffix';
    final created = League(
      id: 'lig_priv_${DateTime.now().millisecondsSinceEpoch}',
      nome: leagueName,
      tipo: LeagueType.privada,
      codigoConvite: code,
      membersCount: 1,
      joined: true,
      standings: const [
        LeagueStanding(
          position: 1,
          teamName: 'Esquadrão Azul',
          managerName: 'Você (CraqueFC)',
          points: 98.60,
          isCurrentUser: true,
        ),
      ],
    );
    state = [created, ...state];
    _service.persistPrivateLeague(nome: leagueName, codigoConvite: code);
    return created;
  }
}

final leaguesProvider = StateNotifierProvider<LeaguesNotifier, List<League>>(
  (ref) => LeaguesNotifier(ref.watch(supabaseServiceProvider)),
);

/// Controle de Rodada e Mercado (usado pelo Painel do Editor e Cabeçalho Fixo).
class RoundControlState {
  const RoundControlState({
    this.roundNumber = 1,
    this.status = 'aberta',
    this.lastScoreSyncAt,
  });

  final int roundNumber;
  final String status;
  final DateTime? lastScoreSyncAt;

  bool get isMarketOpen => status == 'aberta';

  String get statusLabel {
    switch (status) {
      case 'aberta':
        return 'Mercado Aberto';
      case 'em_andamento':
        return 'Rodada em Andamento';
      case 'encerrada':
        return 'Rodada Encerrada';
      default:
        return 'Mercado Aberto';
    }
  }

  RoundControlState copyWith({
    int? roundNumber,
    String? status,
    DateTime? lastScoreSyncAt,
  }) {
    return RoundControlState(
      roundNumber: roundNumber ?? this.roundNumber,
      status: status ?? this.status,
      lastScoreSyncAt: lastScoreSyncAt ?? this.lastScoreSyncAt,
    );
  }
}

class RoundControlNotifier extends StateNotifier<RoundControlState> {
  RoundControlNotifier(this._service) : super(const RoundControlState());

  final SupabaseBackendService _service;

  Future<void> setRoundStatus(String nextStatus) async {
    state = state.copyWith(status: nextStatus);
    await _service.updateRoundStatus(
      roundNumber: state.roundNumber,
      status: nextStatus,
    );
  }

  void markManualScoreSync() {
    state = state.copyWith(lastScoreSyncAt: DateTime.now());
  }
}

final roundControlProvider =
    StateNotifierProvider<RoundControlNotifier, RoundControlState>(
  (ref) => RoundControlNotifier(ref.watch(supabaseServiceProvider)),
);
