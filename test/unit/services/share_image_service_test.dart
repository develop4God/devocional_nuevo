@Tags(['unit', 'services'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:devocional_nuevo/models/share_card_content.dart';
import 'package:devocional_nuevo/services/share_image_service.dart';
import 'package:devocional_nuevo/services/i_share_image_renderer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

import '../../helpers/test_helpers.dart';

class FakeRenderer implements IShareImageRenderer {
  Uint8List? result = Uint8List.fromList([1, 2, 3]);
  Object? error;
  int calls = 0;

  @override
  Future<Uint8List?> render(Widget card, BuildContext context) async {
    calls++;
    if (error != null) throw error!;
    return result;
  }
}

void main() {
  const caption = 'Caption text';
  late Directory tempDir;
  late FakeRenderer renderer;
  late List<ShareParams> shared;
  late List<bool> filesExistedAtShare;
  Object? shareError;
  late ShareImageService service;
  late ShareCardContent content;

  /// Pumps a host widget, then runs the share with real async so file IO works.
  Future<Object?> pumpAndShare(WidgetTester tester) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            captured = context;
            return const SizedBox();
          },
        ),
      ),
    );
    return tester.runAsync<Object?>(() async {
      try {
        await service.shareCard(captured, content, caption: caption);
        return null;
      } catch (e) {
        return e;
      }
    });
  }

  setUp(() {
    registerTestServices();
    tempDir = Directory.systemTemp.createTempSync('share_service_test');
    renderer = FakeRenderer();
    shared = [];
    filesExistedAtShare = [];
    shareError = null;
    content = const ShareCardContent(
      headerLabel: 'Bible',
      primaryText: 'In the beginning God created the heavens and the earth.',
      footerLeft: 'Genesis 1:1',
      footerRight: 'Google Play',
    );
    service = ShareImageService(
      renderer: renderer,
      tempDirectoryProvider: () async => tempDir,
      shareFunction: (params) async {
        shared.add(params);
        filesExistedAtShare.addAll(
          (params.files ?? []).map((f) => File(f.path).existsSync()),
        );
        if (shareError != null) throw shareError!;
        return const ShareResult('', ShareResultStatus.success);
      },
      imageResolver: (url, context) async => null,
    );
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  testWidgets('shares PNG file with caption and deletes temp file', (
    tester,
  ) async {
    await pumpAndShare(tester);

    expect(shared, hasLength(1));
    final params = shared.single;
    expect(params.files, hasLength(1));
    expect(params.files!.single.mimeType, 'image/png');
    expect(params.text, caption);
    expect(filesExistedAtShare, [true]);
    expect(tempDir.listSync(), isEmpty);
  });

  testWidgets('falls back to text when renderer returns null', (tester) async {
    renderer.result = null;
    await pumpAndShare(tester);

    expect(shared, hasLength(1));
    expect(shared.single.files, isNull);
    expect(shared.single.text, caption);
    expect(tempDir.listSync(), isEmpty);
  });

  testWidgets('falls back to text when renderer throws', (tester) async {
    renderer.error = StateError('boom');
    await pumpAndShare(tester);

    expect(shared, hasLength(1));
    expect(shared.single.files, isNull);
    expect(shared.single.text, caption);
  });

  testWidgets('share failure propagates and temp file is still deleted', (
    tester,
  ) async {
    shareError = StateError('share failed');
    final thrown = await pumpAndShare(tester);
    expect(thrown, isA<StateError>());

    expect(filesExistedAtShare, [true]);
    expect(tempDir.listSync(), isEmpty);
  });

  testWidgets('shareText shares the caption only, without files', (
    tester,
  ) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            captured = context;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.runAsync(() => service.shareText(caption));

    expect(captured, isNotNull);
    expect(renderer.calls, 0);
    expect(shared, hasLength(1));
    expect(shared.single.files, isNull);
    expect(shared.single.text, caption);
  });

  testWidgets('unmounted context falls back to text without throwing', (
    tester,
  ) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            captured = context;
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => service.shareCard(captured, content, caption: caption),
    );

    expect(renderer.calls, 0);
    expect(shared.single.files, isNull);
    expect(shared.single.text, caption);
  });

  testWidgets('slow image resolution times out and still shares the image', (
    tester,
  ) async {
    content = const ShareCardContent(
      headerLabel: 'Bible',
      primaryText: 'Verse',
      footerLeft: 'Genesis 1:1',
      footerRight: 'Google Play',
      imageUrl: 'https://example.com/slow.webp',
    );
    service = ShareImageService(
      renderer: renderer,
      tempDirectoryProvider: () async => tempDir,
      shareFunction: (params) async {
        shared.add(params);
        return const ShareResult('', ShareResultStatus.success);
      },
      imageResolver: (url, context) => Completer<ImageProvider?>().future,
      imageResolveTimeout: const Duration(milliseconds: 50),
    );
    await pumpAndShare(tester);

    expect(renderer.calls, 1);
    expect(shared.single.files, hasLength(1));
  });

  testWidgets('uses unique file names across repeated calls', (tester) async {
    final names = <String>[];
    service = ShareImageService(
      renderer: renderer,
      tempDirectoryProvider: () async => tempDir,
      shareFunction: (params) async {
        names.add(params.files!.single.path);
        return const ShareResult('', ShareResultStatus.success);
      },
      imageResolver: (url, context) async => null,
    );
    await pumpAndShare(tester);
    await pumpAndShare(tester);

    expect(names, hasLength(2));
    expect(names[0], isNot(names[1]));
  });

  ShareCardContent withImage() => const ShareCardContent(
        headerLabel: 'Bible',
        primaryText: 'Verse',
        footerLeft: 'Genesis 1:1',
        footerRight: 'Google Play',
        imageUrl: 'https://example.com/a.webp',
      );

  ShareImageService serviceWith(ShareImageResolver resolver) =>
      ShareImageService(
        renderer: renderer,
        tempDirectoryProvider: () async => tempDir,
        shareFunction: (params) async {
          shared.add(params);
          return const ShareResult('', ShareResultStatus.success);
        },
        imageResolver: resolver,
      );

  testWidgets('empty imageUrl never calls the image resolver', (tester) async {
    var resolverCalls = 0;
    content = const ShareCardContent(
      headerLabel: 'Bible',
      primaryText: 'Verse',
      footerLeft: 'Genesis 1:1',
      footerRight: 'Google Play',
      imageUrl: '',
    );
    service = serviceWith((url, context) async {
      resolverCalls++;
      return null;
    });
    await pumpAndShare(tester);

    expect(resolverCalls, 0);
    expect(shared.single.files, hasLength(1));
  });

  testWidgets('resolver returning null still shares the image card', (
    tester,
  ) async {
    content = withImage();
    service = serviceWith((url, context) async => null);
    await pumpAndShare(tester);

    expect(renderer.calls, 1);
    expect(shared.single.files, hasLength(1));
  });

  testWidgets('resolver throwing still shares the image card', (tester) async {
    content = withImage();
    service = serviceWith((url, context) async => throw Exception('network'));
    await pumpAndShare(tester);

    expect(renderer.calls, 1);
    expect(shared.single.files, hasLength(1));
  });

  testWidgets('a failing temp-file delete does not mask the share outcome', (
    tester,
  ) async {
    service = ShareImageService(
      renderer: renderer,
      tempDirectoryProvider: () async => tempDir,
      shareFunction: (params) async {
        // Replace the file with a directory so delete() fails.
        final path = params.files!.single.path;
        File(path).deleteSync();
        Directory(path).createSync();
        File('$path/child').writeAsStringSync('x');
        return const ShareResult('', ShareResultStatus.success);
      },
      imageResolver: (url, context) async => null,
    );
    final thrown = await pumpAndShare(tester);

    expect(thrown, isNull);
  });

  testWidgets('delete failure does not replace a share error', (tester) async {
    shareError = StateError('share failed');
    service = ShareImageService(
      renderer: renderer,
      tempDirectoryProvider: () async => tempDir,
      shareFunction: (params) async {
        final path = params.files!.single.path;
        File(path).deleteSync();
        Directory(path).createSync();
        File('$path/child').writeAsStringSync('x');
        throw shareError!;
      },
      imageResolver: (url, context) async => null,
    );
    final thrown = await pumpAndShare(tester);

    expect(thrown, isA<StateError>());
  });
}
