import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:aminci/core/theme/app_colors.dart';
import 'package:aminci/core/theme/app_spacing.dart';
import 'package:aminci/core/theme/app_typography.dart';

/// « Expire le 30/11/2026 », en rouge une fois la date dépassée.
class VoucherExpiryLine extends StatelessWidget {
  final DateTime expiresAt;
  final bool isPast;

  const VoucherExpiryLine({super.key, required this.expiresAt, required this.isPast});

  @override
  Widget build(BuildContext context) {
    final color = isPast ? AppColors.textError : AppColors.textSecondary;
    return Row(
      children: [
        Icon(Icons.event_rounded, size: AppSpacing.iconSm, color: isPast ? AppColors.textError : AppColors.textTertiary),
        const SizedBox(width: AppSpacing.gapXs),
        Text(
          'Expire le ${DateFormat('dd/MM/yyyy').format(expiresAt)}${isPast ? ' — date dépassée' : ''}',
          style: AppTypography.bodySm.copyWith(color: color),
        ),
      ],
    );
  }
}
