import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import {
  calculateLineupScore,
  calculatePlayerScore,
  toPlayerRoundStatsRow,
} from '../src/scoringEngine.js';

describe('scoringEngine', () => {
  it('calculates attacker score with goals, assists, tackles and yellow card', () => {
    const result = calculatePlayerScore(
      {
        gols: 1,
        assistencias: 1,
        desarmes: 2,
        cartao_amarelo: 1,
        saldo_gols: 1, // atacante não recebe SG
      },
      'ATA',
    );

    // 8.0 + 5.0 + 3.0 - 1.0 = 15.0
    assert.equal(result.pontuacaoTotal, 15.0);
    assert.equal(
      result.breakdown.some((b) => b.scout === 'saldo_gols'),
      false,
    );
  });

  it('applies clean sheet and hard saves for goalkeeper, deducting goals conceded', () => {
    const result = calculatePlayerScore(
      {
        defesas_dificeis: 3,
        saldo_gols: 1,
        gols_sofridos: 0,
      },
      'GOL',
    );

    // 3 * 3.0 + 5.0 = 14.0
    assert.equal(result.pontuacaoTotal, 14.0);
  });

  it('normalizes raw API-Football JSON payload and maps to player_round_stats row', () => {
    const row = toPlayerRoundStatsRow('round-1', 'player-99', 'ZAG', {
      games: { minutes: 90, position: 'D' },
      goals: { total: 1, conceded: 0, assists: 0, saves: 0 },
      tackles: { total: 4 },
      cards: { yellow: 0, red: 0 },
      cleanSheet: true,
    });

    // 1 gol (8.0) + 4 desarmes (6.0) + SG (5.0) = 19.0
    assert.equal(row.gols, 1);
    assert.equal(row.desarmes, 4);
    assert.equal(row.saldo_gols, 1);
    assert.equal(row.pontuacao_total, 19.0);
  });

  it('supports custom scout table overrides and captain multiplier', () => {
    const custom = calculatePlayerScore(
      { gols: 1 },
      'MEI',
      { scoutTable: { gols: { points: 10 } } },
    );
    assert.equal(custom.pontuacaoTotal, 10.0);

    const totalLineup = calculateLineupScore(
      [
        { playerId: 'p1', pontuacaoTotal: 10 },
        { playerId: 'p2', pontuacaoTotal: 8 },
      ],
      'p1',
      2.0,
    );
    assert.equal(totalLineup, 28.0);
  });
});
