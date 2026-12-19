import 'dart:math';

import 'hash.dart';
import 'player.dart';

/// Черты характера игрока: влияют на развитие, трансферы и риск травм,
/// а также показываются в профиле как часть личности футболиста.
enum PlayerTrait { leader, workhorse, injuryProne, ambitious, loyal }

extension PlayerTraitInfo on PlayerTrait {
  String get label => switch (this) {
        PlayerTrait.leader => 'Лидер',
        PlayerTrait.workhorse => 'Трудяга',
        PlayerTrait.injuryProne => 'Травматичный',
        PlayerTrait.ambitious => 'Амбициозный',
        PlayerTrait.loyal => 'Лояльный',
      };

  String get description => switch (this) {
        PlayerTrait.leader => 'Ведёт за собой раздевалку и держит команду в тонусе.',
        PlayerTrait.workhorse => 'Быстрее прогрессирует на тренировках (+8%).',
        PlayerTrait.injuryProne => 'Чаще получает повреждения и дольше восстанавливается.',
        PlayerTrait.ambitious => 'Хочет расти и пробовать силы в более сильном клубе.',
        PlayerTrait.loyal => 'Ценит клуб и охотнее остаётся в команде.',
      };
}

class PlayerTraits {
  const PlayerTraits._();

  /// Детерминированный набор черт: зависит от id и атрибутов игрока.
  static List<PlayerTrait> of(Player player) {
    final rng = Random(stableHash('traits_v1|${player.id}'));
    final determination = player.attributes['determination'] ?? player.overall;
    final teamwork = player.attributes['teamwork'] ?? player.overall;
    final stamina = player.attributes['stamina'] ?? player.overall;
    final traits = <PlayerTrait>{};
    if (determination >= 15 && teamwork >= 14 && rng.nextDouble() < 0.35) {
      traits.add(PlayerTrait.leader);
    }
    if (stamina >= 14 && determination >= 12 && rng.nextDouble() < 0.40) {
      traits.add(PlayerTrait.workhorse);
    }
    if (rng.nextDouble() < (player.age >= 29 ? 0.16 : 0.09)) {
      traits.add(PlayerTrait.injuryProne);
    }
    if ((player.potential - player.overall >= 4 || player.age <= 25) && rng.nextDouble() < 0.32) {
      traits.add(PlayerTrait.ambitious);
    }
    if (player.age >= 27 && rng.nextDouble() < 0.32) {
      traits.add(PlayerTrait.loyal);
    }
    if (traits.isEmpty) {
      const all = PlayerTrait.values;
      traits.add(all[rng.nextInt(all.length)]);
    }
    final sorted = traits.toList()..sort((a, b) => a.index.compareTo(b.index));
    return List<PlayerTrait>.unmodifiable(sorted.take(2));
  }

  static bool has(Player player, PlayerTrait trait) => of(player).contains(trait);
}
