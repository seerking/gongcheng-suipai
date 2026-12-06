import 'package:material_ui/material_ui.dart';

import 'router.dart';

/// 工程随拍 V1.0 根组件与主题配置。
class EngineeringSnapshotApp extends StatelessWidget {
  const EngineeringSnapshotApp({super.key});

  @override
  Widget build(BuildContext context) {
    const primaryBlue = Color(0xFF1565C0);

    return MaterialApp(
      title: '工程记录',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'NotoSansSC',
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryBlue,
          brightness: Brightness.light,
        ),
        appBarTheme: const AppBarTheme(
          centerTitle: false,
          elevation: 0,
        ),
      ),
      initialRoute: AppRoutes.home,
      navigatorObservers: <NavigatorObserver>[appRouteObserver],
      onGenerateRoute: AppRouter.onGenerateRoute,
    );
  }
}
