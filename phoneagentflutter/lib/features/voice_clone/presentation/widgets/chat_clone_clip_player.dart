import 'package:flutter/material.dart';

/// Player events own the position; dragging seeks the active native player.
class ChatCloneClipPlayer extends StatefulWidget {
  const ChatCloneClipPlayer({
    super.key,
    required this.duration,
    required this.position,
    required this.playing,
    this.onPlay,
    this.onSeek,
  });
  final Duration duration, position;
  final bool playing;
  final VoidCallback? onPlay;
  final ValueChanged<Duration>? onSeek;
  @override
  State<ChatCloneClipPlayer> createState() => _ChatCloneClipPlayerState();
}

class _ChatCloneClipPlayerState extends State<ChatCloneClipPlayer> {
  double? _drag;
  @override
  void didUpdateWidget(ChatCloneClipPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.playing || oldWidget.playing != widget.playing) _drag = null;
  }

  String _time(Duration duration) =>
      '${(duration.inSeconds ~/ 60).toString().padLeft(2, '0')}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) {
    final max = widget.duration.inMilliseconds
        .toDouble()
        .clamp(1.0, double.infinity)
        .toDouble();
    final value = (_drag ?? widget.position.inMilliseconds.toDouble())
        .clamp(0.0, max)
        .toDouble();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F4FA),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('chat-clone-clip-play'),
            onPressed: widget.onPlay,
            tooltip: widget.playing ? '停止回听' : '回听录音',
            icon: Icon(
              widget.playing
                  ? Icons.stop_circle_outlined
                  : Icons.play_circle_outline,
            ),
          ),
          SizedBox(
            width: 40,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _time(Duration(milliseconds: value.round())),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 6,
                  disabledThumbRadius: 5,
                ),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                semanticFormatterCallback: (value) =>
                    _time(Duration(milliseconds: value.round())),
                value: value,
                max: max,
                onChanged: widget.onSeek == null
                    ? null
                    : (value) => setState(() => _drag = value),
                onChangeEnd: widget.onSeek == null
                    ? null
                    : (value) {
                        setState(() => _drag = null);
                        widget.onSeek!(Duration(milliseconds: value.round()));
                      },
              ),
            ),
          ),
          SizedBox(
            width: 40,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _time(widget.duration),
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
