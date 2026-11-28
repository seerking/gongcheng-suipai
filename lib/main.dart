import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/database/app_database.dart';
import 'core/storage/app_storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final container = ProviderContainer();
  // 预先初始化私有目录与数据库（首次启动将自动写入 4 套预置水印模板）。
  await container.read(appStorageServiceProvider).ensureInitialized();
  await container.read(templatesDaoProvider).ensurePresetTemplatesSeeded();

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const EngineeringSnapshotApp(),
    ),
  );
}
