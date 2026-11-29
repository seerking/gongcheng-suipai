# 工程记录（工程随拍）

面向工程建设、施工与监理人员的**离线优先现场水印相机**。手机端随手拍或从相册补打，自动叠加工程名称、施工部位、时间、天气、定位、参建单位等信息，原图与带水印成品分开保存，成品默认同步到系统「相机」相册。

> 本仓库同时用作**版本发布渠道**：推送 `vX.Y.Z` tag 会触发 GitHub Actions 构建 arm64 Release APK，并生成 `latest.json` 更新清单。

当前版本：`1.0.29+30`（以 `pubspec.yaml` 为准）

## 当前能力

- **相机**：CameraX 高清拍照，4:3 / 原比例切换，前后摄、闪光灯、触摸对焦、双指变焦；横竖屏与四向握持自动适配水印方向；快门防连点，连拍后原图落盘与水印合成进入后台串行队列。
- **实时水印预览**：`CustomPaint` 与离屏合成共用同一份纯 `dart:ui` 绘制核心，预览与成品一致。
- **水印模板**：4 套预置模板（工程标准款 / 简洁款 / 企业定制款 / 竖屏专用款），支持横竖屏独立布局、九宫格停靠、整体缩放、最大宽度、颜色透明度、圆角、字段显隐与标签、企业 LOGO、撤销/重做、恢复默认。
- **工程信息**：当前工程名称、预设地址、建设/施工/监理单位、现场负责人；内置 3 套企业 LOGO（华睿诚、兰天项目管理、陕建），也支持从相册选择并拷贝到私有目录。
- **定位**：4 秒定位预算，按实时 GPS → 5 分钟缓存 → 项目预设地址 → 定位失败四级降级，并如实记录来源；Android 原生 Geocoder 逆地理编码，地址支持极简/标准/详细三档精简；可手动填写自定义经纬度或关闭经纬度显示。
- **天气**：定位成功后通过 Open-Meteo 自动获取当天天气，可关闭水印中的天气行。
- **相册补打**：多选系统相册图片，自动读取 EXIF 拍摄时间与 GPS，确认部位/备注后走统一合成流水线。
- **照片存储**：无水印原图与带水印成品分别保存；成品通过原生 MediaStore 写入 `DCIM/Camera`，并在数据库固化拍摄瞬间的业务快照。
- **配置共享**：当前工程配置可导出 JSON 文件分享，或生成 `GCSP1:` 微信口令；同事可一键导入相同水印配置。
- **在线升级**：优先读取自有站点更新清单，失败回退 GitHub Releases；Android 原生下载、校验大小后拉起系统安装器，并提供浏览器下载兜底。
- **离线可用**：断网或定位不可用时，建工程、拍照、水印合成、模板编辑、配置导入导出均不依赖网络。

## 技术栈

| 层 | 选型 |
|---|---|
| 框架 | Flutter 3.x / Dart 3.14+（CI 使用 Flutter 3.50.0） |
| 状态管理 | `flutter_riverpod` |
| 本地数据库 | `drift` + `sqlite3_flutter_libs` |
| 相机 | `camera` + `camera_android_camerax` |
| 定位 | `geolocator` + Android 原生 Geocoder |
| 相册写入 | 原生 MediaStore + `gal` 兜底 |
| 图片/EXIF | `image_picker`、`exif`、纯 `dart:ui` 编解码 |
| 其他 | `path_provider`、`path`、`uuid`、`intl`、`http`、`package_info_plus` |

目标平台：Android（`minSdk 24`），Dart 代码保持跨平台规范。

## 目录结构

```text
lib/
├── app/                    # 根组件、路由
├── core/
│   ├── camera/             # CameraX 控制器、EXIF 解析
│   ├── database/           # Drift 数据库、四张表、DAO
│   ├── location/           # 坐标转换、逆地理、4 秒定位、天气
│   ├── storage/            # 私有目录、原图/成品路径、相册导出
│   ├── update/             # 版本检查与 APK 下载
│   └── watermark/          # 模型、Canvas 绘制、离屏合成、预置模板
├── features/
│   ├── camera/             # 相机主页、拍照/补打流水线
│   ├── home/               # 启动入口与静默检查更新
│   ├── project/            # 水印信息设置、常用部位
│   ├── settings/           # 配置导入导出、设置
│   └── template/           # 模板配置器
└── shared/                 # 升级弹窗、格式化工具
```

私有文件目录（`getApplicationDocumentsDirectory()` 下）：

```text
EngineeringSnapshot/
├── Projects/Project_{projectId}/{original,watermarked}/
├── Logos/
├── Templates/
├── Backup/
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

1. 更新 `pubspec.yaml` 的 `version`（如 `1.0.29+30`）。
2. 提交后打 tag：`git tag v1.0.29 && git push origin v1.0.29`。
3. GitHub Actions 将：
   - 运行 `flutter analyze`；
   - 构建 `--release --target-platform android-arm64` APK；
   - 创建 GitHub Release，上传 APK；
   - 生成 `latest.json`（版本、下载地址、大小、更新说明），推送到下载镜像。
4. 应用内更新默认读取 `https://seerking.com/downloads/gongcheng-suipai/latest.json`，不可用时回退 GitHub Releases API。

签名相关 Secrets：`ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`；未配置时回退 debug 签名，仅用于验证构建。

## 当前边界

- 当前版本以**系统相册**作为主要照片出口，未提供应用内照片归档列表、按日期浏览、批量导出或重新合成 UI。
- 数据库支持多个工程，但界面只维护「当前生效工程」，没有独立项目列表页。
- 水印内容超高时（多个长文本字段 + 大缩放）可能被画布裁切，尚无语义上的字号自适应。
- 更新包目前只校验大小，未校验 SHA-256；下载链路的完整性校验仍在完善。
- 逆地理编码依赖手机系统 Geocoder，国内外不同 ROM 的坐标系/返回字段需要在真机验收。

## 版本发布约定

| 项 | 约定 |
|---|---|
| 版本号 | `v主.次.修订`，如 `v1.0.28` |
| 分支 | `main` 为可发布分支 |
| 发版 | tag `vX.Y.Z` → GitHub Release 附 arm64 APK + 更新清单 |
| 构建产物 | 不入库，走 Release 附件 / CI artifacts |
