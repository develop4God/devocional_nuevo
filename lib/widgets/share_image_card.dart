// lib/widgets/share_image_card.dart

import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:devocional_nuevo/utils/share_card_layout.dart';
import 'package:devocional_nuevo/widgets/store_mark.dart';
import 'package:flutter/material.dart';

/// Self-contained fixed-size card (ShareCardLayout.cardWidth x cardHeight)
/// used for off-screen capture: the verse over the hero image. It does not
/// depend on the page theme or on any domain model.
class ShareImageCard extends StatelessWidget {
  final ShareCardContent content;

  /// Already-resolved image; null renders the gradient fallback.
  final ImageProvider? image;

  /// Already-loaded app logo shown before the footer text; none when null.
  final ImageProvider? logo;

  const ShareImageCard({
    super.key,
    required this.content,
    this.image,
    this.logo,
  });

  static const double _logoSize = 52;
  static final Color _footerRightColor = Colors.white.withValues(alpha: 0.7);

  /// Accent darkened so white text reads on the fallback gradient.
  Color get _accentDark => _darkened(content.accentColor, 0.24);

  static Color _darkened(Color color, double maxLightness) {
    final hsl = HSLColor.fromColor(color);
    if (hsl.lightness <= maxLightness) return color;
    return hsl.withLightness(maxLightness).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final layout = ShareCardLayout(content);
    return Directionality(
      textDirection: content.textDirection,
      child: MediaQuery(
        data: const MediaQueryData(
          size: Size(ShareCardLayout.cardWidth, ShareCardLayout.cardHeight),
        ),
        child: DefaultTextStyle(
          style: const TextStyle(
            color: Colors.white,
            fontSize: 26,
            decoration: TextDecoration.none,
          ),
          child: SizedBox(
            width: ShareCardLayout.cardWidth,
            height: ShareCardLayout.cardHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildBackground(),
                _buildScrim(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: ShareCardLayout.horizontalPadding,
                    vertical: ShareCardLayout.verticalPadding,
                  ),
                  child: Column(
                    children: [
                      _buildHeader(),
                      Expanded(child: _buildVerse(layout)),
                      _buildFooter(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBackground() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_accentDark, _darkened(content.accentColor, 0.14)],
        ),
      ),
      child: image == null
          ? null
          : Image(
              image: image!,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => const SizedBox.shrink(),
            ),
    );
  }

  /// Darkens the photo so the white verse reads on bright images.
  Widget _buildScrim() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.5, 1],
          colors: [
            Colors.black.withValues(alpha: 0.45),
            Colors.black.withValues(alpha: 0.5),
            Colors.black.withValues(alpha: 0.7),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final subLabel = content.headerSubLabel;
    return SizedBox(
      width: double.infinity,
      child: Column(
        children: [
          Text(
            content.headerLabel,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
          ),
          if (subLabel != null && subLabel.isNotEmpty)
            Text(
              subLabel,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 22,
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
        ],
      ),
    );
  }

  /// The verse is centered and scaled down (never truncated) when it is long.
  Widget _buildVerse(ShareCardLayout layout) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: ShareCardLayout.cardWidth -
                2 * ShareCardLayout.horizontalPadding,
          ),
          child: Text(
            content.primaryText,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'serif',
              fontSize: layout.primaryFontSize,
              height: ShareCardLayout.primaryLineHeight,
              fontWeight: FontWeight.w600,
              shadows: const [Shadow(blurRadius: 12, color: Colors.black54)],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Row(
      children: [
        if (logo != null) ...[
          Image(image: logo!, width: _logoSize, height: _logoSize),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Text(
            content.footerLeft,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          ),
        ),
        if (content.footerRightStore != null) ...[
          StoreMark(
            store: content.footerRightStore!,
            size: 22,
            color: _footerRightColor,
          ),
          const SizedBox(width: 8),
        ],
        Text(
          content.footerRight,
          style: TextStyle(fontSize: 22, color: _footerRightColor),
        ),
      ],
    );
  }
}
