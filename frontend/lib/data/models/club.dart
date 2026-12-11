import 'package:flutter/material.dart';

class Club {
  const Club({
    required this.id,
    required this.nome,
    required this.sigla,
    required this.corPrimaria,
    required this.corSecundaria,
    this.competitionId = 'comp_gauchao_2027',
    this.logoUrl,
  });

  final String id;
  final String nome;
  final String sigla;
  final Color corPrimaria;
  final Color corSecundaria;
  final String competitionId;
  final String? logoUrl;
}
