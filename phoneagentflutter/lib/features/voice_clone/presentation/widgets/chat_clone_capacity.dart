import 'package:flutter/material.dart';

import '../controller/chat_clone_state.dart';

/// Recording limits are separate from generation status and never trigger TTS.
class ChatCloneCapacity extends StatelessWidget {
  const ChatCloneCapacity({
    super.key,
    required this.state,
    this.liveBytes = 0,
    this.onRestart,
  });
  final ChatCloneState state;
  final int liveBytes;
  final VoidCallback? onRestart;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (state.overCapacity)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              '录音总大小超过5MiB，请重新开始录制。',
              style: TextStyle(color: Color(0xFFE14D46)),
            ),
          ),
      ],
    ),
  );
}
