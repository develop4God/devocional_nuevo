// lib/providers/devocional_provider.dart - SIMPLIFIED VERSION

import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:devocional_nuevo/controllers/audio_controller.dart'; // NEW
import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/models/devocional_model.dart';
import 'package:devocional_nuevo/providers/localization_provider.dart';
import 'package:devocional_nuevo/repositories/devocional_repository.dart';
import 'package:devocional_nuevo/services/i_analytics_service.dart';
import 'package:devocional_nuevo/services/cache_metadata_service.dart';
import 'package:devocional_nuevo/services/devocional_index_service.dart';
import 'package:devocional_nuevo/services/devocionales_tracking.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/services/i_spiritual_stats_service.dart';
import 'package:devocional_nuevo/services/tts/i_tts_service.dart';
import 'package:devocional_nuevo/utils/constants/constants.dart';
import 'package:devocional_nuevo/utils/network_error_utils.dart';
import 'package:devocional_nuevo/widgets/app_snack_bar.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart' show Provider;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:synchronized/synchronized.dart';

/// Simplified provider focused on data management only
/// Audio functionality moved to AudioController
class DevocionalProvider with ChangeNotifier {
  /// [errorMessage] value used when a load failed because the device is offline.
  static const String networkErrorKey = 'errors.network_error';

  /// Whether the last load failed because the device is offline.
  bool get isNetworkError => _errorMessage == networkErrorKey;

  // ========== CONCURRENCY PROTECTION ==========
  final _favoritesLock = Lock();

  // ========== CORE DATA ==========
  List<Devocional> _allDevocionalesForCurrentLanguage = [];
  List<Devocional> _filteredDevocionales = [];
  List<Devocional> _favoriteDevocionales = [];
  Set<String> _favoriteIds = {}; // ID-based favorites storage

  bool _isLoading = false;
  bool _isInitialized = false;
  bool _isSwitchingVersion = false;
  String? _errorMessage;
  String _selectedLanguage = 'es';
  String _selectedVersion = 'RVR1960';
  bool _showInvitationDialog = true;

  // Session-based telemetry throttle flags
  bool _hasFiredMismatchTelemetry = false;

  // ========== SERVICES ==========
  // Resolved lazily so constructing the provider never requires the locator
  // to know the stats service; it is only needed once stats are touched.
  final ISpiritualStatsService? _injectedStatsService;
  late final ISpiritualStatsService _statsService =
      _injectedStatsService ?? getService<ISpiritualStatsService>();
  AudioController?
      _audioController; // nullable to allow disabling audio in tests
  Set<String> _lastRestoredReadIds = {}; // Store read IDs from last restore

  // ========== OFFLINE FUNCTIONALITY ==========
  bool _isDownloading = false;
  String? _downloadStatus;
  bool _isOfflineMode = false;

  // ========== CACHE INVALIDATION ==========
  // Note: DevocionalIndexService and CacheMetadataService are injected into
  // DevocionalRepositoryImpl when constructing the default repository.
  // The provider no longer accesses them directly.

  // ========== REPOSITORY ==========
  late final DevocionalRepository _devocionalRepository;

  // ========== READING TRACKER ==========
  final ReadingTracker _readingTracker = ReadingTracker();

  // ========== GETTERS ==========
  List<Devocional> get devocionales => _filteredDevocionales;

  /// All devotionals loaded for the selected language, including entries that
  /// are outside the main reader's filtered date range.
  List<Devocional> get allDevocionalesForCurrentLanguage =>
      List.unmodifiable(_allDevocionalesForCurrentLanguage);

  bool get isLoading => _isLoading;

  bool get isSwitchingVersion => _isSwitchingVersion;

  String? get errorMessage => _errorMessage;

  String get selectedLanguage => _selectedLanguage;

  String get selectedVersion => _selectedVersion;
  Set<String> get favoriteIds => Set.unmodifiable(_favoriteIds);

  List<Devocional> get favoriteDevocionales => _favoriteDevocionales;

  bool get showInvitationDialog => _showInvitationDialog;

  // Offline getters
  bool get isDownloading => _isDownloading;

  String? get downloadStatus => _downloadStatus;

  bool get isOfflineMode => _isOfflineMode;

  // Audio getters (delegates to AudioController)
  AudioController get audioController => _audioController!;

  bool get isAudioPlaying => _audioController!.isPlaying;

  bool get isAudioPaused => _audioController!.isPaused;

  String? get currentPlayingDevocionalId =>
      _audioController!.currentDevocionalId;

  bool isDevocionalPlaying(String devocionalId) =>
      _audioController!.isDevocionalPlaying(devocionalId);

  // Reading tracker getters
  int get currentReadingSeconds => _readingTracker.currentReadingSeconds;

  double get currentScrollPercentage => _readingTracker.currentScrollPercentage;

  String? get currentTrackedDevocionalId =>
      _readingTracker.currentTrackedDevocionalId;

  // Read devotional IDs from last restore (for backup/restore coordination)
  Set<String> get lastRestoredReadIds => _lastRestoredReadIds;

  // Supported languages - Updated to include Chinese, Hindi and German
  static const List<String> _supportedLanguages = [
    'es',
    'en',
    'pt',
    'fr',
    'ja',
    'zh', // Add Chinese
    'hi', // Add Hindi
    'de', // Add German
    'ar', // Add Arabic
    'fil', // Add Filipino
  ];
  static const String _fallbackLanguage = 'es';

  List<String> get supportedLanguages => List.from(_supportedLanguages);

  // Get available Bible versions for current language
  List<String> get availableVersions {
    return Constants.bibleVersionsByLanguage[_selectedLanguage] ?? ['RVR1960'];
  }

  // Get available versions for a specific language
  List<String> getVersionsForLanguage(String language) {
    return Constants.bibleVersionsByLanguage[language] ?? [];
  }

  // ========== CONSTRUCTOR ==========
  DevocionalProvider({
    http.Client? httpClient,
    bool enableAudio = true,
    DevocionalIndexService? devocionalIndexService,
    CacheMetadataService? cacheMetadataService,
    DevocionalRepository? devocionalRepository,
    ISpiritualStatsService? statsService,
  })  : assert(
          enableAudio || !kReleaseMode,
          'Audio must not be disabled in release builds',
        ),
        httpClient = httpClient ?? http.Client(),
        _injectedStatsService = statsService {
    debugPrint('🏗️ Provider: Constructor iniciado');

    // Inject devocional repository.
    // When devocionalRepository is not provided, resolve from service locator.
    _devocionalRepository =
        devocionalRepository ?? getService<DevocionalRepository>();

    // Initialize audio controller with DI if enabled
    if (enableAudio) {
      _audioController = AudioController(getService<ITtsService>());
      _audioController!.initialize();

      // Listen to audio controller changes and relay to our listeners
      _audioController!.addListener(_onAudioStateChanged);
    }

    debugPrint('✅ Provider: Constructor completado');
  }

  final http.Client httpClient;

  bool? get isSpeaking => null;

  /// Handle audio state changes
  void _onAudioStateChanged() {
    // Simply relay the change to our listeners
    // This keeps the main provider reactive to audio changes
    notifyListeners();
  }

  // ========== INITIALIZATION ==========
  Future<void> initializeData() async {
    if (_isLoading) return waitUntilLoaded();

    _isLoading = true;
    _errorMessage = null;

    try {
      final prefs = await SharedPreferences.getInstance();
      String deviceLanguage = PlatformDispatcher.instance.locale.languageCode;
      debugPrint('🌍 [INIT] Device language: $deviceLanguage');

      String savedLanguage =
          prefs.getString('selectedLanguage') ?? deviceLanguage;
      debugPrint(
        '🌍 [INIT] Saved language preference: ${prefs.getString('selectedLanguage')} (raw), using: $savedLanguage',
      );

      _selectedLanguage = _getSupportedLanguageWithFallback(savedLanguage);
      debugPrint(
        '🌍 [INIT] Supported language resolved: $_selectedLanguage (from $savedLanguage)',
      );

      if (_selectedLanguage != savedLanguage) {
        debugPrint(
          '🌍 [INIT] Language not supported, saving fallback: $_selectedLanguage',
        );
        await prefs.setString('selectedLanguage', _selectedLanguage);
      }

      // Set default version based on selected language
      String savedVersion = prefs.getString('selectedVersion') ?? '';
      String defaultVersion =
          Constants.defaultVersionByLanguage[_selectedLanguage] ?? 'RVR1960';
      debugPrint(
        '🌍 [INIT] Selected language: $_selectedLanguage, default version: $defaultVersion',
      );

      // CRITICAL FIX: Validate that saved version is valid for current language
      // This prevents language/version mismatches (e.g., Spanish + Hindi version)
      List<String> validVersions =
          Constants.bibleVersionsByLanguage[_selectedLanguage] ?? ['RVR1960'];

      if (savedVersion.isNotEmpty && validVersions.contains(savedVersion)) {
        _selectedVersion = savedVersion;
      } else {
        // Invalid version for this language, reset to default
        _selectedVersion = defaultVersion;
        await prefs.setString('selectedVersion', defaultVersion);
        debugPrint(
          '⚠️ Version "$savedVersion" not valid for language "$_selectedLanguage", reset to "$defaultVersion"',
        );
      }

      await _loadFavorites();
      await _loadInvitationDialogPreference();
      debugPrint(
        '🌍 [INIT] About to fetch devotionals for language: $_selectedLanguage, version: $_selectedVersion',
      );
      await _fetchAllDevocionalesForLanguage(deferUncachedLaterYears: true);
    } catch (e) {
      _errorMessage = 'devotionals.generic_error';
      debugPrint('Error en initializeData: $e');
      notifyListeners();
    } finally {
      _isLoading = false;
      _isInitialized = true;
      // Notify after isLoading=false so waitUntilLoaded() Completer can resolve.
      notifyListeners();
    }
  }

  /// Completes when [isLoading] transitions to false.
  /// Safe to call when already idle — completes immediately.
  ///
  /// Deliberately has no clock. A slow link can legitimately take longer than
  /// any fixed window, and a fixed timeout here turned slow-but-successful
  /// loads into the page error state. Termination is guaranteed by progress
  /// based guards instead: the repository fails any request that stops
  /// receiving bytes (idle timeout, not total time), and the fetch `finally`
  /// always clears [isLoading], so a failed load completes this future too.
  Future<void> waitUntilLoaded() {
    if (!_isLoading) return Future.value();
    final completer = Completer<void>();
    void listener() {
      if (!_isLoading) {
        removeListener(listener);
        if (!completer.isCompleted) completer.complete();
      }
    }

    addListener(listener);
    return completer.future;
  }

  /// Unlike [waitUntilLoaded], this keeps a timeout on purpose: its callers
  /// (backup flows) have a safe fallback and simply defer the backup.
  Future<void> waitUntilInitialized() {
    if (_isInitialized) return Future.value();
    final completer = Completer<void>();
    void listener() {
      if (_isInitialized) {
        removeListener(listener);
        if (!completer.isCompleted) completer.complete();
      }
    }

    addListener(listener);
    return completer.future.timeout(
      Constants.devocionalProviderWaitTimeout,
      onTimeout: () {
        removeListener(listener);
        throw TimeoutException(
          'Provider initialization timed out after '
          '${Constants.devocionalProviderWaitTimeout.inSeconds}s',
        );
      },
    );
  }

  String _getSupportedLanguageWithFallback(String requestedLanguage) {
    if (_supportedLanguages.contains(requestedLanguage)) {
      return requestedLanguage;
    }
    return _fallbackLanguage;
  }

  // ========== AUDIO METHODS (DELEGATES) ==========
  Future<void> playDevotional(Devocional devocional) async {
    debugPrint('🎵 Provider: playDevotional llamado para ${devocional.id}');
    // Update TTS language context before playing
    _audioController!.ttsService.setLanguageContext(
      _selectedLanguage,
      _selectedVersion,
    );
    await _audioController!.playDevotional(devocional);
  }

  Future<void> pauseAudio() async {
    await _audioController!.pause();
  }

  Future<void> resumeAudio() async {
    await _audioController!.resume();
  }

  Future<void> stopAudio() async {
    await _audioController!.stop();
  }

  Future<void> toggleAudioPlayPause(Devocional devocional) async {
    await _audioController!.togglePlayPause(devocional);
  }

  Future<List<String>> getAvailableLanguages() async {
    return await _audioController!.getAvailableLanguages();
  }

  Future<List<String>> getAvailableVoices() async {
    return await _audioController!.getAvailableVoices();
  }

  Future<List<String>> getVoicesForLanguage(String language) async {
    return await _audioController!.getVoicesForLanguage(language);
  }

  Future<void> assignDefaultVoiceForLanguage(String languageCode) async {
    await _audioController!.assignDefaultVoiceForLanguage(languageCode);
  }

  Future<void> setTtsLanguage(String language) async {
    await _audioController!.setLanguage(language);
  }

  Future<void> setTtsVoice(Map<String, String> voice) async {
    await _audioController!.setVoice(voice);
  }

  Future<void> setTtsSpeechRate(double rate) async {
    await _audioController!.setSpeechRate(rate);
  }

  // ========== READING TRACKING (DELEGATES) ==========
  void startDevocionalTracking(
    String devocionalId, {
    ScrollController? scrollController,
  }) {
    _readingTracker.startTracking(
      devocionalId,
      scrollController: scrollController,
    );
  }

  void pauseTracking() {
    _readingTracker.pause();
  }

  void resumeTracking() {
    _readingTracker.resume();
  }

  Future<void> recordDevocionalRead(String devocionalId) async {
    final trackingData = _readingTracker.finalize(devocionalId);
    developer.log(
      '[PROVIDER] Finalizando tracking para: $devocionalId, tiempo: \\${trackingData.readingTime}s, scroll: \\${(trackingData.scrollPercentage * 100).toStringAsFixed(1)}%',
      name: 'DevocionalProvider',
    );

    try {
      final analytics = getService<IAnalyticsService>();
      await analytics.logCustomEvent(
        eventName: 'devotional_bloc_success',
        parameters: {'devocional_id': devocionalId},
      );
    } catch (e, stack) {
      try {
        await FirebaseCrashlytics.instance.recordError(
          e,
          stack,
          reason: 'BLoC tracking mode failed',
        );
      } catch (_) {
        // Diagnostic-only; never let a Crashlytics failure propagate to the
        // caller of recordDevocionalRead().
      }
    }

    try {
      await _statsService.recordDevocionalRead(
        devocionalId: devocionalId,
        favoritesCount: _favoriteDevocionales.length,
        readingTimeSeconds: trackingData.readingTime,
        scrollPercentage: trackingData.scrollPercentage,
      );
      developer.log(
        '[PROVIDER] Devocional guardado en stats: $devocionalId',
        name: 'DevocionalProvider',
      );
      debugPrint('✅ Recorded devotional read: $devocionalId');
      notifyListeners();
    } catch (e) {
      developer.log(
        '[PROVIDER] Error guardando devocional: $e',
        name: 'DevocionalProvider',
      );
      debugPrint('❌ Error recording devotional read: $e');
    }
  }

  /// Registra que un devocional fue escuchado (para TTS)
  Future<String> recordDevocionalHeard(
    String devocionalId,
    double listenedPercentage,
    BuildContext context,
  ) async {
    try {
      // Usar el tracking unificado para registrar y verificar milestone
      await DevocionalesTracking().recordDevocionalHeard(
        devocionalId,
        listenedPercentage,
      );
      // Obtener stats actualizados tras registrar 'heard'
      final stats = await _statsService.getStats();
      notifyListeners(); // Notificar a la UI de cualquier cambio
      if (stats.readDevocionalIds.contains(devocionalId)) {
        // Si ya está en la lista de leídos/escuchados => ya fue registrado
        return 'ya_registrado';
      } else {
        // Si no está, asumimos que el registro fue guardado correctamente
        return 'guardado';
      }
    } catch (e) {
      debugPrint('❌ Error recording devotional heard: $e');
      return 'error';
    }
  }

  // ========== DATA LOADING ==========

  /// Crashlytics breadcrumb for the per-year fetch loop, so a startup-timeout
  /// event can show which year was in flight. Never lets a logging failure
  /// (e.g. Crashlytics not yet available) break the actual fetch.
  void _logFetchBreadcrumb(String message) {
    try {
      FirebaseCrashlytics.instance.log(message);
    } catch (_) {
      // Diagnostic-only; never let this affect the real fetch flow.
    }
  }

  /// True when this year's file is already on disk (even if stale).
  /// A failed check counts as "not cached" so callers keep the blocking path.
  Future<bool> _isYearCachedLocally(int year) async {
    try {
      final status = await _devocionalRepository.checkCacheStatus(
        year,
        _selectedLanguage,
        _selectedVersion,
      );
      return status.hasLocal;
    } catch (_) {
      return false;
    }
  }

  /// Years skipped by the last startup load because they were not on disk.
  List<int> _deferredYears = [];

  /// Downloads the years skipped at startup so they are cached for the next
  /// launch. Sequential and failure-tolerant; the in-memory list is left
  /// untouched because a list change resets the reading position.
  Future<void> prefetchDeferredYears() async {
    final years = _deferredYears;
    _deferredYears = [];
    for (final year in years) {
      _logFetchBreadcrumb(
        'DevocionalProvider: deferred fetchAll(year=$year) starting',
      );
      try {
        final fetched = await _devocionalRepository.fetchAll(
          year,
          _selectedLanguage,
          _selectedVersion,
        );
        _logFetchBreadcrumb(
          'DevocionalProvider: deferred fetchAll(year=$year) done, '
          '${fetched.length} devotionals',
        );
      } catch (e) {
        _logFetchBreadcrumb(
          'DevocionalProvider: deferred fetchAll(year=$year) failed: $e',
        );
      }
    }
  }

  /// Runs [prefetchDeferredYears] once [predecessor] completes, so the
  /// download never competes with the work the user is waiting on.
  Future<void> prefetchDeferredYearsAfter(Future<void> predecessor) =>
      predecessor.whenComplete(prefetchDeferredYears);

  /// When [deferUncachedLaterYears] is set (startup only) and an earlier year
  /// was already served from disk, later years missing from disk are not
  /// awaited — see [prefetchDeferredYears]. A fresh install or restored
  /// history has nothing cached, so it still waits for every year.
  Future<void> _fetchAllDevocionalesForLanguage({
    bool deferUncachedLaterYears = false,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    _isOfflineMode = false;
    debugPrint(
      '📚 [FETCH] Starting to fetch devotionals for language=$_selectedLanguage, version=$_selectedVersion',
    );
    notifyListeners();

    try {
      final List<int> yearsToLoad =
          await _devocionalRepository.getAvailableYears();
      debugPrint('📚 [FETCH] Years to load: $yearsToLoad');
      final List<Devocional> allDevocionales = [];
      final List<int> deferredYears = [];
      var hasCachedYear = false;
      // wasLastFetchOffline reflects only the latest fetchAll, so collect it
      // per year: a later year must not hide an earlier network failure.
      var anyYearFetchOffline = false;

      // Ascending, so a deferred year always sorts after every loaded year and
      // the reading position (a list index) cannot shift.
      for (final year in [...yearsToLoad]..sort()) {
        final bool cachedLocally =
            deferUncachedLaterYears && await _isYearCachedLocally(year);
        if (deferUncachedLaterYears && hasCachedYear && !cachedLocally) {
          deferredYears.add(year);
          _logFetchBreadcrumb(
            'DevocionalProvider: fetchAll(year=$year) deferred, not cached',
          );
          continue;
        }
        debugPrint(
          '📚 [FETCH] Fetching year $year for language=$_selectedLanguage, version=$_selectedVersion',
        );
        _logFetchBreadcrumb(
            'DevocionalProvider: fetchAll(year=$year) starting');
        final List<Devocional> yearDevocionales = await _devocionalRepository
            .fetchAll(year, _selectedLanguage, _selectedVersion);
        anyYearFetchOffline =
            anyYearFetchOffline || _devocionalRepository.wasLastFetchOffline;
        _logFetchBreadcrumb(
          'DevocionalProvider: fetchAll(year=$year) done, '
          '${yearDevocionales.length} devotionals',
        );
        debugPrint(
          '📚 [FETCH] Year $year returned ${yearDevocionales.length} devotionals',
        );
        allDevocionales.addAll(yearDevocionales);
        if (cachedLocally && yearDevocionales.isNotEmpty) hasCachedYear = true;
      }
      _deferredYears = deferredYears;

      // ── Offline mode: index unreachable or a year failed on the network ──
      _isOfflineMode =
          anyYearFetchOffline || _devocionalRepository.wasLastFetchOffline;

      if (allDevocionales.isEmpty) {
        // CRITICAL FIX: If no devotionals found for selected language, try fallback language
        if (_selectedLanguage != _fallbackLanguage) {
          debugPrint(
            '⚠️ No devotionals available for language "$_selectedLanguage", trying fallback to "$_fallbackLanguage"',
          );

          for (final year in yearsToLoad) {
            try {
              final String url = Constants.getDevocionalesApiUrlMultilingual(
                year,
                _fallbackLanguage,
                Constants.defaultVersionByLanguage[_fallbackLanguage] ??
                    'RVR1960',
              );
              debugPrint('🔄 Fallback: Requesting URL: $url');
              final response = await httpClient
                  .get(Uri.parse(url))
                  .timeout(Constants.devocionalFetchTimeout);

              if (response.statusCode == 200) {
                final String responseBody = utf8.decode(response.bodyBytes);
                final Map<String, dynamic> data = json.decode(responseBody);
                final Map<String, dynamic>? languageRoot =
                    data['data'] as Map<String, dynamic>?;
                final Map<String, dynamic>? languageData =
                    languageRoot?[_fallbackLanguage] as Map<String, dynamic>?;
                if (languageData != null) {
                  final List<Devocional> yearDevocionales =
                      _parseFallbackLanguageData(languageData);
                  if (yearDevocionales.isNotEmpty) {
                    allDevocionales.addAll(yearDevocionales);
                    debugPrint(
                      '✅ Loaded ${yearDevocionales.length} devotionals from fallback language for year $year',
                    );
                  }
                }
              }
            } catch (e) {
              debugPrint('⚠️ Error loading fallback for year $year: $e');
            }
          }

          if (allDevocionales.isNotEmpty) {
            _errorMessage =
                'Content not available in selected language. Showing $_fallbackLanguage instead.';
            debugPrint('✅ Using fallback language: $_fallbackLanguage');
          }
        }

        if (allDevocionales.isEmpty) {
          // The repository swallows per-year network failures into an empty
          // list, so its offline verdict is the only signal here.
          _isOfflineMode =
              anyYearFetchOffline || _devocionalRepository.wasLastFetchOffline;
          throw _isOfflineMode
              ? const SocketException(
                  'No devotionals loaded: network unreachable',
                )
              : Exception('No devotionals loaded from any year');
        }
      }

      allDevocionales.sort((a, b) => a.date.compareTo(b.date));
      _allDevocionalesForCurrentLanguage = allDevocionales;
      _errorMessage = null;
      _filterDevocionalesByVersion();

      debugPrint(
        '✅ Successfully loaded devotionals from years: ${yearsToLoad.toList()}',
      );
    } catch (e) {
      _errorMessage = isTransientNetworkError(e)
          ? networkErrorKey
          : 'devotionals.generic_error';
      _allDevocionalesForCurrentLanguage = [];
      _filteredDevocionales = [];
      debugPrint('Error en _fetchAllDevocionalesForLanguage: $e');
      notifyListeners();
    } finally {
      _isLoading = false;
      // Notify after isLoading=false so waitUntilLoaded() Completer can resolve.
      notifyListeners();
    }
  }

  /// Parses fallback language data — used when primary language has no content.
  List<Devocional> _parseFallbackLanguageData(
    Map<String, dynamic> languageData,
  ) {
    final List<Devocional> loaded = [];
    languageData.forEach((dateKey, dateValue) {
      if (dateValue is List) {
        for (var devocionalJson in dateValue) {
          try {
            loaded.add(
              Devocional.fromJson(devocionalJson as Map<String, dynamic>),
            );
          } catch (e) {
            debugPrint('Error parsing fallback devotional for $dateKey: $e');
          }
        }
      }
    });
    return loaded;
  }

  void _filterDevocionalesByVersion() {
    _filteredDevocionales = _devocionalRepository.filterByVersion(
      _allDevocionalesForCurrentLanguage,
      _selectedVersion,
    );

    if (_filteredDevocionales.isEmpty &&
        _allDevocionalesForCurrentLanguage.isNotEmpty) {
      _errorMessage = 'devotionals.generic_error';
      debugPrint(
        '🚨 [FILTER] Version mismatch — selected: $_selectedVersion, '
        'available versions: ${_allDevocionalesForCurrentLanguage.map((d) => d.version).toSet().toList()}',
      );
    } else if (_allDevocionalesForCurrentLanguage.isEmpty) {
      _errorMessage = 'devotionals.generic_error';
    } else {
      _errorMessage = null;
    }

    _syncFavoritesWithLoadedDevotionals();
    notifyListeners();
  }

  // ========== LANGUAGE & VERSION SETTINGS ==========
  Future<void> setSelectedLanguage(
    String language,
    BuildContext? context,
  ) async {
    String supportedLanguage = _getSupportedLanguageWithFallback(language);

    if (_selectedLanguage != supportedLanguage) {
      _selectedLanguage = supportedLanguage;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('selectedLanguage', supportedLanguage);

      // Defensive: ensure version is valid for the new language
      List<String> versions =
          Constants.bibleVersionsByLanguage[supportedLanguage] ?? ['RVR1960'];
      String defaultVersion =
          Constants.defaultVersionByLanguage[supportedLanguage] ??
              versions.first;
      if (!versions.contains(_selectedVersion)) {
        _selectedVersion = defaultVersion;
        await prefs.setString('selectedVersion', defaultVersion);
      }

      // Update UI locale/translations via LocalizationProvider
      if (context != null && context.mounted) {
        final localizationProvider = Provider.of<LocalizationProvider>(
          context,
          listen: false,
        );
        await localizationProvider.changeLanguage(supportedLanguage);
      }

      // Update TTS language context immediately
      if (_audioController != null) {
        _audioController!.ttsService.setLanguageContext(
          _selectedLanguage,
          _selectedVersion,
        );
      }

      if (language != supportedLanguage) {
        debugPrint(
          'Language $language not available, using $supportedLanguage',
        );
      }

      await _fetchAllDevocionalesForLanguage();
    }
  }

  Future<void> setSelectedVersion(String version) async {
    if (_selectedVersion != version) {
      final previousVersion = _selectedVersion;
      _isSwitchingVersion = true;
      notifyListeners();

      try {
        _selectedVersion = version;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('selectedVersion', version);
        // Actualizar el contexto de TTS al cambiar la versión
        if (_audioController != null) {
          _audioController!.ttsService.setLanguageContext(
            _selectedLanguage,
            _selectedVersion,
          );
        }
        await _fetchAllDevocionalesForLanguage();

        if (_allDevocionalesForCurrentLanguage.isEmpty &&
            _errorMessage != null) {
          // Fetch failed (e.g. no network): revert to the previously
          // selected version instead of leaving the UI on an unavailable one.
          final fetchErrorMessage = _errorMessage;
          _selectedVersion = previousVersion;
          await prefs.setString('selectedVersion', previousVersion);
          if (_audioController != null) {
            _audioController!.ttsService.setLanguageContext(
              _selectedLanguage,
              _selectedVersion,
            );
          }
          await _fetchAllDevocionalesForLanguage();
          // Only report the original failure if reverting actually recovered
          // valid content; otherwise keep the revert fetch's own error so a
          // second, different failure isn't masked by the first one's message.
          if (_allDevocionalesForCurrentLanguage.isNotEmpty) {
            _errorMessage = fetchErrorMessage;
          }
        }
      } finally {
        _isSwitchingVersion = false;
        notifyListeners();
      }
    }
  }

  /// Refresh devotionals from the current branch (used in debug mode).
  /// Resets the repository cache and re-fetches all devotionals.
  /// This is called when switching branches in the debug page.
  Future<void> refreshDevocionals() async {
    debugPrint('🔄 [Provider] Refreshing devotionals from current branch');
    _devocionalRepository.resetCache();
    await _fetchAllDevocionalesForLanguage();
  }

  // ========== FAVORITES MANAGEMENT ==========
  Future<void> _loadFavorites() async {
    await _favoritesLock.synchronized(() async {
      final prefs = await SharedPreferences.getInstance();
      final String? favoriteIdsJson = prefs.getString('favorite_ids');

      if (favoriteIdsJson != null) {
        try {
          final List<dynamic> decodedList = json.decode(favoriteIdsJson);
          _favoriteIds = decodedList.cast<String>().toSet();
          developer.log(
            '⭐FAVORITES_LOAD: ${_favoriteIds.length} IDs loaded',
            name: 'Favorites',
          );
        } catch (e) {
          developer.log(
            '❌FAVORITES_ERROR: Failed decoding favorite_ids: $e',
            name: 'Favorites',
          );
          _favoriteIds = {};
        }
      } else {
        // Legacy migration fallback
        final String? favoritesJson = prefs.getString('favorites');
        if (favoritesJson != null) {
          try {
            final List<dynamic> decodedList = json.decode(favoritesJson);
            final int totalLegacy = decodedList.length;

            _favoriteIds = decodedList
                .map(
                  (item) =>
                      Devocional.fromJson(item as Map<String, dynamic>).id,
                )
                .where((id) => id.isNotEmpty)
                .toSet();

            final int migrated = _favoriteIds.length;
            final int dropped = totalLegacy - migrated;

            // Save migrated favorites (will acquire lock internally)
            await _saveFavoritesInternal();

            // Clean up legacy key after successful migration
            if (_favoriteIds.isNotEmpty) {
              await prefs.remove('favorites');
              developer.log(
                '⭐FAVORITES_CLEANUP: Legacy key removed',
                name: 'Favorites',
              );
            }

            developer.log(
              '⭐FAVORITES_MIGRATE: $migrated migrated from legacy (dropped: $dropped)',
              name: 'Favorites',
            );

            // Log telemetry for migration
            try {
              final analytics = getService<IAnalyticsService>();

              // Log migration success
              analytics.logCustomEvent(
                eventName: 'favorites_migration_success',
                parameters: {
                  'total_legacy': totalLegacy,
                  'migrated': migrated,
                  'dropped': dropped,
                },
              );

              // Log data loss if any IDs were dropped
              if (dropped > 0) {
                analytics.logCustomEvent(
                  eventName: 'favorites_migration_data_loss',
                  parameters: {
                    'total_legacy': totalLegacy,
                    'migrated': migrated,
                    'dropped': dropped,
                  },
                );
                developer.log(
                  '⚠️FAVORITES_WARN: Migration data loss - $dropped favorites had empty IDs',
                  name: 'Favorites',
                );
              }
            } catch (e) {
              developer.log(
                '❌FAVORITES_ERROR: Failed to send migration telemetry: $e',
                name: 'Favorites',
              );
            }
          } catch (e) {
            developer.log(
              '❌FAVORITES_ERROR: Failed loading legacy favorites: $e',
              name: 'Favorites',
            );
            _favoriteIds = {};

            // Log migration failure
            try {
              final analytics = getService<IAnalyticsService>();
              analytics.logCustomEvent(
                eventName: 'favorites_migration_failure',
                parameters: {'error': e.toString()},
              );
            } catch (analyticsError) {
              developer.log(
                '❌FAVORITES_ERROR: Failed to send migration failure telemetry: $analyticsError',
                name: 'Favorites',
              );
            }
          }
        } else {
          developer.log(
            '⭐FAVORITES_LOAD: New user, no favorites',
            name: 'Favorites',
          );
        }
      }
    });
  }

  /// Internal save method that assumes lock is already held
  Future<void> _saveFavoritesInternal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('favorite_ids', json.encode(_favoriteIds.toList()));
      developer.log(
        '⭐FAVORITES_SAVE: ${_favoriteIds.length} IDs saved',
        name: 'Favorites',
      );

      // Optional: persist a local schema version for favorites to allow
      // future migrations to detect and upgrade stored format.
      try {
        await prefs.setInt(
          'favorites_schema_version',
          Constants.favoritesSchemaVersion,
        );
      } catch (e) {
        developer.log(
          '❌FAVORITES_ERROR: Failed to set favorites_schema_version: $e',
          name: 'Favorites',
        );
      }
    } catch (e) {
      developer.log('❌FAVORITES_ERROR: Save failed: $e', name: 'Favorites');
      rethrow;
    }
  }

  Future<void> _saveFavorites() async {
    await _favoritesLock.synchronized(() async {
      await _saveFavoritesInternal();
    });
  }

  /// Public helper: persist current favorites to SharedPreferences.
  /// This is intentionally a thin wrapper around [_saveFavorites] so tests
  /// can call it without relying on UI interactions.
  Future<void> saveFavorites() async {
    await _saveFavorites();
  }

  /// Public helper: add a favorite ID programmatically (no UI) and persist it.
  /// Useful for unit tests or programmatic changes that don't need SnackBars.
  Future<void> addFavoriteId(String id) async {
    if (id.isEmpty) return;

    int count = 0;
    bool wasAdded = false;

    await _favoritesLock.synchronized(() async {
      // Check for duplicates to avoid unnecessary saves
      if (_favoriteIds.contains(id)) {
        return;
      }
      _favoriteIds.add(id);
      wasAdded = true;
      // Keep _favoriteDevocionales in sync only if possible; for tests we only
      // need the persisted IDs and schema version.
      count = _favoriteIds.length;
      await _saveFavoritesInternal();
    });

    // Update stats outside lock to avoid blocking critical section
    if (wasAdded) {
      _statsService.updateFavoritesCount(count);
      notifyListeners();
    }
  }

  void _syncFavoritesWithLoadedDevotionals() {
    if (_favoriteIds.isEmpty || _allDevocionalesForCurrentLanguage.isEmpty) {
      _favoriteDevocionales = [];
      return;
    }

    _favoriteDevocionales = _allDevocionalesForCurrentLanguage
        .where((d) => _favoriteIds.contains(d.id))
        .toList();
    final foundIds = _favoriteDevocionales.map((d) => d.id).toSet();
    final orphanIds =
        _favoriteIds.where((id) => !foundIds.contains(id)).toList();
    if (orphanIds.isNotEmpty) {
      developer.log('⭐FAVORITES_ORPHAN: $orphanIds', name: 'Favorites');
    }

    developer.log(
      '⭐FAVORITES_SYNC: ${_favoriteDevocionales.length} synced from ${_favoriteIds.length} IDs',
      name: 'Favorites',
    );

    // Optional telemetry: detect and report mismatch between stored IDs and
    // the devotionals actually found for the current language/version.
    // Use session-based throttling to prevent analytics flooding
    if (_favoriteIds.length != _favoriteDevocionales.length &&
        !_hasFiredMismatchTelemetry) {
      _hasFiredMismatchTelemetry = true;
      try {
        final analytics = getService<IAnalyticsService>();
        analytics.logCustomEvent(
          eventName: 'favorites_id_mismatch',
          parameters: {
            'favorite_ids_count': _favoriteIds.length,
            'favorite_devocionales_count': _favoriteDevocionales.length,
            'language': _selectedLanguage,
            'version': _selectedVersion,
          },
        );
        developer.log(
          '[PROVIDER] favorites_id_mismatch logged: ids=${_favoriteIds.length}, found=${_favoriteDevocionales.length}',
          name: 'DevocionalProvider',
        );
      } catch (e) {
        developer.log(
          '❌FAVORITES_ERROR: Failed to send favorites mismatch telemetry: $e',
          name: 'Favorites',
        );
      }
    } else if (_favoriteIds.length != _favoriteDevocionales.length) {
      developer.log(
        '⚠️FAVORITES_WARN: Mismatch persists (throttled)',
        name: 'Favorites',
      );
    }
  }

  bool isFavorite(Devocional devocional) {
    return _favoriteIds.contains(devocional.id);
  }

  /// Toggle favorite status for a devotional
  /// Returns true if favorite was added, false if removed
  /// Throws an exception if the operation fails
  Future<bool> toggleFavorite(String id) async {
    if (id.isEmpty) {
      developer.log(
        '❌FAVORITES_ERROR: Cannot toggle favorite with empty ID',
        name: 'Favorites',
      );
      throw ArgumentError('Cannot toggle favorite with empty ID');
    }

    return await _favoritesLock.synchronized(() async {
      try {
        final wasAdded = !_favoriteIds.contains(id);

        if (wasAdded) {
          _favoriteIds.add(id);
          final dev = _allDevocionalesForCurrentLanguage
              .where((d) => d.id == id)
              .firstOrNull;
          if (dev != null) {
            _favoriteDevocionales.add(dev);
          }
        } else {
          _favoriteIds.remove(id);
          _favoriteDevocionales.removeWhere((d) => d.id == id);
        }

        final count = _favoriteIds.length;
        await _saveFavoritesInternal();

        // Update stats outside lock to avoid blocking critical section
        _statsService.updateFavoritesCount(count);
        notifyListeners();

        return wasAdded;
      } catch (e, stack) {
        developer.log(
          'Failed to toggle favorite',
          error: e,
          stackTrace: stack,
          name: 'Favorites',
        );
        rethrow; // Let UI handle
      }
    });
  }

  /// Legacy method for backwards compatibility with BuildContext
  /// Wraps the new toggleFavorite and shows SnackBar messages
  @Deprecated('Use toggleFavorite(String id) instead')
  void toggleFavoriteWithContext(
    Devocional devocional,
    BuildContext context,
  ) async {
    if (devocional.id.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se puede guardar devocional sin ID'),
            duration: Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    try {
      final wasAdded = await toggleFavorite(devocional.id);
      if (!context.mounted) return;

      AppSnackBar.show(
        context,
        wasAdded
            ? 'devotionals_page.added_to_favorites'.tr()
            : 'devotionals_page.removed_from_favorites'.tr(),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('errors.update_favorite_failed'.tr())),
      );
    }
  }

  /// Reload favorites from SharedPreferences after restore
  /// This method is called after backup restoration to sync the provider
  /// state with the updated SharedPreferences data
  Future<void> reloadFavoritesFromStorage() async {
    try {
      await _loadFavorites();
      await _favoritesLock.synchronized(() async {
        _syncFavoritesWithLoadedDevotionals();
      });
      notifyListeners(); // Notifica a todos los Consumers (FavoritesPage)
      developer.log(
        '⭐FAVORITES_LOAD: Favorites reloaded from storage after restore',
        name: 'Favorites',
      );
    } catch (e) {
      developer.log(
        '❌FAVORITES_ERROR: Error reloading favorites from storage: $e',
        name: 'Favorites',
      );
    }
  }

  /// Reload spiritual stats from SharedPreferences after restore.
  ///
  /// Must be called immediately after a backup restore so that any widget
  /// listening to [DevocionalProvider] rebuilds with the newly-restored
  /// read/heard devotional IDs and streak data.
  ///
  /// [SpiritualStatsService.getStats()] reads from SharedPreferences on every
  /// call, so calling [notifyListeners] here is sufficient to propagate the
  /// restored data to all dependent widgets in the same frame.
  Future<void> reloadSpiritualStatsFromStorage() async {
    try {
      final stats = await _statsService.getStats();
      _lastRestoredReadIds = stats.readDevocionalIds.toSet();

      debugPrint('📊 [PROVIDER] === reloadSpiritualStatsFromStorage ===');
      debugPrint(
        '📊 [PROVIDER] Read devotional IDs restored: ${stats.readDevocionalIds.length}',
      );
      debugPrint('📊 [PROVIDER] Read IDs: ${stats.readDevocionalIds}');
      debugPrint(
        '📊 [PROVIDER] Total devotionals read: ${stats.totalDevocionalesRead}',
      );
      debugPrint('📊 [PROVIDER] Current streak: ${stats.currentStreak}');
      debugPrint(
        '📊 [PROVIDER] Favorites count in stats: ${stats.favoritesCount}',
      );

      notifyListeners(); // Triggers widget rebuilds — widgets re-read stats via getStats()

      developer.log(
        '📊 [PROVIDER] Spiritual stats refreshed: ${stats.readDevocionalIds.length} '
        'read IDs, streak=${stats.currentStreak}',
        name: 'DevocionalProvider',
      );
    } catch (e) {
      developer.log(
        '❌ [PROVIDER] Error reloading spiritual stats from storage: $e',
        name: 'DevocionalProvider',
      );
    }
  }

  /// Reload selected bible version from SharedPreferences after restore.
  Future<void> reloadVersionFromStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('selectedVersion') ?? '';
      final available =
          Constants.bibleVersionsByLanguage[_selectedLanguage] ?? ['RVR1960'];
      final version = (saved.isNotEmpty && available.contains(saved))
          ? saved
          : available.first;

      if (version != _selectedVersion) {
        _selectedVersion = version;
        await _loadFavorites();
        _audioController?.ttsService.setLanguageContext(
          _selectedLanguage,
          _selectedVersion,
        );
        debugPrint('[PROVIDER] 📖 Version reloaded from storage: $version');
        notifyListeners();
        await _fetchAllDevocionalesForLanguage();
      }
    } catch (e) {
      debugPrint('[PROVIDER] ❌ Error reloading version from storage: $e');
    }
  }

  // ========== INVITATION DIALOG ==========
  Future<void> _loadInvitationDialogPreference() async {
    final prefs = await SharedPreferences.getInstance();
    _showInvitationDialog = prefs.getBool('showInvitationDialog') ?? true;
  }

  Future<void> setInvitationDialogVisibility(bool shouldShow) async {
    _showInvitationDialog = shouldShow;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('showInvitationDialog', shouldShow);
    notifyListeners();
  }

  // ========== OFFLINE FUNCTIONALITY ==========
  Future<bool> hasLocalFile(
    int year,
    String language, [
    String? version,
  ]) async {
    return _devocionalRepository.hasLocalData(
      year,
      language,
      version ?? _selectedVersion,
    );
  }

  Future<bool> downloadAndStoreDevocionales(int year) async {
    if (_isDownloading) return false;

    _isDownloading = true;
    _downloadStatus = 'Descargando devocionales del año $year...';
    notifyListeners();

    try {
      final bool result =
          await _devocionalRepository.downloadAndStoreDevocionales(
        year,
        _selectedLanguage,
        _selectedVersion,
      );
      if (result) {
        _downloadStatus = 'Devocionales del año $year descargados exitosamente';
      } else {
        _downloadStatus = 'Error al descargar devocionales del año $year';
      }
      return result;
    } catch (e) {
      _downloadStatus = 'Error al descargar devocionales: $e';
      debugPrint('❌ Error in downloadAndStoreDevocionales: $e');
      return false;
    } finally {
      _isDownloading = false;
      notifyListeners();
    }
  }

  Future<void> clearOldLocalFiles() async {
    try {
      await _devocionalRepository.clearOldFiles();
      _downloadStatus = 'Archivos locales eliminados';
      notifyListeners();
    } catch (e) {
      debugPrint('Error deleting local files: $e');
      _downloadStatus = 'Error al eliminar archivos locales';
      notifyListeners();
    }
  }

  // ========== UTILITY METHODS ==========
  bool isLanguageSupported(String language) {
    return _supportedLanguages.contains(language);
  }

  Future<bool> downloadCurrentYearDevocionales() async {
    return _devocionalRepository.downloadCurrentYearDevocionales(
      _selectedLanguage,
      _selectedVersion,
    );
  }

  Future<bool> downloadDevocionalesForYear(int year) async {
    return await downloadAndStoreDevocionales(year);
  }

  Future<bool> downloadDevocionalesWithProgress({
    required Function(double) onProgress,
  }) async {
    final years = await _devocionalRepository.getAvailableYears();
    if (years.isEmpty) return false;

    final totalYears = years.length;
    int doneYears = 0;
    bool allSuccess = true;

    for (final year in years) {
      bool success = await downloadAndStoreDevocionales(year);
      doneYears++;
      double progress = doneYears / totalYears;

      // Safely call the onProgress callback: schedule it and catch errors coming from UI
      try {
        // Schedule a microtask so UI setState calls happen outside of provider's execution stack
        Future.microtask(() {
          try {
            onProgress(progress);
          } catch (e, st) {
            debugPrint('onProgress callback threw an error: $e');
            try {
              FirebaseCrashlytics.instance.recordError(
                e,
                st,
                reason: 'onProgress callback error',
              );
            } catch (_) {
              // Diagnostic-only; never let this become an unhandled error in
              // the microtask.
            }
          }
        });
      } catch (e, st) {
        // If scheduling the callback fails for any reason, log and continue
        debugPrint('Failed to schedule onProgress callback: $e');
        try {
          FirebaseCrashlytics.instance.recordError(
            e,
            st,
            reason: 'Failed to schedule onProgress callback',
          );
        } catch (_) {
          // Diagnostic-only; never let a Crashlytics failure break this loop.
        }
      }

      if (!success) allSuccess = false;
    }

    return allSuccess;
  }

  Future<bool> hasCurrentYearLocalData() async {
    return _devocionalRepository.hasCurrentYearLocalData(
      _selectedLanguage,
      _selectedVersion,
    );
  }

  Future<bool> hasTargetYearsLocalData() async {
    return _devocionalRepository.hasTargetYearsLocalData(
      _selectedLanguage,
      _selectedVersion,
    );
  }

  void clearDownloadStatus() {
    _downloadStatus = null;
    notifyListeners();
  }

  void forceUIUpdate() {
    notifyListeners();
  }

  // ========== CLEANUP ==========
  @override
  void dispose() {
    debugPrint('🧹 Provider: Disposing...');

    // Dispose audio controller
    _audioController?.removeListener(_onAudioStateChanged);
    _audioController?.dispose();

    // Dispose reading tracker
    _readingTracker.dispose();

    super.dispose();
    debugPrint('✅ Provider: Disposed');
  }

  void stop() {}

  void speakDevocional(String s) {}

  /// Devuelve la lista de devocionales no leídos según los IDs guardados en stats
  Future<List<Devocional>> getDevocionalesNoLeidos() async {
    final stats = await _statsService.getStats();
    final leidos = stats.readDevocionalIds.toSet();
    final noLeidos =
        _filteredDevocionales.where((d) => !leidos.contains(d.id)).toList();
    debugPrint(
      '🔎 [NO LEÍDOS] Devocionales no leídos: [1m${noLeidos.length}[0m',
    );
    if (noLeidos.isNotEmpty) {
      debugPrint(
        '📖 [PRIMEROS] Mostrando: ${noLeidos.take(3).map((d) => d.id).toList()}',
      );
    } else {
      debugPrint('🎉 [COMPLETADO] ¡No hay devocionales pendientes!');
    }
    return noLeidos;
  }
}

// ========== READING TRACKER ==========
/// Separate class to handle reading tracking logic
class ReadingTracker {
  DateTime? _startTime;
  DateTime? _pausedTime;
  int _accumulatedSeconds = 0;
  Timer? _timer;

  double _maxScrollPercentage = 0.0;
  ScrollController? _scrollController;

  String? _currentDevocionalId;
  String? _lastFinalizedId;
  TrackingData? _lastFinalizedData;

  // Getters
  int get currentReadingSeconds {
    if (_startTime == null) return _accumulatedSeconds;
    if (_pausedTime != null) {
      // Si está pausado, solo devuelve el acumulado
      return _accumulatedSeconds;
    } else {
      // Si está activo, suma el tiempo actual
      return _accumulatedSeconds +
          DateTime.now().difference(_startTime!).inSeconds;
    }
  }

  double get currentScrollPercentage => _maxScrollPercentage;

  String? get currentTrackedDevocionalId => _currentDevocionalId;

  /// Start tracking for a devotional
  void startTracking(
    String devocionalId, {
    ScrollController? scrollController,
  }) {
    debugPrint(
      '[TRACKER] startTracking() llamado para $devocionalId (current: $_currentDevocionalId)',
    );

    if (_currentDevocionalId == devocionalId) {
      debugPrint('[TRACKER] Mismo devocional, solo resumiendo timer');
      _resumeTimer();
      return;
    }

    if (_currentDevocionalId != null) {
      debugPrint(
        '[TRACKER] Finalizando tracking anterior: $_currentDevocionalId',
      );
      _finalizeCurrentTracking();
    }

    debugPrint('[TRACKER] Inicializando nuevo tracking para: $devocionalId');
    _initializeTracking(devocionalId, scrollController);
  }

  void _initializeTracking(
    String devocionalId,
    ScrollController? scrollController,
  ) {
    _currentDevocionalId = devocionalId;
    _startTime = DateTime.now();
    _pausedTime = null;
    _accumulatedSeconds = 0;
    _maxScrollPercentage = 0.0;

    debugPrint(
      '[TRACKER] Tracking inicializado - ID: $devocionalId, startTime: $_startTime',
    );

    _setupScrollController(scrollController);
    _startTimer();
  }

  void _setupScrollController(ScrollController? scrollController) {
    _scrollController = scrollController;
    if (scrollController != null) {
      scrollController.addListener(_onScrollChanged);
    }
  }

  void _onScrollChanged() {
    if (_scrollController?.hasClients == true) {
      final maxScrollExtent = _scrollController!.position.maxScrollExtent;
      final currentScrollPosition = _scrollController!.position.pixels;

      if (maxScrollExtent > 0) {
        final scrollPercentage =
            (currentScrollPosition / maxScrollExtent).clamp(0.0, 1.0);
        if (scrollPercentage > _maxScrollPercentage) {
          _maxScrollPercentage = scrollPercentage;
        }
      }
    }
  }

  void _startTimer() {
    _timer?.cancel();
    int tickCount = 0;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      tickCount++;
      // Timer just keeps running, calculations are done on demand
      // Log every 5 seconds for debugging
      if (tickCount % 5 == 0) {
        debugPrint(
          '[TRACKER] ⏲️ Timer activo - ID: $_currentDevocionalId, tiempo: ${currentReadingSeconds}s, scroll: ${(_maxScrollPercentage * 100).toStringAsFixed(1)}%',
        );
      }
    });
    debugPrint('[TRACKER] ⏱️ Timer de lectura INICIADO');
  }

  void pause() {
    if (_currentDevocionalId == null || _startTime == null) return;
    final now = DateTime.now();
    final sessionSeconds = now.difference(_startTime!).inSeconds;
    _accumulatedSeconds += sessionSeconds;
    _pausedTime = now;
    debugPrint(
      '[TRACKER] pause() - acumulado: $_accumulatedSeconds segundos, session: $sessionSeconds, startTime: $_startTime, pausedTime: $_pausedTime',
    );
    _timer?.cancel();
  }

  void resume() {
    if (_currentDevocionalId == null || _pausedTime == null) return;
    _startTime = DateTime.now();
    debugPrint(
      '[TRACKER] resume() - acumulado antes de reanudar: $_accumulatedSeconds segundos, pausedTime: $_pausedTime',
    );
    _pausedTime = null;
    _startTimer();
  }

  void _resumeTimer() {
    if (_timer?.isActive != true) {
      _startTimer();
    }
  }

  void _finalizeCurrentTracking() {
    if (_currentDevocionalId == null) return;
    final totalTime =
        (_accumulatedSeconds + _getCurrentSessionSeconds()).toInt();
    _lastFinalizedId = _currentDevocionalId;
    _lastFinalizedData = TrackingData(
      readingTime: totalTime,
      scrollPercentage: _maxScrollPercentage,
    );
    _cleanup();
  }

  TrackingData finalize(String devocionalId) {
    TrackingData result;
    if (_currentDevocionalId == devocionalId) {
      // Currently tracked devotional
      final totalTime =
          (_accumulatedSeconds + _getCurrentSessionSeconds()).toInt();
      result = TrackingData(
        readingTime: totalTime,
        scrollPercentage: _maxScrollPercentage,
      );
      _cleanup();
    } else if (_lastFinalizedId == devocionalId && _lastFinalizedData != null) {
      // Recently finalized devotional
      result = _lastFinalizedData!;
      _lastFinalizedId = null;
      _lastFinalizedData = null;
    } else {
      // Unknown devotional
      result = TrackingData(readingTime: 0, scrollPercentage: 0.0);
    }
    return result;
  }

  void _cleanup() {
    _timer?.cancel();
    _timer = null;

    if (_scrollController != null) {
      _scrollController!.removeListener(_onScrollChanged);
      _scrollController = null;
    }

    _currentDevocionalId = null;
    _startTime = null;
    _pausedTime = null;
    _accumulatedSeconds = 0;
    _maxScrollPercentage = 0.0;
  }

  void dispose() {
    _cleanup();
    _lastFinalizedId = null;
    _lastFinalizedData = null;
  }

  int _getCurrentSessionSeconds() {
    if (_startTime == null || _pausedTime != null) return 0;
    return DateTime.now().difference(_startTime!).inSeconds;
  }
}

/// Data class for tracking results
class TrackingData {
  final int readingTime;
  final double scrollPercentage;

  TrackingData({required this.readingTime, required this.scrollPercentage});
}
