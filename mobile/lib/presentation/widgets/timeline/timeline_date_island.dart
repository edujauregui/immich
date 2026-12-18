import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/domain/models/timeline.model.dart';
import 'package:immich_mobile/extensions/build_context_extensions.dart';
import 'package:immich_mobile/extensions/datetime_extensions.dart';
import 'package:immich_mobile/presentation/widgets/timeline/segment.model.dart';
import 'package:immich_mobile/providers/infrastructure/timeline.provider.dart';
import 'package:immich_mobile/utils/datetime_helpers.dart';
import 'package:intl/intl.dart';

class TimelineDateIsland extends ConsumerStatefulWidget {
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
  ConsumerState<TimelineDateIsland> createState() => _TimelineDateIslandState();
}

class _TimelineDateIslandState extends ConsumerState<TimelineDateIsland> {
  static const double _progressiveBlurHeight = 48.0;
  static const double _islandSpacing = 12.0;

  bool _isVisible = false;
  DateTime? _currentDate;
  double _lastOffset = 0.0;
  double _appBarBottom = 0.0;
  bool _initializedAppBarBottom = false;
  int? _pendingAssetIndex;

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
        _currentDate = nextDate;
        _appBarBottom = nextAppBarBottom;
      });
    }
  }

  void _updateState({required bool updateAppBar}) {
    final (nextVisible, nextDate, nextAppBarBottom) = _computeState(updateAppBar: updateAppBar);
    _isVisible = nextVisible;
    _currentDate = nextDate;
    _appBarBottom = nextAppBarBottom;
  }

  DateTime? _resolveDateForSegment(Segment segment, double segmentOffset) {
    final timelineService = ref.read(timelineServiceProvider);
    final childIndex = segment.getMinChildIndexForScrollOffset(segmentOffset);
    final assetIndex = segment.assetIndexForChildIndex(childIndex);

    if (timelineService.hasRange(assetIndex, 1)) {
      _pendingAssetIndex = null;
      final asset = timelineService.getAssets(assetIndex, 1).firstOrNull;
      if (asset != null) {
        return asset.createdAt.toLocal();
      }
    } else if (_pendingAssetIndex != assetIndex) {
      _pendingAssetIndex = assetIndex;
      unawaited(
        timelineService.loadAssets(assetIndex, 1).then((assets) {
          if (!mounted || _pendingAssetIndex != assetIndex) {
            return;
          }
          _pendingAssetIndex = null;
          final loadedDate = assets.firstOrNull?.createdAt.toLocal();
          if (loadedDate != null && loadedDate != _currentDate) {
            setState(() {
              _currentDate = loadedDate;
            });
          }
        }),
      );
    }

    final bucket = segment.bucket;
    return bucket is TimeBucket ? bucket.date : _currentDate;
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
    final segment = widget.segments.findByOffset(segmentOffset) ?? widget.segments.firstOrNull;
    final date = segment != null ? _resolveDateForSegment(segment, segmentOffset) : null;

    return (isVisible && date != null, date, nextAppBarBottom);
  }

  String _formatDate(DateTime date) {
    final locale = resolvedDateTimeLocale();
    final isCurrentYear = date.year == DateTime.now().year;
    final pattern = isCurrentYear ? 'E, MMM d' : 'E, MMM d, y';
    return DateFormat(pattern, locale).format(date);
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = context.padding.top;
    final isDark = context.isDarkTheme;
    final surfaceColor = isDark ? context.colorScheme.surfaceContainerHigh : context.colorScheme.surface;
    final blurTint = Colors.black;
    // final blurTint = context.colorScheme.surface;
    final show = _isVisible && _currentDate != null;
    final showBlur = show && (!widget.hasAppBar || _appBarBottom <= 0.0);

    final blurTop = _appBarBottom;
    final blurHeight = math.max(0.0, _progressiveBlurHeight - _appBarBottom);
    final islandTop = math.max(topPadding + _islandSpacing, _appBarBottom + _islandSpacing);

    return Stack(
      children: [
        Positioned(
          top: blurTop,
          left: 0,
          right: 0,
          height: blurHeight,
          child: IgnorePointer(
            child: showBlur && blurHeight > 0
                ? Stack(
                    fit: StackFit.expand,
                    children: [
                      for (var i = 8; i >= 1; i--)
                        FractionallySizedBox(
                          alignment: Alignment.topCenter,
                          heightFactor: i / 8,
                          child: ClipRect(
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 0.9 + (8 - i) * 0.22, sigmaY: 0.9 + (8 - i) * 0.22),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.5, 1.0],
                            colors: [
                              blurTint.withValues(alpha: 0.45),
                              blurTint.withValues(alpha: 0.15),
                              blurTint.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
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
                  child: _currentDate == null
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
                            _formatDate(_currentDate!),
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
    );
  }
}
