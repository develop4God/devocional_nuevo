@Tags(['unit', 'repositories'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import 'package:devocional_nuevo/debug/debug_flags.dart';
import 'package:devocional_nuevo/debug/feature_hints_preview_source.dart';
import 'package:devocional_nuevo/utils/constants/constants.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockHttpClient extends Mock implements http.Client {}

String _fixture(String path) =>
    io.File('test/fixtures/feature_hints/$path').readAsStringSync();

/// UTF-8 response, so non-Latin-1 captions survive.
http.Response _response(String body, int status) =>
    http.Response.bytes(utf8.encode(body), status);

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  late MockHttpClient client;
  late FeatureHintsPreviewSource source;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = MockHttpClient();
    source = FeatureHintsPreviewSource(
      httpClient: client,
      networkTimeout: const Duration(milliseconds: 50),
    );
  });

  tearDown(() => DebugFlags.debugBranchFeatureHints = 'main');

  void stub(Future<http.Response> Function() answer) =>
      when(() => client.get(any())).thenAnswer((_) => answer());

  Future<FeatureHintsPreviewException> failure(Future<Object?> f) async {
    try {
      await f;
    } on FeatureHintsPreviewException catch (e) {
      return e;
    }
    fail('expected FeatureHintsPreviewException');
  }

  group('fetchReleases', () {
    test('parses every release from the branch index', () async {
      DebugFlags.debugBranchFeatureHints = 'feat/a';
      stub(() async => _response(_fixture('index.json'), 200));
      final releases = await source.fetchReleases();
      expect(releases.single.id, '1.19.0');
      expect(releases.single.hints.map((h) => h.lottie), [
        'share_as_image.json',
        'search_all_tabs.json',
      ]);
      final fixtureCaption = (jsonDecode(_fixture('index.json'))['releases'][0]
              ['hints'][0]['caption'] as Map)
          .cast<String, dynamic>();
      expect(releases.single.hints.first.captions['ja'], fixtureCaption['ja']);
      verify(
        () => client.get(Uri.parse(Constants.getFeatureHintsIndexUrl())),
      ).called(1);
    });

    test('fetches again on every call (no session cache)', () async {
      stub(() async => _response(_fixture('index.json'), 200));
      await source.fetchReleases();
      await source.fetchReleases();
      verify(() => client.get(any())).called(2);
    });

    test('never writes the real feature hints index cache', () async {
      stub(() async => _response(_fixture('index.json'), 200));
      await source.fetchReleases();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
    });

    test('404 reports index not found', () async {
      stub(() async => _response('Not Found', 404));
      final e = await failure(source.fetchReleases());
      expect(e.message, contains('404'));
      expect(e.message, contains('index.json'));
    });

    test('other HTTP status is reported', () async {
      stub(() async => _response('', 500));
      expect((await failure(source.fetchReleases())).message, contains('500'));
    });

    test('network failure is reported', () async {
      stub(() async => throw const io.SocketException('offline'));
      expect(
        (await failure(source.fetchReleases())).message,
        contains('Network error'),
      );
    });

    test('timeout is reported as a network error', () async {
      stub(() => Completer<http.Response>().future);
      expect(
        (await failure(source.fetchReleases())).message,
        contains('Network error'),
      );
    });

    test('malformed JSON is reported', () async {
      stub(() async => _response('{not json', 200));
      expect(
        (await failure(source.fetchReleases())).message,
        contains('Malformed index'),
      );
    });

    test('wrong schema is reported as malformed', () async {
      stub(() async => _response('{"releases": [{"id": 3}]}', 200));
      expect(
        (await failure(source.fetchReleases())).message,
        contains('Malformed index'),
      );
    });
  });

  group('fetchAnimation', () {
    test('returns the Lottie JSON of the hint', () async {
      final body = _fixture('1.19.0/share_as_image.json');
      stub(() async => _response(body, 200));
      expect(
        await source.fetchAnimation('1.19.0', 'share_as_image.json'),
        body,
      );
      verify(
        () => client.get(
          Uri.parse(
            Constants.getFeatureHintAnimationUrl(
              '1.19.0',
              'share_as_image.json',
            ),
          ),
        ),
      ).called(1);
    });

    test('404 reports the missing file', () async {
      stub(() async => _response('Not Found', 404));
      final e = await failure(source.fetchAnimation('1.19.0', 'gone.json'));
      expect(e.message, contains('404'));
      expect(e.message, contains('gone.json'));
    });

    test('non-Lottie content is reported', () async {
      stub(() async => _response('{"foo": 1}', 200));
      expect(
        (await failure(source.fetchAnimation('1.19.0', 'a.json'))).message,
        contains('Not a Lottie animation'),
      );
    });

    test('network failure is reported', () async {
      stub(() async => throw http.ClientException('boom'));
      expect(
        (await failure(source.fetchAnimation('1.19.0', 'a.json'))).message,
        contains('Network error'),
      );
    });
  });
}
