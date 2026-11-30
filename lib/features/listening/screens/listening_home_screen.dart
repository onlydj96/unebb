import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:unebb/core/constants/languages.dart';
import 'package:unebb/core/l10n/l10n.dart';
import 'package:unebb/core/theme/app_colors.dart';
import 'package:unebb/core/theme/app_radius.dart';
import 'package:unebb/core/theme/app_spacing.dart';
import 'package:unebb/core/theme/app_typography.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_profile.dart';
import 'package:unebb/features/auth/providers/profile_provider.dart';
import 'package:unebb/features/listening/providers/listening_providers.dart';
import 'package:unebb/features/listening/widgets/listening_labels.dart';
import 'package:unebb/shared/widgets/labels.dart';
import 'package:unebb/shared/widgets/language_dropdown.dart';
import 'package:unebb/shared/widgets/step_page.dart';

/// The Listening tab: language, level (or a start band the first time),
/// topic and session length, then off to a session.
class ListeningHomeScreen extends ConsumerStatefulWidget {
  const ListeningHomeScreen({super.key});

  @override
  ConsumerState<ListeningHomeScreen> createState() =>
      _ListeningHomeScreenState();
}

class _ListeningHomeScreenState extends ConsumerState<ListeningHomeScreen> {
  final _customTopic = TextEditingController();

  /// Null until the learner picks one: the profile's learning language.
  String? _language;
  ListeningTopic _topic = listeningTopics.first;
  int _length = kListeningSessionLengths.first;
  CefrBand _startBand = CefrBand.a2;

  @override
  void dispose() {
    _customTopic.dispose();
    super.dispose();
  }

  String get _defaultLanguage =>
      ref.watch(profileProvider).valueOrNull?.learningLanguage ??
      SupportedLanguages.defaultLearning;

  Future<void> _start(String language) async {
    final custom = _customTopic.text.trim();
    final topic = custom.isNotEmpty ? custom : _topic.prompt;
    final uri = Uri(path: '/listening/session', queryParameters: {
      'language': language,
      'topic': topic,
      'length': '$_length',
      'start': _startBand.label,
    });
    await context.push(uri.toString());
    // The session moved the level.
    ref.invalidate(listeningProfileProvider(language));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final language =
        SupportedLanguages.normalize(_language ?? _defaultLanguage);
    final profileAsync = ref.watch(listeningProfileProvider(language));

    return Scaffold(
      appBar: AppBar(title: Text(l10n.listeningTitle)),
      body: StepPage(
        actions: FilledButton.icon(
          onPressed: profileAsync.isLoading ? null : () => _start(language),
          icon: const Icon(Icons.headphones_rounded),
          label: Text(l10n.listeningStart),
        ),
        children: [
          Text(
            l10n.listeningIntro,
            style: AppTypography.bodyMedium
                .copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: AppSpacing.lg),
          LanguageDropdown(
            value: language,
            label: l10n.language,
            onChanged: (value) {
              if (value != null) setState(() => _language = value);
            },
          ),
          const SizedBox(height: AppSpacing.lg),
          switch (profileAsync) {
            AsyncData(:final value) when value != null =>
              _LevelCard(profile: value),
            AsyncLoading() => const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                child: Center(child: CircularProgressIndicator()),
              ),
            // First time in this language (or the level could not be read:
            // the session reads it again before starting).
            _ => _StartBandPicker(
                selected: _startBand,
                onSelected: (band) => setState(() => _startBand = band),
              ),
          },
          const SizedBox(height: AppSpacing.lg),
          SectionLabel(l10n.listeningTopic),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final topic in listeningTopics)
                ChoiceChip(
                  label: Text(topic.label(l10n)),
                  selected: _customTopic.text.trim().isEmpty && topic == _topic,
                  onSelected: (_) => setState(() {
                    _topic = topic;
                    _customTopic.clear();
                  }),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _customTopic,
            maxLength: kListeningTopicMaxLength,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              hintText: l10n.listeningCustomTopic,
              prefixIcon: const Icon(Icons.edit_outlined),
              counterText: '',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.lg),
          SectionLabel(l10n.listeningLength),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final length in kListeningSessionLengths)
                ChoiceChip(
                  label: Text(l10n.listeningSentences(length)),
                  selected: length == _length,
                  onSelected: (_) => setState(() => _length = length),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The current level: band, its name, progress through the band.
class _LevelCard extends StatelessWidget {
  const _LevelCard({required this.profile});

  final ListeningProfile profile;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final band = CefrBand.fromLevel(profile.displayBand);
    // Progress through the shown band (the ability may run slightly ahead
    // of or behind it).
    final progress = (profile.ability - band.level).clamp(0.0, 1.0);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md + 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionLabel(l10n.listeningYourLevel),
            const SizedBox(height: AppSpacing.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(band.label, style: AppTypography.numeral),
                const SizedBox(width: AppSpacing.sm),
                Text(l10n.cefrName(band), style: AppTypography.headingSmall),
              ],
            ),
            const SizedBox(height: AppSpacing.sm + 2),
            ClipRRect(
              borderRadius: AppRadius.fullBorder,
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: AppColors.surfaceElevated,
                color: AppColors.mint,
              ),
            ),
            const SizedBox(height: AppSpacing.sm + 2),
            Text(
              '${l10n.listeningLevelAdapts} · '
              '${l10n.listeningAnswered(profile.attemptCount)}',
              style: AppTypography.bodySmall
                  .copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// First use in a language: where to start.
class _StartBandPicker extends StatelessWidget {
  const _StartBandPicker({required this.selected, required this.onSelected});

  final CefrBand selected;
  final ValueChanged<CefrBand> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(l10n.listeningStartLevel),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final band in CefrBand.values)
              ChoiceChip(
                label: Text('${band.label} · ${l10n.cefrName(band)}'),
                selected: band == selected,
                onSelected: (_) => onSelected(band),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.listeningStartLevelHint,
          style:
              AppTypography.bodySmall.copyWith(color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
