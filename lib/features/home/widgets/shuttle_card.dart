import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../home_card_layout.dart';
import 'home_card_style.dart';

class ShuttleCard extends StatelessWidget {
  const ShuttleCard({super.key, required this.size, required this.onOpen});
  final HomeCardSize size;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final compact = size == HomeCardSize.s1x1;
    return Semantics(
      button: true,
      label: '班车预约',
      child: GestureDetector(
        onTap: onOpen,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: EdgeInsets.all(compact ? 8 : 16),
          decoration: homeCardDecoration(),
          child: compact
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.directions_bus_outlined,
                        size: 18,
                        color: AppColors.campusBlue,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '班车预约',
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = size == HomeCardSize.s2x4;
                    final width = wide && constraints.maxWidth > 320
                        ? constraints.maxWidth
                        : wide
                        ? 320.0
                        : 150.0;
                    return FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: width,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: AppColors.campusBlue.withValues(
                                      alpha: 0.08,
                                    ),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Icon(
                                    Icons.directions_bus_outlined,
                                    size: wide ? 17 : 16,
                                    color: AppColors.campusBlue,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '班车预约',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: wide ? 14 : 13,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 16,
                                  color: AppColors.faint,
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '校区学生班车',
                              style: TextStyle(
                                fontSize: wide ? 20 : 17,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '南湖 / 浑南 · 日期 / 班次',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '官方预约 / 我的预约',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
