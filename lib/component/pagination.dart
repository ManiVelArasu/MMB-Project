import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mmb_app/utils/theme/app.colors.dart';

/// [page] 1-la start aagum. Fail aana exception throw pannunga.
typedef PageFetcher<T> = Future<List<T>> Function(int page, int limit);

/// API-ku page / limit anuppaama, app-laye pagination.
/// Page 1 appo full list edukkum; adutha pages andha list-lerundhu varum.
PageFetcher<T> localPageFetcher<T>(Future<List<T>> Function() loadAll) {
  var all = <T>[];

  return (page, limit) async {
    if (page == 1) all = List<T>.of(await loadAll());
    return all.skip((page - 1) * limit).take(limit).toList();
  };
}

/// Endha list-kum use pannalaam.
class PaginationController<T> extends ChangeNotifier {
  PaginationController({
    required this.fetcher,
    required this.idOf,
    this.limit = 15,
    this.loadMoreDelay = const Duration(milliseconds: 800),
  });

  /// Adutha page-ku munnadi loader evlo neram theriyanum.
  final Duration loadMoreDelay;

  final PageFetcher<T> fetcher;

  /// Duplicate items-ah thavirkka.
  final Object? Function(T item) idOf;
  final int limit;

  final List<T> _items = [];
  List<T> get items => List.unmodifiable(_items);

  bool _isInitialLoading = false;
  bool get isInitialLoading => _isInitialLoading;

  bool _isLoadingMore = false;
  bool get isLoadingMore => _isLoadingMore;

  bool _hasMore = true;
  bool get hasMore => _hasMore;

  Object? _error;
  Object? get error => _error;

  int _page = 0;
  int _generation = 0; // pazhaya response-ah ignore panna
  bool _isReloading = false;
  bool _disposed = false;

  /// Page 1-lerundhu fresh-aa load. silent: true -> list screen-laye irukkum.
  Future<void> refresh({bool silent = false}) =>
      _load(pages: 1, silent: silent);

  /// Idhuvarai load aana ella pages-ayum background-la thirumba edukkum.
  /// Edit / delete aprom use pannunga.
  Future<void> reload() => _load(pages: math.max(1, _page), silent: true);

  Future<void> loadMore() async {
    if (_isReloading || _isLoadingMore || !_hasMore || _error != null) return;

    final generation = _generation;
    _isLoadingMore = true;
    _notify();

    try {
      final batch = await fetcher(_page + 1, limit);
      // Local data udane varum; loader theriya konjam wait
      if (batch.isNotEmpty) await Future<void>.delayed(loadMoreDelay);
      if (generation != _generation) return;
      // Pudhu item onnum illa na, list mudinjiduchu
      _hasMore = _addUnique(_items, batch) > 0;
      _page++;
      debugPrint('📄 Page $_page loaded, showing ${_items.length} items');
    } catch (e) {
      if (generation != _generation) return;
      _error = e;
      debugPrint('Pagination error: $e');
    }

    _isLoadingMore = false;
    _notify();
  }

  Future<void> retry() {
    if (_page == 0) return refresh();
    _error = null;
    return loadMore();
  }

  void removeWhere(bool Function(T item) test) {
    _items.removeWhere(test);
    _notify();
  }

  Future<void> _load({required int pages, required bool silent}) async {
    if (_disposed) return;

    final generation = ++_generation;
    _isReloading = true;
    _isLoadingMore = false;
    _isInitialLoading = !silent;
    _error = null;
    if (!silent) {
      _items.clear();
      _page = 0;
      _hasMore = true;
    }
    _notify();

    try {
      final fresh = <T>[];
      var loaded = 0;
      var more = true;

      while (loaded < pages && more) {
        final batch = await fetcher(loaded + 1, limit);
        if (generation != _generation) return;
        more = _addUnique(fresh, batch) > 0;
        loaded++;
      }

      _items
        ..clear()
        ..addAll(fresh);
      _page = loaded;
      _hasMore = more;
      debugPrint('📄 First load, showing ${_items.length} items');
    } catch (e) {
      if (generation != _generation) return;
      _error = e;
      debugPrint('Pagination error: $e');
    }

    _isReloading = false;
    _isInitialLoading = false;
    _notify();
  }

  int _addUnique(List<T> target, List<T> batch) {
    final ids = target.map(idOf).whereType<Object>().toSet();
    var added = 0;
    for (final item in batch) {
      final id = idOf(item);
      if (id != null && !ids.add(id)) continue;
      target.add(item);
      added++;
    }
    return added;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

/// Common paginated scroll view: grid, list, edhu venaalum.
class PaginatedView<T> extends StatefulWidget {
  const PaginatedView({
    super.key,
    required this.controller,
    required this.sliverBuilder,
    required this.loading,
    required this.empty,
    this.headerSlivers = const [],
    this.itemsTitle,
    this.padding = const EdgeInsets.all(16),
  });

  final PaginationController<T> controller;

  /// SliverGrid / SliverList return pannunga.
  final Widget Function(BuildContext context, List<T> items) sliverBuilder;

  /// First load-la kaattura widget (shimmer).
  final Widget loading;
  final Widget empty;

  /// Paginated items-ku mela varra vera content.
  final List<Widget> headerSlivers;

  /// Items irundha mattum kaattura title.
  final Widget? itemsTitle;
  final EdgeInsets padding;

  @override
  State<PaginatedView<T>> createState() => _PaginatedViewState<T>();
}

class _PaginatedViewState<T> extends State<PaginatedView<T>> {
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_checkEnd);
    widget.controller.addListener(_checkAfterBuild);
    _checkAfterBuild();
  }

  @override
  void didUpdateWidget(covariant PaginatedView<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_checkAfterBuild);
      widget.controller.addListener(_checkAfterBuild);
      _checkAfterBuild();
    }
  }

  /// First page screen-ah fill pannalana, scroll illaama next page varanum.
  void _checkAfterBuild() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkEnd());
  }

  void _checkEnd() {
    if (!mounted || !_scroll.hasClients) return;
    // Bottom loader kannuku therinja aprom dhaan next page
    if (_scroll.position.extentAfter < 40) widget.controller.loadMore();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_checkAfterBuild);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final items = c.items;
        final hasHeader = widget.headerSlivers.isNotEmpty;

        if (c.isInitialLoading) return widget.loading;

        final Widget body;
        if (items.isEmpty && !hasHeader) {
          body = SliverFillRemaining(
            child: c.error != null
                ? Center(child: _retryButton())
                : widget.empty,
          );
        } else {
          body = SliverPadding(
            padding: widget.padding,
            sliver: SliverMainAxisGroup(
              slivers: [
                ...widget.headerSlivers,
                if (items.isNotEmpty) ...[
                  if (widget.itemsTitle != null)
                    SliverToBoxAdapter(child: widget.itemsTitle),
                  widget.sliverBuilder(context, items),
                ],
                SliverToBoxAdapter(child: _footer()),
              ],
            ),
          );
        }

        return RefreshIndicator(
          color: AppColors.appRed,
          onRefresh: () => c.refresh(silent: true),
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [body],
          ),
        );
      },
    );
  }

  Widget _footer() {
    final c = widget.controller;
    if (c.error != null) return Center(child: _retryButton());
    // Innum items irukkura varai bottom-la loader
    if (c.hasMore && c.items.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: CircularProgressIndicator(color: AppColors.appRed),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _retryButton() {
    return TextButton.icon(
      onPressed: widget.controller.retry,
      icon: Icon(Icons.refresh, color: AppColors.appRed),
      label: Text('Retry', style: TextStyle(color: AppColors.appRed)),
    );
  }
}