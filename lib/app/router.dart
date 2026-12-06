import 'package:material_ui/material_ui.dart';

import '../features/camera/camera_page.dart';
import '../features/home/home_page.dart';
import '../features/project/watermark_info_page.dart';
import '../features/settings/settings_page.dart';

/// 全局路由观察者（用于相机页精确感知栈顶路由状态，避免非相机页劫持硬件音量键）。
final RouteObserver<ModalRoute<void>> appRouteObserver =
    RouteObserver<ModalRoute<void>>();

/// 应用路由名称与路由生成器。
class AppRoutes {
  AppRoutes._();

  static const String home = '/';
  static const String camera = '/camera';
  static const String watermarkSettings = '/watermark-settings';
  static const String settings = '/settings';
}

class AppRouter {
  AppRouter._();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.home:
        return MaterialPageRoute<void>(
          builder: (_) => const HomePage(),
          settings: settings,
        );
      case AppRoutes.camera:
        return MaterialPageRoute<void>(
          builder: (_) => const CameraPage(),
          settings: settings,
        );
      case AppRoutes.watermarkSettings:
        return MaterialPageRoute<void>(
          builder: (_) => const WatermarkInfoPage(),
          settings: settings,
        );
      case AppRoutes.settings:
        return MaterialPageRoute<void>(
          builder: (_) => const SettingsPage(),
          settings: settings,
        );
      default:
        return MaterialPageRoute<void>(
          builder: (_) => const HomePage(),
          settings: settings,
        );
    }
  }
}
