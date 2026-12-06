// ignore_for_file: public_member_api_docs
import 'dart:convert';

import 'package:devocional_nuevo/debug/feature_hints_preview_source.dart';
import 'package:devocional_nuevo/debug/i_debug_spiritual_stats_service.dart';
import 'package:devocional_nuevo/debug/sections/debug_banners_section.dart';
import 'package:devocional_nuevo/debug/sections/debug_bulk_add_section.dart';
import 'package:devocional_nuevo/debug/sections/debug_crashlytics_section.dart';
import 'package:devocional_nuevo/debug/sections/debug_devotionals_section.dart';
import 'package:devocional_nuevo/debug/sections/debug_discovery_section.dart';
import 'package:devocional_nuevo/debug/sections/debug_encounters_section.dart';
import 'package:devocional_nuevo/debug/sections/debug_feature_hints_section.dart';
import 'package:devocional_nuevo/debug/sections/debug_iap_section.dart';
import 'package:devocional_nuevo/debug/sections/debug_onboarding_section.dart';
import 'package:devocional_nuevo/debug/sections/debug_streak_section.dart';
import 'package:devocional_nuevo/debug/sections/debug_tts_section.dart';
import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/services/feature_hints_config.dart';
import 'package:devocional_nuevo/services/i_feature_hints_store.dart';
import 'package:devocional_nuevo/services/onboarding_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/utils/installed_version_code.dart';
import 'package:devocional_nuevo/widgets/debug/debug_backup_section.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Debug page — visible in kDebugMode only.
///
/// Acts as a thin orchestrator: it owns the shared branches state (needed by
/// multiple sections) and composes the individual [Section] widgets.
/// Business logic lives in each section following SRP/SOLID principles.
class DebugPage extends StatefulWidget {
  const DebugPage({super.key});

  @override
  State<DebugPage> createState() => _DebugPageState();
}

class _DebugPageState extends State<DebugPage> {
  List<String> _branches = ['main', 'dev'];
  bool _loadingBranches = false;
  List<String> _assetsBranches = ['main'];
  bool _loadingAssetsBranches = false;

  // Debug-only composition: the feature hints preview source is built here
  // rather than registered in the service locator, because it exists solely
  // for this kDebugMode page and must stay apart from the app repository.
  final http.Client _httpClient = http.Client();
  late final IFeatureHintsPreviewSource _featureHintsPreviewSource =
      FeatureHintsPreviewSource(httpClient: _httpClient);

  // Resolved once at composition time — debug page acts as a local
  // composition root (kDebugMode only, never shipped to production).
  late final IDebugSpiritualStatsService _statsService =
      getService<IDebugSpiritualStatsService>();
  late final OnboardingService _onboardingService =
      getService<OnboardingService>();
  late final FeatureHintsConfig _featureHintsConfig =
      getService<FeatureHintsConfig>();
  late final IFeatureHintsStore _featureHintsStore =
      getService<IFeatureHintsStore>();

  @override
  void initState() {
    super.initState();
    _fetchBranches();
    _fetchAssetsBranches();
  }

  @override
  void dispose() {
    _httpClient.close();
    super.dispose();
  }

  Future<void> _fetchBranches() async {
    setState(() => _loadingBranches = true);
    final branches = await _fetchRepoBranches('Devocionales-json');
    if (!mounted) return;
    setState(() {
      if (branches != null) _branches = branches;
      _loadingBranches = false;
    });
  }

  Future<void> _fetchAssetsBranches() async {
    setState(() => _loadingAssetsBranches = true);
    final branches = await _fetchRepoBranches('Devocionales-assets');
    if (!mounted) return;
    setState(() {
      if (branches != null) _assetsBranches = branches;
      _loadingAssetsBranches = false;
    });
  }

  /// Branch names of develop4God/[repo], or null when GitHub is unavailable.
  Future<List<String>?> _fetchRepoBranches(String repo) async {
    try {
      final response = await _httpClient.get(
        Uri.parse(
          'https://api.github.com/repos/develop4God/$repo/branches?per_page=100',
        ),
        headers: {'Accept': 'application/vnd.github.v3+json'},
      );
      if (response.statusCode == 200) {
        final List branches = jsonDecode(response.body);
        return branches.map((b) => b['name'] as String).toList();
      } else if (response.statusCode == 403) {
        debugPrint('⚠️ GitHub rate limit hit, using fallback branches');
      } else {
        debugPrint('⚠️ GitHub API error: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('❌ Error fetching branches: $e');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return const SizedBox.shrink();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Debug Tools'),
        backgroundColor: Colors.red.shade700,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Branch selectors ──
            DebugDiscoverySection(
              branches: _branches,
              loadingBranches: _loadingBranches,
              onRefreshBranches: _fetchBranches,
            ),
            const SizedBox(height: 32),
            DebugEncountersSection(
              branches: _branches,
              loadingBranches: _loadingBranches,
            ),
            const SizedBox(height: 32),
            DebugDevotionalsSection(
              branches: _branches,
              loadingBranches: _loadingBranches,
            ),
            const SizedBox(height: 32),
            DebugFeatureHintsSection(
              branches: _assetsBranches,
              loadingBranches: _loadingAssetsBranches,
              source: _featureHintsPreviewSource,
              store: _featureHintsStore,
              installedVersionCode: readInstalledVersionCode,
              config: _featureHintsConfig,
            ),
            const SizedBox(height: 32),

            // ── Crashlytics + Backup + Review ──
            const DebugCrashlyticsSection(),
            const SizedBox(height: 32),
            // ── Backup debug tools ──
            if (kDebugMode) const DebugBackupSection(),
            const SizedBox(height: 32),

            // ── Streak debug ──
            DebugStreakSection(statsService: _statsService),
            const SizedBox(height: 32),

            // ── Onboarding debug ──
            DebugOnboardingSection(onboardingService: _onboardingService),
            const SizedBox(height: 32),

            // ── Bulk add test data ──
            const DebugBulkAddSection(),
            const SizedBox(height: 32),

            // ── IAP debug tools ──
            if (kDebugMode) ...[
              const DebugIapSection(),
              const SizedBox(height: 16),
            ],

            // ── TTS debug (fallback toggle + voice explorer) ──
            const DebugTtsSection(),
            const SizedBox(height: 32),

            // ── Banner previews (update + KJV) ──
            DebugBannersSection(
              updateTitle: 'update.ready_title'.tr(),
              updateMessage: 'update.ready_message'.tr(),
              updateCloseTooltip: 'update.close'.tr(),
              updateRestartFailedMessage: 'update.restart_failed'.tr(),
              updateDownloadingTitle: 'update.downloading_title'.tr(),
              updateDownloadingMessage: 'update.downloading_message'.tr(),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
