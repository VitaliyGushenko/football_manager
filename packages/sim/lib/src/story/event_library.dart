import 'event_library_arcs.dart';
import 'event_library_board.dart';
import 'event_library_chains.dart';
import 'event_library_legacy.dart';
import 'event_library_pack2.dart';
import 'event_library_squad.dart';
import 'event_library_world.dart';
import 'story_arcs.dart';
import 'story_models.dart';

/// Единая библиотека событий «Живого мира».
///
/// Шаблоны с `chainId` — шаги цепочек (не выбираются случайно).
/// Шаблоны, на которые ссылаются стадии арок, — биты арок.
/// Остальные — свободные события.
class EventLibrary {
  const EventLibrary._();

  static const List<EventTemplateDef> all = <EventTemplateDef>[
    ...squadEventTemplates,
    ...boardEventTemplates,
    ...chainEventTemplates,
    ...arcEventTemplates,
    ...worldArcEventTemplates,
    ...legacyArcEventTemplates,
    ...pack2EventTemplates,
  ];

  static final Map<String, EventTemplateDef> _byId = <String, EventTemplateDef>{
    for (final template in all) template.id: template,
  };

  static final Set<String> _arcBeatIds = <String>{
    for (final arc in StoryArcLibrary.all)
      for (final stage in arc.stages)
        if (stage.beatTemplateId != null) stage.beatTemplateId!,
  };

  static EventTemplateDef? byId(String id) => _byId[id];

  static bool has(String id) => _byId.containsKey(id);

  /// Является ли шаблон битом сюжетной арки.
  static bool isArcBeat(String id) => _arcBeatIds.contains(id);

  /// Шаблон шага цепочки.
  static EventTemplateDef? chainStep(String chainId, int step) {
    for (final template in all) {
      if (template.chainId == chainId && template.chainStep == step) return template;
    }
    return null;
  }

  static int chainLength(String chainId) {
    var maxStep = -1;
    for (final template in all) {
      if (template.chainId == chainId && template.chainStep > maxStep) maxStep = template.chainStep;
    }
    return maxStep + 1;
  }

  /// Свободные события (не шаги цепочек и не биты арок) с указанным каналом.
  static List<EventTemplateDef> freeByDelivery(String delivery) => [
        for (final template in all)
          if (template.chainId == null &&
              template.delivery == delivery &&
              !_arcBeatIds.contains(template.id))
            template,
      ];

  /// Все шаги цепочек (для отчётов и тестов).
  static List<EventTemplateDef> get chainTemplates =>
      [for (final template in all) if (template.chainId != null) template];
}
