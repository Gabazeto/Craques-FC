import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../mock/app_defaults.dart';
import '../models/club.dart';
import '../models/competition.dart';
import '../models/league.dart';
import '../models/player.dart';
import '../models/scout.dart';
import '../models/sponsor.dart';

class CatalogPayload {
  const CatalogPayload({
    required this.clubs,
    required this.players,
    this.errorMessage,
  });

  final List<Club> clubs;
  final List<Player> players;
  final String? errorMessage;
}

class SyncSamplePlayer {
  const SyncSamplePlayer({
    required this.apiExternalId,
    required this.nome,
    required this.posicao,
    required this.clube,
    required this.photoUrl,
  });

  final int apiExternalId;
  final String nome;
  final String posicao;
  final String clube;
  final String photoUrl;
}

class SyncGauchaoResult {
  const SyncGauchaoResult({
    required this.success,
    this.error,
    this.clubsCount = 0,
    this.playersCount = 0,
    this.deactivatedCount = 0,
    this.apiSeasonUsed,
    this.samplePlayers = const [],
    this.syncedClubs = const [],
    this.syncedPlayers = const [],
  });

  final bool success;
  final String? error;
  final int clubsCount;
  final int playersCount;
  final int deactivatedCount;
  final int? apiSeasonUsed;
  final List<SyncSamplePlayer> samplePlayers;
  final List<Club> syncedClubs;
  final List<Player> syncedPlayers;
}

/// Serviço de integração com Supabase (`supabase_flutter`) e API Backend (`localhost:3000`).
class SupabaseBackendService {
  static const String _envUrl =
      String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const String _envAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');
  static const String backendBaseUrl = String.fromEnvironment(
    'BACKEND_URL',
    defaultValue: 'http://localhost:3000',
  );

  static bool _initialized = false;

  static bool get isReady => _initialized;

  bool get isConfigured => _initialized;

  static SupabaseClient? get _client =>
      _initialized ? Supabase.instance.client : null;

  static Future<void> initializeIfConfigured() async {
    if (_initialized) return;

    String url = _envUrl;
    String anonKey = _envAnonKey;

    if (url.isEmpty || anonKey.isEmpty) {
      final parsed = await _tryReadDotEnvAsset();
      url = url.isEmpty ? (parsed['SUPABASE_URL'] ?? '') : url;
      anonKey = anonKey.isEmpty ? (parsed['SUPABASE_ANON_KEY'] ?? '') : anonKey;
    }

    final isPlaceholder = url.contains('your-project-ref') ||
        anonKey.contains('your-supabase-anon-key');

    if (url.isEmpty || anonKey.isEmpty || isPlaceholder) {
      _initialized = false;
      return;
    }

    try {
      await Supabase.initialize(url: url, publishableKey: anonKey);
      _initialized = true;
    } catch (_) {
      _initialized = false;
    }
  }

  static Future<Map<String, String>> _tryReadDotEnvAsset() async {
    try {
      final raw = await rootBundle.loadString('.env');
      final map = <String, String>{};
      for (final line in raw.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
        final idx = trimmed.indexOf('=');
        if (idx <= 0) continue;
        map[trimmed.substring(0, idx).trim()] = trimmed.substring(idx + 1).trim();
      }
      return map;
    } catch (_) {
      return const {};
    }
  }

  /// Carrega clubes e jogadores diretamente do Supabase (`SELECT *, clubs(nome, sigla)`)
  /// ou da rota `GET /api/players` no backend (`localhost:3000`).
  Future<CatalogPayload> fetchCatalog() async {
    final client = _client;
    if (client != null) {
      try {
        final clubRows = await client.from('clubs').select().order('nome');
        final playerRows = await client
            .from('players')
            .select('*, clubs(id, nome, sigla, logo_url, competition_id)')
            .eq('ativo', true)
            .order('media_pontos', ascending: false);

        if (playerRows.isNotEmpty) {
          return CatalogPayload(
            clubs: clubRows.map(_mapClubRow).toList(),
            players: playerRows
                .map(_mapPlayerRow)
                .where((p) => p.ativo && p.status != PlayerStatus.transferido)
                .toList(),
          );
        }
      } catch (e) {
        return CatalogPayload(
          clubs: const [],
          players: const [],
          errorMessage: 'Erro ao buscar jogadores do Supabase: $e',
        );
      }
    }

    // Busca diretamente da rota GET /api/players quando em preview local (`localhost`)
    final host = Uri.base.host.toLowerCase();
    final isLocalHost = host.isEmpty || host == 'localhost' || host == '127.0.0.1';
    if (!isLocalHost) {
      return const CatalogPayload(
        clubs: AppDefaults.clubs,
        players: AppDefaults.players,
      );
    }

    try {
      final response = await http
          .get(Uri.parse('$backendBaseUrl/api/players'))
          .timeout(const Duration(seconds: 3));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final clubList = (decoded['clubs'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();
        final playerList = (decoded['players'] as List<dynamic>? ?? const [])
            .cast<Map<String, dynamic>>();

        if (playerList.isNotEmpty) {
          return CatalogPayload(
            clubs: clubList.map(_mapClubRow).toList(),
            players: playerList.map(_mapPlayerRow).toList(),
          );
        }
      }
    } catch (_) {}

    return const CatalogPayload(
      clubs: AppDefaults.clubs,
      players: AppDefaults.players,
    );
  }

  /// Chama `POST /api/sync-gauchao` (ou `/api/sync`) e retorna resultado detalhado.
  Future<SyncGauchaoResult> syncGauchao({
    int apiLeagueId = 477,
    int targetSeason = 2027,
    String competitionName = 'Gauchão 2027',
    String syncMethod = 'recent_fixtures',
    String provider = 'api_football',
  }) async {
    final endpoint = apiLeagueId == 477
        ? '$backendBaseUrl/api/sync-gauchao'
        : '$backendBaseUrl/api/sync';

    try {
      final response = await http
          .post(
            Uri.parse(endpoint),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'apiLeagueId': apiLeagueId,
              'targetSeason': targetSeason,
              'competitionName': competitionName,
              'syncMethod': syncMethod,
              'provider': provider,
            }),
          )
          .timeout(const Duration(seconds: 45));

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final success = decoded['success'] == true;
      if (!success) {
        return SyncGauchaoResult(
          success: false,
          error: (decoded['error'] ?? 'Falha desconhecida na sincronização.')
              .toString(),
        );
      }

      final rawSamples =
          (decoded['samplePlayers'] as List<dynamic>? ?? const [])
              .cast<Map<String, dynamic>>();
      final samples = rawSamples.map((s) {
        return SyncSamplePlayer(
          apiExternalId: (s['api_external_id'] as num?)?.toInt() ?? 0,
          nome: (s['nome'] ?? '').toString(),
          posicao: (s['posicao'] ?? '').toString(),
          clube: (s['clube'] ?? '').toString(),
          photoUrl: (s['photo_url'] ?? '').toString(),
        );
      }).toList();

      return SyncGauchaoResult(
        success: true,
        clubsCount: (decoded['clubsCount'] as num?)?.toInt() ?? 0,
        playersCount: (decoded['playersCount'] as num?)?.toInt() ?? 0,
        deactivatedCount:
            (decoded['deactivatedCount'] as num?)?.toInt() ?? 0,
        apiSeasonUsed: (decoded['apiSeasonUsed'] as num?)?.toInt(),
        samplePlayers: samples,
      );
    } catch (e) {
      return SyncGauchaoResult(
        success: false,
        error:
            'Erro ao conectar ao servidor backend ($backendBaseUrl): $e',
      );
    }
  }

  Future<List<Competition>> fetchCompetitions() async {
    final client = _client;
    if (client == null) return AppDefaults.competitions;

    try {
      final rows = await client
          .from('competitions')
          .select()
          .order('temporada', ascending: false);
      if (rows.isEmpty) return AppDefaults.competitions;
      return rows.map((row) {
        return Competition(
          id: row['id'].toString(),
          apiLeagueId: (row['api_league_id'] as num?)?.toInt() ?? 477,
          nome: (row['nome'] ?? '') as String,
          temporada: (row['temporada'] as num?)?.toInt() ?? 2027,
          ativo: (row['ativo'] as bool?) ?? true,
          emTeste: (row['em_teste'] as bool?) ?? false,
        );
      }).toList();
    } catch (_) {
      return AppDefaults.competitions;
    }
  }

  Future<void> setCompetitionActive({
    required String competitionId,
    required bool ativo,
  }) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return;
    try {
      await client
          .from('competitions')
          .update({'ativo': ativo})
          .eq('id', competitionId);
    } catch (_) {}
  }

  Future<List<Sponsor>> fetchActiveSponsors() async {
    final client = _client;
    if (client == null) return AppDefaults.sponsors;

    try {
      final rows = await client.from('sponsors').select().eq('ativo', true);
      if (rows.isEmpty) return AppDefaults.sponsors;

      return rows.map((row) {
        return Sponsor(
          id: row['id'].toString(),
          nome: (row['nome'] ?? '') as String,
          bannerUrl: (row['banner_url'] ?? '') as String,
          linkDestino: (row['link_destino'] ?? '') as String,
          localExibicao: SponsorPlacement.fromDb(
            (row['local_exibicao'] ?? 'campo_topo') as String,
          ),
          ativo: (row['ativo'] as bool?) ?? true,
        );
      }).toList();
    } catch (_) {
      return AppDefaults.sponsors;
    }
  }

  Future<List<League>> fetchLeagues() async {
    final client = _client;
    if (client == null) return AppDefaults.leagues;

    try {
      final rows = await client.from('leagues').select();
      if (rows.isEmpty) return AppDefaults.leagues;

      return rows.map((row) {
        final rawType = (row['tipo'] ?? 'privada').toString();
        final tipo = LeagueType.values.firstWhere(
          (e) => e.name == rawType,
          orElse: () => LeagueType.privada,
        );

        return League(
          id: row['id'].toString(),
          competitionId:
              (row['competition_id'] ?? AppDefaults.defaultCompetitionId)
                  .toString(),
          nome: (row['nome'] ?? '') as String,
          tipo: tipo,
          codigoConvite: (row['codigo_convite'] ?? '') as String,
          membersCount: tipo == LeagueType.patrocinada ? 12500 : 1,
          patrocinadorNome: row['patrocinador_nome'] as String?,
          premioDescricao: row['premiacao_texto'] as String?,
          joined: tipo != LeagueType.patrocinada,
          standings: const [
            LeagueStanding(
              position: 1,
              teamName: 'Esquadrão Azul',
              managerName: 'Você (CraqueFC)',
              points: 98.60,
              isCurrentUser: true,
            ),
          ],
        );
      }).toList();
    } catch (_) {
      return AppDefaults.leagues;
    }
  }

  Future<void> persistPrivateLeague({
    required String nome,
    required String codigoConvite,
  }) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return;

    try {
      await client.from('leagues').insert({
        'nome': nome,
        'tipo': 'privada',
        'codigo_convite': codigoConvite,
      });
    } catch (_) {}
  }

  Future<void> upsertSponsor(Sponsor sponsor) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return;

    try {
      await client.from('sponsors').upsert({
        'id': sponsor.id,
        'nome': sponsor.nome,
        'banner_url': sponsor.bannerUrl,
        'link_destino': sponsor.linkDestino,
        'local_exibicao': sponsor.localExibicao.dbValue,
        'ativo': sponsor.ativo,
      });
    } catch (_) {}
  }

  Future<void> updatePlayerStatus({
    required String playerId,
    required PlayerStatus status,
    required bool emAlta,
    bool? ativo,
  }) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return;

    try {
      await client.from('players').update({
        'status': status.name,
        'em_alta': emAlta,
        if (ativo != null) 'ativo': ativo,
        'ultima_atualizacao': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', playerId);
    } catch (_) {}
  }

  Future<void> markPlayersInactive(List<String> playerIds) async {
    final client = _client;
    if (client == null ||
        client.auth.currentUser == null ||
        playerIds.isEmpty) {
      return;
    }

    try {
      await client.from('players').update({
        'ativo': false,
        'status': 'transferido',
        'ultima_atualizacao': DateTime.now().toUtc().toIso8601String(),
      }).inFilter('id', playerIds);
    } catch (_) {}
  }

  Future<void> upsertManualPlayer(Player player) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return;

    try {
      await client.from('players').upsert(
        {
          if (player.apiExternalId != null)
            'api_external_id': player.apiExternalId,
          'nome': player.nome,
          'posicao': player.posicao.code,
          'club_id': player.clubId,
          'photo_url': player.photoUrl,
          'preco': player.preco,
          'media_pontos': player.mediaPontos,
          'ultima_pontuacao': player.ultimaPontuacao,
          'status': player.status.name,
          'em_alta': player.emAlta,
          'ativo': true,
          'ultima_atualizacao': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: player.apiExternalId != null ? 'api_external_id' : 'id',
      );
    } catch (_) {}
  }

  Future<void> updateRoundStatus({
    required int roundNumber,
    required String status,
  }) async {
    final client = _client;
    if (client == null || client.auth.currentUser == null) return;

    try {
      await client
          .from('rounds')
          .update({'status': status})
          .eq('numero', roundNumber);
    } catch (_) {}
  }

  RealtimeChannel? subscribeToRoundStats({
    required void Function(String playerId, LivePlayerMatchStats updated)
        onStatsUpdate,
  }) {
    final client = _client;
    if (client == null) return null;

    final channel = client.channel('public:player_round_stats');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'player_round_stats',
          callback: (payload) {
            final record = payload.newRecord;
            final playerId = record['player_id']?.toString();
            if (playerId == null || playerId.isEmpty) return;

            final scouts = <ScoutEvent>[];
            void addScout(String col, String code, String label, double pts) {
              final qty = (record[col] as num?)?.toInt() ?? 0;
              if (qty > 0) {
                scouts.add(ScoutEvent(
                  code: code,
                  label: label,
                  quantity: qty,
                  unitPoints: pts,
                ));
              }
            }

            addScout('gols', 'G', 'Gol', 8.0);
            addScout('assistencias', 'A', 'Assistência', 5.0);
            addScout('desarmes', 'DS', 'Desarme', 1.5);
            addScout('defesas_dificeis', 'DE', 'Defesa Difícil', 3.0);
            addScout('saldo_gols', 'SG', 'Saldo de Gols', 5.0);
            addScout('cartao_amarelo', 'CA', 'Cartão Amarelo', -1.0);
            addScout('cartao_vermelho', 'CV', 'Cartão Vermelho', -3.0);
            addScout('gols_sofridos', 'GS', 'Gol Sofrido', -1.0);

            onStatsUpdate(
              playerId,
              LivePlayerMatchStats(
                playerId: playerId,
                matchLabel: 'AO VIVO (Realtime)',
                matchMinute: 'Em andamento',
                isLive: true,
                scouts: scouts,
              ),
            );
          },
        )
        .subscribe();

    return channel;
  }

  static Club _mapClubRow(Map<String, dynamic> row) {
    Color parseHex(String? hex, Color fallback) {
      if (hex == null || hex.length != 7 || !hex.startsWith('#')) {
        return fallback;
      }
      final val = int.tryParse(hex.substring(1), radix: 16);
      return val == null ? fallback : Color(0xFF000000 | val);
    }

    return Club(
      id: row['id'].toString(),
      competitionId:
          (row['competition_id'] ?? AppDefaults.defaultCompetitionId).toString(),
      nome: (row['nome'] ?? '') as String,
      sigla: (row['sigla'] ?? '') as String,
      corPrimaria:
          parseHex(row['cor_primaria'] as String?, const Color(0xFF1D4ED8)),
      corSecundaria: parseHex(row['cor_secundaria'] as String?, Colors.white),
      logoUrl: row['logo_url'] as String?,
    );
  }

  static Player _mapPlayerRow(Map<String, dynamic> row) {
    final posCode = (row['posicao'] ?? 'MEI').toString();
    final statusRaw = (row['status'] ?? 'provavel').toString();
    final rawClubId =
        row['club_id'] ?? (row['clubs'] as Map<String, dynamic>?)?['id'] ?? '';

    return Player(
      id: row['id'].toString(),
      apiExternalId: (row['api_external_id'] as num?)?.toInt(),
      nome: (row['nome'] ?? '') as String,
      posicao: PlayerPosition.values.firstWhere(
        (e) => e.code == posCode,
        orElse: () => PlayerPosition.mei,
      ),
      clubId: rawClubId.toString(),
      photoUrl: (row['photo_url'] ?? '') as String,
      preco: (row['preco'] as num?)?.toDouble() ?? 5.0,
      mediaPontos: (row['media_pontos'] as num?)?.toDouble() ?? 0.0,
      ultimaPontuacao: (row['ultima_pontuacao'] as num?)?.toDouble() ?? 0.0,
      variacaoPreco: (row['variacao_preco'] as num?)?.toDouble() ?? 0.0,
      emAlta: (row['em_alta'] as bool?) ?? false,
      ativo: (row['ativo'] as bool?) ?? true,
      ultimaAtualizacao: DateTime.tryParse(
        (row['ultima_atualizacao'] ?? '').toString(),
      ),
      status: PlayerStatus.values.firstWhere(
        (e) => e.name == statusRaw,
        orElse: () => PlayerStatus.provavel,
      ),
    );
  }
}
