import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import 'project_service.dart';

/// 新建 / 编辑工程项目页（支持项目基本信息、参建三方单位、负责人与企业 LOGO 管理）。
class ProjectEditPage extends ConsumerStatefulWidget {
  const ProjectEditPage({
    super.key,
    this.existingProject,
  });

  final Project? existingProject;

  @override
  ConsumerState<ProjectEditPage> createState() => _ProjectEditPageState();
}

class _ProjectEditPageState extends ConsumerState<ProjectEditPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _addressController;
  late final TextEditingController _clientController;
  late final TextEditingController _contractorController;
  late final TextEditingController _supervisorController;
  late final TextEditingController _managerController;

  String? _selectedLogoPath;
  bool _clearLogo = false;
  bool _setAsCurrent = true;
  bool _saving = false;

  bool get _isEditing => widget.existingProject != null;

  @override
  void initState() {
    super.initState();
    final p = widget.existingProject;
    _nameController = TextEditingController(text: p?.name ?? '');
    _addressController = TextEditingController(text: p?.address ?? '');
    _clientController = TextEditingController(text: p?.clientUnit ?? '');
    _contractorController = TextEditingController(text: p?.contractorUnit ?? '');
    _supervisorController = TextEditingController(text: p?.supervisorUnit ?? '');
    _managerController = TextEditingController(text: p?.manager ?? '');
    _selectedLogoPath = p?.logoPath;
    _setAsCurrent = p?.isCurrent ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _clientController.dispose();
    _contractorController.dispose();
    _supervisorController.dispose();
    _managerController.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    try {
      final path =
          await ref.read(projectServiceProvider).pickLogoFromGallery();
      if (path == null || !mounted) return;
      setState(() {
        _selectedLogoPath = path;
        _clearLogo = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('选择 LOGO 失败：$e')),
      );
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
    });

    final service = ref.read(projectServiceProvider);
    try {
      if (_isEditing) {
        await service.updateProject(
          existing: widget.existingProject!,
          name: _nameController.text,
          address: _addressController.text,
          clientUnit: _clientController.text,
          contractorUnit: _contractorController.text,
          supervisorUnit: _supervisorController.text,
          manager: _managerController.text,
          newSourceLogoPath: _clearLogo ? null : _selectedLogoPath,
          clearLogo: _clearLogo,
          setAsCurrent: _setAsCurrent,
        );
      } else {
        await service.createProject(
          name: _nameController.text,
          address: _addressController.text,
          clientUnit: _clientController.text,
          contractorUnit: _contractorController.text,
          supervisorUnit: _supervisorController.text,
          manager: _managerController.text,
          sourceLogoPath: _clearLogo ? null : _selectedLogoPath,
          setAsCurrent: _setAsCurrent,
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败：$e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasValidLogo = !_clearLogo &&
        _selectedLogoPath != null &&
        _selectedLogoPath!.isNotEmpty &&
        File(_selectedLogoPath!).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '编辑工程项目' : '新建工程项目'),
        actions: <Widget>[
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中...' : '保存'),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            // 企业 / 工程 LOGO 选择卡片
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: hasValidLogo
                          ? Image.file(
                              File(_selectedLogoPath!),
                              fit: BoxFit.contain,
                            )
                          : const Icon(Icons.apartment, size: 32),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '企业 / 工程 LOGO',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '选择后将自动拷贝至应用私有目录，原相册删除不影响水印显示',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: <Widget>[
                              FilledButton.tonalIcon(
                                onPressed: _saving ? null : _pickLogo,
                                icon: const Icon(Icons.photo_outlined, size: 18),
                                label: Text(hasValidLogo ? '更换 LOGO' : '选择 LOGO'),
                              ),
                              if (hasValidLogo)
                                TextButton(
                                  onPressed: _saving
                                      ? null
                                      : () {
                                          setState(() {
                                            _selectedLogoPath = null;
                                            _clearLogo = true;
                                          });
                                        },
                                  child: const Text('移除'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: '工程名称 *',
                hintText: '例如：市中心医院综合住院楼新建工程',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return '请输入工程名称';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _addressController,
              decoration: const InputDecoration(
                labelText: '项目预设地址',
                hintText: '离线或定位超时时将降级使用此地址',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _clientController,
              decoration: const InputDecoration(
                labelText: '建设单位',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _contractorController,
              decoration: const InputDecoration(
                labelText: '施工单位',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _supervisorController,
              decoration: const InputDecoration(
                labelText: '监理单位',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _managerController,
              decoration: const InputDecoration(
                labelText: '现场负责人',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.done,
            ),
            const SizedBox(height: 12),

            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('设为当前默认生效项目'),
              subtitle: const Text('拍照页与水印预览将自动使用当前默认项目的工程信息'),
              value: _setAsCurrent,
              onChanged: _saving
                  ? null
                  : (v) {
                      setState(() {
                        _setAsCurrent = v;
                      });
                    },
            ),
            const SizedBox(height: 20),

            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? '保存中...' : '保存工程项目'),
            ),
          ],
        ),
      ),
    );
  }
}
