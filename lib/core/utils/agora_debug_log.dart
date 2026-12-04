import 'package:flutter/foundation.dart';

/// Debug-only logging for the partner-side incoming Agora call flow, to
/// find out why a call isn't reaching this device. Searchable by its
/// `[AGORA_PARTNER]` prefix. Does nothing in release builds, and never
/// changes what the call flow does.
void logAgoraPartner(String message) {
  if (kDebugMode) debugPrint('[AGORA_PARTNER] $message');
}
