import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../home_card_layout.dart';

/// A single accessible target also fits a narrow 1×1 card without overlapping actions.
class HomeCardActions extends StatelessWidget {
  const HomeCardActions({
    super.key,
    required this.size,
    required this.onDelete,
    required this.onResize,
  });
  final HomeCardSize size;
  final VoidCallback onDelete;
  final ValueChanged<HomeCardSize> onResize;
  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: '卡片操作',
    constraints: const BoxConstraints(minWidth: 180),
    onSelected: (value) {
      if (value == 'delete') {
        onDelete();
      } else {
        onResize(HomeCardSize.values.firstWhere((s) => s.name == value));
      }
    },
    itemBuilder: (_) => [
      CheckedPopupMenuItem(
        value: 's1x1',
        checked: size == HomeCardSize.s1x1,
        child: const Text('小 · 1×1'),
      ),
      CheckedPopupMenuItem(
        value: 's2x2',
        checked: size == HomeCardSize.s2x2,
        child: const Text('中 · 2×2'),
      ),
      CheckedPopupMenuItem(
        value: 's2x4',
        checked: size == HomeCardSize.s2x4,
        child: const Text('大 · 2×4'),
      ),
      const PopupMenuDivider(),
      const PopupMenuItem(value: 'delete', child: Text('删除卡片')),
    ],
    child: SizedBox(
      width: 44,
      height: 44,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.line),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(Icons.more_horiz, color: AppColors.ink),
      ),
    ),
  );
}
