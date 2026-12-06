@Tags(['unit', 'repositories'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/repositories/feature_hints_repository.dart';
import 'package:devocional_nuevo/utils/constants/constants.dart';
import 'package:file/file.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockHttpClient extends Mock implements http.Client {}

class MockBaseCacheManager extends Mock implements BaseCacheManager {}

/// Cached file whose content is [content] (null = missing file).
class FakeContentFile extends Fake implements File {
  FakeContentFile(this.content);
  final String? content;

  @override
  Future<bool> exists() async => content != null;

  @override
  Future<int> length() async => content?.length ?? 0;

  @override
  Future<String> readAsString({Encoding encoding = utf8}) async => content!;
}

class MockFileInfo extends Mock implements FileInfo {
  MockFileInfo(String? content) {
    when(() => file).thenReturn(FakeContentFile(content));
  }
}

http.Response _utf8(String body) => http.Response.bytes(utf8.encode(body), 200);

String _fixture(String path) =>
    io.File('test/fixtures/feature_hints/$path').readAsStringSync();

/// Caption map of hint [index] of the 1.19.0 release, read straight from the
/// fixture so the tests follow caption edits made in the assets repo.
Map<String, dynamic> _fixtureCaption(int index) {
  final release =
      (jsonDecode(_fixture('index.json'))['releases'] as List).first;
  return (release['hints'][index]['caption'] as Map).cast<String, dynamic>();
}

void main() {
  setUpAll(() => registerFallbackValue(Uri()));

  late MockHttpClient http0;
  late MockBaseCacheManager cache;
  late FeatureHintsRepository repository;

  final indexBody = _fixture('index.json');

  void stubIndex(Future<http.Response> Function() answer) {
    when(() => http0.get(any())).thenAnswer((_) => answer());
  }

  setUp(() {
    http0 = MockHttpClient();
    cache = MockBaseCacheManager();
    SharedPreferences.setMockInitialValues({});
    when(() => cache.getFileFromCache(any())).thenAnswer((_) async => null);
    repository = FeatureHintsRepository(
      httpClient: http0,
      cacheManager: cache,
      networkTimeout: const Duration(milliseconds: 50),
    );
  });

  group('fetchRelease', () {
    test('valid index: parses the 1.19.0 release with its hints', () async {
      stubIndex(() async => _utf8(indexBody));

      final release = await repository.fetchRelease(167);

      expect(release, isNotNull);
      expect(release!.id, '1.19.0');
      expect(release.minVersionCode, 167);
      expect(release.hints.map((h) => h.lottie), [
        'share_as_image.json',
        'search_all_tabs.json',
      ]);
      final first = _fixtureCaption(0);
      expect(release.hints.first.captions['en'], first['en']);
      expect(release.hints.first.captions, hasLength(10));
      // Non-Latin captions survive the network decode and the prefs cache.
      expect(release.hints.first.captions['ar'], first['ar']);
      expect(release.hints.first.captions['ja'], first['ja']);
      final prefs = await SharedPreferences.getInstance();
      expect(
        parseFeatureHintIndex(prefs.getString('feature_hints_index_cache')!)
            .single
            .hints
            .first
            .captions['hi'],
        first['hi'],
      );
      expect(release.hints.last.captions['es'], _fixtureCaption(1)['es']);
    });

    test('404 => none', () async {
      stubIndex(() async => http.Response('not found', 404));
      expect(await repository.fetchRelease(200), isNull);
    });

    test('timeout => none', () async {
      stubIndex(() => Completer<http.Response>().future);
      expect(await repository.fetchRelease(200), isNull);
    });

    test('network exception => none', () async {
      stubIndex(() async => throw const io.SocketException('offline'));
      expect(await repository.fetchRelease(200), isNull);
    });

    test('malformed JSON => none', () async {
      stubIndex(() async => http.Response('{"releases": [', 200));
      expect(await repository.fetchRelease(200), isNull);
    });

    test('wrong shape => none', () async {
      stubIndex(() async => http.Response('{"releases": 3}', 200));
      expect(await repository.fetchRelease(200), isNull);
    });

    test('empty releases => none', () async {
      stubIndex(() async => http.Response('{"releases": []}', 200));
      expect(await repository.fetchRelease(200), isNull);
    });

    test('picks the highest minVersionCode <= installed', () async {
      stubIndex(
        () async => http.Response(
          jsonEncode({
            'releases': [
              {'id': 'a', 'minVersionCode': 100, 'hints': []},
              {'id': 'c', 'minVersionCode': 300, 'hints': []},
              {'id': 'b', 'minVersionCode': 200, 'hints': []},
            ],
          }),
          200,
        ),
      );

      expect((await repository.fetchRelease(250))!.id, 'b');
    });

    test('missing or invalid caption map => hint kept without captions',
        () async {
      stubIndex(
        () async => http.Response(
          jsonEncode({
            'releases': [
              {
                'id': 'x',
                'minVersionCode': 1,
                'hints': [
                  {'lottie': 'a.json'},
                  {'lottie': 'b.json', 'caption': 'oops'},
                  {
                    'lottie': 'c.json',
                    'caption': {'en': 'ok', 'es': 3},
                  },
                ],
              },
            ],
          }),
          200,
        ),
      );

      final hints = (await repository.fetchRelease(5))!.hints;

      expect(hints, hasLength(3));
      expect(hints[0].captions, isEmpty);
      expect(hints[1].captions, isEmpty);
      expect(hints[2].captions, {'en': 'ok'});
    });

    test('installed exactly at a boundary picks that release', () async {
      stubIndex(() async => _utf8(indexBody));
      expect((await repository.fetchRelease(167))!.id, '1.19.0');
    });

    test('version below all releases => none', () async {
      stubIndex(() async => _utf8(indexBody));
      expect(await repository.fetchRelease(166), isNull);
    });

    test('fetches the index once per session', () async {
      stubIndex(() async => _utf8(indexBody));

      await repository.fetchRelease(167);
      await repository.fetchRelease(167);

      verify(() => http0.get(Uri.parse(Constants.getFeatureHintsIndexUrl())))
          .called(1);
    });

    test('offline after an earlier session uses the cached index', () async {
      stubIndex(() async => _utf8(indexBody));
      await repository.fetchRelease(167);

      final nextSession = FeatureHintsRepository(
        httpClient: http0,
        cacheManager: cache,
        networkTimeout: const Duration(milliseconds: 50),
      );
      stubIndex(() async => throw const io.SocketException('offline'));

      expect((await nextSession.fetchRelease(167))!.id, '1.19.0');
    });
  });

  group('injected prefsFactory', () {
    FeatureHintsRepository build(
            Future<SharedPreferences> Function() factory) =>
        FeatureHintsRepository(
          httpClient: http0,
          cacheManager: cache,
          networkTimeout: const Duration(milliseconds: 50),
          prefsFactory: factory,
        );

    test('writes the index cache through the injected factory', () async {
      SharedPreferences.setMockInitialValues({});
      final injected = await SharedPreferences.getInstance();
      stubIndex(() async => _utf8(indexBody));
      // The factory hands out the prefs instance; the default must not be used.
      var calls = 0;
      final repo = build(() async {
        calls++;
        return injected;
      });

      await repo.fetchReleases();

      expect(calls, greaterThan(0));
      expect(injected.getString('feature_hints_index_cache'), indexBody);
    });

    test('offline falls back to the cache held by the injected prefs',
        () async {
      SharedPreferences.setMockInitialValues({});
      final injected = await SharedPreferences.getInstance();
      await injected.setString('feature_hints_index_cache', indexBody);
      stubIndex(() async => throw const io.SocketException('offline'));

      final releases = await build(() async => injected).fetchReleases();

      expect(releases.map((r) => r.id), ['1.19.0']);
    });

    test('a throwing factory yields no releases and never hits the network',
        () async {
      stubIndex(() async => _utf8(indexBody));

      final releases =
          await build(() async => throw Exception('prefs unavailable'))
              .fetchReleases();

      expect(releases, isEmpty);
      verifyNever(() => http0.get(any()));
    });
  });

  group('fetchReleases / selectFeatureHintRelease', () {
    test('fetchReleases lists every release', () async {
      stubIndex(() async => _utf8(indexBody));
      final releases = await repository.fetchReleases();
      expect(releases.map((r) => r.id), ['1.19.0']);
    });

    test('fetchReleases on failure => empty', () async {
      stubIndex(() async => http.Response('x', 500));
      expect(await repository.fetchReleases(), isEmpty);
    });

    test('selectFeatureHintRelease: highest minVersionCode <= code', () {
      const releases = [
        FeatureHintRelease(id: 'a', minVersionCode: 100, hints: []),
        FeatureHintRelease(id: 'b', minVersionCode: 200, hints: []),
      ];
      expect(selectFeatureHintRelease(releases, 99), isNull);
      expect(selectFeatureHintRelease(releases, 150)!.id, 'a');
      expect(selectFeatureHintRelease(releases, 200)!.id, 'b');
      expect(selectFeatureHintRelease(const [], 200), isNull);
    });

    test('resolveFeatureHintCaption: language, then en, then empty', () {
      const captions = {'en': 'Share', 'es': 'Compartir'};
      expect(resolveFeatureHintCaption(captions, 'es'), 'Compartir');
      expect(resolveFeatureHintCaption(captions, 'ja'), 'Share');
      expect(resolveFeatureHintCaption(const {'es': 'x'}, 'ja'), isNull);
      expect(resolveFeatureHintCaption(const {}, 'en'), isNull);
      expect(resolveFeatureHintCaption(null, 'en'), isNull);
    });

    test('parseFeatureHintIndex parses the fixture', () {
      final releases = parseFeatureHintIndex(indexBody);
      expect(releases.single.id, '1.19.0');
      expect(
        releases.single.hints.first.captions['fil'],
        _fixtureCaption(0)['fil'],
      );
    });

    test('parseFeatureHintIndex throws FormatException when malformed', () {
      expect(() => parseFeatureHintIndex('{'), throwsFormatException);
      expect(
        () => parseFeatureHintIndex('{"releases": 3}'),
        throwsFormatException,
      );
      expect(() => parseFeatureHintIndex('[]'), throwsFormatException);
    });
  });

  group('downloadHints', () {
    const release = FeatureHintRelease(
      id: '1.19.0',
      minVersionCode: 167,
      hints: [
        FeatureHint(
          lottie: 'share_as_image.json',
          captions: {'en': 'Share devotional'},
        ),
        FeatureHint(
          lottie: 'search_all_tabs.json',
          captions: {'en': 'Search'},
        ),
      ],
    );

    String urlOf(String lottie) =>
        Constants.getFeatureHintAnimationUrl('1.19.0', lottie);

    test('downloads each animation once and returns its JSON', () async {
      for (final h in release.hints) {
        when(() => cache.downloadFile(urlOf(h.lottie))).thenAnswer(
          (_) async => MockFileInfo(_fixture('1.19.0/${h.lottie}')),
        );
      }

      final hints = await repository.downloadHints(release);

      expect(
          hints.map((h) => h.captions['en']), ['Share devotional', 'Search']);
      expect(hints.first.source, _fixture('1.19.0/share_as_image.json'));
      for (final h in release.hints) {
        verify(() => cache.downloadFile(urlOf(h.lottie))).called(1);
      }
    });

    test('uses the disk cache without touching the network', () async {
      when(() => cache.getFileFromCache(any())).thenAnswer(
        (_) async => MockFileInfo(_fixture('1.19.0/share_as_image.json')),
      );

      final hints = await repository.downloadHints(release);

      expect(hints, hasLength(2));
      verifyNever(() => cache.downloadFile(any()));
    });

    test('drops a hint whose download fails or times out', () async {
      when(() => cache.downloadFile(urlOf('share_as_image.json')))
          .thenAnswer((_) => Completer<FileInfo>().future);
      when(() => cache.downloadFile(urlOf('search_all_tabs.json'))).thenAnswer(
        (_) async => MockFileInfo(_fixture('1.19.0/search_all_tabs.json')),
      );

      final hints = await repository.downloadHints(release);

      expect(hints.map((h) => h.captions['en']), ['Search']);
    });

    test('drops a hint whose file is not a Lottie animation', () async {
      when(() => cache.downloadFile(any()))
          .thenAnswer((_) async => MockFileInfo('<html>404</html>'));
      when(() => cache.removeFile(any())).thenAnswer((_) async {});

      expect(await repository.downloadHints(release), isEmpty);
      verify(() => cache.removeFile(urlOf('share_as_image.json'))).called(1);
    });

    test('drops a hint whose cached file is missing', () async {
      when(() => cache.downloadFile(any()))
          .thenAnswer((_) async => MockFileInfo(null));

      expect(await repository.downloadHints(release), isEmpty);
    });
  });
}
