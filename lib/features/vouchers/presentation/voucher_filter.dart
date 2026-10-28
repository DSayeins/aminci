import 'package:equatable/equatable.dart';

import 'package:aminci/core/models/voucher.dart';

sealed class CommentFilter extends Equatable {
  const CommentFilter();

  @override
  List<Object?> get props => [];
}

final class AllComments extends CommentFilter {
  const AllComments();
}

final class NoComment extends CommentFilter {
  const NoComment();
}

final class NamedComment extends CommentFilter {
  final String comment;

  const NamedComment(this.comment);

  @override
  List<Object?> get props => [comment];
}

enum ExpiryFilter { all, past, none }

class VoucherFilters extends Equatable {
  final VoucherStatus? status;
  final String query;
  final CommentFilter comment;
  final ExpiryFilter expiry;

  const VoucherFilters({
    this.status,
    this.query = '',
    this.comment = const AllComments(),
    this.expiry = ExpiryFilter.all,
  });

  /// [status] est passé sous forme de fonction pour pouvoir le remettre à
  /// `null` (= tous les statuts).
  VoucherFilters copyWith({
    VoucherStatus? Function()? status,
    String? query,
    CommentFilter? comment,
    ExpiryFilter? expiry,
  }) {
    return VoucherFilters(
      status: status != null ? status() : this.status,
      query: query ?? this.query,
      comment: comment ?? this.comment,
      expiry: expiry ?? this.expiry,
    );
  }

  @override
  List<Object?> get props => [status, query, comment, expiry];
}

String? _commentOf(Voucher v) {
  final comment = v.comment;
  return comment == null || comment.isEmpty ? null : comment;
}

List<Voucher> applyVoucherFilters(List<Voucher> vouchers, VoucherFilters filters, {required DateTime now}) {
  final query = filters.query.toLowerCase();
  return vouchers.where((v) {
    if (filters.status != null && v.status != filters.status) return false;
    if (query.isNotEmpty && !v.code.toLowerCase().contains(query)) return false;

    final matchesComment = switch (filters.comment) {
      AllComments() => true,
      NoComment() => _commentOf(v) == null,
      NamedComment(:final comment) => _commentOf(v) == comment,
    };
    if (!matchesComment) return false;

    return switch (filters.expiry) {
      ExpiryFilter.all => true,
      ExpiryFilter.past => v.isPastExpiry(now),
      ExpiryFilter.none => v.expiresAt == null,
    };
  }).toList();
}

/// Choix proposés : Tous, les commentaires distincts (triés), puis Sans
/// commentaire s'il y en a. Le commentaire [selected] reste proposé même sans
/// voucher, pour que le filtre actif ne disparaisse pas après une suppression.
List<CommentFilter> commentFilterOptions(List<Voucher> vouchers, CommentFilter selected) {
  final comments = {
    for (final v in vouchers)
      if (_commentOf(v) != null) _commentOf(v)!,
    if (selected is NamedComment) selected.comment,
  }.toList()
    ..sort();
  final hasNoComment = vouchers.any((v) => _commentOf(v) == null);

  return [
    const AllComments(),
    for (final comment in comments) NamedComment(comment),
    if (hasNoComment) const NoComment(),
  ];
}
