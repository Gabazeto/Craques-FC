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
  combinedTheSportsDb(
    'thesportsdb_combined',
    'Híbrido: TheSportsDB + API-Football (Recomendado - Anti-Bloqueio)',
  ),
  seasonSquads(
    'squads',
    'Elenco Oficial da Temporada (/squads)',
  ),
  recentFixtures(
    'recent_fixtures',
    'Elenco Real dos Últimos Jogos (/squads + Fallback)',
  );

  const RosterSyncMethod(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

enum DataProviderType {
  apiFootball('api_football', 'API-Football + TheSportsDB (Híbrido)'),
  theSportsDb('thesportsdb', 'TheSportsDB (Gratuito - Sem API Key)'),
  sportmonks('sportmonks', 'Sportmonks'),
  footballData('football_data', 'Football-Data.org');

  const DataProviderType(this.apiValue, this.label);
  final String apiValue;
  final String label;
}

class OfficialClubSpec {
  const OfficialClubSpec({
    required this.localId,
    required this.apiFootballId,
    required this.theSportsDbName,
    this.theSportsDbTeamId = '',
    required this.nome,
    required this.sigla,
    required this.logoUrl,
    required this.corPrimaria,
    required this.corSecundaria,
  });

  final String localId;
  final int apiFootballId;
  final String theSportsDbName;
  final String theSportsDbTeamId;
  final String nome;
  final String sigla;
  final String logoUrl;
  final Color corPrimaria;
  final Color corSecundaria;
}

class _RateLimitException implements Exception {
  const _RateLimitException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Serviço direto no Flutter Web/Mobile para sincronização híbrida garantida
/// (lista oficial completa de clubes + TheSportsDB + API-Football com fila de 6.5s e retry 60s em 429).
class ApiFootballSyncService {
  static const Duration _antiBlockDelay = Duration(milliseconds: 6500);
  static const Duration _rateLimitWait = Duration(seconds: 60);

  static const String _prefApiKey = 'craquefc_api_football_key';
  static const String _prefSportmonksKey = 'craquefc_sportmonks_key';
  static const String _prefFootballDataKey = 'craquefc_football_data_key';
  static const String _prefPublicUrl = 'craquefc_public_site_url';
  static const String _prefClubSyncTimes = 'craquefc_club_sync_times';
  static const String _envPublicSiteUrl = String.fromEnvironment(
    'PUBLIC_SITE_URL',
    defaultValue: '',
  );

  /// Lista oficial garantida dos 12 clubes do Gauchão 2027.
  static const List<OfficialClubSpec> gauchao2027Clubs = [
    OfficialClubSpec(localId: 'gre', apiFootballId: 130, theSportsDbName: 'Gremio', theSportsDbTeamId: '134288', nome: 'Grêmio', sigla: 'GRE', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/08/Gremio_logo.svg/langpt-330px-Gremio_logo.svg.png', corPrimaria: Color(0xFF1D4ED8), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'int', apiFootballId: 119, theSportsDbName: 'Internacional', theSportsDbTeamId: '134281', nome: 'Internacional', sigla: 'INT', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/c/c5/Sport_Club_Internacional_logo.svg/langpt-330px-Sport_Club_Internacional_logo.svg.png', corPrimaria: Color(0xFFDC2626), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'juv', apiFootballId: 152, theSportsDbName: 'Juventude', theSportsDbTeamId: '135887', nome: 'Juventude', sigla: 'JUV', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/2/2d/Esporte_Clube_Juventude_logo.svg/langpt-330px-Esporte_Clube_Juventude_logo.svg.png', corPrimaria: Color(0xFF16A34A), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'cax', apiFootballId: 1205, theSportsDbName: 'Caxias', theSportsDbTeamId: '142265', nome: 'Caxias', sigla: 'CAX', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/9/92/Escudo_Oficial_da_Sociedade_Esportiva_e_Recreativa_Caxias_do_Sul.svg/langpt-330px-Escudo_Oficial_da_Sociedade_Esportiva_e_Recreativa_Caxias_do_Sul.svg.png', corPrimaria: Color(0xFF991B1B), corSecundaria: Color(0xFF1D4ED8)),
    OfficialClubSpec(localId: 'ypi', apiFootballId: 1216, theSportsDbName: 'Ypiranga RS', theSportsDbTeamId: '138057', nome: 'Ypiranga-RS', sigla: 'YPI', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/14/Ypiranga_Futebol_Clube.png/330px-Ypiranga_Futebol_Clube.png', corPrimaria: Color(0xFFCA8A04), corSecundaria: Color(0xFF16A34A)),
    OfficialClubSpec(localId: 'bra', apiFootballId: 143, theSportsDbName: 'Brasil de Pelotas', theSportsDbTeamId: '135663', nome: 'Brasil de Pelotas', sigla: 'BRA', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/d/db/Gr%C3%AAmio_Esportivo_Brasil_%28Pelotas%2C_Rio_Grande_do_Sul%29_logo_%281_silver_star%29.svg/langpt-330px-Gr%C3%AAmio_Esportivo_Brasil_%28Pelotas%2C_Rio_Grande_do_Sul%29_logo_%281_silver_star%29.svg.png', corPrimaria: Color(0xFFDC2626), corSecundaria: Color(0xFF0F172A)),
    OfficialClubSpec(localId: 'gua', apiFootballId: 10018, theSportsDbName: 'Guarany de Bage', nome: 'Guarany de Bagé', sigla: 'GUA', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/57/Guarany_Futebol_Clube.svg/langpt-330px-Guarany_Futebol_Clube.svg.png', corPrimaria: Color(0xFFB91C1C), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'sjo', apiFootballId: 1213, theSportsDbName: 'Sao Jose RS', theSportsDbTeamId: '138058', nome: 'São José-RS', sigla: 'SJO', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/1f/Esporte_Clube_S%C3%A3o_Jos%C3%A9_logo.png/330px-Esporte_Clube_S%C3%A3o_Jos%C3%A9_logo.png', corPrimaria: Color(0xFF1E40AF), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'mon', apiFootballId: 19788, theSportsDbName: 'Monsoon', theSportsDbTeamId: '152626', nome: 'Monsoon FC', sigla: 'MON', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/09/Monsoon_Futebol_Clube_logo.png/330px-Monsoon_Futebol_Clube_logo.png', corPrimaria: Color(0xFF0284C7), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'pfu', apiFootballId: 7848, theSportsDbName: 'Passo Fundo', theSportsDbTeamId: '158027', nome: 'Passo Fundo', sigla: 'PFU', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/8/8a/Esporte_Clube_Passo_Fundo_logo.svg/langpt-330px-Esporte_Clube_Passo_Fundo_logo.svg.png', corPrimaria: Color(0xFF15803D), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'nha', apiFootballId: 1209, theSportsDbName: 'Novo Hamburgo', theSportsDbTeamId: '147317', nome: 'Novo Hamburgo', sigla: 'NHA', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/b/b9/Esporte_Clube_Novo_Hamburgo.svg/langpt-330px-Esporte_Clube_Novo_Hamburgo.svg.png', corPrimaria: Color(0xFF2563EB), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'slu', apiFootballId: 1214, theSportsDbName: 'Sao Luiz', nome: 'São Luiz', sigla: 'SLU', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/0b/S%C3%83O-LUIZ.png/330px-S%C3%83O-LUIZ.png', corPrimaria: Color(0xFFDC2626), corSecundaria: Colors.white),
  ];

  /// Lista oficial completa dos 20 clubes do Brasileirão Série A.
  static const List<OfficialClubSpec> brasileiraoSerieAClubs = [
    OfficialClubSpec(localId: 'fla', apiFootballId: 127, theSportsDbName: 'Flamengo', nome: 'Flamengo', sigla: 'FLA', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/9/96/Clube_de_Regatas_do_Flamengo_logo.svg/langpt-330px-Clube_de_Regatas_do_Flamengo_logo.svg.png', corPrimaria: Color(0xFFDC2626), corSecundaria: Color(0xFF0F172A)),
    OfficialClubSpec(localId: 'pal', apiFootballId: 121, theSportsDbName: 'Palmeiras', nome: 'Palmeiras', sigla: 'PAL', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/6/68/Sociedade_Esportiva_Palmeiras_logo_%281_red_star%29.svg/langpt-330px-Sociedade_Esportiva_Palmeiras_logo_%281_red_star%29.svg.png', corPrimaria: Color(0xFF16A34A), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'bot', apiFootballId: 120, theSportsDbName: 'Botafogo', nome: 'Botafogo', sigla: 'BOT', logoUrl: 'https://media.api-sports.io/football/teams/120.png', corPrimaria: Color(0xFF0F172A), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'cam', apiFootballId: 1062, theSportsDbName: 'Atletico Mineiro', nome: 'Atlético-MG', sigla: 'CAM', logoUrl: 'https://media.api-sports.io/football/teams/1062.png', corPrimaria: Color(0xFF0F172A), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'sao', apiFootballId: 126, theSportsDbName: 'Sao Paulo', nome: 'São Paulo', sigla: 'SAO', logoUrl: 'https://media.api-sports.io/football/teams/126.png', corPrimaria: Color(0xFFDC2626), corSecundaria: Color(0xFF0F172A)),
    OfficialClubSpec(localId: 'bah', apiFootballId: 118, theSportsDbName: 'Bahia', nome: 'Bahia', sigla: 'BAH', logoUrl: 'https://media.api-sports.io/football/teams/118.png', corPrimaria: Color(0xFF1D4ED8), corSecundaria: Color(0xFFDC2626)),
    OfficialClubSpec(localId: 'int', apiFootballId: 119, theSportsDbName: 'Internacional', nome: 'Internacional', sigla: 'INT', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/c/c5/Sport_Club_Internacional_logo.svg/langpt-330px-Sport_Club_Internacional_logo.svg.png', corPrimaria: Color(0xFFDC2626), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'gre', apiFootballId: 130, theSportsDbName: 'Gremio', nome: 'Grêmio', sigla: 'GRE', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/08/Gremio_logo.svg/langpt-330px-Gremio_logo.svg.png', corPrimaria: Color(0xFF1D4ED8), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'for', apiFootballId: 154, theSportsDbName: 'Fortaleza', nome: 'Fortaleza', sigla: 'FOR', logoUrl: 'https://media.api-sports.io/football/teams/154.png', corPrimaria: Color(0xFF1D4ED8), corSecundaria: Color(0xFFDC2626)),
    OfficialClubSpec(localId: 'cru', apiFootballId: 135, theSportsDbName: 'Cruzeiro', nome: 'Cruzeiro', sigla: 'CRU', logoUrl: 'https://media.api-sports.io/football/teams/135.png', corPrimaria: Color(0xFF1D4ED8), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'cor', apiFootballId: 131, theSportsDbName: 'Corinthians', nome: 'Corinthians', sigla: 'COR', logoUrl: 'https://media.api-sports.io/football/teams/131.png', corPrimaria: Color(0xFF0F172A), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'vas', apiFootballId: 133, theSportsDbName: 'Vasco da Gama', nome: 'Vasco da Gama', sigla: 'VAS', logoUrl: 'https://media.api-sports.io/football/teams/133.png', corPrimaria: Color(0xFF0F172A), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'flu', apiFootballId: 124, theSportsDbName: 'Fluminense', nome: 'Fluminense', sigla: 'FLU', logoUrl: 'https://media.api-sports.io/football/teams/124.png', corPrimaria: Color(0xFF991B1B), corSecundaria: Color(0xFF15803D)),
    OfficialClubSpec(localId: 'cap', apiFootballId: 134, theSportsDbName: 'Athletico Paranaense', nome: 'Athletico-PR', sigla: 'CAP', logoUrl: 'https://media.api-sports.io/football/teams/134.png', corPrimaria: Color(0xFFDC2626), corSecundaria: Color(0xFF0F172A)),
    OfficialClubSpec(localId: 'rbb', apiFootballId: 794, theSportsDbName: 'Bragantino', nome: 'RB Bragantino', sigla: 'RBB', logoUrl: 'https://media.api-sports.io/football/teams/794.png', corPrimaria: Color(0xFFDC2626), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'vit', apiFootballId: 136, theSportsDbName: 'Vitoria', nome: 'Vitória', sigla: 'VIT', logoUrl: 'https://media.api-sports.io/football/teams/136.png', corPrimaria: Color(0xFFDC2626), corSecundaria: Color(0xFF0F172A)),
    OfficialClubSpec(localId: 'san', apiFootballId: 128, theSportsDbName: 'Santos', nome: 'Santos', sigla: 'SAN', logoUrl: 'https://media.api-sports.io/football/teams/128.png', corPrimaria: Color(0xFF0F172A), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'juv', apiFootballId: 152, theSportsDbName: 'Juventude', nome: 'Juventude', sigla: 'JUV', logoUrl: 'https://thumb.wikimedia.org/wikipedia/commons/thumb/2/2d/Esporte_Clube_Juventude_logo.svg/langpt-330px-Esporte_Clube_Juventude_logo.svg.png', corPrimaria: Color(0xFF16A34A), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'cfc', apiFootballId: 147, theSportsDbName: 'Coritiba', nome: 'Coritiba', sigla: 'CFC', logoUrl: 'https://media.api-sports.io/football/teams/147.png', corPrimaria: Color(0xFF15803D), corSecundaria: Colors.white),
    OfficialClubSpec(localId: 'cha', apiFootballId: 132, theSportsDbName: 'Chapecoense', nome: 'Chapecoense', sigla: 'CHA', logoUrl: 'https://media.api-sports.io/football/teams/132.png', corPrimaria: Color(0xFF16A34A), corSecundaria: Colors.white),
  ];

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

  /// Sincronizador Híbrido Definitivo:
  /// 1) Grava TODOS os clubes da lista oficial primeiro.
  /// 2) Passo A: Busca rápida na TheSportsDB (`strCutout` -> `strThumb`).
  /// 3) Passo B: 1 requisição `/players/squads?team={id}` por clube com pausa de 6.5s e retry de 60s em HTTP 429.
  Future<SyncGauchaoResult> syncDirectly({
    required String apiKey,
    int apiLeagueId = 477,
    int targetSeason = 2027,
    String competitionName = 'Gauchão 2027',
    RosterSyncMethod syncMethod = RosterSyncMethod.combinedTheSportsDb,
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
            'Cole sua API_FOOTBALL_KEY ou selecione TheSportsDB (Gratuito).',
      );
    }

    try {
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

      // 1. Resolve lista oficial completa sem depender de filtro de temporada
      late List<OfficialClubSpec> officialClubs;
      if (apiLeagueId == 477) {
        officialClubs = gauchao2027Clubs;
      } else if (apiLeagueId == 71) {
        officialClubs = brasileiraoSerieAClubs;
      } else if (cleanKey.isNotEmpty) {
        final apiTeams = await _fetchTeams(cleanKey, apiLeagueId, targetSeason);
        officialClubs = apiTeams.map((item) {
          final t = item['team'] as Map<String, dynamic>;
          final tid = (t['id'] as num).toInt();
          final name = (t['name'] ?? '').toString();
          final rawCode = (t['code'] ?? '').toString().trim();
          final sigla = rawCode.length >= 2
              ? rawCode.toUpperCase().substring(0, rawCode.length.clamp(2, 5))
              : name.replaceAll(RegExp(r'[^A-Za-z]'), '').toUpperCase().padRight(3, 'X').substring(0, 3);
          return OfficialClubSpec(
            localId: 'api_club_$tid',
            apiFootballId: tid,
            theSportsDbName: name,
            nome: name,
            sigla: sigla,
            logoUrl: (t['logo'] ?? '').toString(),
            corPrimaria: const Color(0xFF1D4ED8),
            corSecundaria: Colors.white,
          );
        }).toList();
      } else {
        officialClubs = gauchao2027Clubs;
      }

      onProgress?.call(
        0.05,
        'Salvando todos os ${officialClubs.length} clubes oficiais de $competitionName...',
      );

      // 2. Salva TODOS os clubes na tabela `clubs` primeiro antes de buscar jogadores
      final syncedClubs = <Club>[];
      final clubDbIdByApiId = <int, String>{};
      for (final spec in officialClubs) {
        String clubDbId = spec.localId;
        if (supaClient != null) {
          final upserted = await supaClient
              .from('clubs')
              .upsert(
                {
                  'competition_id': compId,
                  'api_external_id': spec.apiFootballId,
                  'nome': spec.nome,
                  'sigla': spec.sigla,
                  'logo_url': spec.logoUrl,
                },
                onConflict: 'api_external_id',
              )
              .select('id')
              .single();
          clubDbId = upserted['id'].toString();
        }
        clubDbIdByApiId[spec.apiFootballId] = clubDbId;
        syncedClubs.add(
          Club(
            id: clubDbId,
            competitionId: compId,
            nome: spec.nome,
            sigla: spec.sigla,
            corPrimaria: spec.corPrimaria,
            corSecundaria: spec.corSecundaria,
            logoUrl: spec.logoUrl,
          ),
        );
      }

      final syncedPlayers = <Player>[];
      final samplePlayers = <SyncSamplePlayer>[];
      final syncTimestamps = Map<String, DateTime>.from(
        await loadClubSyncTimestamps(),
      );
      final now = DateTime.now();
      final nowIso = now.toUtc().toIso8601String();
      int deactivatedCount = 0;

      // 3. Processa clube por clube na fila híbrida
      for (int i = 0; i < officialClubs.length; i++) {
        final spec = officialClubs[i];
        final clubDbId = clubDbIdByApiId[spec.apiFootballId] ?? spec.localId;
        final byNorm = <String, _TempMergedPlayer>{};

        onProgress?.call(
          0.08 + (0.88 * (i / officialClubs.length)),
          'Processando ${i + 1}/${officialClubs.length}: ${spec.nome} — buscando na TheSportsDB...',
        );

        // Passo A: TheSportsDB (elenco atualizado + fotos recortadas strCutout/strThumb)
        if (syncMethod != RosterSyncMethod.seasonSquads ||
            provider == DataProviderType.theSportsDb) {
          final tsdbPlayers = await _fetchTheSportsDbPlayers(
            spec.theSportsDbName,
            teamId: spec.theSportsDbTeamId,
          );
          for (final sp in tsdbPlayers) {
            final name = (sp['strPlayer'] ?? '').toString().trim();
            if (name.isEmpty) continue;
            final cutout = (sp['strCutout'] ?? '').toString().trim();
            final thumb = (sp['strThumb'] ?? '').toString().trim();
            final bestPhoto = cutout.isNotEmpty ? cutout : thumb;
            final norm = normalizeName(name);
            final extId = int.tryParse(
                  (sp['idAPIfootball'] ?? sp['idPlayer'] ?? '').toString(),
                ) ??
                norm.hashCode.abs();
            byNorm[norm] = _TempMergedPlayer(
              apiExternalId: extId,
              nome: name,
              posicao: _mapPosition((sp['strPosition'] ?? '').toString()),
              photoUrl: bestPhoto.isNotEmpty
                  ? bestPhoto
                  : 'https://media.api-sports.io/football/players/$extId.png',
              hasCutout: bestPhoto.isNotEmpty,
            );
          }
        }

        // Passo B: 1 requisição /players/squads na API-Football + retry automático 60s em 429
        if (provider == DataProviderType.apiFootball && cleanKey.isNotEmpty) {
          onProgress?.call(
            0.08 + (0.88 * ((i + 0.4) / officialClubs.length)),
            'Processando ${i + 1}/${officialClubs.length}: ${spec.nome} — validando na API-Football (/squads)...',
          );

          final squad = await _fetchSquadWithRetryOn429(
            cleanKey,
            spec.apiFootballId,
            onRateLimitWait: () {
              onProgress?.call(
                0.08 + (0.88 * ((i + 0.5) / officialClubs.length)),
                'Limite 429 atingido em ${spec.nome} — aguardando 60s para tentar novamente automaticamente...',
              );
            },
          );

          for (final p in squad) {
            final pid = (p['id'] as num).toInt();
            final nome = (p['name'] ?? '').toString().trim();
            if (nome.isEmpty) continue;
            final norm = normalizeName(nome);
            final rawPhoto = (p['photo'] ?? '').toString().trim();
            final apiPhoto = rawPhoto.isNotEmpty
                ? rawPhoto
                : 'https://media.api-sports.io/football/players/$pid.png';

            final existing = byNorm[norm];
            if (existing != null) {
              existing.apiExternalId = pid;
              if (!existing.hasCutout) {
                existing.photoUrl = apiPhoto;
              }
            } else {
              byNorm[norm] = _TempMergedPlayer(
                apiExternalId: pid,
                nome: nome,
                posicao: _mapPosition((p['position'] ?? '').toString()),
                photoUrl: apiPhoto,
                hasCutout: false,
              );
            }
          }
        }

        final merged = byNorm.values.toList();
        final rowsForSupabase = <Map<String, dynamic>>[];
        final activeExtIds = <int>{};
        final activeNames = <String>{};

        for (final m in merged) {
          final preco = _initialPrice(m.posicao, m.apiExternalId);
          final emAlta = preco >= 14.0;
          activeExtIds.add(m.apiExternalId);
          activeNames.add(normalizeName(m.nome));

          rowsForSupabase.add({
            'api_external_id': m.apiExternalId,
            'nome': m.nome,
            'posicao': m.posicao.code,
            'club_id': clubDbId,
            'photo_url': m.photoUrl,
            'preco': preco,
            'status': 'provavel',
            'em_alta': emAlta,
            'ativo': true,
            'ultima_atualizacao': nowIso,
          });

          syncedPlayers.add(
            Player(
              id: 'api_player_${m.apiExternalId}',
              apiExternalId: m.apiExternalId,
              nome: m.nome,
              posicao: m.posicao,
              clubId: clubDbId,
              photoUrl: m.photoUrl,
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
                apiExternalId: m.apiExternalId,
                nome: m.nome,
                posicao: m.posicao.code,
                clube: spec.nome,
                photoUrl: m.photoUrl,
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
                  return !activeExtIds.contains(ext) &&
                      !activeNames.contains(norm);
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
        onProgress?.call(
          0.08 + (0.88 * ((i + 1) / officialClubs.length)),
          'Processando ${i + 1}/${officialClubs.length}: ${spec.nome} — ${merged.length} jogadores com fotos importados!',
        );

        if (i < officialClubs.length - 1) {
          if (provider == DataProviderType.apiFootball && cleanKey.isNotEmpty) {
            await Future<void>.delayed(_antiBlockDelay);
          } else {
            await Future<void>.delayed(const Duration(milliseconds: 1200));
          }
        }
      }

      await saveClubSyncTimestamps(syncTimestamps);
      onProgress?.call(
        1.0,
        'Concluído! ${syncedClubs.length} clubes e ${syncedPlayers.length} jogadores importados com sucesso.',
      );

      return SyncGauchaoResult(
        success: true,
        clubsCount: syncedClubs.length,
        playersCount: syncedPlayers.length,
        deactivatedCount: deactivatedCount,
        apiSeasonUsed: targetSeason,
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
        final withLeague =
            apiLeagueId != null ? '&league=$apiLeagueId&season=2026' : '';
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

    for (final k in const ['3', '123']) {
      try {
        final res = await http.get(
          Uri.parse(
            'https://www.thesportsdb.com/api/v1/json/$k/searchplayers.php?p=${Uri.encodeComponent(cleanQuery)}',
          ),
        );
        if (res.statusCode != 200 || !res.body.trimLeft().startsWith('{')) {
          continue;
        }
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final players = (decoded['player'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>()
            .where((p) => (p['strSport'] ?? 'Soccer') == 'Soccer')
            .take(12)
            .toList();
        if (players.isEmpty) continue;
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
      } catch (_) {}
    }

    return const [];
  }

  Future<List<Map<String, dynamic>>> _fetchSquadWithRetryOn429(
    String apiKey,
    int teamId, {
    required VoidCallback onRateLimitWait,
  }) async {
    for (int attempt = 1; attempt <= 2; attempt++) {
      try {
        return await _fetchSquadStrict(apiKey, teamId);
      } on _RateLimitException {
        if (attempt == 1) {
          onRateLimitWait();
          await Future<void>.delayed(_rateLimitWait);
          continue;
        }
        return const [];
      } catch (_) {
        return const [];
      }
    }
    return const [];
  }

  Future<List<Map<String, dynamic>>> _fetchSquadStrict(
    String apiKey,
    int teamId,
  ) async {
    final res = await http.get(
      Uri.parse('https://v3.football.api-sports.io/players/squads?team=$teamId'),
      headers: {'x-apisports-key': apiKey},
    );
    if (res.statusCode == 429) {
      throw const _RateLimitException('API-Football HTTP 429');
    }
    if (res.statusCode >= 400) return const [];
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final errors = decoded['errors'];
    if (errors is Map && errors.isNotEmpty) {
      final errText = jsonEncode(errors).toLowerCase();
      if (errText.contains('ratelimit') ||
          errText.contains('too many requests') ||
          errText.contains('minute')) {
        throw _RateLimitException(errText);
      }
      return const [];
    }
    final responseList = decoded['response'] as List<dynamic>? ?? const [];
    if (responseList.isEmpty) return const [];
    final block = responseList.first as Map<String, dynamic>;
    return (block['players'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
  }

  Future<List<Map<String, dynamic>>> _fetchTheSportsDbPlayers(
    String teamName, {
    String teamId = '',
  }) async {
    for (final key in const ['123', '3']) {
      try {
        if (teamId.isNotEmpty) {
          final lookupRes = await http.get(
            Uri.parse(
              'https://www.thesportsdb.com/api/v1/json/$key/lookup_all_players.php?id=$teamId',
            ),
          );
          if (lookupRes.statusCode == 200 &&
              lookupRes.body.trimLeft().startsWith('{')) {
            final lookupBody =
                jsonDecode(lookupRes.body) as Map<String, dynamic>;
            final list = lookupBody['player'] as List<dynamic>?;
            if (list != null && list.isNotEmpty) {
              return list.cast<Map<String, dynamic>>();
            }
          }
        }

        final res = await http.get(
          Uri.parse(
            'https://www.thesportsdb.com/api/v1/json/$key/searchplayers.php?t=${Uri.encodeComponent(teamName)}',
          ),
        );
        if (res.statusCode >= 400 || !res.body.trimLeft().startsWith('{')) {
          continue;
        }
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
        return PlayerPosition.zag;
      case 'lwb':
      case 'rwb':
      case 'left-back':
      case 'right-back':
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

class _TempMergedPlayer {
  _TempMergedPlayer({
    required this.apiExternalId,
    required this.nome,
    required this.posicao,
    required this.photoUrl,
    required this.hasCutout,
  });

  int apiExternalId;
  final String nome;
  final PlayerPosition posicao;
  String photoUrl;
  final bool hasCutout;
}
