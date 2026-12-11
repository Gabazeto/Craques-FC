import 'dotenv/config';
import { pathToFileURL } from 'node:url';
import {
  ApiFootballClient,
  type ApiFootballSquadPlayer,
} from './apiFootballClient.js';
import { createSupabaseServiceClient } from './supabaseClient.js';
import type { PlayerPosition } from './types.js';

const RATE_LIMIT_DELAY_MS = 1500;

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export function mapApiFootballPosition(rawPosition: string): PlayerPosition {
  switch (rawPosition.trim().toLowerCase()) {
    case 'goalkeeper':
      return 'GOL';
    case 'defender':
      return 'ZAG';
    case 'midfielder':
      return 'MEI';
    case 'attacker':
      return 'ATA';
    default:
      return 'MEI';
  }
}

/**
 * Gera preço inicial equilibrado entre C$ 5.00 e C$ 18.00 conforme posição e camisa/idade.
 */
export function computeBalancedInitialPrice(
  position: PlayerPosition,
  player: Pick<ApiFootballSquadPlayer, 'id' | 'age' | 'number'>,
): number {
  const baseByPosition: Record<PlayerPosition, number> = {
    GOL: 7.5,
    LAT: 8.5,
    ZAG: 8.0,
    MEI: 10.0,
    ATA: 11.0,
    TEC: 9.0,
  };

  const base = baseByPosition[position];
  const shirtBonus =
    player.number !== null && player.number >= 1 && player.number <= 11
      ? 2.2
      : 0.0;
  const ageFactor =
    player.age !== null && player.age >= 22 && player.age <= 29 ? 1.4 : 0.4;
  const spread = ((player.id % 35) - 15) * 0.12;

  const raw = base + shirtBonus + ageFactor + spread;
  const clamped = Math.min(18.0, Math.max(5.0, raw));
  return Math.round(clamped * 100) / 100;
}

function buildClubSigla(name: string, code: string | null, teamId: number): string {
  if (code && code.trim().length >= 2) {
    return code.trim().toUpperCase().slice(0, 5);
  }
  const letters = name
    .replace(/[^A-Za-zÀ-ÿ]/g, '')
    .toUpperCase()
    .slice(0, 3);
  return letters.length >= 2 ? letters : `T${teamId}`.slice(0, 5);
}

export interface SyncPlayersOptions {
  apiLeagueId?: number;
  targetSeason?: number;
  competitionName?: string;
  emTeste?: boolean;
  onLog?: (line: string) => void;
}

export interface SampleSyncedPlayer {
  api_external_id: number;
  nome: string;
  posicao: PlayerPosition;
  clube: string;
  photo_url: string;
}

export interface SyncPlayersSummary {
  success: boolean;
  competitionId: string;
  apiLeagueId: number;
  targetSeason: number;
  apiSeasonUsed: number;
  clubsCount: number;
  playersCount: number;
  samplePlayers: SampleSyncedPlayer[];
  logs: string[];
}

/**
 * Sincroniza clubes e elencos (nomes + fotos reais) de um campeonato da API-Football
 * com fallback automático de temporada: tenta season=2027 e, se retornar [], busca season=2026.
 */
export async function syncCompetitionSquads(
  options: SyncPlayersOptions = {},
): Promise<SyncPlayersSummary> {
  const apiKey = process.env.API_FOOTBALL_KEY?.trim() ?? '';
  if (!apiKey || apiKey === 'your-api-football-key') {
    throw new Error(
      'API_FOOTBALL_KEY não configurada no backend/.env. Informe sua chave da API-Football para sincronizar.',
    );
  }

  const apiLeagueId =
    options.apiLeagueId ??
    Number(process.env.LEAGUE_ID ?? process.env.API_FOOTBALL_LEAGUE_ID ?? 477);
  const targetSeason =
    options.targetSeason ??
    Number(process.env.SEASON ?? process.env.API_FOOTBALL_SEASON ?? 2027);
  const competitionName =
    options.competitionName ??
    (apiLeagueId === 477
      ? `Gauchão ${targetSeason}`
      : apiLeagueId === 71
        ? `Brasileirão Série A ${targetSeason}`
        : `Campeonato #${apiLeagueId}`);

  const logs: string[] = [];
  const log = (msg: string) => {
    const line = `[CraqueFC Sync] ${msg}`;
    logs.push(line);
    console.log(line);
    options.onLog?.(line);
  };

  const supabase = createSupabaseServiceClient();
  const apiClient = new ApiFootballClient({
    baseUrl:
      process.env.API_FOOTBALL_BASE_URL ?? 'https://v3.football.api-sports.io',
    apiKey,
    leagueId: apiLeagueId,
    season: targetSeason,
  });

  // 1. Garante o registro do campeonato na tabela `competitions`
  const { data: compRow, error: compError } = await supabase
    .from('competitions')
    .upsert(
      {
        api_league_id: apiLeagueId,
        nome: competitionName,
        temporada: targetSeason,
        ativo: true,
        em_teste: options.emTeste ?? apiLeagueId === 477,
      },
      { onConflict: 'api_league_id,temporada' },
    )
    .select('id')
    .single<{ id: string }>();

  if (compError || !compRow) {
    throw new Error(
      `Erro ao registrar campeonato no Supabase: ${compError?.message ?? 'desconhecido'}`,
    );
  }

  // 2. Consulta season=targetSeason; se vazio ([]), fallback automático para season=2026
  log(`Consultando clubes league=${apiLeagueId} season=${targetSeason}...`);
  let apiSeasonUsed = targetSeason;
  let teams = await apiClient.getLeagueTeams(apiLeagueId, targetSeason);

  if (teams.length === 0 && targetSeason > 2026) {
    apiSeasonUsed = 2026;
    log(
      `Season ${targetSeason} retornou []. Aplicando fallback automático para season=2026...`,
    );
    teams = await apiClient.getLeagueTeams(apiLeagueId, 2026);
  }

  log(
    `${teams.length} clube(s) encontrado(s) (season API=${apiSeasonUsed}) para ${competitionName}.`,
  );

  let clubsCount = 0;
  let playersCount = 0;
  const samplePlayers: SampleSyncedPlayer[] = [];

  for (let i = 0; i < teams.length; i++) {
    const entry = teams[i];
    const team = entry.team;
    const sigla = buildClubSigla(team.name, team.code, team.id);

    const { data: upsertedClub, error: clubError } = await supabase
      .from('clubs')
      .upsert(
        {
          competition_id: compRow.id,
          api_external_id: team.id,
          nome: team.name,
          sigla,
          logo_url: team.logo ?? '',
        },
        { onConflict: 'api_external_id' },
      )
      .select('id')
      .single<{ id: string }>();

    if (clubError || !upsertedClub) {
      log(`Falha ao salvar clube ${team.name}: ${clubError?.message}`);
      continue;
    }
    clubsCount++;

    const squadBlocks = await apiClient.getTeamSquad(team.id);
    const squadPlayers = squadBlocks[0]?.players ?? [];

    const playerRows = squadPlayers.map((p) => {
      const posicao = mapApiFootballPosition(p.position);
      const preco = computeBalancedInitialPrice(posicao, p);
      const photoUrl =
        p.photo && p.photo.trim().length > 0
          ? p.photo.trim()
          : `https://media.api-sports.io/football/players/${p.id}.png`;

      if (samplePlayers.length < 5) {
        samplePlayers.push({
          api_external_id: p.id,
          nome: p.name,
          posicao,
          clube: team.name,
          photo_url: photoUrl,
        });
      }

      return {
        api_external_id: p.id,
        nome: p.name,
        posicao,
        club_id: upsertedClub.id,
        photo_url: photoUrl,
        preco,
        status: 'provavel',
        em_alta: preco >= 14.0,
      };
    });

    if (playerRows.length > 0) {
      const { error: playersError } = await supabase
        .from('players')
        .upsert(playerRows, { onConflict: 'api_external_id' });

      if (playersError) {
        log(`Erro ao salvar elenco de ${team.name}: ${playersError.message}`);
      } else {
        playersCount += playerRows.length;
        log(
          `(${i + 1}/${teams.length}) ${team.name}: ${playerRows.length} atleta(s) salvos.`,
        );
      }
    }

    if (i < teams.length - 1) {
      await sleep(RATE_LIMIT_DELAY_MS);
    }
  }

  log(
    `Concluído! ${clubsCount} clubes e ${playersCount} atletas sincronizados para ${competitionName}.`,
  );

  return {
    success: true,
    competitionId: compRow.id,
    apiLeagueId,
    targetSeason,
    apiSeasonUsed,
    clubsCount,
    playersCount,
    samplePlayers,
    logs,
  };
}

export const syncBrasileiraoSquads = syncCompetitionSquads;

if (
  process.argv[1] &&
  import.meta.url === pathToFileURL(process.argv[1]).href
) {
  const cliLeagueId = process.argv[2] ? Number(process.argv[2]) : undefined;
  const cliSeason = process.argv[3] ? Number(process.argv[3]) : undefined;
  syncCompetitionSquads({
    apiLeagueId: cliLeagueId,
    targetSeason: cliSeason,
  }).catch((err) => {
    console.error('[CraqueFC Sync] Erro fatal:', err);
    process.exitCode = 1;
  });
}
