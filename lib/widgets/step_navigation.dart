import 'package:devocional_nuevo/extensions/string_extensions.dart';
import 'package:flutter/material.dart';

/// Back / Skip row shared by the onboarding steps and other step-by-step flows.
///
/// A null [onBack] or [onSkip] renders a disabled button; [showBack] and
/// [showSkip] remove it instead (the remaining button keeps its side).
class StepNavigationHeader extends StatelessWidget {
  final VoidCallback? onBack;
  final VoidCallback? onSkip;
  final bool showBack;
  final bool showSkip;

  /// Translation key of the right-hand button.
  final String skipLabelKey;

  final EdgeInsetsGeometry padding;
  final Color? foregroundColor;
  final Key? backButtonKey;
  final Key? skipButtonKey;

  const StepNavigationHeader({
    super.key,
    this.onBack,
    this.onSkip,
    this.showBack = true,
    this.showSkip = true,
    this.skipLabelKey = 'onboarding.onboarding_skip',
    this.padding = const EdgeInsets.symmetric(horizontal: 8.0),
    this.foregroundColor,
    this.backButtonKey,
    this.skipButtonKey,
  });

  ButtonStyle? get _style => foregroundColor == null
      ? null
      : TextButton.styleFrom(foregroundColor: foregroundColor);

  Widget _button(Key? key, String labelKey, VoidCallback? onPressed) =>
      Flexible(
        child: TextButton(
          key: key,
          onPressed: onPressed,
          style: _style,
          child: Text(labelKey.tr(), overflow: TextOverflow.ellipsis),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (showBack)
            _button(backButtonKey, 'onboarding.onboarding_back', onBack)
          else
            const SizedBox.shrink(),
          if (showSkip) _button(skipButtonKey, skipLabelKey, onSkip),
        ],
      ),
    );
  }
}

/// Full-width primary "Next" button shared by the onboarding steps.
class StepNavigationNextButton extends StatelessWidget {
  final VoidCallback? onPressed;

  /// Translation key of the label.
  final String labelKey;

  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Key? buttonKey;

  const StepNavigationNextButton({
    super.key,
    required this.onPressed,
    this.labelKey = 'onboarding.onboarding_next',
    this.padding = const EdgeInsets.all(32.0),
    this.backgroundColor,
    this.foregroundColor,
    this.buttonKey,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          key: buttonKey,
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Text(labelKey.tr(), style: const TextStyle(fontSize: 16)),
        ),
      ),
    );
  }
}
