/// 通用格式化与文件名清洗工具（按阶段逐步扩展）。
class SharedFormatters {
  SharedFormatters._();

  /// 将非法文件名字符替换为下划线。
  static String sanitizeFileName(String input) {
    return input.trim().replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_');
  }
}
