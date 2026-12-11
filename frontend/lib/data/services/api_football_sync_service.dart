import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../mock/app_defaults.dart';
import '../models/club.dart';
import '../models/player.dart';
import 'supabase_service.dart';

/// Serviço direto no Flutter Web/Mobile para sincronizar clubes, elencos e fotos reais
/// da API-Football diretamente para o Supabase (sem depender de servidor local ligado).
class ApiFootballSyncService {
  static const String _prefApiKey = 'craquefc_api_football_key';
  static const String _prefPublicUrl = 'craquefc_public_site_url';
  static const String _envPublicSiteUrl = String.fromEnvironment(
    'PUBLIC_SITE_URL',
    defaultValue: '',
  );

  Future<String> loadSavedApiKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_prefApiKey) ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> saveApiKey(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefApiKey, key.trim());
    } catch (_) {}
  }

  Future<String> loadPublicSiteUrl() async {
    if (_envPublicSiteUrl.isNotEmpty) return _envPublicSiteUrl;
    final host = Uri.base.host.toLowerCase();
    if (host.endsWith('github.io')) {
      return '${Uri.base.scheme}://${Uri.base.authority}${Uri.base.path}';
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefPublicUrl);
      if (saved != null && saved.isNotEmpty) return saved;
    } catch (_) {}
    return 'https://SEU_USUARIO.github.io/craquefc/';
  }

  Future<void> savePublicSiteUrl(String url) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefPublicUrl, url.trim());
    } catch (_) {}
  }

  /// Sincroniza clubes e jogadores direto da API-Football para o Supabase.
  Future<SyncGauchaoResult> syncDirectly({
    required String apiKey,
    int apiLeagueId = 477,
    int targetSeason = 2027,
    String competitionName = 'Gauchão 2027',
    void Function(double progress, String statusText)? onProgress,
  }) async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty) {
      return const SyncGauchaoResult(
        success: false,
        error:
            'Cole sua API_FOOTBALL_KEY no campo acima antes de sincronizar online.',
      );
    }

    try {
      onProgress?.call(0.05, 'Consultando clubes da liga $apiLeagueId ($targetSeason)...');
      var apiSeasonUsed = targetSeason;
      var teams = await _fetchTeams(cleanKey, apiLeagueId, targetSeason);

      if (teams.isEmpty && targetSeason > 2026) {
        apiSeasonUsed = 2026;
        onProgress?.call(
          0.10,
          'Temporada $targetSeason vazia; aplicando fallback para 2026...',
        );
        teams = await _fetchTeams(cleanKey, apiLeagueId, 2026);
      }

      if (teams.isEmpty) {
        return SyncGauchaoResult(
          success: false,
          error:
              'Nenhum clube retornado pela API-Football para league=$apiLeagueId.',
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

      for (int i = 0; i < teams.length; i++) {
        final team = teams[i]['team'] as Map<String, dynamic>;
        final teamId = (team['id'] as num).toInt();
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
          'Importando ${i + 1}/${teams.length}: $teamName...',
        );

        String clubDbId = 'api_club_$teamId';
        if (supaClient != null) {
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

        final squad = await _fetchSquad(cleanKey, teamId);
        final rowsForSupabase = <Map<String, dynamic>>[];

        for (final p in squad) {
          final pid = (p['id'] as num).toInt();
          final nome = (p['name'] ?? '').toString();
          final pos = _mapPosition((p['position'] ?? '').toString());
          final rawPhoto = (p['photo'] ?? '').toString().trim();
          final photoUrl = rawPhoto.isNotEmpty
              ? rawPhoto
              : 'https://media.api-sports.io/football/players/$pid.png';
          final preco = _initialPrice(pos, pid);
          final emAlta = preco >= 14.0;

          rowsForSupabase.add({
            'api_external_id': pid,
            'nome': nome,
            'posicao': pos.code,
            'club_id': clubDbId,
            'photo_url': photoUrl,
            'preco': preco,
            'status': 'provavel',
            'em_alta': emAlta,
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

        if (supaClient != null && rowsForSupabase.isNotEmpty) {
          await supaClient
              .from('players')
              .upsert(rowsForSupabase, onConflict: 'api_external_id');
        }

        if (i < teams.length - 1) {
          await Future<void>.delayed(const Duration(milliseconds: 1500));
        }
      }

      onProgress?.call(1.0, 'Sincronização concluída!');
      return SyncGauchaoResult(
        success: true,
        clubsCount: syncedClubs.length,
        playersCount: syncedPlayers.length,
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
      case 'goalkeeper':
        return PlayerPosition.gol;
      case 'defender':
        return PlayerPosition.zag;
      case 'midfielder':
        return PlayerPosition.mei;
      case 'attacker':
        return PlayerPosition.ata;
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
    final spread = ((playerId % 30) - 10) * 0.15;
    final val = (base + spread).clamp(5.0, 18.0);
    return (val * 100).round() / 100;
  }
}
