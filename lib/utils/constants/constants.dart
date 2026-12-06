import 'package:bible_reader_core/bible_reader_core.dart';
import 'package:devocional_nuevo/debug/debug_flags.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Clase de constantes globales para devocionales
class Constants {
  /// FUNCIONES DE GENERACIÓN DE URLS

  // ✅ ORIGINAL METHOD - DO NOT MODIFY (Backward Compatibility)
  static String getDevocionalesApiUrl(int year) {
    final branch = kDebugMode ? DebugFlags.debugBranchDevotionals : 'main';
    return 'https://raw.githubusercontent.com/develop4God/Devocionales-json/refs/heads/$branch/Devocional_year_$year.json';
  }

  // ✅ NEW METHOD for multilingual support
  static String getDevocionalesApiUrlMultilingual(
    int year,
    String languageCode,
    String versionCode,
  ) {
    final branch = kDebugMode ? DebugFlags.debugBranchDevotionals : 'main';

    // Backward compatibility for Spanish RVR1960
    if (languageCode == 'es' && versionCode == 'RVR1960') {
      return getDevocionalesApiUrl(year); // Use original method
    }

    // New format for other languages/versions
    return 'https://raw.githubusercontent.com/develop4God/Devocionales-json/refs/heads/$branch/Devocional_year_${year}_${languageCode}_$versionCode.json';
  }

  /// MAPAS DE IDIOMAS Y VERSIONES

  // Idiomas soportados y su nombre legible
  static const Map<String, String> supportedLanguages = {
    'es': 'Español',
    'en': 'English',
    'de': 'Deutsch', // Habilitar alemán
    'ar': 'العربية', // Habilitar árabe
    'fil': 'Filipino', // Habilitar filipino
    'pt': 'Português',
    'fr': 'Français',
    'hi': 'हिन्दी', // Habilitar hindi
    'ja': '日本語', // Habilitar japonés
    'zh': '中文', // Habilitar chino
  };

  // Banderas emoji para cada idioma
  static const Map<String, String> languageFlags = {
    'es': '🇪🇸',
    'en': '🇬🇧',
    'pt': '🇵🇹',
    'fr': '🇫🇷',
    'ja': '🇯🇵',
    'zh': '🇨🇳',
    'hi': '🇮🇳',
    'de': '🇩🇪',
    'ar': '🇸🇦',
    'fil': '🇵🇭',
  };

  /// Obtiene el emoji de la bandera para un idioma
  static String getLanguageFlag(String languageCode) {
    return languageFlags[languageCode] ?? '🌐';
  }

  // Available versions by language / Drawer menu options (SRP: single source of truth for all version lists)
  static const Map<String, List<String>> bibleVersionsByLanguage = {
    'es': ['RVR1960', 'NVI'], //> ,'NTV' not available on drawer yet
    'en': ['KJV', 'NIV'], //> ,'ESV'not available on drawer yet
    'pt': ['ARC', 'NVI'],
    'fr': ['LSG1910', 'TOB'],
    'ja': ['新改訳2003', 'リビングバイブル'], // Japanese versions
    'zh': ['和合本1919', '新译本'], // Chinese versions (fix: 新译本)
    'hi': ['HIOV', 'HERV'], // Hindi versions
    'de': ['LU17', 'SCH2000'], // German versions
    'ar': ['NAV', 'SVDA'], // Arabic versions
    'fil': [
      'MBB05',
      'ASND',
    ], // Filipino versions (only versions with devotional content)
  };

  // Versión de Biblia por defecto por idioma
  static const Map<String, String> defaultVersionByLanguage = {
    'es': 'RVR1960',
    'en': 'KJV',
    'pt': 'ARC',
    'fr': 'LSG1910',
    'ja': '新改訳2003', // Default Japanese version
    'zh': '和合本1919', // Default Chinese version
    'hi': 'HIOV', // Default Hindi version
    'de': 'LU17', // Default German version
    'ar': 'NAV', // Default Arabic version
    'fil': 'MBB05', // Default Filipino version (Magandang Balita Biblia 2005)
  };

  /// PREFERENCIAS (SharedPreferences KEYS)
  static const String prefSeenIndices = 'seenIndices';
  static const String prefFavorites = 'favorites';
  static const String prefDontShowInvitation = 'dontShowInvitation';
  static const String prefCurrentIndex = 'currentIndex';
  static const String prefLastNotificationDate = 'lastNotificationDate';

  /// Favorites local storage schema version. Bump this when changing the
  /// local format for favorites so migrations can be applied.
  static const int favoritesSchemaVersion = 1;

  /// Compatibilidad con lógica de mostrar/no mostrar diálogos de invitación (usada en el provider)
  static const String prefShowInvitationDialog = 'showInvitationDialog';

  /// FEATURE FLAGS
  /// Feature flag for Discovery Studies feature
  static const bool enableDiscoveryFeature = true;

  /// Feature flag for Encounters feature
  static const bool enableEncountersFeature = true;

  /// Set to true to use cache + bundled fallback assets when network is unavailable.
  /// Set to false to skip all fallbacks and always require network.
  /// Mutable so it can be toggled from the debug page at runtime.
  static bool enableEncounterFallback = true;

  /// Obtiene la URL del índice de Devocionales (cache invalidation)
  static String getDevocionalIndexUrl() {
    final branch = kDebugMode ? DebugFlags.debugBranchDevotionals : 'main';
    return 'https://raw.githubusercontent.com/develop4God/Devocionales-json/refs/heads/$branch/index.json';
  }

  /// Timeout for fetching the devocional index — keep short to avoid blocking load
  static const Duration indexFetchTimeout = Duration(seconds: 3);

  /// Timeout for fetching a devocional year file (~6MB). This only guards
  /// against a genuinely stalled connection (e.g. dead TCP, DNS blackhole)
  /// that would otherwise hang indefinitely — it is deliberately NOT sized
  /// to fit under AppInitializer's 12s startup watchdog or the 30s provider
  /// wait, since a real download of this size can legitimately take longer
  /// than either on a slow connection. Those watchdogs firing on a slow (but
  /// working) network is a separate, unresolved capacity mismatch — see
  /// devocional_repository_impl.dart fetchAll().
  static const Duration devocionalFetchTimeout = Duration(seconds: 20);

  /// AppInitializer's overall startup watchdog ceiling. See main.dart
  /// _AppInitializerState for the calibration rationale.
  static const Duration appStartupTimeout = Duration(seconds: 12);

  /// Timeout for DevocionalProvider.waitUntilLoaded()/waitUntilInitialized()
  /// callers waiting on an in-flight initializeData() to finish.
  static const Duration devocionalProviderWaitTimeout = Duration(seconds: 30);

  /// Delay before devocionales_page retries initialization once after an
  /// empty result, to allow a transient network failure to clear.
  static const Duration devocionalInitRetryDelay = Duration(seconds: 2);

  /// Obtiene la URL del índice de Discovery
  static String getDiscoveryIndexUrl() {
    final branch = kDebugMode ? DebugFlags.debugBranch : 'main';
    return 'https://raw.githubusercontent.com/develop4God/Devocionales-json/refs/heads/$branch/discovery/index.json';
  }

  /// Obtiene la URL de un archivo de estudio
  static String getDiscoveryStudyFileUrl(String fileName, String languageCode) {
    final branch = kDebugMode ? DebugFlags.debugBranch : 'main';
    return 'https://raw.githubusercontent.com/develop4God/Devocionales-json/refs/heads/$branch/discovery/$languageCode/$fileName';
  }

  /// Legacy constant for backward compatibility (deprecated)
  @Deprecated('Use getDiscoveryIndexUrl() instead')
  static String get discoveryIndexUrl => getDiscoveryIndexUrl();

  // ---------------------------------------------------------------------------
  // Encounters URLs
  // ---------------------------------------------------------------------------

  /// Obtiene la URL del índice de Encounters
  static String getEncounterIndexUrl() {
    final branch = kDebugMode ? DebugFlags.debugEncounterBranch : 'main';
    return 'https://raw.githubusercontent.com/develop4God/Devocionales-json/refs/heads/$branch/encounters/index.json';
  }

  /// Obtiene la URL de un estudio de Encounter.
  ///
  /// [filename] — the exact filename from the index `files` map
  ///   (e.g. `peter_water_001_es.json`). When omitted the convention
  ///   `{id}_{lang}.json` is used as a fallback.
  static String getEncounterStudyUrl(
    String id,
    String lang, {
    String? filename,
  }) {
    final branch = kDebugMode ? DebugFlags.debugEncounterBranch : 'main';
    final file = filename ?? '${id}_$lang.json';
    return 'https://raw.githubusercontent.com/develop4God/Devocionales-json/refs/heads/$branch/encounters/$lang/$file';
  }

  /// Resolves an encounter image URL.
  ///
  /// [filename] — base name WITHOUT extension (e.g. "peter_intro").
  ///   Legacy callers passing a name with extension are handled gracefully:
  ///   the extension is stripped and replaced by [format].
  /// [encounterId] — encounter folder name.
  /// [format] — image format extension, default 'avif'. Pass 'png' for fallback.
  static String getEncounterImageUrl(
    String filename, {
    required String encounterId,
    String format = 'avif',
  }) {
    // Strip any existing extension to support both old (with ext) and new (no ext) callers
    final base = filename.contains('.')
        ? filename.substring(0, filename.lastIndexOf('.'))
        : filename;
    return 'https://raw.githubusercontent.com/develop4God/Devocionales-assets/main/images/encounters/$encounterId/$base.$format';
  }

  // ---------------------------------------------------------------------------
  // Devotional hero images (background pool, not per-devotional assets)
  // ---------------------------------------------------------------------------

  /// Resolves the URL of the background image index for devotionals.
  static String getDevotionalImagesIndexUrl() {
    final branch = kDebugMode ? DebugFlags.debugBranchDevotionals : 'main';
    return 'https://raw.githubusercontent.com/develop4God/Devocionales-assets/refs/heads/$branch/images/devotionals/index.json';
  }

  /// Resolves the URL of the "What's new" feature-hints index shown on the
  /// devotional page.
  static String getFeatureHintsIndexUrl() {
    final branch = kDebugMode ? DebugFlags.debugBranchFeatureHints : 'main';
    return 'https://raw.githubusercontent.com/develop4God/Devocionales-assets/refs/heads/$branch/images/feature_hints/devotional_releases/index.json';
  }

  /// Resolves the URL of one feature-hint animation of release [releaseId].
  static String getFeatureHintAnimationUrl(String releaseId, String lottie) {
    final branch = kDebugMode ? DebugFlags.debugBranchFeatureHints : 'main';
    return 'https://raw.githubusercontent.com/develop4God/Devocionales-assets/refs/heads/$branch/images/feature_hints/devotional_releases/$releaseId/$lottie';
  }

  /// Resolves a devotional hero image URL.
  ///
  /// [filename] — base name WITHOUT extension (e.g. "blue_mountains"), as
  ///   listed in the index `files` array.
  static String getDevotionalImageUrl(String filename) {
    final base = filename.contains('.')
        ? filename.substring(0, filename.lastIndexOf('.'))
        : filename;
    final branch = kDebugMode ? DebugFlags.debugBranchDevotionals : 'main';
    return 'https://raw.githubusercontent.com/develop4God/Devocionales-assets/$branch/images/devotionals/$base.webp';
  }

  // ---------------------------------------------------------------------------
  // Prayer Wall
  // ---------------------------------------------------------------------------

  /// Number of prayers to fetch per page in the Prayer Wall
  static const int prayerWallPageSize = 20;

  // ---------------------------------------------------------------------------
  // Remote Bible Versions (bible_versions repo)
  // ---------------------------------------------------------------------------

  /// Obtiene la URL del índice de versiones bíblicas remotas descargables.
  static String getBibleVersionsIndexUrl() {
    final branch = kDebugMode ? DebugFlags.debugBibleVersionsBranch : 'main';
    return 'https://raw.githubusercontent.com/develop4God/bible_versions/$branch/index.json';
  }

  /// Obtiene la URL de descarga de un archivo de versión bíblica remota.
  static String getBibleVersionDownloadUrl(
    String languageCode,
    String fileName,
  ) {
    final branch = kDebugMode ? DebugFlags.debugBibleVersionsBranch : 'main';
    return 'https://raw.githubusercontent.com/develop4God/bible_versions/$branch/$languageCode/$fileName';
  }

  /// Extracts display abbreviation from a BibleVersion's database filename.
  /// Returns display abbreviation derived from dbFileName.
  /// Returns '' for languages where name is self-describing (ja, zh).
  /// SRP: single source of truth for all abbreviation logic.
  static String versionAbbreviation(BibleVersion version) {
    if (version.languageCode == 'ja' ||
        version.languageCode == 'zh' ||
        version.languageCode == 'hi' ||
        version.languageCode == 'ar' ||
        version.languageCode == 'fil') {
      // For languages whose version names are self-describing (native-script or
      // already include the code in the name), return '' so _versionPickerLabel
      // does not append a duplicate code suffix.
      return '';
    }
    final parts = version.dbFileName.split('_');
    if (parts.isNotEmpty) {
      final abbr = parts[0];
      return abbr;
    }
    return '';
  }
}

/// Schema versioning and migration constants for favorites storage
class FavoritesSchema {
  static const int currentVersion = 2;
  static const String versionKey = 'favorites_schema_version';
  static const String migratedAtKey = 'favorites_migrated_at';
}

/// Backup schedule constants
class BackupSchedule {
  static const int intervalHours = 24;
}

// Servicio de navegación global
class NavigationService {
  static GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
}
