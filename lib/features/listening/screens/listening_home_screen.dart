import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:unebb/core/l10n/l10n.dart';
import 'package:unebb/core/theme/app_colors.dart';
import 'package:unebb/core/theme/app_radius.dart';
import 'package:unebb/core/theme/app_spacing.dart';
import 'package:unebb/core/theme/app_tone.dart';
import 'package:unebb/core/theme/app_typography.dart';
import 'package:unebb/data/repositories/providers.dart';
import 'package:unebb/domain/models/deck.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_profile.dart';
import 'package:unebb/domain/models/vocabulary_item.dart';
import 'package:unebb/features/decks/providers/deck_providers.dart';
import 'package:unebb/features/listening/providers/listening_providers.dart';
import 'package:unebb/features/listening/widgets/listening_labels.dart';
import 'package:unebb/features/vocabulary/providers/vocabulary_providers.dart';
import 'package:unebb/features/vocabulary/providers/word_level_backfill.dart';
import 'package:unebb/shared/widgets/app_empty_state.dart';
import 'package:unebb/shared/widgets/labels.dart';
import 'package:unebb/shared/widgets/step_page.dart';

/// The Listening tab: language (from the learner's decks), level (or a start
/// band the first time), topic and session length, then off to a session.
///
/// Every sentence is built around one of the learner's deck words, so only
/// the languages of decks that hold words are offered (docs/LISTENING.md,
/// "Deck words (v2)").
class ListeningHomeScreen extends ConsumerStatefulWidget {
  const ListeningHomeScreen({super.key});

  @override
  ConsumerState<ListeningHomeScreen> createState() =>
      _ListeningHomeScreenState();
}

class _ListeningHomeScreenState extends ConsumerState<ListeningHomeScreen> {
  final _customTopic = TextEditingController();

  /// Null until the learner picks one.
  String? _language;
  ListeningTopic _topic = listeningTopics.first;
  int _length = kListeningSessionLengths.first;
  CefrBand _startBand = CefrBand.a2;

  @override
  void initState() {
    super.initState();
    // Deck words without a level get one in the background; until then a
    // word counts as one band above the sentence (docs/LISTENING.md).
    ref.listenManual<AsyncValue<List<VocabularyItem>>>(
      vocabularyNotifierProvider,
      (_, next) {
        final words = next.valueOrNull;
        if (words == null) return;
        unawaited(ref.read(wordLevelBackfillProvider).ensure([
          for (final word in words)
            if (word.deckId != null) word,
        ]));
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _customTopic.dispose();
    super.dispose();
  }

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
    ref.invalidate(lastListeningLanguageProvider);
  }

  /// The learner's pick while it is offered, else the language of their
  /// last listening answer, else the first offered (most recently reviewed
  /// deck).
  String _selected(List<String> offered, String? last) {
    final picked = _language;
    if (picked != null && offered.contains(picked)) return picked;
    if (last != null && offered.contains(last)) return last;
    return offered.first;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final decksAsync = ref.watch(deckListProvider);
    final wordsAsync = ref.watch(vocabularyNotifierProvider);
    final lastAsync = ref.watch(lastListeningLanguageProvider);
    final decks = decksAsync.valueOrNull;
    final words = wordsAsync.valueOrNull;

    final Widget body;
    if (decks == null || words == null) {
      body = decksAsync.hasError || wordsAsync.hasError
          ? const _LoadError()
          : const Center(child: CircularProgressIndicator());
    } else if (!lastAsync.hasValue && !lastAsync.hasError) {
      // Starting elsewhere and then jumping to the last language would
      // flicker; this read is quick.
      body = const Center(child: CircularProgressIndicator());
    } else {
      final languages =
          ref.watch(listeningWordPickerProvider).offeredLanguages(decks, words);
      body = languages.isEmpty
          ? const _NoDeckWords()
          : _options(
              context,
              languages: languages,
              language: _selected(languages, lastAsync.valueOrNull),
              decks: decks,
              words: words,
            );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.listeningTitle)),
      body: body,
    );
  }

  Widget _options(
    BuildContext context, {
    required List<String> languages,
    required String language,
    required List<Deck> decks,
    required List<VocabularyItem> words,
  }) {
    final l10n = context.l10n;
    final profileAsync = ref.watch(listeningProfileProvider(language));
    final pool = ref.watch(listeningWordPickerProvider).pool(
      language: language,
      decks: decks,
      words: words,
      memory: const {},
    );

    return StepPage(
      actions: FilledButton.icon(
        onPressed: profileAsync.isLoading ? null : () => _start(language),
        icon: const Icon(Icons.headphones_rounded),
        label: Text(l10n.listeningStart),
      ),
      children: [
        Text(
          l10n.listeningIntro,
          style:
              AppTypography.bodyMedium.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionLabel(l10n.language),
        const SizedBox(height: AppSpacing.sm),
        if (languages.length == 1)
          Text(language, style: AppTypography.headingSmall)
        else
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final option in languages)
                ChoiceChip(
                  label: Text(option),
                  selected: option == language,
                  onSelected: (_) => setState(() => _language = option),
                ),
            ],
          ),
        const SizedBox(height: AppSpacing.sm),
        _WordSource(
          words: pool.length,
          decks: {for (final word in pool) word.deckId}.length,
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
    );
  }
}

/// Where the sentences' words come from: the language's decks.
class _WordSource extends StatelessWidget {
  const _WordSource({required this.words, required this.decks});

  final int words;
  final int decks;

  @override
  Widget build(BuildContext context) {
    final style =
        AppTypography.bodySmall.copyWith(color: AppColors.textSecondary);
    return Row(
      children: [
        const Icon(
          Icons.style_outlined,
          size: 16,
          color: AppColors.textSecondary,
        ),
        const SizedBox(width: AppSpacing.xs + 2),
        Expanded(
          child: Text(
            context.l10n.listeningWordSource(words, decks),
            style: style,
          ),
        ),
      ],
    );
  }
}

/// No deck holds a word yet: listening has nothing to build sentences from.
class _NoDeckWords extends StatelessWidget {
  const _NoDeckWords();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppEmptyState(
      icon: Icons.headphones_rounded,
      title: l10n.listeningNoWordsTitle,
      message: l10n.listeningNoWordsMessage,
      actions: [
        FilledButton.icon(
          onPressed: () => context.go('/decks'),
          icon: const Icon(Icons.style_outlined),
          label: Text(l10n.listeningGoToDecks),
        ),
      ],
    );
  }
}

/// The decks or words could not be loaded (offline without a cache).
class _LoadError extends ConsumerWidget {
  const _LoadError();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AppEmptyState(
      icon: Icons.error_outline_rounded,
      tone: AppTone.error,
      title: l10n.errorLoadingDecks,
      actions: [
        FilledButton(
          onPressed: () {
            ref.invalidate(deckNotifierProvider);
            ref.invalidate(vocabularyNotifierProvider);
          },
          child: Text(l10n.retry),
        ),
      ],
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
