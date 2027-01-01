import 'package:devocional_nuevo/controllers/tts_audio_controller.dart';

/// System media notification and lock-screen controls for the TTS audio.
abstract class ITtsMediaSession {
  /// Connects to the platform media service. Never throws.
  Future<void> init();

  /// Makes [controller] the one shown and driven by the media controls,
  /// stopping any other. [title] is read every time the state is published.
  /// [onStop] runs after a stop coming from the controls.
  void attach(
    TtsAudioController controller, {
    required String Function() title,
    void Function()? onStop,
  });

  /// Clears the controls, if [controller] is the attached one.
  void detach(TtsAudioController controller);
}
