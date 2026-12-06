@Tags(['unit', 'utils'])
library;

import 'package:devocional_nuevo/utils/install_origin.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

void _mockTimes(DateTime? install, DateTime? update) =>
    PackageInfo.setMockInitialValues(
      appName: 'app',
      packageName: 'pkg',
      version: '1.0.0',
      buildNumber: '167',
      buildSignature: '',
      installTime: install,
      updateTime: update,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final installed = DateTime(2026, 1, 1, 10);

  group('isExistingInstall', () {
    test('updated long after install => existing', () {
      expect(
        isExistingInstall(installed, installed.add(const Duration(days: 30))),
        isTrue,
      );
    });

    test('update time equals install time (fresh install) => not existing', () {
      expect(isExistingInstall(installed, installed), isFalse);
    });

    test('update within the tolerance of install (fresh install) => new', () {
      expect(
        isExistingInstall(installed, installed.add(const Duration(seconds: 5))),
        isFalse,
      );
    });

    test('update exactly at the tolerance => not existing (strict >)', () {
      expect(
        isExistingInstall(installed, installed.add(installOriginTolerance)),
        isFalse,
      );
    });

    test('update just beyond the tolerance => existing', () {
      expect(
        isExistingInstall(
          installed,
          installed.add(installOriginTolerance + const Duration(seconds: 1)),
        ),
        isTrue,
      );
    });

    test('update before install (clock skew) => not existing', () {
      expect(
        isExistingInstall(
            installed, installed.subtract(const Duration(days: 1))),
        isFalse,
      );
    });

    test('missing timestamps => not existing (card stays hidden)', () {
      expect(isExistingInstall(null, installed), isFalse);
      expect(isExistingInstall(installed, null), isFalse);
      expect(isExistingInstall(null, null), isFalse);
    });
  });

  group('readIsExistingInstall', () {
    test('reads the platform timestamps', () async {
      _mockTimes(installed, installed.add(const Duration(days: 3)));
      expect(await readIsExistingInstall(), isTrue);
    });

    test('fresh install timestamps => false', () async {
      _mockTimes(installed, installed);
      expect(await readIsExistingInstall(), isFalse);
    });

    test('platform without timestamps => false', () async {
      _mockTimes(null, null);
      expect(await readIsExistingInstall(), isFalse);
    });
  });
}
