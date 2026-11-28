# 工程随拍 V1.0 — AI 编程代理开发规范与实施文档

> **给 AI 开发代理的系统指令（请严格遵守）：**
> 你现在是本项目的高级 Flutter 架构师与全栈开发工程师。请完整通读本文档后再编写任何代码。
> 1. **严禁一次性生成全部模块**：必须严格按照第 6 节的「6 阶段开发计划」逐阶段推进。每完成一个阶段，向用户汇报变更文件、运行检查结果与验收步骤，**等待用户明确确认后**再进入下一阶段。
> 2. **严守技术红线**：第 2 节列出的 7 条技术红线具有最高优先级，任何代码实现不得违背。
> 3. **最小化改动原则**：进入新阶段或修复 Bug 时，禁止擅自重构或破坏上一阶段已验收通过的模块。

---

## 1. 项目定位与技术栈锁定

- **产品名称**：工程随拍 V1.0
- **产品定位**：面向工程建设、施工与监理人员的**离线优先**专业现场水印相机。核心闭环为：建工程 → 选/改施工部位 → 高清拍照或相册补打 → 自动生成带项目/时间/定位信息的工程水印图 → 按项目与日期归档及批量导出。
- **目标平台**：V1.0 **Android 优先**（`minSdkVersion 24`，`targetSdkVersion 34+`）。所有 Dart 代码需保持标准 Flutter 跨平台规范，便于后续零阻力扩展至 iOS。
- **锁定依赖栈**（无特殊必要严禁擅自替换为其他竞品库）：
  - **框架**：Flutter 3.x + Dart Null Safety
  - **状态管理**：`flutter_riverpod`
  - **本地数据库**：`drift` + `sqlite3_flutter_libs`（配合 `drift_dev`、`build_runner`）
  - **相机模块**：`camera` + `camera_android_camerax`
  - **定位服务**：`geolocator`
  - **相册同步**：`gal`
  - **图片与 EXIF**：`exif`、`image_picker`
  - **文件与分享**：`path_provider`、`path`、`uuid`、`intl`、`file_picker`、`share_plus`

---

## 2. 不可违背的 7 条技术红线

### 红线 1：纯 `dart:ui` Canvas 统一渲染（严禁 `RepaintBoundary.toImage()`）
- 严禁使用 `RepaintBoundary.toImage()` 来合成最终带水印的照片（避免受屏幕逻辑分辨率及安卓 GPU 4096px 纹理上限影响导致 OOM 或画质损失）。
- 必须编写完全独立于 Widget 树的纯绘制核心 `WatermarkCanvasDrawer`：
  - **界面实时预览**：使用 `CustomPaint` 调用 `WatermarkCanvasDrawer`。
  - **后台成品合成**：使用 `ui.PictureRecorder` + `ui.Canvas` 调用同一份 `WatermarkCanvasDrawer`。
- 通过复用同一绘制逻辑，确保预览与最终成品 100% 所见即所得。

### 红线 2：归一化坐标与相对比例字号（严禁绝对像素值）
- 所有水印块和元素的位置 `(x, y)`、尺寸 `(width, height)` 必须使用 `[0.0, 1.0]` 归一化坐标存储。
- 严禁在模板中硬编码绝对像素字号或边距。所有字体大小、描边宽度、内边距、圆角半径统一基于 **基准画布短边 `1080.0`** 设计；渲染时统一乘以缩放系数 `scaleFactor = math.min(canvasSize.width, canvasSize.height) / 1080.0`，确保在 1080p 屏幕预览与 4000×3000 高清原图上视觉比例完全一致。

### 红线 3：手势冲突防护与 V1.0 交互边界
- 严禁在同一个 `GestureDetector` 中同时注册 `onPanUpdate` 与 `onScaleUpdate`（Flutter 会直接抛出断言异常）。
- 所有单指拖拽与双指缩放统一通过 `onScaleStart`、`onScaleUpdate`、`onScaleEnd` 处理（`details.pointerCount == 1` 或 `details.scale == 1.0` 时执行平移）。
- 拖拽与缩放必须做 `[0.0, 1.0]` 边界钳制，防止水印块移出画布。
- **V1.0 明确不做任意角度旋转功能**，聚焦九宫格停靠、位置微调与整体缩放。

### 红线 4：原生图像内存严格管理（防连拍 OOM）
- 使用 `ui.instantiateImageCodec` 解码原图时，若图片原始宽或高大于 `3000px`，必须设置 `targetWidth` 或 `targetHeight` 等比降采样至最长边不超过 `3000px`。
- 所有原生对象（`ui.Image`、`ui.Picture`、`ui.Codec`、LOGO 的 `ui.Image`）**必须在 `try-finally` 块中显式调用 `.dispose()` 释放**，防止连拍时内存持续攀升崩溃。

### 红线 5：国内坐标系合规与定位降级机制
- **严禁调用 Google Geocoding API**。
- 数据库统一存储 GPS 原始 **WGS-84** 经纬度；在调用国内逆地理编码服务前，必须通过内置算法将坐标转换为 **GCJ-02**（火星坐标系）。
- 逆地理编码需抽象为独立接口 `GeocodingService`（预留高德 / 腾讯实现，在设置页配置 API Key；未配置 Key 或断网时安全跳过）。
- 定位超时设定为 **4 秒**，绝不阻塞拍照。按以下优先级自动降级并在水印/数据库中如实记录来源，严禁伪造地址：
  1. 实时定位（`live_gps`）
  2. 最近 5 分钟内有效缓存定位（`cached_gps`）
  3. 当前项目预设地址（`project_preset`，水印中可标注预设/非实时）
  4. 定位失败（`failed`，标注“定位失败”）

### 红线 6：原图分离、快照防失真与相册双保险
- 每次拍照或导入补打必须将**无水印原图**与**带水印成品图**分别独立保存，任何删除成品操作不得误删原图。
- 写入 `Photos` 表时，必须在 `metadata_json` 字段固化拍摄瞬间的全量业务快照（项目名、建设/施工/监理单位、负责人、施工部位、现场备注、定位文本等）。后续执行“重新生成水印”时，**优先读取该照片的快照数据**，防止半年后项目改名导致历史工程资料失真。
- 为防止应用卸载导致工地资料丢失，带水印成品图默认通过 `gal` 自动同步保存一份到系统相册的专属工程文件夹（如 `工程随拍/项目名称`），可在设置中开关。

### 红线 7：分层解耦与代码质量门槛
- `lib/core/` 层严禁 `import` 任何 `lib/features/` 下的文件；`WatermarkRenderer` / `WatermarkComposer` 严禁依赖 `BuildContext`。
- 每次完成代码编写或修改后，必须执行 `flutter analyze` 确保零 Error、无明显 Warning，涉及 Drift 表结构变更必须运行 `dart run build_runner build --delete-conflicting-outputs`。

---

## 3. 架构与存储目录规范

### 3.1 代码目录结构

```text
lib/
├── app/
│   ├── app.dart                     // 应用根组件、主题配置
│   └── router.dart                  // 页面路由管理
├── core/
│   ├── database/
│   │   ├── app_database.dart        // Drift 数据库与迁移策略
│   │   ├── tables.dart              // Projects, Photos, Templates, QuickParts 表定义
│   │   └── daos/                    // 各表独立 DAO
│   ├── storage/
│   │   ├── app_storage_service.dart // 私有目录管理、原图/成品路径生成
│   │   └── gallery_export_service.dart // 系统相册同步与按规则批量导出
│   ├── location/
│   │   ├── coordinate_converter.dart // WGS-84 与 GCJ-02 互转算法
│   │   ├── geocoding_service.dart    // 国内逆地理编码抽象接口（高德/腾讯）
│   │   └── location_service.dart     // 4秒超时定位与三级降级调度
│   ├── camera/
│   │   ├── camera_controller_manager.dart // CameraX 封装与生命周期重连
│   │   └── exif_helper.dart          // EXIF 方向矫正与拍摄时间/GPS 解析
│   └── watermark/
│       ├── models/                   // 模板、布局、元素、动态字段上下文模型
│       ├── engine/
│       │   ├── watermark_canvas_drawer.dart // 纯 dart:ui Canvas 绘制核心
│       │   ├── watermark_preview_widget.dart // CustomPaint 实时预览组件
│       │   └── watermark_composer.dart       // PictureRecorder 离屏合成器
│       └── presets/
│           └── preset_templates.dart // 4 套预置工程水印模板定义
├── features/
│   ├── home/                         // 底部导航主框架
│   ├── project/                      // 工程项目管理、LOGO 裁切/选择、常用部位
│   ├── camera/                       // 高清拍照页、悬浮部位快捷条、相册导入补打
│   ├── template/                     // 模板列表、导入导出、V1.0 务实版配置器
│   ├── photo/                        // 按项目/日期浏览、原图对比、快照重合成、批量导出
│   └── settings/                     // API Key 配置、相册同步开关、数据库与模板备份恢复
└── shared/                           // 通用弹窗、防连点按钮、格式化工具
```

### 3.2 本地文件存储结构

应用私有数据根目录（通过 `getApplicationDocumentsDirectory()` 获取）下建立：

```text
/EngineeringSnapshot/
├── Projects/
│   └── Project_{projectId}/
│       ├── original/          // 原始高清无水印照片 ({photoId}.jpg)
│       └── watermarked/       // 带水印成品照片 ({photoId}_wm.jpg)
├── Logos/                     // 持久化保存的企业/工程 LOGO 图片
├── Templates/                 // 导出的模板 JSON 文件
└── Backup/                    // 数据库与配置备份包
```

---

## 4. 数据库 Schema 与模板数据协议

### 4.1 Drift 核心数据表定义

| 表名 | 核心字段 | 说明 |
| :--- | :--- | :--- |
| **Projects** | `id` (TEXT PK UUID)<br>`name` (TEXT)<br>`address` (TEXT, 预设地址)<br>`clientUnit` (TEXT, 建设单位)<br>`contractorUnit` (TEXT, 施工单位)<br>`supervisorUnit` (TEXT, 监理单位)<br>`manager` (TEXT, 负责人)<br>`logoPath` (TEXT nullable)<br>`isCurrent` (BOOL default false)<br>`createdAt` (DATETIME)<br>`updatedAt` (DATETIME) | 工程项目基本信息。同一时刻至多有一个 `isCurrent = true` 的默认生效项目。 |
| **Photos** | `id` (TEXT PK UUID)<br>`projectId` (TEXT FK -> Projects.id)<br>`partName` (TEXT, 施工部位)<br>`remark` (TEXT, 现场备注)<br>`shootTime` (DATETIME)<br>`wgs84Lat` (REAL nullable)<br>`wgs84Lng` (REAL nullable)<br>`addressText` (TEXT)<br>`locationSource` (TEXT: `live_gps` / `cached_gps` / `project_preset` / `failed`)<br>`orientation` (TEXT: `portrait` / `landscape`)<br>`originalPath` (TEXT)<br>`watermarkedPath` (TEXT)<br>`templateId` (TEXT)<br>`metadataJson` (TEXT, 拍摄瞬间信息快照)<br>`isImported` (BOOL default false) | 照片记录表。删除成品仅置空或重生成 `watermarkedPath`，绝不默认删除 `originalPath`。 |
| **Templates** | `id` (TEXT PK UUID)<br>`name` (TEXT)<br>`schemaVersion` (INT default 1)<br>`isDefault` (BOOL default false)<br>`isPreset` (BOOL default false)<br>`configJson` (TEXT)<br>`createdAt` (DATETIME)<br>`updatedAt` (DATETIME) | 水印模板表。`configJson` 存放横竖屏双布局及元素绑定配置。 |
| **QuickParts** | `id` (TEXT PK UUID)<br>`projectId` (TEXT FK -> Projects.id)<br>`partName` (TEXT)<br>`useCount` (INT default 1)<br>`lastUsedAt` (DATETIME) | 施工部位高频词表，供拍照页悬浮栏一键点选，按使用频次和最近时间排序。 |

### 4.2 水印模板 JSON 数据协议（`configJson` 示例）

模板元素必须区分 `dynamicField`（动态绑定业务字段，不得写死文字）、`staticText`（静态标签）、`logoImage`（项目或企业 LOGO）和 `panelBackground`（半透明底板）。

支持的标准 `fieldKey` 枚举：
- `project_name`（工程名称）
- `part_name`（施工部位）
- `remark`（现场备注）
- `shoot_time`（拍摄时间，支持格式配置如 `yyyy-MM-dd HH:mm:ss`）
- `address`（定位地址）
- `coordinates`（经纬度字符串）
- `client_unit`（建设单位）
- `contractor_unit`（施工单位）
- `supervisor_unit`（监理单位）
- `manager`（现场负责人）

```json
{
  "schemaVersion": 1,
  "baseShortSide": 1080.0,
  "style": {
    "backgroundColor": "#99000000",
    "headerColor": "#E61565C0",
    "textColor": "#FFFFFFFF",
    "accentColor": "#FFFFCA28",
    "baseFontSize": 32.0,
    "titleFontSize": 38.0,
    "fontWeight": "normal",
    "borderRadius": 12.0,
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
    "maxWidth": 0.52,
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
    { "fieldKey": "address", "label": "拍摄地点", "visible": true },
    { "fieldKey": "coordinates", "label": "经 纬 度", "visible": true },
    { "fieldKey": "contractor_unit", "label": "施工单位", "visible": true },
    { "fieldKey": "supervisor_unit", "label": "监理单位", "visible": true },
    { "fieldKey": "remark", "label": "现场备注", "visible": true }
  ]
}
```

### 4.3 内置 4 套预置模板规格
1. **工程标准款**（默认）：蓝色标题栏 + 半透明深黑底板 + 完整工程信息表（项目名、施工部位、时间、地址、经纬度、施工/监理单位、备注），左下角停靠。
2. **简洁款**：无色块纯文字 + 强文字描边/阴影，仅展示项目名、施工部位、时间、地址，最大化保留照片视野。
3. **企业定制款**：突出顶部企业 LOGO 与工程标题栏，展示建设/施工/监理三方单位及负责人，适合正式报验与汇报。
4. **竖屏专用款**：针对竖拍高构图优化，底部通栏紧凑排版（`maxWidth: 0.94`），适合柱体、幕墙立面、管井垂直拍摄。

---

## 5. 核心功能与业务细节规范

1. **项目管理与 LOGO 管理**：
   - 支持新建/编辑/删除项目，切换当前生效项目。
   - LOGO 支持从系统相册选择并拷贝至 `/Logos/` 私有目录，避免原相册图片被删后失效。
   - 删除项目时必须二次弹窗确认，并提供勾选框让用户决定“仅删除项目记录”或“同时清理该项目本地照片”。
2. **拍照主页面与现场快捷操作**：
   - 使用 `camera_android_camerax`，支持横竖屏自适应、前后摄切换、闪光灯模式、触摸对焦、双指变焦；通过 `WidgetsBindingObserver` 监听前后台切换，切回前台自动安全重建相机，杜绝黑屏。
   - 页面叠加 `WatermarkPreviewWidget` 实时渲染当前选中模板。
   - **施工部位与备注快捷条**：在拍照页底部/侧边提供一键展开的悬浮条，实时修改当前 `partName` 和 `remark`，下方列出当前项目的历史 `QuickParts` 标签，点一下即可切换，无需离开相机页。
   - 快门按钮必须做**防连点异步锁**；拍照后依次执行：原图落盘 → 构造并保存 `metadata_json` 快照 → 调用 `WatermarkComposer` 合成成品 → 写入数据库 → 同步成品到系统相册。
3. **相册导入补打水印**：
   - 在相机页提供“相册补打”入口，支持单选或多选系统相册图片。
   - 自动解析原图 EXIF 中的拍摄时间（`DateTimeOriginal`）和 GPS 坐标；若原图无 EXIF 信息，允许使用当前时间或项目预设地址。
   - 弹窗确认施工部位与备注后，复用同一套 `WatermarkComposer` 合成成品并归档（标记 `isImported = true`）。
4. **V1.0 务实版水印模板配置器**：
   - 模板列表页支持：设为默认、复制模板、重命名、删除（预置模板不可删除，可复制修改）、导出为 `.json` 分享、从本地 `.json` 导入（需校验 `schemaVersion` 并处理字段缺省兼容）。
   - 编辑页顶部提供**「竖屏布局 / 横屏布局」切换开关**，两套布局独立保存。
   - 中间实时画布使用 `WatermarkPreviewWidget`，外层单个 `GestureDetector`（仅用 `onScale*`）支持自由拖动水印块位置并带边界约束。
   - 底部面板包含 4 个 Tab：
     - **位置**：九宫格一键停靠 + 整体缩放滑块 + 微调方向键（上下左右 1% 步进）。
     - **字段**：开关各项业务字段显示、调整顺序、编辑标签前缀。
     - **样式**：底板颜色与透明度、标题栏颜色、字号缩放、文字颜色与粗细、阴影开关。
     - **LOGO**：LOGO 显示开关、位置、尺寸、透明度。
   - 提供基于不可变配置快照栈的**撤销 / 重做**（最多保留 30 步）及“恢复默认”按钮。
5. **照片归档、快照重合成与批量导出**：
   - 支持按工程筛选、按日期（`yyyy-MM-dd`）分组展示网格缩略图、按施工部位/备注关键词搜索。
   - 详情页支持一键切换对比**“水印成品 / 无水印原图”**；支持“重新生成水印”（切换模板或微调施工部位/备注后，基于原图和 `metadata_json` 快照重新渲染覆盖成品）。
   - **按工程批量导出**：支持多选或按“项目 + 日期范围”一键导出至公开目录/系统相册或打包分享，默认文件命名规范为：`yyyyMMdd_HHmmss_项目名_施工部位_序号.jpg`（非法文件名字符自动替换为下划线）。
6. **异常与离线边界**：
   - 断网/飞行模式下，建项目、拍照、定位降级、合成、编辑模板、查看与重合成必须 100% 正常可用。
   - 权限被拒（相机/定位/相册）时，给出清晰中文用途说明和跳转系统设置按钮，不崩溃。
   - 长文本保护：项目名超 30 字、施工部位超 40 字时，Canvas 排版必须基于 `maxWidth` 自动折行并动态撑开底板高度，严禁文字截断或溢出画布边界。

---

## 6. 分阶段开发执行计划（严格按顺序推进）

> **执行规则**：请仅执行用户指定的当前阶段。每个阶段完成后，主动运行 `flutter analyze` 验证，并列出本阶段修改文件清单与真机测试步骤。

### 阶段 1：工程骨架、依赖配置与 Drift 数据层
- **目标**：搭建干净的分层架构、权限配置、数据库与文件目录服务。
- **具体任务**：
  1. 配置 `pubspec.yaml` 所需依赖；配置 `AndroidManifest.xml` 相机、定位、存储/媒体权限（兼容 Android 13+）。
  2. 创建第 3.1 节规定的完整目录骨架和基础路由/主题。
  3. 用 Drift 实现 `Projects`、`Photos`、`Templates`、`QuickParts` 四张表、DAO 及数据库单实例 Provider。
  4. 实现 `AppStorageService`（目录初始化与路径管理）及 `preset_templates.dart`（首次启动自动向数据库写入 4 套预置模板）。
  5. 运行 `build_runner` 生成代码并通过 `flutter analyze`。
- **验收标准**：App 可正常启动，能读写四张表并初始化预置模板与私有目录。

### 阶段 2：纯 Canvas 水印渲染核心与离屏合成器
- **目标**：独立攻克最核心的渲染一致性与内存安全问题。
- **具体任务**：
  1. 实现 `WatermarkTemplate`、`WatermarkLayout`、`WatermarkField`、`WatermarkRenderContext` 模型与 JSON 序列化/版本兼容逻辑。
  2. 实现 `WatermarkCanvasDrawer`（纯 `dart:ui` 绘制，支持短边 1080 比例缩放、多行自动换行撑开底板、LOGO 渲染、九宫格对齐、横竖屏布局选择）。
  3. 实现 `WatermarkPreviewWidget`（`CustomPaint` 包装）和 `WatermarkComposer`（原图超 3000px 降采样、EXIF 方向修正、`PictureRecorder` 离屏合成 JPEG、`try-finally` 显式释放所有原生图像资源）。
  4. 编写独立的 `WatermarkDebugPage` 测试页，同时展示 `CustomPaint` 实时预览与实际合成出的图片文件，支持切换横图/竖图和超长文本压力测试。
- **验收标准**：调试页中预览与合成成品位置、字号、换行完全一致；单张合成耗时 < 2 秒；连续合成 20 张高清图无内存泄漏或闪退。

### 阶段 3：项目管理、LOGO 管理与高频施工部位
- **目标**：完成工程基础信息维护闭环。
- **具体任务**：
  1. 开发项目列表页、新建/编辑项目页（包含项目名、预设地址、三方参建单位、负责人、企业 LOGO 选择与拷贝至私有目录）。
  2. 实现“切换当前默认项目”和“删除项目二次确认（可选是否同步清理照片）”逻辑。
  3. 实现 `QuickParts` 常用施工部位的增删改查与频次排序服务。
- **验收标准**：可新建多个项目、上传不同 LOGO、切换当前项目，杀掉 App 重启后持久化数据完整。

### 阶段 4：CameraX 高清相机、定位降级与相册补打水印
- **目标**：跑通工地现场核心拍摄与补打闭环。
- **具体任务**：
  1. 实现 `coordinate_converter.dart`（WGS-84 转 GCJ-02）、`geocoding_service.dart`（高德/腾讯可插拔逆地理编码）和 `location_service.dart`（4 秒超时 + 三级降级策略）。
  2. 开发相机拍照页：集成 `camera_android_camerax`，支持横竖屏、前后摄、闪光灯、触摸对焦、变焦与前后台生命周期重连。
  3. 在相机页叠加 `WatermarkPreviewWidget`，增加可展开的悬浮“施工部位/备注快捷条”（集成 `QuickParts` 点选与快速录入）。
  4. 实现防连点拍照异步流水线：原图落盘 → 固化 `metadata_json` → 合成成品 → 入库 → 通过 `gal` 同步至系统相册。
  5. 实现“相册补打”入口：读取选中图片 EXIF 时间与经纬度，确认部位后走统一合成管线入库。
- **验收标准**：安卓真机横拍、竖拍、飞行模式拍、切后台返回重拍、相册补打均正常，方向不倒置，系统相册可实时看到带水印成品图。

### 阶段 5：V1.0 务实版水印模板配置器
- **目标**：交付稳定顺手的模板自定义与导入导出能力。
- **具体任务**：
  1. 开发模板管理列表页（展示 4 套预置 + 自定义模板，支持设默认、复制、重命名、删除、JSON 导出分享与导入校验）。
  2. 开发模板配置编辑页：顶部切换横/竖屏布局；中间 `WatermarkPreviewWidget` 配合单个 `GestureDetector`（仅 `onScale*`）实现带边界约束的自由拖动；底部提供位置/字段/样式/LOGO 四大配置面板及微调按钮。
  3. 实现最多 30 步的状态快照栈撤销/重做与恢复默认功能。
- **验收标准**：横竖屏分别配置不同位置保存后，回相机横竖拍各自精准生效；模板导出 JSON 删除后再导入，配置完全一致。

### 阶段 6：照片归档管理、快照重合成、批量导出与设置页
- **目标**：完成工程资料整理、交付与系统备份闭环。
- **具体任务**：
  1. 开发照片管理页：按工程筛选、按日期分组缩略图、按施工部位关键词搜索。
  2. 开发照片详情页：支持一键切换对比原图与成品图、独立删除成品、基于原图与 `metadata_json` 快照重新合成水印（可换模板/改部位）。
  3. 实现按“项目 + 日期”或手动多选的批量导出功能，支持自定义文件命名规则（默认 `日期_项目名_施工部位_序号.jpg`）。
  4. 开发设置页：逆地理编码 API Key 配置、自动同步系统相册开关、数据库与模板一键备份恢复。
- **验收标准**：修改工程名后对旧照片重合成水印，旧照片仍正确保持历史快照项目名；批量导出 20 张照片命名规范准确。

---

## 7. 真机验收与质量基准

在完成 V1.0 前，必须通过以下 5 项真机实测：
1. **EXIF 方向实测**：真机分别竖拍、左横拍、右横拍，确认画面与水印方向均完全正向。
2. **连拍内存压测**：连续拍摄并合成 30 张 1200 万像素以上照片，确认单张合成耗时 `< 2s`，峰值内存 `< 512MB` 且拍完后内存平稳回落。
3. **极端断网实测**：开启飞行模式或拒绝定位权限拍照，确认不卡死、不崩溃，地址严格按降级规则展示。
4. **长文本溢出实测**：输入 30 字项目名 + 40 字施工部位，确认自动折行且底板自然撑开，无截断和越界。
5. **数据防丢失实测**：拍照后在手机系统相册对应工程目录中能直接找到成品图，且应用内原图独立完好。