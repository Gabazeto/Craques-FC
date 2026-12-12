import type { ApiFootballPlayerStatistics } from './types.js';

export interface ApiFootballConfig {
  baseUrl: string;
  apiKey: string;
  leagueId: number;
  season: number;
}

export interface ApiFootballTeamEntry {
  team: {
    id: number;
    name: string;
    code: string | null;
    logo: string | null;
  };
}

export interface ApiFootballSquadPlayer {
  id: number;
  name: string;
  age: number | null;
  number: number | null;
  position: string;
  photo: string;
}

export interface ApiFootballSquadResponse {
  team: { id: number; name: string; logo: string | null };
  players: ApiFootballSquadPlayer[];
}

export interface ApiFootballFixturePlayerEntry {
  player: {
    id: number;
    name: string;
    photo?: string;
  };
  statistics: ApiFootballPlayerStatistics[];
}

export interface ApiFootballTeamPlayersResponse {
  team: { id: number; name: string };
  players: ApiFootballFixturePlayerEntry[];
}

export interface ApiFootballFixture {
  fixture: {
    id: number;
    status: { short: string };
  };
  goals: {
    home: number | null;
    away: number | null;
  };
  teams: {
    home: { id: number; name: string };
    away: { id: number; name: string };
  };
}

export interface ApiFootballLineupPlayerEntry {
  player: {
    id: number;
    name: string;
    number: number | null;
    pos: string | null;
  };
}

export interface ApiFootballFixtureLineup {
  team: {
    id: number;
    name: string;
    logo?: string | null;
  };
  coach?: {
    id: number | null;
    name: string | null;
    photo?: string | null;
  };
  startXI: ApiFootballLineupPlayerEntry[];
  substitutes: ApiFootballLineupPlayerEntry[];
}

export interface ApiFootballPlayerSearchItem {
  player: {
    id: number;
    name: string;
    age: number | null;
    photo: string | null;
  };
  statistics?: Array<{
    team?: { id?: number; name?: string };
    games?: { position?: string | null; number?: number | null };
  }>;
}

export interface TheSportsDbPlayer {
  idPlayer: string;
  idAPIfootball?: string | null;
  strPlayer: string;
  strTeam?: string | null;
  strPosition?: string | null;
  strCutout?: string | null;
  strThumb?: string | null;
  strStatus?: string | null;
}

export class ApiFootballRateLimitError extends Error {
  constructor(message = 'API-Football HTTP 429: Rate limit exceeded') {
    super(message);
    this.name = 'ApiFootballRateLimitError';
  }
}

/**
 * Cliente HTTP para coleta de clubes, elencos (últimos jogos, lineups, squads) e scouts ao vivo via API-Football v3.
 */
export class ApiFootballClient {
  private readonly config: ApiFootballConfig;

  constructor(config: ApiFootballConfig) {
    this.config = config;
  }

  private async request<T>(
    path: string,
    params: Record<string, string | number>,
  ): Promise<T> {
    const url = new URL(path, this.config.baseUrl);
    for (const [key, value] of Object.entries(params)) {
      url.searchParams.set(key, String(value));
    }

    const response = await fetch(url.toString(), {
      headers: {
        'x-apisports-key': this.config.apiKey,
        Accept: 'application/json',
      },
    });

    if (response.status === 429) {
      throw new ApiFootballRateLimitError(
        `API-Football HTTP 429 (Too Many Requests) em ${path}`,
      );
    }

    if (!response.ok) {
      throw new Error(
        `API-Football HTTP ${response.status}: ${response.statusText}`,
      );
    }

    const json = (await response.json()) as {
      response: T;
      errors?: Record<string, string> | unknown[];
    };
    if (
      json.errors &&
      !Array.isArray(json.errors) &&
      Object.keys(json.errors).length > 0
    ) {
      const errText = JSON.stringify(json.errors);
      if (
        errText.toLowerCase().includes('ratelimit') ||
        errText.toLowerCase().includes('too many requests') ||
        errText.toLowerCase().includes('minute')
      ) {
        throw new ApiFootballRateLimitError(`API-Football rate limit: ${errText}`);
      }
      throw new Error(`API-Football erro: ${errText}`);
    }
    return json.response;
  }

  async getLeagueTeams(
    leagueId = this.config.leagueId,
    season = this.config.season,
  ): Promise<ApiFootballTeamEntry[]> {
    return this.request<ApiFootballTeamEntry[]>('/teams', {
      league: leagueId,
      season,
    });
  }

  async getTeamSquad(teamId: number): Promise<ApiFootballSquadResponse[]> {
    return this.request<ApiFootballSquadResponse[]>('/players/squads', {
      team: teamId,
    });
  }

  async getTeamRecentFixtures(
    teamId: number,
    last = 5,
  ): Promise<ApiFootballFixture[]> {
    return this.request<ApiFootballFixture[]>('/fixtures', {
      team: teamId,
      last,
    });
  }

  async getFixtureLineups(
    fixtureId: number,
  ): Promise<ApiFootballFixtureLineup[]> {
    return this.request<ApiFootballFixtureLineup[]>('/fixtures/lineups', {
      fixture: fixtureId,
    });
  }

  async getLiveFixtures(): Promise<ApiFootballFixture[]> {
    return this.request<ApiFootballFixture[]>('/fixtures', {
      league: this.config.leagueId,
      season: this.config.season,
      live: 'all',
    });
  }

  async getFixturePlayerStats(
    fixtureId: number,
  ): Promise<ApiFootballTeamPlayersResponse[]> {
    return this.request<ApiFootballTeamPlayersResponse[]>('/fixtures/players', {
      fixture: fixtureId,
    });
  }

  async searchPlayers(
    query: string,
    leagueId?: number,
    season?: number,
  ): Promise<ApiFootballPlayerSearchItem[]> {
    const params: Record<string, string | number> = { search: query };
    if (leagueId) params.league = leagueId;
    if (season) params.season = season;
    return this.request<ApiFootballPlayerSearchItem[]>('/players', params);
  }
}

/**
 * Busca elenco complementar gratuito na TheSportsDB (`searchplayers.php?t={nome_clube}`).
 */
export async function fetchTheSportsDbClubPlayers(
  teamName: string,
  apiKey = process.env.THESPORTSDB_API_KEY?.trim() || '123',
  theSportsDbTeamId?: string,
): Promise<TheSportsDbPlayer[]> {
  const keysToTry = [apiKey, '123', '3'];
  for (const k of new Set(keysToTry)) {
    try {
      if (theSportsDbTeamId && theSportsDbTeamId.trim().length > 0) {
        const lookupUrl = `https://www.thesportsdb.com/api/v1/json/${encodeURIComponent(k)}/lookup_all_players.php?id=${encodeURIComponent(theSportsDbTeamId.trim())}`;
        const lookupRes = await fetch(lookupUrl, {
          headers: { Accept: 'application/json' },
        });
        if (lookupRes.ok) {
          const rawLookup = await lookupRes.text();
          if (rawLookup.trimStart().startsWith('{')) {
            const parsed = JSON.parse(rawLookup) as {
              player?: TheSportsDbPlayer[] | null;
            };
            if (Array.isArray(parsed.player) && parsed.player.length > 0) {
              return parsed.player;
            }
          }
        }
      }

      const url = `https://www.thesportsdb.com/api/v1/json/${encodeURIComponent(k)}/searchplayers.php?t=${encodeURIComponent(teamName)}`;
      const res = await fetch(url, {
        headers: { Accept: 'application/json' },
      });
      if (!res.ok) continue;
      const rawText = await res.text();
      if (!rawText.trimStart().startsWith('{')) continue;
      const body = JSON.parse(rawText) as { player?: TheSportsDbPlayer[] | null };
      if (Array.isArray(body.player) && body.player.length > 0) {
        return body.player;
      }
    } catch {
      // Ignora erro pontual e tenta chave alternativa
    }
  }
  return [];
}
