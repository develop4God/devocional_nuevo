import 'package:devocional_nuevo/blocs/prayer_bloc.dart';
import 'package:devocional_nuevo/blocs/prayer_event.dart';
import 'package:devocional_nuevo/blocs/prayer_state.dart';
import 'package:devocional_nuevo/blocs/testimony_bloc.dart';
import 'package:devocional_nuevo/blocs/testimony_event.dart';
import 'package:devocional_nuevo/blocs/testimony_state.dart';
import 'package:devocional_nuevo/blocs/thanksgiving_bloc.dart';
import 'package:devocional_nuevo/blocs/thanksgiving_event.dart';
import 'package:devocional_nuevo/blocs/thanksgiving_state.dart';
import 'package:devocional_nuevo/blocs/theme/theme_bloc.dart';
import 'package:devocional_nuevo/blocs/theme/theme_state.dart';
import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/models/prayer_model.dart';
import 'package:devocional_nuevo/models/testimony_model.dart';
import 'package:devocional_nuevo/models/thanksgiving_model.dart';
import 'package:devocional_nuevo/services/i_analytics_service.dart';
import 'package:devocional_nuevo/services/service_locator.dart';
import 'package:devocional_nuevo/utils/search_highlighter.dart';
import 'package:devocional_nuevo/utils/search_query_matcher.dart';
import 'package:devocional_nuevo/widgets/add_entry_choice_modal.dart';
import 'package:devocional_nuevo/widgets/add_prayer_modal.dart';
import 'package:devocional_nuevo/widgets/add_testimony_modal.dart';
import 'package:devocional_nuevo/widgets/add_thanksgiving_modal.dart';
import 'package:devocional_nuevo/widgets/animated_fab_with_text.dart';
import 'package:devocional_nuevo/widgets/answer_prayer_modal.dart';
import 'package:devocional_nuevo/widgets/app_scrollbar.dart';
import 'package:devocional_nuevo/widgets/devocionales/app_bar_constants.dart';
import 'package:devocional_nuevo/widgets/collapsible_search_bar.dart';
import 'package:devocional_nuevo/widgets/edit_answered_comment_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

class PrayersPage extends StatefulWidget {
  const PrayersPage({super.key});

  @override
  State<PrayersPage> createState() => _PrayersPageState();
}

class _PrayersPageState extends State<PrayersPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final ScrollController _activePrayersScrollController = ScrollController();
  final ScrollController _answeredPrayersScrollController = ScrollController();
  final ScrollController _thanksgivingsScrollController = ScrollController();
  final ScrollController _testimoniesScrollController = ScrollController();
  final SearchStateController _search = SearchStateController();
  int _lastTabIndex = 0;

  /// Below this body height (landscape with the keyboard up) the search bar
  /// and the tab strip no longer fit together (~130px needed), so the tab strip
  /// is hidden while the search is open.
  static const double _minBodyHeightForTabStrip = 200;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(_closeSearchOnTabChange);
    _search.addListener(_onSearchChanged);

    // Trigger initial loading of prayers, thanksgivings and testimonies
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<PrayerBloc>().add(LoadPrayers());
      context.read<ThanksgivingBloc>().add(LoadThanksgivings());
      context.read<TestimonyBloc>().add(LoadTestimonies());
    });
  }

  void _onSearchChanged() => setState(() {});

  void _closeSearchOnTabChange() {
    if (_tabController.index == _lastTabIndex) return;
    _lastTabIndex = _tabController.index;
    _search.close();
  }

  /// Shared no-results message: only when a query emptied a non-empty list.
  Widget? _buildNoSearchResults(int total, int shown) {
    if (total == 0 || shown > 0) return null;
    return SearchMessage(message: 'prayer.no_search_results'.tr());
  }

  @override
  void dispose() {
    _tabController.removeListener(_closeSearchOnTabChange);
    _search.removeListener(_onSearchChanged);
    _search.dispose();
    _tabController.dispose();
    _activePrayersScrollController.dispose();
    _answeredPrayersScrollController.dispose();
    _thanksgivingsScrollController.dispose();
    _testimoniesScrollController.dispose();
    super.dispose();
  }

  /// Build a modern count badge widget for tab headers
  Widget _buildCountBadge(int count, Color backgroundColor) {
    if (count == 0) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
        boxShadow: [
          BoxShadow(
            color: backgroundColor.withValues(alpha: 0.3),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      child: Text(
        count.toString(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final themeState = context.watch<ThemeBloc>().state as ThemeLoaded;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: themeState.systemUiOverlayStyle,
      child: Scaffold(
        appBar: CustomAppBar(
          titleText: 'prayer.my_prayers'.tr(),
          actions: [
            IconButton(
              icon: const Icon(Icons.search),
              tooltip: 'prayer.search'.tr(),
              onPressed: _search.open,
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final hideTabStrip = _search.isOpen &&
                constraints.maxHeight < _minBodyHeightForTabStrip;
            return Column(
              children: [
                if (_search.isOpen)
                  CollapsibleSearchBar(
                    controller: _search.textController,
                    hintText: 'prayer.search_hint'.tr(),
                    onChanged: _search.setQuery,
                    onClose: _search.close,
                  ),
                // Container para las tabs en la parte blanca
                if (!hideTabStrip)
                  Container(
                    color: colorScheme.surface,
                    child: Row(
                      children: [
                        Expanded(
                          child: TabBar(
                            controller: _tabController,
                            indicatorColor: colorScheme.primary,
                            labelColor: colorScheme.primary,
                            unselectedLabelColor:
                                colorScheme.onSurface.withValues(
                              alpha: 0.6,
                            ),
                            labelPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 0,
                            ),
                            tabs: [
                              // Tab 1: Active Prayers with count badge
                              Tab(
                                height: 72,
                                child: BlocBuilder<PrayerBloc, PrayerState>(
                                  builder: (context, state) {
                                    final count = state is PrayerLoaded
                                        ? state.activePrayersCount
                                        : 0;
                                    return Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(Icons.schedule,
                                                size: 22),
                                            const SizedBox(height: 2),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                'prayer.prayers'.tr(),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.fade,
                                              ),
                                            ),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                'prayer.active'.tr(),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                    fontSize: 13),
                                                maxLines: 1,
                                                overflow: TextOverflow.fade,
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (count > 0)
                                          Positioned(
                                            right: -8,
                                            top: -4,
                                            child: _buildCountBadge(
                                              count,
                                              colorScheme.primary.withValues(
                                                alpha: 0.4,
                                              ),
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                              // Tab 2: Answered Prayers with count badge
                              Tab(
                                height: 72,
                                child: BlocBuilder<PrayerBloc, PrayerState>(
                                  builder: (context, state) {
                                    final count = state is PrayerLoaded
                                        ? state.answeredPrayersCount
                                        : 0;
                                    return Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.check_circle_outline,
                                              size: 22,
                                            ),
                                            const SizedBox(height: 2),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                'prayer.prayers'.tr(),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.fade,
                                              ),
                                            ),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                'prayer.answered_prayers'.tr(),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                    fontSize: 13),
                                                maxLines: 1,
                                                overflow: TextOverflow.fade,
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (count > 0)
                                          Positioned(
                                            right: -8,
                                            top: -4,
                                            child: _buildCountBadge(
                                              count,
                                              Colors.green.shade200,
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                              // Tab 3: Thanksgivings with count badge
                              Tab(
                                height: 72,
                                child: BlocBuilder<ThanksgivingBloc,
                                    ThanksgivingState>(
                                  builder: (context, state) {
                                    final count = state is ThanksgivingLoaded
                                        ? state.thanksgivings.length
                                        : 0;
                                    return Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Text(
                                              '☺️',
                                              style: TextStyle(fontSize: 22),
                                            ),
                                            const SizedBox(height: 2),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                'thanksgiving.thanksgivings'
                                                    .tr(),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (count > 0)
                                          Positioned(
                                            right: -8,
                                            top: -4,
                                            child: _buildCountBadge(
                                              count,
                                              Colors.pink.shade200,
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                              // Tab 4: Testimonies with count badge
                              Tab(
                                height: 72,
                                child:
                                    BlocBuilder<TestimonyBloc, TestimonyState>(
                                  builder: (context, state) {
                                    final count = state is TestimonyLoaded
                                        ? state.testimonies.length
                                        : 0;
                                    return Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Text(
                                              '✨',
                                              style: TextStyle(fontSize: 22),
                                            ),
                                            const SizedBox(height: 2),
                                            FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                'testimony.testimonies'.tr(),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (count > 0)
                                          Positioned(
                                            right: -8,
                                            top: -4,
                                            child: _buildCountBadge(
                                              count,
                                              Colors.purple.shade200,
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                // El contenido expandido
                Expanded(
                  // A tap on empty space closes the search; scroll drags and taps
                  // on cards win the gesture arena, so they do not.
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: _search.close,
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        // Tab 1: Active Prayers
                        BlocBuilder<PrayerBloc, PrayerState>(
                          builder: (context, state) {
                            if (state is PrayerLoading) {
                              return const Center(
                                  child: CircularProgressIndicator());
                            }
                            if (state is PrayerError) {
                              return _buildErrorState(context, state.message,
                                  () {
                                context
                                    .read<PrayerBloc>()
                                    .add(RefreshPrayers());
                              });
                            }
                            if (state is PrayerLoaded) {
                              return _buildActivePrayersTab(context, state);
                            }
                            return const Center(
                                child: CircularProgressIndicator());
                          },
                        ),
                        // Tab 2: Answered Prayers
                        BlocBuilder<PrayerBloc, PrayerState>(
                          builder: (context, state) {
                            if (state is PrayerLoading) {
                              return const Center(
                                  child: CircularProgressIndicator());
                            }
                            if (state is PrayerError) {
                              return _buildErrorState(context, state.message,
                                  () {
                                context
                                    .read<PrayerBloc>()
                                    .add(RefreshPrayers());
                              });
                            }
                            if (state is PrayerLoaded) {
                              return _buildAnsweredPrayersTab(context, state);
                            }
                            return const Center(
                                child: CircularProgressIndicator());
                          },
                        ),
                        // Tab 3: Thanksgivings
                        BlocBuilder<ThanksgivingBloc, ThanksgivingState>(
                          builder: (context, state) {
                            if (state is ThanksgivingLoading) {
                              return const Center(
                                  child: CircularProgressIndicator());
                            }
                            if (state is ThanksgivingError) {
                              return _buildErrorState(context, state.message,
                                  () {
                                context.read<ThanksgivingBloc>().add(
                                      RefreshThanksgivings(),
                                    );
                              });
                            }
                            if (state is ThanksgivingLoaded) {
                              return _buildThanksgivingsTab(context, state);
                            }
                            return const Center(
                                child: CircularProgressIndicator());
                          },
                        ),
                        // Tab 4: Testimonies
                        BlocBuilder<TestimonyBloc, TestimonyState>(
                          builder: (context, state) {
                            if (state is TestimonyLoading) {
                              return const Center(
                                  child: CircularProgressIndicator());
                            }
                            if (state is TestimonyError) {
                              return _buildErrorState(context, state.message,
                                  () {
                                context.read<TestimonyBloc>().add(
                                      RefreshTestimonies(),
                                    );
                              });
                            }
                            if (state is TestimonyLoaded) {
                              return _buildTestimoniesTab(context, state);
                            }
                            return const Center(
                                child: CircularProgressIndicator());
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        floatingActionButton: AnimatedFabWithText(
          onPressed: _showAddPrayerOrThanksgivingChoice,
          text: 'prayer.add_prayer_thanksgiving_hint'.tr(),
          fabColor: colorScheme.primary,
          // Color del círculo con el +
          backgroundColor: colorScheme.secondary,
          // Color del fondo del texto
          textColor: colorScheme.onPrimaryContainer,
          //Color del texto
          iconColor: colorScheme.onPrimary, // Color del icono +
        ),
      ),
    );
  }

  Widget _buildActivePrayersTab(BuildContext context, PrayerLoaded state) {
    final activePrayers = filterBySearchQuery(
      state.activePrayers,
      _search.query,
      (p) => p.text,
    );
    final noResults = _buildNoSearchResults(
      state.activePrayersCount,
      activePrayers.length,
    );
    if (noResults != null) return noResults;

    if (activePrayers.isEmpty) {
      return _buildEmptyState(
        context,
        icon: Icon(
          Icons.schedule,
          size: 80,
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
        ),
        title: 'prayer.no_active_prayers_title'.tr(),
        message: 'prayer.no_active_prayers_description'.tr(),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        context.read<PrayerBloc>().add(RefreshPrayers());
      },
      child: AppScrollbar(
        controller: _activePrayersScrollController,
        child: ListView.builder(
          controller: _activePrayersScrollController,
          padding: const EdgeInsets.all(16),
          itemCount: activePrayers.length,
          itemBuilder: (context, index) {
            final prayer = activePrayers[index];
            return _buildPrayerCard(context, prayer, state, isActive: true);
          },
        ),
      ),
    );
  }

  Widget _buildAnsweredPrayersTab(BuildContext context, PrayerLoaded state) {
    final answeredPrayers = filterBySearchQuery(
      state.answeredPrayers,
      _search.query,
      (p) => p.text,
    );
    final noResults = _buildNoSearchResults(
      state.answeredPrayersCount,
      answeredPrayers.length,
    );
    if (noResults != null) return noResults;

    if (answeredPrayers.isEmpty) {
      return _buildEmptyState(
        context,
        icon: Icon(
          Icons.check_circle_outline,
          size: 80,
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5),
        ),
        title: 'prayer.no_answered_prayers_title'.tr(),
        message: 'prayer.no_answered_prayers_description'.tr(),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        context.read<PrayerBloc>().add(RefreshPrayers());
      },
      child: AppScrollbar(
        controller: _answeredPrayersScrollController,
        child: ListView.builder(
          controller: _answeredPrayersScrollController,
          padding: const EdgeInsets.all(16),
          itemCount: answeredPrayers.length,
          itemBuilder: (context, index) {
            final prayer = answeredPrayers[index];
            return _buildPrayerCard(context, prayer, state, isActive: false);
          },
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context, {
    required Widget icon,
    required String title,
    required String message,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            icon,
            const SizedBox(height: 24),
            Text(
              title,
              style: textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface.withValues(alpha: 0.7),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrayerCard(
    BuildContext context,
    Prayer prayer,
    PrayerLoaded state, {
    required bool isActive,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      color: colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with status badge and actions
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? colorScheme.primary.withValues(alpha: 0.1)
                        : Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isActive ? Icons.schedule : Icons.check_circle_outline,
                        size: 16,
                        color: isActive ? colorScheme.primary : Colors.green,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        prayer.status.displayName,
                        style: textTheme.bodySmall?.copyWith(
                          color: isActive ? colorScheme.primary : Colors.green,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  // Dar más área de toque al botón
                  padding: const EdgeInsets.all(4),
                  child: PopupMenuButton<String>(
                    // Aumentar el área de toque
                    padding: const EdgeInsets.all(8),
                    iconSize: 24,
                    icon: Icon(
                      Icons.more_vert,
                      color: colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                    onSelected: (value) {
                      switch (value) {
                        case 'toggle_status':
                          if (isActive) {
                            _showAnswerPrayerModal(context, prayer);
                          } else {
                            context.read<PrayerBloc>().add(
                                  MarkPrayerAsActive(prayer.id),
                                );
                          }
                          break;
                        case 'edit':
                          AddPrayerModal.show(context, prayerToEdit: prayer);
                          break;
                        case 'edit_answer':
                          _showEditAnsweredCommentModal(context, prayer);
                          break;
                        case 'delete':
                          _showDeleteConfirmation(context, prayer);
                          break;
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'toggle_status',
                        child: Row(
                          children: [
                            Icon(
                              isActive
                                  ? Icons.check_circle_outline
                                  : Icons.schedule,
                              size: 20,
                              color:
                                  isActive ? Colors.green : colorScheme.primary,
                            ),
                            const SizedBox(width: 12), // Más espacio
                            Flexible(
                              child: Text(
                                isActive
                                    ? 'prayer.mark_as_answered'.tr()
                                    : 'prayer.mark_as_active'.tr(),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Show "Edit" option for active prayers OR answered prayers WITHOUT comment
                      if (isActive ||
                          (prayer.answeredComment == null ||
                              prayer.answeredComment!.isEmpty))
                        PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              const Icon(Icons.edit, size: 20),
                              const SizedBox(width: 12),
                              Flexible(
                                child: Text(
                                  'prayer.edit_prayer'.tr(),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      // Show "Edit Answer" option for answered prayers WITH comment
                      if (!isActive &&
                          prayer.answeredComment != null &&
                          prayer.answeredComment!.isNotEmpty)
                        PopupMenuItem(
                          value: 'edit_answer',
                          child: Row(
                            children: [
                              Icon(Icons.edit, size: 20, color: Colors.green),
                              const SizedBox(width: 12),
                              Flexible(
                                child: Text(
                                  'prayer.edit_answered_comment'.tr(),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            const Icon(
                              Icons.delete,
                              size: 20,
                              color: Colors.red,
                            ),
                            const SizedBox(width: 12),
                            Flexible(
                              child: Text(
                                'app.delete'.tr(),
                                style: const TextStyle(color: Colors.red),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6), // Reducido para autofit
            // Prayer text
            HighlightedSearchText(
              text: prayer.text,
              query: _search.query,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 8), // Reducido para autofit
            // Footer with dates
            Row(
              children: [
                Icon(
                  Icons.calendar_month_outlined,
                  size: 16,
                  color: colorScheme.onSurface.withValues(alpha: 0.6),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'prayer.created'.tr({
                      'date':
                          DateFormat('dd/MM/yyyy').format(prayer.createdDate),
                    }),
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  prayer.daysOld == 1
                      ? 'prayer.days_old_single'.tr({
                          'days': prayer.daysOld.toString(),
                        })
                      : 'prayer.days_old_plural'.tr({
                          'days': prayer.daysOld.toString(),
                        }),
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),

            if (prayer.answeredDate != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline,
                    size: 16,
                    color: Colors.green,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'prayer.answered'.tr({
                      'date': DateFormat(
                        'dd/MM/yyyy',
                      ).format(prayer.answeredDate!),
                    }),
                    style: textTheme.bodySmall?.copyWith(color: Colors.green),
                  ),
                ],
              ),
              if (prayer.answeredComment != null &&
                  prayer.answeredComment!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.comment,
                        size: 16,
                        color: Colors.green.shade700,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          prayer.answeredComment!,
                          style: textTheme.bodySmall?.copyWith(
                            color: Colors.green.shade700,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  void _showAnswerPrayerModal(BuildContext context, Prayer prayer) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AnswerPrayerModal(prayer: prayer),
    );
  }

  void _showEditAnsweredCommentModal(BuildContext context, Prayer prayer) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => EditAnsweredCommentModal(prayer: prayer),
    );
  }

  void _showDeleteConfirmation(BuildContext context, Prayer prayer) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('prayer.delete_prayer'.tr()),
        content: Text('prayer.delete_confirmation'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('app.cancel'.tr()),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              context.read<PrayerBloc>().add(DeletePrayer(prayer.id));
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text('app.delete'.tr()),
          ),
        ],
      ),
    );
  }

  void _showAddPrayerOrThanksgivingChoice() {
    // Log FAB tap event
    getService<IAnalyticsService>().logFabTapped(source: 'prayers_page');

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext context) {
        return AddEntryChoiceModal(
          source: 'prayers_page',
          onAddPrayer: () => AddPrayerModal.show(context),
          onAddThanksgiving: () => AddThanksgivingModal.show(context),
          onAddTestimony: () => AddTestimonyModal.show(context),
        );
      },
    );
  }

  Widget _buildErrorState(
    BuildContext context,
    String message,
    VoidCallback onRetry,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 64, color: colorScheme.error),
          const SizedBox(height: 16),
          Text(
            message,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: colorScheme.error),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(onPressed: onRetry, child: Text('prayer.retry'.tr())),
        ],
      ),
    );
  }

  Widget _buildThanksgivingsTab(
    BuildContext context,
    ThanksgivingLoaded state,
  ) {
    final thanksgivings = filterBySearchQuery(
      state.thanksgivings,
      _search.query,
      (t) => t.text,
    );
    final noResults = _buildNoSearchResults(
      state.thanksgivings.length,
      thanksgivings.length,
    );
    if (noResults != null) return noResults;

    if (thanksgivings.isEmpty) {
      return _buildEmptyState(
        context,
        icon: const Text('☺️', style: TextStyle(fontSize: 60)),
        title: 'thanksgiving.no_thanksgivings_title'.tr(),
        message: 'thanksgiving.no_thanksgivings_description'.tr(),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        context.read<ThanksgivingBloc>().add(RefreshThanksgivings());
      },
      child: AppScrollbar(
        controller: _thanksgivingsScrollController,
        child: ListView.builder(
          controller: _thanksgivingsScrollController,
          padding: const EdgeInsets.all(16),
          itemCount: thanksgivings.length,
          itemBuilder: (context, index) {
            final thanksgiving = thanksgivings[index];
            return _buildThanksgivingCard(context, thanksgiving);
          },
        ),
      ),
    );
  }

  Widget _buildThanksgivingCard(
    BuildContext context,
    Thanksgiving thanksgiving,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      color: colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header con icono, texto y acciones, igual que las otras tarjetas
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.pink.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('☺️', style: TextStyle(fontSize: 16)),
                      const SizedBox(width: 4),
                      Text(
                        'thanksgiving.thankful_for'.tr(),
                        style: textTheme.bodySmall?.copyWith(
                          color: Colors.pink,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.all(4),
                  child: PopupMenuButton<String>(
                    padding: const EdgeInsets.all(8),
                    iconSize: 24,
                    icon: Icon(
                      Icons.more_vert,
                      color: colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                    onSelected: (value) {
                      switch (value) {
                        case 'edit':
                          AddThanksgivingModal.show(
                            context,
                            thanksgivingToEdit: thanksgiving,
                          );
                          break;
                        case 'delete':
                          _showDeleteThanksgivingConfirmation(
                            context,
                            thanksgiving,
                          );
                          break;
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            const Icon(Icons.edit, size: 20),
                            const SizedBox(width: 12),
                            Text('thanksgiving.edit_thanksgiving'.tr()),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            const Icon(
                              Icons.delete,
                              size: 20,
                              color: Colors.red,
                            ),
                            const SizedBox(width: 12),
                            Flexible(
                              child: Text(
                                'app.delete'.tr(),
                                style: const TextStyle(color: Colors.red),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // Mostrar el texto completo de thanksgiving debajo del header
            HighlightedSearchText(
              text: thanksgiving.text,
              query: _search.query,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 8),

            // Footer with date
            Row(
              children: [
                Icon(
                  Icons.calendar_month_outlined,
                  size: 16,
                  color: colorScheme.onSurface.withValues(alpha: 0.6),
                ),
                const SizedBox(width: 4),
                Text(
                  'thanksgiving.created'.tr({
                    'date': DateFormat(
                      'dd/MM/yyyy',
                    ).format(thanksgiving.createdDate),
                  }),
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  thanksgiving.daysOld == 1
                      ? 'thanksgiving.days_old_single'.tr({
                          'days': thanksgiving.daysOld.toString(),
                        })
                      : 'thanksgiving.days_old_plural'.tr({
                          'days': thanksgiving.daysOld.toString(),
                        }),
                  style: textTheme.bodySmall?.copyWith(
                    color: Colors.amber.shade700,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteThanksgivingConfirmation(
    BuildContext context,
    Thanksgiving thanksgiving,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('thanksgiving.delete_thanksgiving'.tr()),
        content: Text('thanksgiving.delete_confirmation'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('app.cancel'.tr()),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              context.read<ThanksgivingBloc>().add(
                    DeleteThanksgiving(thanksgiving.id),
                  );
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text('app.delete'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildTestimoniesTab(BuildContext context, TestimonyLoaded state) {
    final testimonies = filterBySearchQuery(
      state.testimonies,
      _search.query,
      (t) => t.text,
    );
    final noResults = _buildNoSearchResults(
      state.testimonies.length,
      testimonies.length,
    );
    if (noResults != null) return noResults;

    if (testimonies.isEmpty) {
      return _buildEmptyState(
        context,
        icon: const Text('✨', style: TextStyle(fontSize: 60)),
        title: 'testimony.no_testimonies_title'.tr(),
        message: 'testimony.no_testimonies_description'.tr(),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        context.read<TestimonyBloc>().add(RefreshTestimonies());
      },
      child: AppScrollbar(
        controller: _testimoniesScrollController,
        child: ListView.builder(
          controller: _testimoniesScrollController,
          padding: const EdgeInsets.all(16),
          itemCount: testimonies.length,
          itemBuilder: (context, index) {
            final testimony = testimonies[index];
            return _buildTestimonyCard(context, testimony);
          },
        ),
      ),
    );
  }

  Widget _buildTestimonyCard(BuildContext context, Testimony testimony) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      color: colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header con icono, texto y acciones
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.purple.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('✨', style: TextStyle(fontSize: 16)),
                      const SizedBox(width: 4),
                      Text(
                        'testimony.my_testimony'.tr(),
                        style: textTheme.bodySmall?.copyWith(
                          color: Colors.purple,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.all(4),
                  child: PopupMenuButton<String>(
                    padding: const EdgeInsets.all(8),
                    iconSize: 24,
                    icon: Icon(
                      Icons.more_vert,
                      color: colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                    onSelected: (value) {
                      switch (value) {
                        case 'edit':
                          AddTestimonyModal.show(
                            context,
                            testimonyToEdit: testimony,
                          );
                          break;
                        case 'delete':
                          _showDeleteTestimonyConfirmation(context, testimony);
                          break;
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            const Icon(Icons.edit, size: 20),
                            const SizedBox(width: 12),
                            Text('testimony.edit_testimony'.tr()),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            const Icon(
                              Icons.delete,
                              size: 20,
                              color: Colors.red,
                            ),
                            const SizedBox(width: 12),
                            Flexible(
                              child: Text(
                                'app.delete'.tr(),
                                style: const TextStyle(color: Colors.red),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            // Mostrar el texto completo de testimony debajo del header
            HighlightedSearchText(
              text: testimony.text,
              query: _search.query,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 8),

            // Footer with date
            Row(
              children: [
                Icon(
                  Icons.calendar_month_outlined,
                  size: 16,
                  color: colorScheme.onSurface.withValues(alpha: 0.6),
                ),
                const SizedBox(width: 4),
                Text(
                  'testimony.created'.tr({
                    'date': DateFormat(
                      'dd/MM/yyyy',
                    ).format(testimony.createdDate),
                  }),
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  testimony.daysOld == 1
                      ? 'testimony.days_old_single'.tr({
                          'days': testimony.daysOld.toString(),
                        })
                      : 'testimony.days_old_plural'.tr({
                          'days': testimony.daysOld.toString(),
                        }),
                  style: textTheme.bodySmall?.copyWith(
                    color: Colors.purple.shade700,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteTestimonyConfirmation(
    BuildContext context,
    Testimony testimony,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('testimony.delete_testimony'.tr()),
        content: Text('testimony.delete_confirmation'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('app.cancel'.tr()),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              context.read<TestimonyBloc>().add(DeleteTestimony(testimony.id));
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text('app.delete'.tr()),
          ),
        ],
      ),
    );
  }
}
