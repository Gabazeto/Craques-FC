import 'player.dart';

class PitchSlot {
  const PitchSlot({
    required this.slotId,
    required this.position,
    required this.row,
    required this.xFraction,
    required this.yFraction,
  });

  final String slotId;
  final PlayerPosition position;
  final int row;
  final double xFraction;
  final double yFraction;
}

enum TacticalFormation {
  f433('4-3-3', {
    PlayerPosition.gol: 1,
    PlayerPosition.lat: 2,
    PlayerPosition.zag: 2,
    PlayerPosition.mei: 3,
    PlayerPosition.ata: 3,
    PlayerPosition.tec: 1,
  }),
  f442('4-4-2', {
    PlayerPosition.gol: 1,
    PlayerPosition.lat: 2,
    PlayerPosition.zag: 2,
    PlayerPosition.mei: 4,
    PlayerPosition.ata: 2,
    PlayerPosition.tec: 1,
  }),
  f352('3-5-2', {
    PlayerPosition.gol: 1,
    PlayerPosition.lat: 0,
    PlayerPosition.zag: 3,
    PlayerPosition.mei: 5,
    PlayerPosition.ata: 2,
    PlayerPosition.tec: 1,
  });

  const TacticalFormation(this.label, this.limits);

  final String label;
  final Map<PlayerPosition, int> limits;

  int limitFor(PlayerPosition position) => limits[position] ?? 0;

  /// Posiciona dinamicamente os 11 titulares no gramado (ATA no topo -> GOL na base).
  List<PitchSlot> get pitchSlots {
    switch (this) {
      case TacticalFormation.f433:
        return const [
          PitchSlot(slotId: 'ATA_1', position: PlayerPosition.ata, row: 0, xFraction: 0.20, yFraction: 0.14),
          PitchSlot(slotId: 'ATA_2', position: PlayerPosition.ata, row: 0, xFraction: 0.50, yFraction: 0.11),
          PitchSlot(slotId: 'ATA_3', position: PlayerPosition.ata, row: 0, xFraction: 0.80, yFraction: 0.14),
          PitchSlot(slotId: 'MEI_1', position: PlayerPosition.mei, row: 1, xFraction: 0.22, yFraction: 0.37),
          PitchSlot(slotId: 'MEI_2', position: PlayerPosition.mei, row: 1, xFraction: 0.50, yFraction: 0.41),
          PitchSlot(slotId: 'MEI_3', position: PlayerPosition.mei, row: 1, xFraction: 0.78, yFraction: 0.37),
          PitchSlot(slotId: 'LAT_1', position: PlayerPosition.lat, row: 2, xFraction: 0.14, yFraction: 0.62),
          PitchSlot(slotId: 'ZAG_1', position: PlayerPosition.zag, row: 2, xFraction: 0.38, yFraction: 0.66),
          PitchSlot(slotId: 'ZAG_2', position: PlayerPosition.zag, row: 2, xFraction: 0.62, yFraction: 0.66),
          PitchSlot(slotId: 'LAT_2', position: PlayerPosition.lat, row: 2, xFraction: 0.86, yFraction: 0.62),
          PitchSlot(slotId: 'GOL_1', position: PlayerPosition.gol, row: 3, xFraction: 0.50, yFraction: 0.87),
        ];
      case TacticalFormation.f442:
        return const [
          PitchSlot(slotId: 'ATA_1', position: PlayerPosition.ata, row: 0, xFraction: 0.34, yFraction: 0.13),
          PitchSlot(slotId: 'ATA_2', position: PlayerPosition.ata, row: 0, xFraction: 0.66, yFraction: 0.13),
          PitchSlot(slotId: 'MEI_1', position: PlayerPosition.mei, row: 1, xFraction: 0.14, yFraction: 0.36),
          PitchSlot(slotId: 'MEI_2', position: PlayerPosition.mei, row: 1, xFraction: 0.38, yFraction: 0.41),
          PitchSlot(slotId: 'MEI_3', position: PlayerPosition.mei, row: 1, xFraction: 0.62, yFraction: 0.41),
          PitchSlot(slotId: 'MEI_4', position: PlayerPosition.mei, row: 1, xFraction: 0.86, yFraction: 0.36),
          PitchSlot(slotId: 'LAT_1', position: PlayerPosition.lat, row: 2, xFraction: 0.14, yFraction: 0.62),
          PitchSlot(slotId: 'ZAG_1', position: PlayerPosition.zag, row: 2, xFraction: 0.38, yFraction: 0.66),
          PitchSlot(slotId: 'ZAG_2', position: PlayerPosition.zag, row: 2, xFraction: 0.62, yFraction: 0.66),
          PitchSlot(slotId: 'LAT_2', position: PlayerPosition.lat, row: 2, xFraction: 0.86, yFraction: 0.62),
          PitchSlot(slotId: 'GOL_1', position: PlayerPosition.gol, row: 3, xFraction: 0.50, yFraction: 0.87),
        ];
      case TacticalFormation.f352:
        return const [
          PitchSlot(slotId: 'ATA_1', position: PlayerPosition.ata, row: 0, xFraction: 0.34, yFraction: 0.13),
          PitchSlot(slotId: 'ATA_2', position: PlayerPosition.ata, row: 0, xFraction: 0.66, yFraction: 0.13),
          PitchSlot(slotId: 'MEI_1', position: PlayerPosition.mei, row: 1, xFraction: 0.12, yFraction: 0.36),
          PitchSlot(slotId: 'MEI_2', position: PlayerPosition.mei, row: 1, xFraction: 0.31, yFraction: 0.42),
          PitchSlot(slotId: 'MEI_3', position: PlayerPosition.mei, row: 1, xFraction: 0.50, yFraction: 0.34),
          PitchSlot(slotId: 'MEI_4', position: PlayerPosition.mei, row: 1, xFraction: 0.69, yFraction: 0.42),
          PitchSlot(slotId: 'MEI_5', position: PlayerPosition.mei, row: 1, xFraction: 0.88, yFraction: 0.36),
          PitchSlot(slotId: 'ZAG_1', position: PlayerPosition.zag, row: 2, xFraction: 0.24, yFraction: 0.65),
          PitchSlot(slotId: 'ZAG_2', position: PlayerPosition.zag, row: 2, xFraction: 0.50, yFraction: 0.67),
          PitchSlot(slotId: 'ZAG_3', position: PlayerPosition.zag, row: 2, xFraction: 0.76, yFraction: 0.65),
          PitchSlot(slotId: 'GOL_1', position: PlayerPosition.gol, row: 3, xFraction: 0.50, yFraction: 0.87),
        ];
    }
  }

  /// Slot fixo do Técnico (TEC) no canto inferior direito da área técnica do campo.
  static const PitchSlot coachSlot = PitchSlot(
    slotId: 'TEC_1',
    position: PlayerPosition.tec,
    row: 4,
    xFraction: 0.85,
    yFraction: 0.87,
  );
}
