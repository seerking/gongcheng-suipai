import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/database/app_database.dart';
import '../../core/watermark/engine/watermark_composer.dart';
import '../../core/watermark/engine/watermark_preview_widget.dart';
import '../../core/watermark/models/watermark_models.dart';

/// 阶段 2 水印渲染与离屏合成调试页：
/// - 同屏比对 `CustomPaint` 实时预览与 `PictureRecorder` 实际合成出的成品文件。
/// - 支持切换 4 套预置模板、横图/竖图、超长文本压力测试与连续合成 20 张高清图压测。
class WatermarkDebugPage extends ConsumerStatefulWidget {
  const WatermarkDebugPage({super.key});

  @override
  ConsumerState<WatermarkDebugPage> createState() => _WatermarkDebugPageState();
}

class _WatermarkDebugPageState extends ConsumerState<WatermarkDebugPage> {
  final WatermarkComposer _composer = const WatermarkComposer();

  List<WatermarkTemplateModel> _templates = const <WatermarkTemplateModel>[];
  int _selectedTemplateIndex = 0;
  bool _isLandscape = false;
  bool _longTextStress = false;

  Uint8List? _previewBaseBytes;
  String? _composedFilePath;
  int _composedRevision = 0;
  String _composeStats = '点击「单张高清合成」查看实际合成成品与耗时';

  bool _busy = false;
  String _stressReport = '尚未运行 20 张连拍压测';

  @override
  void initState() {
    super.initState();
    _loadTemplatesAndBaseImage();
  }

  Future<void> _loadTemplatesAndBaseImage() async {
    final rows = await ref.read(templatesDaoProvider).getAllTemplates();
    final models = rows
        .map(
          (row) => WatermarkTemplateModel(
            id: row.id,
            name: row.name,
            isDefault: row.isDefault,
            isPreset: row.isPreset,
            config: WatermarkTemplateConfig.fromJsonString(row.configJson),
          ),
        )
        .toList();

    final baseBytes = await _composer.generateTestPhotoBytes(
      width: _isLandscape ? 1200 : 900,
      height: _isLandscape ? 900 : 1200,
      title: _isLandscape ? '横图参考网格 (4:3)' : '竖图参考网格 (3:4)',
    );

    if (!mounted) return;
    setState(() {
      _templates = models;
      _previewBaseBytes = baseBytes;
    });
  }

  WatermarkRenderContext _buildContext() {
    final now = DateTime.now();
    if (_longTextStress) {
      return WatermarkRenderContext(
        projectName: '雄安新区起步区东西轴线市政综合管廊与地下空间一体化示范工程（二期三标段）',
        partName: '1#综合管廊K12+350至K12+420段主体结构顶板钢筋绑扎隐蔽验收及防水卷材附加层施工部位检查',
        remark: '现场钢筋间距、保护层垫块厚度及搭接长度均符合设计图纸与施工规范要求，监理旁站验收通过。',
        shootTime: now,
        address: '河北省保定市容城县雄安新区启动区海岳大街与雁翎大街交叉口东南侧施工现场',
        wgs84Lat: 39.045812,
        wgs84Lng: 115.982341,
        locationSource: 'live_gps',
        clientUnit: '中国雄安集团基础建设有限公司',
        contractorUnit: '中建三局集团有限公司华北分公司',
        supervisorUnit: '北京铁城建设监理有限责任公司',
        manager: '张建国（项目总工）',
      );
    }

    return WatermarkRenderContext(
      projectName: '市中心医院综合住院楼新建工程',
      partName: '3#楼地上五层核心筒剪力墙钢筋验收',
      remark: '模板加固到位，钢筋保护层合格',
      shootTime: now,
      address: '北京市朝阳区建国路88号工程现场',
      wgs84Lat: 39.908722,
      wgs84Lng: 116.468214,
      locationSource: 'live_gps',
      clientUnit: '市卫生健康建设发展中心',
      contractorUnit: '中建一局集团建设发展有限公司',
      supervisorUnit: '中咨工程管理咨询有限公司',
      manager: '李明',
    );
  }

  Future<void> _switchOrientation(bool landscape) async {
    if (_isLandscape == landscape) return;
    setState(() {
      _isLandscape = landscape;
      _composedFilePath = null;
    });
    final baseBytes = await _composer.generateTestPhotoBytes(
      width: landscape ? 1200 : 900,
      height: landscape ? 900 : 1200,
      title: landscape ? '横图参考网格 (4:3)' : '竖图参考网格 (3:4)',
    );
    if (!mounted) return;
    setState(() {
      _previewBaseBytes = baseBytes;
    });
  }

  Future<void> _composeSingleHdPhoto() async {
    if (_busy || _templates.isEmpty) return;
    setState(() {
      _busy = true;
      _composeStats = '正在生成 4000×3000 模拟高清原图并执行降采样合成...';
    });

    try {
      final template = _templates[_selectedTemplateIndex];
      final tempDir = await getTemporaryDirectory();
      final outPath = p.join(
        tempDir.path,
        'debug_wm_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );

      // 模拟 1200 万像素原图（4000×3000 / 3000×4000），验证红线 4 的 >3000px 自动降采样。
      final hdSourceBytes = await _composer.generateTestPhotoBytes(
        width: _isLandscape ? 4000 : 3000,
        height: _isLandscape ? 3000 : 4000,
        title: _isLandscape ? '横图参考网格 (4:3)' : '竖图参考网格 (3:4)',
      );

      final result = await _composer.composeFromBytes(
        sourceBytes: hdSourceBytes,
        outputImagePath: outPath,
        config: template.config,
        renderContext: _buildContext(),
      );

      final fileSizeKb = (await File(result.outputPath).length()) / 1024.0;
      if (!mounted) return;
      setState(() {
        _composedFilePath = result.outputPath;
        _composedRevision++;
        _composeStats =
            '合成成功：${result.width}×${result.height} | 耗时 ${result.elapsedMs} ms | 体积 ${fileSizeKb.toStringAsFixed(1)} KB';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _composeStats = '合成失败：$e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _runBatchStressTest() async {
    if (_busy || _templates.isEmpty) return;
    setState(() {
      _busy = true;
      _stressReport = '准备 1200 万像素高清测试底图...';
    });

    try {
      final template = _templates[_selectedTemplateIndex];
      final tempDir = await getTemporaryDirectory();
      final hdSourceBytes = await _composer.generateTestPhotoBytes(
        width: _isLandscape ? 4000 : 3000,
        height: _isLandscape ? 3000 : 4000,
        title: _isLandscape ? '连拍压测横图 (4000×3000)' : '连拍压测竖图 (3000×4000)',
      );

      const totalCount = 20;
      var totalElapsed = 0;
      var maxElapsed = 0;
      String? lastPath;

      for (var i = 1; i <= totalCount; i++) {
        final outPath = p.join(tempDir.path, 'stress_wm_$i.jpg');
        final res = await _composer.composeFromBytes(
          sourceBytes: hdSourceBytes,
          outputImagePath: outPath,
          config: template.config,
          renderContext: _buildContext(),
        );
        totalElapsed += res.elapsedMs;
        if (res.elapsedMs > maxElapsed) {
          maxElapsed = res.elapsedMs;
        }
        lastPath = res.outputPath;
        if (i < totalCount) {
          final f = File(outPath);
          if (await f.exists()) {
            await f.delete();
          }
        }
        if (!mounted) return;
        setState(() {
          _stressReport = '连拍压测进度：$i / $totalCount（单张 ${res.elapsedMs} ms）';
        });
      }

      final avgMs = (totalElapsed / totalCount).round();
      if (!mounted) return;
      setState(() {
        _composedFilePath = lastPath;
        _composedRevision++;
        _stressReport =
            '20 张高清连拍压测通过！平均耗时 $avgMs ms，峰值耗时 $maxElapsed ms，无崩溃/OOM';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stressReport = '压测异常：$e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentTemplate =
        _templates.isEmpty ? null : _templates[_selectedTemplateIndex];
    final aspectRatio = _isLandscape ? 4.0 / 3.0 : 3.0 / 4.0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('水印渲染与合成调试页（阶段 2）'),
      ),
      body: currentTemplate == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                // 模板与模式控制区
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '1. 切换预置模板与压力条件',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            for (var i = 0; i < _templates.length; i++)
                              ChoiceChip(
                                label: Text(_templates[i].name),
                                selected: i == _selectedTemplateIndex,
                                onSelected: _busy
                                    ? null
                                    : (_) {
                                        setState(() {
                                          _selectedTemplateIndex = i;
                                        });
                                      },
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: SegmentedButton<bool>(
                                segments: const <ButtonSegment<bool>>[
                                  ButtonSegment<bool>(
                                    value: false,
                                    label: Text('竖图 3:4'),
                                  ),
                                  ButtonSegment<bool>(
                                    value: true,
                                    label: Text('横图 4:3'),
                                  ),
                                ],
                                selected: <bool>{_isLandscape},
                                onSelectionChanged: _busy
                                    ? null
                                    : (set) => _switchOrientation(set.first),
                              ),
                            ),
                            const SizedBox(width: 12),
                            FilterChip(
                              label: const Text('超长文本'),
                              selected: _longTextStress,
                              onSelected: _busy
                                  ? null
                                  : (value) {
                                      setState(() {
                                        _longTextStress = value;
                                      });
                                    },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // 实时 CustomPaint 预览
                Text(
                  '2. 实时预览（CustomPaint + WatermarkCanvasDrawer）',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: AspectRatio(
                    aspectRatio: aspectRatio,
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        if (_previewBaseBytes != null)
                          Image.memory(
                            _previewBaseBytes!,
                            fit: BoxFit.cover,
                          )
                        else
                          const ColoredBox(color: Color(0xFF1E3A5F)),
                        WatermarkPreviewWidget(
                          config: currentTemplate.config,
                          renderContext: _buildContext(),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 合成操作按钮与统计
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _composeSingleHdPhoto,
                        icon: const Icon(Icons.auto_fix_high),
                        label: const Text('单张高清合成'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _runBatchStressTest,
                        icon: const Icon(Icons.speed),
                        label: const Text('连拍 20 张压测'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  _composeStats,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  _stressReport,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),

                // 离屏合成结果对比图
                Text(
                  '3. 离屏合成成品文件（PictureRecorder + 原生 JPEG）',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                if (_composedFilePath == null)
                  Container(
                    height: 160,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: const Text('点击上方「单张高清合成」后在此展示实际落盘图片'),
                  )
                else
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AspectRatio(
                      aspectRatio: aspectRatio,
                      child: Image.file(
                        File(_composedFilePath!),
                        key: ValueKey<int>(_composedRevision),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
