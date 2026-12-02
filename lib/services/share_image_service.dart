// lib/services/share_image_service.dart

import 'dart:io';

import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:devocional_nuevo/services/i_share_image_renderer.dart';
import 'package:devocional_nuevo/services/i_share_image_service.dart';
import 'package:devocional_nuevo/widgets/share_image_card.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

typedef TempDirectoryProvider = Future<Directory> Function();
typedef ShareFunction = Future<ShareResult> Function(ShareParams params);
typedef ShareImageResolver = Future<ImageProvider?> Function(
    String url, BuildContext context);

class ShareImageService implements IShareImageService {
  final IShareImageRenderer _renderer;
  final TempDirectoryProvider _tempDirectoryProvider;
  final ShareFunction _shareFunction;
  final ShareImageResolver _imageResolver;
  final Duration _imageResolveTimeout;
  final Duration _staleAfter;
  final ImageProvider _logo;
  static const _logoAsset = 'assets/icons/share_card_logo.png';
  static const _cardPrefix = 'share_card_';

  /// Grace period before a card counts as stale: the target app of an earlier
  /// share may still be reading it when the user shares again.
  static const _defaultStaleAfter = Duration(minutes: 10);
  int _counter = 0;

  ShareImageService({
    required IShareImageRenderer renderer,
    TempDirectoryProvider? tempDirectoryProvider,
    ShareFunction? shareFunction,
    ShareImageResolver? imageResolver,
    Duration imageResolveTimeout = const Duration(seconds: 5),
    Duration? staleAfter,
    ImageProvider logo = const AssetImage(_logoAsset),
  })  : _renderer = renderer,
        _tempDirectoryProvider = tempDirectoryProvider ?? getTemporaryDirectory,
        _shareFunction =
            shareFunction ?? ((params) => SharePlus.instance.share(params)),
        _imageResolver = imageResolver ?? _resolveCachedImage,
        _imageResolveTimeout = imageResolveTimeout,
        _staleAfter = staleAfter ?? _defaultStaleAfter,
        _logo = logo;

  /// Loads [url] through the default cache (works offline when cached) and
  /// decodes it into a [MemoryImage], so the off-screen capture does not
  /// depend on image-cache keys. Returns null on failure so the card shows
  /// its gradient fallback.
  static Future<ImageProvider?> _resolveCachedImage(
    String url,
    BuildContext context,
  ) async {
    try {
      final file = await DefaultCacheManager().getSingleFile(url);
      final provider = MemoryImage(await file.readAsBytes());
      if (context.mounted) await precacheImage(provider, context);
      return provider;
    } catch (e) {
      debugPrint('[ShareImageService] image unavailable for card: $e');
      return null;
    }
  }

  @override
  Future<void> shareText(String text) async {
    await _shareFunction(ShareParams(text: text));
  }

  @override
  Future<void> shareCard(
    BuildContext context,
    ShareCardContent content, {
    required String caption,
    required String fallbackText,
  }) async {
    File? file;
    try {
      final imageUrl = content.imageUrl;
      final image = imageUrl == null || imageUrl.isEmpty
          ? null
          : await _resolveImageOrNull(imageUrl, context);
      if (context.mounted) await _precacheLogo(context);
      final bytes = context.mounted
          ? await _renderer.render(
              ShareImageCard(content: content, image: image, logo: _logo),
              context,
            )
          : null;
      if (bytes != null) {
        final dir = await _tempDirectoryProvider();
        await _deleteStaleCards(dir);
        final name =
            '$_cardPrefix${DateTime.now().microsecondsSinceEpoch}_${_counter++}.png';
        file = await File(p.join(dir.path, name)).writeAsBytes(bytes);
      } else {
        debugPrint('[ShareImageService] no image rendered, text fallback');
      }
    } catch (e, st) {
      debugPrint('[ShareImageService] image render failed: $e\n$st');
      file = null;
    }

    // The card is not deleted here: the share future can resolve once the
    // chooser opens, before the target app has read the file. Stale cards are
    // removed by the next share instead.
    await _shareFunction(
      file == null
          ? ShareParams(text: fallbackText)
          : ShareParams(
              text: caption,
              files: [XFile(file.path, mimeType: 'image/png')],
            ),
    );
  }

  /// The logo is loaded before the capture so it is in the first frame; a
  /// failure only costs the logo, never the card.
  Future<void> _precacheLogo(BuildContext context) async {
    try {
      await precacheImage(_logo, context);
    } catch (e) {
      debugPrint('[ShareImageService] logo unavailable for card: $e');
    }
  }

  /// Image problems (error or timeout) only cost the photo, never the card.
  Future<ImageProvider?> _resolveImageOrNull(
    String url,
    BuildContext context,
  ) async {
    try {
      // A fresh async closure yields a properly typed Future<ImageProvider?>
      // even when the resolver's own future has a narrower static type.
      final Future<ImageProvider?> pending =
          (() async => await _imageResolver(url, context))();
      return await pending.timeout(_imageResolveTimeout, onTimeout: () => null);
    } catch (e) {
      debugPrint('[ShareImageService] image resolve failed: $e');
      return null;
    }
  }

  /// Best-effort cleanup of cards older than the grace period; a failed delete must
  /// never block the new share.
  Future<void> _deleteStaleCards(Directory dir) async {
    try {
      final cutoff = DateTime.now().subtract(_staleAfter);
      await for (final entity in dir.list()) {
        final name = p.basename(entity.path);
        if (!name.startsWith(_cardPrefix) || !name.endsWith('.png')) continue;
        try {
          if ((await entity.stat()).modified.isAfter(cutoff)) continue;
          await entity.delete(recursive: true);
        } catch (e) {
          debugPrint('[ShareImageService] stale card cleanup failed: $e');
        }
      }
    } catch (e) {
      debugPrint('[ShareImageService] stale card listing failed: $e');
    }
  }
}
