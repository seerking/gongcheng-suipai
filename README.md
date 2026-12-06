# 工程记录（工程随拍）

面向工程建设、施工与监理人员的**离线优先现场水印相机**。手机端随手拍或从相册补打，自动叠加工程名称、施工部位、时间、天气、定位、参建单位等信息，原图与带水印成品分开保存，成品默认同步到系统「相机」相册。

> 本仓库同时用作**版本发布渠道**：推送 `vX.Y.Z` tag 会触发 GitHub Actions 构建 arm64 Release APK，并生成 `latest.json` 更新清单。

当前版本：`1.0.50+51`（以 `pubspec.yaml` 为准）

## 当前能力

- **相机**：CameraX 高清拍照（`ResolutionPreset.max`），4:3 / 原比例（按相机实时传感器画幅）切换，可选三分九宫格取景辅助线（不写入成片），前后摄、闪光灯与暗处常亮补光（`torch`）、触摸对焦、双指变焦与焦距预设；音量键快门仅在相机页前台监听，切子页/后台/关闭开关时自动归还系统音量控制；横竖屏与四向握持自动适配水印方向；快门防连点，连拍后台串行保存，左下角持久化缩略图直达拍摄记录并提示未同步角标。
- **拍摄记录与无损重打水印**：按工程/日期/施工部位检索历史拍摄记录（重启不丢失），支持多选批量转发微信、批量/单张从原图无损重打水印（留空字段保留原值，保留原始拍摄时间与坐标快照）、批量删除、水印成片与无水印原图对比预览，以及未同步系统相册照片单张/一键补推。
- **实时水印预览**：`CustomPaint` 与离屏合成共用同一份纯 `dart:ui` 绘制核心，独立时钟局部重绘，`style.accentColor` 作用于正文字段标签，支持超高内容自适应缩字号防裁切，预览与成品一致。
- **水印模板**：4 套预置模板（工程标准款 / 简洁款 / 企业定制款 / 竖屏专用款），支持在水印设置页直接切换/复制/重命名/删除自定义模板；支持横竖屏独立布局、九宫格停靠、基于实测边界的无瞬移自由拖拽与 1% 微调、整体缩放、最大宽度、颜色透明度、圆角、字段显隐/增删与标签、企业 LOGO、撤销/重做、恢复默认。
- **工程信息**：多项目切换、新建、重命名与删除（均带未保存修改拦截），维护工程名称、预设地址、建设/施工/监理单位、现场负责人；填写建设单位/负责人并保存时自动补齐缺失模板字段；内置 3 套企业 LOGO（华睿诚、兰天项目管理、陕建），支持相册自选并拷贝到私有目录。
- **定位、海拔与方位角**：全链路 4 秒定位预算（含权限/开关检查），按实时 GPS → 5 分钟缓存 → 项目预设地址 → 定位失败四级降级；Android 原生 Geocoder 逆地理编码，支持极简/标准/详细三档精简；支持自定义经纬度或隐藏经纬度；采集 GPS 海拔与按需订阅 Android 旋转矢量电子罗盘方位角。
- **防篡改网络校时**：开启后通过 HTTP `HEAD` `Date` 响应头 + 单调时钟 `Stopwatch` 锚定真实时间（联网校时防本地改表，离线诚实回退），并在相册补打时强制覆盖原图 EXIF 时间。
- **天气**：定位成功后通过 Open-Meteo 自动获取当天天气，持久化时间戳与坐标（超 3 小时/跨天/跨城自动失效）。
- **相册补打**：多选系统相册图片并实时显示补打进度，单次读盘解析 EXIF 拍摄时间与 GPS 并合成，成品 JPEG 回写拍摄时间与 GPS EXIF，写入 MediaStore 同步保留 `DATE_TAKEN`。
- **照片存储与空间治理**：无水印原图与带水印成品分别保存；成品通过原生 `FileChannel.map` + Bitmap 编码写入系统相册（默认 `DCIM/Camera`，支持在设置中开启按工程名归档至 `DCIM/工程记录/<项目名>/` 并附部位前缀，标准 1440px / 高清 3000px）；设置页提供私有目录占用统计、成品缓存一键清理（严守红线 6 保留原图）、已同步原图清理（自动跳过未同步相册照片）及 7/30 天自动清理策略。
- **配置共享**：当前工程配置可导出 JSON 文件分享或生成 `GCSP1:` 微信口令；导入前自动备份，数据库更新原子化事务提交并在异常时完整回滚。
- **在线升级**：优先读取自有站点更新清单，失败回退 GitHub Releases；Android 原生可取消下载，校验文件大小与 SHA-256 摘要后拉起系统安装器，并提供浏览器下载兜底。
- **离线可用**：断网或定位不可用时，建工程、拍照、水印合成、模板编辑、配置导入导出均不依赖网络。

## 技术栈

| 层 | 选型 |
|---|---|
| 框架 | Flutter 3.x / Dart 3.14+（CI 使用 Flutter 3.50.0） |
| 状态管理 | `flutter_riverpod` |
| 本地数据库 | `drift`（schema v4，含查询索引与唯一约束）+ `sqlite3_flutter_libs` |
| 相机 | `camera` + `camera_android_camerax` |
| 定位 | `geolocator` + Android 原生 Geocoder |
| 相册与分享 | 原生 MediaStore + `gal` 兜底、`share_plus` |
| 图片/EXIF | `image_picker`、`exif`、AndroidX `ExifInterface`、纯 `dart:ui` 编解码 |
| 其他 | `path_provider`、`path`、`uuid`、`intl`、`http`、`package_info_plus`、`crypto` |

目标平台：Android（`minSdk 24`），Dart 代码保持跨平台规范。

## 目录结构

```text
lib/
├── app/                    # 根组件、路由与 RouteObserver
├── core/
│   ├── camera/             # CameraX 控制器、EXIF 解析
│   ├── database/           # Drift 数据库（v4）、四张表、索引、DAO
│   ├── location/           # 坐标转换、逆地理、4 秒定位（含海拔/航向）、天气
│   ├── storage/            # 私有目录统计/清理、原图/成品路径、相册导出（支持分工程目录）
│   ├── time/               # HTTP Date + Stopwatch 防篡改校时服务
│   ├── update/             # 版本检查、SHA-256 校验与 APK 下载
│   └── watermark/          # 模型、Canvas 绘制（自动适配/accentColor）、离屏合成、预置模板/内置 LOGO
├── features/
│   ├── camera/             # 相机主页、提取子组件、拍照/补打流水线
│   ├── home/               # 启动入口、启动后台留存清理与静默检查更新
│   ├── photo/              # 拍摄记录、原图/成片对比、无损重打水印与未同步补推
│   ├── project/            # 水印信息设置、项目/模板切换管理、常用部位
│   ├── settings/           # 配置原子导入导出、拍摄设置、私有存储治理、升级
│   └── template/           # 模板配置器（支持增删字段）
└── shared/                 # 升级弹窗、格式化工具
```

私有文件目录（`getApplicationDocumentsDirectory()` 下）：

```text
EngineeringSnapshot/
├── Projects/Project_{projectId}/{original,watermarked}/
├── Logos/
├── Templates/
├── Backup/                 # 导出的配置 JSON 与导入前自动备份
├── engineering_snapshot.sqlite
└── app_settings.json
```

## 开发

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # Drift 表结构变更后必须执行
flutter analyze
flutter test
```

- 修改 `lib/core/database/tables.dart` 或 DAO 后必须重新生成 `.g.dart`。
- `lib/core/` 不允许 import `lib/features/`；水印渲染核心不依赖 `BuildContext`。
- 更完整的架构、数据协议与红线约定见 [AI_DEV_GUIDE.md](AI_DEV_GUIDE.md)。

## 构建与发版

1. 更新 `pubspec.yaml` 的 `version`（如 `1.0.39+40`）。
2. 提交后打 tag：`git tag v1.0.39 && git push origin v1.0.39`。
3. GitHub Actions 将：
   - 运行 `flutter analyze` 与 `flutter test`；
   - 构建 `--release --target-platform android-arm64` APK；
   - 创建 GitHub Release，上传 APK 与 `latest.json`（含 `sha256` 摘要）；
   - 通过 SCP 原子发布到下载镜像与自有站点（支持 `DEPLOY_KNOWN_HOSTS` 主机指纹校验）。
4. 应用内更新默认读取 `https://seerking.com/downloads/gongcheng-suipai/latest.json`，不可用时回退 GitHub Releases API。

签名相关 Secrets：`ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`；未配置时回退 debug 签名，仅用于验证构建。

## 当前边界

- 逆地理编码依赖手机系统 Geocoder，国内外不同 ROM 的坐标系/返回字段需要在真机验收。
- 无损重打水印依赖应用私有 `original/` 原图，若用户在设置页手动或按留存周期清理了已同步原图，对应记录将无法再次重打。

## 版本发布约定

| 项 | 约定 |
|---|---|
| 版本号 | `v主.次.修订`，如 `v1.0.28` |
| 分支 | `main` 为可发布分支 |
| 发版 | tag `vX.Y.Z` → GitHub Release 附 arm64 APK + 更新清单 |
| 构建产物 | 不入库，走 Release 附件 / CI artifacts |
