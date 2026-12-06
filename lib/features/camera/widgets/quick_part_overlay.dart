import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';

/// 相机页悬浮可展开「施工部位 / 备注快捷条 + 转发入口」。
class QuickPartOverlay extends StatelessWidget {
  const QuickPartOverlay({
    super.key,
    required this.expanded,
    required this.partController,
    required this.remarkController,
    required this.quickParts,
    required this.shareableCount,
    required this.onToggleExpanded,
    required this.onTextChanged,
    required this.onSelectQuickPart,
    required this.onSharePressed,
  });

  final bool expanded;
  final TextEditingController partController;
  final TextEditingController remarkController;
  final List<QuickPart> quickParts;
  final int shareableCount;
  final ValueChanged<bool> onToggleExpanded;
  final VoidCallback onTextChanged;
  final ValueChanged<String> onSelectQuickPart;
  final VoidCallback onSharePressed;

  @override
  Widget build(BuildContext context) {
    final hasShareable = shareableCount > 0;
    if (!expanded) {
      final partText = partController.text.trim();
      final remarkText = remarkController.text.trim();
      final summary = partText.isEmpty
          ? '点击填写施工部位 / 备注（支持高频快选）'
          : '部位：$partText${remarkText.isEmpty ? "" : " · $remarkText"}';
      return Row(
        children: <Widget>[
          Flexible(
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => onToggleExpanded(true),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.68),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.edit_note,
                      color: Colors.amberAccent,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.expand_less,
                      color: Colors.white70,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: hasShareable
                ? '转发最近 $shareableCount 张水印照片到微信'
                : '拍完或导入照片后可转发到微信',
            child: InkWell(
              onTap: hasShareable ? onSharePressed : null,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: hasShareable
                      ? Colors.green.withValues(alpha: 0.35)
                      : Colors.black.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: hasShareable ? Colors.greenAccent : Colors.white24,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.share,
                      size: 16,
                      color:
                          hasShareable ? Colors.greenAccent : Colors.white38,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      shareableCount > 1 ? '转发($shareableCount)' : '转发',
                      style: TextStyle(
                        color:
                            hasShareable ? Colors.greenAccent : Colors.white38,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Text(
                '施工部位与现场备注',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: const Icon(Icons.expand_more, color: Colors.white70),
                onPressed: () => onToggleExpanded(false),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: partController,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: '施工部位（如 1#楼一层剪力墙）',
                    hintStyle: TextStyle(color: Colors.white54, fontSize: 12),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white30),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.amberAccent),
                    ),
                  ),
                  onChanged: (_) => onTextChanged(),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: hasShareable
                    ? '转发最近 $shareableCount 张水印照片到微信'
                    : '拍完或导入照片后可转发到微信',
                child: InkWell(
                  onTap: hasShareable ? onSharePressed : null,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: hasShareable
                          ? Colors.green.withValues(alpha: 0.25)
                          : Colors.white10,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color:
                            hasShareable ? Colors.greenAccent : Colors.white24,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.share,
                          size: 16,
                          color: hasShareable
                              ? Colors.greenAccent
                              : Colors.white38,
                        ),
                        if (shareableCount > 1) ...<Widget>[
                          const SizedBox(width: 3),
                          Text(
                            '$shareableCount',
                            style: const TextStyle(
                              color: Colors.greenAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: remarkController,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: '现场备注（可选）',
                    hintStyle: TextStyle(color: Colors.white54, fontSize: 12),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white30),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.amberAccent),
                    ),
                  ),
                  onChanged: (_) => onTextChanged(),
                ),
              ),
            ],
          ),
          if (quickParts.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (final part in quickParts)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          part.partName,
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: () => onSelectQuickPart(part.partName),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
