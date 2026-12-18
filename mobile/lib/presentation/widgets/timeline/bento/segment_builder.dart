import 'dart:math' as math;

import 'package:immich_mobile/domain/models/timeline.model.dart';
import 'package:immich_mobile/presentation/widgets/timeline/bento/segment.model.dart';
import 'package:immich_mobile/presentation/widgets/timeline/constants.dart';
import 'package:immich_mobile/presentation/widgets/timeline/segment.model.dart';

class BentoSegmentBuilder {
  final List<Bucket> buckets;
  final double maxWidth;
  final double spacing;

  const BentoSegmentBuilder({
    required this.buckets,
    required this.maxWidth,
    this.spacing = kTimelineSpacing,
  });

  static const _cycle = [
    BentoBlockType.heroLeftStackRight,
    BentoBlockType.threeColumns,
    BentoBlockType.fullBanner,
    BentoBlockType.threeColumns,
  ];

  List<Segment> generate() {
    final totalAssets = buckets.fold<int>(0, (sum, bucket) => sum + bucket.assetCount);
    if (totalAssets == 0 || maxWidth <= 0) {
      return const [];
    }

    final unitWidth = math.max(1.0, (maxWidth - spacing * 2) / 3);
    final allBlocks = <BentoBlock>[];

    int assetCursor = 0;
    double offsetCursor = 0.0;
    int cycleIndex = 0;

    while (assetCursor < totalAssets) {
      final remaining = totalAssets - assetCursor;
      final desiredType = _cycle[cycleIndex % _cycle.length];
      cycleIndex++;

      final BentoBlockType blockType;
      final int assetCount;
      final double height;

      switch (desiredType) {
        case BentoBlockType.heroLeftStackRight:
          if (remaining >= 3) {
            blockType = BentoBlockType.heroLeftStackRight;
            assetCount = 3;
            height = unitWidth * 2 + spacing;
          } else if (remaining == 2) {
            blockType = BentoBlockType.twoColumns;
            assetCount = 2;
            height = unitWidth * 1.25;
          } else {
            blockType = BentoBlockType.fullBanner;
            assetCount = 1;
            height = unitWidth * 1.45;
          }
        case BentoBlockType.threeColumns:
          if (remaining >= 3) {
            blockType = BentoBlockType.threeColumns;
            assetCount = 3;
            height = unitWidth;
          } else if (remaining == 2) {
            blockType = BentoBlockType.twoColumns;
            assetCount = 2;
            height = unitWidth * 1.25;
          } else {
            blockType = BentoBlockType.fullBanner;
            assetCount = 1;
            height = unitWidth * 1.45;
          }
        case BentoBlockType.fullBanner:
          blockType = BentoBlockType.fullBanner;
          assetCount = 1;
          height = unitWidth * 1.45;
        case BentoBlockType.twoColumns:
          blockType = BentoBlockType.twoColumns;
          assetCount = math.min(2, remaining);
          height = unitWidth * 1.25;
      }

      allBlocks.add(
        BentoBlock(
          type: blockType,
          firstAssetIndex: assetCursor,
          assetCount: assetCount,
          startOffset: offsetCursor,
          height: height,
        ),
      );

      assetCursor += assetCount;
      offsetCursor += height + spacing;
    }

    // Group continuous blocks into Segments by the Bucket owning each block's firstAssetIndex
    // so TimelineDateIsland and Scrubber still receive accurate TimeBucket dates with zero gaps.
    final segments = <Segment>[];
    int blockCursor = 0;
    int bucketStartAsset = 0;

    for (final bucket in buckets) {
      final bucketEndAsset = bucketStartAsset + bucket.assetCount;
      final segmentBlocks = <BentoBlock>[];

      while (blockCursor < allBlocks.length && allBlocks[blockCursor].firstAssetIndex < bucketEndAsset) {
        segmentBlocks.add(allBlocks[blockCursor]);
        blockCursor++;
      }

      if (segmentBlocks.isNotEmpty) {
        final firstIndex = blockCursor - segmentBlocks.length;
        final lastIndex = blockCursor - 1;
        segments.add(
          BentoSegment(
            firstIndex: firstIndex,
            lastIndex: lastIndex,
            startOffset: segmentBlocks.first.startOffset,
            endOffset: segmentBlocks.last.endOffset + spacing,
            firstAssetIndex: segmentBlocks.first.firstAssetIndex,
            bucket: bucket,
            spacing: spacing,
            blocks: segmentBlocks,
            maxWidth: maxWidth,
            unitWidth: unitWidth,
          ),
        );
      }

      bucketStartAsset = bucketEndAsset;
    }

    return segments;
  }
}
