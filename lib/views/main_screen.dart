import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/theme/app_theme.dart';
import '../features/dashboard/screens/thesis_dashboard_screen.dart';
import '../features/payments/providers/payments_provider.dart';
import '../features/payments/screens/payments_screen.dart';
import '../features/residents/providers/properties_location_provider.dart';
import '../features/residents/providers/residents_provider.dart';
import '../features/residents/screens/residents_screen.dart';
import '../features/settings/screens/profile_screen.dart';
import '../features/sync/screens/sync_status_screen.dart';
import '../features/units/providers/units_provider.dart';
import '../features/units/screens/units_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  static const _paymentsTabIndex = 2;

  final PageStorageBucket _pageStorageBucket = PageStorageBucket();
  final Set<int> _loadedTabIndexes = <int>{0};

  int _selectedIndex = 0;

  void _markTabsAsLoaded(List<int> indexes) {
    if (!mounted) return;

    final nextIndexes = Set<int>.from(_loadedTabIndexes)..addAll(indexes);
    if (nextIndexes.length == _loadedTabIndexes.length) return;

    setState(() {
      _loadedTabIndexes
        ..clear()
        ..addAll(nextIndexes);
    });
  }

  void _onItemTapped(int index) {
    _markTabsAsLoaded([index]);
    setState(() => _selectedIndex = index);
  }

  void _openProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileView()),
    );
  }

  List<Widget> _buildScreens() {
    return [
      ThesisDashboardScreen(
        key: const PageStorageKey('main_tab_dashboard'),
        onOpenResidents: () => _onItemTapped(1),
        onOpenPayments: () => _onItemTapped(_paymentsTabIndex),
        onOpenUnits: () => _onItemTapped(3),
        onOpenSync: () => _onItemTapped(4),
        onOpenProfile: _openProfile,
      ),
      const ResidentsView(key: PageStorageKey('main_tab_residents')),
      const PaymentsView(key: PageStorageKey('main_tab_payments')),
      const UnitsView(key: PageStorageKey('main_tab_units')),
      const SyncStatusScreen(key: PageStorageKey('main_tab_sync')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final screens = _buildScreens();

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ResidentsProvider()),
        ChangeNotifierProvider(create: (_) => PaymentsProvider()),
        ChangeNotifierProvider(create: (_) => UnitsProvider()),
        ChangeNotifierProvider(create: (_) => PropertiesLocationProvider()),
      ],
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F6F8),
        body: PageStorage(
          bucket: _pageStorageBucket,
          child: IndexedStack(
            index: _selectedIndex,
            children: List<Widget>.generate(screens.length, (index) {
              if (!_loadedTabIndexes.contains(index)) {
                return const SizedBox.shrink();
              }
              return TickerMode(
                enabled: index == _selectedIndex,
                child: screens[index],
              );
            }),
          ),
        ),
        bottomNavigationBar: _buildBottomNavigation(),
      ),
    );
  }

  Widget _buildBottomNavigation() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 65,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _NavBarItem(
                icon: Icons.dashboard_outlined,
                activeIcon: Icons.dashboard_rounded,
                label: 'Inicio',
                isSelected: _selectedIndex == 0,
                onTap: () => _onItemTapped(0),
              ),
              _NavBarItem(
                icon: Icons.groups_outlined,
                activeIcon: Icons.groups_rounded,
                label: 'Residentes',
                isSelected: _selectedIndex == 1,
                onTap: () => _onItemTapped(1),
              ),
              _CenterNavBarItem(
                isSelected: _selectedIndex == _paymentsTabIndex,
                onTap: () => _onItemTapped(_paymentsTabIndex),
              ),
              _NavBarItem(
                icon: Icons.apartment_outlined,
                activeIcon: Icons.apartment_rounded,
                label: 'Ubicaciones',
                isSelected: _selectedIndex == 3,
                onTap: () => _onItemTapped(3),
              ),
              _NavBarItem(
                icon: Icons.cloud_sync_outlined,
                activeIcon: Icons.cloud_done_rounded,
                label: 'Sync',
                isSelected: _selectedIndex == 4,
                onTap: () => _onItemTapped(4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CenterNavBarItem extends StatelessWidget {
  final bool isSelected;
  final VoidCallback onTap;

  const _CenterNavBarItem({required this.isSelected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final textColor = isSelected
        ? AppTheme.primaryBlue
        : const Color(0xFF64748B);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 66,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: 38,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  height: 46,
                  width: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? null : const Color(0xFFF1F5F9),
                    gradient: isSelected
                        ? const LinearGradient(
                            colors: [
                              AppTheme.primaryBlue,
                              AppTheme.secondaryViolet,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    border: Border.all(color: Colors.white, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: isSelected
                            ? AppTheme.primaryBlue.withValues(alpha: 0.32)
                            : Colors.black.withValues(alpha: 0.06),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.attach_money_rounded,
                    color: isSelected ? Colors.white : AppTheme.primaryBlue,
                    size: 24,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 150),
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: textColor,
                letterSpacing: 0,
              ),
              child: const Text(
                'Pagos',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavBarItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _NavBarItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? AppTheme.primaryBlue : const Color(0xFF64748B);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 66,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              height: 38,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOut,
                      width: isSelected ? 48 : 0,
                      height: 30,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.primaryBlue.withValues(alpha: 0.12)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 150),
                      transitionBuilder: (child, anim) {
                        return FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(scale: anim, child: child),
                        );
                      },
                      child: Icon(
                        isSelected ? activeIcon : icon,
                        key: ValueKey(isSelected),
                        color: color,
                        size: 24,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 150),
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: color,
                letterSpacing: 0,
              ),
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }
}
