import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/storage/app_local_storage.dart';

/// Match task storage so Android never switches DIY drafts back to legacy mode.
/// iOS continues to use AppLocalStorage's native sandbox channel.
const diySkillDraftStorage = AppLocalStorage(
  aOptions: AndroidOptions(encryptedSharedPreferences: true),
);
