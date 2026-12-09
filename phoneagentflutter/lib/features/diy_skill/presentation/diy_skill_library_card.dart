import 'package:flutter/material.dart';

import '../../../core/design/native_card_style.dart';
import '../../../core/design/native_action_style.dart';
import '../data/diy_skill_repository.dart';

class DiySkillLibraryCard extends StatelessWidget {
  const DiySkillLibraryCard({
    required this.skill,
    required this.onMore,
    required this.onHome,
    required this.onEdit,
    required this.onUse,
    super.key,
  });

  final DiySkill skill;
  final VoidCallback? onMore, onHome, onEdit, onUse;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: NativeCardStyle.decoration,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 10,
            children: [
              const CircleAvatar(
                radius: 18,
                backgroundColor: Color(0xFFE7F1FF),
                foregroundColor: Color(0xFF0A84FF),
                child: Icon(Icons.description_outlined, size: 20),
              ),
              Expanded(
                child: Text(
                  skill.name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    height: 1.45,
                    letterSpacing: 0,
                    color: Color(0xFF202936),
                  ),
                ),
              ),
              IconButton(
                tooltip: '${skill.name}的更多操作',
                onPressed: onMore,
                icon: const Icon(Icons.more_horiz),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            skill.opening,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              height: 1.65,
              letterSpacing: 0,
              color: Color(0xFF607087),
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFE1E8F1)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  children: [
                    TextButton(
                      onPressed: onHome,
                      child: Text(skill.showOnHome ? '移出首页' : '添加到首页'),
                    ),
                    TextButton(onPressed: onEdit, child: const Text('编辑')),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: onUse,
                style:
                    NativeActionStyle.buttonStyle(
                      context,
                      tone: NativeActionTone.secondary,
                      foregroundColor: const Color(0xFF0067D6),
                    ).copyWith(
                      backgroundColor: const WidgetStateProperty<Color>.fromMap(
                        {
                          WidgetState.disabled: Color(0xFFEEF2F7),
                          WidgetState.any: Color(0xFFEDF5FF),
                        },
                      ),
                      side: const WidgetStateProperty<BorderSide>.fromMap({
                        WidgetState.disabled: BorderSide(
                          color: Color(0xFFDCE4EF),
                        ),
                        WidgetState.any: BorderSide(color: Color(0xFFD7E8FF)),
                      }),
                    ),
                child: const Text('使用'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
