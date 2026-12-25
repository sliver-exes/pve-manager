class PagedResult<T> {
  const PagedResult({
    required this.items,
    required this.hasMore,
    this.nextStart,
    this.nextLimit,
  });

  final List<T> items;
  final bool hasMore;
  final int? nextStart;

  /// Page size to request at [nextStart]; the last page can be shorter.
  final int? nextLimit;
}
