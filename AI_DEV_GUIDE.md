# 工程记录（工程随拍）开发规范与现状基线

> **给 AI 开发代理 / 新接手同学的指令**
> 1. 先完整阅读本文，再改代码。本文描述的是**当前代码的真实状态**，不是最初的产品设想。
> 2. 第 2 节的 7 条技术红线优先级最高，任何实现不得违背。
> 3. 遵循最小改动原则，不要为了“顺手”重构已验收模块；改完必须执行 `flutter analyze`，涉及 Drift 表结构必须重新生成代码。
> 4. 旧版 V1.0 六阶段计划中的照片归档、批量导出、项目列表等能力当前**未实现**，不要按旧文档直接补页面。

---

## 1. 产品与技术栈

- **产品名**：工程记录（历史名：工程随拍）
- **定位**：面向工程建设、施工、监理人员的离线优先现场水印相机。核心闭环：拍照 / 相册补打 → 叠加工程水印 → 原图与成品分存 → 成品写入系统相册。
- **平台**：Android 优先（`minSdk 24`），Dart 代码保持跨平台规范。
- **版本**：以 `pubspec.yaml` 为准（当前 `1.0.50+51`）。

| 能力 | 选型 | 备注 |
|---|---|---|
| 框架 | Flutter 3.x / Dart 3.14+ | CI 固定 Flutter 3.50.0 |
| 状态管理 | `flutter_riverpod` | 全局单例用 `Provider` / `StreamProvider` |
| 数据库 | `drift` + `sqlite3_flutter_libs` | schema v4，后台 isolate 打开 SQLite |
| 相机 | `camera` + `camera_android_camerax` | `ResolutionPreset.max` |
| 定位 | `geolocator` + Android 原生 Geocoder | 不使用 Google Geocoding |
| 相册与分享 | 原生 MediaStore + `gal` 兜底、`share_plus` | 成品写入 `DCIM/Camera` 并保留 `DATE_TAKEN` |
| 图片/EXIF | `image_picker`、`exif`、AndroidX `ExifInterface`、纯 `dart:ui` | 合成不走 `RepaintBoundary`，Android 回写 EXIF |
| 其他 | `path_provider`、`path`、`uuid`、`intl`、`http`、`package_info_plus`、`crypto` | 配置文件分享/选择走原生通道，APK 更新校验 SHA-256 |

> 代码统一 `import 'package:material_ui/material_ui.dart';` 获取 Material 组件；不要与 `flutter/material.dart` 混用。

---

## 2. 七条技术红线

### 红线 1：纯 `dart:ui` Canvas 统一渲染

- 禁止使用 `RepaintBoundary.toImage()` 合成成品。
- 界面实时预览用 `CustomPaint`，后台成品用 `ui.PictureRecorder` + `ui.Canvas`，两者必须调用**同一个** `WatermarkCanvasDrawer`。
- `WatermarkCanvasDrawer`、`WatermarkComposer` 不依赖 `BuildContext`。

### 红线 2：归一化坐标与相对比例尺寸

- 模板中位置 `x/y`、宽度 `maxWidth`、缩放 `scale`、透明度 `opacity` 均使用 `[0,1]` 归一化值。
- 字号、边距、圆角基于 `baseShortSide = 1080.0` 设计；渲染时统一乘以 `scaleFactor = min(width,height) / baseShortSide * layout.scale`。
- 禁止在模板中硬编码绝对像素。

### 红线 3：手势冲突与交互边界

- 禁止在同一个 `GestureDetector` 中同时注册 `onPanUpdate` 与 `onScaleUpdate`。
- 拖拽/缩放统一走 `onScaleStart/Update/End`，以 `pointerCount` 区分单指平移与双指缩放。
- 位置必须钳制在画布内。
- V1 不做任意角度旋转，只做九宫格停靠、位置微调与整体缩放。

### 红线 4：原生图像内存管理

- 原图最长边超过 `WatermarkComposer.maxLongSidePx`（当前 **2400px**）时等比降采样。2400 是产品取舍：在保证工程资料可读性的前提下，比 3000px 减少约 36% 像素，显著降低连拍峰值内存。
- `ui.ImmutableBuffer`、`ui.ImageDescriptor`、`ui.Codec`、`ui.Image`、`ui.Picture`、`ui.Paragraph` 必须在 `try/finally` 或明确的生命周期内 `dispose()`。
- LOGO 解码使用 `allowUpscaling: false`；LOGO 损坏时降级为“无 LOGO”继续合成，不得让整张照片失败。

### 红线 5：国内坐标系与定位降级

- 数据库只存 **WGS-84** 原始经纬度，禁止伪造地址。
- 禁止调用 Google Geocoding。
- 逆地理抽象为 `GeocodingService`。当前生产实现是 Android 原生 `Geocoder`（按 AOSP 契约传 WGS-84，由厂商位置服务内部纠偏）；`coordinate_converter.dart` 提供 WGS-84 ↔ GCJ-02 互转，供未来接入高德/腾讯时使用。
- 定位预算 4 秒，按以下优先级降级并如实记录来源：
  1. `live_gps`：实时定位
  2. `cached_gps`：应用内存缓存（高精度 5 分钟 / 粗略定位 30 秒）或系统最近位置
  3. `project_preset`：当前工程预设地址
  4. `failed`：定位失败
- 权限被拒 / 系统定位关闭时必须给出中文说明与跳转设置入口。

### 红线 6：原图分离、快照防失真、相册双保险

- 每次拍照或补打都必须分别保存**无水印原图**与**带水印成品**；任何删除成品操作不得误删原图。
- 写 `Photos` 时必须把拍摄瞬间的业务信息固化进 `metadataJson`（工程名、单位、负责人、部位、备注、地址、天气、LOGO 路径等），后续重合成优先读快照。
- 成品默认同步到系统「相机」相册（`DCIM/Camera`），可在设置中关闭自动同步。

### 红线 7：分层与质量门槛

- `lib/core/` 禁止 import `lib/features/`。
- 渲染核心禁止依赖 `BuildContext`。
- 每次修改后执行 `flutter analyze`，要求零 Error、无明显 Warning。
- 修改 `tables.dart` / DAO 后执行：
  ```bash
  dart run build_runner build --delete-conflicting-outputs
  ```

---

## 3. 目录结构

```text
lib/
├── app/
│   ├── app.dart                  # MaterialApp、主题
│   └── router.dart               # home/camera/watermark-settings/settings 路由
├── core/
│   ├── camera/
│   │   ├── camera_controller_manager.dart  # CameraX 生命周期、串行化操作、变焦/对焦/闪光灯
│   │   └── exif_helper.dart                # 方向、拍摄时间、GPS 解析
│   ├── database/
│   │   ├── app_database.dart     # Drift、迁移、Provider
│   │   ├── tables.dart           # Projects / Photos / Templates / QuickParts
│   │   └── daos/                 # 四张表 DAO
│   ├── location/
│   │   ├── coordinate_converter.dart  # WGS-84 ↔ GCJ-02
│   │   ├── geocoding_service.dart     # 原生 Geocoder + 地址三档精简
│   │   ├── location_service.dart      # 4 秒四级降级
│   │   └── weather_service.dart       # Open-Meteo
│   ├── storage/
│   │   ├── app_storage_service.dart   # 私有目录、LOGO/照片路径
│   │   └── gallery_export_service.dart# 原生相册写入 + Gal 兜底
│   ├── update/
│   │   └── app_update_service.dart    # 清单检查、下载、安装
│   └── watermark/
│       ├── models/watermark_models.dart       # 模板/布局/字段/渲染上下文
│       ├── engine/watermark_canvas_drawer.dart# 纯 Canvas 绘制核心
│       ├── engine/watermark_preview_widget.dart
│       ├── engine/watermark_composer.dart     # 离屏合成
│       └── presets/preset_templates.dart      # 4 套预置模板
├── features/
│   ├── camera/                   # 相机主页、提取子组件、拍照/相册补打流水线
│   ├── home/                     # 启动入口、留存清理与静默检查更新
│   ├── photo/                    # 拍摄记录、原图/成片对比、无损重打水印与未同步补推
│   ├── project/                  # 水印信息设置、项目/模板管理、常用部位
│   ├── settings/                 # 配置共享、拍摄设置、私有存储治理、版本升级
│   └── template/                 # 模板配置器
└── shared/                       # 升级弹窗、文件名格式化
```

---

## 4. 数据层

### 4.1 Schema（`schemaVersion = 4`）

| 表 | 关键字段 | 说明 |
|---|---|---|
| `Projects` | `id` TEXT PK、`name`、`address`、`clientUnit`、`contractorUnit`、`supervisorUnit`、`manager`、`logoPath` nullable、`isCurrent`、`createdAt`、`updatedAt` | 同一时刻至多一个 `isCurrent = true`（事务 + 部分唯一索引保证） |
| `Photos` | `id`、`projectId` FK cascade、`partName`、`remark`、`shootTime`、`wgs84Lat/Lng`、`addressText`、`locationSource`、`orientation`、`originalPath`、`watermarkedPath`、`templateId`、`metadataJson`、`isImported`、`syncedToGallery` | 原图与成品路径分离；含 `(project_id, shoot_time DESC)` 索引 |
| `Templates` | `id`、`name`、`schemaVersion`、`isDefault`、`isPreset`、`configJson`、`createdAt`、`updatedAt` | 预置模板不可删除；部分唯一索引保证至多一个 `isDefault = true` |
| `QuickParts` | `id`、`projectId` FK cascade、`partName`、`useCount`、`lastUsedAt` | 含 `(project_id, part_name)` 唯一索引与频次排序索引 |

数据库文件：`EngineeringSnapshot/engineering_snapshot.sqlite`，通过 `NativeDatabase.createInBackground` 打开。

### 4.2 迁移与预置模板

- v1 → v2：仅把仍是旧默认值的预置模板圆角升级为 22/24/20。
- v2 → v3：仅把仍是旧默认值的横屏 `maxWidth` 从 0.52/0.54/0.56 收窄到 0.47/0.49/0.50。
- v3 → v4：新增 `Photos.syncedToGallery` 列，清理历史脏数据后补建 5 个查询/唯一索引。
- `beforeOpen` 开启外键并调用 `ensurePresetTemplatesSeeded()` 幂等补种 4 套预置模板，同时为旧版工程标准款补入 `weather` 字段。

### 4.3 `metadataJson` 快照协议

```json
{
  "projectName": "XX 工程",
  "partName": "1#楼三层梁板",
  "remark": "钢筋验收",
  "shootTime": "2026-11-30T10:20:30.000",
  "address": "西安市雁塔区科技二路",
  "wgs84Lat": 34.23,
  "wgs84Lng": 108.88,
  "locationSource": "live_gps",
  "clientUnit": "建设单位",
  "contractorUnit": "施工单位",
  "supervisorUnit": "监理单位",
  "manager": "张工",
  "weather": "晴 18℃",
  "logoPath": "/.../Logos/logo_xxx.png"
}
```

### 4.4 存储目录

```text
EngineeringSnapshot/
├── Projects/Project_{projectId}/
│   ├── original/{photoId}.jpg
│   └── watermarked/{photoId}_wm.jpg
├── Logos/            # 自定义 logo_{projectId}_{ts}.png / 内置 builtin_{key}.png
├── Templates/        # 导出的模板 JSON
├── Backup/           # 导出的配置 JSON
├── engineering_snapshot.sqlite
└── app_settings.json
```

> 内置 LOGO 文件（`builtin_*.png`）在多个工程间共享，删除工程/切换 LOGO 时**不得删除**该文件；`deleteLogoFileIfExists` 已对此做保护。

---

## 5. 水印模板协议

### 5.1 顶层结构

```json
{
  "schemaVersion": 1,
  "baseShortSide": 1080.0,
  "style": {
    "backgroundColor": "#99000000",
    "headerColor": "#E61565C0",
    "textColor": "#FFFFFFFF",
    "bodyTextColor": "#FFFFFFFF",
    "accentColor": "#FFFFCA28",
    "baseFontSize": 32.0,
    "titleFontSize": 38.0,
    "fontWeight": "normal",
    "borderRadius": 22.0,
    "padding": 20.0,
    "lineSpacing": 1.35,
    "textShadow": true
  },
  "portraitLayout": {
    "anchor": "bottomLeft",
    "x": 0.03,
    "y": 0.68,
    "maxWidth": 0.86,
    "scale": 1.0,
    "opacity": 1.0
  },
  "landscapeLayout": {
    "anchor": "bottomLeft",
    "x": 0.02,
    "y": 0.62,
    "maxWidth": 0.47,
    "scale": 0.95,
    "opacity": 1.0
  },
  "logoConfig": {
    "visible": true,
    "position": "topLeft",
    "size": 88.0,
    "opacity": 1.0
  },
  "fields": [
    { "fieldKey": "project_name", "label": "工程名称", "visible": true, "isHeader": true },
    { "fieldKey": "part_name", "label": "施工部位", "visible": true },
    { "fieldKey": "shoot_time", "label": "拍摄时间", "visible": true },
    { "fieldKey": "weather", "label": "当天天气", "visible": true },
    { "fieldKey": "address", "label": "拍摄地点", "visible": true },
    { "fieldKey": "coordinates", "label": "经 纬 度", "visible": true },
    { "fieldKey": "contractor_unit", "label": "施工单位", "visible": true },
    { "fieldKey": "supervisor_unit", "label": "监理单位", "visible": true },
    { "fieldKey": "remark", "label": "现场备注", "visible": true }
  ],
  "sourcePresetId": "preset_engineering_standard"
}
```

- `schemaVersion` 当前仅支持 1；导入更高版本会明确报错。
- `baseShortSide` 默认 1080，限制在 360～2160。
- `bodyTextColor` 可选，缺省回退 `textColor`，兼容旧模板。
- `sourcePresetId` 可选，复制自定义模板时记录来源，用于“恢复默认”。

### 5.2 字段 key

`project_name`、`part_name`、`remark`、`shoot_time`、`address`、`coordinates`、`client_unit`、`contractor_unit`、`supervisor_unit`、`manager`、`weather`、`static_text`。

- `shoot_time` 支持 `timeFormat`（如 `yyyy-MM-dd HH:mm:ss`），保存/导入时校验；非法格式回退默认格式。
- `static_text` 使用 `staticText` 字段。
- `address` 在来源为 `project_preset` 时自动追加「（预设）」；失败时显示「定位失败」。

### 5.3 布局语义

- `anchor`：九宫格锚点。**居中类锚点会忽略 x/y**；右/下类锚点在坐标接近边缘或越界时会贴边钳制。
- `maxWidth`：面板最大宽度占画布宽度的比例，限制 0.25～0.98。
- `scale`：整体缩放，限制 0.5～2.0；`opacity` 限制 0.1～1.0。
- 超长文本按 `maxWidth` 自动折行，底板高度随内容撑开；内容超出画布时会被裁剪（已知限制，见第 9 节）。

### 5.4 渲染管线

```text
Template.configJson
  → WatermarkTemplateConfig.fromJsonString
  → WatermarkCanvasDrawer.draw（预览 / 合成共用）
  → PictureRecorder → Picture.toImage
  → 原生 Bitmap JPEG（Android）或 PNG 兜底
```

- 输出最长边不超过 `2400px`，JPEG 质量默认 92。
- Android 通过 MethodChannel `encodeRgbaToJpeg` 走原生编码；无原生通道时回退 PNG 写入（扩展名仍为 `.jpg`，相册写入靠 magic 识别）。
- 预览与成品必须使用同一 `WatermarkCanvasDrawer`，不得各自实现排版。

### 5.5 预置模板

| ID | 名称 | 默认 | 特点 |
|---|---|---|---|
| `preset_engineering_standard` | 工程标准款 | 是 | 蓝色标题栏 + 深黑底板，完整工程信息 |
| `preset_minimal` | 简洁款 | 否 | 无色块、强阴影，仅核心字段 |
| `preset_enterprise` | 企业定制款 | 否 | 顶部 LOGO + 三方单位 + 负责人 |
| `preset_portrait_special` | 竖屏专用款 | 否 | 底部通栏紧凑排版，竖拍优化 |

预置模板不可删除；可在模板配置器中复制为自定义模板后修改。

---

## 6. 核心流程

### 6.1 启动

```text
main()
  → 初始化私有目录（AppStorageService）
  → 读取 app_settings.json
  → HomePage → CameraPage（首次访问数据库时 beforeOpen 幂等补种预置模板）
  → 静默检查更新（有更新时弹窗）
```

### 6.2 拍照与保存流水线

1. 快门防连点锁 `_capturing`；同步快照工程、模板、部位、备注、定位、天气、拍摄时间。
2. `CameraControllerManager.takePicture()`：与初始化/切摄/释放共用串行队列，避免生命周期竞态。
3. 快门解锁后，保存任务进入 `_saveQueue` 串行后台队列。
4. `PhotoCapturePipeline.processPhoto`：
   - 原图复制到 `Projects/Project_{id}/original/`
   - 构造 `WatermarkRenderContext` 并序列化为 `metadataJson`
   - `WatermarkComposer.composeFromFile` 合成成品
   - 写 `Photos` 表
   - 更新 `QuickParts` 频次（失败不影响照片入库）
   - 可选同步系统相册
   - 删除相机临时文件（相册导入文件不删除）

### 6.3 相册补打

- `image_picker.pickMultiImage()` 多选。
- 逐张读取 EXIF：拍摄时间、GPS；有坐标时尝试逆地理，失败回退项目预设地址。
- 统一走 `processPhoto`，标记 `isImported = true`。
- 单张失败不打断整批，返回成功/失败清单。

### 6.4 定位与天气

- `LocationService.resolveLocation` 总预算 4 秒。
- Android 并发请求高精度 GPS 与网络定位，精度 ≤35m 提前返回，否则取更优者；定位阶段最多占 2.8 秒，为逆地理留时间。
- 缓存新鲜度按定位 fix 自身时间判断：高精度 5 分钟，粗略（>80m）30 秒。
- 天气：`Open-Meteo /v1/forecast?current_weather=true`，免 Key；相机页 30 分钟内不重复请求，离线静默保留。

### 6.5 配置共享

- 文件：`ConfigTransferBundle.toPrettyJsonString()` 写入 `Backup/工程水印配置_{项目}_{时间}.json`，通过原生分享面板发送。
- 口令：`GCSP1:` + gzip + base64Url，可直接发微信；自定义 LOGO 字节不入口令，导入时保留接收方 LOGO。
- 导入：支持文件（原生文件选择器）与粘贴口令；校验 `format`、`bundleVersion`、`schemaVersion`、时间格式、LOGO 大小。
- 输入上限：原始文本 8MB；口令压缩数据 2MB；解压后 8MB（防解压炸弹）。
- 导入会覆盖当前工程名称/单位/负责人/地址、LOGO、常用部位、当前默认模板配置与显示偏好；不会删除历史照片。

### 6.6 在线升级

1. 优先请求 `https://seerking.com/downloads/gongcheng-suipai/latest.json`。
2. 失败回退 `https://api.github.com/repos/seerking/gongcheng-suipai/releases/latest`。
3. Android 原生 `HttpURLConnection` 下载（支持 302/307/308），进度通过 MethodChannel 回传。
4. 下载完成后按清单 `sizeBytes` 校验文件大小；不一致删除并提示重下。
5. 检查“安装未知应用”权限，必要时跳系统设置；授权返回后自动继续安装。
6. 下载失败提供浏览器下载兜底。

---

## 7. 页面与交互边界

- **相机页**：顶部工程名/定位状态/4:3 或原比例/闪光灯/前后摄/设置；中央取景（可选三分九宫格）+ 实时水印；悬浮常用部位条；底部持久化缩略图（直达拍摄记录并带未同步角标）/相册入口/快门/水印设置。
- **拍摄记录与重打页**：按当前项目/全部项目、日期、部位/备注、未同步状态筛选；多选批量转发；原图与成品对比；基于原图与固化快照无损重打水印；未同步相册照片一键补推。
- **水印设置页**：项目切换/新建/重命名/删除、4 套预置及自定义模板切换管理、工程信息、内置/相册 LOGO、天气、经纬度显示与自定义坐标、地址精简档位、常用部位管理、进入模板配置器。
- **模板配置器**：横/竖布局切换、九宫格、缩放、最大宽度、1% 微调、字段显隐与增删、样式、LOGO、撤销/重做（30 步）、恢复默认。
- **设置页**：导出文件分享、复制配置口令、从文件导入、粘贴口令导入、画质/分工程相册目录/九宫格/音量键/递增编号/防篡改校时、拍摄记录入口、私有存储空间管理、版本检查与关于。

**不在当前范围**：

- 高德/腾讯 API Key 配置、数据库/模板备份恢复、调试页
- 任意角度旋转水印

如产品决定扩展，需单独立项并同步更新本文。

---

## 8. 开发、测试与发布

### 8.1 命令

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```

### 8.2 测试

`test/` 下按阶段与回归拆分：

- `widget_test.dart`：骨架、目录、预置模板
- `stage2_watermark_and_update_test.dart`：合成尺寸、资源释放、版本比较
- `stage3_project_and_quick_parts_test.dart`：项目/LOGO/常用部位
- `stage4_location_and_pipeline_test.dart`：坐标转换、四级降级、拍照管线、相册导出
- `stage5_template_configurator_test.dart`：撤销栈、模板 CRUD、颜色/透明度、v2/v3 迁移
- `config_transfer_test.dart`：配置导出/导入、口令、异常输入
- `regression_fixes_test.dart`：历史缺陷回归（定位来源、坐标校验、EXIF、升级、共享 LOGO 等）
- `p1_p2_fixes_test.dart`：P1/P2 回归（自适应缩字号、微调无死区、SHA-256 校验、天气 TTL、配置原子回滚、合成失败清理）
- `p0_fixes_test.dart`：P0 回归（`accentColor` 像素生效、`TrustedTimeService` 防改表、海拔/方位角快照、`mergeFieldVisibility`、画质/留存配置、私有存储治理）
- `photo_records_and_archive_test.dart`：拍摄记录、无损重打水印、未同步补推、安全删除、相册分目录路径清洗与新增设置项

> 新增缺陷修复应优先补一条对应回归测试。

### 8.3 发布

- `pubspec.yaml` 版本号形如 `1.0.39+40`。
- 推送 `v1.0.39` tag 触发 `.github/workflows`：
  - `flutter analyze` 与 `flutter test`
  - 构建 arm64 Release APK
  - 创建 GitHub Release
  - 生成 `latest.json`（`version`、`tagName`、`apkUrl`、`apkFileName`、`sizeBytes`、`sha256`、`releaseNotes`）并推送到下载镜像
- 签名 Secrets：`ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`。

---

## 9. 已知问题与优化路线

以下为当前代码审查确认的问题状态：

### 已落地（产品体验与红线 6 闭环完善）

- **拍摄记录与原图无损重打水印**：新增 [`PhotoRecordService`](lib/features/photo/photo_record_service.dart) 与 [`PhotoRecordsPage`](lib/features/photo/photo_records_page.dart)，解锁红线 6 私有原图与 `metadataJson` 快照核心价值——支持按项目/日期/关键词检索、多选批量转发、原图/成品对比、原图无损重打水印（即使成品缓存被清也能重建）以及 `syncedToGallery == false` 照片一键补推。
- **工程归档分目录与取景辅助**：支持可选按工程名归档至 `DCIM/工程记录/<项目名>/`（含部位语义前缀与路径穿越清洗），支持取景三分九宫格辅助线（仅取景渲染，不落盘成片）；相机页左下角持久化缩略图直达拍摄记录并展示未同步数量角标。

### 已落地（P0 业务逻辑与体验修复）

1. **音量键拍照动态路由门控（P0-1）**：引入全局 `appRouteObserver`，`CameraPage` 实现 `RouteAware` + 监听 `volumeKeyShutter` 设置与生命周期，仅在相机页处于当前路由且前台恢复且开关开启时订阅 `volume_shutter`，退出/切子页/退后台自动取消订阅，释放 Android 系统音量键。
2. **水印设置与模板管理闭环（P0-2）**：`WatermarkInfoPage` 从 `TemplateEditorPage` 返回时自动重载最新模板，`_save()` 总是读取数据库最新模板再通过 `WatermarkInfoPage.mergeFieldVisibility()` 合并显隐（绝不覆盖布局/样式修改）；实时预览即时应用未保存的 `_fieldVisible`；用户填写 `client_unit`/`manager` 时自动补齐缺失模板字段；新增 4 套预置/自定义模板切换与管理弹窗；项目切换/新建接入未保存脏检查并补齐重命名/删除；`TemplateEditorPage` 字段 Tab 支持添加/删除字段（含海拔、方位角、建设单位、负责人与固定文本）。
3. **取景框画幅匹配（P0-3）**：`CameraPage._resolveViewfinderAspectRatio` 在「4:3」模式锁定 4:3/3:4，在「原比例」模式按相机传感器实时 `aspectRatio` 调整取景框。
4. **半成品/文案对齐（P0-4）**：`WatermarkCanvasDrawer` 将 `style.accentColor` 应用于正文字段标签；`AppSettingsModel` 统一标准画质 `1440px` / 高清 `3000px` 常量并同步设置页文案；`LocationService` 与 Android `SensorChannelHandler`（`compass_heading` 按需启停）全链路接入 `altitude`/`heading` 并固化进 `metadataJson`；新增 `TrustedTimeService`（HTTP `Date` + `Stopwatch` 单调时钟锚定）实现真实防篡改网络校时，并同步约束相册补打。
5. **私有目录存储治理（P0-5）**：`AppStorageService` 新增目录统计与定向清理；新增 `StorageGovernanceService` 与设置页「私有存储空间管理」卡片（统计原图/成品/备份占用、一键清理成品缓存保留原图、一键清理已同步原图跳过未同步记录、支持 0/7/30 天启动后台自动清理）。

### 已落地（P1/P2 架构与稳定性修复）

- **分层与模块化**：`BuiltinLogoSpec`/`kBuiltinLogos` 下沉至 `core/watermark/presets/builtin_logos.dart` 消除服务层反向依赖 UI；`CameraPage` 复用 `allTemplatesProvider` 并拆出 `ZoomPresetBar` 与 `QuickPartOverlay`；`MainActivity.kt` 拆分为 6 个独立 Channel Handler（有界线程池 + 生命周期守卫 + 原生下载取消）。
- **合成内存与 EXIF 回写**：Android 编码改用临时 RGBA 文件 + `FileChannel.map` 零 JVM 堆拷贝，大幅降低 3000px 合成内存峰值；成片 JPEG 通过 AndroidX `ExifInterface` 回写拍摄时间与 WGS-84 GPS；MediaStore 写入保留 `DATE_TAKEN`；相册补打改为单次读盘传 `preloadedSourceBytes`；合成失败自动清理孤儿原图，DB 先于相册导出提交。
- **渲染与 UI 性能**：`WatermarkCanvasDrawer` 新增超高自适应缩字号（最多 2 轮收敛）与 `measureBounds` 纯测量接口；`TemplateEditorPage` 拖动与 1% 微调改用实测左上角坐标消除瞬移与死区；`WatermarkTemplateConfig` 缓存 `DateFormat`；`CameraPage` 1s 时钟局部下沉至 `ValueListenableBuilder`、消除 `build()` 内 `existsSync()` 并为缩略图设置 `cacheWidth: 132`；`WatermarkInfoPage` 消除 `build()` 内同步 `existsSync()` 并缓存预览模板解析。
- **数据库 v4 与数据一致性**：升至 `schemaVersion = 4`，新增 `Photos.syncedToGallery`、查询索引与部分唯一约束（含升级前历史脏数据去重）；相册写入失败通过 SnackBar 提示用户；`ConfigTransferService.applyBundle` 改为导入前自动备份（保留 3 份）+ 单事务原子提交 + 异常完整回滚。
- **定位、天气与更新安全**：`LocationService` 将系统定位开关与权限检查纳入 4 秒超时预算；`AppSettingsModel` 持久化 `weatherFetchedAt`/`weatherLat`/`weatherLng`（超 3 小时/跨天/跨城 >20km 自动失效）；CI 工作流新增 `flutter test`、消除 Python heredoc 插值注入、生成 APK `sha256` 并支持 `DEPLOY_KNOWN_HOSTS`；客户端更新校验 `sizeBytes` + 流式 `SHA-256`。

---

## 10. 验收清单（改动后至少覆盖）

- [ ] `flutter analyze` 零 Error。
- [ ] `flutter test` 全绿（无 Flutter 环境时至少说明未执行原因）。
- [ ] 横拍 / 竖拍 / 倒置 / 锁屏方向下，预览与成品水印方向一致。
- [ ] 连续拍摄 20 张，后台保存队列不丢图，内存平稳。
- [ ] 飞行模式拍照：定位按降级规则展示，不崩溃、不阻塞快门。
- [ ] 相册补打含 EXIF GPS 与无 EXIF 图片各一张。
- [ ] 模板修改横/竖布局后，回相机页分别生效。
- [ ] 配置导出 → 删除 → 导入，工程/LOGO/模板/设置一致。
- [ ] 升级弹窗：正常下载、断流重下、浏览器兜底均可用。
