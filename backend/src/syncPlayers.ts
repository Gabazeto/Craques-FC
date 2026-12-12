import 'dotenv/config';
import {
  ApiFootballClient,
  ApiFootballRateLimitError,
  fetchTheSportsDbClubPlayers,
  type ApiFootballSquadPlayer,
} from './apiFootballClient.js';
import { createSupabaseServiceClient } from './supabaseClient.js';
import type { PlayerPosition } from './types.js';

const ANTI_BLOCK_DELAY_MS = 6500;
const RATE_LIMIT_RETRY_DELAY_MS = 60000;

export type SyncMethod =
  | 'recent_fixtures'
  | 'squads'
  | 'thesportsdb_combined';

export type DataProvider =
  | 'api_football'
  | 'thesportsdb'
  | 'sportmonks'
  | 'football_data';

export interface OfficialClubSpec {
  apiFootballId: number;
  theSportsDbName: string;
  theSportsDbTeamId?: string;
  nome: string;
  sigla: string;
  logoUrl: string;
  corPrimaria: string;
  corSecundaria: string;
}

/** Lista oficial garantida dos 12 clubes do Gauchão 2027 (sem depender de filtro de temporada). */
export const GAUCHAO_2027_CLUBS: OfficialClubSpec[] = [
  { apiFootballId: 130, theSportsDbName: 'Gremio', theSportsDbTeamId: '134288', nome: 'Grêmio', sigla: 'GRE', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/08/Gremio_logo.svg/langpt-330px-Gremio_logo.svg.png', corPrimaria: '#1D4ED8', corSecundaria: '#FFFFFF' },
  { apiFootballId: 119, theSportsDbName: 'Internacional', theSportsDbTeamId: '134281', nome: 'Internacional', sigla: 'INT', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/c/c5/Sport_Club_Internacional_logo.svg/langpt-330px-Sport_Club_Internacional_logo.svg.png', corPrimaria: '#DC2626', corSecundaria: '#FFFFFF' },
  { apiFootballId: 152, theSportsDbName: 'Juventude', theSportsDbTeamId: '135887', nome: 'Juventude', sigla: 'JUV', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/2/2d/Esporte_Clube_Juventude_logo.svg/langpt-330px-Esporte_Clube_Juventude_logo.svg.png', corPrimaria: '#16A34A', corSecundaria: '#FFFFFF' },
  { apiFootballId: 1205, theSportsDbName: 'Caxias', theSportsDbTeamId: '142265', nome: 'Caxias', sigla: 'CAX', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/9/92/Escudo_Oficial_da_Sociedade_Esportiva_e_Recreativa_Caxias_do_Sul.svg/langpt-330px-Escudo_Oficial_da_Sociedade_Esportiva_e_Recreativa_Caxias_do_Sul.svg.png', corPrimaria: '#991B1B', corSecundaria: '#1D4ED8' },
  { apiFootballId: 1216, theSportsDbName: 'Ypiranga RS', theSportsDbTeamId: '138057', nome: 'Ypiranga-RS', sigla: 'YPI', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/14/Ypiranga_Futebol_Clube.png/330px-Ypiranga_Futebol_Clube.png', corPrimaria: '#CA8A04', corSecundaria: '#16A34A' },
  { apiFootballId: 143, theSportsDbName: 'Brasil de Pelotas', theSportsDbTeamId: '135663', nome: 'Brasil de Pelotas', sigla: 'BRA', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/d/db/Gr%C3%AAmio_Esportivo_Brasil_%28Pelotas%2C_Rio_Grande_do_Sul%29_logo_%281_silver_star%29.svg/langpt-330px-Gr%C3%AAmio_Esportivo_Brasil_%28Pelotas%2C_Rio_Grande_do_Sul%29_logo_%281_silver_star%29.svg.png', corPrimaria: '#DC2626', corSecundaria: '#0F172A' },
  { apiFootballId: 10018, theSportsDbName: 'Guarany de Bage', nome: 'Guarany de Bagé', sigla: 'GUA', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/57/Guarany_Futebol_Clube.svg/langpt-330px-Guarany_Futebol_Clube.svg.png', corPrimaria: '#B91C1C', corSecundaria: '#FFFFFF' },
  { apiFootballId: 1213, theSportsDbName: 'Sao Jose RS', theSportsDbTeamId: '138058', nome: 'São José-RS', sigla: 'SJO', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/1f/Esporte_Clube_S%C3%A3o_Jos%C3%A9_logo.png/330px-Esporte_Clube_S%C3%A3o_Jos%C3%A9_logo.png', corPrimaria: '#1E40AF', corSecundaria: '#FFFFFF' },
  { apiFootballId: 19788, theSportsDbName: 'Monsoon', theSportsDbTeamId: '152626', nome: 'Monsoon FC', sigla: 'MON', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/09/Monsoon_Futebol_Clube_logo.png/330px-Monsoon_Futebol_Clube_logo.png', corPrimaria: '#0284C7', corSecundaria: '#FFFFFF' },
  { apiFootballId: 7848, theSportsDbName: 'Passo Fundo', theSportsDbTeamId: '158027', nome: 'Passo Fundo', sigla: 'PFU', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/8/8a/Esporte_Clube_Passo_Fundo_logo.svg/langpt-330px-Esporte_Clube_Passo_Fundo_logo.svg.png', corPrimaria: '#15803D', corSecundaria: '#FFFFFF' },
  { apiFootballId: 1209, theSportsDbName: 'Novo Hamburgo', theSportsDbTeamId: '147317', nome: 'Novo Hamburgo', sigla: 'NHA', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/b/b9/Esporte_Clube_Novo_Hamburgo.svg/langpt-330px-Esporte_Clube_Novo_Hamburgo.svg.png', corPrimaria: '#2563EB', corSecundaria: '#FFFFFF' },
  { apiFootballId: 1214, theSportsDbName: 'Sao Luiz', nome: 'São Luiz', sigla: 'SLU', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/0b/S%C3%83O-LUIZ.png/330px-S%C3%83O-LUIZ.png', corPrimaria: '#DC2626', corSecundaria: '#FFFFFF' },
];

/** Lista oficial completa dos 20 clubes do Brasileirão Série A com IDs verificados. */
export const BRASILEIRAO_SERIE_A_CLUBS: OfficialClubSpec[] = [
  { apiFootballId: 127, theSportsDbName: 'Flamengo', nome: 'Flamengo', sigla: 'FLA', logoUrl: 'https://media.api-sports.io/football/teams/127.png', corPrimaria: '#DC2626', corSecundaria: '#0F172A' },
  { apiFootballId: 121, theSportsDbName: 'Palmeiras', nome: 'Palmeiras', sigla: 'PAL', logoUrl: 'https://media.api-sports.io/football/teams/121.png', corPrimaria: '#16A34A', corSecundaria: '#FFFFFF' },
  { apiFootballId: 120, theSportsDbName: 'Botafogo', nome: 'Botafogo', sigla: 'BOT', logoUrl: 'https://media.api-sports.io/football/teams/120.png', corPrimaria: '#0F172A', corSecundaria: '#FFFFFF' },
  { apiFootballId: 1062, theSportsDbName: 'Atletico Mineiro', nome: 'Atlético-MG', sigla: 'CAM', logoUrl: 'https://media.api-sports.io/football/teams/1062.png', corPrimaria: '#0F172A', corSecundaria: '#FFFFFF' },
  { apiFootballId: 126, theSportsDbName: 'Sao Paulo', nome: 'São Paulo', sigla: 'SAO', logoUrl: 'https://media.api-sports.io/football/teams/126.png', corPrimaria: '#DC2626', corSecundaria: '#0F172A' },
  { apiFootballId: 118, theSportsDbName: 'Bahia', nome: 'Bahia', sigla: 'BAH', logoUrl: 'https://media.api-sports.io/football/teams/118.png', corPrimaria: '#1D4ED8', corSecundaria: '#DC2626' },
  { apiFootballId: 119, theSportsDbName: 'Internacional', nome: 'Internacional', sigla: 'INT', logoUrl: 'https://media.api-sports.io/football/teams/119.png', corPrimaria: '#DC2626', corSecundaria: '#FFFFFF' },
  { apiFootballId: 130, theSportsDbName: 'Gremio', nome: 'Grêmio', sigla: 'GRE', logoUrl: 'https://media.api-sports.io/football/teams/130.png', corPrimaria: '#1D4ED8', corSecundaria: '#FFFFFF' },
  { apiFootballId: 154, theSportsDbName: 'Fortaleza', nome: 'Fortaleza', sigla: 'FOR', logoUrl: 'https://media.api-sports.io/football/teams/154.png', corPrimaria: '#1D4ED8', corSecundaria: '#DC2626' },
  { apiFootballId: 135, theSportsDbName: 'Cruzeiro', nome: 'Cruzeiro', sigla: 'CRU', logoUrl: 'https://media.api-sports.io/football/teams/135.png', corPrimaria: '#1D4ED8', corSecundaria: '#FFFFFF' },
  { apiFootballId: 131, theSportsDbName: 'Corinthians', nome: 'Corinthians', sigla: 'COR', logoUrl: 'https://media.api-sports.io/football/teams/131.png', corPrimaria: '#0F172A', corSecundaria: '#FFFFFF' },
  { apiFootballId: 133, theSportsDbName: 'Vasco da Gama', nome: 'Vasco da Gama', sigla: 'VAS', logoUrl: 'https://media.api-sports.io/football/teams/133.png', corPrimaria: '#0F172A', corSecundaria: '#FFFFFF' },
  { apiFootballId: 124, theSportsDbName: 'Fluminense', nome: 'Fluminense', sigla: 'FLU', logoUrl: 'https://media.api-sports.io/football/teams/124.png', corPrimaria: '#991B1B', corSecundaria: '#15803D' },
  { apiFootballId: 134, theSportsDbName: 'Athletico Paranaense', nome: 'Athletico-PR', sigla: 'CAP', logoUrl: 'https://media.api-sports.io/football/teams/134.png', corPrimaria: '#DC2626', corSecundaria: '#0F172A' },
  { apiFootballId: 794, theSportsDbName: 'Bragantino', nome: 'RB Bragantino', sigla: 'RBB', logoUrl: 'https://media.api-sports.io/football/teams/794.png', corPrimaria: '#DC2626', corSecundaria: '#FFFFFF' },
  { apiFootballId: 136, theSportsDbName: 'Vitoria', nome: 'Vitória', sigla: 'VIT', logoUrl: 'https://media.api-sports.io/football/teams/136.png', corPrimaria: '#DC2626', corSecundaria: '#0F172A' },
  { apiFootballId: 128, theSportsDbName: 'Santos', nome: 'Santos', sigla: 'SAN', logoUrl: 'https://media.api-sports.io/football/teams/128.png', corPrimaria: '#0F172A', corSecundaria: '#FFFFFF' },
  { apiFootballId: 152, theSportsDbName: 'Juventude', nome: 'Juventude', sigla: 'JUV', logoUrl: 'https://media.api-sports.io/football/teams/152.png', corPrimaria: '#16A34A', corSecundaria: '#FFFFFF' },
  { apiFootballId: 147, theSportsDbName: 'Coritiba', nome: 'Coritiba', sigla: 'CFC', logoUrl: 'https://media.api-sports.io/football/teams/147.png', corPrimaria: '#15803D', corSecundaria: '#FFFFFF' },
  { apiFootballId: 132, theSportsDbName: 'Chapecoense', nome: 'Chapecoense', sigla: 'CHA', logoUrl: 'https://media.api-sports.io/football/teams/132.png', corPrimaria: '#16A34A', corSecundaria: '#FFFFFF' },
];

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
      return 'ZAG';
    case 'lwb':
    case 'rwb':
    case 'left-back':
    case 'right-back':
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
  hasCutoutPhoto: boolean;
  number: number | null;
  age: number | null;
}

async function fetchSquadWithRetryOn429(
  apiClient: ApiFootballClient,
  club: OfficialClubSpec,
  log: (msg: string) => void,
): Promise<ApiFootballSquadPlayer[]> {
  for (let attempt = 1; attempt <= 2; attempt++) {
    try {
      const blocks = await apiClient.getTeamSquad(club.apiFootballId);
      return blocks[0]?.players ?? [];
    } catch (error) {
      if (error instanceof ApiFootballRateLimitError && attempt === 1) {
        log(
          `Limite 429 atingido em ${club.nome}. Aguardando 60s para tentar novamente automaticamente...`,
        );
        await sleep(RATE_LIMIT_RETRY_DELAY_MS);
        continue;
      }
      log(`Aviso API-Football (${club.nome}): ${String(error)}`);
      return [];
    }
  }
  return [];
}

/**
 * Sincronizador Híbrido Definitivo:
 * 1) Salva todos os clubes oficiais da competição primeiro (Gauchão 2027 = 12 clubes, Brasileirão = 20 clubes).
 * 2) Passo A: Busca rápida na TheSportsDB (priorizando strCutout -> strThumb).
 * 3) Passo B: 1 requisição /players/squads por clube na API-Football com fila de 6.5s e retry automático de 60s em 429.
 */
export async function syncCompetitionSquads(
  options: SyncPlayersOptions = {},
): Promise<SyncPlayersSummary> {
  const syncMethod: SyncMethod = options.syncMethod ?? 'thesportsdb_combined';
  const provider: DataProvider = options.provider ?? 'api_football';

  const apiKey = (options.apiFootballKey ?? process.env.API_FOOTBALL_KEY ?? '').trim();
  const theSportsDbKey = (
    options.theSportsDbKey ??
    process.env.THESPORTSDB_API_KEY ??
    '3'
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
    throw new Error('SPORTMONKS_API_KEY não configurada no backend/.env.');
  }
  if (provider === 'football_data' && !footballDataKey) {
    throw new Error('FOOTBALL_DATA_KEY não configurada no backend/.env.');
  }

  const hasApiFootballKey =
    apiKey.length > 0 && apiKey !== 'your-api-football-key';
  if (provider === 'api_football' && !hasApiFootballKey) {
    throw new Error(
      'API_FOOTBALL_KEY não configurada no backend/.env. Informe sua chave ou use o modo gratuito TheSportsDB.',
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
    apiKey: hasApiFootballKey ? apiKey : 'unused',
    leagueId: apiLeagueId,
    season: targetSeason,
  });

  // 1. Garante registro da competição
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

  // 2. Define lista garantida de clubes sem depender do filtro de temporada
  let officialClubs: OfficialClubSpec[];
  if (apiLeagueId === 477) {
    officialClubs = GAUCHAO_2027_CLUBS;
  } else if (apiLeagueId === 71) {
    officialClubs = BRASILEIRAO_SERIE_A_CLUBS;
  } else {
    const fetchedTeams = await apiClient.getLeagueTeams(
      apiLeagueId,
      targetSeason,
    );
    officialClubs = fetchedTeams.map((t) => ({
      apiFootballId: t.team.id,
      theSportsDbName: t.team.name,
      nome: t.team.name,
      sigla:
        t.team.code?.trim().slice(0, 5).toUpperCase() ||
        t.team.name.replace(/[^A-Za-z]/g, '').toUpperCase().slice(0, 3),
      logoUrl:
        t.team.logo ??
        `https://media.api-sports.io/football/teams/${t.team.id}.png`,
      corPrimaria: '#1D4ED8',
      corSecundaria: '#FFFFFF',
    }));
  }

  // 3. Salva TODOS os clubes na tabela `clubs` antes de buscar jogadores
  const clubDbIdByApiId = new Map<number, string>();
  for (const club of officialClubs) {
    const { data: upsertedClub, error: clubError } = await supabase
      .from('clubs')
      .upsert(
        {
          competition_id: compRow.id,
          api_external_id: club.apiFootballId,
          nome: club.nome,
          sigla: club.sigla,
          logo_url: club.logoUrl,
          cor_primaria: club.corPrimaria,
          cor_secundaria: club.corSecundaria,
        },
        { onConflict: 'api_external_id' },
      )
      .select('id')
      .single<{ id: string }>();

    if (clubError || !upsertedClub) {
      log(`Falha ao salvar clube ${club.nome}: ${clubError?.message}`);
    } else {
      clubDbIdByApiId.set(club.apiFootballId, upsertedClub.id);
    }
  }

  log(
    `${clubDbIdByApiId.size}/${officialClubs.length} clubes gravados para ${competitionName}. Iniciando sincronização híbrida...`,
  );

  let playersCount = 0;
  let deactivatedCount = 0;
  const samplePlayers: SampleSyncedPlayer[] = [];
  const nowIso = new Date().toISOString();

  for (let i = 0; i < officialClubs.length; i++) {
    const club = officialClubs[i];
    const clubDbId = clubDbIdByApiId.get(club.apiFootballId);
    if (!clubDbId) continue;

    const byNormName = new Map<string, ConsolidatedPlayer>();

    // Passo A: TheSportsDB (sem limite de 10/min, traz transferências e fotos recortadas)
    if (syncMethod !== 'squads' || provider === 'thesportsdb') {
      const tsdbPlayers = await fetchTheSportsDbClubPlayers(
        club.theSportsDbName,
        theSportsDbKey,
        club.theSportsDbTeamId,
      );
      for (const sp of tsdbPlayers) {
        const name = sp.strPlayer?.trim() ?? '';
        if (!name) continue;
        const cutout = sp.strCutout?.trim() ?? '';
        const thumb = sp.strThumb?.trim() ?? '';
        const bestPhoto = cutout || thumb;
        const norm = normalizePlayerName(name);
        const extId =
          Number(sp.idAPIfootball ?? 0) ||
          Number(sp.idPlayer ?? 0) ||
          Math.abs(
            norm.split('').reduce((acc, ch) => acc * 31 + ch.charCodeAt(0), 7),
          );
        byNormName.set(norm, {
          api_external_id: extId,
          nome: name,
          posicao: mapApiFootballPosition(sp.strPosition ?? 'Midfielder'),
          photo_url:
            bestPhoto ||
            `https://media.api-sports.io/football/players/${extId}.png`,
          hasCutoutPhoto: cutout.length > 0 || thumb.length > 0,
          number: null,
          age: null,
        });
      }
    }

    // Passo B: 1 requisição /players/squads por clube na API-Football com fila de 6.5s e retry 60s em 429
    if (provider === 'api_football' && hasApiFootballKey) {
      const squadPlayers = await fetchSquadWithRetryOn429(apiClient, club, log);
      for (const p of squadPlayers) {
        const norm = normalizePlayerName(p.name);
        const existing = byNormName.get(norm);
        const apiPhoto =
          p.photo && p.photo.trim().length > 0
            ? p.photo.trim()
            : `https://media.api-sports.io/football/players/${p.id}.png`;

        if (existing) {
          existing.api_external_id = p.id;
          existing.number = p.number;
          existing.age = p.age;
          if (!existing.hasCutoutPhoto) {
            existing.photo_url = apiPhoto;
          }
        } else {
          byNormName.set(norm, {
            api_external_id: p.id,
            nome: p.name,
            posicao: mapApiFootballPosition(p.position),
            photo_url: apiPhoto,
            hasCutoutPhoto: false,
            number: p.number,
            age: p.age,
          });
        }
      }
    }

    const roster = Array.from(byNormName.values());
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
          clube: club.nome,
          photo_url: p.photo_url,
        });
      }

      return {
        api_external_id: p.api_external_id,
        nome: p.nome,
        posicao: p.posicao,
        club_id: clubDbId,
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
        log(`Erro ao salvar elenco de ${club.nome}: ${playersError.message}`);
      } else {
        playersCount += playerRows.length;

        const activeExtIds = new Set(playerRows.map((r) => r.api_external_id));
        const activeNames = new Set(
          playerRows.map((r) => normalizePlayerName(r.nome)),
        );
        const { data: existingClubPlayers } = await supabase
          .from('players')
          .select('id, api_external_id, nome')
          .eq('club_id', clubDbId)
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
      }
    }

    log(
      `Processando ${i + 1}/${officialClubs.length}: ${club.nome} — ${playerRows.length} jogadores com fotos importados...`,
    );

    if (i < officialClubs.length - 1 && provider === 'api_football' && hasApiFootballKey) {
      await sleep(ANTI_BLOCK_DELAY_MS);
    }
  }

  log(
    `Concluído! ${clubDbIdByApiId.size} clubes e ${playersCount} jogadores salvos (${deactivatedCount} antigos ocultados).`,
  );

  return {
    success: true,
    competitionId: compRow.id,
    apiLeagueId,
    targetSeason,
    apiSeasonUsed: targetSeason,
    syncMethod,
    provider,
    clubsCount: clubDbIdByApiId.size,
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
