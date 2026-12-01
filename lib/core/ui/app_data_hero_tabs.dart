import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_data_look.dart';
import 'app_pressable.dart';
import 'app_spacing.dart';
import 'app_text.dart';

/// 头图胶囊组里的一项。
class AppDataHeroTab<T> {
  const AppDataHeroTab({required this.value, required this.label});

  final T value;
  final String label;
}

/// 渐变头图上的玻璃胶囊组：科目、视图等切换，选中项白底紫字，切换立即生效。
class AppDataHeroTabs<T> extends StatelessWidget {
  const AppDataHeroTabs({
    required this.items,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    super.key,
  });

  final List<AppDataHeroTab<T>> items;
  final T value;
  final ValueChanged<T> onChanged;

  /// 整组的读屏名称，如「科目」。
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      child: Container(
        height: 28,
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(
          color: AppDataLook.glassFill,
          borderRadius: AppRadius.brPill,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [for (final item in items) _segment(item)],
        ),
      ),
    );
  }

  Widget _segment(AppDataHeroTab<T> item) {
    final selected = item.value == value;
    return AppPressable(
      semanticLabel: item.label,
      selected: selected,
      onTap: selected ? null : () => onChanged(item.value),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: selected
            ? const BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.brPill,
              )
            : null,
        child: Text(
          item.label,
          style: AppText.caption12Strong.copyWith(
            color: selected ? AppColors.brand : AppColors.onBrand,
          ),
        ),
      ),
    );
  }
}
