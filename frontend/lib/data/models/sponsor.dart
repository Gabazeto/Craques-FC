enum SponsorPlacement {
  campoTopo('campo_topo', 'Topo do Campo'),
  campoBase('campo_base', 'Base do Campo'),
  boost('boost', 'Boost Tático'),
  liga('liga', 'Ligas Patrocinadas');

  const SponsorPlacement(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static SponsorPlacement fromDb(String raw) {
    return SponsorPlacement.values.firstWhere(
      (e) => e.dbValue == raw,
      orElse: () => SponsorPlacement.campoTopo,
    );
  }
}

class Sponsor {
  const Sponsor({
    required this.id,
    required this.nome,
    required this.bannerUrl,
    required this.linkDestino,
    required this.localExibicao,
    this.ativo = true,
    this.tagline,
  });

  final String id;
  final String nome;
  final String bannerUrl;
  final String linkDestino;
  final SponsorPlacement localExibicao;
  final bool ativo;
  final String? tagline;

  Sponsor copyWith({
    String? nome,
    String? bannerUrl,
    String? linkDestino,
    SponsorPlacement? localExibicao,
    bool? ativo,
    String? tagline,
  }) {
    return Sponsor(
      id: id,
      nome: nome ?? this.nome,
      bannerUrl: bannerUrl ?? this.bannerUrl,
      linkDestino: linkDestino ?? this.linkDestino,
      localExibicao: localExibicao ?? this.localExibicao,
      ativo: ativo ?? this.ativo,
      tagline: tagline ?? this.tagline,
    );
  }
}
