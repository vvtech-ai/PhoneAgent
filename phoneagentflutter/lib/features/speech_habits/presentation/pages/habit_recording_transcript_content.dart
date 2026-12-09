part of 'habit_profile_recording_page.dart';

const _transcriptBlue = Color(0xff2876c5);
const _transcriptMine = Color(0xff007aff);
const _transcriptMuted = Color(0xff666b73);
const _transcriptMeta = TextStyle(fontSize: 12, color: _transcriptMuted);
const _transcriptTones = <String, (Color, Color)>{
  '平稳': (Color(0xff80c9fa), Color(0xff205d89)),
  '急': (Color(0xffed7047), Color(0xff9b3819)),
  '开心': (Color(0xffdf64a0), Color(0xff963367)),
  '生气': (Color(0xffba344a), Color(0xff962438)),
  '惊讶': (Color(0xff8766dc), Color(0xff6441ae)),
  '低落': (Color(0xff7585ae), Color(0xff495980)),
  '紧张': (Color(0xffb16ac7), Color(0xff7b408c)),
  '嫌弃': (Color(0xff658a64), Color(0xff415f40)),
};

class _TranscriptLine {
  const _TranscriptLine(
    this.index,
    this.who,
    this.text,
    this.startMs,
    this.endMs,
    this.level,
    this.tone,
  );

  final int index;
  final String who, text;
  final int? startMs, endMs;
  final double? level;
  final String? tone;

  static List<_TranscriptLine> read(Object? value) {
    if (value is! List) return const [];
    return [
      for (final (index, row) in value.whereType<Map>().indexed)
        if (row['text'] case final String text when text.trim().isNotEmpty)
          _parse(index, row, text),
    ];
  }

  static _TranscriptLine _parse(int index, Map row, String text) {
    final who = row['who'] ?? row['speaker'];
    final start = row['start_s'];
    final end = row['end_s'];
    final timed =
        start is num &&
        end is num &&
        start.isFinite &&
        end.isFinite &&
        start >= 0 &&
        end > start &&
        (end * 1000).round() > (start * 1000).round();
    final tone = row['tone'];
    final level = tone is Map ? tone['level'] : null;
    final label = tone is Map ? tone['label'] : null;
    return _TranscriptLine(
      index,
      who is String ? who : '',
      text,
      timed ? (start * 1000).round() : null,
      timed ? (end * 1000).round() : null,
      level is num && level.isFinite && level >= 0 && level <= 1
          ? level.toDouble()
          : null,
      label is String && label.trim().isNotEmpty ? label.trim() : null,
    );
  }

  String get speaker => switch (who) {
    'me' => '我',
    'them' => '对方',
    'A' || 'B' => who,
    _ => '',
  };

  String get percentage => level == null ? '' : '${(level! * 100).round()}%';
  bool get hasTone => tone != null && level != null;

  (Color, Color) get _toneColors {
    for (final label in (tone ?? '').split(RegExp(r'[、，,；;\s]+'))) {
      if (_transcriptTones[label] case final colors?) return colors;
    }
    return (_transcriptBlue, _transcriptBlue);
  }

  Color get swatch => _toneColors.$1;
  Color get color => _toneColors.$2;
}

class _TranscriptIntensity extends StatelessWidget {
  const _TranscriptIntensity(this.level, this.color);

  final double level;
  final Color color;

  @override
  Widget build(BuildContext context) {
    const count = 5;
    final filled = (level * count).round();
    return ExcludeSemantics(
      key: const ValueKey('transcript-intensity'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < count; i++)
            Container(
              width: 2,
              height: 3 + i * 1.3,
              margin: EdgeInsets.only(right: i == count - 1 ? 0 : 2),
              decoration: BoxDecoration(
                color: i < filled ? color : color.withValues(alpha: .2),
                borderRadius: BorderRadius.circular(1),
              ),
            ),
        ],
      ),
    );
  }
}

String _transcriptTime(int ms) {
  final seconds = ms ~/ 1000;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

String _transcriptDate(DateTime value) {
  final local = value.toLocal();
  final now = DateTime.now();
  final clock = TimeOfDay.fromDateTime(local);
  final time =
      '${clock.hour.toString().padLeft(2, '0')}:${clock.minute.toString().padLeft(2, '0')}';
  final day = DateUtils.isSameDay(now, local)
      ? '今天'
      : DateUtils.isSameDay(now.subtract(const Duration(days: 1)), local)
      ? '昨天'
      : local.toIso8601String().split('T').first;
  return '$day $time';
}

extension _TranscriptContent on _HabitProfileRecordingPageState {
  Widget _detail({
    required String? fileName,
    required String? source,
    required DateTime? start,
    required int? durationMs,
    required List<_TranscriptLine> lines,
    required bool canListen,
    required bool originalRemoved,
    bool singleSpeaker = false,
    bool canCorrect = false,
    String? currentSpeaker,
    bool loading = false,
    VoidCallback? retry,
  }) {
    final picking = choosing && canCorrect;
    final metadata = [
      if (source != null && source.isNotEmpty) source,
      if (durationMs != null) '${(durationMs / 1000).round()} 秒',
      if (start != null) _transcriptDate(start),
    ].join(' · ');
    final timed = lines.where((line) => line.startMs != null).toList();
    final duration = timed.fold(
      durationMs ?? 0,
      (max, line) => line.endMs! > max ? line.endMs! : max,
    );
    final groups =
        picking || lines.any((line) => line.who == 'A' || line.who == 'B')
        ? const ['A', 'B']
        : singleSpeaker
        ? const ['我']
        : const ['我', '对方'];
    final ranked =
        lines
            .where(
              (line) =>
                  line.who == 'me' &&
                  line.hasTone &&
                  line.tone != '平稳' &&
                  line.startMs != null,
            )
            .toList()
          ..sort((a, b) => b.level!.compareTo(a.level!));
    final shownTones = <String>{};
    final highlights = ranked
        .where((line) => shownTones.add(line.tone!))
        .take(3)
        .toList();
    final active = lines
        .where(
          (line) =>
              line.index == selected?.index &&
              line.startMs == selected?.startMs &&
              line.endMs == selected?.endMs &&
              line.who == selected?.who &&
              line.text == selected?.text,
        )
        .firstOrNull;
    final anyPlayable = canListen && timed.any((line) => _linePlayable(line));

    return _scaffold([
      if (fileName != null && fileName.isNotEmpty)
        Text(fileName, style: const TextStyle(fontSize: 15)),
      if (metadata.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(metadata, style: _transcriptMeta),
        ),
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 10),
        child: Text(
          '${widget.contact.name}  ${_transcriptPhone(phone)}',
          style: _transcriptMeta,
        ),
      ),
      if (picking) ...[
        const Text('哪位是你？', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        for (final who in ['A', 'B'])
          if (lines.where((line) => line.who == who).firstOrNull
              case final line?)
            _speakerOption(line, currentSpeaker == who, canListen),
        _link(expanded ? '收起完整对话' : '查看完整对话', _expandConversation),
      ] else if (canCorrect)
        _link('更正说话人', _chooseSpeaker),
      if (originalRemoved)
        const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text('本机原声已清理', style: _transcriptMeta),
        ),
      if (loading && lines.isEmpty)
        const Center(child: CircularProgressIndicator()),
      if (timed.isNotEmpty && duration > 0)
        _TranscriptAxis(
          lines: timed,
          groups: groups,
          duration: duration,
          selected: active,
          onSelect: (line) =>
              _selectLine(line, listen: canListen && _linePlayable(line)),
          canListen: anyPlayable,
        ),
      if (!picking && highlights.isNotEmpty) ...[
        _sectionLabel('提取出的你的语气'),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (index, line) in highlights.indexed) ...[
                if (index > 0)
                  const Divider(height: 1, indent: 14, endIndent: 14),
                _highlight(line, canListen),
              ],
            ],
          ),
        ),
      ],
      if ((!picking || expanded) && lines.isNotEmpty) ...[
        _sectionLabel(anyPlayable ? '逐句转写 · 点一句听原声' : '逐句转写'),
        for (final (index, line) in lines.indexed)
          _bubble(
            line,
            showSpeaker: index == 0 || lines[index - 1].who != line.who,
            active: identical(active, line),
            canListen: canListen,
          ),
      ],
      if (retry != null) _link('重试', retry),
      ListenableBuilder(
        listenable: playback,
        builder: (_, _) => playback.failed
            ? const Text('录音播放失败，请重试')
            : const SizedBox.shrink(),
      ),
    ]);
  }

  Widget _speakerOption(_TranscriptLine line, bool current, bool canListen) =>
      Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: const Color(0xffe7effa),
              foregroundColor: _transcriptBlue,
              child: Text(line.who),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(line.text)),
            TextButton(
              onPressed: saving || current ? null : () => _correct(line.who),
              child: Text(current ? '当前是我' : '是我'),
            ),
            if (canListen && _linePlayable(line))
              IconButton(
                tooltip: '听这位的声音',
                onPressed: () => _selectLine(line),
                icon: const Icon(
                  Icons.volume_up_outlined,
                  size: 18,
                  color: _transcriptBlue,
                ),
              ),
          ],
        ),
      );

  Widget _highlight(_TranscriptLine line, bool canListen) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
    minLeadingWidth: 4,
    horizontalTitleGap: 12,
    title: Wrap(
      spacing: 7,
      runSpacing: 3,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(line.tone!, style: TextStyle(color: line.color, fontSize: 12)),
        _TranscriptIntensity(line.level!, line.color),
        Text(line.percentage, style: _transcriptMeta),
        if (line.startMs case final start?)
          Text(_transcriptTime(start), style: _transcriptMeta),
      ],
    ),
    subtitle: Text(line.text, style: const TextStyle(fontSize: 14)),
    leading: Container(
      width: 4,
      height: 40,
      decoration: BoxDecoration(
        color: line.swatch,
        borderRadius: BorderRadius.circular(3),
      ),
    ),
    trailing: canListen && _linePlayable(line)
        ? IconButton(
            tooltip: '听这句',
            onPressed: () => _selectLine(line),
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xffe8f3ff),
            ),
            icon: const Icon(
              Icons.volume_up_outlined,
              size: 19,
              color: _transcriptBlue,
            ),
          )
        : null,
    onTap: canListen && _linePlayable(line) ? () => _selectLine(line) : null,
  );

  Widget _bubble(
    _TranscriptLine line, {
    required bool showSpeaker,
    required bool active,
    required bool canListen,
  }) {
    final own = line.who == 'me' || line.who == 'A';
    final action = canListen && _linePlayable(line)
        ? () => _selectLine(line)
        : null;
    return Align(
      alignment: own ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .81,
        ),
        child: Column(
          crossAxisAlignment: own
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            if (showSpeaker && line.speaker.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 4, 4),
                child: Text(line.speaker, style: _transcriptMeta),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: own ? _transcriptMine : Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: active
                      ? const BorderSide(color: Color(0x992876c5), width: 2)
                      : BorderSide.none,
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: action,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 10,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.text,
                          style: TextStyle(color: own ? Colors.white : null),
                        ),
                        if (line.hasTone)
                          Wrap(
                            spacing: 5,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                line.tone!,
                                style: TextStyle(
                                  color: own ? Colors.white : line.color,
                                  fontSize: 11,
                                ),
                              ),
                              _TranscriptIntensity(
                                line.level!,
                                own ? Colors.white : line.color,
                              ),
                              Text(
                                line.percentage,
                                style: own
                                    ? _transcriptMeta.copyWith(
                                        color: Colors.white,
                                      )
                                    : _transcriptMeta,
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _linePlayable(_TranscriptLine line) =>
      line.startMs != null && line.endMs! - line.startMs! <= 60000;

  Widget _link(String label, VoidCallback onPressed) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton(
      style: TextButton.styleFrom(foregroundColor: _transcriptBlue),
      onPressed: onPressed,
      child: Text(label),
    ),
  );

  Widget _sectionLabel(String title) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Text(title, style: _transcriptMeta),
  );

  String _transcriptPhone(String phone) => RegExp(r'^1\d{10}$').hasMatch(phone)
      ? '${phone.substring(0, 3)} ${phone.substring(3, 7)} ${phone.substring(7)}'
      : phone;
}
