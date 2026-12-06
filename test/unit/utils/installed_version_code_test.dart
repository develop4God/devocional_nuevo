@Tags(['unit', 'utils'])
library;

import 'package:devocional_nuevo/utils/installed_version_code.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

void _mockBuild(String buildNumber) => PackageInfo.setMockInitialValues(
      appName: 'app',
      packageName: 'pkg',
      version: '1.0.0',
      buildNumber: buildNumber,
      buildSignature: '',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('returns the numeric build number', () async {
    _mockBuild('168');
    expect(await readInstalledVersionCode(), 168);
  });

  test('returns null for an empty build number', () async {
    _mockBuild('');
    expect(await readInstalledVersionCode(), isNull);
  });

  test('returns null for a non-numeric build number', () async {
    _mockBuild('abc');
    expect(await readInstalledVersionCode(), isNull);
  });
}
