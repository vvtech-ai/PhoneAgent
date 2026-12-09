import 'package:flutter/material.dart';

import '../../domain/habit_library.dart';
import '../controller/habit_playback_controller.dart';
import 'habit_surface.dart';

Future<void> showHabitTonePreview(
  BuildContext context,
  HabitPlaybackController playback,
  List<HabitToneTag> tags,
) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: const Color(0xfff6f7fa),
  barrierColor: const Color(0x5517273e),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
  ),
  builder: (context) => _HabitTonePreview(playback: playback, tags: tags),
);

class _HabitTonePreview extends StatefulWidget {
  const _HabitTonePreview({required this.playback, required this.tags});
  final HabitPlaybackController playback;
  final List<HabitToneTag> tags;

  @override
  State<_HabitTonePreview> createState() => _HabitTonePreviewState();
}

class _HabitTonePreviewState extends State<_HabitTonePreview> {
  static const line = '你好，想和你确认一下，我们还是按原来的时间见面吗？';
  late final ready = Future<void>.delayed(const Duration(milliseconds: 500));
  int selected = 0;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xffe9eaec),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              '试听',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
            trailing: IconButton(
              tooltip: '关闭',
              onPressed: () => Navigator.pop(context),
              icon: const CircleAvatar(
                radius: 16,
                backgroundColor: Color(0xffe9edf4),
                child: Icon(Icons.close, color: Color(0xff7d8ba0), size: 16),
              ),
            ),
          ),
          FutureBuilder<void>(
            future: ready,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 22),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          Icon(Icons.graphic_eq, color: habitBlue),
                          Text(
                            '正在写一句，用助理的声音合成…',
                            style: TextStyle(color: habitMuted),
                          ),
                        ],
                      ),
                    ),
                    FilledButton(onPressed: null, child: Text('正在生成…')),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const HabitCard(child: Text(line)),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (var i = 0; i < widget.tags.length; i++)
                        ChoiceChip(
                          label: Text(widget.tags[i].name),
                          selected: i == selected,
                          selectedColor: const Color(0xffe7f2ff),
                          onSelected: (_) => setState(() => selected = i),
                        ),
                    ],
                  ),
                  HabitButton(
                    '播放试听',
                    onPressed: () => widget.playback.previewTone(
                      line,
                      selected % habitDefaultTones.length,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}
