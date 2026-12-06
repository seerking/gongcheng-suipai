import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 应用私有目录初始化状态快照，用于自检与诊断展示。
class StorageDirectorySnapshot {
  const StorageDirectorySnapshot({
    required this.rootPath,
    required this.projectsPath,
    required this.logosPath,
    required this.templatesPath,
    required this.backupPath,
    required this.databasePath,
    required this.allReady,
  });

  final String rootPath;
  final String projectsPath;
  final String logosPath;
  final String templatesPath;
  final String backupPath;
  final String databasePath;
  final bool allReady;
}

/// 应用私有文件存储服务：统一管理 /EngineeringSnapshot/ 下的工程原图、成品图、LOGO、模板与备份目录。
class AppStorageService {
  AppStorageService({Future<Directory> Function()? baseDirectoryProvider})
      : _baseDirectoryProvider =
            baseDirectoryProvider ?? getApplicationDocumentsDirectory;

  static const String rootFolderName = 'EngineeringSnapshot';
  static const String projectsFolderName = 'Projects';
  static const String logosFolderName = 'Logos';
  static const String templatesFolderName = 'Templates';
  static const String backupFolderName = 'Backup';
  static const String originalFolderName = 'original';
  static const String watermarkedFolderName = 'watermarked';
  static const String databaseFileName = 'engineering_snapshot.sqlite';

  final Future<Directory> Function() _baseDirectoryProvider;
  Directory? _cachedRootDir;

  /// 确保所有基础私有目录均已创建。
  Future<StorageDirectorySnapshot> ensureInitialized() async {
    final root = await getRootDirectory();
    final projects = await getProjectsRootDirectory();
    final logos = await getLogosDirectory();
    final templates = await getTemplatesDirectory();
    final backup = await getBackupDirectory();
    final dbFile = await getDatabaseFile();

    final allReady = await root.exists() &&
        await projects.exists() &&
        await logos.exists() &&
        await templates.exists() &&
        await backup.exists();

    return StorageDirectorySnapshot(
      rootPath: root.path,
      projectsPath: projects.path,
      logosPath: logos.path,
      templatesPath: templates.path,
      backupPath: backup.path,
      databasePath: dbFile.path,
      allReady: allReady,
    );
  }

  Future<Directory> getRootDirectory() async {
    if (_cachedRootDir != null && await _cachedRootDir!.exists()) {
      return _cachedRootDir!;
    }
    final baseDir = await _baseDirectoryProvider();
    final root = Directory(p.join(baseDir.path, rootFolderName));
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    _cachedRootDir = root;
    return root;
  }

  Future<Directory> getProjectsRootDirectory() async {
    final root = await getRootDirectory();
    return _ensureSubDir(root, projectsFolderName);
  }

  Future<Directory> getLogosDirectory() async {
    final root = await getRootDirectory();
    return _ensureSubDir(root, logosFolderName);
  }

  Future<Directory> getTemplatesDirectory() async {
    final root = await getRootDirectory();
    return _ensureSubDir(root, templatesFolderName);
  }

  Future<Directory> getBackupDirectory() async {
    final root = await getRootDirectory();
    return _ensureSubDir(root, backupFolderName);
  }

  /// 获取 SQLite 数据库文件路径。
  Future<File> getDatabaseFile() async {
    final root = await getRootDirectory();
    return File(p.join(root.path, databaseFileName));
  }

  /// 获取单个项目的私有根目录：`/EngineeringSnapshot/Projects/Project_{projectId}`。
  Future<Directory> getProjectDirectory(String projectId) async {
    final projectsRoot = await getProjectsRootDirectory();
    return _ensureSubDir(projectsRoot, 'Project_${_sanitizeSegment(projectId)}');
  }

  /// 获取单个项目的原始高清无水印照片目录。
  Future<Directory> getProjectOriginalDirectory(String projectId) async {
    final projectDir = await getProjectDirectory(projectId);
    return _ensureSubDir(projectDir, originalFolderName);
  }

  /// 获取单个项目的带水印成品照片目录。
  Future<Directory> getProjectWatermarkedDirectory(String projectId) async {
    final projectDir = await getProjectDirectory(projectId);
    return _ensureSubDir(projectDir, watermarkedFolderName);
  }

  /// 生成无水印原图保存路径：`.../Project_{projectId}/original/{photoId}.jpg`。
  Future<String> buildOriginalPhotoPath(
    String projectId,
    String photoId,
  ) async {
    final dir = await getProjectOriginalDirectory(projectId);
    return p.join(dir.path, '${_sanitizeSegment(photoId)}.jpg');
  }

  /// 生成带水印成品图保存路径：`.../Project_{projectId}/watermarked/{photoId}_wm.jpg`。
  Future<String> buildWatermarkedPhotoPath(
    String projectId,
    String photoId,
  ) async {
    final dir = await getProjectWatermarkedDirectory(projectId);
    return p.join(dir.path, '${_sanitizeSegment(photoId)}_wm.jpg');
  }

  /// 将用户从系统相册选择的 LOGO 拷贝到 `/EngineeringSnapshot/Logos/` 私有目录，避免原相册删除后失效。
  Future<String> copyLogoToPrivateDir({
    required String sourcePath,
    required String projectId,
  }) async {
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('LOGO 源文件不存在', sourcePath);
    }
    final logosDir = await getLogosDirectory();
    final ext = p.extension(sourcePath).toLowerCase();
    final safeExt = (ext == '.png' || ext == '.jpg' || ext == '.jpeg' || ext == '.webp')
        ? ext
        : '.png';
    final fileName =
        'logo_${_sanitizeSegment(projectId)}_${DateTime.now().millisecondsSinceEpoch}$safeExt';
    final targetPath = p.join(logosDir.path, fileName);
    await sourceFile.copy(targetPath);
    return targetPath;
  }

  /// 将内置企业 LOGO 字节保存到 `/EngineeringSnapshot/Logos/` 私有目录，返回永久路径。
  Future<String> saveLogoBytesToPrivateDir({
    required List<int> bytes,
    required String logoKey,
  }) async {
    final logosDir = await getLogosDirectory();
    final fileName = 'builtin_${_sanitizeSegment(logoKey)}.png';
    final targetPath = p.join(logosDir.path, fileName);
    final file = File(targetPath);
    await file.writeAsBytes(bytes, flush: true);
    return targetPath;
  }

  /// 将导入配置中的自定义 LOGO 字节保存到 `/EngineeringSnapshot/Logos/` 私有目录。
  Future<String> saveImportedLogoBytes({
    required List<int> bytes,
    required String projectId,
    String fileExt = '.png',
  }) async {
    final logosDir = await getLogosDirectory();
    final lowerExt = fileExt.toLowerCase();
    final safeExt = (lowerExt == '.png' ||
            lowerExt == '.jpg' ||
            lowerExt == '.jpeg' ||
            lowerExt == '.webp')
        ? lowerExt
        : '.png';
    final fileName =
        'logo_${_sanitizeSegment(projectId)}_${DateTime.now().millisecondsSinceEpoch}$safeExt';
    final targetPath = p.join(logosDir.path, fileName);
    final file = File(targetPath);
    await file.writeAsBytes(bytes, flush: true);
    return targetPath;
  }

  /// 安全删除位于应用私有 `/Logos/` 目录内的旧 LOGO 文件。
  Future<void> deleteLogoFileIfExists(String? logoPath) async {
    if (logoPath == null || logoPath.trim().isEmpty) return;
    final logosDir = await getLogosDirectory();
    final normalizedLogos = p.normalize(logosDir.path);
    final normalizedTarget = p.normalize(logoPath);
    if (!p.isWithin(normalizedLogos, normalizedTarget)) {
      return;
    }
    // 内置企业 LOGO（builtin_*.png）由多个工程共享，删除单个工程时不能连带删除，
    // 否则其他仍在使用该 LOGO 的工程会丢失图片。
    if (p.basename(normalizedTarget).startsWith('builtin_')) {
      return;
    }
    final file = File(normalizedTarget);
    if (await file.exists()) {
      await file.delete();
    }
  }

  /// 删除指定项目下的本地照片目录（仅在用户二次确认后调用）。
  Future<void> deleteProjectFiles(String projectId) async {
    final projectsRoot = await getProjectsRootDirectory();
    final projectDir = Directory(
      p.join(projectsRoot.path, 'Project_${_sanitizeSegment(projectId)}'),
    );
    if (await projectDir.exists()) {
      await projectDir.delete(recursive: true);
    }
  }

  /// 统计私有目录占用（原图、成品缓存、备份）。
  Future<PrivateStorageStats> calculateStorageStats() async {
    var originalBytes = 0;
    var originalCount = 0;
    var watermarkedBytes = 0;
    var watermarkedCount = 0;
    var backupBytes = 0;

    final projectsRoot = await getProjectsRootDirectory();
    if (await projectsRoot.exists()) {
      await for (final entity in projectsRoot.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        try {
          final size = await entity.length();
          final parentName = p.basename(p.dirname(entity.path));
          if (parentName == originalFolderName) {
            originalBytes += size;
            originalCount += 1;
          } else if (parentName == watermarkedFolderName) {
            watermarkedBytes += size;
            watermarkedCount += 1;
          }
        } catch (_) {}
      }
    }

    final backupDir = await getBackupDirectory();
    if (await backupDir.exists()) {
      await for (final entity in backupDir.list(recursive: false, followLinks: false)) {
        if (entity is! File) continue;
        try {
          backupBytes += await entity.length();
        } catch (_) {}
      }
    }

    return PrivateStorageStats(
      originalBytes: originalBytes,
      originalCount: originalCount,
      watermarkedBytes: watermarkedBytes,
      watermarkedCount: watermarkedCount,
      backupBytes: backupBytes,
    );
  }

  /// 仅清理私有 `watermarked/` 成品缓存（严格遵守红线 6：绝不触碰 `original/` 无水印原图）。
  /// 返回实际删除文件数量。
  Future<int> cleanupWatermarkedCache({Duration? olderThan}) async {
    final projectsRoot = await getProjectsRootDirectory();
    if (!await projectsRoot.exists()) return 0;
    final cutoff = olderThan != null ? DateTime.now().subtract(olderThan) : null;
    var deleted = 0;
    await for (final entity in projectsRoot.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      if (p.basename(p.dirname(entity.path)) != watermarkedFolderName) continue;
      try {
        if (cutoff != null) {
          final modified = await entity.lastModified();
          if (!modified.isBefore(cutoff)) continue;
        }
        await entity.delete();
        deleted += 1;
      } catch (_) {}
    }
    return deleted;
  }

  /// 安全删除指定文件（仅限私有 `Projects/` 目录内）。
  Future<bool> deleteProjectPhotoFileIfWithinProjects(String path) async {
    if (path.trim().isEmpty) return false;
    final projectsRoot = await getProjectsRootDirectory();
    final normalizedRoot = p.normalize(projectsRoot.path);
    final normalizedTarget = p.normalize(path);
    if (!p.isWithin(normalizedRoot, normalizedTarget)) return false;
    final file = File(normalizedTarget);
    if (await file.exists()) {
      await file.delete();
      return true;
    }
    return false;
  }

  Future<Directory> _ensureSubDir(Directory parent, String name) async {
    final dir = Directory(p.join(parent.path, name));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _sanitizeSegment(String value) {
    return value.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
  }
}

/// 私有目录磁盘占用统计快照。
class PrivateStorageStats {
  const PrivateStorageStats({
    required this.originalBytes,
    required this.originalCount,
    required this.watermarkedBytes,
    required this.watermarkedCount,
    required this.backupBytes,
  });

  final int originalBytes;
  final int originalCount;
  final int watermarkedBytes;
  final int watermarkedCount;
  final int backupBytes;

  int get totalBytes => originalBytes + watermarkedBytes + backupBytes;
}

final appStorageServiceProvider = Provider<AppStorageService>((ref) {
  return AppStorageService();
});
