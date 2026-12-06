import 'package:devocional_nuevo/debug/debug_flags.dart';
import 'package:devocional_nuevo/debug/feature_hints_preview_source.dart';
import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:devocional_nuevo/models/feature_hint_models.dart';
import 'package:devocional_nuevo/services/feature_hints_config.dart';
import 'package:devocional_nuevo/services/i_feature_hints_store.dart';
import 'package:devocional_nuevo/widgets/feature_hints/feature_hint_animation.dart';
import 'package:flutter/material.dart';

/// Debug section previewing the remote feature hints of any
/// Devocionales-assets branch with the real app rendering code.
///
/// Single Responsibility: only the feature hints debug tools. The preview
/// ignores the dismissal and launch-count rules and never writes the store;
/// only the explicit state buttons do.
class DebugFeatureHintsSection extends StatefulWidget {
  static const branchDropdownKey = Key('feature_hints_branch');
  static const codeFieldKey = Key('feature_hints_code');
  static const allReleasesKey = Key('feature_hints_all_releases');
  static const releaseDropdownKey = Key('feature_hints_release');
  static const hintDropdownKey = Key('feature_hints_hint');
  static const resetStateKey = Key('feature_hints_reset_state');
  static const baselineZeroKey = Key('feature_hints_baseline_zero');
  static const baselineInstalledKey = Key('feature_hints_baseline_installed');

  final List<String> branches;
  final bool loadingBranches;
  final IFeatureHintsPreviewSource source;
  final IFeatureHintsStore store;

  /// Installed build number (null when unknown); the next release is +1.
  final Future<int?> Function() installedVersionCode;
  final FeatureHintsConfig config;

  const DebugFeatureHintsSection({
    super.key,
    required this.branches,
    required this.loadingBranches,
    required this.source,
    required this.store,
    required this.installedVersionCode,
    required this.config,
  });

  @override
  State<DebugFeatureHintsSection> createState() =>
      _DebugFeatureHintsSectionState();
}

class _DebugFeatureHintsSectionState extends State<DebugFeatureHintsSection> {
  final TextEditingController _codeController = TextEditingController();

  List<FeatureHintRelease> _releases = const [];
  bool _loadingIndex = false;
  String? _indexError;

  bool _allReleases = false;
  FeatureHintRelease? _manualRelease;
  int _hintIndex = 0;

  String? _animation;
  bool _loadingAnimation = false;
  String? _animationError;

  int? _installedBuild;
  int? _baseline;
  FeatureHintRecord? _record;
  String? _stateError;
  int _stateRequest = 0;

  /// Drops responses of requests superseded by a newer selection.
  int _indexRequest = 0;
  int _animationRequest = 0;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    int? build;
    try {
      build = await widget.installedVersionCode();
    } catch (e) {
      debugPrint('⚠️ FeatureHints debug: build number unavailable: $e');
    }
    if (!mounted) return;
    _installedBuild = build;
    if (build != null) _codeController.text = '${build + 1}';
    await _loadIndex();
  }

  int? get _code => int.tryParse(_codeController.text.trim());

  FeatureHintRelease? get _release {
    if (_allReleases) return _manualRelease;
    final code = _code;
    return code == null ? null : selectFeatureHintRelease(_releases, code);
  }

  Future<void> _loadIndex() async {
    final request = ++_indexRequest;
    setState(() {
      _loadingIndex = true;
      _indexError = null;
      _releases = const [];
      _manualRelease = null;
    });
    try {
      final releases = await widget.source.fetchReleases();
      if (!mounted || request != _indexRequest) return;
      setState(() {
        _releases = releases;
        _manualRelease = releases.isEmpty ? null : releases.first;
      });
    } catch (e) {
      if (!mounted || request != _indexRequest) return;
      setState(() => _indexError = '$e');
    } finally {
      if (mounted && request == _indexRequest) {
        setState(() => _loadingIndex = false);
      }
    }
    await _selectHint(0);
  }

  Future<void> _selectHint(int index) async {
    final request = ++_animationRequest;
    final release = _release;
    setState(() {
      _hintIndex = index;
      _animation = null;
      _animationError = null;
      _loadingAnimation = false;
    });
    _loadState();
    if (release == null || index >= release.hints.length) return;
    setState(() => _loadingAnimation = true);
    try {
      final source = await widget.source.fetchAnimation(
        release.id,
        release.hints[index].lottie,
      );
      if (!mounted || request != _animationRequest) return;
      setState(() => _animation = source);
    } catch (e) {
      if (!mounted || request != _animationRequest) return;
      setState(() => _animationError = '$e');
    } finally {
      if (mounted && request == _animationRequest) {
        setState(() => _loadingAnimation = false);
      }
    }
  }

  /// Persisted state of the selected release; read-only.
  Future<void> _loadState() async {
    final request = ++_stateRequest;
    final release = _release;
    try {
      final baseline = await widget.store.readBaselineVersionCode();
      final record =
          release == null ? null : await widget.store.read(release.id);
      if (!mounted || request != _stateRequest) return;
      setState(() {
        _baseline = baseline;
        _record = record;
        _stateError = null;
      });
    } catch (e) {
      if (!mounted || request != _stateRequest) return;
      setState(() => _stateError = 'State unavailable: $e');
    }
  }

  Future<void> _runStateAction(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _stateError = 'State update failed: $e');
      return;
    }
    await _loadState();
  }

  void _onBranchChanged(String? branch) {
    if (branch == null) return;
    DebugFlags.debugBranchFeatureHints = branch;
    _loadIndex();
  }

  void _onReleaseSourceChanged() => _selectHint(0);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.teal.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.teal.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.auto_awesome_rounded, size: 48, color: Colors.teal),
          const SizedBox(height: 8),
          const Text(
            'Feature Hints Preview',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          _buildBranchDropdown(),
          TextField(
            key: DebugFeatureHintsSection.codeFieldKey,
            controller: _codeController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Version code'),
            onChanged: (_) {
              setState(() {});
              if (!_allReleases) _onReleaseSourceChanged();
            },
          ),
          Row(
            children: [
              const Expanded(child: Text('All releases')),
              Switch(
                key: DebugFeatureHintsSection.allReleasesKey,
                value: _allReleases,
                onChanged: (value) {
                  setState(() => _allReleases = value);
                  _onReleaseSourceChanged();
                },
              ),
            ],
          ),
          if (_loadingIndex)
            const Center(child: CircularProgressIndicator())
          else if (_indexError != null)
            _ErrorText(_indexError!)
          else ...[
            if (_allReleases) _buildReleaseDropdown() else _buildPickedText(),
            if (_release case final release?) ...[
              _buildHintDropdown(release),
              const SizedBox(height: 16),
              _buildPreview(release),
            ],
          ],
          _buildState(),
        ],
      ),
    );
  }

  Widget _buildState() {
    final release = _release;
    final record = _record;
    final build = _installedBuild;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        const Text(
          'Feature hints state',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        if (_stateError != null)
          _ErrorText(_stateError!)
        else ...[
          Text('Baseline versionCode: ${_baseline ?? 'unset'}'),
          if (release != null && record != null) ...[
            Text(
              'Dismissed (${release.id}): ${record.dismissed ? 'yes' : 'no'}',
            ),
            Text('Launches (${release.id}): ${record.launchCount}'),
          ],
        ],
        const SizedBox(height: 8),
        OutlinedButton(
          key: DebugFeatureHintsSection.resetStateKey,
          onPressed: release == null
              ? null
              : () => _runStateAction(
                    () => widget.store.clearRelease(release.id),
                  ),
          child: const Text('Reset state (clear dismissed + launches)'),
        ),
        OutlinedButton(
          key: DebugFeatureHintsSection.baselineZeroKey,
          onPressed: () => _runStateAction(() async {
            if (release != null) await widget.store.clearRelease(release.id);
            await widget.store.writeBaselineVersionCode(0);
          }),
          child: const Text(
            'Set baseline = 0 (existing user, clears dismissed + launches)',
          ),
        ),
        OutlinedButton(
          key: DebugFeatureHintsSection.baselineInstalledKey,
          onPressed: build == null
              ? null
              : () => _runStateAction(
                    () => widget.store.writeBaselineVersionCode(build),
                  ),
          child: const Text(
            'Set baseline = installed code (treat as fresh install)',
          ),
        ),
        const Text(
          'The card decision is made once per session: restart the app to '
          're-evaluate it.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontStyle: FontStyle.italic,
            color: Colors.grey,
          ),
        ),
      ],
    );
  }

  Widget _buildBranchDropdown() {
    if (widget.loadingBranches) {
      return const Center(child: CircularProgressIndicator());
    }
    final branches = widget.branches;
    if (branches.isEmpty) return const SizedBox.shrink();
    return DropdownButton<String>(
      key: DebugFeatureHintsSection.branchDropdownKey,
      value: branches.contains(DebugFlags.debugBranchFeatureHints)
          ? DebugFlags.debugBranchFeatureHints
          : null,
      hint: Text(DebugFlags.debugBranchFeatureHints),
      isExpanded: true,
      items: branches
          .map((b) => DropdownMenuItem(value: b, child: Text(b)))
          .toList(),
      onChanged: _onBranchChanged,
    );
  }

  Widget _buildPickedText() {
    final code = _code;
    if (code == null) return const _ErrorText('Enter a version code');
    final release = _release;
    if (release == null) {
      return _ErrorText('No release for version code $code');
    }
    return Text('Release for $code: ${release.id}');
  }

  Widget _buildReleaseDropdown() {
    if (_releases.isEmpty) return const _ErrorText('The index has no releases');
    return DropdownButton<FeatureHintRelease>(
      key: DebugFeatureHintsSection.releaseDropdownKey,
      value: _manualRelease,
      isExpanded: true,
      items: _releases
          .map(
            (r) => DropdownMenuItem(
              value: r,
              child: Text('${r.id} (minVersionCode ${r.minVersionCode})'),
            ),
          )
          .toList(),
      onChanged: (release) {
        if (release == null) return;
        setState(() => _manualRelease = release);
        _onReleaseSourceChanged();
      },
    );
  }

  Widget _buildHintDropdown(FeatureHintRelease release) {
    if (release.hints.isEmpty) {
      return const _ErrorText('This release has no hints');
    }
    return DropdownButton<int>(
      key: DebugFeatureHintsSection.hintDropdownKey,
      value: _hintIndex < release.hints.length ? _hintIndex : null,
      isExpanded: true,
      items: [
        for (var i = 0; i < release.hints.length; i++)
          DropdownMenuItem(value: i, child: Text(release.hints[i].lottie)),
      ],
      onChanged: (index) {
        if (index != null) _selectHint(index);
      },
    );
  }

  /// Same sizing and caption rules as the real feature hints card.
  Widget _buildPreview(FeatureHintRelease release) {
    if (_loadingAnimation) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_animationError != null) return _ErrorText(_animationError!);
    final animation = _animation;
    if (animation == null || _hintIndex >= release.hints.length) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final screen = MediaQuery.sizeOf(context);
    final caption = resolveFeatureHintCaption(
      release.hints[_hintIndex].captions,
      Localizations.localeOf(context).languageCode,
    );
    return Center(
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxWidth: widget.config.maxWidthFor(screen)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FeatureHintAnimation(
              source: animation,
              caption: '',
              translate: (k) => k.tr(),
              height: widget.config.animationHeightFor(screen),
            ),
            if (caption != null && caption.isNotEmpty)
              Text(
                caption,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  final String message;

  const _ErrorText(this.message);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}
