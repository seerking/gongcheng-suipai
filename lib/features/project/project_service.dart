import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/projects_dao.dart';
import '../../core/database/daos/quick_parts_dao.dart';
import '../../core/storage/app_storage_service.dart';

/// 监听全部工程项目列表（当前生效项目排最前，其次按更新时间降序）。
final allProjectsProvider = StreamProvider<List<Project>>((ref) {
  return ref.watch(projectsDaoProvider).watchAllProjects();
});

/// 监听当前默认生效的工程项目。
final currentProjectProvider = StreamProvider<Project?>((ref) {
  return ref.watch(projectsDaoProvider).watchCurrentProject();
});

/// 监听指定项目的常用施工部位列表（按使用频次与最近使用时间降序）。
final quickPartsByProjectProvider =
    StreamProvider.family<List<QuickPart>, String>((ref, projectId) {
  return ref.watch(quickPartsDaoProvider).watchByProject(projectId);
});

/// 工程项目管理与 LOGO 持久化服务。
class ProjectService {
  ProjectService({
    required this.projectsDao,
    required this.storageService,
    ImagePicker? imagePicker,
  }) : _imagePicker = imagePicker ?? ImagePicker();

  static const Uuid _uuid = Uuid();

  final ProjectsDao projectsDao;
  final AppStorageService storageService;
  final ImagePicker _imagePicker;

  /// 新建工程项目（若当前尚无任何项目，自动设为当前默认生效项目）。
  Future<String> createProject({
    required String name,
    String address = '',
    String clientUnit = '',
    String contractorUnit = '',
    String supervisorUnit = '',
    String manager = '',
    String? sourceLogoPath,
    bool setAsCurrent = false,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('工程名称不能为空');
    }

    final existing = await projectsDao.getAllProjects();
    final shouldBeCurrent = setAsCurrent || existing.isEmpty;
    final projectId = _uuid.v4();
    final now = DateTime.now();

    String? savedLogoPath;
    if (sourceLogoPath != null && sourceLogoPath.trim().isNotEmpty) {
      savedLogoPath = await storageService.copyLogoToPrivateDir(
        sourcePath: sourceLogoPath,
        projectId: projectId,
      );
    }

    await projectsDao.insertProject(
      ProjectsCompanion.insert(
        id: projectId,
        name: trimmedName,
        address: Value(address.trim()),
        clientUnit: Value(clientUnit.trim()),
        contractorUnit: Value(contractorUnit.trim()),
        supervisorUnit: Value(supervisorUnit.trim()),
        manager: Value(manager.trim()),
        logoPath: Value(savedLogoPath),
        isCurrent: Value(shouldBeCurrent),
        createdAt: now,
        updatedAt: now,
      ),
    );
    return projectId;
  }

  /// 更新工程项目信息，必要时将新 LOGO 拷贝至私有 `/Logos/` 目录并清理旧文件。
  Future<void> updateProject({
    required Project existing,
    required String name,
    required String address,
    required String clientUnit,
    required String contractorUnit,
    required String supervisorUnit,
    required String manager,
    String? newSourceLogoPath,
    bool clearLogo = false,
    required bool setAsCurrent,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError('工程名称不能为空');
    }

    String? nextLogoPath = existing.logoPath;
    String? newlyCopiedLogoPath;
    if (clearLogo) {
      nextLogoPath = null;
    } else if (newSourceLogoPath != null &&
        newSourceLogoPath.trim().isNotEmpty &&
        newSourceLogoPath != existing.logoPath) {
      newlyCopiedLogoPath = await storageService.copyLogoToPrivateDir(
        sourcePath: newSourceLogoPath,
        projectId: existing.id,
      );
      nextLogoPath = newlyCopiedLogoPath;
    }

    try {
      await projectsDao.updateProject(
        ProjectsCompanion(
          id: Value(existing.id),
          name: Value(trimmedName),
          address: Value(address.trim()),
          clientUnit: Value(clientUnit.trim()),
          contractorUnit: Value(contractorUnit.trim()),
          supervisorUnit: Value(supervisorUnit.trim()),
          manager: Value(manager.trim()),
          logoPath: Value(nextLogoPath),
          isCurrent: Value(setAsCurrent),
          updatedAt: Value(DateTime.now()),
        ),
      );
    } catch (_) {
      if (newlyCopiedLogoPath != null) {
        await storageService.deleteLogoFileIfExists(newlyCopiedLogoPath);
      }
      rethrow;
    }

    if (clearLogo || newlyCopiedLogoPath != null) {
      await storageService.deleteLogoFileIfExists(existing.logoPath);
    }
  }

  /// 切换当前默认生效项目。
  Future<void> setCurrentProject(String projectId) {
    return projectsDao.setCurrentProject(projectId);
  }

  /// 删除工程项目：支持选择仅删除记录或同时清理该项目本地照片目录。
  Future<void> deleteProject({
    required Project project,
    required bool deleteLocalPhotos,
  }) async {
    await projectsDao.deleteProjectById(project.id);
    await storageService.deleteLogoFileIfExists(project.logoPath);

    if (deleteLocalPhotos) {
      await storageService.deleteProjectFiles(project.id);
    }

    // 若删除的是当前生效项目，自动将剩余最近更新的项目设为当前默认项目。
    if (project.isCurrent) {
      final remaining = await projectsDao.getAllProjects();
      if (remaining.isNotEmpty) {
        await projectsDao.setCurrentProject(remaining.first.id);
      }
    }
  }

  /// 从系统相册选择企业/工程 LOGO 图片，返回临时源路径（保存时再拷贝至私有目录）。
  Future<String?> pickLogoFromGallery() async {
    final picked = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 92,
    );
    return picked?.path;
  }
}

/// 常用施工部位（QuickParts）增删改查与频次排序服务。
class QuickPartsService {
  QuickPartsService({required this.quickPartsDao});

  static const Uuid _uuid = Uuid();
  final QuickPartsDao quickPartsDao;

  /// 新增常用部位或增加已有部位的使用频次。
  Future<void> addOrBumpPart({
    required String projectId,
    required String partName,
  }) {
    return quickPartsDao.recordUsage(
      id: _uuid.v4(),
      projectId: projectId,
      partName: partName,
    );
  }

  Future<bool> renamePart({
    required String id,
    required String newName,
  }) {
    return quickPartsDao.renameById(id: id, newPartName: newName);
  }

  Future<int> deletePart(String id) {
    return quickPartsDao.deleteById(id);
  }
}

final projectServiceProvider = Provider<ProjectService>((ref) {
  return ProjectService(
    projectsDao: ref.watch(projectsDaoProvider),
    storageService: ref.watch(appStorageServiceProvider),
  );
});

final quickPartsServiceProvider = Provider<QuickPartsService>((ref) {
  return QuickPartsService(
    quickPartsDao: ref.watch(quickPartsDaoProvider),
  );
});
