enum LeagueType {
  geral('Geral'),
  privada('Privada'),
  patrocinada('Patrocinada');

  const LeagueType(this.label);
  final String label;
}

class LeagueStanding {
  const LeagueStanding({
    required this.position,
    required this.teamName,
    required this.managerName,
    required this.points,
    this.isCurrentUser = false,
  });

  final int position;
  final String teamName;
  final String managerName;
  final double points;
  final bool isCurrentUser;
}

class League {
  const League({
    required this.id,
    required this.nome,
    required this.tipo,
    required this.codigoConvite,
    required this.membersCount,
    required this.standings,
    this.competitionId = 'comp_gauchao_2027',
    this.patrocinadorNome,
    this.premioDescricao,
    this.joined = true,
  });

  final String id;
  final String nome;
  final LeagueType tipo;
  final String codigoConvite;
  final int membersCount;
  final List<LeagueStanding> standings;
  final String competitionId;
  final String? patrocinadorNome;
  final String? premioDescricao;
  final bool joined;

  League copyWith({bool? joined, int? membersCount}) {
    return League(
      id: id,
      nome: nome,
      tipo: tipo,
      codigoConvite: codigoConvite,
      membersCount: membersCount ?? this.membersCount,
      standings: standings,
      competitionId: competitionId,
      patrocinadorNome: patrocinadorNome,
      premioDescricao: premioDescricao,
      joined: joined ?? this.joined,
    );
  }
}
