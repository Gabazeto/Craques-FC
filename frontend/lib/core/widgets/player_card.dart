import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../data/models/club.dart';
import '../../data/models/player.dart';
import '../theme/app_colors.dart';

/// Resolve a URL da foto para funcionar tanto online no GitHub Pages quanto no preview local:
/// - Fotos da Wikimedia/TheSportsDB já possuem CORS liberado e carregam diretamente.
/// - Apenas URLs `media.api-sports.io` usam proxy quando `PHOTO_PROXY_BASE_URL` ou preview local (`localhost`) estiverem ativos.
String resolvePlayerPhotoUrl(Player player) {
  final raw = player.photoUrl.trim();
  if (!kIsWeb) return raw;
  if (!raw.contains('media.api-sports.io')) return raw;

  final apiId = player.resolvedApiPlayerId;
  if (apiId == null) return raw;

  const publicProxy = String.fromEnvironment(
    'PHOTO_PROXY_BASE_URL',
    defaultValue: '',
  );
  if (publicProxy.isNotEmpty) {
    final cleanBase = publicProxy.endsWith('/')
        ? publicProxy.substring(0, publicProxy.length - 1)
        : publicProxy;
    return '$cleanBase/api/photo/$apiId';
  }

  final host = Uri.base.host.toLowerCase();
  final isLocalPreview = host == 'localhost' || host == '127.0.0.1';
  if (isLocalPreview) {
    const localBackend = String.fromEnvironment(
      'BACKEND_URL',
      defaultValue: 'http://localhost:3000',
    );
    if (localBackend.isNotEmpty) {
      return '$localBackend/api/photo/$apiId';
    }
  }

  return raw;
}

/// Foto real do atleta usando `Image.network` com recorte de rosto/busto e fallback apenas em último caso.
class PlayerPhotoBox extends StatelessWidget {
  const PlayerPhotoBox({
    super.key,
    required this.player,
    required this.club,
    this.width = 56,
    this.height = 56,
    this.borderRadius = const BorderRadius.all(Radius.circular(10)),
  });

  final Player player;
  final Club club;
  final double width;
  final double height;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = resolvePlayerPhotoUrl(player);

    return ClipRRect(
      borderRadius: borderRadius,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              club.corPrimaria.withValues(alpha: 0.14),
              AppColors.surfaceSubtle,
            ],
          ),
        ),
        child: resolvedUrl.isNotEmpty
            ? Image.network(
                resolvedUrl,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                errorBuilder: (_, __, ___) => _AthleticSilhouetteFallback(
                  initials: player.initials,
                  accentColor: club.corPrimaria,
                ),
              )
            : _AthleticSilhouetteFallback(
                initials: player.initials,
                accentColor: club.corPrimaria,
              ),
      ),
    );
  }
}

class _AthleticSilhouetteFallback extends StatelessWidget {
  const _AthleticSilhouetteFallback({
    required this.initials,
    required this.accentColor,
  });

  final String initials;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        CustomPaint(
          size: Size.infinite,
          painter: _SilhouettePainter(color: accentColor),
        ),
        Positioned(
          bottom: 4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.90),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              initials,
              style: TextStyle(
                color: accentColor,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SilhouettePainter extends CustomPainter {
  _SilhouettePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color.withValues(alpha: 0.25);
    final w = size.width;
    final h = size.height;

    canvas.drawCircle(Offset(w * 0.5, h * 0.34), w * 0.17, fill);

    final body = Path()
      ..moveTo(w * 0.16, h * 0.98)
      ..quadraticBezierTo(w * 0.18, h * 0.58, w * 0.50, h * 0.58)
      ..quadraticBezierTo(w * 0.82, h * 0.58, w * 0.84, h * 0.98)
      ..close();
    canvas.drawPath(body, fill);
  }

  @override
  bool shouldRepaint(covariant _SilhouettePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Escudo oficial original do clube (`club.logoUrl`) com fallback elegante para sigla.
class ClubCrestBadge extends StatelessWidget {
  const ClubCrestBadge({
    super.key,
    required this.club,
    this.size = 20,
  });

  final Club club;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = club.logoUrl?.trim() ?? '';
    if (url.isEmpty) {
      return _siglaFallback();
    }
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.10),
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.borderSoft, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x220F172A),
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Image.network(
        url,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _siglaFallback(),
      ),
    );
  }

  Widget _siglaFallback() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: club.corPrimaria,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: Colors.white, width: 1),
      ),
      child: Text(
        club.sigla,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 7.5,
          fontWeight: FontWeight.w900,
          height: 1.1,
        ),
      ),
    );
  }
}

/// Card Colecionável Compacto para o Gramado Tático (largura ~68px).
class PlayerCard extends StatelessWidget {
  const PlayerCard({
    super.key,
    required this.player,
    required this.club,
    this.isCaptain = false,
    this.partialScore,
    this.onTap,
    this.width = 68,
  });

  final Player player;
  final Club club;
  final bool isCaptain;
  final double? partialScore;
  final VoidCallback? onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final isGolden = isCaptain || player.emAlta;
    final borderColor = isGolden ? AppColors.gold : Colors.white;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: width,
          decoration: BoxDecoration(
            color: AppColors.surfaceCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: borderColor,
              width: isGolden ? 2.0 : 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: isGolden
                    ? AppColors.gold.withValues(alpha: 0.45)
                    : const Color(0x330F172A),
                blurRadius: isGolden ? 8 : 5,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 46,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PlayerPhotoBox(
                      player: player,
                      club: club,
                      width: width,
                      height: 46,
                      borderRadius: BorderRadius.zero,
                    ),
                    Positioned(
                      left: 3,
                      top: 3,
                      child: ClubCrestBadge(club: club, size: 19),
                    ),
                    if (isCaptain)
                      Positioned(
                        right: 3,
                        top: 2,
                        child: Container(
                          width: 17,
                          height: 17,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.gold,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.2),
                          ),
                          child: const Text(
                            'C',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              height: 1,
                            ),
                          ),
                        ),
                      )
                    else if (player.emAlta)
                      Positioned(
                        right: 3,
                        top: 3,
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: AppColors.gold,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.local_fire_department_rounded,
                            size: 9,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    Positioned(
                      left: 3,
                      bottom: 2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.electricBlue,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          player.posicao.code,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 7.5,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: double.infinity,
                color: AppColors.cardDarkBar,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2.5),
                child: Text(
                  player.shortName,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ),
              Container(
                width: double.infinity,
                color: isCaptain ? AppColors.goldSoft : AppColors.surfaceCard,
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
                child: Text(
                  partialScore != null
                      ? '${partialScore! >= 0 ? '+' : ''}${partialScore!.toStringAsFixed(1)} pts'
                      : 'C\$ ${player.preco.toStringAsFixed(1)}',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: partialScore != null
                        ? (partialScore! >= 0
                            ? AppColors.pitchGreenDark
                            : AppColors.alertRed)
                        : AppColors.textPrimary,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
