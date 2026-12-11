import '../models/competition.dart';
import '../models/league.dart';
import '../models/scout.dart';
import '../models/sponsor.dart';
import '../models/tactical_boost.dart';

/// Configurações padrão de campeonatos, patrocinadores, boosts e ligas quando o Supabase não está configurado.
/// Obs.: Jogadores e clubes NÃO são mais mockados aqui — são sempre carregados do Supabase ou de `GET /api/players`.
abstract final class AppDefaults {
  static const String defaultCompetitionId = 'comp_gauchao_2027';

  static const List<Competition> competitions = [
    Competition(
      id: 'comp_gauchao_2027',
      apiLeagueId: 477,
      nome: 'Gauchão 2027',
      temporada: 2027,
      ativo: true,
      emTeste: true,
    ),
    Competition(
      id: 'comp_brasileirao_2026',
      apiLeagueId: 71,
      nome: 'Brasileirão Série A',
      temporada: 2026,
      ativo: true,
      emTeste: false,
    ),
  ];

  static const List<Sponsor> sponsors = [
    Sponsor(
      id: 'sp_top',
      nome: 'Patrocinador Master • Gauchão 2027',
      bannerUrl: 'https://cdn.craquefc.app/sponsors/campo-topo.png',
      linkDestino: 'https://craquefc.app/patrocinador-master',
      localExibicao: SponsorPlacement.campoTopo,
      tagline: 'PATROCINADOR MASTER • GAUCHÃO 2027',
    ),
    Sponsor(
      id: 'sp_bottom',
      nome: 'Arena Prime Bank • Conta Oficial',
      bannerUrl: 'https://cdn.craquefc.app/sponsors/campo-base.png',
      linkDestino: 'https://craquefc.app/arena-prime',
      localExibicao: SponsorPlacement.campoBase,
      tagline: 'ARENA PRIME BANK • CONTA DIGITAL OFICIAL',
    ),
    Sponsor(
      id: 'sp_boost',
      nome: 'TurboBolt Energy',
      bannerUrl: 'https://cdn.craquefc.app/sponsors/boost.png',
      linkDestino: 'https://craquefc.app/turbobolt',
      localExibicao: SponsorPlacement.boost,
      tagline: 'POWERED BY TURBOBOLT',
    ),
    Sponsor(
      id: 'sp_liga',
      nome: 'BetMaster Pro',
      bannerUrl: 'https://cdn.craquefc.app/sponsors/liga.png',
      linkDestino: 'https://craquefc.app/betmaster',
      localExibicao: SponsorPlacement.liga,
      tagline: 'COPA OFICIAL PREMIADA',
    ),
  ];

  static const List<TacticalBoost> tacticalBoosts = [
    TacticalBoost(
      id: 'boost_muralha',
      type: TacticalBoostType.muralhaDefensiva,
      title: 'Muralha Defensiva',
      subtitle: '+3.0 pts por SG da defesa',
      bonusRule: 'Aplica +3.0 pts para cada GOL/LAT/ZAG com Saldo de Gols',
      sponsorName: 'TurboBolt Energy',
    ),
    TacticalBoost(
      id: 'boost_ataque',
      type: TacticalBoostType.ataqueTotal,
      title: 'Ataque Total',
      subtitle: '+2.0 pts extras por gol',
      bonusRule: 'Soma +2.0 pts para cada gol marcado pelos seus titulares',
      sponsorName: 'BetMaster Pro',
    ),
    TacticalBoost(
      id: 'boost_bola_parada',
      type: TacticalBoostType.bolaParada,
      title: 'Bola Parada',
      subtitle: '+1.5 pts por assistência',
      bonusRule: 'Bônus de +1.5 pts a cada assistência registrada na rodada',
      isVipOnly: true,
    ),
  ];

  static const Map<String, LivePlayerMatchStats> initialLiveStats = {
    'gau_gol_1': LivePlayerMatchStats(
      playerId: 'gau_gol_1',
      matchLabel: 'INT 2 x 0 JUV',
      matchMinute: '78\' 2ºT',
      isLive: true,
      scouts: [
        ScoutEvent(code: 'SG', label: 'Saldo de Gols', quantity: 1, unitPoints: 5.0),
        ScoutEvent(code: 'DE', label: 'Defesa Difícil', quantity: 2, unitPoints: 3.0),
      ],
    ),
    'gau_mei_1': LivePlayerMatchStats(
      playerId: 'gau_mei_1',
      matchLabel: 'INT 2 x 0 JUV',
      matchMinute: '78\' 2ºT',
      isLive: true,
      scouts: [
        ScoutEvent(code: 'G', label: 'Gol', quantity: 1, unitPoints: 8.0),
        ScoutEvent(code: 'A', label: 'Assistência', quantity: 1, unitPoints: 5.0),
      ],
    ),
    'gau_ata_1': LivePlayerMatchStats(
      playerId: 'gau_ata_1',
      matchLabel: 'GRE 3 x 1 CAX',
      matchMinute: '82\' 2ºT',
      isLive: true,
      scouts: [
        ScoutEvent(code: 'G', label: 'Gol', quantity: 2, unitPoints: 8.0),
        ScoutEvent(code: 'CA', label: 'Cartão Amarelo', quantity: 1, unitPoints: -1.0),
      ],
    ),
  };

  static const List<League> leagues = [
    League(
      id: 'lig_pat_1',
      competitionId: 'comp_gauchao_2027',
      nome: 'Copa Gauchão BetMaster 2027',
      tipo: LeagueType.patrocinada,
      codigoConvite: 'GAUCHAO27',
      membersCount: 48210,
      patrocinadorNome: 'BetMaster Pro',
      premioDescricao: 'R\$ 50.000 em prêmios + Camisa Oficial Autografada',
      joined: true,
      standings: [
        LeagueStanding(position: 1, teamName: 'Fúria Pampa FC', managerName: 'Lucas M.', points: 112.40),
        LeagueStanding(position: 2, teamName: 'Grenal Tático', managerName: 'Rafael S.', points: 106.85),
        LeagueStanding(position: 3, teamName: 'Esquadrão Azul', managerName: 'Você (CraqueFC)', points: 98.60, isCurrentUser: true),
        LeagueStanding(position: 4, teamName: 'Serra Gaúcha FC', managerName: 'Bruno T.', points: 94.15),
      ],
    ),
    League(
      id: 'lig_pat_2',
      competitionId: 'comp_gauchao_2027',
      nome: 'Desafio TurboBolt Energy',
      tipo: LeagueType.patrocinada,
      codigoConvite: 'TURBOBOLT',
      membersCount: 19540,
      patrocinadorNome: 'TurboBolt Energy',
      premioDescricao: 'Kit Gamer + 1 Ano de Assinatura CraqueFC VIP',
      joined: false,
      standings: [
        LeagueStanding(position: 1, teamName: 'Volt Strike FC', managerName: 'Camila R.', points: 109.10),
        LeagueStanding(position: 2, teamName: 'Golaço Real', managerName: 'Pedro H.', points: 101.70),
        LeagueStanding(position: 3, teamName: 'Tropa do Scout', managerName: 'Thiago N.', points: 97.30),
      ],
    ),
    League(
      id: 'lig_priv_1',
      competitionId: 'comp_gauchao_2027',
      nome: 'Amigos da Pelada de Quarta',
      tipo: LeagueType.privada,
      codigoConvite: 'PELADA-9842',
      membersCount: 14,
      joined: true,
      standings: [
        LeagueStanding(position: 1, teamName: 'Esquadrão Azul', managerName: 'Você (CraqueFC)', points: 98.60, isCurrentUser: true),
        LeagueStanding(position: 2, teamName: 'Churrasco & Gol', managerName: 'Matheus K.', points: 92.40),
        LeagueStanding(position: 3, teamName: 'Canelada FC', managerName: 'Gustavo L.', points: 86.10),
        LeagueStanding(position: 4, teamName: 'Só na Bola', managerName: 'Diego P.', points: 79.55),
      ],
    ),
    League(
      id: 'lig_pat_bra_1',
      competitionId: 'comp_brasileirao_2026',
      nome: 'Liga Nacional Brasileirão Série A',
      tipo: LeagueType.patrocinada,
      codigoConvite: 'BRASILEIRAO26',
      membersCount: 120400,
      patrocinadorNome: 'BetMaster Pro',
      premioDescricao: 'R\$ 150.000 em prêmios na Temporada',
      joined: true,
      standings: [
        LeagueStanding(position: 1, teamName: 'Esquadrão Azul', managerName: 'Você (CraqueFC)', points: 88.20, isCurrentUser: true),
        LeagueStanding(position: 2, teamName: 'Nação Rubro FC', managerName: 'Carlos E.', points: 84.50),
      ],
    ),
  ];
}
