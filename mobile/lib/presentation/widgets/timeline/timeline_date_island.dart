import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:immich_mobile/domain/models/timeline.model.dart';
import 'package:immich_mobile/extensions/build_context_extensions.dart';
import 'package:immich_mobile/extensions/datetime_extensions.dart';
import 'package:immich_mobile/presentation/widgets/timeline/segment.model.dart';
import 'package:immich_mobile/utils/datetime_helpers.dart';
import 'package:intl/intl.dart';

class TimelineDateIsland extends StatefulWidget {
  const TimelineDateIsland({
    super.key,
    required this.scrollController,
    required this.segments,
    this.hasAppBar = true,
    this.topSliverHeight = 0.0,
  });

  final ScrollController scrollController;
  final List<Segment> segments;
  final bool hasAppBar;
  final double topSliverHeight;

  @override
  State<TimelineDateIsland> createState() => _TimelineDateIslandState();
}

class _TimelineDateIslandState extends State<TimelineDateIsland> {
  static const double _progressiveScrimHeight = 48.0;
  static const double _islandSpacing = 12.0;

  bool _isVisible = false;
  DateTime? _currentDate;
  String? _formattedDate;
  double _lastOffset = 0.0;
  double _appBarBottom = 0.0;
  bool _initializedAppBarBottom = false;
  int _cachedSegmentIndex = 0;

  late final String _locale = resolvedDateTimeLocale();
  late final DateFormat _currentYearFormat = DateFormat('E, MMM d', _locale);
  late final DateFormat _pastYearFormat = DateFormat('E, MMM d, y', _locale);

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedAppBarBottom) {
      _initializedAppBarBottom = true;
      _appBarBottom = widget.hasAppBar ? context.padding.top + kToolbarHeight : 0.0;
      _updateState(updateAppBar: false);
    }
  }

  @override
  void didUpdateWidget(covariant TimelineDateIsland oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_onScroll);
      widget.scrollController.addListener(_onScroll);
      _lastOffset = widget.scrollController.hasClients ? widget.scrollController.offset : 0.0;
    }
    if (oldWidget.segments != widget.segments ||
        oldWidget.hasAppBar != widget.hasAppBar ||
        oldWidget.topSliverHeight != widget.topSliverHeight) {
      _cachedSegmentIndex = 0;
      _updateState(updateAppBar: false);
    }
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    final (nextVisible, nextDate, nextAppBarBottom) = _computeState(updateAppBar: true);
    if (nextVisible != _isVisible || nextDate != _currentDate || nextAppBarBottom != _appBarBottom) {
      setState(() {
        _isVisible = nextVisible;
        if (nextDate != _currentDate) {
          _currentDate = nextDate;
          _formattedDate = nextDate != null ? _formatDate(nextDate) : null;
        }
        _appBarBottom = nextAppBarBottom;
      });
    }
  }

  void _updateState({required bool updateAppBar}) {
    final (nextVisible, nextDate, nextAppBarBottom) = _computeState(updateAppBar: updateAppBar);
    _isVisible = nextVisible;
    if (nextDate != _currentDate) {
      _currentDate = nextDate;
      _formattedDate = nextDate != null ? _formatDate(nextDate) : null;
    }
    _appBarBottom = nextAppBarBottom;
  }

  Segment? _findSegmentByOffset(double offset) {
    final segments = widget.segments;
    if (segments.isEmpty) {
      return null;
    }

    if (_cachedSegmentIndex >= 0 && _cachedSegmentIndex < segments.length) {
      final cached = segments[_cachedSegmentIndex];
      if (cached.isWithinOffset(offset)) {
        return cached;
      }
    }

    if (offset <= segments.first.startOffset) {
      _cachedSegmentIndex = 0;
      return segments.first;
    }
    if (offset >= segments.last.endOffset) {
      _cachedSegmentIndex = segments.length - 1;
      return segments.last;
    }

    int low = 0;
    int high = segments.length - 1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final segment = segments[mid];
      if (offset < segment.startOffset) {
        high = mid - 1;
      } else if (offset > segment.endOffset) {
        low = mid + 1;
      } else {
        _cachedSegmentIndex = mid;
        return segment;
      }
    }

    final fallback = low.clamp(0, segments.length - 1);
    _cachedSegmentIndex = fallback;
    return segments[fallback];
  }

  (bool, DateTime?, double) _computeState({required bool updateAppBar}) {
    final maxAppBarExtent = widget.hasAppBar ? context.padding.top + kToolbarHeight : 0.0;
    if (!widget.scrollController.hasClients || widget.segments.isEmpty) {
      return (false, null, maxAppBarExtent);
    }

    final offset = widget.scrollController.offset;
    double nextAppBarBottom = _appBarBottom;

    if (updateAppBar) {
      final delta = offset - _lastOffset;
      _lastOffset = offset;
      if (!widget.hasAppBar) {
        nextAppBarBottom = 0.0;
      } else if (offset <= 0) {
        nextAppBarBottom = maxAppBarExtent;
      } else if (offset <= maxAppBarExtent && delta > 0) {
        nextAppBarBottom = math.max(0.0, maxAppBarExtent - offset);
      } else {
        nextAppBarBottom = (_appBarBottom - delta).clamp(0.0, maxAppBarExtent);
      }
    }

    final visibilityThreshold = widget.hasAppBar ? kToolbarHeight : 16.0;
    final isVisible = offset > visibilityThreshold;

    final headerOffset = (widget.hasAppBar ? kToolbarHeight : 0.0) + widget.topSliverHeight;
    final segmentOffset = math.max(0.0, offset - headerOffset);
    final segment = _findSegmentByOffset(segmentOffset);
    final bucket = segment?.bucket;
    final date = bucket is TimeBucket ? bucket.date : null;

    return (isVisible && date != null, date, nextAppBarBottom);
  }

  String _formatDate(DateTime date) {
    final isCurrentYear = date.year == DateTime.now().year;
    return (isCurrentYear ? _currentYearFormat : _pastYearFormat).format(date);
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = context.padding.top;
    final isDark = context.isDarkTheme;
    final surfaceColor = isDark ? context.colorScheme.surfaceContainerHigh : context.colorScheme.surface;
    final scrimTint = Colors.black;
    // final scrimTint = context.colorScheme.surface;
    final show = _isVisible && _formattedDate != null;
    final showScrim = show && (!widget.hasAppBar || _appBarBottom <= 0.0);

    final scrimTop = _appBarBottom;
    final islandTop = math.max(topPadding + _islandSpacing, _appBarBottom + _islandSpacing);

    return RepaintBoundary(
      child: Stack(
        children: [
          Positioned(
            top: scrimTop,
            left: 0,
            right: 0,
            height: _progressiveScrimHeight,
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                opacity: showScrim ? 1.0 : 0.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        scrimTint.withValues(alpha: 0.78),
                        scrimTint.withValues(alpha: 0.42),
                        scrimTint.withValues(alpha: 0.0),
                      ],
                      stops: const [0.0, 0.55, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: islandTop,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                opacity: show ? 1.0 : 0.0,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  offset: show ? Offset.zero : const Offset(0, -0.35),
                  child: Center(
                    child: _formattedDate == null
                        ? const SizedBox.shrink()
                        : Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: surfaceColor,
                              borderRadius: BorderRadius.circular(100),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Text(
                              _formattedDate!,
                              style: context.textTheme.labelLarge?.copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: context.colorScheme.onSurface,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
