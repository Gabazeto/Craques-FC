import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../mock/app_defaults.dart';
import '../models/club.dart';
import '../models/player.dart';
import 'supabase_service.dart';

enum RosterSyncMethod {
  recentFixtures(
    'recent_fixtures',
    'Elenco Real dos Últimos Jogos (Recomendado - Mais Atual)',
  ),
  seasonSquads(
    'squads',
    'Elenco Oficial da Temporada (/squads)',
  ),
  combinedTheSportsDb(
    'thesportsdb_combined',
    'Combinar com TheSportsDB (Fotos Recortadas + Transferências)',
  );

  const RosterSyncMethod(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

enum DataProviderType {
  apiFootball('api_football', 'API-Football (Principal)'),
  theSportsDb('thesportsdb', 'TheSportsDB (Gratuito)'),
  sportmonks('sportmonks', 'Sportmonks'),
  footballData('football_data', 'Football-Data.org');

  const DataProviderType(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

/// Serviço direto no Flutter Web/Mobile para sincronização em cascata de elencos reais atualizados
/// (Últimos 5 Jogos na API-Football, /squads, TheSportsDB gratuito e provedores extras).
class ApiFootballSyncService {
  static const String _prefApiKey = 'craquefc_api_football_key';
  static const String _prefSportmonksKey = 'craquefc_sportmonks_key';
  static const String _prefFootballDataKey = 'craquefc_football_data_key';
  static const String _prefPublicUrl = 'craquefc_public_site_url';
  static const String _prefClubSyncTimes = 'craquefc_club_sync_times';
  static const String _envPublicSiteUrl = String.fromEnvironment(
    'PUBLIC_SITE_URL',
    defaultValue: '',
  );

  Future<String> loadSavedApiKey() => _loadPref(_prefApiKey);
  Future<void> saveApiKey(String key) => _savePref(_prefApiKey, key);

  Future<String> loadSavedSportmonksKey() => _loadPref(_prefSportmonksKey);
  Future<void> saveSportmonksKey(String key) =>
      _savePref(_prefSportmonksKey, key);

  Future<String> loadSavedFootballDataKey() => _loadPref(_prefFootballDataKey);
  Future<void> saveFootballDataKey(String key) =>
      _savePref(_prefFootballDataKey, key);

  Future<String> _loadPref(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> _savePref(String key, String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value.trim());
    } catch (_) {}
  }

  Future<Map<String, DateTime>> loadClubSyncTimestamps() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefClubSyncTimes);
      if (raw == null || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final out = <String, DateTime>{};
      for (final entry in decoded.entries) {
        final dt = DateTime.tryParse(entry.value.toString());
        if (dt != null) out[entry.key] = dt;
      }
      return out;
    } catch (_) {
      return const {};
    }
  }

  Future<void> saveClubSyncTimestamps(Map<String, DateTime> timestamps) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = {
        for (final entry in timestamps.entries)
          entry.key: entry.value.toIso8601String(),
      };
      await prefs.setString(_prefClubSyncTimes, jsonEncode(payload));
    } catch (_) {}
  }

  Future<String> loadPublicSiteUrl() async {
    if (_envPublicSiteUrl.isNotEmpty) return _envPublicSiteUrl;
    final host = Uri.base.host.toLowerCase();
    if (host.endsWith('github.io')) {
      return '${Uri.base.scheme}://${Uri.base.authority}${Uri.base.path}';
    }
    final saved = await _loadPref(_prefPublicUrl);
    if (saved.isNotEmpty) return saved;
    return 'https://gabazeto.github.io/Craques-FC/';
  }

  Future<void> savePublicSiteUrl(String url) => _savePref(_prefPublicUrl, url);

  static String normalizeName(String input) {
    const accents = 'ÀÁÂÃÄÅàáâãäåÒÓÔÕÖØòóôõöøÈÉÊËèéêëÇçÌÍÎÏìíîïÙÚÛÜùúûüÑñÝý';
    const plain = 'AAAAAAaaaaaaOOOOOOooooooEEEEeeeeCcIIIIiiiiUUUUuuuuNnYy';
    var out = input;
    for (int i = 0; i < accents.length; i++) {
      out = out.replaceAll(accents[i], plain[i]);
    }
    return out
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Sincroniza clubes e elencos atuais reais em cascata diretamente para o Supabase / estado local.
  Future<SyncGauchaoResult> syncDirectly({
    required String apiKey,
    int apiLeagueId = 477,
    int targetSeason = 2027,
    String competitionName = 'Gauchão 2027',
    RosterSyncMethod syncMethod = RosterSyncMethod.recentFixtures,
    DataProviderType provider = DataProviderType.apiFootball,
    String sportmonksKey = '',
    String footballDataKey = '',
    List<Club> existingClubs = const [],
    List<Player> existingPlayers = const [],
    void Function(double progress, String statusText)? onProgress,
  }) async {
    final cleanKey = apiKey.trim();
    if (provider == DataProviderType.sportmonks &&
        sportmonksKey.trim().isEmpty) {
      return const SyncGauchaoResult(
        success: false,
        error:
            'SPORTMONKS_API_KEY não informada. Preencha a chave Sportmonks ou troque para API-Football / TheSportsDB.',
      );
    }
    if (provider == DataProviderType.footballData &&
        footballDataKey.trim().isEmpty) {
      return const SyncGauchaoResult(
        success: false,
        error:
            'FOOTBALL_DATA_KEY não informada. Preencha a chave Football-Data.org ou troque para API-Football / TheSportsDB.',
      );
    }
    if (provider == DataProviderType.apiFootball && cleanKey.isEmpty) {
      return const SyncGauchaoResult(
        success: false,
        error:
            'Cole sua API_FOOTBALL_KEY ou selecione o provedor gratuito TheSportsDB.',
      );
    }

    try {
      var apiSeasonUsed = targetSeason;
      List<Map<String, dynamic>> teams = const [];

      if (provider == DataProviderType.apiFootball) {
        onProgress?.call(
          0.05,
          'Consultando clubes da liga $apiLeagueId ($targetSeason)...',
        );
        teams = await _fetchTeams(cleanKey, apiLeagueId, targetSeason);
        if (teams.isEmpty && targetSeason > 2026) {
          apiSeasonUsed = 2026;
          onProgress?.call(
            0.10,
            'Temporada $targetSeason vazia; aplicando fallback para 2026...',
          );
          teams = await _fetchTeams(cleanKey, apiLeagueId, 2026);
        }
      } else {
        onProgress?.call(
          0.08,
          'Preparando clubes da competição via ${provider.label}...',
        );
        final compClubs = existingClubs.isNotEmpty
            ? existingClubs
            : AppDefaults.clubs;
        teams = compClubs
            .map(
              (c) => {
                'team': {
                  'id': 0,
                  'localClubId': c.id,
                  'name': c.nome,
                  'code': c.sigla,
                  'logo': c.logoUrl ?? '',
                },
              },
            )
            .toList();
      }

      if (teams.isEmpty) {
        return SyncGauchaoResult(
          success: false,
          error: 'Nenhum clube encontrado para league=$apiLeagueId.',
        );
      }

      final supaClient =
          SupabaseBackendService.isReady ? Supabase.instance.client : null;
      String compId = apiLeagueId == 477
          ? AppDefaults.defaultCompetitionId
          : 'comp_brasileirao_2026';

      if (supaClient != null) {
        final compRow = await supaClient
            .from('competitions')
            .upsert(
              {
                'api_league_id': apiLeagueId,
                'nome': competitionName,
                'temporada': targetSeason,
                'ativo': true,
                'em_teste': apiLeagueId == 477,
              },
              onConflict: 'api_league_id,temporada',
            )
            .select('id')
            .single();
        compId = compRow['id'].toString();
      }

      final syncedClubs = <Club>[];
      final syncedPlayers = <Player>[];
      final samplePlayers = <SyncSamplePlayer>[];
      final syncTimestamps = Map<String, DateTime>.from(
        await loadClubSyncTimestamps(),
      );
      final now = DateTime.now();
      final nowIso = now.toUtc().toIso8601String();
      int deactivatedCount = 0;

      for (int i = 0; i < teams.length; i++) {
        final team = teams[i]['team'] as Map<String, dynamic>;
        final teamId = (team['id'] as num?)?.toInt() ?? 0;
        final teamName = (team['name'] ?? '').toString();
        final rawCode = (team['code'] ?? '').toString().trim();
        final letters =
            teamName.replaceAll(RegExp(r'[^A-Za-zÀ-ÿ]'), '').toUpperCase();
        final sigla = rawCode.length >= 2
            ? rawCode.toUpperCase().substring(0, rawCode.length.clamp(2, 5))
            : (letters.length >= 3 ? letters.substring(0, 3) : 'CLU');
        final logoUrl = (team['logo'] ?? '').toString();

        onProgress?.call(
          0.12 + (0.85 * (i / teams.length)),
          'Importando ${i + 1}/${teams.length}: $teamName (${syncMethod.apiValue})...',
        );

        String clubDbId =
            (team['localClubId'] ?? (teamId > 0 ? 'api_club_$teamId' : sigla.toLowerCase()))
                .toString();

        if (supaClient != null && teamId > 0) {
          final upsertedClub = await supaClient
              .from('clubs')
              .upsert(
                {
                  'competition_id': compId,
                  'api_external_id': teamId,
                  'nome': teamName,
                  'sigla': sigla,
                  'logo_url': logoUrl,
                },
                onConflict: 'api_external_id',
              )
              .select('id')
              .single();
          clubDbId = upsertedClub['id'].toString();
        }

        syncedClubs.add(
          Club(
            id: clubDbId,
            competitionId: compId,
            nome: teamName,
            sigla: sigla,
            corPrimaria: const Color(0xFF1D4ED8),
            corSecundaria: Colors.white,
            logoUrl: logoUrl,
          ),
        );

        // Coleta em cascata:
        // 1) Últimos 5 jogos reais (`recentFixtures`) ou `/squads` (`seasonSquads`)
        final rawPlayers = <Map<String, dynamic>>[];
        if (provider == DataProviderType.apiFootball && teamId > 0) {
          if (syncMethod == RosterSyncMethod.seasonSquads) {
            rawPlayers.addAll(await _fetchSquad(cleanKey, teamId));
          } else {
            final fromFixtures =
                await _fetchRecentFixtureRoster(cleanKey, teamId);
            if (fromFixtures.isNotEmpty) {
              rawPlayers.addAll(fromFixtures);
            } else {
              rawPlayers.addAll(await _fetchSquad(cleanKey, teamId));
            }
          }
        }

        // 2) Complemento / Fonte gratuita TheSportsDB (`strCutout` + transferências)
        if (syncMethod == RosterSyncMethod.combinedTheSportsDb ||
            provider == DataProviderType.theSportsDb) {
          final tsdb = await _fetchTheSportsDbPlayers(teamName);
          final byNorm = <String, Map<String, dynamic>>{
            for (final rp in rawPlayers)
              normalizeName((rp['name'] ?? '').toString()): rp,
          };
          for (final sp in tsdb) {
            final name = (sp['strPlayer'] ?? '').toString().trim();
            if (name.isEmpty) continue;
            final cutout = (sp['strCutout'] ?? '').toString().trim();
            final thumb = (sp['strThumb'] ?? '').toString().trim();
            final bestPhoto = cutout.isNotEmpty ? cutout : thumb;
            final norm = normalizeName(name);
            final existing = byNorm[norm];
            if (existing != null) {
              if (bestPhoto.isNotEmpty) {
                existing['photo'] = bestPhoto;
              }
            } else if (bestPhoto.isNotEmpty) {
              final extId = int.tryParse(
                    (sp['idAPIfootball'] ?? sp['idPlayer'] ?? '').toString(),
                  ) ??
                  norm.hashCode.abs();
              rawPlayers.add({
                'id': extId,
                'name': name,
                'position': (sp['strPosition'] ?? 'Midfielder').toString(),
                'photo': bestPhoto,
              });
            }
          }
        }

        final rowsForSupabase = <Map<String, dynamic>>[];
        final activeExtIds = <int>{};
        final activeNames = <String>{};

        for (final p in rawPlayers) {
          final pid = (p['id'] as num?)?.toInt() ??
              normalizeName((p['name'] ?? '').toString()).hashCode.abs();
          final nome = (p['name'] ?? '').toString();
          if (nome.trim().isEmpty) continue;
          final pos = _mapPosition((p['position'] ?? '').toString());
          final rawPhoto = (p['photo'] ?? '').toString().trim();
          final photoUrl = rawPhoto.isNotEmpty
              ? rawPhoto
              : 'https://media.api-sports.io/football/players/$pid.png';
          final preco = _initialPrice(pos, pid);
          final emAlta = preco >= 14.0;

          activeExtIds.add(pid);
          activeNames.add(normalizeName(nome));

          rowsForSupabase.add({
            'api_external_id': pid,
            'nome': nome,
            'posicao': pos.code,
            'club_id': clubDbId,
            'photo_url': photoUrl,
            'preco': preco,
            'status': 'provavel',
            'em_alta': emAlta,
            'ativo': true,
            'ultima_atualizacao': nowIso,
          });

          syncedPlayers.add(
            Player(
              id: 'api_player_$pid',
              apiExternalId: pid,
              nome: nome,
              posicao: pos,
              clubId: clubDbId,
              photoUrl: photoUrl,
              preco: preco,
              mediaPontos: 6.0,
              ultimaPontuacao: 6.0,
              variacaoPreco: 0.0,
              status: PlayerStatus.provavel,
              emAlta: emAlta,
              ativo: true,
              ultimaAtualizacao: now,
            ),
          );

          if (samplePlayers.length < 5) {
            samplePlayers.add(
              SyncSamplePlayer(
                apiExternalId: pid,
                nome: nome,
                posicao: pos.code,
                clube: teamName,
                photoUrl: photoUrl,
              ),
            );
          }
        }

        if (rowsForSupabase.isNotEmpty) {
          if (supaClient != null) {
            await supaClient
                .from('players')
                .upsert(rowsForSupabase, onConflict: 'api_external_id');

            final existingRows = await supaClient
                .from('players')
                .select('id, api_external_id, nome')
                .eq('club_id', clubDbId)
                .eq('ativo', true);
            final outdatedIds = existingRows
                .where((row) {
                  final ext = (row['api_external_id'] as num?)?.toInt() ?? -1;
                  final norm = normalizeName((row['nome'] ?? '').toString());
                  return !activeExtIds.contains(ext) && !activeNames.contains(norm);
                })
                .map((r) => r['id'].toString())
                .toList();
            if (outdatedIds.isNotEmpty) {
              await supaClient
                  .from('players')
                  .update({
                    'ativo': false,
                    'status': 'transferido',
                    'ultima_atualizacao': nowIso,
                  })
                  .inFilter('id', outdatedIds);
              deactivatedCount += outdatedIds.length;
            }
          } else {
            final localOutdated = existingPlayers.where((ep) {
              if (ep.clubId != clubDbId || !ep.ativo) return false;
              return !(ep.apiExternalId != null &&
                      activeExtIds.contains(ep.apiExternalId)) &&
                  !activeNames.contains(normalizeName(ep.nome));
            }).length;
            deactivatedCount += localOutdated;
          }
        }

        syncTimestamps[clubDbId] = now;
        if (i < teams.length - 1) {
          await Future<void>.delayed(
            Duration(
              milliseconds: provider == DataProviderType.apiFootball ? 1500 : 400,
            ),
          );
        }
      }

      await saveClubSyncTimestamps(syncTimestamps);
      onProgress?.call(1.0, 'Sincronização em cascata concluída!');
      return SyncGauchaoResult(
        success: true,
        clubsCount: syncedClubs.length,
        playersCount: syncedPlayers.length,
        deactivatedCount: deactivatedCount,
        apiSeasonUsed: apiSeasonUsed,
        samplePlayers: samplePlayers,
        syncedClubs: syncedClubs,
        syncedPlayers: syncedPlayers,
      );
    } catch (e) {
      return SyncGauchaoResult(
        success: false,
        error: e.toString(),
      );
    }
  }

  /// Pesquisa qualquer jogador por nome na API-Football (`GET /players?search=...&league=...`)
  /// ou na TheSportsDB gratuita caso não haja chave da API-Football configurada.
  Future<List<Player>> searchPlayersOnline({
    required String query,
    required String targetClubId,
    int? apiLeagueId,
    String apiFootballKey = '',
  }) async {
    final cleanQuery = query.trim();
    if (cleanQuery.length < 2) return const [];

    final key = apiFootballKey.trim();
    if (key.isNotEmpty) {
      try {
        final withLeague = apiLeagueId != null
            ? '&league=$apiLeagueId&season=2026'
            : '';
        final res = await http.get(
          Uri.parse(
            'https://v3.football.api-sports.io/players?search=${Uri.encodeComponent(cleanQuery)}$withLeague',
          ),
          headers: {'x-apisports-key': key},
        );
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body) as Map<String, dynamic>;
          final list = (decoded['response'] as List<dynamic>? ?? const [])
              .cast<Map<String, dynamic>>();
          if (list.isNotEmpty) {
            return list.take(12).map((item) {
              final p = (item['player'] as Map<String, dynamic>? ?? const {});
              final statsList =
                  (item['statistics'] as List<dynamic>? ?? const []);
              final firstStat = statsList.isNotEmpty
                  ? (statsList.first as Map<String, dynamic>)
                  : const <String, dynamic>{};
              final games =
                  (firstStat['games'] as Map<String, dynamic>? ?? const {});
              final pid = (p['id'] as num?)?.toInt() ?? cleanQuery.hashCode;
              final pos = _mapPosition((games['position'] ?? '').toString());
              final photo = (p['photo'] ?? '').toString().trim();
              return Player(
                id: 'api_player_$pid',
                apiExternalId: pid,
                nome: (p['name'] ?? cleanQuery).toString(),
                posicao: pos,
                clubId: targetClubId,
                photoUrl: photo.isNotEmpty
                    ? photo
                    : 'https://media.api-sports.io/football/players/$pid.png',
                preco: _initialPrice(pos, pid),
                mediaPontos: 6.5,
                ultimaPontuacao: 6.5,
                variacaoPreco: 0.0,
                status: PlayerStatus.provavel,
                ativo: true,
                ultimaAtualizacao: DateTime.now(),
              );
            }).toList();
          }
        }
      } catch (_) {}
    }

    // Fallback gratuito: TheSportsDB searchplayers.php?p=
    try {
      final res = await http.get(
        Uri.parse(
          'https://www.thesportsdb.com/api/v1/json/123/searchplayers.php?p=${Uri.encodeComponent(cleanQuery)}',
        ),
      );
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final players = (decoded['player'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>()
            .where((p) => (p['strSport'] ?? 'Soccer') == 'Soccer')
            .take(12);
        return players.map((sp) {
          final nome = (sp['strPlayer'] ?? cleanQuery).toString();
          final cutout = (sp['strCutout'] ?? '').toString().trim();
          final thumb = (sp['strThumb'] ?? '').toString().trim();
          final pid = int.tryParse(
                (sp['idAPIfootball'] ?? sp['idPlayer'] ?? '').toString(),
              ) ??
              normalizeName(nome).hashCode.abs();
          final pos = _mapPosition((sp['strPosition'] ?? '').toString());
          return Player(
            id: 'tsdb_player_$pid',
            apiExternalId: pid,
            nome: nome,
            posicao: pos,
            clubId: targetClubId,
            photoUrl: cutout.isNotEmpty ? cutout : thumb,
            preco: _initialPrice(pos, pid),
            mediaPontos: 6.5,
            ultimaPontuacao: 6.5,
            variacaoPreco: 0.0,
            status: PlayerStatus.provavel,
            ativo: true,
            ultimaAtualizacao: DateTime.now(),
          );
        }).toList();
      }
    } catch (_) {}

    return const [];
  }

  Future<List<Map<String, dynamic>>> _fetchRecentFixtureRoster(
    String apiKey,
    int teamId,
  ) async {
    final fixturesRes = await http.get(
      Uri.parse(
        'https://v3.football.api-sports.io/fixtures?team=$teamId&last=5',
      ),
      headers: {'x-apisports-key': apiKey},
    );
    if (fixturesRes.statusCode >= 400) return const [];
    final fixturesBody =
        jsonDecode(fixturesRes.body) as Map<String, dynamic>;
    final fixtures = (fixturesBody['response'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();

    final byId = <int, Map<String, dynamic>>{};
    for (final fx in fixtures) {
      final fixtureMap = fx['fixture'] as Map<String, dynamic>?;
      final fxId = (fixtureMap?['id'] as num?)?.toInt();
      if (fxId == null) continue;

      final lineupsRes = await http.get(
        Uri.parse(
          'https://v3.football.api-sports.io/fixtures/lineups?fixture=$fxId',
        ),
        headers: {'x-apisports-key': apiKey},
      );
      if (lineupsRes.statusCode >= 400) continue;
      final lineupsBody =
          jsonDecode(lineupsRes.body) as Map<String, dynamic>;
      final lineups = (lineupsBody['response'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();

      final playersRes = await http.get(
        Uri.parse(
          'https://v3.football.api-sports.io/fixtures/players?fixture=$fxId',
        ),
        headers: {'x-apisports-key': apiKey},
      );
      final photoById = <int, String>{};
      if (playersRes.statusCode < 400) {
        final pb = jsonDecode(playersRes.body) as Map<String, dynamic>;
        for (final tb in (pb['response'] as List<dynamic>? ?? const [])) {
          final teamInfo = tb['team'] as Map<String, dynamic>?;
          if ((teamInfo?['id'] as num?)?.toInt() != teamId) continue;
          for (final pl in (tb['players'] as List<dynamic>? ?? const [])) {
            final pMap = pl['player'] as Map<String, dynamic>?;
            final pid = (pMap?['id'] as num?)?.toInt();
            final pUrl = (pMap?['photo'] ?? '').toString().trim();
            if (pid != null && pUrl.isNotEmpty) photoById[pid] = pUrl;
          }
        }
      }

      for (final lineup in lineups) {
        final teamInfo = lineup['team'] as Map<String, dynamic>?;
        if ((teamInfo?['id'] as num?)?.toInt() != teamId) continue;
        final combined = [
          ...(lineup['startXI'] as List<dynamic>? ?? const []),
          ...(lineup['substitutes'] as List<dynamic>? ?? const []),
        ];
        for (final item in combined) {
          final p = item['player'] as Map<String, dynamic>?;
          final pid = (p?['id'] as num?)?.toInt();
          final name = (p?['name'] ?? '').toString().trim();
          if (pid == null || name.isEmpty) continue;
          byId[pid] = {
            'id': pid,
            'name': name,
            'position': (p?['pos'] ?? 'M').toString(),
            'photo': photoById[pid] ??
                'https://media.api-sports.io/football/players/$pid.png',
          };
        }
        final coach = lineup['coach'] as Map<String, dynamic>?;
        final coachId = (coach?['id'] as num?)?.toInt();
        final coachName = (coach?['name'] ?? '').toString().trim();
        if (coachId != null && coachName.isNotEmpty) {
          byId[coachId] = {
            'id': coachId,
            'name': coachName,
            'position': 'Coach',
            'photo': (coach?['photo'] ?? '').toString().trim().isNotEmpty
                ? coach!['photo']
                : 'https://media.api-sports.io/football/coachs/$coachId.png',
          };
        }
      }
    }
    return byId.values.toList();
  }

  Future<List<Map<String, dynamic>>> _fetchTheSportsDbPlayers(
    String teamName,
  ) async {
    for (final key in const ['123', '3']) {
      try {
        final res = await http.get(
          Uri.parse(
            'https://www.thesportsdb.com/api/v1/json/$key/searchplayers.php?t=${Uri.encodeComponent(teamName)}',
          ),
        );
        if (res.statusCode >= 400) continue;
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final players = body['player'] as List<dynamic>?;
        if (players != null && players.isNotEmpty) {
          return players.cast<Map<String, dynamic>>();
        }
      } catch (_) {}
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> _fetchTeams(
    String apiKey,
    int leagueId,
    int season,
  ) async {
    final res = await http.get(
      Uri.parse(
        'https://v3.football.api-sports.io/teams?league=$leagueId&season=$season',
      ),
      headers: {'x-apisports-key': apiKey},
    );
    if (res.statusCode >= 400) {
      throw Exception('API-Football HTTP ${res.statusCode}: ${res.body}');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final errors = decoded['errors'];
    if (errors is Map && errors.isNotEmpty) {
      throw Exception('API-Football erro: ${jsonEncode(errors)}');
    }
    return (decoded['response'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> _fetchSquad(
    String apiKey,
    int teamId,
  ) async {
    final res = await http.get(
      Uri.parse('https://v3.football.api-sports.io/players/squads?team=$teamId'),
      headers: {'x-apisports-key': apiKey},
    );
    if (res.statusCode >= 400) return const [];
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final responseList = decoded['response'] as List<dynamic>? ?? const [];
    if (responseList.isEmpty) return const [];
    final block = responseList.first as Map<String, dynamic>;
    return (block['players'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
  }

  PlayerPosition _mapPosition(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'g':
      case 'gk':
      case 'goalkeeper':
        return PlayerPosition.gol;
      case 'd':
      case 'df':
      case 'defender':
      case 'centre-back':
      case 'left-back':
      case 'right-back':
        return PlayerPosition.zag;
      case 'lwb':
      case 'rwb':
      case 'fullback':
        return PlayerPosition.lat;
      case 'm':
      case 'mf':
      case 'midfielder':
      case 'central midfield':
      case 'attacking midfield':
      case 'defensive midfield':
        return PlayerPosition.mei;
      case 'f':
      case 'fw':
      case 'attacker':
      case 'forward':
      case 'centre-forward':
      case 'left winger':
      case 'right winger':
        return PlayerPosition.ata;
      case 'coach':
      case 'manager':
      case 'tec':
        return PlayerPosition.tec;
      default:
        return PlayerPosition.mei;
    }
  }

  double _initialPrice(PlayerPosition pos, int playerId) {
    final base = switch (pos) {
      PlayerPosition.gol => 8.0,
      PlayerPosition.lat => 9.0,
      PlayerPosition.zag => 8.5,
      PlayerPosition.mei => 10.5,
      PlayerPosition.ata => 11.5,
      PlayerPosition.tec => 9.0,
    };
    final spread = ((playerId.abs() % 30) - 10) * 0.15;
    final val = (base + spread).clamp(5.0, 18.0);
    return (val * 100).round() / 100;
  }
}
