// lib/widgets/share_image_card.dart

import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:devocional_nuevo/utils/share_card_layout.dart';
import 'package:flutter/material.dart';

/// Self-contained 1080x1350 card used for off-screen capture. It does not
/// depend on the page theme or on any domain model.
class ShareImageCard extends StatelessWidget {
  static const Color _brandPurple = Color(0xFF6B4FA0);
  static const Color _cream = Color(0xFFFBF7F0);
  static const Color _ink = Color(0xFF2B2438);

  final ShareCardContent content;

  /// Already-resolved image; null renders the gradient fallback.
  final ImageProvider? image;

  const ShareImageCard({super.key, required this.content, this.image});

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
            color: _ink,
            fontSize: 30,
            decoration: TextDecoration.none,
          ),
          child: SizedBox(
            width: ShareCardLayout.cardWidth,
            height: ShareCardLayout.cardHeight,
            child: ColoredBox(
              color: _cream,
              child: Column(
                children: [
                  _buildBand(),
                  Expanded(child: _buildBody(layout)),
                  _buildFooter(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBand() {
    return SizedBox(
      height: ShareCardLayout.imageBandHeight,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_brandPurple, Color(0xFF3E2C6B)],
              ),
            ),
            child: image == null
                ? null
                : Image(
                    image: image!,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stack) =>
                        const SizedBox.shrink(),
                  ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.5),
                  Colors.black.withValues(alpha: 0.2),
                ],
              ),
            ),
          ),
          Positioned(
            left: ShareCardLayout.horizontalPadding,
            right: ShareCardLayout.horizontalPadding,
            bottom: 32,
            child: Text(
              content.headerLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(ShareCardLayout layout) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ShareCardLayout.horizontalPadding,
        ShareCardLayout.bodyTopPadding,
        ShareCardLayout.horizontalPadding,
        ShareCardLayout.bodyBottomPadding,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: Text(
              content.primaryText,
              maxLines: layout.primaryMaxLines,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'serif',
                fontSize: layout.primaryFontSize,
                height: ShareCardLayout.primaryLineHeight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (layout.showSecondary) ...[
            const SizedBox(height: 32),
            Text(
              content.secondaryLabel!,
              style: const TextStyle(
                color: _brandPurple,
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: Text(
                content.secondaryText!,
                maxLines: layout.secondaryMaxLines,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: ShareCardLayout.secondaryFontSize,
                  height: ShareCardLayout.secondaryLineHeight,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      height: ShareCardLayout.footerHeight,
      color: _brandPurple,
      padding: const EdgeInsets.symmetric(
        horizontal: ShareCardLayout.horizontalPadding,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              content.footerLeft,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            content.footerRight,
            style: const TextStyle(color: Colors.white, fontSize: 28),
          ),
        ],
      ),
    );
  }
}
