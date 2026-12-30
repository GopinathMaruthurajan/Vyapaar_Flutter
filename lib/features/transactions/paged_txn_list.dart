import 'package:flutter/material.dart' hide Page;

import '../../core/network/api_result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/feedback.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/common.dart';
import 'txn_widgets.dart';

class PagedTxnList<T> extends StatefulWidget {
  const PagedTxnList({
    super.key,
    required this.query,
    required this.loadPage,
    required this.dateOf,
    required this.tileOf,
    this.header,
    this.onRefresh,
    this.dateHeaders = true,
    this.onTotal,
  });

  final ValueChanged<int>? onTotal;

  final bool dateHeaders;

  final Object query;

  final Future<ApiResult<Page<T>>> Function(int page) loadPage;

  final DateTime? Function(T) dateOf;
  final Widget Function(T) tileOf;

  final Widget? header;
  final Future<void> Function()? onRefresh;

  @override
  State<PagedTxnList<T>> createState() => _PagedTxnListState<T>();
}

class _PagedTxnListState<T> extends State<PagedTxnList<T>> {
  final _scroll = ScrollController();
  final _items = <T>[];
  int _page = 1;
  bool _last = false;
  bool _loading = false;
  int _generation = 0; // drops responses from superseded queries

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 300) _loadMore();
    });
    _reload();
  }

  @override
  void didUpdateWidget(covariant PagedTxnList<T> old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _reload();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    _generation++;
    setState(() {
      _items.clear();
      _page = 1;
      _last = false;
      _loading = false;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || _last) return;
    final gen = _generation;
    setState(() => _loading = true);
    final r = await widget.loadPage(_page);
    if (!mounted || gen != _generation) return;
    setState(() {
      _loading = false;
      switch (r) {
        case ApiSuccess(:final data):
          // Server sort is per page; keep newest first within what we have.
          final rows = [...data.content]
            ..sort((a, b) {
              final da = widget.dateOf(a), db = widget.dateOf(b);
              if (da == null) return 1;
              if (db == null) return -1;
              return db.compareTo(da);
            });
          _items.addAll(rows);
          if (_page == 1) widget.onTotal?.call(data.totalElements);
          _last = data.last || data.content.isEmpty;
          _page++;
        case ApiFailure(:final message, :final isUnauthorized):
          _last = true;
          if (!isUnauthorized) AppToast.error(message);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[?widget.header];
    String? lastLabel;
    for (final item in _items) {
      final at = widget.dateOf(item);
      final label = at == null ? '' : dateHeaderLabel(toIst(at));
      if (widget.dateHeaders && label != lastLabel) {
        children.add(DateHeader(label));
        lastLabel = label;
      }
      children
        ..add(widget.tileOf(item))
        ..add(const Divider(height: 1, color: AppColors.brightGray));
    }
    if (_loading) {
      children.add(
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator(color: AppColors.appThemeDark)),
        ),
      );
    } else if (_items.isEmpty) {
      children.add(const NoRecords());
    }

    return RefreshIndicator(
      color: AppColors.appThemeDark,
      onRefresh: () async {
        await Future.wait([_reload(), ?widget.onRefresh?.call()]);
      },
      child: ListView(controller: _scroll, physics: const AlwaysScrollableScrollPhysics(), children: children),
    );
  }
}
