import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:immich_mobile/constants/constants.dart';
import 'package:immich_mobile/domain/models/events.model.dart';
import 'package:immich_mobile/domain/utils/event_stream.dart';
import 'package:immich_mobile/extensions/build_context_extensions.dart';

class FloatingNavBar extends StatefulWidget {
  const FloatingNavBar({
    super.key,
    required this.tabsRouter,
    required this.destinations,
    required this.onDestinationSelected,
  });

  final TabsRouter tabsRouter;
  final List<NavigationDestination> destinations;
  final ValueChanged<int> onDestinationSelected;

  @override
  State<FloatingNavBar> createState() => _FloatingNavBarState();
}

class _FloatingNavBarState extends State<FloatingNavBar> {
  static const _mainTabIndices = [kPhotoTabIndex, kAlbumTabIndex, kLibraryTabIndex];
  static const _barHeight = 56.0;

  bool hideNavigationBar = false;
  StreamSubscription? _eventSubscription;

  @override
  void initState() {
    super.initState();
    _eventSubscription = EventStream.shared.listen<MultiSelectToggleEvent>(_onEvent);
  }

  void _onEvent(MultiSelectToggleEvent event) {
    setState(() {
      hideNavigationBar = event.isEnabled;
    });
  }

  @override
  void dispose() {
    unawaited(_eventSubscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isScreenLandscape = context.orientation == Orientation.landscape;

    if (isScreenLandscape || hideNavigationBar) {
      return const SizedBox.shrink();
    }

    final activeIndex = widget.tabsRouter.activeIndex;
    final selectedMainSlot = _mainTabIndices.indexOf(activeIndex);
    final hasSelectedMainTab = selectedMainSlot != -1;
    final isDark = context.isDarkTheme;
    final barColor = isDark ? context.colorScheme.surfaceContainerHigh : context.colorScheme.surface;
    final selectedPillColor = isDark
        ? context.colorScheme.surfaceContainerHighest
        : context.colorScheme.surfaceContainerHighest.withValues(alpha: 0.75);
    final shadow = [
      BoxShadow(
        color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.10),
        blurRadius: 14,
        offset: const Offset(0, 4),
      ),
    ];

    final searchDestination = widget.destinations[kSearchTabIndex];
    final isSearchSelected = activeIndex == kSearchTabIndex;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: Container(
                height: _barHeight,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: barColor, borderRadius: BorderRadius.circular(100), boxShadow: shadow),
                child: Stack(
                  children: [
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      opacity: hasSelectedMainTab ? 1.0 : 0.0,
                      child: AnimatedAlign(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment(
                          hasSelectedMainTab ? -1.0 + (2.0 * selectedMainSlot / (_mainTabIndices.length - 1)) : 0.0,
                          0.0,
                        ),
                        child: FractionallySizedBox(
                          widthFactor: 1 / _mainTabIndices.length,
                          heightFactor: 1.0,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: selectedPillColor,
                              borderRadius: BorderRadius.circular(100),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (final index in _mainTabIndices)
                          Expanded(
                            child: _MainNavItem(
                              destination: widget.destinations[index],
                              isSelected: activeIndex == index,
                              onTap: () => widget.onDestinationSelected(index),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: _barHeight,
              height: _barHeight,
              decoration: BoxDecoration(
                color: isSearchSelected ? selectedPillColor : barColor,
                shape: BoxShape.circle,
                boxShadow: shadow,
              ),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: searchDestination.enabled ? () => widget.onDestinationSelected(kSearchTabIndex) : null,
                  child: Center(
                    child: Opacity(
                      opacity: searchDestination.enabled ? 1.0 : 0.38,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: KeyedSubtree(
                          key: ValueKey(isSearchSelected),
                          child: isSearchSelected
                              ? (searchDestination.selectedIcon ?? searchDestination.icon)
                              : searchDestination.icon,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MainNavItem extends StatelessWidget {
  const _MainNavItem({required this.destination, required this.isSelected, required this.onTap});

  final NavigationDestination destination;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textStyle = context.textTheme.labelLarge?.copyWith(
      fontSize: 14,
      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
      color: destination.enabled
          ? context.colorScheme.onSurface
          : context.colorScheme.onSurface.withValues(alpha: 0.38),
    );

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(100),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(100),
        onTap: destination.enabled ? onTap : null,
        child: SizedBox(
          height: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      opacity: isSelected ? 1.0 : 0.0,
                      child: isSelected
                          ? Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: IconTheme.merge(
                                data: const IconThemeData(size: 20),
                                child: destination.selectedIcon ?? destination.icon,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                  Flexible(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      style: textStyle ?? const TextStyle(fontSize: 14),
                      child: Text(destination.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
