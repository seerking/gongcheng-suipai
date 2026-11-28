import 'package:material_ui/material_ui.dart';

import '../features/camera/camera_page.dart';
import '../features/home/home_page.dart';
import '../features/photo/photo_archive_page.dart';
import '../features/project/project_list_page.dart';
import '../features/settings/settings_page.dart';
import '../features/template/template_list_page.dart';
import '../features/watermark_debug/watermark_debug_page.dart';

/// 应用路由名称与路由生成器。
class AppRoutes {
  AppRoutes._();

  static const String home = '/';
  static const String camera = '/camera';
  static const String projects = '/projects';
  static const String photos = '/photos';
  static const String templates = '/templates';
  static const String settings = '/settings';
  static const String watermarkDebug = '/watermark-debug';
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
      case AppRoutes.projects:
        return MaterialPageRoute<void>(
          builder: (_) => const ProjectListPage(),
          settings: settings,
        );
      case AppRoutes.photos:
        return MaterialPageRoute<void>(
          builder: (_) => const PhotoArchivePage(),
          settings: settings,
        );
      case AppRoutes.templates:
        return MaterialPageRoute<void>(
          builder: (_) => const TemplateListPage(),
          settings: settings,
        );
      case AppRoutes.settings:
        return MaterialPageRoute<void>(
          builder: (_) => const SettingsPage(),
          settings: settings,
        );
      case AppRoutes.watermarkDebug:
        return MaterialPageRoute<void>(
          builder: (_) => const WatermarkDebugPage(),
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
