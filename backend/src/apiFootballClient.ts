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

/**
 * Cliente HTTP para coleta de clubes, elencos (fotos reais) e scouts ao vivo via API-Football v3.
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

    if (!response.ok) {
      throw new Error(
        `API-Football HTTP ${response.status}: ${response.statusText}`,
      );
    }

    const json = (await response.json()) as { response: T; errors?: unknown };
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
}
