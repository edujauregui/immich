import 'dart:async';
import 'dart:math' as math;

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:immich_mobile/domain/models/asset/base_asset.model.dart';
import 'package:immich_mobile/domain/models/timeline.model.dart';
import 'package:immich_mobile/domain/services/timeline.service.dart';
import 'package:immich_mobile/presentation/widgets/asset_viewer/asset_viewer.page.dart';
import 'package:immich_mobile/presentation/widgets/images/thumbnail_tile.widget.dart';
import 'package:immich_mobile/presentation/widgets/timeline/segment.model.dart';
import 'package:immich_mobile/presentation/widgets/timeline/timeline.state.dart';
import 'package:immich_mobile/presentation/widgets/timeline/timeline_drag_region.dart';
import 'package:immich_mobile/providers/asset_viewer/is_motion_video_playing.provider.dart';
import 'package:immich_mobile/providers/haptic_feedback.provider.dart';
import 'package:immich_mobile/providers/infrastructure/current_album.provider.dart';
import 'package:immich_mobile/providers/infrastructure/readonly_mode.provider.dart';
import 'package:immich_mobile/providers/infrastructure/timeline.provider.dart';
import 'package:immich_mobile/providers/timeline/multiselect.provider.dart';
import 'package:immich_mobile/routing/router.dart';
import 'package:immich_mobile/widgets/asset_grid/thumbnail_placeholder.dart';

enum BentoBlockType { heroLeftStackRight, threeColumns, fullBanner, twoColumns }

class BentoBlock {
  final BentoBlockType type;
  final int firstAssetIndex;
  final int assetCount;
  final double startOffset;
  final double height;

  const BentoBlock({
    required this.type,
    required this.firstAssetIndex,
    required this.assetCount,
    required this.startOffset,
    required this.height,
  });

  double get endOffset => startOffset + height;
}

class BentoSegment extends Segment {
  final List<BentoBlock> blocks;
  final double maxWidth;
  final double unitWidth;

  const BentoSegment({
    required super.firstIndex,
    required super.lastIndex,
    required super.startOffset,
    required super.endOffset,
    required super.firstAssetIndex,
    required super.bucket,
    required super.spacing,
    required this.blocks,
    required this.maxWidth,
    required this.unitWidth,
  }) : super(headerExtent: 0.0, header: HeaderType.none);

  @override
  double indexToLayoutOffset(int index) {
    final blockIndex = index - firstIndex;
    if (blockIndex <= 0) {
      return startOffset;
    }
    if (blockIndex >= blocks.length) {
      return endOffset;
    }
    return blocks[blockIndex].startOffset;
  }

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) {
    if (blocks.isEmpty || scrollOffset <= startOffset) {
      return firstIndex;
    }
    int low = 0;
    int high = blocks.length - 1;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (blocks[mid].endOffset + spacing <= scrollOffset) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return firstIndex + low;
  }

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) {
    if (blocks.isEmpty || scrollOffset <= startOffset) {
      return firstIndex;
    }
    int low = 0;
    int high = blocks.length - 1;
    while (low < high) {
      final mid = (low + high + 1) >> 1;
      if (blocks[mid].startOffset < scrollOffset) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return firstIndex + low;
  }

  @override
  int assetIndexForChildIndex(int index) {
    final blockIndex = index - firstIndex;
    if (blockIndex < 0 || blockIndex >= blocks.length) {
      return firstAssetIndex;
    }
    return blocks[blockIndex].firstAssetIndex;
  }

  @override
  Widget builder(BuildContext context, int index) {
    final blockIndex = index - firstIndex;
    if (blockIndex < 0 || blockIndex >= blocks.length) {
      return const SizedBox.shrink();
    }
    return _BentoBlockRow(
      block: blocks[blockIndex],
      maxWidth: maxWidth,
      unitWidth: unitWidth,
      spacing: spacing,
    );
  }
}

class _BentoBlockRow extends ConsumerWidget {
  final BentoBlock block;
  final double maxWidth;
  final double unitWidth;
  final double spacing;

  const _BentoBlockRow({
    required this.block,
    required this.maxWidth,
    required this.unitWidth,
    required this.spacing,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timelineService = ref.watch(timelineServiceProvider);

    if (timelineService.hasRange(block.firstAssetIndex, block.assetCount)) {
      return _buildBlock(context, timelineService.getAssets(block.firstAssetIndex, block.assetCount), timelineService);
    }

    late final assets = timelineService.loadAssets(block.firstAssetIndex, block.assetCount);
    return _DeferredBentoLoader(
      key: ValueKey(block.firstAssetIndex),
      placeholder: _buildPlaceholder,
      builder: (context) => FutureBuilder<List<BaseAsset>>(
        future: assets,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return _buildPlaceholder(context);
          }
          return _buildBlock(context, snapshot.requireData, timelineService);
        },
      ),
    );
  }

  Widget _buildPlaceholder(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: spacing),
      child: _buildLayout(
        context,
        tileBuilder: (localIndex, size) => ThumbnailPlaceholder(width: size.width, height: size.height),
      ),
    );
  }

  Widget _buildBlock(BuildContext context, List<BaseAsset> assets, TimelineService timelineService) {
    return Padding(
      padding: EdgeInsets.only(bottom: spacing),
      child: TimelineDragRegion(
        child: _buildLayout(
          context,
          tileBuilder: (localIndex, size) {
            if (localIndex >= assets.length) {
              return SizedBox(width: size.width, height: size.height);
            }
            final asset = assets[localIndex];
            final assetIndex = block.firstAssetIndex + localIndex;
            return TimelineAssetIndexWrapper(
              assetIndex: assetIndex,
              segmentIndex: 0,
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: _BentoAssetTile(
                  key: ValueKey(Object.hash(asset.heroTag, assetIndex, timelineService.hashCode)),
                  asset: asset,
                  assetIndex: assetIndex,
                  size: size,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildLayout(BuildContext context, {required Widget Function(int localIndex, Size size) tileBuilder}) {
    return switch (block.type) {
      BentoBlockType.heroLeftStackRight => () {
        final heroSize = Size(unitWidth * 2 + spacing, block.height);
        final sideSize = Size(unitWidth, unitWidth);
        return SizedBox(
          width: maxWidth,
          height: block.height,
          child: Row(
            children: [
              tileBuilder(0, heroSize),
              SizedBox(width: spacing),
              Column(
                children: [
                  tileBuilder(1, sideSize),
                  SizedBox(height: spacing),
                  tileBuilder(2, sideSize),
                ],
              ),
            ],
          ),
        );
      }(),
      BentoBlockType.threeColumns => () {
        final cellSize = Size(unitWidth, block.height);
        return SizedBox(
          width: maxWidth,
          height: block.height,
          child: Row(
            children: [
              tileBuilder(0, cellSize),
              SizedBox(width: spacing),
              tileBuilder(1, cellSize),
              SizedBox(width: spacing),
              tileBuilder(2, cellSize),
            ],
          ),
        );
      }(),
      BentoBlockType.twoColumns => () {
        final cellWidth = (maxWidth - spacing) / 2;
        final cellSize = Size(cellWidth, block.height);
        return SizedBox(
          width: maxWidth,
          height: block.height,
          child: Row(
            children: [
              tileBuilder(0, cellSize),
              SizedBox(width: spacing),
              tileBuilder(1, cellSize),
            ],
          ),
        );
      }(),
      BentoBlockType.fullBanner => SizedBox(
        width: maxWidth,
        height: block.height,
        child: tileBuilder(0, Size(maxWidth, block.height)),
      ),
    };
  }
}

class _DeferredBentoLoader extends ConsumerStatefulWidget {
  final WidgetBuilder placeholder;
  final WidgetBuilder builder;

  const _DeferredBentoLoader({super.key, required this.placeholder, required this.builder});

  @override
  ConsumerState<_DeferredBentoLoader> createState() => _DeferredBentoLoaderState();
}

class _DeferredBentoLoaderState extends ConsumerState<_DeferredBentoLoader> {
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    if (!_isLoading && ref.watch(timelineStateProvider.select((state) => state.recommendDeferredLoading))) {
      return widget.placeholder(context);
    }

    _isLoading = true;
    return widget.builder(context);
  }
}

class _BentoAssetTile extends ConsumerWidget {
  final BaseAsset asset;
  final int assetIndex;
  final Size size;

  const _BentoAssetTile({super.key, required this.asset, required this.assetIndex, required this.size});

  Future<void> _handleOnTap(
    BuildContext ctx,
    WidgetRef ref,
    int assetIndex,
    BaseAsset asset,
    int? heroOffset,
    Size remoteSize,
  ) async {
    final multiSelectState = ref.read(multiSelectProvider);

    if (multiSelectState.forceEnable || multiSelectState.isEnabled) {
      ref.read(multiSelectProvider.notifier).toggleAssetSelection(asset);
    } else {
      await ref.read(timelineServiceProvider).loadAssets(assetIndex, 1);
      if (!ctx.mounted) {
        return;
      }

      ref.read(isPlayingMotionVideoProvider.notifier).playing = false;
      AssetViewer.setAsset(ref, asset, thumbnailSize: remoteSize);
      unawaited(
        ctx.pushRoute(
          AssetViewerRoute(
            initialIndex: assetIndex,
            timelineService: ref.read(timelineServiceProvider),
            heroOffset: heroOffset,
            currentAlbum: ref.read(currentRemoteAlbumProvider),
          ),
        ),
      );
    }
  }

  void _handleOnLongPress(WidgetRef ref, BaseAsset asset) {
    final multiSelectState = ref.read(multiSelectProvider);
    if (multiSelectState.isEnabled || multiSelectState.forceEnable) {
      return;
    }

    ref.read(hapticFeedbackProvider.notifier).heavyImpact();
    ref.read(multiSelectProvider.notifier).toggleAssetSelection(asset);
  }

  bool _getLockSelectionStatus(WidgetRef ref) {
    final lockSelectionAssets = ref.read(multiSelectProvider.select((state) => state.lockedSelectionAssets));
    if (lockSelectionAssets.isEmpty) {
      return false;
    }
    return lockSelectionAssets.any((a) => a == asset);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remoteSize = size * MediaQuery.devicePixelRatioOf(context);
    final localSize = Size(math.min(remoteSize.width, 900), math.min(remoteSize.height, 900));
    final heroOffset = TabsRouterScope.of(context)?.controller.activeIndex ?? 0;
    final lockSelection = _getLockSelectionStatus(ref);
    final showStorageIndicator = ref.watch(timelineArgsProvider.select((args) => args.showStorageIndicator));
    final isReadonlyModeEnabled = ref.watch(readonlyModeProvider);
    final showStackIndicator = ref.watch(timelineServiceProvider).origin != TimelineOrigin.trash;

    return RepaintBoundary(
      child: GestureDetector(
        onTap: () => lockSelection ? null : _handleOnTap(context, ref, assetIndex, asset, heroOffset, remoteSize),
        onLongPress: () => lockSelection || isReadonlyModeEnabled ? null : _handleOnLongPress(ref, asset),
        child: ThumbnailTile(
          asset,
          size: localSize,
          remoteSize: remoteSize,
          lockSelection: lockSelection,
          showStorageIndicator: showStorageIndicator,
          showStackIndicator: showStackIndicator,
          heroOffset: heroOffset,
        ),
      ),
    );
  }
}
