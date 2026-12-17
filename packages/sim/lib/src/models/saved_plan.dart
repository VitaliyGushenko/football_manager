import '../tactics/tactical_plan.dart';

/// Сохранённый пользователем вариант тактики (для сравнения и быстрой загрузки).
class SavedTacticalPlan {
  const SavedTacticalPlan({required this.id, required this.name, required this.plan});

  final String id;
  final String name;
  final TacticalPlan plan;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'plan': plan.toJson(),
      };

  factory SavedTacticalPlan.fromJson(Map<String, dynamic> json) => SavedTacticalPlan(
        id: json['id'] as String? ?? 'plan:0',
        name: json['name'] as String? ?? 'Вариант',
        plan: TacticalPlan.fromJson(
          json['plan'] is Map ? (json['plan'] as Map).cast<String, dynamic>() : const {},
        ),
      );
}
