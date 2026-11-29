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
- **版本**：以 `pubspec.yaml` 为准（当前 `1.0.28+29`）。

| 能力 | 选型 | 备注 |
|---|---|---|
| 框架 | Flutter 3.x / Dart 3.14+ | CI 固定 Flutter 3.50.0 |
| 状态管理 | `flutter_riverpod` | 全局单例用 `Provider` / `StreamProvider` |
| 数据库 | `drift` + `sqlite3_flutter_libs` | 后台 isolate 打开 SQLite |
| 相机 | `camera` + `camera_android_camerax` | `ResolutionPreset.veryHigh` |
| 定位 | `geolocator` + Android 原生 Geocoder | 不使用 Google Geocoding |
| 相册 | 原生 MediaStore + `gal` 兜底 | 成品写入 `DCIM/Camera` |
| 图片/EXIF | `image_picker`、`exif`、纯 `dart:ui` | 合成不走 `RepaintBoundary` |
| 其他 | `path_provider`、`path`、`uuid`、`intl`、`http`、`package_info_plus` | 无 `file_picker` / `share_plus`，分享走原生通道 |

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
│   ├── camera/                   # 相机主页、拍照/相册补打流水线
│   ├── home/                     # 启动入口 + 静默检查更新
│   ├── project/                  # 水印信息设置、常用部位
│   ├── settings/                 # 配置共享、版本升级
│   └── template/                 # 模板配置器
└── shared/                       # 升级弹窗、文件名格式化
```

> 当前**没有** `features/photo/`。旧文档中的照片归档页、详情页、批量导出页已移除。

---

## 4. 数据层

### 4.1 Schema（`schemaVersion = 3`）

| 表 | 关键字段 | 说明 |
|---|---|---|
| `Projects` | `id` TEXT PK、`name`、`address`、`clientUnit`、`contractorUnit`、`supervisorUnit`、`manager`、`logoPath` nullable、`isCurrent`、`createdAt`、`updatedAt` | 同一时刻至多一个 `isCurrent = true`（应用层事务保证） |
| `Photos` | `id`、`projectId` FK cascade、`partName`、`remark`、`shootTime`、`wgs84Lat/Lng`、`addressText`、`locationSource`、`orientation`、`originalPath`、`watermarkedPath`、`templateId`、`metadataJson`、`isImported` | 原图与成品路径分离；删除项目会级联删除记录 |
| `Templates` | `id`、`name`、`schemaVersion`、`isDefault`、`isPreset`、`configJson`、`createdAt`、`updatedAt` | 预置模板不可删除，可复制后修改 |
| `QuickParts` | `id`、`projectId` FK cascade、`partName`、`useCount`、`lastUsedAt` | 按 `useCount`、`lastUsedAt` 排序 |

数据库文件：`EngineeringSnapshot/engineering_snapshot.sqlite`，通过 `NativeDatabase.createInBackground` 打开。

### 4.2 迁移与预置模板

- v1 → v2：仅把仍是旧默认值的预置模板圆角升级为 22/24/20。
- v2 → v3：仅把仍是旧默认值的横屏 `maxWidth` 从 0.52/0.54/0.56 收窄到 0.47/0.49/0.50。
- `beforeOpen` 开启外键并调用 `ensurePresetTemplatesSeeded()` 幂等补种 4 套预置模板，同时为旧版工程标准款补入 `weather` 字段。
- 迁移只改 `configJson`，没有 `ALTER TABLE`。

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

- **相机页**：顶部工程名/定位状态/4:3/闪光灯/前后摄/设置；中央取景 + 实时水印；悬浮常用部位条；底部相册入口/快门/水印设置。
- **水印设置页**：工程信息、内置/相册 LOGO、天气、经纬度显示与自定义坐标、地址精简档位、常用部位管理、进入模板配置器。
- **模板配置器**：横/竖布局切换、九宫格、缩放、最大宽度、1% 微调、字段、样式、LOGO、撤销/重做（30 步）、恢复默认。
- **设置页**：导出文件分享、复制配置口令、从文件导入、粘贴口令导入、版本检查与关于。

**不在当前范围**（旧 V1.0 计划已裁剪）：

- 照片归档列表、按日期/项目浏览、详情对比、重新合成、批量导出
- 独立项目列表/多项目管理 UI
- 高德/腾讯 API Key 配置、数据库/模板备份恢复、调试页
- 任意角度旋转水印

如产品决定恢复，需单独立项并同步更新本文。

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

> 新增缺陷修复应优先补一条对应回归测试。

### 8.3 发布

- `pubspec.yaml` 版本号形如 `1.0.29+30`。
- 推送 `v1.0.29` tag 触发 `.github/workflows`：
  - `flutter analyze`
  - 构建 arm64 Release APK
  - 创建 GitHub Release
  - 生成 `latest.json`（`version`、`tagName`、`apkUrl`、`apkFileName`、`sizeBytes`、`releaseNotes`）并推送到下载镜像
- 签名 Secrets：`ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`。

---

## 9. 已知问题与优化路线

以下为当前代码审查确认、尚未完全解决的问题，按优先级排列：

### P0

1. **水印内容超高被裁切**：`WatermarkCanvasDrawer` 用 `min(canvasHeight, ...)` 截断总高，但正文仍按原坐标绘制并被 `clipRRect` 裁掉；9 字段 + 长文本 + 大缩放时底部内容可能丢失，底板还可能铺满整张照片。需要“测量后缩字号/减行”或分页式适配。
2. **模板编辑页锚点与拖动坐标不一致**：居中/贴边锚点会忽略 `x/y`，而编辑页用哨兵值表示锚点，拖动第一帧可能瞬移，微调在部分方向无效。应基于 `WatermarkPanelBounds` 换算实际左上角后再切换为自由坐标。
3. **配置导入非原子**：工程、LOGO、常用部位、模板、设置分步写入，任一步失败会留下半套配置；导入前应自动备份并提供回滚。

### P1

4. **定位 4 秒预算未覆盖权限/系统状态调用**：`isLocationServiceEnabled`、`checkPermission`、`requestPermission` 仍是裸 await，用户不响应权限框时会超过 4 秒。
5. **天气无持久化时间戳**：离线跨天/跨城市时可能继续显示旧天气；建议增加 `weatherFetchedAt`/坐标并按 TTL 失效。
6. **数据库无索引/唯一约束**：`Photos.projectId`、`shootTime`、`QuickParts.projectId` 未建索引；`isCurrent`、`isDefault`、QuickParts 同名仅靠应用层事务保证。新增需升 `schemaVersion = 4` 并写迁移。
7. **更新包无 SHA-256**：目前只校验清单 `sizeBytes`；被替换/篡改的同签名包缺少内容校验。
8. **相册同步失败静默**：`Photos` 无同步状态字段，写入失败只返回 false，UI 无提示、无法补同步。

### P2

9. 水印模板解析在相机页按 `configJson` 缓存，但损坏配置在拍摄端仍会失败；可统一在加载/保存时校验。
10. 相册补打逐张读取全量字节，内存峰值为文件 2～3 倍；可改为流式/单次解码。
11. `Photos` 单表全量查询方法仍保留，但当前无照片浏览 UI；恢复归档功能前应先补分页/索引。
12. 时间格式每个时间字段每帧校验一次，可缓存 `DateFormat`。
13. CI 发布工作流只执行 `flutter analyze`，尚未执行 `flutter test`；建议新增独立的 push/PR 测试工作流。

### 近期已落地（本次审查修复）

- 相机初始化/拍照/切摄/释放串行化，降低 controller 泄漏与后台占用摄像头风险。
- 水印 `Paragraph` 绘制后统一 `dispose`，减少预览/拖动时的原生内存压力。
- 相机会按 `configJson` 缓存模板解析，避免每秒重复 JSON 解码；损坏配置回退标准模板。
- 合成阶段提前释放源图/LOGO/Picture/Codec，LOGO 解码失败降级为无 LOGO。
- 内置企业 LOGO 跨工程共享，删除工程/切换 LOGO 时不再误删 `builtin_*.png`。
- 水印设置页文本框监听补全，只改文字后返回也会触发“放弃修改”确认。
- 升级包下载完成后校验大小，不完整时删除并提示重下；下载中禁止返回键关闭弹窗。
- 配置口令限制原始/压缩/解压后大小，经纬度必须成对有效；超 3MB 自定义 LOGO 标记为“已省略”而不是静默清空。
- EXIF GPS 分/秒范围校验，避免拼出错误坐标。
- 定位缓存改用 fix 自身时间，粗略定位缓存按 30 秒过期。
- 常用部位频次统计失败不再影响照片入库。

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
