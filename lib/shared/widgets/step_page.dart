import 'package:flutter/material.dart';

import 'package:unebb/core/theme/app_spacing.dart';

/// Page layout for one step of a flow (review, listening): scrollable
/// content in a centred column, optionally centred vertically, with the
/// primary actions pinned above the bottom edge.
class StepPage extends StatelessWidget {
  const StepPage({
    super.key,
    required this.children,
    this.actions,
    this.centered = false,
  });

  final List<Widget> children;
  final Widget? actions;
  final bool centered;

  static const _vPadding = AppSpacing.md + AppSpacing.lg;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    20,
                    AppSpacing.md,
                    20,
                    AppSpacing.lg,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - _vPadding)
                          .clamp(0.0, double.infinity),
                    ),
                    child: Column(
                      mainAxisAlignment: centered
                          ? MainAxisAlignment.center
                          : MainAxisAlignment.start,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: children,
                    ),
                  ),
                ),
              ),
            ),
            if (actions != null)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    20,
                    AppSpacing.sm,
                    20,
                    AppSpacing.md,
                  ),
                  child: actions,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
