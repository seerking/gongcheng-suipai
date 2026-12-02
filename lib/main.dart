import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/storage/app_storage_service.dart';
import 'features/settings/app_settings_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final container = ProviderContainer();
  // 预先初始化私有目录与本地配置；数据库在首次访问时打开，
  // 其 beforeOpen 会幂等补种 4 套预置模板，无需在启动阶段重复 seed。
  await Future.wait([
    container.read(appStorageServiceProvider).ensureInitialized(),
    container.read(appSettingsProvider.notifier).loadFromDisk(),
  ]);

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const EngineeringSnapshotApp(),
    ),
  );
}
