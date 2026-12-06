import 'package:material_ui/material_ui.dart';

/// 相机底部焦距预设胶囊条组件。
class ZoomPresetBar extends StatelessWidget {
  const ZoomPresetBar({
    super.key,
    required this.minZoom,
    required this.maxZoom,
    required this.currentZoom,
    required this.onSelectZoom,
  });

  final double minZoom;
  final double maxZoom;
  final double currentZoom;
  final ValueChanged<double> onSelectZoom;

  List<double> _computeZoomPresets() {
    final presets = <double>[];
    if (minZoom <= 0.85) {
      presets.add(double.parse(minZoom.toStringAsFixed(1)));
    }
    for (final candidate in const <double>[1.0, 2.0, 3.0, 5.0]) {
      if (candidate >= minZoom - 0.05 && candidate <= maxZoom + 0.05) {
        final clamped = candidate.clamp(minZoom, maxZoom);
        if (presets.every((p) => (p - clamped).abs() >= 0.2)) {
          presets.add(clamped);
        }
      }
    }
    if (presets.isEmpty) {
      presets.add(minZoom);
    }
    return presets;
  }

  String _formatZoomLabel(double zoom, bool isSelected) {
    final display = isSelected ? currentZoom : zoom;
    if ((display - display.round()).abs() < 0.05) {
      return '${display.round()}x';
    }
    return '${display.toStringAsFixed(1)}x';
  }

  @override
  Widget build(BuildContext context) {
    final presets = _computeZoomPresets();
    var activeIndex = 0;
    var bestDiff = double.infinity;
    for (var i = 0; i < presets.length; i++) {
      final diff = (presets[i] - currentZoom).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        activeIndex = i;
      }
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < presets.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: GestureDetector(
              onTap: () => onSelectZoom(presets[i]),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 6,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: i == activeIndex
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.white.withValues(alpha: 0.03),
                  border: Border.all(
                    color: i == activeIndex
                        ? Colors.white.withValues(alpha: 0.42)
                        : Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: Text(
                  _formatZoomLabel(presets[i], i == activeIndex),
                  style: TextStyle(
                    color: i == activeIndex
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.52),
                    fontSize: 13,
                    fontWeight:
                        i == activeIndex ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
