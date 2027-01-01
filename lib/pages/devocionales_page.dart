import 'dart:async';
import 'dart:developer' as developer;

import 'package:auto_size_text/auto_size_text.dart';
import 'package:devocional_nuevo/blocs/backup_bloc.dart';
import 'package:devocional_nuevo/blocs/backup_state.dart';
import 'package:devocional_nuevo/blocs/devocionales/devocionales_navigation_bloc.dart';
import 'package:devocional_nuevo/blocs/devocionales/devocionales_navigation_event.dart';
import 'package:devocional_nuevo/blocs/devocionales/devocionales_navigation_state.dart';
import 'package:devocional_nuevo/blocs/theme/theme_bloc.dart';
import 'package:devocional_nuevo/blocs/theme/theme_state.dart';
import 'package:devocional_nuevo/controllers/font_size_controller.dart';
import 'package:devocional_nuevo/controllers/post_splash_animation_controller.dart';
import 'package:devocional_nuevo/controllers/tts_auto_scroll_driver.dart';
import 'package:devocional_nuevo/controllers/tts_scroll_target.dart';
import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/helpers/devocional_navigation_helper.dart';
import 'package:devocional_nuevo/main.dart';
import 'package:devocional_nuevo/models/devocional_model.dart';
import 'package:devocional_nuevo/pages/app_navigation_shell.dart';
import 'package:devocional_nuevo/providers/devocional_provider.dart';
import 'package:devocional_nuevo/repositories/devocional_repository.dart';
import 'package:devocional_nuevo/repositories/devotional_image_repository.dart';
import 'package:devocional_nuevo/repositories/navigation_repository_impl.dart';
import 'package:devocional_nuevo/services/feature_hints_config.dart';
import 'package:devocional_nuevo/services/i_feature_hints_service.dart';
import 'package:devocional_nuevo/services/devocionales_tracking.dart';
import 'package:devocional_nuevo/services/deep_link_handler.dart';
import 'package:devocional_nuevo/services/i_analytics_service.dart';
import 'package:devocional_nuevo/services/i_tts_media_session.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/services/supporter_pet_service.dart';
import 'package:devocional_nuevo/services/tts/devocional_tts_sections.dart';
import 'package:devocional_nuevo/services/i_update_service.dart';
import 'package:devocional_nuevo/utils/localized_date_formatter.dart';
import 'package:devocional_nuevo/widgets/add_entry_choice_modal.dart';
import 'package:devocional_nuevo/widgets/devotional_share_flow.dart';
import 'package:devocional_nuevo/widgets/add_prayer_modal.dart';
import 'package:devocional_nuevo/widgets/add_testimony_modal.dart';
import 'package:devocional_nuevo/widgets/add_thanksgiving_modal.dart';
import 'package:devocional_nuevo/widgets/app_bottom_nav_bar.dart';
import 'package:devocional_nuevo/widgets/app_snack_bar.dart';
import 'package:devocional_nuevo/widgets/devocionales/app_bar_constants.dart';
import 'package:devocional_nuevo/widgets/devocionales/devocional_hero_section.dart';
import 'package:devocional_nuevo/widgets/feature_hints/feature_hints_gate.dart';
import 'package:devocional_nuevo/widgets/devocionales/devocional_tts_miniplayer_presenter.dart';
import 'package:devocional_nuevo/widgets/devocionales/devocionales_content_widget.dart';
import 'package:devocional_nuevo/widgets/devocionales/devocionales_page_drawer.dart';
import 'package:devocional_nuevo/widgets/devocionales/salvation_prayer_dialog.dart';
import 'package:devocional_nuevo/widgets/floating_font_control_buttons.dart';
import 'package:devocional_nuevo/widgets/update_ready_banner.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:lottie/lottie.dart'; // Re-agregado para animación post-splash
import 'package:provider/provider.dart';

import '../controllers/audio_controller.dart';
import '../controllers/tts_audio_controller.dart';
import '../services/tts/utils/tts_chunk_processor.dart';
import '../services/tts/voice_settings_service.dart';
import '../services/spiritual_stats_service.dart';
import '../widgets/animated_fab_with_text.dart';
import '../widgets/devocionales/devocionales_bottom_bar.dart';

/// Initialization state for the devotionals page
/// Following Flutter state management best practices
enum _PageInitializationState {
  /// Initial state - waiting to start initialization
  notStarted,

  /// Loading devotionals and initializing BLoC
  loading,

  /// Successfully initialized and ready to display content
  ready,

  /// Initialization failed - can retry
  error,
}

class DevocionalesPage extends StatefulWidget {
  final String? initialDevocionalId;

  /// When hosted as a tab inside AppNavigationShell, notifies whether this
  /// tab is visible. Tab switches don't fire RouteAware callbacks, so this
  /// drives the same pause/resume logic for tracking and audio.
  final ValueListenable<bool>? isActive;

  const DevocionalesPage({super.key, this.initialDevocionalId, this.isActive});

  @override
  State<DevocionalesPage> createState() => _DevocionalesPageState();
}

class _DevocionalesPageState extends State<DevocionalesPage>
    with WidgetsBindingObserver, RouteAware {
  final ScrollController _scrollController = ScrollController();
  final DevocionalesTracking _tracking = DevocionalesTracking();
  final FlutterTts _flutterTts = FlutterTts();
  late final TtsAudioController _ttsAudioController;
  late final ITtsMediaSession _mediaSession = getService<ITtsMediaSession>();
  late final DevocionalTtsMiniplayerPresenter _ttsMiniplayerPresenter;
  late final TtsAutoScrollDriver _ttsAutoScrollDriver;

  // Cached section resolver, rebuilt when the devotional/language changes.
  DevocionalTtsSections? _cachedSections;
  String? _cachedSectionsKey;
  final FontSizeController _fontSizeController = FontSizeController();
  final PostSplashAnimationController _splashAnimController =
      PostSplashAnimationController();
  late final DevocionalNavigationHelper _navigationHelper;
  AudioController? _audioController;
  bool _routeSubscribed = false;
  // True when DevocionalesPage IS the top-most route (nothing pushed on top).
  // Used to guard lifecycle-based tracking so we don't resume tracking while
  // SupporterPage or any other modal is visible above us.
  bool _isTopRoute = true;
  int _currentStreak = 0;
  late Future<int> _streakFuture;

  // Navigation BLoC and initialization state
  DevocionalesNavigationBloc? _navigationBloc;
  _PageInitializationState _initState = _PageInitializationState.notStarted;
  String? _initErrorMessage;

  // Track last processed devotionals to prevent duplicate updates
  List<Devocional>? _lastProcessedDevocionales;

  // Repository instances - reused to avoid re-instantiation
  late final NavigationRepositoryImpl _navigationRepository =
      NavigationRepositoryImpl();
  late final DevocionalRepository _devocionalRepository =
      getService<DevocionalRepository>();
  bool _firstBuildLogged = false;

  late final DevotionalImageRepository _imageRepository =
      getService<DevotionalImageRepository>();

  late final IUpdateService _updateService = getService<IUpdateService>();
  late final IFeatureHintsService _featureHintsService =
      getService<IFeatureHintsService>();
  late final FeatureHintsConfig _featureHintsConfig =
      getService<FeatureHintsConfig>();

  // Pet service resolved once (not inside build) to comply with DI rules.
  late final SupporterPetService _petService =
      getService<SupporterPetService>();

  @override
  void initState() {
    super.initState();
    // Flush any deep link that was buffered while the navigator was not yet ready.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      getService<DeepLinkHandler>().flushPendingLink();
    });
    _ttsAudioController = TtsAudioController(
      flutterTts: _flutterTts,
      voiceSettingsService: getService<VoiceSettingsService>(),
      chunkProcessor: getService<TtsChunkProcessor>(),
      // The estimate must not end the audio, and its controls, while the
      // voice is still reading.
      waitForEngineCompletion: true,
    );
    _ttsMiniplayerPresenter = DevocionalTtsMiniplayerPresenter(
      ttsAudioController: _ttsAudioController,
    );
    // Auto-scroll + section highlight following TTS playback. The section
    // index maps the word-accurate offset (or estimated fraction) onto the
    // devotional's coarse sections. Only reads the controller's notifiers.
    _ttsAutoScrollDriver = TtsAutoScrollDriver(
      controller: _ttsAudioController,
      target: ScrollControllerTarget(_scrollController),
      indexForCharOffset: (offset) =>
          _ttsSections()?.indexForCharOffset(offset),
      indexForFraction: (fraction) =>
          _ttsSections()?.indexForFraction(fraction),
      itemCount: () => _ttsSections()?.length ?? 0,
      // Continuous scroll so long sections keep creeping instead of freezing.
      scrollFractionForOffset: (offset) =>
          _ttsSections()?.scrollFractionForOffset(offset),
    )..attach();
    _navigationHelper = DevocionalNavigationHelper(
      getBloc: () => _navigationBloc!,
      getAudioController: () => _audioController,
      flutterTts: _flutterTts,
      scrollController: _scrollController,
    );
    // Listener para cerrar miniplayer automáticamente cuando el TTS complete
    _ttsAudioController.state.addListener(_handleTtsStateChange);
    widget.isActive?.addListener(_handleTabVisibilityChange);
    _fontSizeController.addListener(_onFontSizeChanged);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _audioController = Provider.of<AudioController>(context, listen: false);
      _tracking.initialize(context);
      _splashAnimController.precacheAnimations();
    });
    _fontSizeController.load();

    // Initialize BLoC asynchronously after devotionals load
    // This prevents 30-second spinner on app start
    _initializeNavigationBloc();

    // Log analytics event for app initialization with BLoC
    getService<IAnalyticsService>().logAppInit(
      parameters: {'use_navigation_bloc': 'true'},
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateService.checkForUpdate(source: 'initState');
    });
    // Decided once per session; failures keep the overlay hidden.
    unawaited(_featureHintsService.load());
    _streakFuture = _loadStreak();
    _splashAnimController.initialize(
      onDismiss: () {
        if (mounted) setState(() {});
      },
    );
  }

  void _onFontSizeChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _initializeNavigationBloc() async {
    // Prevent multiple simultaneous initialization attempts
    if (_initState == _PageInitializationState.loading) {
      developer.log(
        'Initialization already in progress, skipping duplicate call',
      );
      return;
    }

    setState(() {
      _initState = _PageInitializationState.loading;
      _initErrorMessage = null;
    });

    // Direct async initialization - no postFrameCallback needed for Provider access
    try {
      if (!mounted) return;

      final devocionalProvider = Provider.of<DevocionalProvider>(
        context,
        listen: false,
      );

      // Case A: Provider is already loading (e.g. triggered by AppInitializer).
      // Wait for the isLoading→false transition via event instead of polling.
      if (devocionalProvider.isLoading) {
        debugPrint(
          '[DEVOCIONALES_PAGE] ⏳ Provider is loading, waiting for completion...',
        );
        await devocionalProvider.waitUntilLoaded();
        if (!mounted) return;
        debugPrint(
          '[DEVOCIONALES_PAGE] ✅ Provider loading finished '
          '(isEmpty=${devocionalProvider.devocionales.isEmpty})',
        );
      } else if (devocionalProvider.devocionales.isEmpty) {
        // Case B: Provider is idle and empty — trigger loading now.
        await devocionalProvider.initializeData();
        if (!mounted) return;
      }

      // Validate devotionals are available. initializeData() only completes
      // after every fetch path (primary + fallback language) has reached a
      // terminal state, so an empty list here reflects a real failure, not a
      // timing gap — surface the provider's own error instead of guessing.
      if (devocionalProvider.devocionales.isEmpty) {
        throw StateError(
          devocionalProvider.errorMessage ??
              'No devotionals available after initialization',
        );
      }

      // Create BLoC with reused repository instances (avoids re-instantiation)
      _navigationBloc = DevocionalesNavigationBloc(
        navigationRepository: _navigationRepository,
        devocionalRepository: _devocionalRepository,
        imageRepository: _imageRepository,
      );

      // Record daily app visit
      final spiritualStatsService = SpiritualStatsService();
      await spiritualStatsService.recordDailyAppVisit();

      // Get read devotional IDs for finding first unread
      final stats = await spiritualStatsService.getStats();
      final readDevocionalIds = stats.readDevocionalIds;

      // Determine initial index
      final initialIndex = _calculateInitialIndex(
        devocionalProvider.devocionales,
        readDevocionalIds,
      );

      // Initialize navigation with full devotionals list
      if (!mounted || _navigationBloc == null || _navigationBloc!.isClosed) {
        return;
      }

      _navigationBloc!.add(
        InitializeNavigation(
          initialIndex: initialIndex,
          devocionales: devocionalProvider.devocionales,
        ),
      );

      // Seed the list-change tracker with what the BLoC was just initialized
      // with, so the first _buildWithBloc Consumer rebuild after NavigationReady
      // doesn't see _lastProcessedDevocionales == null and treat the already-
      // applied list as "changed" — that used to fire a spurious
      // UpdateDevocionales that recomputed the index from first-unread stats,
      // silently discarding a deep-linked initialDevocionalId one frame after
      // landing on it.
      _lastProcessedDevocionales = devocionalProvider.devocionales;

      // Startup no longer waits for the hero image, so apply it to the state
      // once it lands (no-op when it was already ready).
      unawaited(
        _imageRepository.initialReady.then((_) {
          if (mounted &&
              _navigationBloc != null &&
              !_navigationBloc!.isClosed) {
            _navigationBloc!.add(const HeroImageReady());
          }
        }),
      );

      // Mark as successfully initialized
      if (mounted) {
        setState(() {
          _initState = _PageInitializationState.ready;
        });

        // Show notification if fallback language was used
        if (devocionalProvider.errorMessage != null &&
            devocionalProvider.errorMessage!.contains(
              'not available in selected language',
            )) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'devotionals.content_not_available_in_language'.tr(),
                  ),
                  duration: const Duration(seconds: 5),
                  action: SnackBarAction(
                    label: 'devotionals.go_to_settings'.tr(),
                    onPressed: () {
                      // This page may be pushed over the shell (e.g. from
                      // favorites); pop back so the tab switch is visible.
                      Navigator.of(context).popUntil((route) => route.isFirst);
                      AppNavigationShell.selectTab(AppTab.settings);
                    },
                  ),
                ),
              );
            }
          });
        }
      }

      // CRITICAL FIX: Start tracking explicitly after BLoC initialization
      // BlocListener only triggers on state CHANGES, not initial state
      // So we need to manually start tracking for the initial devotional
      if (mounted &&
          initialIndex >= 0 &&
          initialIndex < devocionalProvider.devocionales.length) {
        final initialDevocional = devocionalProvider.devocionales[initialIndex];
        debugPrint(
          '[DEVOCIONALES_PAGE] 🚀 Starting tracking for initial devotional: ${initialDevocional.id}',
        );
        _tracking.clearAutoCompletedExcept(initialDevocional.id);
        _tracking.startDevocionalTracking(
          initialDevocional.id,
          _scrollController,
        );
      }

      developer.log(
        'Navigation BLoC initialized successfully at index: $initialIndex',
      );
    } catch (error, stackTrace) {
      // Log raw error for debugging
      developer.log('Failed to initialize BLoC: $error');
      developer.log('Stack trace: $stackTrace');

      // CRITICAL FIX: Close BLoC before nulling to prevent memory leak
      try {
        await _navigationBloc?.close();
      } catch (e) {
        developer.log('Error closing BLoC during cleanup: $e');
      }
      _navigationBloc = null;

      // Record error for debugging
      try {
        await FirebaseCrashlytics.instance.recordError(
          error,
          stackTrace,
          reason: 'Failed to initialize DevocionalesNavigationBloc',
          fatal: false,
        );
      } catch (_) {
        developer.log('Failed to report initialization error to Crashlytics');
      }

      // Update state to error with user-friendly message
      if (mounted) {
        setState(() {
          _initState = _PageInitializationState.error;
          // Show raw error only in debug mode, otherwise show friendly localized message
          _initErrorMessage =
              kDebugMode ? error.toString() : 'devotionals.generic_error'.tr();
        });
      }
    }
  }

  /// Calculate the initial devotional index based on user state
  /// Returns the first unread devotional or deep link index
  int _calculateInitialIndex(
    List<Devocional> devocionales,
    List<String> readDevocionalIds,
  ) {
    // Handle deep link scenario
    if (widget.initialDevocionalId != null) {
      final index = devocionales.indexWhere(
        (d) => d.id == widget.initialDevocionalId,
      );
      return index != -1 ? index : 0;
    }

    // Find first unread using reused repository instance
    return _devocionalRepository.findFirstUnreadDevocionalIndex(
      devocionales,
      readDevocionalIds,
    );
  }

  /// One-time migration for users affected by the legacy unread-state bug.
  ///
  /// The bug caused exactly one devotional entry to not be saved as read,
  /// leaving the user stuck on that entry on every cold start.
  ///
  /// Fingerprint: exactly one entry where index N-1 is read, index N is unread,
  /// and index N+1 is read. Only that single entry is filled — no bulk writes.

  /// Reliably compare two devotional lists by their IDs
  /// Avoids hashCode collision bugs
  bool _areDevocionalListsEqual(
    List<Devocional> list1,
    List<Devocional> list2,
  ) {
    if (list1.length != list2.length) return false;

    for (int i = 0; i < list1.length; i++) {
      if (list1[i].id != list2[i].id) return false;
    }

    return true;
  }

  Future<int> _loadStreak() async {
    final spiritualStatsService = SpiritualStatsService();
    // A Drive restore in flight (sign-in/backup restore) may not have
    // written read_dates yet — recomputing the streak now would compute
    // against an empty list and clobber the value restore is about to set.
    final backupState = context.read<BackupBloc>().state;
    final restoreInFlight =
        backupState is BackupSigningIn || backupState is BackupRestoring;
    if (restoreInFlight) {
      debugPrint(
        '🔥 [STREAK] Skipping recordDailyAppVisit — restore in flight ($backupState)',
      );
    } else {
      // Ensure a new calendar day crossed while backgrounded is registered
      // (streak/visit are otherwise only recorded on cold-start initState).
      await spiritualStatsService.recordDailyAppVisit();
    }
    final stats = await spiritualStatsService.getStats();
    if (!mounted) return 0;
    // Update the currentStreak state to ensure UI reflects latest value
    final streak = stats.currentStreak;
    setState(() {
      _currentStreak = streak;
    });
    debugPrint('🔥 Streak loaded and updated: $streak');
    return streak;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_routeSubscribed) {
      final route = ModalRoute.of(context);
      if (route is PageRoute) {
        routeObserver.subscribe(this, route);
        debugPrint(
          '🔄 [DEBUG] Global RouteObserver subscribed for DevocionalesPage',
        );
        _routeSubscribed = true;
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // Audio keeps playing, driven by the system media controls.
      _tracking.pauseTracking();
      debugPrint('🔄 App paused - tracking and criteria timer paused');
    } else if (state == AppLifecycleState.resumed) {
      debugPrint('🔄 App resumed - refreshing state');

      // Only resume tracking if DevocionalesPage is the top-most route.
      // When another page (e.g. SupporterPage) is pushed on top, the
      // lifecycle observer still fires for DevocionalesPage, but we must NOT
      // restart tracking — that would incorrectly count reading time while
      // the user is on a different screen.
      if (_isTopRoute) {
        _tracking.resumeTracking();
      } else {
        debugPrint(
          '🔄 App resumed but DevocionalesPage is NOT top route — skipping tracking resume',
        );
      }

      // Check for updates
      _updateService.checkForUpdate(source: 'resume');

      // Refresh streak data to ensure fire lottie shows current value
      _streakFuture = _loadStreak();

      // Retry initialization if needed based on state
      if (_initState == _PageInitializationState.notStarted ||
          _initState == _PageInitializationState.error) {
        debugPrint(
          '🔄 Retrying BLoC initialization on resume (current state: $_initState)',
        );
        _initializeNavigationBloc();
      }

      // Refresh UI state to ensure everything is in sync
      if (mounted) {
        setState(() {
          debugPrint('🔄 Forcing UI refresh after app resume');
        });
      }

      debugPrint('✅ App resumed - tracking and UI refreshed');
    }
  }

  @override
  void didPush() {
    _isTopRoute = true;
    // Only resume if there's actually something being tracked
    // Otherwise we'll start an empty criteria timer
    debugPrint(
      '📄 DevocionalesPage pushed → checking if tracking should resume',
    );
    final devocionalProvider = Provider.of<DevocionalProvider>(
      context,
      listen: false,
    );
    if (devocionalProvider.currentTrackedDevocionalId != null) {
      _tracking.resumeTracking();
      debugPrint(
        '📄 Tracking resumed for: ${devocionalProvider.currentTrackedDevocionalId}',
      );
    } else {
      debugPrint(
        '📄 No active tracking to resume - waiting for BLoC to initialize',
      );
    }
  }

  @override
  void didPopNext() {
    // When hosted as a shell tab, route pushes/pops happen over the whole
    // shell, so this fires even while another tab is visible. Only react
    // when this page's tab is actually the active one.
    if (widget.isActive?.value == false) return;
    _handleRevealed();
  }

  @override
  void didPushNext() {
    if (widget.isActive?.value == false) return;
    _handleCovered();
  }

  /// Called when this page becomes visible again (route popped back to it,
  /// or its tab re-selected in AppNavigationShell).
  void _handleRevealed() {
    // The RouteAware and isActive paths can both fire for one transition.
    if (_isTopRoute) return;
    _isTopRoute = true;
    // Refresh streak when returning to this page (e.g., from ProgressPage)
    _streakFuture = _loadStreak();

    // Only resume if there's actually something being tracked
    final devocionalProvider = Provider.of<DevocionalProvider>(
      context,
      listen: false,
    );
    if (devocionalProvider.currentTrackedDevocionalId != null) {
      _tracking.resumeTracking();
      debugPrint(
        '📄 DevocionalesPage revealed → tracking resumed & streak refreshed',
      );
    } else {
      debugPrint(
        '📄 DevocionalesPage revealed → no tracking to resume, streak refreshed',
      );
    }
  }

  /// Called when this page is hidden (route pushed on top, or another tab
  /// selected in AppNavigationShell).
  void _handleCovered() {
    if (!_isTopRoute) return;
    _isTopRoute = false;
    _tracking.pauseTracking();
    debugPrint('📄 DevocionalesPage covered → tracking PAUSED');
    if (_audioController != null && _audioController!.isActive) {
      debugPrint('🎵 [DEBUG] Navigation away - stopping audio (force)');
      _audioController!.forceStop();
    }
    // Stop devotional TTS as well — the miniplayer controller is separate
    // from AudioController and must not keep speaking on another tab. The
    // voice engine is shared, so only stop what is this page's own.
    final ttsState = _ttsAudioController.state.value;
    if (ttsState != TtsPlayerState.idle &&
        ttsState != TtsPlayerState.completed &&
        ttsState != TtsPlayerState.error) {
      _ttsAudioController.stop();
    }
  }

  void _handleTabVisibilityChange() {
    if (!mounted) return;
    if (widget.isActive!.value) {
      _handleRevealed();
    } else {
      _handleCovered();
    }
  }

  @override
  void dispose() {
    // Remover listener agregado en initState
    try {
      _ttsAudioController.state.removeListener(_handleTtsStateChange);
    } catch (_) {}
    widget.isActive?.removeListener(_handleTabVisibilityChange);
    _ttsAutoScrollDriver.dispose();
    _mediaSession.detach(_ttsAudioController);
    _ttsAudioController.dispose();
    _ttsMiniplayerPresenter.dispose();
    _fontSizeController.removeListener(_onFontSizeChanged);
    _fontSizeController.dispose();
    _splashAnimController.dispose();
    _tracking.dispose();
    _scrollController.dispose();
    _navigationBloc?.close(); // Clean up BLoC if it was created
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _goToNextDevocional() async {
    if (_navigationBloc == null) return;
    await _navigationHelper.navigate(
      direction: DevocionalNavigationDirection.next,
      isMounted: () => mounted,
      onPostNavigation: () {
        final devocionalProvider = Provider.of<DevocionalProvider>(
          context,
          listen: false,
        );
        if (devocionalProvider.showInvitationDialog) {
          _showInvitation(context);
        }
      },
    );
  }

  void _goToPreviousDevocional() async {
    if (_navigationBloc == null) return;
    await _navigationHelper.navigate(
      direction: DevocionalNavigationDirection.previous,
      isMounted: () => mounted,
    );
  }

  void _showInvitation(BuildContext context) {
    SalvationPrayerDialog.show(context);
  }

  void _showAddPrayerOrThanksgivingChoice() {
    // Log FAB tap event
    getService<IAnalyticsService>().logFabTapped(source: 'devocionales_page');

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return AddEntryChoiceModal(
          source: 'devocionales_page',
          onAddPrayer: _showAddPrayerModal,
          onAddThanksgiving: _showAddThanksgivingModal,
          onAddTestimony: _showAddTestimonyModal,
        );
      },
    );
  }

  void _showAddPrayerModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const AddPrayerModal(),
    );
  }

  void _showAddThanksgivingModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const AddThanksgivingModal(),
    );
  }

  void _showAddTestimonyModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const AddTestimonyModal(),
    );
  }

  void _showFavoritesFeedback(bool wasAdded) {
    if (!mounted) return;
    AppSnackBar.show(
      context,
      wasAdded
          ? 'devotionals_page.added_to_favorites'.tr()
          : 'devotionals_page.removed_from_favorites'.tr(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<BackupBloc, BackupState>(
      listener: (context, state) {
        // Streak load is skipped while a restore is in flight (see
        // _loadStreak) to avoid clobbering it with a recompute against an
        // empty read_dates list — re-run it now that restore has settled.
        if (state is BackupRestored || state is BackupSuccess) {
          setState(() {
            _streakFuture = _loadStreak();
          });
        }
      },
      child: _buildWithBloc(context),
    );
  }

  /// Build loading scaffold while devotionals are initializing
  Widget _buildLoadingScaffold(BuildContext context) {
    return Scaffold(
      appBar: CustomAppBar(
        titleText: 'devotionals.my_intimate_space_with_god'.tr(),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 24),
            Text(
              'devotionals.loading'.tr(),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }

  /// Build error scaffold when initialization fails
  Widget _buildErrorScaffold(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      key: const Key('devocionales_error_scaffold'),
      appBar: CustomAppBar(
        titleText: 'devotionals.my_intimate_space_with_god'.tr(),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.cloud_off_outlined,
                size: 64,
                color: colorScheme.error,
              ),
              const SizedBox(height: 24),
              Text(
                'devotionals.error_loading'.tr(),
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              // Show user-friendly error message
              Text(
                _initErrorMessage ?? 'devotionals.error_no_content'.tr(),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 16,
                runSpacing: 16,
                children: [
                  FilledButton.icon(
                    onPressed: () {
                      developer.log('🔄 User manually triggered retry');
                      _initializeNavigationBloc();
                    },
                    icon: const Icon(Icons.refresh),
                    label: Text('devotionals.retry'.tr()),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      // Navigate to settings to change language/version.
                      // This page may be pushed over the shell (e.g. from
                      // favorites); pop back so the tab switch is visible.
                      Navigator.of(context).popUntil((route) => route.isFirst);
                      AppNavigationShell.selectTab(AppTab.settings);
                    },
                    icon: const Icon(Icons.settings),
                    label: Text('devotionals.go_to_settings'.tr()),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      // Users can still navigate away via the persistent shell bottom bar.
    );
  }

  /// Build UI using Navigation BLoC
  Widget _buildWithBloc(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final themeState = context.watch<ThemeBloc>().state as ThemeLoaded;

    // Listen to DevocionalProvider changes to update BLoC when bible version or language changes
    return Consumer<DevocionalProvider>(
      builder: (context, devocionalProvider, child) {
        // CRITICAL FIX: Check for devotional changes synchronously (no postFrameCallback)
        // Only update if list actually changed (avoid hashCode collision bug)
        if (_navigationBloc != null &&
            _initState == _PageInitializationState.ready &&
            devocionalProvider.devocionales.isNotEmpty) {
          final currentState = _navigationBloc!.state;

          if (currentState is NavigationReady ||
              currentState is NavigationInitial) {
            final newList = devocionalProvider.devocionales;

            // Use reference equality check instead of unreliable hashCode
            final bool listsAreDifferent =
                !identical(_lastProcessedDevocionales, newList) &&
                    (_lastProcessedDevocionales == null ||
                        _lastProcessedDevocionales!.length != newList.length ||
                        !_areDevocionalListsEqual(
                          _lastProcessedDevocionales!,
                          newList,
                        ));

            if (listsAreDifferent) {
              // Schedule update after this build completes (only once per change)
              _lastProcessedDevocionales = newList;
              WidgetsBinding.instance.addPostFrameCallback((_) async {
                if (!mounted || _navigationBloc == null) return;

                // Get fresh stats to find correct unread index in the new version
                final stats = await SpiritualStatsService().getStats();
                _navigationBloc!.add(
                  UpdateDevocionales(newList, stats.readDevocionalIds),
                );
              });
            }
          }
        }

        // Handle initialization states with proper UI feedback
        switch (_initState) {
          case _PageInitializationState.notStarted:
          case _PageInitializationState.loading:
            return _buildLoadingScaffold(context);

          case _PageInitializationState.error:
            return _buildErrorScaffold(context);

          case _PageInitializationState.ready:
            // Continue to BLoC builder if ready
            break;
        }

        // Verify BLoC is actually ready (defensive check)
        if (_navigationBloc == null) {
          return _buildLoadingScaffold(context);
        }

        return BlocListener<DevocionalesNavigationBloc,
            DevocionalesNavigationState>(
          bloc: _navigationBloc!,
          listener: (context, state) {
            debugPrint(
              '[DEVOCIONALES_PAGE] 🔔 BlocListener triggered - state: ${state.runtimeType}',
            );
            if (state is NavigationReady) {
              debugPrint(
                '[DEVOCIONALES_PAGE] ✅ NavigationReady - starting tracking for: ${state.currentDevocional.id}',
              );
              // Start tracking when navigation state changes
              _tracking.clearAutoCompletedExcept(state.currentDevocional.id);
              _tracking.startDevocionalTracking(
                state.currentDevocional.id,
                _scrollController,
              );
            } else {
              debugPrint(
                '[DEVOCIONALES_PAGE] ⏭️ State is not NavigationReady, skipping tracking',
              );
            }
          },
          child: BlocBuilder<DevocionalesNavigationBloc,
              DevocionalesNavigationState>(
            bloc: _navigationBloc!,
            builder: (context, state) {
              if (state is NavigationError) {
                return const Center(child: CircularProgressIndicator());
              }

              Devocional currentDevocional;
              bool canNavigateNext;
              bool canNavigatePrevious;
              String? heroImageUrl;

              if (state is NavigationReady) {
                currentDevocional = state.currentDevocional;
                canNavigateNext = state.canNavigateNext;
                canNavigatePrevious = state.canNavigatePrevious;
                heroImageUrl = state.heroImageUrl;
              } else if (devocionalProvider.devocionales.isNotEmpty) {
                currentDevocional = devocionalProvider.devocionales[0];
                canNavigateNext = devocionalProvider.devocionales.length > 1;
                canNavigatePrevious = false;
              } else {
                return Scaffold(
                  body: Center(
                    child: CircularProgressIndicator(
                      color: colorScheme.primary,
                    ),
                  ),
                );
              }

              final bool isFavorite = devocionalProvider.isFavorite(
                currentDevocional,
              );

              if (!_firstBuildLogged) {
                _firstBuildLogged = true;
                debugPrint(
                  '[DEVOCIONALES_PAGE] 🖼️ first build heroImageUrl='
                  '${heroImageUrl ?? 'null (no hero yet)'}',
                );
              }

              final devotionalsTitle =
                  'devotionals.my_intimate_space_with_god'.tr();

              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: themeState.systemUiOverlayStyle,
                child: Scaffold(
                  drawer: const DevocionalesDrawer(),
                  appBar: heroImageUrl == null
                      ? CustomAppBar(
                          titleWidget: AutoSizeText(
                            devotionalsTitle,
                            maxLines: 1,
                            minFontSize: 10,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  color:
                                      Theme.of(context).colorScheme.onPrimary,
                                ),
                          ),
                          actions: [
                            IconButton(
                              icon: FloatingFontControlButtons.appBarIcon(
                                  color: colorScheme.onPrimary),
                              tooltip: 'bible.adjust_font_size'.tr(),
                              onPressed: _fontSizeController.toggleControls,
                            ),
                          ],
                        )
                      : null,
                  // Hidden while the font panel is open so it cannot cover the
                  // panel's increase button.
                  floatingActionButton: _fontSizeController.showControls
                      ? null
                      : AnimatedFabWithText(
                          onPressed: _showAddPrayerOrThanksgivingChoice,
                          text: 'prayer.add_prayer_thanksgiving_hint'.tr(),
                          fabColor: colorScheme.primary,
                          backgroundColor: colorScheme.secondary,
                          textColor: colorScheme.onPrimaryContainer,
                          iconColor: colorScheme.onPrimary,
                        ),
                  floatingActionButtonLocation:
                      Directionality.of(context) == TextDirection.rtl
                          ? FloatingActionButtonLocation.startFloat
                          : FloatingActionButtonLocation.endFloat,
                  body: UpdateReadyBanner(
                    updateReady: _updateService.updateReady,
                    download: UpdateDownloadNotice(
                      downloading: _updateService.updateDownloading,
                      title: 'update.downloading_title'.tr(),
                      message: 'update.downloading_message'.tr(),
                    ),
                    onRestart: _updateService.applyDownloadedUpdate,
                    title: 'update.ready_title'.tr(),
                    message: 'update.ready_message'.tr(),
                    closeTooltip: 'update.close'.tr(),
                    restartFailedMessage: 'update.restart_failed'.tr(),
                    child: Builder(
                      builder: (context) => Stack(
                        children: [
                          if (heroImageUrl != null)
                            CustomScrollView(
                              controller: _scrollController,
                              slivers: [
                                SliverAppBar(
                                  expandedHeight:
                                      (MediaQuery.of(context).size.height *
                                              0.28)
                                          .clamp(180.0, 260.0),
                                  pinned: true,
                                  backgroundColor: colorScheme.primary,
                                  elevation: 0,
                                  leading: Builder(
                                    builder: (innerContext) => IconButton(
                                      icon: const Icon(
                                        Icons.menu,
                                        color: Colors.white,
                                      ),
                                      onPressed: () => Scaffold.of(innerContext)
                                          .openDrawer(),
                                    ),
                                  ),
                                  title: AutoSizeText(
                                    devotionalsTitle,
                                    maxLines: 1,
                                    minFontSize: 10,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(color: Colors.white),
                                  ),
                                  actions: [
                                    IconButton(
                                      icon:
                                          FloatingFontControlButtons.appBarIcon(
                                              color: Colors.white),
                                      tooltip: 'bible.adjust_font_size'.tr(),
                                      onPressed:
                                          _fontSizeController.toggleControls,
                                    ),
                                  ],
                                  flexibleSpace: FlexibleSpaceBar(
                                    background: DevocionalHeroSection(
                                      imageUrl: heroImageUrl,
                                      date: LocalizedDateFormatter
                                          .formatForContext(
                                        context,
                                      ),
                                      currentStreak: _currentStreak,
                                      streakFuture: _streakFuture,
                                      isFavorite: isFavorite,
                                      onFavoriteToggle: () async {
                                        final wasAdded =
                                            await devocionalProvider
                                                .toggleFavorite(
                                          currentDevocional.id,
                                        );
                                        _showFavoritesFeedback(wasAdded);
                                      },
                                      onShare: () => DevotionalShareFlow.show(
                                        context,
                                        currentDevocional,
                                        imageUrl: heroImageUrl,
                                      ),
                                      onStreakTap: () {
                                        AppNavigationShell.selectTab(
                                          AppTab.progress,
                                        );
                                      },
                                    ),
                                  ),
                                ),
                                SliverToBoxAdapter(
                                  child: _buildContentWidget(
                                    hasHeroImage: true,
                                    currentDevocional: currentDevocional,
                                    isFavorite: isFavorite,
                                    devocionalProvider: devocionalProvider,
                                  ),
                                ),
                              ],
                            )
                          else
                            _buildContentWidget(
                              hasHeroImage: false,
                              currentDevocional: currentDevocional,
                              isFavorite: isFavorite,
                              devocionalProvider: devocionalProvider,
                            ),
                          FeatureHintsGate(
                            service: _featureHintsService,
                            config: _featureHintsConfig,
                          ),
                          if (_fontSizeController.showControls)
                            FloatingFontControlButtons(
                              currentFontSize: _fontSizeController.fontSize,
                              onSizeSelected: _fontSizeController.setFontSize,
                              onReset: _fontSizeController.reset,
                              onClose: _fontSizeController.hideControls,
                            ),
                          if (_splashAnimController.isVisible)
                            Positioned(
                              top: MediaQuery.of(context).padding.top +
                                  kToolbarHeight,
                              right: 0,
                              child: IgnorePointer(
                                child: Lottie.asset(
                                  _splashAnimController.selectedAsset,
                                  width: PostSplashAnimationController
                                      .animationWidth,
                                  repeat: true,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  bottomNavigationBar: _buildBottomNavigationBar(
                    context,
                    currentDevocional,
                    isFavorite,
                    canNavigateNext,
                    canNavigatePrevious,
                    colorScheme,
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  /// Builds the devotional content widget, shared by both hero and non-hero paths.
  ///
  /// [hasHeroImage] determines:
  /// - true: hero image shown, no scrollController needed (parent CustomScrollView handles scroll)
  /// - false: no hero, scrollController needed so content can scroll independently
  Widget _buildContentWidget({
    required bool hasHeroImage,
    required Devocional currentDevocional,
    required bool isFavorite,
    required DevocionalProvider devocionalProvider,
  }) {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      padding: hasHeroImage ? const EdgeInsets.all(16.0) : null,
      child: DevocionalesContentWidget(
        devocional: currentDevocional,
        fontSize: _fontSizeController.fontSize,
        // Hero path: no scroll controller (parent CustomScrollView controls scroll)
        // Non-hero path: pass controller so content can scroll internally
        scrollController: hasHeroImage ? null : _scrollController,
        onStreakBadgeTap: () {
          AppNavigationShell.selectTab(AppTab.progress);
        },
        currentStreak: _currentStreak,
        streakFuture: _streakFuture,
        getLocalizedDateFormat: (context) =>
            LocalizedDateFormatter.formatForContext(context),
        isFavorite: isFavorite,
        onFavoriteToggle: () async {
          final wasAdded = await devocionalProvider.toggleFavorite(
            currentDevocional.id,
          );
          _showFavoritesFeedback(wasAdded);
        },
        onShare: () => DevotionalShareFlow.show(context, currentDevocional),
        petService: _petService,
        // Hero path: hero section renders header, so skip here to avoid duplication
        // Non-hero path: render header normally
        showHeader: !hasHeroImage,
        // Hero path: inside CustomScrollView, so don't wrap in ScrollView
        // Non-hero path: wrap in ScrollView so it can scroll independently
        wrapInScrollView: !hasHeroImage,
        ttsUnits: _ttsSections()?.units,
        currentUnitIndex: _ttsAutoScrollDriver.currentIndex,
      ),
    );
  }

  /// Build bottom navigation bar (shared by both BLoC and Legacy)
  Widget _buildBottomNavigationBar(
    BuildContext context,
    Devocional currentDevocional,
    bool isFavorite,
    bool canNavigateNext,
    bool canNavigatePrevious,
    ColorScheme colorScheme,
  ) {
    return DevocionalesBottomBar(
      currentDevocional: currentDevocional,
      canNavigateNext: canNavigateNext,
      canNavigatePrevious: canNavigatePrevious,
      ttsAudioController: _ttsAudioController,
      onPrevious: _goToPreviousDevocional,
      onNext: _goToNextDevocional,
      onShowInvitation: () => _showInvitation(context),
    );
  }

  void _handleTtsStateChange() {
    try {
      final s = _ttsAudioController.state.value;

      if (s == TtsPlayerState.loading || s == TtsPlayerState.playing) {
        _mediaSession.attach(
          _ttsAudioController,
          title: () => 'devotionals.devotional_of_the_day'.tr(),
          onStop: _closeMiniplayer,
        );
      }

      // Show modal immediately when LOADING starts (instant feedback)
      if ((s == TtsPlayerState.loading || s == TtsPlayerState.playing) &&
          mounted &&
          !_ttsMiniplayerPresenter.isShowing) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _ttsMiniplayerPresenter.isShowing) return;
          debugPrint(
            '🎵 [Modal] Opening modal on state: $s (immediate feedback)',
          );
          _ttsMiniplayerPresenter.showMiniplayerModal(
            context,
            _getCurrentDevocional,
          );
        });
      }

      // Close modal ONLY when audio completes (not on idle/pause/stop)
      // CRITICAL: idle state happens during voice selection, must keep modal open
      if (s == TtsPlayerState.completed) {
        _mediaSession.detach(_ttsAudioController);
        _closeMiniplayer();
      }
    } catch (e) {
      debugPrint('[DevocionalesPage] Error en _handleTtsStateChange: $e');
    }
  }

  void _closeMiniplayer() {
    if (!_ttsMiniplayerPresenter.isShowing) return;
    _ttsMiniplayerPresenter.resetModalState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && Navigator.canPop(context)) {
        debugPrint('🏁 [Modal] Closing modal: nothing more to read');
        Navigator.of(context).pop();
      }
    });
  }

  /// Get the current devotional from BLoC or provider fallback
  Devocional? _getCurrentDevocional() {
    final currentState = _navigationBloc?.state;
    if (currentState is NavigationReady) {
      return currentState.currentDevocional;
    }
    final provider = Provider.of<DevocionalProvider>(context, listen: false);
    return provider.devocionales.isNotEmpty
        ? provider.devocionales.first
        : null;
  }

  /// Builds (and caches) the section resolver for the current devotional,
  /// matching the exact text TtsPlayerWidget speaks. Cached by devotional id +
  /// language so it's not recomputed on every playback tick.
  DevocionalTtsSections? _ttsSections() {
    if (!mounted) return _cachedSections;
    final devocional = _getCurrentDevocional();
    if (devocional == null) return null;
    final language = Localizations.localeOf(context).languageCode;
    final key = '${devocional.id}|$language';
    if (_cachedSectionsKey == key && _cachedSections != null) {
      return _cachedSections;
    }
    final sections = DevocionalTtsSections.build(devocional, language);
    _cachedSections = sections;
    _cachedSectionsKey = key;
    // The resolver just changed identity — clear any index resolved against
    // the previous devotional so the highlight doesn't flash a stale item
    // before the next tick recomputes against the new one.
    _ttsAutoScrollDriver.resetIndex();
    return sections;
  }
}
