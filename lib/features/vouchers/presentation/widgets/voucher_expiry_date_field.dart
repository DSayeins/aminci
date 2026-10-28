import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:aminci/core/theme/app_colors.dart';
import 'package:aminci/core/theme/app_spacing.dart';
import 'package:aminci/core/theme/app_typography.dart';

/// Champ « Date d'expiration » : ouvre un sélecteur de date, vidable
/// (`null` = pas de date d'expiration).
class VoucherExpiryDateField extends StatelessWidget {
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool enabled;

  const VoucherExpiryDateField({super.key, required this.value, required this.onChanged, this.enabled = true});

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = value;
    // showDatePicker exige firstDate <= initialDate : une date de profil déjà
    // passée doit rester affichable.
    final firstDate = current != null && current.isBefore(today) ? current : today;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? today,
      firstDate: firstDate,
      lastDate: DateTime(today.year + 5, today.month, today.day),
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final current = value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("Date d'expiration", style: AppTypography.labelMd.copyWith(color: AppColors.textSecondary)),
            const SizedBox(width: AppSpacing.gapXs),
            const Tooltip(
              message:
                  "Date de fin de validité enregistrée dans l'app (MikroTik ne bloque pas le voucher à cette date). "
                  'Permet de filtrer les vouchers à date dépassée pour les supprimer. Vide = pas de date.',
              child: Icon(Icons.info_outline_rounded, size: AppSpacing.iconSm, color: AppColors.textTertiary),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.gapSm),
        InkWell(
          onTap: enabled ? () => _pick(context) : null,
          borderRadius: AppSpacing.borderSm,
          child: InputDecorator(
            isEmpty: current == null,
            decoration: InputDecoration(
              enabled: enabled,
              hintText: 'Aucune',
              prefixIcon: const Icon(Icons.event_rounded, size: AppSpacing.iconMd),
              suffixIcon: current == null
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, size: AppSpacing.iconMd),
                      tooltip: 'Retirer la date',
                      onPressed: enabled ? () => onChanged(null) : null,
                    ),
            ),
            child: current == null
                ? null
                : Text(
                    DateFormat('dd/MM/yyyy').format(current),
                    style: AppTypography.input.copyWith(color: AppColors.textPrimary),
                  ),
          ),
        ),
      ],
    );
  }
}
