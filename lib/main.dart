import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/database/app_database.dart';
import 'core/storage/app_storage_service.dart';
import 'features/settings/app_settings_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final container = ProviderContainer();
  // 预先初始化私有目录、数据库（自动写入 4 套预置模板）与本地持久化配置。
  await container.read(appStorageServiceProvider).ensureInitialized();
  await container.read(templatesDaoProvider).ensurePresetTemplatesSeeded();
  await container.read(appSettingsProvider.notifier).loadFromDisk();

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const EngineeringSnapshotApp(),
    ),
  );
}
