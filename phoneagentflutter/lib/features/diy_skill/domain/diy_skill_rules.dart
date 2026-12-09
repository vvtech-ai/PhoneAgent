const diyPreparationHeading = '任务准备（与你沟通）';
const diyCallHeading = '电话沟通（与对方沟通）';
const diyRuleLimit = 2000;
const diyOpeningLimit = 100;

class DiySkillDraftFailure implements Exception {
  const DiySkillDraftFailure(this.message);
  final String message;
}

String? diyOpeningError(String opening) {
  if (opening.trim().isEmpty) return '请填写任务开场白';
  final excess = opening.runes.length - diyOpeningLimit;
  return excess > 0 ? '任务开场白超过 $diyOpeningLimit 字，请减少 $excess 字' : null;
}

String normalizeDiyRules(String rules) =>
    rules.replaceAll(RegExp(r'\r\n?'), '\n');

// Java validates each section with String.isBlank(), which excludes
// non-breaking spaces. Keep editor and SDK decisions identical.
final _javaBlank = RegExp(
  r'^[\x09-\x0d\x1c-\x20\u1680\u2000-\u2006\u2008-\u200a\u2028\u2029\u205f\u3000]*$',
);

String? diyRulesError(String rules) {
  final normalized = normalizeDiyRules(rules);
  final excess = normalized.runes.length - diyRuleLimit;
  if (excess > 0) return '规则超过 2000 字，请减少 $excess 字';
  if (_javaBlank.hasMatch(normalized)) return '请填写 Skill 规则';

  final lines = normalized.split('\n');
  final preparation = lines.indexOf(diyPreparationHeading);
  final call = lines.indexOf(diyCallHeading);
  if (preparation != lines.lastIndexOf(diyPreparationHeading)) {
    return '任务准备标题只能出现一次';
  }
  if (call != lines.lastIndexOf(diyCallHeading)) return '电话沟通标题只能出现一次';
  if (preparation != 0 || call <= preparation) {
    return '请依次保留「$diyPreparationHeading」和「$diyCallHeading」标题';
  }
  if (_javaBlank.hasMatch(lines.sublist(1, call).join('\n'))) {
    return '请填写任务准备规则';
  }
  if (_javaBlank.hasMatch(lines.sublist(call + 1).join('\n'))) {
    return '请填写电话沟通规则';
  }
  return null;
}
