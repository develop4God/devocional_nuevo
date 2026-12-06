import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/services/i_feature_hints_service.dart';
import 'package:flutter/foundation.dart';

/// Hand-written fake of the full [IFeatureHintsService] contract.
class FakeFeatureHintsService implements IFeatureHintsService {
  FakeFeatureHintsService(FeatureHintSelection? initial)
      : _selection = ValueNotifier(initial);

  final ValueNotifier<FeatureHintSelection?> _selection;
  int recordLaunchCalls = 0;
  int dismissCalls = 0;

  @override
  ValueListenable<FeatureHintSelection?> get selection => _selection;

  /// Simulates the service deciding on a selection after startup.
  void emit(FeatureHintSelection? value) => _selection.value = value;

  @override
  Future<void> prepareBaseline() async {}

  @override
  Future<void> load() async {}

  @override
  Future<void> recordLaunch() async => recordLaunchCalls++;

  @override
  Future<void> dismiss() async {
    dismissCalls++;
    _selection.value = null;
  }
}
