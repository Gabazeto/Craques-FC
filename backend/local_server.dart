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
  {'id': 'gre', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 130, 'nome': 'Grêmio', 'sigla': 'GRE', 'cor_primaria': '#1D4ED8', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/08/Gremio_logo.svg/langpt-330px-Gremio_logo.svg.png'},
  {'id': 'int', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 119, 'nome': 'Internacional', 'sigla': 'INT', 'cor_primaria': '#DC2626', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/c/c5/Sport_Club_Internacional_logo.svg/langpt-330px-Sport_Club_Internacional_logo.svg.png'},
  {'id': 'juv', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 152, 'nome': 'Juventude', 'sigla': 'JUV', 'cor_primaria': '#16A34A', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/2/2d/Esporte_Clube_Juventude_logo.svg/langpt-330px-Esporte_Clube_Juventude_logo.svg.png'},
  {'id': 'cax', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 7770, 'nome': 'Caxias', 'sigla': 'CAX', 'cor_primaria': '#991B1B', 'cor_secundaria': '#1D4ED8', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/9/92/Escudo_Oficial_da_Sociedade_Esportiva_e_Recreativa_Caxias_do_Sul.svg/langpt-330px-Escudo_Oficial_da_Sociedade_Esportiva_e_Recreativa_Caxias_do_Sul.svg.png'},
  {'id': 'ypi', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 1221, 'nome': 'Ypiranga', 'sigla': 'YPI', 'cor_primaria': '#CA8A04', 'cor_secundaria': '#16A34A', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/14/Ypiranga_Futebol_Clube.png/330px-Ypiranga_Futebol_Clube.png'},
  {'id': 'bra', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 141, 'nome': 'Brasil de Pelotas', 'sigla': 'BRA', 'cor_primaria': '#DC2626', 'cor_secundaria': '#0F172A', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/d/db/Gr%C3%AAmio_Esportivo_Brasil_%28Pelotas%2C_Rio_Grande_do_Sul%29_logo_%281_silver_star%29.svg/langpt-330px-Gr%C3%AAmio_Esportivo_Brasil_%28Pelotas%2C_Rio_Grande_do_Sul%29_logo_%281_silver_star%29.svg.png'},
  {'id': 'gua', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 15426, 'nome': 'Guarany de Bagé', 'sigla': 'GUA', 'cor_primaria': '#B91C1C', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/57/Guarany_Futebol_Clube.svg/langpt-330px-Guarany_Futebol_Clube.svg.png'},
  {'id': 'pfu', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 10053, 'nome': 'Passo Fundo', 'sigla': 'PFU', 'cor_primaria': '#15803D', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/8/8a/Esporte_Clube_Passo_Fundo_logo.svg/langpt-330px-Esporte_Clube_Passo_Fundo_logo.svg.png'},
  {'id': 'mon', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 21233, 'nome': 'Monsoon', 'sigla': 'MON', 'cor_primaria': '#0284C7', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/09/Monsoon_Futebol_Clube_logo.png/330px-Monsoon_Futebol_Clube_logo.png'},
  {'id': 'sjo', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 2232, 'nome': 'São José', 'sigla': 'SJO', 'cor_primaria': '#1E40AF', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/1f/Esporte_Clube_S%C3%A3o_Jos%C3%A9_logo.png/330px-Esporte_Clube_S%C3%A3o_Jos%C3%A9_logo.png'},
  {'id': 'nha', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 1199, 'nome': 'Novo Hamburgo', 'sigla': 'NHA', 'cor_primaria': '#2563EB', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/b/b9/Esporte_Clube_Novo_Hamburgo.svg/langpt-330px-Esporte_Clube_Novo_Hamburgo.svg.png'},
  {'id': 'slu', 'competition_id': 'comp_gauchao_2027', 'api_external_id': 7787, 'nome': 'São Luiz', 'sigla': 'SLU', 'cor_primaria': '#DC2626', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/0b/S%C3%83O-LUIZ.png/330px-S%C3%83O-LUIZ.png'},
  {'id': 'fla', 'competition_id': 'comp_brasileirao_2026', 'api_external_id': 127, 'nome': 'Flamengo', 'sigla': 'FLA', 'cor_primaria': '#DC2626', 'cor_secundaria': '#0F172A', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/9/96/Clube_de_Regatas_do_Flamengo_logo.svg/langpt-330px-Clube_de_Regatas_do_Flamengo_logo.svg.png'},
  {'id': 'pal', 'competition_id': 'comp_brasileirao_2026', 'api_external_id': 121, 'nome': 'Palmeiras', 'sigla': 'PAL', 'cor_primaria': '#16A34A', 'cor_secundaria': '#FFFFFF', 'logo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/6/68/Sociedade_Esportiva_Palmeiras_logo_%281_red_star%29.svg/langpt-330px-Sociedade_Esportiva_Palmeiras_logo_%281_red_star%29.svg.png'},
];

const List<Map<String, dynamic>> _initialPlayers = [
  {'id': 'gau_gol_1', 'api_external_id': 10540, 'nome': 'Sergio Rochet', 'posicao': 'GOL', 'club_id': 'int', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/b/bc/Sergio_Rochet_%282022%29.jpg/330px-Sergio_Rochet_%282022%29.jpg', 'preco': 11.40, 'media_pontos': 7.10, 'ultima_pontuacao': 11.00, 'variacao_preco': 1.25, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_gol_2', 'api_external_id': 2419, 'nome': 'Agustín Marchesín', 'posicao': 'GOL', 'club_id': 'gre', 'photo_url': 'https://upload.wikimedia.org/wikipedia/commons/e/ee/Agustin-Marchesin.jpg', 'preco': 10.60, 'media_pontos': 6.55, 'ultima_pontuacao': 8.50, 'variacao_preco': 0.75, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_gol_3', 'api_external_id': 10265, 'nome': 'Jandrei', 'posicao': 'GOL', 'club_id': 'juv', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/b/bc/JANDREI_-_S%C3%A9rie_A_-_CORINTHIANS_0_X_0_S%C3%83O_PAULO_%28cropped%29.jpg/330px-JANDREI_-_S%C3%A9rie_A_-_CORINTHIANS_0_X_0_S%C3%83O_PAULO_%28cropped%29.jpg', 'preco': 8.10, 'media_pontos': 5.05, 'ultima_pontuacao': 6.00, 'variacao_preco': 0.30, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_lat_1', 'api_external_id': 6280, 'nome': 'Renê', 'posicao': 'LAT', 'club_id': 'int', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/19/Ren%C3%AA_Rodrigues_Martins.jpg/330px-Ren%C3%AA_Rodrigues_Martins.jpg', 'preco': 11.40, 'media_pontos': 6.85, 'ultima_pontuacao': 10.50, 'variacao_preco': 1.15, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_lat_2', 'api_external_id': 10315, 'nome': 'João Pedro', 'posicao': 'LAT', 'club_id': 'gre', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/6/6d/Joao-pedro-palmeiras-2016.jpg/330px-Joao-pedro-palmeiras-2016.jpg', 'preco': 10.60, 'media_pontos': 6.40, 'ultima_pontuacao': 9.50, 'variacao_preco': 0.80, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_lat_3', 'api_external_id': 10099, 'nome': 'Alan Ruschel', 'posicao': 'LAT', 'club_id': 'juv', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/4/4b/Alanruschel.jpg/330px-Alanruschel.jpg', 'preco': 8.40, 'media_pontos': 5.20, 'ultima_pontuacao': 6.50, 'variacao_preco': 0.30, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_lat_4', 'api_external_id': 10052, 'nome': 'Bruno Gomes', 'posicao': 'LAT', 'club_id': 'int', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/8/84/Bruno_Gomes_-_Internacional_2024.png/330px-Bruno_Gomes_-_Internacional_2024.png', 'preco': 9.80, 'media_pontos': 6.10, 'ultima_pontuacao': 8.00, 'variacao_preco': 0.55, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_lat_5', 'api_external_id': 10055, 'nome': 'Reinaldo', 'posicao': 'LAT', 'club_id': 'gre', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/1c/Reinaldo-Sao-Paulo-Juventude-jun-2022.jpg/330px-Reinaldo-Sao-Paulo-Juventude-jun-2022.jpg', 'preco': 9.90, 'media_pontos': 6.00, 'ultima_pontuacao': 7.50, 'variacao_preco': 0.45, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_zag_1', 'api_external_id': 10045, 'nome': 'Vitão', 'posicao': 'ZAG', 'club_id': 'int', 'photo_url': 'https://upload.wikimedia.org/wikipedia/commons/c/cf/Vit%C3%A3o2020.jpg', 'preco': 12.20, 'media_pontos': 7.05, 'ultima_pontuacao': 11.00, 'variacao_preco': 1.10, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_zag_2', 'api_external_id': 10467, 'nome': 'Walter Kannemann', 'posicao': 'ZAG', 'club_id': 'gre', 'photo_url': 'https://upload.wikimedia.org/wikipedia/commons/5/5c/Walter_Kannemann_entreinamento.png', 'preco': 10.80, 'media_pontos': 6.30, 'ultima_pontuacao': 8.50, 'variacao_preco': 0.55, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_zag_3', 'api_external_id': 10510, 'nome': 'Rodrigo Ely', 'posicao': 'ZAG', 'club_id': 'gre', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/c/c5/Rodrigo_Ely_2016_ICC.jpg/330px-Rodrigo_Ely_2016_ICC.jpg', 'preco': 8.90, 'media_pontos': 5.15, 'ultima_pontuacao': 6.00, 'variacao_preco': 0.20, 'status': 'duvida', 'em_alta': false},
  {'id': 'gau_zag_4', 'api_external_id': 10488, 'nome': 'Gabriel Mercado', 'posicao': 'ZAG', 'club_id': 'int', 'photo_url': 'https://upload.wikimedia.org/wikipedia/commons/5/56/FRA-ARG_%2816%29_%28cropped%29.jpg', 'preco': 9.40, 'media_pontos': 5.65, 'ultima_pontuacao': 7.00, 'variacao_preco': 0.35, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_zag_5', 'api_external_id': 10490, 'nome': 'Jemerson', 'posicao': 'ZAG', 'club_id': 'gre', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/8/80/399036_sPICT.jpg/330px-399036_sPICT.jpg', 'preco': 8.60, 'media_pontos': 5.10, 'ultima_pontuacao': 5.50, 'variacao_preco': 0.20, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_mei_1', 'api_external_id': 10188, 'nome': 'Alan Patrick', 'posicao': 'MEI', 'club_id': 'int', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/af/Alan_Patrick_at_Internacional_in_2023.png/330px-Alan_Patrick_at_Internacional_in_2023.png', 'preco': 16.90, 'media_pontos': 9.45, 'ultima_pontuacao': 16.00, 'variacao_preco': 2.15, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_mei_2', 'api_external_id': 6422, 'nome': 'Fernando', 'posicao': 'MEI', 'club_id': 'int', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/1e/Fernando_Francisco_Reges_2020.jpg/330px-Fernando_Francisco_Reges_2020.jpg', 'preco': 13.20, 'media_pontos': 7.80, 'ultima_pontuacao': 11.50, 'variacao_preco': 1.25, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_mei_3', 'api_external_id': 10048, 'nome': 'Nenê', 'posicao': 'MEI', 'club_id': 'juv', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/5e/NeneSPFC2018B_%28cropped_2%29.jpg/330px-NeneSPFC2018B_%28cropped_2%29.jpg', 'preco': 11.20, 'media_pontos': 6.90, 'ultima_pontuacao': 9.50, 'variacao_preco': 0.70, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_mei_4', 'api_external_id': 10011, 'nome': 'Thiago Maia', 'posicao': 'MEI', 'club_id': 'int', 'photo_url': 'https://upload.wikimedia.org/wikipedia/commons/9/96/Brasil_estreia_contra_a_%C3%81frica_do_Sul_no_Man%C3%A9_Garrincha_%E2%80%94_%D0%BA%D0%BE%D0%BF%D0%B8%D1%8F_%283%29.jpg', 'preco': 9.80, 'media_pontos': 5.75, 'ultima_pontuacao': 6.00, 'variacao_preco': 0.25, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_mei_5', 'api_external_id': 10190, 'nome': 'Edenílson', 'posicao': 'MEI', 'club_id': 'gre', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/3/3a/Edeilson_%28cropped%29.jpg/330px-Edeilson_%28cropped%29.jpg', 'preco': 9.10, 'media_pontos': 5.40, 'ultima_pontuacao': 6.50, 'variacao_preco': 0.30, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_ata_1', 'api_external_id': 2939, 'nome': 'Martin Braithwaite', 'posicao': 'ATA', 'club_id': 'gre', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/0f/Martin_Braithwaite_Web_Summit_2021.jpg/330px-Martin_Braithwaite_Web_Summit_2021.jpg', 'preco': 16.50, 'media_pontos': 9.20, 'ultima_pontuacao': 14.50, 'variacao_preco': 2.00, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_ata_2', 'api_external_id': 9975, 'nome': 'Rafael Borré', 'posicao': 'ATA', 'club_id': 'int', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/b/b1/RAFAEL_BORRE_%28cropped2%29.jpg/330px-RAFAEL_BORRE_%28cropped2%29.jpg', 'preco': 15.60, 'media_pontos': 8.65, 'ultima_pontuacao': 13.00, 'variacao_preco': 1.50, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_ata_3', 'api_external_id': 10355, 'nome': 'Wesley Ribeiro', 'posicao': 'ATA', 'club_id': 'int', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/3/39/Wesley-Palmeiras-Cuiaba-jul-2022.jpg/330px-Wesley-Palmeiras-Cuiaba-jul-2022.jpg', 'preco': 12.10, 'media_pontos': 7.25, 'ultima_pontuacao': 9.00, 'variacao_preco': 0.85, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_ata_4', 'api_external_id': 6391, 'nome': 'Cristian Pavón', 'posicao': 'ATA', 'club_id': 'gre', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/9/98/NIG-ARG_%2813%29.jpg/330px-NIG-ARG_%2813%29.jpg', 'preco': 11.40, 'media_pontos': 6.45, 'ultima_pontuacao': 7.50, 'variacao_preco': 0.45, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_ata_5', 'api_external_id': 2806, 'nome': 'Enner Valencia', 'posicao': 'ATA', 'club_id': 'int', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/4/4f/Enner_Valencia_Cote_D%27Ivoire_v_Ecuador_14_June_2026-95.jpg/330px-Enner_Valencia_Cote_D%27Ivoire_v_Ecuador_14_June_2026-95.jpg', 'preco': 14.90, 'media_pontos': 8.20, 'ultima_pontuacao': 12.00, 'variacao_preco': 1.30, 'status': 'provavel', 'em_alta': true},
  {'id': 'gau_ata_6', 'api_external_id': 2594, 'nome': 'Yeferson Soteldo', 'posicao': 'ATA', 'club_id': 'gre', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/a6/Soteldo_2018_%28cropped%29.jpg/330px-Soteldo_2018_%28cropped%29.jpg', 'preco': 12.70, 'media_pontos': 7.35, 'ultima_pontuacao': 10.00, 'variacao_preco': 0.90, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_tec_1', 'api_external_id': 10252, 'nome': 'Roger Machado', 'posicao': 'TEC', 'club_id': 'int', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/d/d6/Roger_Machado.png/330px-Roger_Machado.png', 'preco': 11.20, 'media_pontos': 6.90, 'ultima_pontuacao': 8.60, 'variacao_preco': 0.70, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_tec_2', 'api_external_id': 10444, 'nome': 'Gustavo Quinteros', 'posicao': 'TEC', 'club_id': 'gre', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/4/4b/Universidad_Cat%C3%B3lica_-_Rosario_Central_20190313_07.jpg/330px-Universidad_Cat%C3%B3lica_-_Rosario_Central_20190313_07.jpg', 'preco': 10.60, 'media_pontos': 6.30, 'ultima_pontuacao': 7.40, 'variacao_preco': 0.50, 'status': 'provavel', 'em_alta': false},
  {'id': 'gau_tec_3', 'api_external_id': 10445, 'nome': 'Fábio Matias', 'posicao': 'TEC', 'club_id': 'juv', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/b/bc/F%C3%A1bio_Matias_2025.png/330px-F%C3%A1bio_Matias_2025.png', 'preco': 8.80, 'media_pontos': 5.45, 'ultima_pontuacao': 6.20, 'variacao_preco': 0.30, 'status': 'provavel', 'em_alta': false},
  {'id': 'bra_gol_1', 'api_external_id': 2417, 'nome': 'Weverton', 'posicao': 'GOL', 'club_id': 'pal', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/d/da/Weverton_Brazil_V_Morocco_13_June_2026-67_%28cropped%29.jpg/330px-Weverton_Brazil_V_Morocco_13_June_2026-67_%28cropped%29.jpg', 'preco': 10.50, 'media_pontos': 6.45, 'ultima_pontuacao': 14.00, 'variacao_preco': 1.20, 'status': 'provavel', 'em_alta': true},
  {'id': 'bra_zag_1', 'api_external_id': 2566, 'nome': 'Gustavo Gómez', 'posicao': 'ZAG', 'club_id': 'pal', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/59/Gustavo_Gomez_France_v_Paraguay_4_July_2026-029.jpg/330px-Gustavo_Gomez_France_v_Paraguay_4_July_2026-029.jpg', 'preco': 14.20, 'media_pontos': 8.10, 'ultima_pontuacao': 12.00, 'variacao_preco': 1.15, 'status': 'provavel', 'em_alta': true},
  {'id': 'bra_mei_1', 'api_external_id': 10009, 'nome': 'Giorgian Arrascaeta', 'posicao': 'MEI', 'club_id': 'fla', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/f/fa/Arrascaeta_Libertadores_2021.jpg/330px-Arrascaeta_Libertadores_2021.jpg', 'preco': 16.80, 'media_pontos': 9.40, 'ultima_pontuacao': 16.50, 'variacao_preco': 2.10, 'status': 'provavel', 'em_alta': true},
  {'id': 'bra_ata_1', 'api_external_id': 10324, 'nome': 'Pedro Guilherme', 'posicao': 'ATA', 'club_id': 'fla', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/18/2025-02-18_Pedro_Guilherme_Abreu_dos_Santos.jpg/330px-2025-02-18_Pedro_Guilherme_Abreu_dos_Santos.jpg', 'preco': 17.50, 'media_pontos': 9.85, 'ultima_pontuacao': 18.00, 'variacao_preco': 2.40, 'status': 'provavel', 'em_alta': true},
  {'id': 'bra_tec_1', 'api_external_id': 10446, 'nome': 'Abel Ferreira', 'posicao': 'TEC', 'club_id': 'pal', 'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/c/cb/Audi%C3%AAncia_com_Abel_Ferreira%2C_T%C3%A9cnico_do_Palmeiras_%28cropped%29.jpg/330px-Audi%C3%AAncia_com_Abel_Ferreira%2C_T%C3%A9cnico_do_Palmeiras_%28cropped%29.jpg', 'preco': 13.40, 'media_pontos': 8.10, 'ultima_pontuacao': 10.50, 'variacao_preco': 1.00, 'status': 'provavel', 'em_alta': false},
];
