import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models/player.dart';

/// Índices das 4 abas principais do CraqueFC.
enum AppTab {
  lineup(0, 'Meu Time'),
  market(1, 'Mercado'),
  liveScores(2, 'Ao Vivo'),
  leagues(3, 'Ligas');

  const AppTab(this.indexValue, this.label);
  final int indexValue;
  final String label;
}

final activeTabProvider = StateProvider<AppTab>((ref) => AppTab.lineup);

/// Filtro de posição pré-selecionado quando o usuário toca em um slot vazio (+) no campo.
final marketPositionFilterProvider = StateProvider<PlayerPosition?>((ref) => null);
