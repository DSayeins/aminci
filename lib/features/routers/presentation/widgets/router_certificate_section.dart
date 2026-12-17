import 'package:flutter/material.dart';

import 'package:aminci/core/models/router.dart';
import 'package:aminci/core/theme/app_colors.dart';
import 'package:aminci/core/theme/app_spacing.dart';
import 'package:aminci/core/theme/app_typography.dart';

/// Certificat HTTPS retenu pour un routeur : empreinte abrégée et action
/// pour l'oublier (renouvellement légitime du certificat côté routeur).
class RouterCertificateSection extends StatelessWidget {
  const RouterCertificateSection({super.key, required this.fingerprint, required this.onForget});

  /// Empreinte SHA-256 complète, hex minuscule.
  final String fingerprint;
  final VoidCallback? onForget;

  /// 8 premiers octets en majuscules, séparés par `:`.
  String get _short {
    if (fingerprint == MikroTikRouter.systemTrustedCert) return 'reconnu par Windows';
    // Donnée inattendue (trop courte) : affichée telle quelle.
    if (fingerprint.length < 16) return fingerprint.toUpperCase();
    final head = fingerprint.substring(0, 16).toUpperCase();
    final pairs = [for (var i = 0; i < head.length; i += 2) head.substring(i, i + 2)];
    return '${pairs.join(':')}…';
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.verified_user_outlined, size: AppSpacing.iconMd, color: AppColors.textSecondary),
        const SizedBox(width: AppSpacing.gapSm),
        Expanded(
          child: Text(
            'Certificat : $_short',
            style: AppTypography.bodySm.copyWith(color: AppColors.textSecondary),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        TextButton(onPressed: onForget, child: const Text('Oublier le certificat')),
      ],
    );
  }
}
