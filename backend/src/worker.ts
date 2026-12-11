import 'dotenv/config';
import { pathToFileURL } from 'node:url';
import { ApiFootballClient } from './apiFootballClient.js';
import { toPlayerRoundStatsRow } from './scoringEngine.js';
import { createSupabaseServiceClient } from './supabaseClient.js';
import type { PlayerPosition, PlayerRoundStatsRow } from './types.js';

interface DbPlayerRef {
  id: string;
  api_external_id: number | null;
  posicao: PlayerPosition;
}

interface DbRoundRef {
  id: string;
  numero: number;
}

/**
 * Executa um ciclo completo de ingestão de scouts ao vivo e persistência no Supabase.
 */
export async function syncLiveRoundScores(): Promise<void> {
  const supabase = createSupabaseServiceClient();
  const leagueId = Number(
    process.env.LEAGUE_ID ?? process.env.API_FOOTBALL_LEAGUE_ID ?? 71,
  );
  const season = Number(
    process.env.SEASON ?? process.env.API_FOOTBALL_SEASON ?? 2026,
  );
  const apiClient = new ApiFootballClient({
    baseUrl: process.env.API_FOOTBALL_BASE_URL ?? 'https://v3.football.api-sports.io',
    apiKey: process.env.API_FOOTBALL_KEY ?? '',
    leagueId,
    season,
  });

  const { data: activeRound, error: roundError } = await supabase
    .from('rounds')
    .select('id, numero')
    .eq('status', 'em_andamento')
    .maybeSingle<DbRoundRef>();

  if (roundError) {
    throw new Error(`Erro ao consultar rodada em andamento: ${roundError.message}`);
  }
  if (!activeRound) {
    console.log('[CraqueFC Worker] Nenhuma rodada com status "em_andamento". Aguardando...');
    return;
  }

  const { data: players, error: playersError } = await supabase
    .from('players')
    .select('id, api_external_id, posicao')
    .not('api_external_id', 'is', null)
    .returns<DbPlayerRef[]>();

  if (playersError) {
    throw new Error(`Erro ao carregar catálogo de atletas: ${playersError.message}`);
  }

  const playerByExternalId = new Map<number, DbPlayerRef>();
  for (const player of players ?? []) {
    if (player.api_external_id !== null) {
      playerByExternalId.set(player.api_external_id, player);
    }
  }

  const fixtures = await apiClient.getLiveFixtures();
  console.log(
    `[CraqueFC Worker] Rodada #${activeRound.numero}: ${fixtures.length} partida(s) ao vivo.`,
  );

  const rowsToUpsert: PlayerRoundStatsRow[] = [];

  for (const fixture of fixtures) {
    const isHomeCleanSheet = (fixture.goals.away ?? 0) === 0;
    const isAwayCleanSheet = (fixture.goals.home ?? 0) === 0;
    const teamsStats = await apiClient.getFixturePlayerStats(fixture.fixture.id);

    for (const teamBlock of teamsStats) {
      const cleanSheet =
        teamBlock.team.id === fixture.teams.home.id
          ? isHomeCleanSheet
          : isAwayCleanSheet;

      for (const entry of teamBlock.players) {
        const dbPlayer = playerByExternalId.get(entry.player.id);
        const primaryStats = entry.statistics[0];
        if (!dbPlayer || !primaryStats) continue;

        const row = toPlayerRoundStatsRow(
          activeRound.id,
          dbPlayer.id,
          dbPlayer.posicao,
          { ...primaryStats, cleanSheet },
        );
        rowsToUpsert.push(row);
      }
    }
  }

  if (rowsToUpsert.length === 0) {
    console.log('[CraqueFC Worker] Nenhum scout mapeado para atualizar.');
    return;
  }

  const { error: upsertError } = await supabase
    .from('player_round_stats')
    .upsert(rowsToUpsert, { onConflict: 'round_id,player_id' });

  if (upsertError) {
    throw new Error(`Erro ao atualizar player_round_stats: ${upsertError.message}`);
  }

  console.log(
    `[CraqueFC Worker] ${rowsToUpsert.length} estatística(s) sincronizada(s) em tempo real.`,
  );
}

async function startWorker(): Promise<void> {
  const intervalMs = Number(process.env.POLL_INTERVAL_MS ?? 60_000);
  console.log(`[CraqueFC Worker] Iniciado (intervalo=${intervalMs}ms)`);

  const runTick = async () => {
    try {
      await syncLiveRoundScores();
    } catch (error) {
      console.error('[CraqueFC Worker] Falha no ciclo de coleta:', error);
    }
  };

  await runTick();
  setInterval(runTick, intervalMs);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  void startWorker();
}
