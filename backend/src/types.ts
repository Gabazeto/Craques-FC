export type PlayerPosition = 'GOL' | 'LAT' | 'ZAG' | 'MEI' | 'ATA' | 'TEC';

export type PlayerStatus = 'provavel' | 'duvida' | 'suspenso' | 'machucado' | 'nulo';

export type JerseyStyle = 'liso' | 'listrado_vertical' | 'listrado_horizontal';

export type RoundStatus = 'aberta' | 'em_andamento' | 'encerrada';

export type ScoutKey =
  | 'gols'
  | 'assistencias'
  | 'desarmes'
  | 'defesas_dificeis'
  | 'saldo_gols'
  | 'cartao_amarelo'
  | 'cartao_vermelho'
  | 'gols_sofridos'
  | 'penalti_defendido'
  | 'penalti_perdido'
  | 'gol_contra'
  | 'faltas_cometidas';

export interface ScoutRule {
  code: string;
  label: string;
  points: number;
  eligiblePositions?: readonly PlayerPosition[];
}

export type ScoutTableConfig = Record<ScoutKey, ScoutRule>;

export interface ScoringOptions {
  scoutTable?: Partial<Record<ScoutKey, Partial<ScoutRule>>>;
  captainMultiplier?: number;
}

/**
 * Formato normalizado de estatísticas da partida (compatível com player_round_stats).
 */
export interface MatchStatsInput {
  gols?: number;
  assistencias?: number;
  desarmes?: number;
  defesas_dificeis?: number;
  saldo_gols?: number;
  cartao_amarelo?: number;
  cartao_vermelho?: number;
  gols_sofridos?: number;
  penalti_defendido?: number;
  penalti_perdido?: number;
  gol_contra?: number;
  faltas_cometidas?: number;
}

/**
 * Formato bruto de estatística retornado pela API-Football (/fixtures/players).
 */
export interface ApiFootballPlayerStatistics {
  games?: {
    minutes?: number | null;
    position?: string | null;
  };
  goals?: {
    total?: number | null;
    conceded?: number | null;
    assists?: number | null;
    saves?: number | null;
  };
  tackles?: {
    total?: number | null;
    interceptions?: number | null;
  };
  fouls?: {
    committed?: number | null;
  };
  cards?: {
    yellow?: number | null;
    red?: number | null;
  };
  penalty?: {
    missed?: number | null;
    saved?: number | null;
  };
  ownGoals?: number | null;
  cleanSheet?: boolean;
}

export interface ScoutBreakdownItem {
  scout: ScoutKey;
  code: string;
  label: string;
  quantity: number;
  unitPoints: number;
  totalPoints: number;
}

export interface PlayerScoreResult {
  pontuacaoTotal: number;
  breakdown: ScoutBreakdownItem[];
  normalizedStats: Required<MatchStatsInput>;
}

export interface PlayerRoundStatsRow {
  round_id: string;
  player_id: string;
  gols: number;
  assistencias: number;
  desarmes: number;
  defesas_dificeis: number;
  saldo_gols: number;
  cartao_amarelo: number;
  cartao_vermelho: number;
  gols_sofridos: number;
  pontuacao_total: number;
}
