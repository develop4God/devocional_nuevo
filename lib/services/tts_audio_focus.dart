import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:devocional_nuevo/services/i_tts_audio_focus.dart';

/// [ITtsAudioFocus] on the platform audio session.
class TtsAudioFocus implements ITtsAudioFocus {
  final _interruptions = StreamController<void>.broadcast();
  AudioSession? _session;

  /// Keeps a release from overtaking the request before it.
  Future<void> _last = Future.value();

  @override
  Stream<void> get interruptions => _interruptions.stream;

  @override
  Future<bool> request() => _setActive(true);

  @override
  Future<void> release() => _setActive(false);

  Future<bool> _setActive(bool active) {
    final result = _last.then((_) async {
      final session = _session ??= await _open();
      return session.setActive(active);
    });
    _last = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<AudioSession> _open() async {
    final session = await AudioSession.instance;
    // Short sounds (a message alert) only ask others to duck: keep reading,
    // or each one would stop the chapter for good.
    await session.configure(
      const AudioSessionConfiguration.speech()
          .copyWith(androidWillPauseWhenDucked: false),
    );
    session.interruptionEventStream
        .where(
          (event) => event.begin && event.type != AudioInterruptionType.duck,
        )
        .listen((_) => _interruptions.add(null));
    session.becomingNoisyEventStream.listen(_interruptions.add);
    return session;
  }
}
