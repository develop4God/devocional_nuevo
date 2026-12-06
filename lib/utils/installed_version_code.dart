import 'package:package_info_plus/package_info_plus.dart';

/// Installed app versionCode (the build number), or null when it is not a
/// number.
Future<int?> readInstalledVersionCode() async =>
    int.tryParse((await PackageInfo.fromPlatform()).buildNumber);
