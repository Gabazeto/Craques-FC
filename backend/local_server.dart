import 'dart:convert';
import 'dart:io';

/// Servidor backend HTTP local em Dart puro (porta 3000) para ambiente Windows sem Node.js.
/// Espelha exatamente as rotas de `src/server.ts`:
/// - GET  /api/photo/:apiPlayerId
/// - POST /api/sync-gauchao
/// - GET  /api/players
/// - GET  /health
Future<void> main() async {
  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 3000;
  final env = await _loadDotEnv();
  final httpClient = HttpClient();

  // Catálogo inicial servido pelo backend quando Supabase não estiver configurado no .env
  final List<Map<String, dynamic>> backendClubs = List.of(_initialClubs);
  final List<Map<String, dynamic>> backendPlayers = List.of(_initialPlayers);

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln(
    '[CraqueFC Backend] Rodando em http://localhost:$port (GET /api/photo/:apiPlayerId, POST /api/sync-gauchao, GET /api/players)',
  );

  await for (final req in server) {
    req.response.headers.set('Access-Control-Allow-Origin', '*');
    req.response.headers.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    req.response.headers.set('Access-Control-Allow-Headers', 'Content-Type, Authorization');

    if (req.method == 'OPTIONS') {
      req.response.statusCode = HttpStatus.noContent;
      await req.response.close();
      continue;
    }

    // 1. GET /api/photo/:apiPlayerId -> Proxy de fotos reais sem CORS
    final photoMatch =
        RegExp(r'^/api/photo/(\d+)$').firstMatch(req.uri.path);
    if (req.method == 'GET' && photoMatch != null) {
      final apiPlayerId = photoMatch.group(1)!;
      try {
        final upstreamReq = await httpClient.getUrl(
          Uri.parse('https://media.api-sports.io/football/players/$apiPlayerId.png'),
        );
        upstreamReq.headers.set('User-Agent', 'Mozilla/5.0');
        upstreamReq.headers.set('Accept', 'image/png,image/*;q=0.9,*/*;q=0.8');
        final upstreamRes = await upstreamReq.close();

        if (upstreamRes.statusCode != 200) {
          req.response.statusCode = upstreamRes.statusCode;
          await upstreamRes.drain<void>();
          await req.response.close();
          continue;
        }

        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType('image', 'png');
        req.response.headers.set('Cache-Control', 'public, max-age=86400');
        await upstreamRes.pipe(req.response);
      } catch (e) {
        req.response.statusCode = HttpStatus.badGateway;
        req.response.write('Proxy error: $e');
        await req.response.close();
      }
      continue;
    }

    // 2. GET /api/players -> Retorna clubes e jogadores (Supabase ou store do backend)
    if (req.method == 'GET' && req.uri.path == '/api/players') {
      final supaUrl = (env['SUPABASE_URL'] ?? '').trim();
      final supaKey = (env['SUPABASE_SERVICE_KEY'] ?? env['SUPABASE_SERVICE_ROLE_KEY'] ?? '').trim();

      if (_isRealConfig(supaUrl, supaKey)) {
        try {
          final clubs = await _supabaseSelect(httpClient, supaUrl, supaKey, 'clubs?select=*&order=nome');
          final players = await _supabaseSelect(
            httpClient,
            supaUrl,
            supaKey,
            'players?select=*,clubs(id,nome,sigla,logo_url,competition_id)&order=media_pontos.desc',
          );
          if (players.isNotEmpty) {
            await _sendJson(req.response, 200, {'clubs': clubs, 'players': players});
            continue;
          }
        } catch (_) {}
      }

      await _sendJson(req.response, 200, {
        'clubs': backendClubs,
        'players': backendPlayers,
      });
      continue;
    }

    // 3. POST /api/sync-gauchao -> Valida API_FOOTBALL_KEY, consulta 2027 -> fallback 2026 e grava
    if (req.method == 'POST' &&
        (req.uri.path == '/api/sync-gauchao' || req.uri.path == '/api/sync')) {
      final rawBody = await utf8.decoder.bind(req).join();
      final body = rawBody.trim().isEmpty
          ? <String, dynamic>{}
          : jsonDecode(rawBody) as Map<String, dynamic>;

      final apiKey = (env['API_FOOTBALL_KEY'] ?? '').trim();
      if (apiKey.isEmpty || apiKey == 'your-api-football-key') {
        await _sendJson(req.response, 400, {
          'success': false,
          'error':
              'API_FOOTBALL_KEY não configurada no backend/.env. Adicione sua chave da API-Football para sincronizar os elencos reais do Gauchão 2027.',
        });
        continue;
      }

      final leagueId = (body['apiLeagueId'] as num?)?.toInt() ?? 477;
      final targetSeason = (body['targetSeason'] as num?)?.toInt() ?? 2027;

      try {
        var seasonUsed = targetSeason;
        var teams = await _fetchApiFootballTeams(httpClient, apiKey, leagueId, targetSeason);
        if (teams.isEmpty && targetSeason > 2026) {
          seasonUsed = 2026;
          teams = await _fetchApiFootballTeams(httpClient, apiKey, leagueId, 2026);
        }

        final samplePlayers = <Map<String, dynamic>>[];
        var playersCount = 0;

        for (var i = 0; i < teams.length; i++) {
          final team = teams[i]['team'] as Map<String, dynamic>;
          final teamId = (team['id'] as num).toInt();
          final teamName = (team['name'] ?? '').toString();
          final teamCode = (team['code'] ?? '').toString();
          final sigla = teamCode.length >= 2
              ? teamCode.toUpperCase()
              : teamName.replaceAll(RegExp(r'[^A-Za-z]'), '').toUpperCase().substring(0, 3);

          final clubId = 'api_club_$teamId';
          backendClubs.removeWhere((c) => c['id'] == clubId);
          backendClubs.add({
            'id': clubId,
            'api_external_id': teamId,
            'competition_id': leagueId == 477 ? 'comp_gauchao_2027' : 'comp_brasileirao_2026',
            'nome': teamName,
            'sigla': sigla,
            'logo_url': team['logo'] ?? '',
          });

          final squad = await _fetchApiFootballSquad(httpClient, apiKey, teamId);
          for (final p in squad) {
            final pid = (p['id'] as num).toInt();
            final pos = _mapPos((p['position'] ?? '').toString());
            final rawPhoto = (p['photo'] ?? '').toString().trim();
            final photoUrl = rawPhoto.isNotEmpty
                ? rawPhoto
                : 'https://media.api-sports.io/football/players/$pid.png';

            final row = {
              'id': 'api_player_$pid',
              'api_external_id': pid,
              'nome': p['name'] ?? '',
              'posicao': pos,
              'club_id': clubId,
              'photo_url': photoUrl,
              'preco': 10.0,
              'media_pontos': 6.0,
              'ultima_pontuacao': 6.0,
              'status': 'provavel',
              'em_alta': false,
            };

            backendPlayers.removeWhere((x) => x['api_external_id'] == pid);
            backendPlayers.add(row);
            playersCount++;

            if (samplePlayers.length < 5) {
              samplePlayers.add({
                'api_external_id': pid,
                'nome': row['nome'],
                'posicao': pos,
                'clube': teamName,
                'photo_url': photoUrl,
              });
            }
          }

          if (i < teams.length - 1) {
            await Future<void>.delayed(const Duration(milliseconds: 1500));
          }
        }

        await _sendJson(req.response, 200, {
          'success': true,
          'apiLeagueId': leagueId,
          'targetSeason': targetSeason,
          'apiSeasonUsed': seasonUsed,
          'clubsCount': teams.length,
          'playersCount': playersCount,
          'samplePlayers': samplePlayers,
        });
      } catch (e) {
        await _sendJson(req.response, 500, {
          'success': false,
          'error': e.toString(),
        });
      }
      continue;
    }

    if (req.method == 'GET' && req.uri.path == '/health') {
      await _sendJson(req.response, 200, {'ok': true});
      continue;
    }

    await _sendJson(req.response, 404, {'error': 'Not found'});
  }
}

bool _isRealConfig(String url, String key) {
  return url.isNotEmpty &&
      key.isNotEmpty &&
      !url.contains('your-project-ref') &&
      !key.contains('your-supabase');
}

String _mapPos(String raw) {
  switch (raw.toLowerCase()) {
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

Future<Map<String, String>> _loadDotEnv() async {
  final file = File('${Directory.current.path}${Platform.pathSeparator}.env');
  final fallbackFile = File(
    'c:\\Users\\gabri\\OneDrive\\Desktop\\App Cartola 2.0\\backend\\.env',
  );
  final target = await file.exists()
      ? file
      : (await fallbackFile.exists() ? fallbackFile : null);
  if (target == null) return const {};

  final lines = await target.readAsLines();
  final out = <String, String>{};
  for (final line in lines) {
    final t = line.trim();
    if (t.isEmpty || t.startsWith('#')) continue;
    final idx = t.indexOf('=');
    if (idx <= 0) continue;
    out[t.substring(0, idx).trim()] = t.substring(idx + 1).trim();
  }
  return out;
}

Future<List<dynamic>> _supabaseSelect(
  HttpClient client,
  String supaUrl,
  String supaKey,
  String path,
) async {
  final req = await client.getUrl(Uri.parse('$supaUrl/rest/v1/$path'));
  req.headers.set('apikey', supaKey);
  req.headers.set('Authorization', 'Bearer $supaKey');
  final res = await req.close();
  final text = await utf8.decoder.bind(res).join();
  if (res.statusCode >= 400) throw Exception('Supabase HTTP ${res.statusCode}: $text');
  return jsonDecode(text) as List<dynamic>;
}

Future<List<Map<String, dynamic>>> _fetchApiFootballTeams(
  HttpClient client,
  String apiKey,
  int leagueId,
  int season,
) async {
  final req = await client.getUrl(
    Uri.parse('https://v3.football.api-sports.io/teams?league=$leagueId&season=$season'),
  );
  req.headers.set('x-apisports-key', apiKey);
  final res = await req.close();
  final body = jsonDecode(await utf8.decoder.bind(res).join()) as Map<String, dynamic>;
  final errors = body['errors'];
  if (errors is Map && errors.isNotEmpty) {
    throw Exception('API-Football erro: ${jsonEncode(errors)}');
  }
  return (body['response'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
}

Future<List<Map<String, dynamic>>> _fetchApiFootballSquad(
  HttpClient client,
  String apiKey,
  int teamId,
) async {
  final req = await client.getUrl(
    Uri.parse('https://v3.football.api-sports.io/players/squads?team=$teamId'),
  );
  req.headers.set('x-apisports-key', apiKey);
  final res = await req.close();
  final body = jsonDecode(await utf8.decoder.bind(res).join()) as Map<String, dynamic>;
  final resp = body['response'] as List<dynamic>? ?? const [];
  if (resp.isEmpty) return const [];
  final block = resp.first as Map<String, dynamic>;
  return (block['players'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
}

Future<void> _sendJson(HttpResponse res, int status, Object data) async {
  res.statusCode = status;
  res.headers.contentType = ContentType.json;
  res.write(jsonEncode(data));
  await res.close();
}

const List<Map<String, dynamic>> _initialClubs = [
  {'id': 'gre', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 130, 'nome': 'Grêmio', 'sigla': 'GRE', 'cor_primaria': '#1D4ED8', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://media.api-sports.io/football/teams/130.png'},
  {'id': 'int', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 119, 'nome': 'Internacional', 'sigla': 'INT', 'cor_primaria': '#DC2626', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://media.api-sports.io/football/teams/119.png'},
  {'id': 'juv', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 152, 'nome': 'Juventude', 'sigla': 'JUV', 'cor_primaria': '#16A34A', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://media.api-sports.io/football/teams/152.png'},
  {'id': 'cax', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 7781, 'nome': 'Caxias', 'sigla': 'CAX', 'cor_primaria': '#991B1B', 'cor_secundaria': '#1D4ED8', 'logo_url': 'https://media.api-sports.io/football/teams/7781.png'},
  {'id': 'ypi', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 7775, 'nome': 'Ypiranga', 'sigla': 'YPI', 'cor_primaria': '#CA8A04', 'cor_secundaria': '#16A34A', 'logo_url': 'https://media.api-sports.io/football/teams/7775.png'},
  {'id': 'bra', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 145, 'nome': 'Brasil de Pelotas', 'sigla': 'BRA', 'cor_primaria': '#DC2626', 'cor_secundaria': '#0F172A', 'logo_url': 'https://media.api-sports.io/football/teams/145.png'},
  {'id': 'gua', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 15426, 'nome': 'Guarany de Bagé', 'sigla': 'GUA', 'cor_primaria': '#B91C1C', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://media.api-sports.io/football/teams/15426.png'},
  {'id': 'pfu', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 7801, 'nome': 'Passo Fundo', 'sigla': 'PFU', 'cor_primaria': '#15803D', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://media.api-sports.io/football/teams/7801.png'},
  {'id': 'mon', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 20420, 'nome': 'Monsoon', 'sigla': 'MON', 'cor_primaria': '#0284C7', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://media.api-sports.io/football/teams/20420.png'},
  {'id': 'sjo', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 7778, 'nome': 'São José', 'sigla': 'SJO', 'cor_primaria': '#1E40AF', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://media.api-sports.io/football/teams/7778.png'},
  {'id': 'nha', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 7784, 'nome': 'Novo Hamburgo', 'sigla': 'NHA', 'cor_primaria': '#2563EB', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://media.api-sports.io/football/teams/7784.png'},
  {'id': 'slu', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 7787, 'nome': 'São Luiz', 'sigla': 'SLU', 'cor_primaria': '#DC2626', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://media.api-sports.io/football/teams/7787.png'},
  {'id': 'fla', 'competition_id': 'comp_brasileirao_2026', 'api_external_id': 127, 'nome': 'Flamengo', 'sigla': 'FLA', 'cor_primaria': '#DC2626', 'cor_secundaria': '#0F172A', 'logo_url': 'https://media.api-sports.io/football/teams/127.png'},
  {'id': 'pal', 'competition_id': 'comp_brasileirao_2026', 'api_external_id': 121, 'nome': 'Palmeiras', 'sigla': 'PAL', 'cor_primaria': '#16A34A', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://media.api-sports.io/football/teams/121.png'},
];

const List<Map<String, dynamic>> _initialPlayers = [
  {'id': 'gau_gol_1', 'api_external_id': 10540, 'nome': 'Sergio Rochet', 'posicao': 'GOL', 'club_id': 'int', 'photo_url': 'https://media.api-sports.io/football/players/10540.png', 'preco': 11.40, 'media_pontos': 7.10, 'ultima_pontuacao': 11.00, 'variacao_preco': 1.25, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_gol_2', 'api_external_id': 2419, 'nome': 'Tiago Volpi', 'posicao': 'GOL', 'club_id': 'gre', 'photo_url': 'https://media.api-sports.io/football/players/2419.png', 'preco': 10.20, 'media_pontos': 6.30, 'ultima_pontuacao': 8.00, 'variacao_preco': 0.70, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_gol_3', 'api_external_id': 10265, 'nome': 'Gustavo Martins', 'posicao': 'GOL', 'club_id': 'juv', 'photo_url': 'https://media.api-sports.io/football/players/10265.png', 'preco': 7.80, 'media_pontos': 4.85, 'ultima_pontuacao': 6.00, 'variacao_preco': 0.25, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_lat_1', 'api_external_id': 6280, 'nome': 'Alexandro Bernabei', 'posicao': 'LAT', 'club_id': 'int', 'photo_url': 'https://media.api-sports.io/football/players/6280.png', 'preco': 12.80, 'media_pontos': 7.65, 'ultima_pontuacao': 12.50, 'variacao_preco': 1.60, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_lat_2', 'api_external_id': 10315, 'nome': 'João Pedro', 'posicao': 'LAT', 'club_id': 'gre', 'photo_url': 'https://media.api-sports.io/football/players/10315.png', 'preco': 10.60, 'media_pontos': 6.40, 'ultima_pontuacao': 9.50, 'variacao_preco': 0.80, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_lat_3', 'api_external_id': 10099, 'nome': 'Alan Ruschel', 'posicao': 'LAT', 'club_id': 'juv', 'photo_url': 'https://media.api-sports.io/football/players/10099.png', 'preco': 8.40, 'media_pontos': 5.20, 'ultima_pontuacao': 6.50, 'variacao_preco': 0.30, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_zag_1', 'api_external_id': 10045, 'nome': 'Vitão', 'posicao': 'ZAG', 'club_id': 'int', 'photo_url': 'https://media.api-sports.io/football/players/10045.png', 'preco': 12.20, 'media_pontos': 7.05, 'ultima_pontuacao': 11.00, 'variacao_preco': 1.10, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_zag_2', 'api_external_id': 10467, 'nome': 'Walter Kannemann', 'posicao': 'ZAG', 'club_id': 'gre', 'photo_url': 'https://media.api-sports.io/football/players/10467.png', 'preco': 10.80, 'media_pontos': 6.30, 'ultima_pontuacao': 8.50, 'variacao_preco': 0.55, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_zag_3', 'api_external_id': 10510, 'nome': 'Rodrigo Ely', 'posicao': 'ZAG', 'club_id': 'gre', 'photo_url': 'https://media.api-sports.io/football/players/10510.png', 'preco': 8.90, 'media_pontos': 5.15, 'ultima_pontuacao': 6.00, 'variacao_preco': 0.20, 'status': 'duvida', 'em_alta': false},
  {'id': 'gau_zag_4', 'api_external_id': 10488, 'nome': 'Zé Marcos', 'posicao': 'ZAG', 'club_id': 'juv', 'photo_url': 'https://media.api-sports.io/football/players/10488.png', 'preco': 7.40, 'media_pontos': 4.50, 'ultima_pontuacao': 5.00, 'variacao_preco': 0.15, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_mei_1', 'api_external_id': 10188, 'nome': 'Alan Patrick', 'posicao': 'MEI', 'club_id': 'int', 'photo_url': 'https://media.api-sports.io/football/players/10188.png', 'preco': 16.90, 'media_pontos': 9.45, 'ultima_pontuacao': 16.00, 'variacao_preco': 2.15, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_mei_2', 'api_external_id': 6422, 'nome': 'Franco Cristaldo', 'posicao': 'MEI', 'club_id': 'gre', 'photo_url': 'https://media.api-sports.io/football/players/6422.png', 'preco': 13.80, 'media_pontos': 8.10, 'ultima_pontuacao': 13.50, 'variacao_preco': 1.45, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_mei_3', 'api_external_id': 10048, 'nome': 'Nenê', 'posicao': 'MEI', 'club_id': 'juv', 'photo_url': 'https://media.api-sports.io/football/players/10048.png', 'preco': 11.20, 'media_pontos': 6.90, 'ultima_pontuacao': 9.50, 'variacao_preco': 0.70, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_mei_4', 'api_external_id': 10011, 'nome': 'Thiago Maia', 'posicao': 'MEI', 'club_id': 'int', 'photo_url': 'https://media.api-sports.io/football/players/10011.png', 'preco': 9.80, 'media_pontos': 5.75, 'ultima_pontuacao': 6.00, 'variacao_preco': 0.25, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_ata_1', 'api_external_id': 2939, 'nome': 'Martin Braithwaite', 'posicao': 'ATA', 'club_id': 'gre', 'photo_url': 'https://media.api-sports.io/football/players/2939.png', 'preco': 16.50, 'media_pontos': 9.20, 'ultima_pontuacao': 14.50, 'variacao_preco': 2.00, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_ata_2', 'api_external_id': 9975, 'nome': 'Rafael Borré', 'posicao': 'ATA', 'club_id': 'int', 'photo_url': 'https://media.api-sports.io/football/players/9975.png', 'preco': 15.60, 'media_pontos': 8.65, 'ultima_pontuacao': 13.00, 'variacao_preco': 1.50, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_ata_3', 'api_external_id': 10355, 'nome': 'Wesley Ribeiro', 'posicao': 'ATA', 'club_id': 'int', 'photo_url': 'https://media.api-sports.io/football/players/10355.png', 'preco': 12.10, 'media_pontos': 7.25, 'ultima_pontuacao': 9.00, 'variacao_preco': 0.85, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_ata_4', 'api_external_id': 6391, 'nome': 'Cristian Pavón', 'posicao': 'ATA', 'club_id': 'gre', 'photo_url': 'https://media.api-sports.io/football/players/6391.png', 'preco': 11.40, 'media_pontos': 6.45, 'ultima_pontuacao': 7.50, 'variacao_preco': 0.45, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_tec_1', 'api_external_id': 10252, 'nome': 'Roger Machado', 'posicao': 'TEC', 'club_id': 'int', 'photo_url': 'https://media.api-sports.io/football/players/10252.png', 'preco': 11.20, 'media_pontos': 6.90, 'ultima_pontuacao': 8.60, 'variacao_preco': 0.70, 'status': 'provavel', 'em_alta': false},
  {'id': 'bra_gol_1', 'api_external_id': 2417, 'nome': 'Weverton', 'posicao': 'GOL', 'club_id': 'pal', 'photo_url': 'https://media.api-sports.io/football/players/2417.png', 'preco': 10.50, 'media_pontos': 6.45, 'ultima_pontuacao': 14.00, 'variacao_preco': 1.20, 'status': 'provavel', 'em_alta': true},
  {'id': 'bra_mei_1', 'api_external_id': 10009, 'nome': 'Giorgian Arrascaeta', 'posicao': 'MEI', 'club_id': 'fla', 'photo_url': 'https://media.api-sports.io/football/players/10009.png', 'preco': 16.80, 'media_pontos': 9.40, 'ultima_pontuacao': 16.50, 'variacao_preco': 2.10, 'status': 'provavel', 'em_alta': true},
  {'id': 'bra_ata_1', 'api_external_id': 10324, 'nome': 'Pedro Guilherme', 'posicao': 'ATA', 'club_id': 'fla', 'photo_url': 'https://media.api-sports.io/football/players/10324.png', 'preco': 17.50, 'media_pontos': 9.85, 'ultima_pontuacao': 18.00, 'variacao_preco': 2.40, 'status': 'provavel', 'em_alta': true},
];
