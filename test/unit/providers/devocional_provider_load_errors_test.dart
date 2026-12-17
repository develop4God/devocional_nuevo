@Tags(['unit', 'providers'])
library;

// test/unit/providers/devocional_provider_load_errors_test.dart
//
// Regression tests for two page-level error states reported in Crashlytics:
// 1. A slow-but-succeeding load must not make waitUntilLoaded() throw.
// 2. Offline with no cache must surface 'errors.network_error', not the
//    generic error (the repository swallows per-year network failures into
//    an empty list, so the provider must use wasLastFetchOffline).

import 'package:devocional_nuevo/models/devocional_model.dart';
import 'package:devocional_nuevo/providers/devocional_provider.dart';
import 'package:devocional_nuevo/repositories/devocional_repository.dart';
import 'package:devocional_nuevo/services/cache_metadata_service.dart';
import 'package:devocional_nuevo/services/devocional_index_service.dart';
import 'package:devocional_nuevo/utils/constants/constants.dart';
import 'package:fake_async/fake_async.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockDevocionalIndexService extends Mock
    implements DevocionalIndexService {}

class _MockCacheMetadataService extends Mock implements CacheMetadataService {}

class _MockDevocionalRepository extends Mock implements DevocionalRepository {}

void main() {
  late _MockDevocionalRepository repository;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/firebase_core'),
      (MethodCall call) async {
        const app = {
          'name': '[DEFAULT]',
          'options': {
            'apiKey': 'fake-api-key',
            'appId': 'fake-app-id',
            'messagingSenderId': 'fake-sender-id',
            'projectId': 'fake-project-id',
          },
          'pluginConstants': {},
        };
        if (call.method == 'Firebase#initializeCore') return [app];
        if (call.method == 'Firebase#initializeApp') return app;
        return null;
      },
    );
    try {
      await Firebase.initializeApp();
    } catch (_) {
      // Already initialized by another test file in the same run.
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'selectedLanguage': 'es',
      'selectedVersion': 'RVR1960',
    });
    repository = _MockDevocionalRepository();
    when(() => repository.getAvailableYears()).thenAnswer((_) async => [2026]);
    when(() => repository.filterByVersion(any(), any())).thenAnswer(
      (i) => (i.positionalArguments[0] as List<Devocional>)
          .where((d) => d.version == i.positionalArguments[1])
          .toList(),
    );
  });

  DevocionalProvider buildProvider() => DevocionalProvider(
        enableAudio: false,
        devocionalIndexService: _MockDevocionalIndexService(),
        cacheMetadataService: _MockCacheMetadataService(),
        devocionalRepository: repository,
      );

  group('waitUntilLoaded on a slow link', () {
    test('completes without error when the load outlasts the wait timeout', () {
      final sample = Devocional(
        id: 'sample_1',
        date: DateTime(2026, 1, 1),
        versiculo: 'v',
        reflexion: 'r',
        paraMeditar: [],
        oracion: 'o',
        version: 'RVR1960',
        language: 'es',
      );
      when(() => repository.wasLastFetchOffline).thenReturn(false);
      when(() => repository.fetchAll(any(), any(), any())).thenAnswer(
        (_) => Future.delayed(
          Constants.devocionalProviderWaitTimeout * 2,
          () => [sample],
        ),
      );

      fakeAsync((async) {
        final provider = buildProvider();
        provider.initializeData();
        // Let init reach the (slow) fetch so isLoading is true.
        async.elapse(const Duration(seconds: 1));
        expect(provider.isLoading, isTrue);

        Object? error;
        var completed = false;
        provider.waitUntilLoaded().then<void>(
          (_) {
            completed = true;
          },
          onError: (Object e) {
            error = e;
          },
        );

        async.elapse(Constants.devocionalProviderWaitTimeout * 3);
        async.flushMicrotasks();

        expect(error, isNull,
            reason: 'a slow load that succeeds is not a failure');
        expect(completed, isTrue);
        expect(provider.devocionales, hasLength(1));
      });
    });
  });

  group('offline with no cache', () {
    test('reports errors.network_error when the index is unreachable',
        () async {
      when(() => repository.wasLastFetchOffline).thenReturn(true);
      when(() => repository.fetchAll(any(), any(), any()))
          .thenAnswer((_) async => <Devocional>[]);

      final provider = buildProvider();
      await provider.initializeData();

      expect(provider.devocionales, isEmpty);
      expect(provider.errorMessage, 'errors.network_error');
      expect(provider.isNetworkError, isTrue);
    });

    test('re-reads offline state after the fallback fetch', () async {
      SharedPreferences.setMockInitialValues({
        'selectedLanguage': 'en',
        'selectedVersion': 'KJV',
      });
      // Online for the primary fetch, connectivity drops during the fallback.
      var reads = 0;
      when(() => repository.wasLastFetchOffline).thenAnswer((_) => ++reads > 1);
      when(() => repository.fetchAll(any(), any(), any()))
          .thenAnswer((_) async => <Devocional>[]);

      final provider = buildProvider();
      await provider.initializeData();

      expect(provider.devocionales, isEmpty);
      expect(provider.errorMessage, 'errors.network_error');
    });

    test('keeps the generic error when online but nothing was loaded',
        () async {
      when(() => repository.wasLastFetchOffline).thenReturn(false);
      when(() => repository.fetchAll(any(), any(), any()))
          .thenAnswer((_) async => <Devocional>[]);

      final provider = buildProvider();
      await provider.initializeData();

      expect(provider.devocionales, isEmpty);
      expect(provider.errorMessage, 'devotionals.generic_error');
      expect(provider.isNetworkError, isFalse);
    });
  });

  group('offline across several years', () {
    test('a later year does not hide an earlier network failure', () async {
      when(() => repository.getAvailableYears())
          .thenAnswer((_) async => [2025, 2026]);
      // 2025 fails on the network; 2026 is empty for a non-network reason.
      var reads = 0;
      when(() => repository.wasLastFetchOffline)
          .thenAnswer((_) => ++reads == 1);
      when(() => repository.fetchAll(any(), any(), any()))
          .thenAnswer((_) async => <Devocional>[]);

      final provider = buildProvider();
      await provider.initializeData();

      expect(provider.devocionales, isEmpty);
      expect(provider.errorMessage, 'errors.network_error');
      expect(provider.isNetworkError, isTrue);
    });
  });

  group('waitUntilLoaded edge cases', () {
    test('completes immediately when no load is in flight', () async {
      final provider = buildProvider();

      await provider.waitUntilLoaded();

      expect(provider.isLoading, isFalse);
    });

    test('completes (not hangs) when the in-flight load fails', () {
      when(() => repository.wasLastFetchOffline).thenReturn(false);
      when(() => repository.fetchAll(any(), any(), any())).thenAnswer(
        (_) => Future.delayed(
          const Duration(seconds: 45),
          () => throw Exception('boom'),
        ),
      );

      fakeAsync((async) {
        final provider = buildProvider();
        provider.initializeData();
        async.elapse(const Duration(seconds: 1));

        var completed = false;
        provider.waitUntilLoaded().then<void>((_) => completed = true);
        async.elapse(const Duration(seconds: 60));
        async.flushMicrotasks();

        expect(completed, isTrue);
        expect(provider.devocionales, isEmpty);
        expect(provider.errorMessage, 'devotionals.generic_error');
      });
    });

    test('initializeData joins an in-flight load past the old timeout', () {
      when(() => repository.wasLastFetchOffline).thenReturn(false);
      when(() => repository.fetchAll(any(), any(), any())).thenAnswer(
        (_) => Future.delayed(
          Constants.devocionalProviderWaitTimeout * 2,
          () => <Devocional>[],
        ),
      );

      fakeAsync((async) {
        final provider = buildProvider();
        provider.initializeData();
        async.elapse(const Duration(seconds: 1));
        expect(provider.isLoading, isTrue);

        Object? error;
        var completed = false;
        provider.initializeData().then<void>(
              (_) => completed = true,
              onError: (Object e) => error = e,
            );
        async.elapse(Constants.devocionalProviderWaitTimeout * 3);
        async.flushMicrotasks();

        expect(error, isNull);
        expect(completed, isTrue);
      });
    });
  });

  group('offline with a populated cache', () {
    test('keeps the devotionals and no error', () async {
      final sample = Devocional(
        id: 'sample_1',
        date: DateTime(2026, 1, 1),
        versiculo: 'v',
        reflexion: 'r',
        paraMeditar: [],
        oracion: 'o',
        version: 'RVR1960',
        language: 'es',
      );
      when(() => repository.wasLastFetchOffline).thenReturn(true);
      when(() => repository.fetchAll(any(), any(), any()))
          .thenAnswer((_) async => [sample]);

      final provider = buildProvider();
      await provider.initializeData();

      expect(provider.devocionales, hasLength(1));
      expect(provider.errorMessage, isNull);
    });
  });
}
