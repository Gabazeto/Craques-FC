import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/mock/app_defaults.dart';
import '../data/models/formation.dart';
import '../data/models/player.dart';
import '../data/models/scout.dart';
import '../data/models/tactical_boost.dart';

class ActionFeedback {
  const ActionFeedback({required this.success, required this.message});
  final bool success;
  final String message;
}

class LiveTeamScoreSummary {
  const LiveTeamScoreSummary({
    required this.baseAndCaptainTotal,
    required this.boostBonusTotal,
  });

  final double baseAndCaptainTotal;
  final double boostBonusTotal;

  double get grandTotal => baseAndCaptainTotal + boostBonusTotal;
}

class TeamState {
  const TeamState({
    required this.teamName,
    required this.managerName,
    required this.isVip,
    required this.cashBalance,
    required this.lastRoundScore,
    required this.marketClosesAt,
    required this.formation,
    required this.slots,
    required this.playerCache,
    required this.captainPlayerId,
    required this.captainMultiplier,
    required this.selectedBoostId,
  });

  final String teamName;
  final String managerName;
  final bool isVip;
  final double cashBalance;
  final double lastRoundScore;
  final DateTime marketClosesAt;
  final TacticalFormation formation;
  final Map<String, String> slots; // slotId -> playerId
  final Map<String, Player> playerCache;
  final String? captainPlayerId;
  final double captainMultiplier;
  final String? selectedBoostId;

  Player? resolvePlayer(String playerId) => playerCache[playerId];

  List<Player> get fieldedPlayers {
    final result = <Player>[];
    for (final playerId in slots.values) {
      final player = resolvePlayer(playerId);
      if (player != null) result.add(player);
    }
    return result;
  }

  TacticalBoost? get activeBoost {
    if (selectedBoostId == null) return null;
    for (final b in AppDefaults.tacticalBoosts) {
      if (b.id == selectedBoostId) return b;
    }
    return null;
  }

  double get teamPrice =>
      fieldedPlayers.fold<double>(0.0, (sum, p) => sum + p.preco);

  double get totalEquity => cashBalance + teamPrice;

  bool isPlayerFielded(String playerId) => slots.values.contains(playerId);

  int countForPosition(PlayerPosition position) {
    int count = 0;
    for (final playerId in slots.values) {
      final p = resolvePlayer(playerId);
      if (p?.posicao == position) count++;
    }
    return count;
  }

  String? firstAvailableSlotFor(PlayerPosition position) {
    if (position == PlayerPosition.tec) {
      return slots.containsKey(TacticalFormation.coachSlot.slotId)
          ? null
          : TacticalFormation.coachSlot.slotId;
    }
    for (final slot in formation.pitchSlots) {
      if (slot.position == position && !slots.containsKey(slot.slotId)) {
        return slot.slotId;
      }
    }
    return null;
  }

  LiveTeamScoreSummary computeLiveScore(
    Map<String, LivePlayerMatchStats> liveMap,
  ) {
    double playersSum = 0.0;
    double boostBonus = 0.0;
    final boost = activeBoost;

    for (final player in fieldedPlayers) {
      final stats = liveMap[player.id];
      final base = stats?.baseScore ?? 0.0;
      final isCap = captainPlayerId == player.id;
      playersSum += isCap ? base * captainMultiplier : base;

      if (boost != null && stats != null) {
        switch (boost.type) {
          case TacticalBoostType.muralhaDefensiva:
            final isDefensive = player.posicao == PlayerPosition.gol ||
                player.posicao == PlayerPosition.lat ||
                player.posicao == PlayerPosition.zag;
            if (isDefensive) {
              for (final s in stats.scouts) {
                if (s.code == 'SG') boostBonus += s.quantity * 3.0;
              }
            }
            break;
          case TacticalBoostType.ataqueTotal:
            for (final s in stats.scouts) {
              if (s.code == 'G') boostBonus += s.quantity * 2.0;
            }
            break;
          case TacticalBoostType.bolaParada:
            for (final s in stats.scouts) {
              if (s.code == 'A') boostBonus += s.quantity * 1.5;
            }
            break;
        }
      }
    }

    return LiveTeamScoreSummary(
      baseAndCaptainTotal: playersSum,
      boostBonusTotal: boostBonus,
    );
  }

  TeamState copyWith({
    String? teamName,
    String? managerName,
    TacticalFormation? formation,
    double? cashBalance,
    Map<String, String>? slots,
    Map<String, Player>? playerCache,
    String? captainPlayerId,
    bool clearCaptain = false,
    String? selectedBoostId,
    bool clearBoost = false,
  }) {
    return TeamState(
      teamName: teamName ?? this.teamName,
      managerName: managerName ?? this.managerName,
      isVip: isVip,
      cashBalance: cashBalance ?? this.cashBalance,
      lastRoundScore: lastRoundScore,
      marketClosesAt: marketClosesAt,
      formation: formation ?? this.formation,
      slots: slots ?? this.slots,
      playerCache: playerCache ?? this.playerCache,
      captainPlayerId:
          clearCaptain ? null : (captainPlayerId ?? this.captainPlayerId),
      captainMultiplier: captainMultiplier,
      selectedBoostId:
          clearBoost ? null : (selectedBoostId ?? this.selectedBoostId),
    );
  }
}

class TeamNotifier extends StateNotifier<TeamState> {
  TeamNotifier() : super(_buildInitialState());

  bool _hasUserModifiedLineup = false;

  /// Estado inicial limpo sem lista fixa de jogadores mockados.
  static TeamState _buildInitialState() {
    return TeamState(
      teamName: 'Esquadrão Azul',
      managerName: 'Gabriel FC',
      isVip: true,
      cashBalance: 165.00,
      lastRoundScore: 84.35,
      marketClosesAt:
          DateTime.now().add(const Duration(days: 2, hours: 14, minutes: 20)),
      formation: TacticalFormation.f433,
      slots: const {},
      playerCache: const {},
      captainPlayerId: null,
      captainMultiplier: 2.0,
      selectedBoostId: 'boost_ataque',
    );
  }

  /// Auto-escala a partir dos jogadores reais recém-carregados da API/Supabase (se a escalação ainda estiver vazia).
  void autoPopulateIfEmpty(List<Player> availablePlayers) {
    if (_hasUserModifiedLineup || state.slots.isNotEmpty || availablePlayers.isEmpty) {
      return;
    }

    final nextSlots = <String, String>{};
    final nextCache = <String, Player>{};
    var remainingCash = state.cashBalance;
    String? captainId;

    void pickForSlot(PitchSlot slot) {
      final candidate = availablePlayers.where((p) {
        return p.posicao == slot.position &&
            p.status == PlayerStatus.provavel &&
            !nextSlots.values.contains(p.id) &&
            remainingCash + 0.001 >= p.preco;
      }).firstOrNull;

      if (candidate != null) {
        nextSlots[slot.slotId] = candidate.id;
        nextCache[candidate.id] = candidate;
        remainingCash -= candidate.preco;
        if (slot.position == PlayerPosition.ata && captainId == null) {
          captainId = candidate.id;
        }
      }
    }

    // Preenche 10 titulares + 1 técnico (deixa o último ATA livre para teste rápido no Mercado)
    final pitchSlots = state.formation.pitchSlots;
    for (int i = 0; i < pitchSlots.length; i++) {
      final slot = pitchSlots[i];
      if (slot.slotId == 'ATA_3') continue;
      pickForSlot(slot);
    }
    pickForSlot(TacticalFormation.coachSlot);

    if (nextSlots.isEmpty) return;

    state = state.copyWith(
      cashBalance: remainingCash,
      slots: nextSlots,
      playerCache: nextCache,
      captainPlayerId: captainId ?? nextSlots.values.first,
    );
  }

  ActionFeedback buyPlayer(Player player) {
    _hasUserModifiedLineup = true;
    if (state.isPlayerFielded(player.id)) {
      return ActionFeedback(
        success: false,
        message: '${player.nome} já está escalado no seu time.',
      );
    }

    final slotId = state.firstAvailableSlotFor(player.posicao);
    if (slotId == null) {
      final limit = state.formation.limitFor(player.posicao);
      return ActionFeedback(
        success: false,
        message:
            'Limite de ${player.posicao.code} ($limit) atingido no esquema ${state.formation.label}. Venda um jogador da posição antes.',
      );
    }

    if (state.cashBalance + 0.001 < player.preco) {
      return ActionFeedback(
        success: false,
        message:
            'Saldo insuficiente! Faltam C\$ ${(player.preco - state.cashBalance).toStringAsFixed(2)}.',
      );
    }

    final nextSlots = Map<String, String>.from(state.slots);
    nextSlots[slotId] = player.id;
    final nextCache = Map<String, Player>.from(state.playerCache)
      ..[player.id] = player;

    final shouldAutoCaptain =
        state.captainPlayerId == null && player.posicao != PlayerPosition.tec;

    state = state.copyWith(
      cashBalance: state.cashBalance - player.preco,
      slots: nextSlots,
      playerCache: nextCache,
      captainPlayerId: shouldAutoCaptain ? player.id : state.captainPlayerId,
    );

    return ActionFeedback(
      success: true,
      message:
          '${player.nome} contratado por C\$ ${player.preco.toStringAsFixed(2)}!',
    );
  }

  ActionFeedback sellPlayer(Player player) {
    _hasUserModifiedLineup = true;
    String? slotToRemove;
    state.slots.forEach((slotId, playerId) {
      if (playerId == player.id) slotToRemove = slotId;
    });

    if (slotToRemove == null) {
      return ActionFeedback(
        success: false,
        message: '${player.nome} não está na escalação.',
      );
    }

    final nextSlots = Map<String, String>.from(state.slots)
      ..remove(slotToRemove);

    final removedCaptain = state.captainPlayerId == player.id;

    state = state.copyWith(
      cashBalance: state.cashBalance + player.preco,
      slots: nextSlots,
      clearCaptain: removedCaptain,
    );

    return ActionFeedback(
      success: true,
      message:
          '${player.nome} vendido (+C\$ ${player.preco.toStringAsFixed(2)}).',
    );
  }

  ActionFeedback setFormation(TacticalFormation newFormation) {
    if (newFormation == state.formation) {
      return ActionFeedback(
        success: true,
        message: 'Esquema ${newFormation.label} já ativo.',
      );
    }

    final nextSlots = <String, String>{};
    double refundedCash = 0.0;
    int removedCount = 0;

    final coachId = state.slots[TacticalFormation.coachSlot.slotId];
    if (coachId != null) {
      nextSlots[TacticalFormation.coachSlot.slotId] = coachId;
    }

    for (final position in PlayerPosition.values) {
      if (position == PlayerPosition.tec) continue;

      final currentOfPos = state.fieldedPlayers
          .where((p) => p.posicao == position)
          .toList();
      final targetSlots = newFormation.pitchSlots
          .where((s) => s.position == position)
          .toList();

      for (int i = 0; i < currentOfPos.length; i++) {
        final player = currentOfPos[i];
        if (i < targetSlots.length) {
          nextSlots[targetSlots[i].slotId] = player.id;
        } else {
          refundedCash += player.preco;
          removedCount++;
        }
      }
    }

    final captainStillFielded = state.captainPlayerId != null &&
        nextSlots.values.contains(state.captainPlayerId);

    state = state.copyWith(
      formation: newFormation,
      slots: nextSlots,
      cashBalance: state.cashBalance + refundedCash,
      clearCaptain: !captainStillFielded,
    );

    if (removedCount > 0) {
      return ActionFeedback(
        success: true,
        message:
            'Esquema alterado para ${newFormation.label}. $removedCount atleta(s) devolvido(s) ao caixa (+C\$ ${refundedCash.toStringAsFixed(2)}).',
      );
    }

    return ActionFeedback(
      success: true,
      message: 'Esquema alterado para ${newFormation.label}.',
    );
  }

  ActionFeedback setCaptain(String playerId) {
    final player = state.resolvePlayer(playerId);
    if (player == null || player.posicao == PlayerPosition.tec) {
      return const ActionFeedback(
        success: false,
        message: 'Apenas jogadores de linha ou goleiro podem ser Capitão.',
      );
    }
    if (!state.isPlayerFielded(playerId)) {
      return const ActionFeedback(
        success: false,
        message: 'Escale o jogador antes de defini-lo como Capitão.',
      );
    }

    state = state.copyWith(captainPlayerId: playerId);
    return ActionFeedback(
      success: true,
      message: '${player.nome} agora é o Capitão (2x)!',
    );
  }

  ActionFeedback selectBoost(TacticalBoost boost) {
    if (state.selectedBoostId == boost.id) {
      state = state.copyWith(clearBoost: true);
      return ActionFeedback(
        success: true,
        message: 'Boost "${boost.title}" desativado.',
      );
    }
    state = state.copyWith(selectedBoostId: boost.id);
    return ActionFeedback(
      success: true,
      message: 'Boost "${boost.title}" ativado para a rodada!',
    );
  }

  void setTeamIdentity({
    required String teamName,
    required String managerName,
  }) {
    state = state.copyWith(
      teamName: teamName.trim().isEmpty ? state.teamName : teamName.trim(),
      managerName:
          managerName.trim().isEmpty ? state.managerName : managerName.trim(),
    );
  }

  void updateCachedPlayer(Player updated) {
    if (!state.playerCache.containsKey(updated.id)) return;
    final nextCache = Map<String, Player>.from(state.playerCache)
      ..[updated.id] = updated;
    state = state.copyWith(playerCache: nextCache);
  }
}

final teamProvider = StateNotifierProvider<TeamNotifier, TeamState>(
  (ref) => TeamNotifier(),
);
