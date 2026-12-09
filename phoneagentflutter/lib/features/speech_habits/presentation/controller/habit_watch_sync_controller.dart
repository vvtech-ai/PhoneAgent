import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/habit_library.dart';
import 'habit_controller.dart';
import 'habit_providers.dart';

final habitWatchSyncProvider =
    StateNotifierProvider.autoDispose<
      HabitWatchSyncController,
      HabitWatchSyncRequest
    >((ref) {
      ref.watch(habitOwnerProvider);
      final controller = HabitWatchSyncController(
        ref.watch(habitControllerProvider.notifier),
        () => ref.read(habitControllerProvider).valueOrNull,
      );
      ref.listen(habitControllerProvider, (_, next) {
        controller.libraryChanged(next.valueOrNull);
      });
      return controller;
    });

class HabitWatchSyncRequest {
  const HabitWatchSyncRequest({
    this.number = 0,
    this.waitingForResponse = false,
    this.receipt,
    this.failed = false,
  });

  final int number;
  final bool waitingForResponse, failed;
  final HabitWatchSyncReceipt? receipt;
  static const _wakeWatch = HabitWatchFeedback(
    '请轻晃手腕，唤醒 Apple Watch 以同步录音',
    wakeWatch: true,
  );

  HabitWatchSyncProgress? currentProgress(HabitLibrary? library) {
    final progress = library?.watchSync;
    return receipt != null && progress?.id == receipt?.batchId
        ? progress
        : null;
  }

  bool isBusy(HabitLibrary? library) => switch (currentProgress(library)) {
    null =>
      waitingForResponse && receipt?.status != HabitWatchSync.disconnected,
    HabitWatchSyncProgress(phase: HabitWatchSyncPhase.connecting) =>
      waitingForResponse,
    HabitWatchSyncProgress(
      phase: HabitWatchSyncPhase.transferring,
      :final foregroundTransfer,
    ) =>
      foregroundTransfer,
    _ => false,
  };

  HabitWatchConnection connection(HabitLibrary? library) {
    if (library?.watchConnection case final connection?) return connection;
    return switch (library?.watchConnected) {
      true => HabitWatchConnection.connected,
      false => HabitWatchConnection.disconnected,
      null when receipt?.status == HabitWatchSync.disconnected =>
        HabitWatchConnection.disconnected,
      _ => HabitWatchConnection.checking,
    };
  }

  HabitWatchFeedback? feedback(HabitLibrary? library) {
    if (failed) return const HabitWatchFeedback('同步失败，请重试');
    final progress = currentProgress(library);
    final disconnected =
        connection(library) == HabitWatchConnection.disconnected;
    if (progress == null) {
      return (waitingForResponse && disconnected) ||
              receipt?.status == HabitWatchSync.disconnected
          ? _wakeWatch
          : null;
    }
    return switch (progress.phase) {
      HabitWatchSyncPhase.complete
          when progress.received > 0 &&
              (progress.total == null || progress.total == progress.received) =>
        HabitWatchFeedback('已同步 ${progress.received} 条录音'),
      HabitWatchSyncPhase.empty
          when progress.emptyNoticeEligible &&
              connection(library) == HabitWatchConnection.connected &&
              progress.received == 0 &&
              progress.total == 0 =>
        const HabitWatchFeedback('没有新录音', empty: true),
      HabitWatchSyncPhase.failed ||
      HabitWatchSyncPhase.unavailable => const HabitWatchFeedback('同步失败，请重试'),
      HabitWatchSyncPhase.unpaired => const HabitWatchFeedback(
        '请先在 iPhone 上配对 Apple Watch',
      ),
      HabitWatchSyncPhase.missingApp => const HabitWatchFeedback(
        '请先在 Apple Watch 上安装 PhoneAgent',
      ),
      HabitWatchSyncPhase.connecting || HabitWatchSyncPhase.waiting
          when disconnected || progress.responseTimedOut =>
        _wakeWatch,
      _ => null,
    };
  }
}

class HabitWatchFeedback {
  const HabitWatchFeedback(
    this.message, {
    this.empty = false,
    this.wakeWatch = false,
  });

  final String message;
  final bool empty, wakeWatch;
}

class HabitWatchSyncController extends StateNotifier<HabitWatchSyncRequest> {
  HabitWatchSyncController(this._habits, this._readLibrary)
    : super(const HabitWatchSyncRequest());

  final HabitController _habits;
  final HabitLibrary? Function() _readLibrary;
  final _presented = <String>{};
  Timer? _responseTimer;

  bool claimFeedback(int number, String message) =>
      mounted && state.number == number && _presented.add(message);

  void libraryChanged(HabitLibrary? library) {
    if (!state.waitingForResponse) return;
    final progress = state.currentProgress(library);
    if (state.receipt?.status == HabitWatchSync.disconnected ||
        (progress != null &&
            progress.phase != HabitWatchSyncPhase.connecting)) {
      _endResponseWait();
    }
  }

  void _endResponseWait() {
    _responseTimer?.cancel();
    state = HabitWatchSyncRequest(number: state.number, receipt: state.receipt);
  }

  Future<void> sync(HabitLibrary library) async {
    if (state.isBusy(library)) return;
    final number = state.number + 1;
    _responseTimer?.cancel();
    _presented.clear();
    state = HabitWatchSyncRequest(number: number, waitingForResponse: true);
    _responseTimer = Timer(const Duration(seconds: 3), _endResponseWait);
    try {
      final receipt = await _habits.sync();
      if (mounted && state.number == number) {
        state = HabitWatchSyncRequest(
          number: number,
          waitingForResponse: state.waitingForResponse,
          receipt: receipt,
        );
        libraryChanged(_readLibrary());
      }
    } catch (_) {
      if (mounted && state.number == number) {
        _responseTimer?.cancel();
        state = HabitWatchSyncRequest(number: number, failed: true);
      }
    }
  }

  @override
  void dispose() {
    _responseTimer?.cancel();
    super.dispose();
  }
}
