import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/invite.dart';
import '../../domain/invite_link_policy.dart';
import '../../domain/invite_store.dart';

String inviteRequestId() => List.generate(
  16,
  (_) => Random.secure().nextInt(256),
).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

class PendingInvite {
  const PendingInvite({
    this.code = '',
    this.welcome = false,
    this.loading = true,
    this.busy = false,
    this.error = '',
    this.referral = false,
    this.entryId = 0,
    this.candidate = '',
    this.prompt = false,
    this.retryRequired = false,
  });
  final String code, error;
  final int entryId;
  final String candidate;
  final bool prompt;
  final bool retryRequired;
  final bool welcome, loading, busy, referral;
}

class PendingInviteController extends StateNotifier<PendingInvite> {
  PendingInviteController(this.store, {this.separateCandidate = false})
    : super(const PendingInvite());
  final InviteStore store;
  final bool separateCandidate;
  String _key = '', _id = '';
  int _generation = 0, _entrySequence = 0;
  Future<void>? _initializing;
  bool _restored = false;
  Future<void> initialize() {
    if (_restored) return Future.value();
    return _initializing ??= _restore().whenComplete(
      () => _initializing = null,
    );
  }

  Future<void> _restore() async {
    final generation = _generation;
    try {
      final data = await store.read('pending');
      if (!mounted || generation != _generation) return;
      final code = data['code'] is String ? data['code'] as String : '';
      _key = data['key'] is String ? data['key'] as String : '';
      _id = data['id'] is String ? data['id'] as String : '';
      _restored = true;
      state = PendingInvite(
        code: code,
        loading: false,
        referral: data['source'] == 'REFERRAL',
        retryRequired: separateCandidate && data['retryRequired'] == true,
        candidate: separateCandidate && data['candidate'] is String
            ? data['candidate'] as String
            : '',
      );
    } catch (_) {
      if (mounted) {
        state = const PendingInvite(loading: false, error: '无法读取邀请状态，请重试');
      }
    }
  }

  Future<void> receive(String code) async {
    await initialize();
    if (!_restored) throw const InviteFailure('STORAGE');
    if (!mounted || state.busy || !InviteLinkPolicy.validCode(code)) return;
    if (state.retryRequired) {
      throw const InviteFailure('REGISTRATION_RETRYABLE');
    }
    if (separateCandidate) {
      final generation = ++_generation;
      await _writeCandidate(code);
      if (!mounted || generation != _generation) return;
      state = PendingInvite(
        code: state.code,
        referral: state.referral,
        candidate: code,
        welcome: true,
        entryId: ++_entrySequence,
        loading: false,
      );
      return;
    }
    await edit(code, welcome: true, referral: true);
  }

  Future<void> edit(
    String code, {
    bool welcome = false,
    bool referral = false,
    bool afterLogin = false,
  }) async {
    await initialize();
    if (!_restored) throw const InviteFailure('STORAGE');
    if (state.busy) return;
    if (state.retryRequired && !afterLogin) {
      throw const InviteFailure('REGISTRATION_RETRYABLE');
    }
    final generation = ++_generation;
    final changed =
        afterLogin || state.code != code || state.referral != referral;
    final valid = code;
    try {
      await store.write('pending', {
        'code': valid,
        'source': referral ? 'REFERRAL' : 'MANUAL',
        'key': changed ? '' : _key,
        'id': changed ? '' : _id,
      });
      if (!mounted || generation != _generation) return;
      if (changed) {
        _key = '';
        _id = '';
      }
      state = PendingInvite(
        code: valid,
        welcome: welcome,
        entryId: welcome ? ++_entrySequence : 0,
        loading: false,
        referral: referral,
      );
    } catch (_) {
      throw const InviteFailure('STORAGE');
    }
  }

  void continueLogin({bool prompt = false}) {
    state = PendingInvite(
      code: state.code,
      loading: false,
      referral: state.referral,
      candidate: state.candidate,
      entryId: state.entryId,
      prompt: separateCandidate && prompt && state.candidate.isNotEmpty,
      retryRequired: state.retryRequired,
    );
  }

  Future<void> discardCandidate(int entryId) async {
    if (entryId != state.entryId || state.candidate.isEmpty) return;
    final generation = ++_generation;
    await _writeCandidate('');
    if (!mounted || generation != _generation) return;
    state = PendingInvite(
      code: state.code,
      referral: state.referral,
      loading: false,
      retryRequired: state.retryRequired,
    );
  }

  Future<void> _writeCandidate(String code) async {
    try {
      await store.write('pending', {
        'code': state.code,
        'source': state.referral ? 'REFERRAL' : 'MANUAL',
        'key': _key,
        'id': _id,
        'candidate': code,
        'retryRequired': state.retryRequired,
      });
    } catch (_) {
      throw const InviteFailure('STORAGE');
    }
  }

  Future<String> begin(
    String phone,
    String code, {
    bool requireResolution = false,
  }) async {
    await initialize();
    if (!_restored) throw const InviteFailure('STORAGE');
    if (state.busy) throw const InviteFailure('REQUEST_CONFLICT');
    final source = state.referral ? 'REFERRAL' : 'MANUAL';
    final key = sha256.convert(utf8.encode('$phone|$code|$source')).toString();
    if (state.retryRequired && _key != key) {
      throw const InviteFailure('REGISTRATION_RETRYABLE');
    }
    final id = key == _key && _id.isNotEmpty ? _id : inviteRequestId();
    final previous = state;
    state = PendingInvite(
      code: code,
      loading: false,
      busy: true,
      referral: state.referral,
      retryRequired: requireResolution,
    );
    try {
      await store.write('pending', {
        'code': code,
        'key': key,
        'id': id,
        'source': state.referral ? 'REFERRAL' : 'MANUAL',
        if (requireResolution) 'retryRequired': true,
      });
      _key = key;
      _id = id;
      return id;
    } catch (_) {
      if (mounted) state = previous;
      throw const InviteFailure('STORAGE');
    }
  }

  void finish() {
    if (mounted) {
      state = PendingInvite(
        code: state.code,
        loading: false,
        referral: state.referral,
        retryRequired: state.retryRequired,
      );
    }
  }

  Future<void> failed(String code, {bool preserveRetry = false}) async {
    final wasRetryRequired = state.retryRequired;
    finish();
    final clearIdentity = {
      'REGISTRATION_ABORTED',
      'INVITE_ACTIVITY_CHANGED',
      'INVITER_ACCOUNT_CANCELLED',
    }.contains(code);
    if (clearIdentity) {
      _key = '';
      _id = '';
    }
    if (clearIdentity || (wasRetryRequired && !preserveRetry)) {
      await store.write('pending', {
        'code': state.code,
        'source': state.referral ? 'REFERRAL' : 'MANUAL',
        'key': _key,
        'id': _id,
      });
      if (mounted) {
        state = PendingInvite(
          code: state.code,
          referral: state.referral,
          loading: false,
        );
      }
    }
  }

  Future<void> clear() async {
    finish();
    await edit('', afterLogin: true);
  }
}
