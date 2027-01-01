/// Audio focus for the TTS voice.
abstract class ITtsAudioFocus {
  /// Asks for the focus. False when the system denies it, as during a call.
  Future<bool> request();

  Future<void> release();

  /// Emits when the voice must pause: another app or a call took the focus, or
  /// the headphones were unplugged.
  Stream<void> get interruptions;
}
