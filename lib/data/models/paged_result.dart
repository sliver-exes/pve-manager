class PagedResult<T> {
  const PagedResult({
    required this.items,
    required this.hasMore,
    this.nextStart,
    this.nextCursor,
  });

  final List<T> items;
  final bool hasMore;
  final int? nextStart;

  /// Cursor to pass as `endcursor` for the next older page (journal paging).
  final String? nextCursor;
}
