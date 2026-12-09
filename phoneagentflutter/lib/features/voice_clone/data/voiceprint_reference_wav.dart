import 'dart:typed_data';

import '../domain/chat_clone_session.dart';
import 'local_chat_clone_recordings.dart';

/// Certified grants use a standard PCM16 mono WAV at 24 kHz.
Uint8List voiceprintReferenceWav(Uint8List original) {
  const invalid = ChatCloneFailure('本机认证录音格式不支持，请返回重新认证');
  if (original.length < 44 || original.length.isOdd) throw invalid;
  final source = ByteData.sublistView(original);
  bool tag(int offset, String value) =>
      source.getUint32(offset) ==
      value.codeUnits.fold(0, (n, byte) => (n << 8) | byte);
  final rate = source.getUint32(24, Endian.little);
  final frames = (original.length - 44) ~/ 2;
  if (!tag(0, 'RIFF') ||
      source.getUint32(4, Endian.little) != original.length - 8 ||
      !tag(8, 'WAVE') ||
      !tag(12, 'fmt ') ||
      source.getUint32(16, Endian.little) != 16 ||
      source.getUint16(20, Endian.little) != 1 ||
      source.getUint16(22, Endian.little) != 1 ||
      source.getUint16(32, Endian.little) != 2 ||
      source.getUint16(34, Endian.little) != 16 ||
      !tag(36, 'data') ||
      source.getUint32(40, Endian.little) != frames * 2 ||
      (rate != 16000 && rate != 24000) ||
      frames < rate ||
      frames > rate * 60) {
    throw invalid;
  }
  if (rate == 16000) return original;

  // The same deterministic sample relation is checked by the Java endpoint.
  final output = Uint8List((frames * 2 + 1) ~/ 3 * 2);
  final pcm = ByteData.sublistView(output);
  for (var i = 0; i < output.length ~/ 2; i++) {
    final sourceFrame = i * 3 ~/ 2;
    final a = source.getInt16(44 + sourceFrame * 2, Endian.little);
    final sample = i.isEven || sourceFrame + 1 == frames
        ? a
        : (a + source.getInt16(46 + sourceFrame * 2, Endian.little) + 1) >> 1;
    pcm.setInt16(i * 2, sample, Endian.little);
  }
  return pcm16Wav(output);
}
