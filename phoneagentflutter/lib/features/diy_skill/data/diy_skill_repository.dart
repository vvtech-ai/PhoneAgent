import '../../../core/network/account_api.dart';
import '../../home/domain/home_config.dart';
import '../../conversation/domain/conversation_ids.dart';
import '../domain/diy_skill_rules.dart';

typedef DiyTaskConfiguration = ({
  String name,
  int version,
  String rules,
  List<String> adoptedChanges,
});

class DiySkill {
  const DiySkill({
    required this.id,
    required this.version,
    required this.name,
    required this.rules,
    required this.opening,
    required this.automaticOpening,
    required this.showOnHome,
  });
  factory DiySkill.fromJson(Object? value) {
    final row = value as Map;
    return DiySkill(
      id: row['id'] as String,
      version: row['version'] as int,
      name: row['name'] as String,
      rules: row['rules'] as String,
      opening: row['opening'] as String,
      automaticOpening: row['automaticOpening'] == true,
      showOnHome: row['showOnHome'] == true,
    );
  }
  final String id, name, rules, opening;
  final int version;
  final bool automaticOpening, showOnHome;

  HomeCard get card => HomeCard(
    id: 'diy-skill-$id',
    skillId: id,
    title: name,
    subtitle: opening,
    opening: opening,
    status: HomeCardStatus.enabled,
    action: HomeAction.skill,
    defaultVisible: showOnHome,
    diyVersion: version,
  );
}

class DiySkillRepository {
  const DiySkillRepository(this.api);
  final AccountApi api;
  static const path = 'api/agent/diy-skills';

  Future<List<DiySkill>> list() async {
    final result = await api.request(path, exposedStatuses: const {404});
    return (result as List).map(DiySkill.fromJson).toList(growable: false);
  }

  Future<Map<String, dynamic>> draft(
    String action,
    Map<String, Object> data,
  ) async {
    final result = await api.request(
      '$path/$action',
      method: 'POST',
      body: data,
    );
    final response = Map<String, dynamic>.from(result as Map);
    if (response['status'] == 'READY' || response['status'] == 'CONFLICT') {
      final draft = Map<String, dynamic>.from(response['draft'] as Map);
      if (action != 'opening/suggest') {
        final rules = draft['rules'] as String;
        final error = diyRulesError(rules);
        if (error != null) throw DiySkillDraftFailure(error);
        draft['rules'] = normalizeDiyRules(rules);
        if (action == 'generate') {
          final name = draft['name'] as String;
          if (name.trim().isEmpty || name.runes.length > 60) {
            throw const DiySkillDraftFailure('请输入不超过 60 字的 Skill 名称');
          }
        }
      }
      final error = diyOpeningError(draft['opening'] as String);
      if (error != null) throw DiySkillDraftFailure(error);
      response['draft'] = draft;
    }
    return response;
  }

  Future<void> save({
    required DiySkill? base,
    required String name,
    required String rules,
    required String opening,
    required bool automaticOpening,
    required String operation,
  }) async {
    await api.request(
      path,
      method: 'POST',
      body: {
        if (base != null) 'id': base.id,
        'baseVersion': base?.version ?? 0,
        'operationId': operation,
        'name': name,
        'rules': rules,
        'opening': opening,
        'automaticOpening': automaticOpening,
      },
    );
  }

  Future<void> showOnHome(String id, bool visible) async {
    await api.request(
      '$path/$id/home',
      method: 'PUT',
      body: {'visible': visible},
    );
  }

  Future<void> delete(String id) async {
    await api.request('$path/$id', method: 'DELETE');
  }

  Future<({String sessionId, String opening})> prepare(
    HomeCard card, {
    required String entry,
    String? contactName,
    String? contactPhone,
    String? operation,
  }) async {
    final result = await api.request(
      '$path/prepare-task',
      method: 'POST',
      body: {
        'skillId': card.skillId,
        'version': card.diyVersion,
        'operationId': operation ?? newConversationId(),
        'entry': entry,
        if (contactName != null) 'contactName': contactName,
        if (contactPhone != null) 'contactPhone': contactPhone,
      },
    ) as Map;
    if (result['version'] != card.diyVersion || result['mode'] != 'BATCH') {
      throw const FormatException('Unexpected DIY Skill binding');
    }
    return (
      sessionId: result['sessionId'] as String,
      opening: result['opening'] as String,
    );
  }

  Future<DiyTaskConfiguration> taskRules(String sessionId) async {
    final row = await api.request('$path/tasks/$sessionId') as Map;
    return (
      name: row['name'] as String,
      version: row['version'] as int,
      rules: row['rules'] as String,
      adoptedChanges: (row['adoptedChanges'] as List).cast<String>(),
    );
  }
}
