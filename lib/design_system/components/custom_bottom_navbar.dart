import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:RiskSphere/design_system/primitives/custom_typography.dart';
import 'package:RiskSphere/providers/drawer_selection_provider.dart';
import 'package:RiskSphere/screens/home/dashboard_screen.dart';
import 'package:RiskSphere/screens/listings/account_list.dart';
import 'package:RiskSphere/screens/listings/monitoring_sov.dart';
import 'package:RiskSphere/screens/listings/mysov_list.dart';
import 'package:RiskSphere/screens/listings/news_feed_screen.dart';
import 'package:RiskSphere/service/language_service.dart';
import 'package:RiskSphere/service/shared_preference_service.dart';

class CustomBottomNavBar extends StatefulWidget {
  final double margin;

  const CustomBottomNavBar({
    Key? key,
    this.margin = 24.0,
  }) : super(key: key);

  @override
  State<CustomBottomNavBar> createState() => _CustomBottomNavBarState();
}

class _CustomBottomNavBarState extends State<CustomBottomNavBar> {
  String _monitoringSovId = "";

  @override
  void initState() {
    super.initState();
    _loadMonitoringSovId();
  }

  Future<void> _loadMonitoringSovId() async {
    final id = await SharedPreferenceService.getDefaultMonitoringSov();
    if (mounted && id != null) {
      setState(() {
        _monitoringSovId = id;
      });
    }
  }

  int _getSelectedIndex(String selectedItem) {
    if (selectedItem == "dashboard") return 0;
    if (selectedItem == "accounts") return 1;
    if (selectedItem == "my_sovs" ||
        selectedItem == "shared_sovs" ||
        selectedItem == "received_sovs" ||
        selectedItem == "sov_list") {
      return 2;
    }
    if (selectedItem == "monitoring_sovs") return 3;
    if (selectedItem == "news") return 4;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final navBgColor = isDark
        ? Colors.black.withOpacity(0.15)
        : Colors.white.withOpacity(0.20);

    final borderColor = isDark
        ? Colors.white.withOpacity(0.12)
        : Colors.white.withOpacity(0.35);

    return Consumer<DrawerSelectionProvider>(
      builder: (context, provider, child) {
        final selectedItem = provider.selectedItem;
        final selectedIndex = _getSelectedIndex(selectedItem);
        final primaryColor = theme.colorScheme.primary;

        return SafeArea(
          top: false,
          child: Container(
            margin: EdgeInsets.fromLTRB(widget.margin, 2, widget.margin, 6),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                  decoration: BoxDecoration(
                    color: navBgColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderColor, width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(isDark ? 0.15 : 0.04),
                        blurRadius: 20,
                        spreadRadius: 2,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      // Smooth sliding active capsule background animation
                      Positioned.fill(
                        child: AnimatedAlign(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.fastOutSlowIn,
                          alignment: Alignment(-1.0 + (selectedIndex * 0.5), 0.0),
                          child: FractionallySizedBox(
                            widthFactor: 0.2,
                            heightFactor: 1.0,
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                              decoration: BoxDecoration(
                                color: primaryColor.withOpacity(0.20),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: primaryColor.withOpacity(0.35),
                                  width: 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: primaryColor.withOpacity(0.15),
                                    blurRadius: 8,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Navigation items row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildNavItem(
                            context: context,
                            activeIcon: Icons.home_rounded,
                            inactiveIcon: Icons.home_outlined,
                            label: LanguageService.getTranslated(context, 'drawer_menu_dashboard'),
                            isSelected: selectedIndex == 0,
                            onTap: () {
                              if (selectedItem == "dashboard") return;
                              HapticFeedback.lightImpact();
                              provider.setSelectedItem("dashboard");
                              Navigator.of(context).pushAndRemoveUntil(
                                PageRouteBuilder(
                                  pageBuilder: (_, __, ___) => DashboardScreen(
                                    newUser: "true",
                                    defaultTab: "dashboard",
                                  ),
                                  transitionDuration: Duration.zero,
                                  reverseTransitionDuration: Duration.zero,
                                ),
                                (route) => false,
                              );
                            },
                          ),
                          _buildNavItem(
                            context: context,
                            activeIcon: Icons.location_on_rounded,
                            inactiveIcon: Icons.location_on_outlined,
                            label: LanguageService.getTranslated(context, 'drawer_menu_locations'),
                            isSelected: selectedIndex == 1,
                            onTap: () {
                              if (selectedItem == "accounts") return;
                              HapticFeedback.lightImpact();
                              provider.setSelectedItem("accounts");
                              Navigator.of(context).pushReplacement(
                                PageRouteBuilder(
                                  pageBuilder: (_, __, ___) => const AccountListScreen(),
                                  transitionDuration: Duration.zero,
                                  reverseTransitionDuration: Duration.zero,
                                ),
                              );
                            },
                          ),
                          _buildNavItem(
                            context: context,
                            activeIcon: Icons.ballot_rounded,
                            inactiveIcon: Icons.ballot_outlined,
                            label: LanguageService.getTranslated(context, 'drawer_menu_sovs'),
                            isSelected: selectedIndex == 2,
                            onTap: () {
                              if (selectedItem == "my_sovs") return;
                              HapticFeedback.lightImpact();
                              provider.setSelectedItem("my_sovs");
                              Navigator.of(context).pushReplacement(
                                PageRouteBuilder(
                                  pageBuilder: (_, __, ___) => MySovList(status: "my"),
                                  transitionDuration: Duration.zero,
                                  reverseTransitionDuration: Duration.zero,
                                ),
                              );
                            },
                          ),
                          _buildNavItem(
                            context: context,
                            activeIcon: Icons.airplay_rounded,
                            inactiveIcon: Icons.airplay_outlined,
                            label: 'Monitoring',
                            isSelected: selectedIndex == 3,
                            onTap: () async {
                              if (selectedItem == "monitoring_sovs") return;
                              HapticFeedback.lightImpact();
                              provider.setSelectedItem("monitoring_sovs");
                              String id = _monitoringSovId;
                              if (id.isEmpty) {
                                id = (await SharedPreferenceService.getDefaultMonitoringSov()) ?? "";
                              }
                              if (!context.mounted) return;
                              Navigator.of(context).pushReplacement(
                                PageRouteBuilder(
                                  pageBuilder: (_, __, ___) => MontoringSovList(
                                    status: "Monitoring SOV",
                                    monitoringSovId: id,
                                  ),
                                  transitionDuration: Duration.zero,
                                  reverseTransitionDuration: Duration.zero,
                                ),
                              );
                            },
                          ),
                          _buildNavItem(
                            context: context,
                            activeIcon: Icons.feed_rounded,
                            inactiveIcon: Icons.feed_outlined,
                            label: LanguageService.getTranslated(context, 'drawer_menu_activity'),
                            isSelected: selectedIndex == 4,
                            onTap: () {
                              if (selectedItem == "news") return;
                              HapticFeedback.lightImpact();
                              provider.setSelectedItem("news");
                              Navigator.of(context).pushReplacement(
                                PageRouteBuilder(
                                  pageBuilder: (_, __, ___) => const NewsFeedScreen(),
                                  transitionDuration: Duration.zero,
                                  reverseTransitionDuration: Duration.zero,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNavItem({
    required BuildContext context,
    required IconData activeIcon,
    required IconData inactiveIcon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final typography = CustomTypography(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = theme.colorScheme.primary;

    final activeColor = primaryColor;
    final inactiveColor = isDark ? Colors.white70 : Colors.black87;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          splashColor: primaryColor.withOpacity(0.12),
          highlightColor: primaryColor.withOpacity(0.06),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedScale(
                  scale: isSelected ? 1.12 : 1.0,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutBack,
                  child: Icon(
                    isSelected ? activeIcon : inactiveIcon,
                    color: isSelected ? activeColor : inactiveColor,
                    size: 18,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: typography.Caption.copyWith(
                        color: isSelected ? activeColor : inactiveColor,
                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                        fontSize: 9.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  width: isSelected ? 5 : 0,
                  height: isSelected ? 5 : 0,
                  decoration: BoxDecoration(
                    color: activeColor,
                    shape: BoxShape.circle,
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: activeColor.withOpacity(0.6),
                              blurRadius: 4,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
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
