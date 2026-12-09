import 'diy_skill_rules.dart';

/// A complete rules/opening pair with a stable identity for save retries.
class DiySkillSaveCheckpoint {
  const DiySkillSaveCheckpoint({
    required this.name,
    required this.rules,
    required this.opening,
    required this.automaticOpening,
    required this.operation,
  });

  final String name, rules, opening, operation;
  final bool automaticOpening;

  static DiySkillSaveCheckpoint? fromDraft(
    Map<String, dynamic> draft, {
    required int nameLimit,
    required int openingLimit,
    required String fallbackOperation,
  }) {
    final name = draft['name'];
    final rawRules = draft['rules'];
    final opening = draft['opening'];
    if (name is! String || rawRules is! String || opening is! String) {
      return null;
    }
    final rules = normalizeDiyRules(rawRules);
    if (name.trim().isEmpty ||
        name.runes.length > nameLimit ||
        diyRulesError(rules) != null ||
        opening.trim().isEmpty ||
        opening.runes.length > openingLimit) {
      return null;
    }
    final operation = draft['operation'];
    return DiySkillSaveCheckpoint(
      name: name,
      rules: rules,
      opening: opening,
      automaticOpening: draft['automatic'] != false,
      operation: operation is String && operation.isNotEmpty
          ? operation
          : fallbackOperation,
    );
  }

  Map<String, dynamic> toDraft() => {
    'reviewing': true,
    'name': name,
    'rules': rules,
    'opening': opening,
    'syncedRules': rules,
    'automatic': automaticOpening,
    'operation': operation,
  };
}
