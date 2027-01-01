import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/app_settings.dart';
import '../providers/app_providers.dart';
import '../providers/settings_provider.dart';

class Sidebar extends ConsumerWidget {
  final int selectedIndex;
  final ValueChanged<int> onItemSelected;
  final VoidCallback onHelpTap;
  final VoidCallback onAddTap;

  const Sidebar({
    super.key,
    required this.selectedIndex,
    required this.onItemSelected,
    required this.onHelpTap,
    required this.onAddTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final appMode = ref.watch(appModeProvider);
    final combined = appMode == AppMode.combined;

    final items = <_NavItemData>[];

    if (combined) {
      items.add(
        _NavItemData(
          Icons.dashboard_rounded,
          'Dashboards',
          0,
          section: 'Overview',
        ),
      );
      items.add(_NavItemData(Icons.calendar_month_rounded, 'Calendar', 60));
      items.add(_NavItemData(Icons.insights_rounded, 'Analytics', 80));
      items.add(_NavItemData(Icons.category_rounded, 'Categories', 90));
    } else {
      items.add(_NavItemData(Icons.dashboard_rounded, 'Dashboards', 0));
      items.add(_NavItemData(Icons.calendar_month_rounded, 'Calendar', 60));
    }

    if (appMode == AppMode.projection || combined) {
      items.addAll([
        _NavItemData(
          Icons.timeline_rounded,
          'Projection',
          3,
          section: combined ? 'Plan' : null,
        ),
        _NavItemData(Icons.list_alt_rounded, 'Schedule', 1),
        _NavItemData(Icons.calendar_view_month_rounded, 'Outlook', 6),
      ]);
    }

    if (appMode == AppMode.actuals || combined) {
      final offset = combined ? 4 : 1;
      items.addAll([
        _NavItemData(
          Icons.receipt_long_rounded,
          'Transactions',
          offset + 0,
          section: combined ? 'Actuals' : null,
        ),
        _NavItemData(Icons.account_balance_rounded, 'Accounts', offset + 1),
      ]);
    }

    if (!combined) {
      items.add(_NavItemData(Icons.insights_rounded, 'Analytics', 80));
      items.add(_NavItemData(Icons.category_rounded, 'Categories', 90));
    }

    return Container(
      width: 240,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(right: BorderSide(color: colors.border, width: 1)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.account_balance_wallet_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Timechain',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.25,
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: _ModeSwitchBadge(),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (final item in items) ...[
                  if (item.section != null) _NavSection(label: item.section!),
                  _NavItem(
                    icon: item.icon,
                    label: item.label,
                    isSelected:
                        selectedIndex == item.index ||
                        (appMode != AppMode.actuals &&
                            item.index == 1 &&
                            selectedIndex == 2),
                    onTap: () => onItemSelected(item.index),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            child: Column(
              children: [
                Tooltip(
                  message:
                      '${appMode == AppMode.projection ? 'Add planned item' : 'Add transaction'} (${Platform.isMacOS ? '⌘N' : 'Ctrl+N'})',
                  waitDuration: const Duration(milliseconds: 400),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: onAddTap,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: Text(
                        appMode == AppMode.projection
                            ? 'Add planned item'
                            : 'Add transaction',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Divider(height: 1, color: colors.border),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _FooterChip(
                        tooltip: 'Guide',
                        icon: Icons.help_outline_rounded,
                        selected: selectedIndex == -1,
                        onTap: onHelpTap,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _FooterChip(
                        tooltip: 'Tools',
                        icon: Icons.build_rounded,
                        selected: selectedIndex == 70,
                        onTap: () => onItemSelected(70),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _FooterChip(
                        tooltip: 'Settings',
                        icon: Icons.settings_rounded,
                        selected: selectedIndex == 99,
                        onTap: () => onItemSelected(99),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeSwitchBadge extends ConsumerStatefulWidget {
  const _ModeSwitchBadge();

  @override
  ConsumerState<_ModeSwitchBadge> createState() => _ModeSwitchBadgeState();
}

class _ModeSwitchBadgeState extends ConsumerState<_ModeSwitchBadge> {
  bool _hovered = false;

  static const _options = [
    (AppMode.combined, 'Combined', 'Projection + Actuals together'),
    (AppMode.projection, 'Projection Only', 'Forward-looking budget planning'),
    (AppMode.actuals, 'Actuals Only', 'Track real spending & accounts'),
  ];

  Future<void> _openMenu() async {
    final colors = AppColors.of(context);
    final current = ref.read(appModeProvider);
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final topLeft = box.localToGlobal(
      Offset(0, box.size.height + 4),
      ancestor: overlay,
    );

    final picked = await showMenu<AppMode>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(topLeft.dx, topLeft.dy, box.size.width, 0),
        Offset.zero & overlay.size,
      ),
      constraints: const BoxConstraints(minWidth: 240, maxWidth: 270),
      color: colors.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.border),
      ),
      items: [
        for (final option in _options)
          PopupMenuItem<AppMode>(
            value: option.$1,
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        option.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: option.$1 == current
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: colors.textPrimary,
                        ),
                      ),
                      Text(
                        option.$3,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 18,
                  child: option.$1 == current
                      ? Icon(Icons.check_rounded, size: 18, color: colors.primary)
                      : null,
                ),
              ],
            ),
          ),
      ],
    );

    if (picked == null || !mounted) return;
    final settings = ref.read(settingsProvider).valueOrNull;
    if (settings == null || settings.appMode == picked) return;
    await changeAppMode(ref, settings, picked);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final appMode = ref.watch(appModeProvider);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Semantics(
        button: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _openMenu,
            borderRadius: BorderRadius.circular(8),
            hoverColor: Colors.transparent,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: _hovered ? 0.22 : 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Text(
                    appMode.name.toUpperCase(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.primary,
                      letterSpacing: 0.8,
                    ),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: colors.primary,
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

class _NavItemData {
  final IconData icon;
  final String label;
  final int index;
  final String? section;

  _NavItemData(this.icon, this.label, this.index, {this.section});
}

class _NavSection extends StatelessWidget {
  final String label;
  const _NavSection({required this.label});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Row(
        children: [
          Expanded(child: Divider(height: 1, color: colors.border)),
          if (label.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              label.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.8,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Divider(height: 1, color: colors.border)),
          ],
        ],
      ),
    );
  }
}

class _FooterChip extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _FooterChip({
    required this.tooltip,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected
                  ? colors.primary.withValues(alpha: 0.15)
                  : colors.surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected ? colors.primary : colors.border,
              ),
            ),
            child: Icon(
              icon,
              size: 20,
              color: selected ? colors.primary : colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: isSelected
                  ? colors.primary.withValues(alpha: 0.15)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: isSelected ? colors.primary : colors.textSecondary,
                ),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    color: isSelected ? colors.primary : colors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
