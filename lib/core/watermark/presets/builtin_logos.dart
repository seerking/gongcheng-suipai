/// 内置企业 LOGO 规格。
class BuiltinLogoSpec {
  const BuiltinLogoSpec({
    required this.key,
    required this.label,
    required this.assetPath,
  });

  final String key;
  final String label;
  final String assetPath;
}

/// 预置企业 LOGO 列表（下沉至 core 层，供 UI 与配置导入导出服务共用）。
const List<BuiltinLogoSpec> kBuiltinLogos = <BuiltinLogoSpec>[
  BuiltinLogoSpec(
    key: 'huaruicheng',
    label: '华睿诚',
    assetPath: 'assets/logos/huaruicheng.png',
  ),
  BuiltinLogoSpec(
    key: 'lantian',
    label: '兰天项目管理',
    assetPath: 'assets/logos/lantian.png',
  ),
  BuiltinLogoSpec(
    key: 'shaanjian',
    label: '陕建',
    assetPath: 'assets/logos/shaanjian.png',
  ),
];
