import 'package:flutter/material.dart';

import 'package:unebb/core/theme/app_colors.dart';
import 'package:unebb/core/theme/app_spacing.dart';
import 'package:unebb/core/theme/app_typography.dart';
import 'package:unebb/shared/widgets/brand_mark.dart';

/// Waiting for the AI: an optional [title] (the word being worked on) with
/// the brand mark breathing underneath and an optional [message].
class BusyView extends StatelessWidget {
  const BusyView({super.key, this.title = '', this.message = ''});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title.isNotEmpty) ...[
              Text(
                title,
                style: AppTypography.displayMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
            const BrandPulse(size: 52),
            if (message.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(
                message,
                style: AppTypography.bodyMedium
                    .copyWith(color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
