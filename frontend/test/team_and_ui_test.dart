import 'package:craquefc/data/mock/app_defaults.dart';
import 'package:craquefc/data/models/club.dart';
import 'package:craquefc/data/models/formation.dart';
import 'package:craquefc/data/models/player.dart';
import 'package:craquefc/data/services/api_football_sync_service.dart';
import 'package:craquefc/data/services/supabase_service.dart';
import 'package:craquefc/main.dart';
import 'package:craquefc/providers/market_provider.dart';
import 'package:craquefc/providers/team_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeBackendService extends SupabaseBackendService {
  static const List<Club> _testClubs = [
    Club(
      id: 'gre',
      competitionId: 'comp_gauchao_2027',
      nome: 'Grêmio',
      sigla: 'GRE',
      corPrimaria: Color(0xFF1D4ED8),
      corSecundaria: Colors.white,
    ),
    Club(
      id: 'int',
      competitionId: 'comp_gauchao_2027',
      nome: 'Internacional',
      sigla: 'INT',
      corPrimaria: Color(0xFFDC2626),
      corSecundaria: Colors.white,
    ),
  ];

  static const List<Player> _testPlayers = [
    Player(
      id: 'gau_gol_1',
      apiExternalId: 10540,
      nome: 'Sergio Rochet',
      posicao: PlayerPosition.gol,
      clubId: 'int',
      photoUrl: 'https://media.api-sports.io/football/players/10540.png',
      preco: 11.40,
      mediaPontos: 7.10,
      ultimaPontuacao: 11.00,
      variacaoPreco: 1.25,
      status: PlayerStatus.provavel,
    ),
    Player(
      id: 'gau_mei_1',
      apiExternalId: 10188,
      nome: 'Alan Patrick',
      posicao: PlayerPosition.mei,
      clubId: 'int',
      photoUrl: 'https://media.api-sports.io/football/players/10188.png',
      preco: 16.90,
      mediaPontos: 9.45,
      ultimaPontuacao: 16.00,
      variacaoPreco: 2.15,
      status: PlayerStatus.provavel,
      emAlta: true,
    ),
    Player(
      id: 'gau_ata_1',
      apiExternalId: 2939,
      nome: 'Martin Braithwaite',
      posicao: PlayerPosition.ata,
      clubId: 'gre',
      photoUrl: 'https://media.api-sports.io/football/players/2939.png',
      preco: 16.50,
      mediaPontos: 9.20,
      ultimaPontuacao: 14.50,
      variacaoPreco: 2.00,
      status: PlayerStatus.provavel,
      emAlta: true,
    ),
  ];

  @override
  Future<CatalogPayload> fetchCatalog() async {
    return const CatalogPayload(
      clubs: _testClubs,
      players: _testPlayers,
    );
  }

  @override
  Future<SyncGauchaoResult> syncGauchao({
    int apiLeagueId = 477,
    int targetSeason = 2027,
    String competitionName = 'Gauchão 2027',
    String syncMethod = 'recent_fixtures',
    String provider = 'api_football',
  }) async {
    return const SyncGauchaoResult(
      success: false,
      error: 'API_FOOTBALL_KEY não configurada no backend/.env.',
    );
  }
}

void main() {
  group('TeamNotifier', () {
    const p1 = Player(
      id: 'p1',
      apiExternalId: 2939,
      nome: 'Martin Braithwaite',
      posicao: PlayerPosition.ata,
      clubId: 'gre',
      photoUrl: 'https://media.api-sports.io/football/players/2939.png',
      preco: 16.50,
      mediaPontos: 9.20,
      ultimaPontuacao: 14.50,
      variacaoPreco: 2.00,
      status: PlayerStatus.provavel,
    );
    const p2 = Player(
      id: 'p2',
      apiExternalId: 9975,
      nome: 'Rafael Borré',
      posicao: PlayerPosition.ata,
      clubId: 'int',
      photoUrl: 'https://media.api-sports.io/football/players/9975.png',
      preco: 15.60,
      mediaPontos: 8.65,
      ultimaPontuacao: 13.00,
      variacaoPreco: 1.50,
      status: PlayerStatus.provavel,
    );
    const p3 = Player(
      id: 'p3',
      apiExternalId: 10355,
      nome: 'Wesley Ribeiro',
      posicao: PlayerPosition.ata,
      clubId: 'int',
      photoUrl: 'https://media.api-sports.io/football/players/10355.png',
      preco: 12.10,
      mediaPontos: 7.25,
      ultimaPontuacao: 9.00,
      variacaoPreco: 0.85,
      status: PlayerStatus.provavel,
    );
    const p4 = Player(
      id: 'p4',
      apiExternalId: 6391,
      nome: 'Cristian Pavón',
      posicao: PlayerPosition.ata,
      clubId: 'gre',
      photoUrl: 'https://media.api-sports.io/football/players/6391.png',
      preco: 11.40,
      mediaPontos: 6.45,
      ultimaPontuacao: 7.50,
      variacaoPreco: 0.45,
      status: PlayerStatus.provavel,
    );
    const lat1 = Player(
      id: 'lat1',
      apiExternalId: 6280,
      nome: 'Alexandro Bernabei',
      posicao: PlayerPosition.lat,
      clubId: 'int',
      photoUrl: 'https://media.api-sports.io/football/players/6280.png',
      preco: 12.80,
      mediaPontos: 7.65,
      ultimaPontuacao: 12.50,
      variacaoPreco: 1.60,
      status: PlayerStatus.provavel,
    );

    test('buys up to 3 attackers in 4-3-3 and rejects the 4th', () {
      final notifier = TeamNotifier();
      expect(notifier.buyPlayer(p1).success, isTrue);
      expect(notifier.buyPlayer(p2).success, isTrue);
      expect(notifier.buyPlayer(p3).success, isTrue);
      expect(notifier.buyPlayer(p4).success, isFalse);
    });

    test('switching from 4-3-3 to 3-5-2 refunds lateral players', () {
      final notifier = TeamNotifier();
      notifier.buyPlayer(lat1);
      final cashBefore = notifier.state.cashBalance;
      final res = notifier.setFormation(TacticalFormation.f352);

      expect(res.success, isTrue);
      expect(notifier.state.formation, TacticalFormation.f352);
      expect(notifier.state.cashBalance, greaterThan(cashBefore));
    });

    test('live score applies 2x captain multiplier and tactical boost bonus', () {
      final notifier = TeamNotifier();
      notifier.buyPlayer(
        const Player(
          id: 'gau_ata_1',
          apiExternalId: 2939,
          nome: 'Martin Braithwaite',
          posicao: PlayerPosition.ata,
          clubId: 'gre',
          photoUrl: 'https://media.api-sports.io/football/players/2939.png',
          preco: 16.50,
          mediaPontos: 9.20,
          ultimaPontuacao: 14.50,
          variacaoPreco: 2.00,
          status: PlayerStatus.provavel,
        ),
      );
      final summary = notifier.state.computeLiveScore(
        AppDefaults.initialLiveStats,
      );
      expect(notifier.state.captainMultiplier, 2.0);
      expect(summary.boostBonusTotal, greaterThan(0.0));
      expect(
        summary.grandTotal,
        summary.baseAndCaptainTotal + summary.boostBonusTotal,
      );
    });
  });

  testWidgets('PlayersCatalog loads from backend service and renders all 4 tabs + Reload button', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseServiceProvider.overrideWithValue(_FakeBackendService()),
        ],
        child: const CraqueFcApp(),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField).at(0), 'gabriel@craquefc.app');
    await tester.enterText(find.byType(TextField).at(1), '123456');
    await tester.tap(find.text('Entrar no Campo'));
    await tester.pumpAndSettle();

    expect(find.text('🏆 Gauchão 2027 (Teste)'), findsOneWidget);
    expect(find.text('4-3-3'), findsOneWidget);

    await tester.tap(find.text('Mercado'));
    await tester.pumpAndSettle();
    expect(find.text('Recarregar Jogadores'), findsOneWidget);
    expect(find.text('Alan Patrick'), findsOneWidget);

    await tester.tap(find.text('Ao Vivo'));
    await tester.pumpAndSettle();
    expect(find.text('Simular Scout'), findsOneWidget);

    await tester.tap(find.text('Ligas'));
    await tester.pumpAndSettle();
    expect(find.text('Ligas Patrocinadas'), findsOneWidget);
  });

  testWidgets('Editor access triggers Sincronizar Gauchão 2027 and displays API key error', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supabaseServiceProvider.overrideWithValue(_FakeBackendService()),
        ],
        child: const CraqueFcApp(),
      ),
    );
    await tester.pump();

    await tester.scrollUntilVisible(
      find.text('Entrar como Editor'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Entrar como Editor'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '2026');
    await tester.tap(find.text('Entrar no Painel'));
    await tester.pumpAndSettle();

    expect(find.text('Painel do Editor'), findsOneWidget);
    expect(find.text('Publicação & Site Online'), findsOneWidget);
    expect(find.text('Sincronizar Fotos e Elencos Agora'), findsOneWidget);
    expect(find.text('Abrir Site Online'), findsOneWidget);
    expect(
      find.text('Atletas com foto real carregada: 3 de 3'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Sincronizar Gauchão 2027'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sincronizar Gauchão 2027'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Falha na Sincronização'));
    expect(find.text('Falha na Sincronização'), findsOneWidget);

    expect(find.text('Método de Busca de Elenco'), findsOneWidget);
    await tester.ensureVisible(
      find.text('Limpar Jogadores Desatualizados do Clube'),
    );
    expect(
      find.text('Limpar Jogadores Desatualizados do Clube'),
      findsOneWidget,
    );
    expect(find.text('Gerenciar Elenco do Clube'), findsOneWidget);
  });

  test('Player transferido or ativo=false is hidden from filteredPlayersProvider', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    const activePlayer = Player(
      id: 'active_1',
      nome: 'Ativo Real',
      posicao: PlayerPosition.ata,
      clubId: 'gre',
      photoUrl: 'https://thumb.wikimedia.org/active.jpg',
      preco: 10.0,
      mediaPontos: 7.0,
      ultimaPontuacao: 7.0,
      variacaoPreco: 0.5,
      status: PlayerStatus.provavel,
      ativo: true,
    );
    const transferredPlayer = Player(
      id: 'old_1',
      nome: 'Ex Jogador Transferido',
      posicao: PlayerPosition.ata,
      clubId: 'gre',
      photoUrl: 'https://thumb.wikimedia.org/old.jpg',
      preco: 10.0,
      mediaPontos: 9.0,
      ultimaPontuacao: 9.0,
      variacaoPreco: 0.0,
      status: PlayerStatus.transferido,
      ativo: false,
    );

    container.read(playersCatalogProvider.notifier).setDirectSyncedPlayers([
      activePlayer,
      transferredPlayer,
    ]);

    final visible = container.read(filteredPlayersProvider);
    expect(visible.any((p) => p.id == 'active_1'), isTrue);
    expect(visible.any((p) => p.id == 'old_1'), isFalse);
  });

  test('SupabaseBackendService fetchCatalog falls back cleanly to Gauchao 2027 catalog without error', () async {
    final service = SupabaseBackendService();
    final catalog = await service.fetchCatalog();
    expect(catalog.errorMessage, isNull);
    expect(catalog.clubs, isNotEmpty);
    expect(catalog.players, isNotEmpty);
    expect(
      catalog.clubs.every((c) => (c.logoUrl ?? '').startsWith('https://')),
      isTrue,
    );
    expect(
      catalog.players.every((p) => p.photoUrl.startsWith('https://')),
      isTrue,
    );
  });

  test('Official club registry guarantees all 12 Gauchao 2027 and 20 Serie A clubs', () {
    expect(ApiFootballSyncService.gauchao2027Clubs.length, 12);
    expect(
      ApiFootballSyncService.gauchao2027Clubs.map((c) => c.apiFootballId).toList(),
      [130, 119, 152, 1205, 1216, 143, 10018, 1213, 19788, 7848, 1209, 1214],
    );
    expect(ApiFootballSyncService.brasileiraoSerieAClubs.length, 20);
  });
}
