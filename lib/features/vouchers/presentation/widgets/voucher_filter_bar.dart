import 'package:flutter/material.dart';

import 'package:aminci/core/models/voucher.dart';
import 'package:aminci/core/theme/app_spacing.dart';
import 'package:aminci/features/vouchers/presentation/voucher_filter.dart';

/// Filtres de la liste des vouchers : recherche par code, statut, commentaire
/// (lot) et date d'expiration. Chaque changement renvoie l'ensemble des
/// filtres mis à jour via [onChanged].
class VoucherFilterBar extends StatelessWidget {
  final TextEditingController searchController;
  final VoucherFilters filters;
  final List<CommentFilter> commentOptions;
  final ValueChanged<VoucherFilters> onChanged;

  const VoucherFilterBar({
    super.key,
    required this.searchController,
    required this.filters,
    required this.commentOptions,
    required this.onChanged,
  });

  static const _statusOptions = <(VoucherStatus?, String)>[
    (null, 'Tous'),
    (VoucherStatus.pending, 'En attente'),
    (VoucherStatus.active, 'Actifs'),
    (VoucherStatus.expired, 'Expirés'),
  ];

  static const _expiryOptions = <(ExpiryFilter, String)>[
    (ExpiryFilter.all, 'Toutes dates'),
    (ExpiryFilter.past, 'Date dépassée'),
    (ExpiryFilter.none, 'Sans date'),
  ];

  static String _commentLabel(CommentFilter filter) => switch (filter) {
    AllComments() => 'Tous les commentaires',
    NoComment() => 'Sans commentaire',
    NamedComment(:final comment) => comment,
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.paddingLg, AppSpacing.paddingMd, AppSpacing.paddingLg, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpacing.gapLg,
            runSpacing: AppSpacing.gapSm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: AppSpacing.searchFieldWidth,
                child: TextField(
                  controller: searchController,
                  onChanged: (query) => onChanged(filters.copyWith(query: query)),
                  decoration: InputDecoration(
                    hintText: 'Rechercher un code…',
                    prefixIcon: const Icon(Icons.search_rounded, size: AppSpacing.iconMd),
                    suffixIcon: searchController.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded, size: AppSpacing.iconMd),
                            onPressed: () {
                              searchController.clear();
                              onChanged(filters.copyWith(query: ''));
                            },
                          ),
                  ),
                ),
              ),
              Wrap(
                spacing: AppSpacing.gapSm,
                children: [
                  for (final (status, label) in _statusOptions)
                    ChoiceChip(
                      label: Text(label),
                      selected: filters.status == status,
                      onSelected: (_) => onChanged(filters.copyWith(status: () => status)),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.gapSm),
          Wrap(
            spacing: AppSpacing.gapLg,
            runSpacing: AppSpacing.gapSm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: AppSpacing.searchFieldWidth,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.chat_bubble_outline_rounded, size: AppSpacing.iconMd),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<CommentFilter>(
                      value: filters.comment,
                      isExpanded: true,
                      isDense: true,
                      items: [
                        for (final option in commentOptions)
                          DropdownMenuItem(
                            value: option,
                            child: Text(_commentLabel(option), overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (comment) {
                        if (comment != null) onChanged(filters.copyWith(comment: comment));
                      },
                    ),
                  ),
                ),
              ),
              Wrap(
                spacing: AppSpacing.gapSm,
                children: [
                  for (final (expiry, label) in _expiryOptions)
                    ChoiceChip(
                      label: Text(label),
                      selected: filters.expiry == expiry,
                      onSelected: (_) => onChanged(filters.copyWith(expiry: expiry)),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
