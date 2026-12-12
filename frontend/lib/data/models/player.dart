enum PlayerPosition {
  gol('GOL', 'Goleiro'),
  lat('LAT', 'Lateral'),
  zag('ZAG', 'Zagueiro'),
  mei('MEI', 'Meia'),
  ata('ATA', 'Atacante'),
  tec('TEC', 'Técnico');

  const PlayerPosition(this.code, this.label);
  final String code;
  final String label;
}

enum PlayerStatus {
  provavel('Provável'),
  duvida('Dúvida'),
  suspenso('Suspenso'),
  machucado('Machucado'),
  transferido('Transferido');

  const PlayerStatus(this.label);
  final String label;
}

class Player {
  const Player({
    required this.id,
    this.apiExternalId,
    required this.nome,
    required this.posicao,
    required this.clubId,
    required this.photoUrl,
    required this.preco,
    required this.mediaPontos,
    required this.ultimaPontuacao,
    required this.variacaoPreco,
    required this.status,
    this.emAlta = false,
    this.ativo = true,
    this.ultimaAtualizacao,
  });

  final String id;
  final int? apiExternalId;
  final String nome;
  final PlayerPosition posicao;
  final String clubId;
  final String photoUrl;
  final double preco;
  final double mediaPontos;
  final double ultimaPontuacao;
  final double variacaoPreco;
  final PlayerStatus status;
  final bool emAlta;
  final bool ativo;
  final DateTime? ultimaAtualizacao;

  int? get resolvedApiPlayerId {
    if (apiExternalId != null) return apiExternalId;
    final match = RegExp(r'/players/(\d+)\.png').firstMatch(photoUrl);
    return match != null ? int.tryParse(match.group(1)!) : null;
  }

  String get initials {
    final parts = nome.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String get shortName {
    final parts = nome.trim().split(RegExp(r'\s+'));
    return parts.first;
  }

  Player copyWith({
    PlayerStatus? status,
    bool? emAlta,
    bool? ativo,
    DateTime? ultimaAtualizacao,
    String? clubId,
    String? photoUrl,
    double? preco,
    double? mediaPontos,
    double? ultimaPontuacao,
  }) {
    return Player(
      id: id,
      apiExternalId: apiExternalId,
      nome: nome,
      posicao: posicao,
      clubId: clubId ?? this.clubId,
      photoUrl: photoUrl ?? this.photoUrl,
      preco: preco ?? this.preco,
      mediaPontos: mediaPontos ?? this.mediaPontos,
      ultimaPontuacao: ultimaPontuacao ?? this.ultimaPontuacao,
      variacaoPreco: variacaoPreco,
      status: status ?? this.status,
      emAlta: emAlta ?? this.emAlta,
      ativo: ativo ?? this.ativo,
      ultimaAtualizacao: ultimaAtualizacao ?? this.ultimaAtualizacao,
    );
  }
}
