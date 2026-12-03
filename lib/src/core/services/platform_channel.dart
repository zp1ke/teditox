import 'package:flutter/services.dart';

/// The single method channel between Dart and `MainActivity`.
///
/// Native→Dart dispatch is keyed by channel *name*, so only one handler can own
/// it. Sharing one instance makes that explicit instead of leaving three
/// services free to each construct the same name — and one of them to claim the
/// handler the others depend on.
const platformChannel = MethodChannel('org.zp1ke.teditox/content_uri');
