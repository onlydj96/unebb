import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:unebb/core/l10n/l10n.dart';
import 'package:unebb/core/theme/app_colors.dart';
import 'package:unebb/features/vocabulary/providers/word_level_backfill.dart';

/// Shell screen with bottom navigation bar.
/// Contains Dashboard, Decks, Listening and Settings tabs.
///
/// Lives as long as a learner is signed in, so it also keeps every word
/// supplied with a level ([wordLevelAutoTagProvider]).
class HomeShellScreen extends ConsumerWidget {
  const HomeShellScreen({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(wordLevelAutoTagProvider);
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.outline)),
        ),
        child: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: (index) {
            navigationShell.goBranch(
              index,
              initialLocation: index == navigationShell.currentIndex,
            );
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home_rounded),
              label: context.l10n.navHome,
            ),
            NavigationDestination(
              icon: const Icon(Icons.style_outlined),
              selectedIcon: const Icon(Icons.style),
              label: context.l10n.navDecks,
            ),
            NavigationDestination(
              icon: const Icon(Icons.headphones_outlined),
              selectedIcon: const Icon(Icons.headphones_rounded),
              label: context.l10n.navListening,
            ),
            NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings_rounded),
              label: context.l10n.navSettings,
            ),
          ],
        ),
      ),
    );
  }
}
