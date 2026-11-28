import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../home_card_layout.dart';
import 'home_card_style.dart';

class BadmintonCard extends StatelessWidget {
  const BadmintonCard({super.key, required this.size, required this.onOpen});
  final HomeCardSize size;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final compact = size == HomeCardSize.s1x1;
    return Semantics(
      button: true,
      label: '羽毛球预约',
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
                        Icons.sports_tennis,
                        size: 18,
                        color: AppColors.campusBlue,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '羽毛球预约',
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
                                    Icons.sports_tennis,
                                    size: wide ? 17 : 16,
                                    color: AppColors.campusBlue,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '羽毛球预约',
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
                              '南湖羽毛球馆',
                              style: TextStyle(
                                fontSize: wide ? 20 : 17,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '不限场地 · 备选时段',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '预约助手 / 我的预约',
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
