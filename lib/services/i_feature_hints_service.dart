import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:flutter/foundation.dart';

/// Decides whether the "What's new" card shows this session and records
/// launches and dismissals.
abstract class IFeatureHintsService {
  /// The release to show now, or null when the card must stay hidden.
  ValueListenable<FeatureHintSelection?> get selection;

  /// Persists the user's baseline versionCode on the first ever run. Must run
  /// at startup, before onboarding can complete, so fresh installs are told
  /// apart from existing users. Idempotent; never throws.
  Future<void> prepareBaseline();

  /// Decides once per session. Never throws; any failure keeps it hidden.
  Future<void> load();

  /// Counts this launch for the shown release, at most once per session.
  /// Call only after the card was actually rendered.
  Future<void> recordLaunch();

  /// Hides the card and never shows the current release again.
  Future<void> dismiss();
}
