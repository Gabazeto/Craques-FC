import type {
  ApiFootballPlayerStatistics,
  MatchStatsInput,
  PlayerPosition,
  PlayerRoundStatsRow,
  PlayerScoreResult,
  ScoutBreakdownItem,
  ScoutKey,
  ScoutRule,
  ScoutTableConfig,
  ScoringOptions,
} from './types.js';

const DEFENSIVE_POSITIONS: readonly PlayerPosition[] = ['GOL', 'LAT', 'ZAG'];
const GOALKEEPER_ONLY: readonly PlayerPosition[] = ['GOL'];

/**
 * Tabela padrão e configurável de pontuação por scout do CraqueFC.
 * Inspirada na dinâmica clássica de Fantasy Game brasileiro.
 */
export const DEFAULT_SCOUT_TABLE: ScoutTableConfig = {
  gols: {
    code: 'G',
    label: 'Gol',
    points: 8.0,
  },
  assistencias: {
    code: 'A',
    label: 'Assistência',
    points: 5.0,
  },
  desarmes: {
    code: 'DS',
    label: 'Desarme',
    points: 1.5,
  },
  defesas_dificeis: {
    code: 'DE',
    label: 'Defesa Difícil',
    points: 3.0,
    eligiblePositions: GOALKEEPER_ONLY,
  },
  saldo_gols: {
    code: 'SG',
    label: 'Saldo de Gols (Clean Sheet)',
    points: 5.0,
    eligiblePositions: DEFENSIVE_POSITIONS,
  },
  cartao_amarelo: {
    code: 'CA',
    label: 'Cartão Amarelo',
    points: -1.0,
  },
  cartao_vermelho: {
    code: 'CV',
    label: 'Cartão Vermelho',
    points: -3.0,
  },
  gols_sofridos: {
    code: 'GS',
    label: 'Gol Sofrido',
    points: -1.0,
    eligiblePositions: GOALKEEPER_ONLY,
  },
  penalti_defendido: {
    code: 'DP',
    label: 'Pênalti Defendido',
    points: 7.0,
    eligiblePositions: GOALKEEPER_ONLY,
  },
  penalti_perdido: {
    code: 'PP',
    label: 'Pênalti Perdido',
    points: -4.0,
  },
  gol_contra: {
    code: 'GC',
    label: 'Gol Contra',
    points: -3.0,
  },
  faltas_cometidas: {
    code: 'FC',
    label: 'Falta Cometida',
    points: -0.3,
  },
};

function round2(value: number): number {
  return Math.round((value + Number.EPSILON) * 100) / 100;
}

function nonNegativeInt(value: unknown): number {
  if (typeof value !== 'number' || !Number.isFinite(value)) return 0;
  return Math.max(0, Math.floor(value));
}

function isApiFootballPayload(
  input: MatchStatsInput | ApiFootballPlayerStatistics,
): input is ApiFootballPlayerStatistics {
  return (
    'goals' in input ||
    'tackles' in input ||
    'cards' in input ||
    'games' in input ||
    'penalty' in input
  );
}

/**
 * Converte JSON bruto (CraqueFC ou API-Football) em scouts padronizados.
 */
export function normalizeMatchStatsJson(
  rawStats: MatchStatsInput | ApiFootballPlayerStatistics,
): Required<MatchStatsInput> {
  if (!isApiFootballPayload(rawStats)) {
    return {
      gols: nonNegativeInt(rawStats.gols),
      assistencias: nonNegativeInt(rawStats.assistencias),
      desarmes: nonNegativeInt(rawStats.desarmes),
      defesas_dificeis: nonNegativeInt(rawStats.defesas_dificeis),
      saldo_gols: nonNegativeInt(rawStats.saldo_gols),
      cartao_amarelo: nonNegativeInt(rawStats.cartao_amarelo),
      cartao_vermelho: nonNegativeInt(rawStats.cartao_vermelho),
      gols_sofridos: nonNegativeInt(rawStats.gols_sofridos),
      penalti_defendido: nonNegativeInt(rawStats.penalti_defendido),
      penalti_perdido: nonNegativeInt(rawStats.penalti_perdido),
      gol_contra: nonNegativeInt(rawStats.gol_contra),
      faltas_cometidas: nonNegativeInt(rawStats.faltas_cometidas),
    };
  }

  const minutes = nonNegativeInt(rawStats.games?.minutes);
  const conceded = nonNegativeInt(rawStats.goals?.conceded);
  const hasCleanSheet =
    rawStats.cleanSheet === true || (minutes >= 60 && conceded === 0);

  return {
    gols: nonNegativeInt(rawStats.goals?.total),
    assistencias: nonNegativeInt(rawStats.goals?.assists),
    desarmes: nonNegativeInt(rawStats.tackles?.total),
    defesas_dificeis: nonNegativeInt(rawStats.goals?.saves),
    saldo_gols: hasCleanSheet ? 1 : 0,
    cartao_amarelo: nonNegativeInt(rawStats.cards?.yellow),
    cartao_vermelho: nonNegativeInt(rawStats.cards?.red),
    gols_sofridos: conceded,
    penalti_defendido: nonNegativeInt(rawStats.penalty?.saved),
    penalti_perdido: nonNegativeInt(rawStats.penalty?.missed),
    gol_contra: nonNegativeInt(rawStats.ownGoals),
    faltas_cometidas: nonNegativeInt(rawStats.fouls?.committed),
  };
}

/**
 * Mescla a tabela padrão com overrides fornecidos por configuração.
 */
export function buildScoutTable(
  overrides?: ScoringOptions['scoutTable'],
): ScoutTableConfig {
  if (!overrides) return DEFAULT_SCOUT_TABLE;

  const merged = { ...DEFAULT_SCOUT_TABLE };
  for (const key of Object.keys(overrides) as ScoutKey[]) {
    const patch = overrides[key];
    if (patch) {
      merged[key] = { ...merged[key], ...patch } as ScoutRule;
    }
  }
  return merged;
}

/**
 * Calcula a nota final do jogador e o detalhamento de scouts a partir do JSON da partida.
 */
export function calculatePlayerScore(
  matchStatsJson: MatchStatsInput | ApiFootballPlayerStatistics,
  position: PlayerPosition,
  options: ScoringOptions = {},
): PlayerScoreResult {
  const scoutTable = buildScoutTable(options.scoutTable);
  const stats = normalizeMatchStatsJson(matchStatsJson);
  const breakdown: ScoutBreakdownItem[] = [];
  let total = 0;

  for (const key of Object.keys(scoutTable) as ScoutKey[]) {
    const quantity = stats[key];
    if (quantity <= 0) continue;

    const rule = scoutTable[key];
    if (
      rule.eligiblePositions &&
      !rule.eligiblePositions.includes(position)
    ) {
      continue;
    }

    const totalPoints = round2(quantity * rule.points);
    total += totalPoints;

    breakdown.push({
      scout: key,
      code: rule.code,
      label: rule.label,
      quantity,
      unitPoints: rule.points,
      totalPoints,
    });
  }

  return {
    pontuacaoTotal: round2(total),
    breakdown,
    normalizedStats: stats,
  };
}

/**
 * Constrói o registro pronto para upsert na tabela `player_round_stats`.
 */
export function toPlayerRoundStatsRow(
  roundId: string,
  playerId: string,
  position: PlayerPosition,
  matchStatsJson: MatchStatsInput | ApiFootballPlayerStatistics,
  options: ScoringOptions = {},
): PlayerRoundStatsRow {
  const result = calculatePlayerScore(matchStatsJson, position, options);
  const s = result.normalizedStats;

  return {
    round_id: roundId,
    player_id: playerId,
    gols: s.gols,
    assistencias: s.assistencias,
    desarmes: s.desarmes,
    defesas_dificeis: s.defesas_dificeis,
    saldo_gols: s.saldo_gols,
    cartao_amarelo: s.cartao_amarelo,
    cartao_vermelho: s.cartao_vermelho,
    gols_sofridos: s.gols_sofridos,
    pontuacao_total: result.pontuacaoTotal,
  };
}

/**
 * Calcula a pontuação da equipe escalada aplicando o multiplicador do Capitão (1.5x ou 2x).
 */
export function calculateLineupScore(
  playerScores: ReadonlyArray<{ playerId: string; pontuacaoTotal: number }>,
  captainPlayerId: string | null,
  captainMultiplier = 1.5,
): number {
  let sum = 0;
  for (const item of playerScores) {
    const multiplier =
      captainPlayerId !== null && item.playerId === captainPlayerId
        ? captainMultiplier
        : 1.0;
    sum += item.pontuacaoTotal * multiplier;
  }
  return round2(sum);
}
