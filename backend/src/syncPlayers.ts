import 'dotenv/config';
import {
  ApiFootballClient,
  fetchTheSportsDbClubPlayers,
  type ApiFootballSquadPlayer,
} from './apiFootballClient.js';
import { createSupabaseServiceClient } from './supabaseClient.js';
import type { PlayerPosition } from './types.js';

const RATE_LIMIT_DELAY_MS = 1500;

export type SyncMethod =
  | 'recent_fixtures'
  | 'squads'
  | 'thesportsdb_combined';

export type DataProvider =
  | 'api_football'
  | 'thesportsdb'
  | 'sportmonks'
  | 'football_data';

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

export function normalizePlayerName(value: string): string {
  return value
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9\s]/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
}

export function mapApiFootballPosition(rawPosition: string): PlayerPosition {
  switch (rawPosition.trim().toLowerCase()) {
    case 'g':
    case 'gk':
    case 'goalkeeper':
      return 'GOL';
    case 'd':
    case 'df':
    case 'defender':
    case 'centre-back':
    case 'left-back':
    case 'right-back':
      return 'ZAG';
    case 'lwb':
    case 'rwb':
    case 'fullback':
      return 'LAT';
    case 'm':
    case 'mf':
    case 'midfielder':
    case 'central midfield':
    case 'attacking midfield':
    case 'defensive midfield':
      return 'MEI';
    case 'f':
    case 'fw':
    case 'attacker':
    case 'forward':
    case 'centre-forward':
    case 'left winger':
    case 'right winger':
      return 'ATA';
    case 'coach':
    case 'manager':
    case 'tec':
      return 'TEC';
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
  const spread = ((Math.abs(player.id) % 35) - 15) * 0.12;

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
  syncMethod?: SyncMethod;
  provider?: DataProvider;
  apiFootballKey?: string;
  theSportsDbKey?: string;
  sportmonksKey?: string;
  footballDataKey?: string;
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
  syncMethod: SyncMethod;
  provider: DataProvider;
  clubsCount: number;
  playersCount: number;
  deactivatedCount: number;
  samplePlayers: SampleSyncedPlayer[];
  logs: string[];
}

interface ConsolidatedPlayer {
  api_external_id: number;
  nome: string;
  posicao: PlayerPosition;
  photo_url: string;
  number: number | null;
  age: number | null;
}

/**
 * Coleta elenco real ativo nas últimas 5 partidas disputadas (`GET /fixtures?team={id}&last=5`
 * + `/fixtures/lineups` + `/fixtures/players`) com fallback automático para `/players/squads`.
 */
async function collectActiveRosterFromRecentFixtures(
  apiClient: ApiFootballClient,
  teamId: number,
  log: (msg: string) => void,
): Promise<ConsolidatedPlayer[]> {
  const byId = new Map<number, ConsolidatedPlayer>();
  const fixtures = await apiClient.getTeamRecentFixtures(teamId, 5);

  for (const fx of fixtures) {
    const fixtureId = fx.fixture.id;
    const [lineups, playerBlocks] = await Promise.all([
      apiClient.getFixtureLineups(fixtureId).catch(() => []),
      apiClient.getFixturePlayerStats(fixtureId).catch(() => []),
    ]);

    const photoById = new Map<number, string>();
    const posById = new Map<number, string>();
    for (const teamBlock of playerBlocks) {
      if (teamBlock.team.id !== teamId) continue;
      for (const entry of teamBlock.players) {
        if (entry.player.photo) {
          photoById.set(entry.player.id, entry.player.photo);
        }
        const statPos = entry.statistics?.[0]?.games?.position;
        if (statPos) {
          posById.set(entry.player.id, statPos);
        }
      }
    }

    for (const lineup of lineups) {
      if (lineup.team.id !== teamId) continue;

      for (const item of [...lineup.startXI, ...lineup.substitutes]) {
        const pid = item.player.id;
        if (!pid || !item.player.name) continue;
        const posRaw = item.player.pos ?? posById.get(pid) ?? 'Midfielder';
        const resolvedPhoto =
          photoById.get(pid)?.trim() ||
          `https://media.api-sports.io/football/players/${pid}.png`;

        if (!byId.has(pid)) {
          byId.set(pid, {
            api_external_id: pid,
            nome: item.player.name,
            posicao: mapApiFootballPosition(posRaw),
            photo_url: resolvedPhoto,
            number: item.player.number ?? null,
            age: null,
          });
        } else if (photoById.has(pid)) {
          byId.get(pid)!.photo_url = resolvedPhoto;
        }
      }

      if (lineup.coach?.id && lineup.coach?.name) {
        const coachId = lineup.coach.id;
        if (!byId.has(coachId)) {
          byId.set(coachId, {
            api_external_id: coachId,
            nome: lineup.coach.name,
            posicao: 'TEC',
            photo_url:
              lineup.coach.photo?.trim() ||
              `https://media.api-sports.io/football/coachs/${coachId}.png`,
            number: null,
            age: null,
          });
        }
      }
    }
  }

  if (byId.size > 0) {
    return Array.from(byId.values());
  }

  log(`Time ${teamId}: sem escalações recentes nos últimos jogos; aplicando fallback /players/squads...`);
  const squadBlocks = await apiClient.getTeamSquad(teamId);
  const squadPlayers = squadBlocks[0]?.players ?? [];
  return squadPlayers.map((p) => ({
    api_external_id: p.id,
    nome: p.name,
    posicao: mapApiFootballPosition(p.position),
    photo_url:
      p.photo && p.photo.trim().length > 0
        ? p.photo.trim()
        : `https://media.api-sports.io/football/players/${p.id}.png`,
    number: p.number,
    age: p.age,
  }));
}

/**
 * Sincroniza clubes e elencos atuais reais com estratégia em cascata:
 * 1) Últimos 5 jogos reais (`recent_fixtures`: /fixtures -> lineups + players)
 * 2) Elenco oficial (/players/squads)
 * 3) Complemento TheSportsDB (`strCutout` transparente + transferências recentes)
 * + Limpeza automática dos ex-jogadores ausentes (`ativo = false, status = 'transferido'`).
 */
export async function syncCompetitionSquads(
  options: SyncPlayersOptions = {},
): Promise<SyncPlayersSummary> {
  const syncMethod: SyncMethod = options.syncMethod ?? 'recent_fixtures';
  const provider: DataProvider = options.provider ?? 'api_football';

  const apiKey = (options.apiFootballKey ?? process.env.API_FOOTBALL_KEY ?? '').trim();
  const theSportsDbKey = (
    options.theSportsDbKey ??
    process.env.THESPORTSDB_API_KEY ??
    '123'
  ).trim();
  const sportmonksKey = (
    options.sportmonksKey ??
    process.env.SPORTMONKS_API_KEY ??
    ''
  ).trim();
  const footballDataKey = (
    options.footballDataKey ??
    process.env.FOOTBALL_DATA_KEY ??
    ''
  ).trim();

  if (provider === 'sportmonks' && !sportmonksKey) {
    throw new Error(
      'SPORTMONKS_API_KEY não configurada no backend/.env ou no Painel do Editor.',
    );
  }
  if (provider === 'football_data' && !footballDataKey) {
    throw new Error(
      'FOOTBALL_DATA_KEY não configurada no backend/.env ou no Painel do Editor.',
    );
  }
  if (
    provider === 'api_football' &&
    (!apiKey || apiKey === 'your-api-football-key')
  ) {
    throw new Error(
      'API_FOOTBALL_KEY não configurada no backend/.env. Informe sua chave da API-Football ou selecione o provedor gratuito TheSportsDB.',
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
    apiKey: apiKey || 'unused',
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

  // 2. Consulta clubes na API-Football (ou Football-Data.org caso selecionado)
  log(
    `Consultando clubes league=${apiLeagueId} season=${targetSeason} (método=${syncMethod}, provedor=${provider})...`,
  );
  let apiSeasonUsed = targetSeason;
  let teams =
    provider === 'api_football'
      ? await apiClient.getLeagueTeams(apiLeagueId, targetSeason)
      : [];

  if (provider === 'api_football' && teams.length === 0 && targetSeason > 2026) {
    apiSeasonUsed = 2026;
    log(
      `Season ${targetSeason} retornou []. Aplicando fallback automático para season=2026...`,
    );
    teams = await apiClient.getLeagueTeams(apiLeagueId, 2026);
  }

  // Caso use TheSportsDB ou Football-Data sem API-Football, busca clubes cadastrados no banco da competição
  if (teams.length === 0 && provider !== 'api_football') {
    const { data: existingClubs } = await supabase
      .from('clubs')
      .select('id, api_external_id, nome, sigla, logo_url')
      .eq('competition_id', compRow.id);

    teams = (existingClubs ?? []).map((c) => ({
      team: {
        id: Number(c.api_external_id ?? 0),
        name: String(c.nome ?? ''),
        code: String(c.sigla ?? ''),
        logo: String(c.logo_url ?? ''),
      },
    }));
  }

  log(
    `${teams.length} clube(s) encontrado(s) (season API=${apiSeasonUsed}) para ${competitionName}.`,
  );

  let clubsCount = 0;
  let playersCount = 0;
  let deactivatedCount = 0;
  const samplePlayers: SampleSyncedPlayer[] = [];
  const nowIso = new Date().toISOString();

  for (let i = 0; i < teams.length; i++) {
    const entry = teams[i];
    const team = entry.team;
    const sigla = buildClubSigla(team.name, team.code, team.id);

    const { data: upsertedClub, error: clubError } = await supabase
      .from('clubs')
      .upsert(
        {
          competition_id: compRow.id,
          api_external_id: team.id > 0 ? team.id : null,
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

    let roster: ConsolidatedPlayer[] = [];
    if (provider === 'api_football') {
      if (syncMethod === 'squads') {
        const squadBlocks = await apiClient.getTeamSquad(team.id);
        roster = (squadBlocks[0]?.players ?? []).map((p) => ({
          api_external_id: p.id,
          nome: p.name,
          posicao: mapApiFootballPosition(p.position),
          photo_url:
            p.photo && p.photo.trim().length > 0
              ? p.photo.trim()
              : `https://media.api-sports.io/football/players/${p.id}.png`,
          number: p.number,
          age: p.age,
        }));
      } else {
        roster = await collectActiveRosterFromRecentFixtures(
          apiClient,
          team.id,
          log,
        );
      }
    }

    // Fonte Complementar 2: TheSportsDB (atualiza cutouts transparentes e transferências rápidas)
    if (
      syncMethod === 'thesportsdb_combined' ||
      provider === 'thesportsdb'
    ) {
      const tsdbPlayers = await fetchTheSportsDbClubPlayers(
        team.name,
        theSportsDbKey,
      );
      const rosterByName = new Map<string, ConsolidatedPlayer>();
      for (const r of roster) {
        rosterByName.set(normalizePlayerName(r.nome), r);
      }

      for (const sp of tsdbPlayers) {
        const bestPhoto =
          sp.strCutout?.trim() || sp.strThumb?.trim() || '';
        const norm = normalizePlayerName(sp.strPlayer);
        const existing = rosterByName.get(norm);
        if (existing) {
          if (bestPhoto) {
            existing.photo_url = bestPhoto;
          }
        } else if (bestPhoto) {
          const extId =
            Number(sp.idAPIfootball ?? 0) ||
            Number(sp.idPlayer ?? 0) ||
            Math.abs(norm.split('').reduce((acc, ch) => acc * 31 + ch.charCodeAt(0), 7));
          roster.push({
            api_external_id: extId,
            nome: sp.strPlayer,
            posicao: mapApiFootballPosition(sp.strPosition ?? 'Midfielder'),
            photo_url: bestPhoto,
            number: null,
            age: null,
          });
        }
      }
    }

    const playerRows = roster.map((p) => {
      const preco = computeBalancedInitialPrice(p.posicao, {
        id: p.api_external_id,
        age: p.age,
        number: p.number,
      });

      if (samplePlayers.length < 5) {
        samplePlayers.push({
          api_external_id: p.api_external_id,
          nome: p.nome,
          posicao: p.posicao,
          clube: team.name,
          photo_url: p.photo_url,
        });
      }

      return {
        api_external_id: p.api_external_id,
        nome: p.nome,
        posicao: p.posicao,
        club_id: upsertedClub.id,
        photo_url: p.photo_url,
        preco,
        status: 'provavel',
        em_alta: preco >= 14.0,
        ativo: true,
        ultima_atualizacao: nowIso,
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

        // Limpeza automática de ex-jogadores que não vieram na busca atual
        const activeExtIds = new Set(playerRows.map((r) => r.api_external_id));
        const activeNames = new Set(
          playerRows.map((r) => normalizePlayerName(r.nome)),
        );
        const { data: existingClubPlayers } = await supabase
          .from('players')
          .select('id, api_external_id, nome')
          .eq('club_id', upsertedClub.id)
          .eq('ativo', true);

        const outdatedIds = (existingClubPlayers ?? [])
          .filter((ep) => {
            const ext = Number(ep.api_external_id ?? 0);
            const norm = normalizePlayerName(String(ep.nome ?? ''));
            return !activeExtIds.has(ext) && !activeNames.has(norm);
          })
          .map((ep) => String(ep.id));

        if (outdatedIds.length > 0) {
          await supabase
            .from('players')
            .update({
              ativo: false,
              status: 'transferido',
              ultima_atualizacao: nowIso,
            })
            .in('id', outdatedIds);
          deactivatedCount += outdatedIds.length;
        }

        log(
          `(${i + 1}/${teams.length}) ${team.name}: ${playerRows.length} atleta(s) ativos, ${outdatedIds.length} desatualizado(s) ocultados.`,
        );
      }
    }

    if (i < teams.length - 1) {
      await sleep(RATE_LIMIT_DELAY_MS);
    }
  }

  log(
    `Concluído! ${clubsCount} clubes, ${playersCount} atletas ativos e ${deactivatedCount} ex-jogadores marcados como transferidos.`,
  );

  return {
    success: true,
    competitionId: compRow.id,
    apiLeagueId,
    targetSeason,
    apiSeasonUsed,
    syncMethod,
    provider,
    clubsCount,
    playersCount,
    deactivatedCount,
    samplePlayers,
    logs,
  };
}

export const syncBrasileiraoSquads = syncCompetitionSquads;

if (
  process.argv[1] &&
  /[\\/]syncPlayers\.(ts|js)$/.test(process.argv[1])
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
