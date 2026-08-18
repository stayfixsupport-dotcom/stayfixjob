import 'package:flutter/material.dart';
import '../screens/main_shell.dart';

/// Lightweight controller that lets any screen switch the root shell tab
/// without pushing or replacing a route.
///
/// Usage: `TabNavigationService.goToOffers();`
class TabNavigationService {
  TabNavigationService._();

  static const int tabHome = 0;
  static const int tabOffers = 1;
  static const int tabMessages = 2;
  static const int tabProfile = 3;

  /// Notifier that the [MainShell] listens to in order to switch tabs.
  static final ValueNotifier<int> currentTab = ValueNotifier<int>(tabHome);

  /// Track whether MainShell is actively mounted in the widget tree.
  static bool hasActiveShell = false;

  static void goToHome({BuildContext? context}) {
    currentTab.value = tabHome;
    if (!hasActiveShell && context != null && context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MainShell(initialTab: tabHome)),
        (route) => false,
      );
    }
  }

  static void goToOffers({BuildContext? context}) {
    currentTab.value = tabOffers;
    if (!hasActiveShell && context != null && context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MainShell(initialTab: tabOffers)),
        (route) => false,
      );
    }
  }

  static void goToMessages({BuildContext? context}) {
    currentTab.value = tabMessages;
    if (!hasActiveShell && context != null && context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MainShell(initialTab: tabMessages)),
        (route) => false,
      );
    }
  }

  static void goToProfile({BuildContext? context}) {
    currentTab.value = tabProfile;
    if (!hasActiveShell && context != null && context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const MainShell(initialTab: tabProfile)),
        (route) => false,
      );
    }
  }
}
