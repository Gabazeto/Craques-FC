import 'dotenv/config';
import http from 'node:http';
import { Readable } from 'node:stream';
import { createSupabaseServiceClient } from './supabaseClient.js';
import {
  syncCompetitionSquads,
  type DataProvider,
  type SyncMethod,
} from './syncPlayers.js';

const PORT = Number(process.env.PORT ?? 3000);

function setCorsHeaders(res: http.ServerResponse): void {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
}

async function readJsonBody(
  req: http.IncomingMessage,
): Promise<Record<string, unknown>> {
  const chunks: Buffer[] = [];
  for await (const chunk of req) {
    chunks.push(Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk));
  }
  const raw = Buffer.concat(chunks).toString('utf8').trim();
  if (!raw) return {};
  return JSON.parse(raw) as Record<string, unknown>;
}

const server = http.createServer(async (req, res) => {
  setCorsHeaders(res);

  if (req.method === 'OPTIONS') {
    res.writeHead(204);
    res.end();
    return;
  }

  const url = new URL(req.url ?? '/', `http://localhost:${PORT}`);

  // 1. Proxy de Fotos Reais sem Bloqueio: GET /api/photo/:apiPlayerId
  const photoMatch = /^\/api\/(?:photo|player-photo)\/(\d+)$/.exec(
    url.pathname,
  );
  if (req.method === 'GET' && photoMatch) {
    const apiPlayerId = photoMatch[1];
    const upstreamUrl = `https://media.api-sports.io/football/players/${apiPlayerId}.png`;

    try {
      const upstream = await fetch(upstreamUrl, {
        headers: {
          'User-Agent': 'Mozilla/5.0',
          Accept: 'image/png,image/*;q=0.9,*/*;q=0.8',
        },
      });
      if (!upstream.ok || !upstream.body) {
        res.writeHead(upstream.status || 404);
        res.end('Image not found');
        return;
      }

      res.writeHead(200, {
        'Content-Type': upstream.headers.get('content-type') ?? 'image/png',
        'Cache-Control': 'public, max-age=86400',
        'Access-Control-Allow-Origin': '*',
      });

      const nodeStream = Readable.fromWeb(
        upstream.body as unknown as import('node:stream/web').ReadableStream,
      );
      nodeStream.pipe(res);
    } catch (error) {
      res.writeHead(502);
      res.end(`Proxy error: ${String(error)}`);
    }
    return;
  }

  // 2. Rota Real de Sincronização: POST /api/sync-gauchao (e /api/sync)
  if (
    req.method === 'POST' &&
    (url.pathname === '/api/sync-gauchao' || url.pathname === '/api/sync')
  ) {
    try {
      const body = await readJsonBody(req);
      const isGauchaoEndpoint = url.pathname === '/api/sync-gauchao';
      const apiLeagueId = Number(
        body.apiLeagueId ?? (isGauchaoEndpoint ? 477 : 477),
      );
      const targetSeason = Number(body.targetSeason ?? 2027);
      const competitionName =
        typeof body.competitionName === 'string' &&
        body.competitionName.trim().length > 0
          ? body.competitionName
          : apiLeagueId === 477
            ? 'Gauchão 2027'
            : undefined;

      const syncMethod =
        typeof body.syncMethod === 'string'
          ? (body.syncMethod as SyncMethod)
          : 'recent_fixtures';
      const provider =
        typeof body.provider === 'string'
          ? (body.provider as DataProvider)
          : 'api_football';

      const summary = await syncCompetitionSquads({
        apiLeagueId,
        targetSeason,
        competitionName,
        syncMethod,
        provider,
      });

      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(summary));
    } catch (error) {
      const message =
        error instanceof Error ? error.message : String(error);
      res.writeHead(400, { 'Content-Type': 'application/json' });
      res.end(
        JSON.stringify({
          success: false,
          error: message,
        }),
      );
    }
    return;
  }

  // 3. Listagem de jogadores + clubes para o Flutter: GET /api/players
  if (req.method === 'GET' && url.pathname === '/api/players') {
    try {
      const supabase = createSupabaseServiceClient();
      const { data: clubs, error: clubsErr } = await supabase
        .from('clubs')
        .select('*')
        .order('nome');
      if (clubsErr) throw new Error(clubsErr.message);

      const { data: players, error: playersErr } = await supabase
        .from('players')
        .select('*, clubs(id, nome, sigla, logo_url, competition_id)')
        .eq('ativo', true)
        .order('media_pontos', { ascending: false });
      if (playersErr) throw new Error(playersErr.message);

      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ clubs: clubs ?? [], players: players ?? [] }));
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      res.writeHead(500, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ success: false, error: message }));
    }
    return;
  }

  if (req.method === 'GET' && url.pathname === '/health') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ ok: true }));
    return;
  }

  res.writeHead(404, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify({ error: 'Not found' }));
});

server.listen(PORT, () => {
  console.log(
    `[CraqueFC Backend] Ouvindo em http://localhost:${PORT} (GET /api/photo/:apiPlayerId, POST /api/sync-gauchao, GET /api/players)`,
  );
});
