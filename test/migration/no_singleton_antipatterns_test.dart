@Tags(['unit', 'utils'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

void main() {
  group('Migration Safety Tests - No Singleton Antipatterns', () {
    test('INotesRepository is registered in ServiceLocator', () async {
      final file = File('lib/services/service_locator.dart');
      final content = await file.readAsString();

      expect(
        content.contains('registerLazySingleton<INotesRepository>'),
        isTrue,
        reason: 'INotesRepository must be registered by interface type',
      );
    });

    test('NotesRepository has no static singleton antipattern', () async {
      final file = File('lib/repositories/notes_repository.dart');
      final content = await file.readAsString();

      expect(content.contains('static NotesRepository? _instance'), isFalse);
      expect(content.contains('static NotesRepository get instance'), isFalse);
    });

    test('NoteBloc depends on INotesRepository instead of NotesRepository',
        () async {
      final file = File('lib/blocs/note_bloc.dart');
      final content = await file.readAsString();

      expect(
          content.contains('final INotesRepository _notesRepository'), isTrue);
      expect(content.contains('NotesRepository('), isFalse);
    });

    test('IBibleNotesRepository is registered in ServiceLocator', () async {
      final file = File('lib/services/service_locator.dart');
      final content = await file.readAsString();

      expect(
        content.contains('registerLazySingleton<IBibleNotesRepository>'),
        isTrue,
        reason: 'IBibleNotesRepository must be registered by interface type',
      );
    });

    test('BibleNotesRepository has no static singleton antipattern', () async {
      final file = File('lib/repositories/bible_notes_repository.dart');
      final content = await file.readAsString();

      expect(
        content.contains('static BibleNotesRepository? _instance'),
        isFalse,
      );
      expect(
        content.contains('static BibleNotesRepository get instance'),
        isFalse,
      );
    });

    test(
        'BibleNoteBloc depends on IBibleNotesRepository instead of BibleNotesRepository',
        () async {
      final file = File('lib/blocs/bible_note_bloc.dart');
      final content = await file.readAsString();

      expect(
        content.contains(
          'final IBibleNotesRepository _bibleNotesRepository',
        ),
        isTrue,
      );
      expect(content.contains('BibleNotesRepository('), isFalse);
    });

    test(
      'LocalizationService has no static _instance field or instance getter',
      () async {
        // Read the source file
        final file = File('lib/services/localization_service.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'LocalizationService source file should exist',
        );

        final content = await file.readAsString();

        // Assert no singleton-related static fields or methods exist
        expect(
          content.contains('static LocalizationService? _instance'),
          isFalse,
          reason: 'LocalizationService should not have static _instance field',
        );

        expect(
          content.contains('static LocalizationService get instance'),
          isFalse,
          reason: 'LocalizationService should not have static instance getter',
        );

        expect(
          content.contains('resetInstance('),
          isFalse,
          reason: 'LocalizationService should not have resetInstance method',
        );

        expect(
          content.contains('LocalizationService._()'),
          isFalse,
          reason:
              'LocalizationService should not have private constructor for singleton',
        );
      },
    );

    test('LocalizationService has public constructor for DI', () async {
      // Read the source file
      final file = File('lib/services/localization_service.dart');
      final content = await file.readAsString();

      // Assert public constructor exists (takes an optional injected
      // DeviceLocaleProvider, so it is no longer a bare no-arg constructor).
      expect(
        content.contains('LocalizationService({'),
        isTrue,
        reason: 'LocalizationService should have public constructor for DI',
      );
    });

    test('LocalizationService is registered in ServiceLocator', () async {
      // Read the service locator file
      final file = File('lib/services/service_locator.dart');
      expect(
        await file.exists(),
        isTrue,
        reason: 'ServiceLocator source file should exist',
      );

      final content = await file.readAsString();

      // Assert LocalizationService is registered
      expect(
        content.contains('registerLazySingleton<LocalizationService>'),
        isTrue,
        reason:
            'LocalizationService should be registered as lazy singleton in ServiceLocator',
      );

      expect(
        content.contains('LocalizationService('),
        isTrue,
        reason:
            'LocalizationService should be instantiated via public constructor in ServiceLocator',
      );
    });

    test('ILocalizationService is registered as singleton alias', () async {
      final file = File('lib/services/service_locator.dart');
      final content = await file.readAsString();

      expect(
        content.contains('registerSingleton<ILocalizationService>('),
        isTrue,
        reason:
            'ILocalizationService should be registered as singleton in ServiceLocator',
      );

      expect(
        content.contains('locator.get<LocalizationService>()'),
        isTrue,
        reason:
            'ILocalizationService should be registered using the existing LocalizationService instance',
      );
    });

    // ── DeviceLocaleProvider DI registration ───────────────────────────────

    test(
      'DeviceLocaleProvider is registered in ServiceLocator and injected into LocalizationService',
      () async {
        final file = File('lib/services/service_locator.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'ServiceLocator source file should exist',
        );

        final content = await file.readAsString();

        expect(
          content.contains('registerLazySingleton<DeviceLocaleProvider>('),
          isTrue,
          reason:
              'DeviceLocaleProvider should be registered as a lazy singleton in ServiceLocator',
        );

        expect(
          content.contains(
            'deviceLocaleProvider: locator.get<DeviceLocaleProvider>()',
          ),
          isTrue,
          reason:
              'LocalizationService should receive DeviceLocaleProvider via constructor injection, not read PlatformDispatcher.instance directly',
        );
      },
    );

    test(
      'PlatformDeviceLocaleProvider is not instantiated directly outside service_locator.dart',
      () async {
        final libDir = Directory('lib');
        expect(
          await libDir.exists(),
          isTrue,
          reason: 'lib directory should exist',
        );

        await for (final entity in libDir.list(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          if (entity.path.endsWith('service_locator.dart')) continue;
          if (entity.path.endsWith('device_locale_provider.dart')) continue;
          // LocalizationService's constructor references
          // PlatformDeviceLocaleProvider only as its default parameter
          // value (the standard DI fallback-default pattern) — the actual
          // instance used at runtime is still the one service_locator.dart
          // constructs and injects.
          if (entity.path.endsWith('localization_service.dart')) continue;

          final content = await entity.readAsString();
          expect(
            content.contains('PlatformDeviceLocaleProvider('),
            isFalse,
            reason:
                'PlatformDeviceLocaleProvider should only be instantiated in '
                'service_locator.dart, found in ${entity.path}',
          );
        }
      },
    );

    test('Codebase does not reference LocalizationService.instance', () async {
      // Check lib directory
      final libDir = Directory('lib');
      expect(
        await libDir.exists(),
        isTrue,
        reason: 'lib directory should exist',
      );

      await _checkDirectoryForPattern(
        libDir,
        'LocalizationService.instance',
        'lib',
      );
    });

    test('Tests do not reference LocalizationService.instance', () async {
      // Check test directory
      final testDir = Directory('test');
      expect(
        await testDir.exists(),
        isTrue,
        reason: 'test directory should exist',
      );

      await _checkDirectoryForPattern(
        testDir,
        'LocalizationService.instance',
        'test',
      );
    });

    test(
      'Codebase does not reference LocalizationService.resetInstance()',
      () async {
        // Check lib directory
        final libDir = Directory('lib');
        await _checkDirectoryForPattern(
          libDir,
          'LocalizationService.resetInstance',
          'lib',
        );

        // Check test directory
        final testDir = Directory('test');
        await _checkDirectoryForPattern(
          testDir,
          'LocalizationService.resetInstance',
          'test',
        );
      },
    );

    test('LocalizationProvider uses DI instead of singleton', () async {
      // Read the provider file
      final file = File('lib/providers/localization_provider.dart');
      expect(
        await file.exists(),
        isTrue,
        reason: 'LocalizationProvider source file should exist',
      );

      final content = await file.readAsString();

      // Assert DI usage
      expect(
        content.contains('getService<LocalizationService>()'),
        isTrue,
        reason:
            'LocalizationProvider should use getService<LocalizationService>()',
      );

      expect(
        content.contains('LocalizationService.instance'),
        isFalse,
        reason:
            'LocalizationProvider should not use LocalizationService.instance',
      );
    });

    test('LocalizationProvider uses DI for VoiceSettingsService', () async {
      // Read the provider file
      final file = File('lib/providers/localization_provider.dart');
      final content = await file.readAsString();

      // Assert DI usage for VoiceSettingsService
      expect(
        content.contains('getService<VoiceSettingsService>()'),
        isTrue,
        reason:
            'LocalizationProvider should use getService<VoiceSettingsService>()',
      );

      expect(
        content.contains('VoiceSettingsService()'),
        isFalse,
        reason:
            'LocalizationProvider should not directly instantiate VoiceSettingsService()',
      );
    });

    test('LocalizationService imports are correct', () async {
      // Read the service locator file to verify import
      final file = File('lib/services/service_locator.dart');
      final content = await file.readAsString();

      expect(
        content.contains(
          "import 'package:devocional_nuevo/services/localization_service.dart'",
        ),
        isTrue,
        reason: 'ServiceLocator should import LocalizationService',
      );
    });

    test('Documentation comments explain DI migration', () async {
      // Check LocalizationService documentation
      final localizationFile = File('lib/services/localization_service.dart');
      final localizationContent = await localizationFile.readAsString();

      expect(
        localizationContent.contains('Service Locator') ||
            localizationContent.contains('DI') ||
            localizationContent.contains('getService'),
        isTrue,
        reason:
            'LocalizationService should have documentation about DI/ServiceLocator',
      );

      // Check ServiceLocator documentation
      final serviceLocatorFile = File('lib/services/service_locator.dart');
      final serviceLocatorContent = await serviceLocatorFile.readAsString();

      expect(
        serviceLocatorContent.contains('LocalizationService'),
        isTrue,
        reason:
            'ServiceLocator should mention LocalizationService in comments or registration',
      );
    });

    // ── SupporterPetService singleton registration ─────────────────────────

    test(
      'SupporterPetService is registered as lazy singleton in ServiceLocator',
      () async {
        final file = File('lib/services/service_locator.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'ServiceLocator source file should exist',
        );

        final content = await file.readAsString();

        expect(
          content.contains('registerLazySingleton<SupporterPetService>'),
          isTrue,
          reason:
              'SupporterPetService should be registered as lazy singleton in ServiceLocator',
        );
      },
    );

    test(
      'SupporterPetService does not use static singleton antipattern',
      () async {
        final file = File('lib/services/supporter_pet_service.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'SupporterPetService source file should exist',
        );

        final content = await file.readAsString();

        expect(
          content.contains('static SupporterPetService? _instance'),
          isFalse,
          reason: 'SupporterPetService should not have static _instance field',
        );

        expect(
          content.contains('static SupporterPetService get instance'),
          isFalse,
          reason: 'SupporterPetService should not have static instance getter',
        );
      },
    );

    // ── EncounterProgressService DI registration ───────────────────────────

    test(
      'IEncounterProgressService is registered as lazy singleton in ServiceLocator',
      () async {
        final file = File('lib/services/service_locator.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'ServiceLocator source file should exist',
        );

        final content = await file.readAsString();

        expect(
          content.contains('registerLazySingleton<IEncounterProgressService>'),
          isTrue,
          reason:
              'IEncounterProgressService should be registered as lazy singleton in ServiceLocator',
        );
      },
    );

    // ── BaseCacheManager DI registration ────────────────────────────────

    test(
      'BaseCacheManager is registered as lazy singleton in ServiceLocator',
      () async {
        final file = File('lib/services/service_locator.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'ServiceLocator source file should exist',
        );

        final content = await file.readAsString();

        expect(
          content.contains('registerLazySingleton<BaseCacheManager>'),
          isTrue,
          reason:
              'BaseCacheManager should be registered as lazy singleton in ServiceLocator',
        );

        expect(
          content.contains('DefaultCacheManager()'),
          isTrue,
          reason:
              'BaseCacheManager should be instantiated as DefaultCacheManager in ServiceLocator',
        );
      },
    );

    test(
      'BaseCacheManager is injected into EncounterBloc constructor',
      () async {
        final file = File('lib/blocs/encounter/encounter_bloc.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'EncounterBloc source file should exist',
        );

        final content = await file.readAsString();

        expect(
          content.contains('final BaseCacheManager cacheManager'),
          isTrue,
          reason: 'EncounterBloc should have BaseCacheManager field',
        );

        expect(
          content.contains('required this.cacheManager'),
          isTrue,
          reason:
              'EncounterBloc constructor should require cacheManager parameter',
        );
      },
    );

    test(
      'EncounterBloc does not create DefaultCacheManager instances directly',
      () async {
        final file = File('lib/blocs/encounter/encounter_bloc.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'EncounterBloc source file should exist',
        );

        final content = await file.readAsString();

        expect(
          content.contains('DefaultCacheManager()'),
          isFalse,
          reason:
              'EncounterBloc should not create DefaultCacheManager instances directly',
        );

        expect(
          content.contains('cacheManager.downloadFile'),
          isTrue,
          reason:
              'EncounterBloc should use injected cacheManager for downloads',
        );
      },
    );

    test(
      'EncounterProgressService does not use static singleton antipattern',
      () async {
        final file = File('lib/services/encounter_progress_service.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'EncounterProgressService source file should exist',
        );

        final content = await file.readAsString();

        expect(
          content.contains('static EncounterProgressService? _instance'),
          isFalse,
          reason:
              'EncounterProgressService should not have static _instance field',
        );

        expect(
          content.contains('static EncounterProgressService get instance'),
          isFalse,
          reason:
              'EncounterProgressService should not have static instance getter',
        );
      },
    );

    test(
      'EncounterBloc depends on IEncounterProgressService interface, not concrete',
      () async {
        final file = File('lib/blocs/encounter/encounter_bloc.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'EncounterBloc source file should exist',
        );

        final content = await file.readAsString();

        expect(
          content.contains('IEncounterProgressService'),
          isTrue,
          reason:
              'EncounterBloc should depend on IEncounterProgressService interface',
        );

        expect(
          content.contains('final EncounterProgressService'),
          isFalse,
          reason:
              'EncounterBloc should not depend on concrete EncounterProgressService',
        );
      },
    );

    // ── BibleReader TTS DI patterns ───────────────────────────────────────────

    test(
      'BibleReaderPage accepts optional FlutterTts for dependency injection',
      () async {
        final file = File('lib/pages/bible_reader_page.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'BibleReaderPage source file should exist',
        );

        final content = await file.readAsString();

        // Widget constructor must expose an injectable FlutterTts parameter.
        expect(
          content.contains('FlutterTts? flutterTts'),
          isTrue,
          reason:
              'BibleReaderPage must have optional FlutterTts? flutterTts field for DI',
        );

        // FlutterTts must NOT be instantiated at field level.
        expect(
          RegExp(
            r'final FlutterTts _flutterTts\s*=\s*FlutterTts\(\)',
          ).hasMatch(content),
          isFalse,
          reason:
              'BibleReaderPage must not instantiate FlutterTts at field level; '
              'use widget.flutterTts ?? FlutterTts() in initState instead',
        );
      },
    );

    test(
        'BibleReaderPage resolves VoiceSettingsService once in initState, '
        'not inside _handleTtsPlayPause', () async {
      final file = File('lib/pages/bible_reader_page.dart');
      final content = await file.readAsString();

      // _handleTtsPlayPause must NOT contain an inline getService call.
      // We check by extracting the method body heuristically.
      final methodStart = content.indexOf('Future<void> _handleTtsPlayPause(');
      final methodEnd = content.indexOf('\n  Future<void>', methodStart + 1);
      final methodBody = methodStart != -1 && methodEnd != -1
          ? content.substring(methodStart, methodEnd)
          : '';

      expect(
        methodBody.contains('getService<VoiceSettingsService>()'),
        isFalse,
        reason:
            '_handleTtsPlayPause must not call getService<VoiceSettingsService>() '
            'inline; resolve in initState and use the stored field instead',
      );
    });

    test(
        'BibleReaderTtsMiniplayerPresenter accepts AnalyticsService at '
        'construction time, not via inline getService<>', () async {
      final file = File(
        'lib/widgets/bible/bible_reader_tts_miniplayer_presenter.dart',
      );
      expect(
        await file.exists(),
        isTrue,
        reason: 'BibleReaderTtsMiniplayerPresenter source file should exist',
      );

      final content = await file.readAsString();

      // Constructor must accept an IAnalyticsService parameter (interface, not concrete).
      expect(
        content.contains('required IAnalyticsService analyticsService'),
        isTrue,
        reason:
            'BibleReaderTtsMiniplayerPresenter must accept IAnalyticsService '
            'via constructor for proper dependency injection',
      );

      // The presenter must NOT import service_locator.dart.
      expect(
        content.contains(
          "import 'package:devocional_nuevo/services/service_locator.dart'",
        ),
        isFalse,
        reason:
            'BibleReaderTtsMiniplayerPresenter must not import service_locator; '
            'all services must be injected, never resolved inline',
      );

      // There must be no inline getService<AnalyticsService>() call.
      expect(
        content.contains('getService<AnalyticsService>()'),
        isFalse,
        reason: 'BibleReaderTtsMiniplayerPresenter must not call '
            'getService<AnalyticsService>() inline inside handlers',
      );
    });

    test(
        'BibleReaderTtsMiniplayerPresenter exposes onShowVoiceSelector callback '
        'to eliminate duplicate voice selector paths', () async {
      final file = File(
        'lib/widgets/bible/bible_reader_tts_miniplayer_presenter.dart',
      );
      final content = await file.readAsString();

      expect(
        content.contains('onShowVoiceSelector'),
        isTrue,
        reason:
            'BibleReaderTtsMiniplayerPresenter must have onShowVoiceSelector '
            'callback so both the page and miniplayer share one implementation',
      );
    });

    // ── DevocionalRepository DI registration ──────────────────────────────────

    test(
      'DevocionalRepository is registered as lazy singleton in ServiceLocator',
      () async {
        final file = File('lib/services/service_locator.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('registerLazySingleton<DevocionalRepository>'),
          isTrue,
          reason: 'DevocionalRepository should be registered as lazy singleton',
        );
      },
    );

    test(
      'DevocionalRepositoryImpl does not use static singleton antipattern',
      () async {
        final file = File('lib/repositories/devocional_repository_impl.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('static DevocionalRepositoryImpl? _instance'),
          isFalse,
          reason:
              'DevocionalRepositoryImpl should not have static _instance field',
        );

        expect(
          content.contains('static DevocionalRepositoryImpl get instance'),
          isFalse,
          reason:
              'DevocionalRepositoryImpl should not have static instance getter',
        );
      },
    );

    test(
      'DevocionalProvider depends on DevocionalRepository interface, not concrete',
      () async {
        final file = File('lib/providers/devocional_provider.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('DevocionalRepository'),
          isTrue,
          reason:
              'DevocionalProvider should reference DevocionalRepository interface',
        );

        expect(
          content.contains('DevocionalRepositoryImpl()'),
          isFalse,
          reason:
              'DevocionalProvider should not directly instantiate DevocionalRepositoryImpl',
        );
      },
    );

    // ── Feature hints ("What's new" card) DI registration ────────────────────

    test(
        'Feature hints services are registered as lazy singletons under '
        'their interfaces', () async {
      final locator =
          await File('lib/services/service_locator.dart').readAsString();
      for (final type in [
        'FeatureHintsConfig',
        'IFeatureHintsRepository',
        'IFeatureHintsStore',
        'IFeatureHintsService',
      ]) {
        expect(
          locator.contains('registerLazySingleton<$type>('),
          isTrue,
          reason: '$type should be registered as lazy singleton',
        );
      }
    });

    test('Feature hints classes have no static singleton', () async {
      for (final file in [
        'lib/repositories/feature_hints_repository.dart',
        'lib/services/feature_hints_store.dart',
        'lib/services/feature_hints_service.dart',
      ]) {
        final source = await File(file).readAsString();
        expect(
          RegExp(r'static\s+\S+\??\s+_instance').hasMatch(source),
          isFalse,
          reason: '$file must not hold a static _instance',
        );
        expect(
          RegExp(r'static\s+\S+\s+get\s+instance').hasMatch(source),
          isFalse,
          reason: '$file must not expose a static instance getter',
        );
      }
    });

    test('FeatureHintsService depends on interfaces, never constructs them',
        () async {
      final service =
          await File('lib/services/feature_hints_service.dart').readAsString();
      expect(
        service.contains('class FeatureHintsService implements '
            'IFeatureHintsService'),
        isTrue,
      );
      expect(service.contains('final IFeatureHintsRepository _repository'),
          isTrue);
      expect(service.contains('final IFeatureHintsStore _store'), isTrue);
      expect(service.contains('FeatureHintsRepository('), isFalse);
      expect(service.contains('FeatureHintsStore('), isFalse);
      expect(service.contains('IUserRecencyService'), isFalse,
          reason: 'existing users are classified by the stored baseline');
    });

    test(
        'Feature hints service is wired to the install-origin signal, not '
        'onboarding or reading volume', () async {
      final locator =
          await File('lib/services/service_locator.dart').readAsString();
      final start =
          locator.indexOf('registerLazySingleton<IFeatureHintsService>(');
      expect(start, isNonNegative);
      final registration = locator.substring(start, start + 500);
      expect(
        registration.contains('isExistingInstall: readIsExistingInstall'),
        isTrue,
      );
      expect(registration.contains('OnboardingService'), isFalse);
      expect(registration.contains('isOnboardingComplete'), isFalse);
    });

    test('Feature hints gate and devotional page never construct the service',
        () async {
      final gate = await File(
        'lib/widgets/feature_hints/feature_hints_gate.dart',
      ).readAsString();
      final page =
          await File('lib/pages/devocionales_page.dart').readAsString();
      expect(gate.contains('FeatureHintsService('), isFalse);
      expect(gate.contains('getService<'), isFalse,
          reason: 'the gate receives the service by injection');
      expect(gate.contains('final IFeatureHintsService service'), isTrue);
      expect(page.contains('FeatureHintsService('), isFalse);
      expect(page.contains('getService<IFeatureHintsService>()'), isTrue);
    });

    // ── UpdateService DI registration ─────────────────────────────────────────

    test(
        'UpdateService is registered as lazy singleton under IUpdateService '
        'and has no static singleton or static API', () async {
      final locator =
          await File('lib/services/service_locator.dart').readAsString();
      expect(
        locator.contains(
          'registerLazySingleton<IUpdateService>(\n'
          '    () => UpdateService(\n'
          '      preferences: locator.get<IUpdatePreferences>(),\n'
          '      staleTaskCleaner: locator.get<IStaleTaskCleaner>(),\n'
          '    ),',
        ),
        isTrue,
        reason: 'IUpdateService should be registered as lazy singleton',
      );

      final service =
          await File('lib/services/update_service.dart').readAsString();
      expect(
        service.contains('class UpdateService implements IUpdateService'),
        isTrue,
        reason: 'UpdateService should implement IUpdateService',
      );
      expect(service.contains('static UpdateService? _instance'), isFalse);
      expect(service.contains('static UpdateService get instance'), isFalse);
      expect(
        service.contains('static Future<void> checkForUpdate'),
        isFalse,
        reason:
            'checkForUpdate must be an instance method behind the interface',
      );

      expect(
        locator.contains(
          'registerLazySingleton<IUpdatePreferences>(\n'
          '    () => UpdatePreferences(),',
        ),
        isTrue,
        reason: 'IUpdatePreferences should be registered as lazy singleton',
      );
      final prefs =
          await File('lib/services/update_preferences.dart').readAsString();
      expect(
        prefs.contains('class UpdatePreferences implements IUpdatePreferences'),
        isTrue,
      );
      expect(prefs.contains('static UpdatePreferences? _instance'), isFalse);
      expect(
        service.contains('UpdatePreferences()'),
        isFalse,
        reason: 'UpdateService must receive IUpdatePreferences via constructor',
      );

      expect(
        locator.contains(
          'registerLazySingleton<IStaleTaskCleaner>(() => StaleTaskCleaner())',
        ),
        isTrue,
        reason: 'IStaleTaskCleaner should be registered under its interface',
      );
      final cleaner =
          await File('lib/services/stale_task_cleaner.dart').readAsString();
      expect(
        cleaner.contains('class StaleTaskCleaner implements IStaleTaskCleaner'),
        isTrue,
      );
      expect(cleaner.contains('static StaleTaskCleaner'), isFalse);
      expect(service.contains('StaleTaskCleaner()'), isFalse);

      final page =
          await File('lib/pages/devocionales_page.dart').readAsString();
      expect(page.contains('UpdateService('), isFalse);
      expect(page.contains('UpdateService.checkForUpdate'), isFalse);
      expect(
        page.contains(
          'late final IUpdateService _updateService = '
          'getService<IUpdateService>();',
        ),
        isTrue,
        reason: 'DevocionalesPage should resolve IUpdateService from locator',
      );
      expect(
        '_updateService.checkForUpdate('.allMatches(page).length,
        2,
        reason: 'cold start and resume must both check through the interface',
      );
    });

    // ── AnalyticsService DI registration ──────────────────────────────────────

    test(
        'AnalyticsService is registered as lazy singleton under IAnalyticsService '
        'in ServiceLocator', () async {
      final file = File('lib/services/service_locator.dart');
      expect(
        await file.exists(),
        isTrue,
        reason: 'ServiceLocator source file should exist',
      );

      final content = await file.readAsString();

      expect(
        content.contains('registerLazySingleton<IAnalyticsService>'),
        isTrue,
        reason:
            'IAnalyticsService should be registered as lazy singleton in ServiceLocator',
      );

      expect(
        content.contains('AnalyticsService()'),
        isTrue,
        reason:
            'AnalyticsService should be instantiated in ServiceLocator registration',
      );

      // Verify interface import exists
      expect(
        content.contains(
          "import 'package:devocional_nuevo/services/i_analytics_service.dart'",
        ),
        isTrue,
        reason: 'ServiceLocator should import IAnalyticsService interface',
      );
    });

    test(
      'AnalyticsService does not use static singleton antipattern',
      () async {
        final file = File('lib/services/analytics_service.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'AnalyticsService source file should exist',
        );

        final content = await file.readAsString();

        expect(
          content.contains('static AnalyticsService? _instance'),
          isFalse,
          reason: 'AnalyticsService should not have static _instance field',
        );

        expect(
          content.contains('static AnalyticsService get instance'),
          isFalse,
          reason: 'AnalyticsService should not have static instance getter',
        );
      },
    );

    test('AnalyticsService implements IAnalyticsService interface', () async {
      final file = File('lib/services/analytics_service.dart');
      expect(await file.exists(), isTrue);

      final content = await file.readAsString();

      expect(
        content.contains('class AnalyticsService implements IAnalyticsService'),
        isTrue,
        reason: 'AnalyticsService should implement IAnalyticsService interface',
      );

      // Verify import of interface
      expect(
        content.contains(
          "import 'package:devocional_nuevo/services/i_analytics_service.dart'",
        ),
        isTrue,
        reason: 'AnalyticsService should import IAnalyticsService interface',
      );
    });

    test(
      'FakeAnalyticsService in test helpers implements IAnalyticsService',
      () async {
        final file = File('test/helpers/test_helpers.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'Test helpers should exist',
        );

        final content = await file.readAsString();

        // Use regex to handle line breaks in the class declaration
        expect(
          RegExp(
            r'class FakeAnalyticsService extends AnalyticsService\s+implements IAnalyticsService',
          ).hasMatch(content),
          isTrue,
          reason:
              'FakeAnalyticsService should implement IAnalyticsService interface',
        );

        // Verify test setup registers by interface type
        expect(
          content.contains('registerSingleton<IAnalyticsService>'),
          isTrue,
          reason:
              'Test setup should register FakeAnalyticsService under IAnalyticsService type',
        );
      },
    );

    // ── GoogleDriveAuthService DI registration ────────────────────────────────

    test(
      'GoogleDriveAuthService has no static _singletonInstance field',
      () async {
        final file = File('lib/services/backup/google_drive_auth_service.dart');
        expect(
          await file.exists(),
          isTrue,
          reason: 'GoogleDriveAuthService source file should exist',
        );

        final content = await file.readAsString();

        expect(
          content.contains('static GoogleDriveAuthService? _singletonInstance'),
          isFalse,
          reason: 'GoogleDriveAuthService must not manage its own singleton — '
              'lifecycle is owned by ServiceLocator.registerLazySingleton',
        );

        expect(
          content.contains('static GoogleDriveAuthService get instance'),
          isFalse,
          reason:
              'GoogleDriveAuthService must not have a static instance getter',
        );
      },
    );

    test(
      'GoogleDriveAuthService has no internal factory singleton guard',
      () async {
        final file = File('lib/services/backup/google_drive_auth_service.dart');
        final content = await file.readAsString();

        expect(
          content.contains('_singletonInstance != null'),
          isFalse,
          reason:
              'GoogleDriveAuthService must not have a factory singleton guard; '
              'use a plain constructor and let ServiceLocator manage lifecycle',
        );
      },
    );

    test(
      'GoogleDriveAuthService has a public constructor that accepts SharedPreferences',
      () async {
        final file = File('lib/services/backup/google_drive_auth_service.dart');
        final content = await file.readAsString();

        expect(
          content.contains(
            'GoogleDriveAuthService({required SharedPreferences prefs})',
          ),
          isTrue,
          reason: 'GoogleDriveAuthService must have a public constructor with '
              'required SharedPreferences for constructor injection',
        );
      },
    );

    test(
      'GoogleDriveAuthService does not call SharedPreferences.getInstance() directly',
      () async {
        final file = File('lib/services/backup/google_drive_auth_service.dart');
        final content = await file.readAsString();

        expect(
          content.contains('SharedPreferences.getInstance()'),
          isFalse,
          reason:
              'GoogleDriveAuthService must use the injected _prefs field instead '
              'of calling SharedPreferences.getInstance() directly',
        );
      },
    );

    test(
      'IGoogleDriveAuthService is registered as lazy singleton in ServiceLocator',
      () async {
        final file = File('lib/services/service_locator.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('registerLazySingleton<IGoogleDriveAuthService>'),
          isTrue,
          reason:
              'IGoogleDriveAuthService must be registered under its interface '
              'type in ServiceLocator — never the concrete type',
        );
      },
    );

    test(
      'GoogleDriveAuthService is not instantiated directly outside service_locator.dart',
      () async {
        final libDir = Directory('lib');
        expect(await libDir.exists(), isTrue);

        final libFiles = await libDir
            .list(recursive: true)
            .where(
              (entity) =>
                  entity is File &&
                  entity.path.endsWith('.dart') &&
                  !entity.path.contains('service_locator.dart') &&
                  !entity.path.contains('google_drive_auth_service.dart'),
            )
            .cast<File>()
            .toList();

        for (final file in libFiles) {
          final content = await file.readAsString();
          expect(
            content.contains('GoogleDriveAuthService('),
            isFalse,
            reason:
                'File ${file.path} must not instantiate GoogleDriveAuthService() '
                'directly; use getService<IGoogleDriveAuthService>()',
          );
        }
      },
    );

    test(
        'Codebase does not instantiate AnalyticsService directly outside '
        'service_locator.dart', () async {
      // Check lib directory (excluding service_locator.dart)
      final libDir = Directory('lib');
      expect(
        await libDir.exists(),
        isTrue,
        reason: 'lib directory should exist',
      );

      final libFiles = await libDir
          .list(recursive: true)
          .where(
            (entity) =>
                entity is File &&
                entity.path.endsWith('.dart') &&
                !entity.path.contains('service_locator.dart'),
          )
          .cast<File>()
          .toList();

      for (final file in libFiles) {
        final content = await file.readAsString();
        expect(
          content.contains('AnalyticsService()'),
          isFalse,
          reason:
              'File ${file.path} should not directly instantiate AnalyticsService(); '
              'use getService<IAnalyticsService>() or dependency injection',
        );
      }
    });

    // ── StartupMigrationService DI registration ───────────────────────────────

    test(
      'StartupMigrationService is registered under IStartupMigrationService in ServiceLocator',
      () async {
        final file = File('lib/services/service_locator.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('registerLazySingleton<IStartupMigrationService>'),
          isTrue,
          reason:
              'StartupMigrationService must be registered under IStartupMigrationService, not the concrete type',
        );

        expect(
          content.contains('registerLazySingleton<StartupMigrationService>'),
          isFalse,
          reason:
              'StartupMigrationService must not be registered under its concrete type',
        );
      },
    );

    test(
      'StartupMigrationService does not use static singleton antipattern',
      () async {
        final file = File('lib/services/startup_migration_service.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('static StartupMigrationService? _instance'),
          isFalse,
          reason:
              'StartupMigrationService should not have static _instance field',
        );

        expect(
          content.contains('static StartupMigrationService get instance'),
          isFalse,
          reason:
              'StartupMigrationService should not have static instance getter',
        );
      },
    );

    test(
      'StartupMigrationService does not instantiate SpiritualStatsService directly',
      () async {
        final file = File('lib/services/startup_migration_service.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('SpiritualStatsService()'),
          isFalse,
          reason:
              'StartupMigrationService must not instantiate SpiritualStatsService() directly; '
              'use the injected ISpiritualStatsService field',
        );
      },
    );

    test(
        'DevocionalProvider does not instantiate SpiritualStatsService directly',
        () async {
      final file = File('lib/providers/devocional_provider.dart');
      expect(await file.exists(), isTrue);
      final content = await file.readAsString();

      expect(
        content.contains('SpiritualStatsService()'),
        isFalse,
        reason:
            'DevocionalProvider must not instantiate SpiritualStatsService() directly; '
            'inject ISpiritualStatsService via the constructor / service locator',
      );
    });

    test('StartupMigrationService implements IStartupMigrationService',
        () async {
      final file = File('lib/services/startup_migration_service.dart');
      expect(await file.exists(), isTrue);
      final content = await file.readAsString();

      expect(
        content.contains(
          'class StartupMigrationService implements IStartupMigrationService',
        ),
        isTrue,
        reason:
            'StartupMigrationService must implement IStartupMigrationService interface',
      );
    });
    test(
      'VerseResolverService does not use static singleton antipattern',
      () async {
        final file = File(
          'bible_reader_core/lib/src/verse_resolver_service.dart',
        );
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('static VerseResolverService? _instance'),
          isFalse,
          reason: 'VerseResolverService should not have static _instance field',
        );

        expect(
          content.contains('static VerseResolverService get instance'),
          isFalse,
          reason: 'VerseResolverService should not have static instance getter',
        );
      },
    );

    test('VerseResolverService implements IVerseResolverService', () async {
      final file = File(
        'bible_reader_core/lib/src/verse_resolver_service.dart',
      );
      expect(await file.exists(), isTrue);
      final content = await file.readAsString();

      expect(
        content.contains(
          'class VerseResolverService implements IVerseResolverService',
        ),
        isTrue,
        reason:
            'VerseResolverService must implement IVerseResolverService interface',
      );
    });

    test(
      'VerseResolverService is registered under interface in service_locator',
      () async {
        final file = File('lib/services/service_locator.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('registerLazySingleton<IVerseResolverService>'),
          isTrue,
          reason:
              'VerseResolverService must be registered under IVerseResolverService interface',
        );
      },
    );

    // ── OnboardingService / RemoteConfigService DI registration ────────────

    test(
      'OnboardingService does not use static singleton antipattern',
      () async {
        final file = File('lib/services/onboarding_service.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('static final OnboardingService _instance'),
          isFalse,
          reason: 'OnboardingService should not have static _instance field',
        );

        expect(
          content.contains('static OnboardingService get instance'),
          isFalse,
          reason: 'OnboardingService should not have static instance getter',
        );
      },
    );

    test(
      'OnboardingService and RemoteConfigService are registered as lazy singletons in ServiceLocator',
      () async {
        final file = File('lib/services/service_locator.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('registerLazySingleton<OnboardingService>'),
          isTrue,
          reason:
              'OnboardingService should be registered as lazy singleton in ServiceLocator',
        );

        expect(
          content.contains('registerLazySingleton<RemoteConfigService>'),
          isTrue,
          reason:
              'RemoteConfigService should be registered as lazy singleton in ServiceLocator',
        );

        expect(
          content.contains(
            'remoteConfigService: locator.get<RemoteConfigService>()',
          ),
          isTrue,
          reason:
              'OnboardingService should receive RemoteConfigService via constructor injection',
        );
      },
    );

    test('Codebase does not reference OnboardingService.instance', () async {
      final libDir = Directory('lib');
      expect(await libDir.exists(), isTrue);

      await _checkDirectoryForPattern(
        libDir,
        'OnboardingService.instance',
        'lib',
      );
    });

    // ── NotificationService Firebase DI registration ───────────────────────

    test(
      'IUserProfileStore and IPushMessaging are registered as lazy singletons in ServiceLocator',
      () async {
        final file = File('lib/services/service_locator.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('registerLazySingleton<IUserProfileStore>'),
          isTrue,
          reason:
              'IUserProfileStore should be registered as lazy singleton in ServiceLocator',
        );

        expect(
          content.contains('registerLazySingleton<IPushMessaging>'),
          isTrue,
          reason:
              'IPushMessaging should be registered as lazy singleton in ServiceLocator',
        );
      },
    );

    test(
      'NotificationService receives its Firebase dependencies via constructor injection',
      () async {
        final file = File('lib/services/service_locator.dart');
        final content = await file.readAsString();

        expect(
          content.contains(
                'NotificationService createFirebaseNotificationService({',
              ) &&
              content.contains(
                'userProfileStore: FirestoreUserProfileStore()',
              ) &&
              content.contains('pushMessaging: FirebaseCloudMessaging()') &&
              content.contains(
                'createFirebaseNotificationService(\n      authService: locator.get<IAuthService>(),',
              ),
          isTrue,
          reason: 'NotificationService should be built via the shared '
              'createFirebaseNotificationService factory, resolving IAuthService '
              'from the locator at the composition root — not constructed inline '
              'so main.dart\'s fallback path can share the same wiring',
        );
      },
    );

    test(
      'NotificationService does not access FirebaseAuth/FirebaseFirestore/FirebaseMessaging directly',
      () async {
        final file = File('lib/services/notification_service.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('FirebaseAuth.instance'),
          isFalse,
          reason:
              'NotificationService must use injected IAuthService, not FirebaseAuth.instance directly',
        );

        expect(
          content.contains('FirebaseFirestore.instance'),
          isFalse,
          reason:
              'NotificationService must use injected IUserProfileStore, not FirebaseFirestore.instance directly',
        );

        expect(
          content.contains('FirebaseMessaging.instance'),
          isFalse,
          reason:
              'NotificationService must use injected IPushMessaging, not FirebaseMessaging.instance directly',
        );
      },
    );

    test(
      "main.dart's background-isolate fallback reuses createFirebaseNotificationService "
      'instead of duplicating the Firebase wiring',
      () async {
        final file = File('lib/main.dart');
        expect(await file.exists(), isTrue);
        final content = await file.readAsString();

        expect(
          content.contains('createFirebaseNotificationService('),
          isTrue,
          reason: "main.dart's fallback registration should call the shared "
              'createFirebaseNotificationService factory instead of constructing '
              'FirestoreUserProfileStore()/FirebaseCloudMessaging() inline',
        );

        expect(
          content.contains('FirestoreUserProfileStore()') ||
              content.contains('FirebaseCloudMessaging()'),
          isFalse,
          reason:
              'main.dart must not directly instantiate FirestoreUserProfileStore or '
              'FirebaseCloudMessaging; that wiring belongs solely in '
              'createFirebaseNotificationService',
        );
      },
    );

    test('IBibleVersionRepository is registered in ServiceLocator', () async {
      final file = File('lib/services/service_locator.dart');
      final content = await file.readAsString();

      expect(
        content.contains('registerLazySingleton<IBibleVersionRepository>'),
        isTrue,
        reason: 'IBibleVersionRepository must be registered by interface type',
      );
    });

    test('BibleVersionRepository has no static singleton antipattern',
        () async {
      final file = File('lib/repositories/bible_version_repository.dart');
      final content = await file.readAsString();

      expect(
        content.contains('static BibleVersionRepository? _instance'),
        isFalse,
      );
      expect(
        content.contains('static BibleVersionRepository get instance'),
        isFalse,
      );
    });

    test('IUserRecencyService is registered in ServiceLocator', () async {
      final file = File('lib/services/service_locator.dart');
      final content = await file.readAsString();

      expect(
        content.contains('registerLazySingleton<IUserRecencyService>'),
        isTrue,
        reason: 'IUserRecencyService must be registered by interface type',
      );
    });

    test('UserRecencyService implements IUserRecencyService', () async {
      final file = File('lib/services/user_recency_service.dart');
      expect(await file.exists(), isTrue);
      final content = await file.readAsString();

      expect(
        content.contains(
          'class UserRecencyService implements IUserRecencyService',
        ),
        isTrue,
        reason:
            'UserRecencyService must implement IUserRecencyService interface',
      );
    });

    test('UserRecencyService has no static singleton antipattern', () async {
      final file = File('lib/services/user_recency_service.dart');
      final content = await file.readAsString();

      expect(content.contains('static UserRecencyService? _instance'), isFalse);
      expect(
        content.contains('static UserRecencyService get instance'),
        isFalse,
      );
    });

    test('IShareImageService and renderer are registered by interface',
        () async {
      final content = await File(
        'lib/services/service_locator.dart',
      ).readAsString();
      expect(content.contains('registerLazySingleton<IShareImageService>'),
          isTrue);
      expect(content.contains('registerLazySingleton<IShareImageRenderer>'),
          isTrue);

      final service = await File(
        'lib/services/share_image_service.dart',
      ).readAsString();
      expect(service.contains('static ShareImageService? _instance'), isFalse);
      expect(
          service.contains('static ShareImageService get instance'), isFalse);
    });

    test('TtsMediaHandler is registered under its interface only', () async {
      final service = await File(
        'lib/services/tts_media_handler.dart',
      ).readAsString();
      expect(service.contains('static TtsMediaHandler'), isFalse);

      final locator = await File(
        'lib/services/service_locator.dart',
      ).readAsString();
      expect(
        locator.contains('registerLazySingleton<ITtsMediaSession>'),
        isTrue,
      );
      expect(
        locator.contains('registerLazySingleton<ITtsAudioFocus>'),
        isTrue,
      );
      final focus = await File(
        'lib/services/tts_audio_focus.dart',
      ).readAsString();
      expect(focus.contains('static TtsAudioFocus'), isFalse);
      for (final page in [
        'lib/pages/bible_reader_page.dart',
        'lib/pages/devocionales_page.dart',
      ]) {
        final content = await File(page).readAsString();
        expect(content.contains('TtsMediaHandler('), isFalse, reason: page);
      }
    });
  });
}

/// Helper function to check a directory recursively for a pattern
Future<void> _checkDirectoryForPattern(
  Directory dir,
  String pattern,
  String dirName,
) async {
  final dartFiles = await dir
      .list(recursive: true)
      .where(
        (entity) =>
            entity is File &&
            entity.path.endsWith('.dart') &&
            !entity.path.contains('.skip') &&
            // Exclude this test file from the check since it contains the patterns as strings
            path.basename(entity.path) != 'no_singleton_antipatterns_test.dart',
      )
      .cast<File>()
      .toList();

  for (final file in dartFiles) {
    final content = await file.readAsString();
    if (content.contains(pattern)) {
      fail(
        'Found "$pattern" in ${file.path}. '
        'All references should be migrated to use ServiceLocator.',
      );
    }
  }
}
