class Competition {
  const Competition({
    required this.id,
    required this.apiLeagueId,
    required this.nome,
    required this.temporada,
    this.ativo = true,
    this.emTeste = false,
  });

  final String id;
  final int apiLeagueId;
  final String nome;
  final int temporada;
  final bool ativo;
  final bool emTeste;

  String get displayLabel => emTeste ? '$nome (Teste)' : nome;

  Competition copyWith({
    String? nome,
    int? temporada,
    bool? ativo,
    bool? emTeste,
  }) {
    return Competition(
      id: id,
      apiLeagueId: apiLeagueId,
      nome: nome ?? this.nome,
      temporada: temporada ?? this.temporada,
      ativo: ativo ?? this.ativo,
      emTeste: emTeste ?? this.emTeste,
    );
  }
}
