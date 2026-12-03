import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:unebb/core/exceptions/app_exceptions.dart';
import 'package:unebb/core/l10n/l10n.dart';
import 'package:unebb/core/services/cache_service.dart';
import 'package:unebb/core/theme/app_colors.dart';
import 'package:unebb/core/theme/app_radius.dart';
import 'package:unebb/core/theme/app_spacing.dart';
import 'package:unebb/core/theme/app_theme.dart';
import 'package:unebb/core/theme/app_tone.dart';
import 'package:unebb/core/theme/app_typography.dart';
import 'package:unebb/core/utils/error_messages.dart';
import 'package:unebb/domain/models/listening_enums.dart';
import 'package:unebb/domain/models/listening_evaluation.dart';
import 'package:unebb/domain/models/listening_item.dart';
import 'package:unebb/features/listening/providers/listening_providers.dart';
import 'package:unebb/features/listening/widgets/listening_labels.dart';
import 'package:unebb/shared/widgets/app_empty_state.dart';
import 'package:unebb/shared/widgets/app_notice.dart';
import 'package:unebb/shared/widgets/brand_mark.dart';
import 'package:unebb/shared/widgets/busy_view.dart';
import 'package:unebb/shared/widgets/feedback_card.dart';
import 'package:unebb/shared/widgets/labels.dart';
import 'package:unebb/shared/widgets/phase_switcher.dart';
import 'package:unebb/shared/widgets/score_ring.dart';
import 'package:unebb/shared/widgets/step_page.dart';

/// One listening session: listen → answer → see what was caught → next.
class ListeningSessionScreen extends ConsumerStatefulWidget {
  const ListeningSessionScreen({super.key, required this.config});

  final ListeningSessionConfig config;

  @override
  ConsumerState<ListeningSessionScreen> createState() =>
      _ListeningSessionScreenState();
}

class _ListeningSessionScreenState extends ConsumerState<ListeningSessionScreen>
    with WidgetsBindingObserver {
  final _answer = TextEditingController();

  /// Captured up front: `ref` cannot be used inside [dispose].
  late final ListeningSessionNotifier _notifier;

  @override
  void initState() {
    super.initState();
    _notifier = ref.read(listeningSessionProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _begin();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Closed mid-session: keep the place for next time.
    _notifier.saveProgress();
    _answer.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _notifier.saveProgress();
    }
  }

  /// Offers to continue an unfinished session in this language, otherwise
  /// starts the one chosen on the listening tab.
  Future<void> _begin() async {
    final saved = _notifier.savedProgress(widget.config.language);
    if (saved != null) {
      final resume = await _showResumeDialog(saved);
      if (!mounted) return;
      if (resume == null) {
        // Dismissed (e.g. Android back): leave and keep the saved progress.
        _close();
        return;
      }
      if (resume) {
        await _notifier.resume(saved);
        return;
      }
      await _notifier.clearProgress();
    }
    await _notifier.start(widget.config);
  }

  Future<bool?> _showResumeDialog(ListeningSessionProgress progress) {
    final l10n = context.l10n;
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(l10n.listeningResumeTitle),
        content: Text(
          l10n.listeningResumeMessage(
            progress.completedCount,
            progress.length,
            topicLabel(l10n, progress.topic),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.startNewSession),
          ),
          FilledButton(
            style: AppTheme.compactButton,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.continueSession),
          ),
        ],
      ),
    );
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/listening');
    }
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    _notifier.submit(_answer.text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(listeningSessionProvider);
    // A new sentence starts with an empty answer field.
    ref.listen(listeningSessionProvider.select((s) => s.item?.itemId),
        (previous, next) {
      if (previous != next) _answer.clear();
    });
    final inSession =
        state.length > 0 && state.phase != ListeningPhase.complete;
    final item = state.item;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          tooltip: l10n.back,
          onPressed: _close,
        ),
        title: Text(
          inSession
              ? '${state.index + 1} / ${state.length}'
              : l10n.listeningTitle,
          style: AppTypography.headingSmall.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        bottom: inSession
            ? PreferredSize(
                preferredSize: const Size.fromHeight(14),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: _ProgressBar(progress: state.progress),
                ),
              )
            : null,
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        switchInCurve: Curves.easeOutCubic,
        layoutBuilder: PhaseSwitcher.layoutBuilder,
        child: KeyedSubtree(
          key: ValueKey('${state.phase}-${state.index}'),
          child: switch (state.phase) {
            ListeningPhase.idle => const BusyView(),
            ListeningPhase.loading => BusyView(
                message: state.scores.length >= state.length && state.length > 0
                    ? l10n.listeningFinishing
                    : l10n.listeningPreparing,
              ),
            ListeningPhase.answering when item != null => _AnswerView(
                state: state,
                controller: _answer,
                onPlay: () => _notifier.play(),
                onPlaySlow: () => _notifier.play(slow: true),
                onSubmit: _submit,
                onSkip: _notifier.skip,
              ),
            ListeningPhase.evaluating =>
              BusyView(message: l10n.listeningChecking),
            ListeningPhase.result when item != null => _ResultView(
                state: state,
                item: item,
                onPlay: () => _notifier.play(),
                onPlaySlow: () => _notifier.play(slow: true),
                onNext: _notifier.next,
              ),
            ListeningPhase.complete => _CompleteView(
                state: state,
                onDone: _close,
                onAgain: () => _notifier.start(widget.config),
              ),
            ListeningPhase.error => AppEmptyState(
                icon: Icons.error_outline_rounded,
                tone: AppTone.error,
                title: state.error == null
                    ? l10n.errorGeneric
                    : friendlyErrorMessage(l10n, state.error!),
                // No word at the learner's level: trying again cannot help
                // (it can while words are still getting their levels).
                actions: switch (state.error) {
                  NoListeningWordsException(stillLevelling: false) => [
                      FilledButton(onPressed: _close, child: Text(l10n.back)),
                    ],
                  _ => [
                      FilledButton(
                        onPressed: _notifier.retry,
                        child: Text(l10n.retry),
                      ),
                      OutlinedButton(
                        onPressed: _close,
                        child: Text(l10n.back),
                      ),
                    ],
                },
              ),
            _ => const BusyView(),
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared bits
// ---------------------------------------------------------------------------

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: progress),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => ClipRRect(
        borderRadius: AppRadius.fullBorder,
        child: LinearProgressIndicator(
          value: value,
          minHeight: 6,
          backgroundColor: AppColors.surfaceElevated,
          color: AppColors.cocoa,
        ),
      ),
    );
  }
}

/// Big round play / stop button with the slow-play option beside it.
class _PlayControls extends StatelessWidget {
  const _PlayControls({
    required this.isPlaying,
    required this.hasPlayed,
    required this.onPlay,
    required this.onPlaySlow,
  });

  final bool isPlaying;
  final bool hasPlayed;
  final VoidCallback onPlay;
  final VoidCallback onPlaySlow;

  static const double size = 96;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final label = isPlaying
        ? l10n.listeningStop
        : hasPlayed
            ? l10n.listeningListenAgain
            : l10n.listeningListen;
    return Column(
      children: [
        Semantics(
          button: true,
          label: label,
          child: SizedBox.square(
            dimension: size,
            child: FilledButton(
              onPressed: onPlay,
              style: FilledButton.styleFrom(
                shape: const CircleBorder(),
                padding: EdgeInsets.zero,
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  isPlaying ? Icons.stop_rounded : Icons.volume_up_rounded,
                  key: ValueKey(isPlaying),
                  size: size * 0.42,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(label, style: AppTypography.labelLarge),
        const SizedBox(height: AppSpacing.xs),
        TextButton.icon(
          onPressed: isPlaying ? null : onPlaySlow,
          icon: const Icon(Icons.slow_motion_video_rounded, size: 18),
          label: Text(l10n.listeningSlower),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Answering
// ---------------------------------------------------------------------------

class _AnswerView extends StatelessWidget {
  const _AnswerView({
    required this.state,
    required this.controller,
    required this.onPlay,
    required this.onPlaySlow,
    required this.onSubmit,
    required this.onSkip,
  });

  final ListeningSessionState state;
  final TextEditingController controller;
  final VoidCallback onPlay;
  final VoidCallback onPlaySlow;
  final VoidCallback onSubmit;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final band = CefrBand.fromLevel(state.item!.difficulty.floor());
    return StepPage(
      actions: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) => FilledButton(
              onPressed: value.text.trim().isEmpty ? null : onSubmit,
              child: Text(l10n.listeningCheck),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          TextButton(onPressed: onSkip, child: Text(l10n.listeningDontKnow)),
        ],
      ),
      children: [
        const SizedBox(height: AppSpacing.sm),
        Center(
          child: Wrap(
            spacing: AppSpacing.xs + 2,
            children: [
              TagPill(state.language),
              TagPill(band.label, tone: AppTone.success),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _PlayControls(
          isPlaying: state.isPlaying,
          hasPlayed: state.plays > 0,
          onPlay: onPlay,
          onPlaySlow: onPlaySlow,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.listeningPlayCount(state.plays),
          style: AppTypography.labelMedium,
          textAlign: TextAlign.center,
        ),
        if (state.audioFailed) ...[
          const SizedBox(height: AppSpacing.md),
          AppNotice(
            message: l10n.listeningAudioFailed,
            tone: AppTone.warning,
            icon: Icons.volume_off_rounded,
            dense: true,
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        Text(l10n.listeningWhatDidYouHear, style: AppTypography.headingSmall),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: controller,
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          style: AppTypography.bodyLarge,
          textInputAction: TextInputAction.newline,
          decoration: InputDecoration(
            hintText: l10n.listeningAnswerHint(state.language),
            counterText: '',
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          l10n.listeningHelpNote,
          style: AppTypography.bodySmall.copyWith(color: AppColors.textMuted),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Result
// ---------------------------------------------------------------------------

class _ResultView extends StatelessWidget {
  const _ResultView({
    required this.state,
    required this.item,
    required this.onPlay,
    required this.onPlaySlow,
    required this.onNext,
  });

  final ListeningSessionState state;
  final ListeningItem item;
  final VoidCallback onPlay;
  final VoidCallback onPlaySlow;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final score = state.score ?? 0;
    final tone = listeningScoreTone(score);
    final evaluation = state.evaluation;
    final update = state.lastUpdate;
    final transcription = state.transcriptionAccuracy;
    final showsDisplayText = item.displayText.isNotEmpty;
    final shownText = showsDisplayText ? item.displayText : item.text;
    // The learner's deck word, where the shown text carries it.
    final target = item.target;
    final deckWord = target == null
        ? ''
        : showsDisplayText
            ? target.displayForm
            : target.form;

    return StepPage(
      actions: FilledButton(
        onPressed: onNext,
        child:
            Text(state.isLast ? l10n.listeningSeeResults : l10n.listeningNext),
      ),
      children: [
        const SizedBox(height: AppSpacing.sm),
        Center(child: ScoreRing(value: score, color: tone.strong)),
        const SizedBox(height: 14),
        Text(
          l10n.scoreVerdict(score),
          style: AppTypography.headingMedium.copyWith(color: tone.foreground),
          textAlign: TextAlign.center,
        ),
        if (update != null && (update.leveledUp || update.leveledDown)) ...[
          const SizedBox(height: AppSpacing.md),
          AppNotice(
            message: update.leveledUp
                ? l10n.listeningLevelUp(
                    CefrBand.fromLevel(update.displayBand).label)
                : l10n.listeningLevelDown(
                    CefrBand.fromLevel(update.displayBand).label),
            tone: update.leveledUp ? AppTone.success : AppTone.neutral,
            icon: update.leveledUp
                ? Icons.trending_up_rounded
                : Icons.tune_rounded,
            dense: true,
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md + 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionLabel(
                  l10n.listeningWhatWasSaid,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l10n.listeningListenAgain,
                        icon: Icon(state.isPlaying
                            ? Icons.stop_rounded
                            : Icons.volume_up_rounded),
                        onPressed: onPlay,
                      ),
                      IconButton(
                        tooltip: l10n.listeningSlower,
                        icon: const Icon(Icons.slow_motion_video_rounded),
                        onPressed: state.isPlaying ? null : onPlaySlow,
                      ),
                    ],
                  ),
                ),
                _OriginalText(text: shownText, deckWord: deckWord),
                const SizedBox(height: AppSpacing.md),
                SectionLabel(l10n.listeningMeaning),
                const SizedBox(height: AppSpacing.xs),
                Text(item.translation, style: AppTypography.bodyLarge),
                const SizedBox(height: AppSpacing.md),
                SectionLabel(l10n.listeningYourAnswer),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  state.skipped ? l10n.listeningSkipped : state.answer,
                  style: AppTypography.bodyLarge.copyWith(
                    color: state.skipped
                        ? AppColors.textMuted
                        : AppColors.textPrimary,
                  ),
                ),
                if (transcription != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  TagPill(
                    l10n.listeningDictationMatch((transcription * 100).floor()),
                    icon: Icons.spellcheck_rounded,
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionLabel(l10n.listeningPieces),
        const SizedBox(height: AppSpacing.sm),
        _UnitList(units: item.units, results: state.unitResults),
        if (evaluation != null && evaluation.misheard.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          SectionLabel(
            l10n.listeningHeardDifferently,
            icon: Icons.hearing_rounded,
          ),
          const SizedBox(height: AppSpacing.sm),
          _MisheardList(phrases: evaluation.misheard),
        ],
        if (evaluation != null && evaluation.feedback.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          FeedbackCard(feedback: evaluation.feedback),
        ],
        if (evaluation != null && evaluation.errorTypes.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          _ErrorTypeBadges(types: evaluation.errorTypes),
        ],
      ],
    );
  }
}

/// What was said, with the learner's deck word underlined — the only place
/// listening points at the word (docs/LISTENING.md, "Deck words (v2)").
class _OriginalText extends StatelessWidget {
  const _OriginalText({required this.text, required this.deckWord});

  final String text;

  /// Empty, or not found in [text]: nothing is underlined.
  final String deckWord;

  @override
  Widget build(BuildContext context) {
    final start = deckWord.isEmpty ? -1 : text.indexOf(deckWord);
    if (start < 0) return Text(text, style: AppTypography.word);
    final end = start + deckWord.length;
    return Text.rich(
      TextSpan(
        style: AppTypography.word,
        children: [
          TextSpan(text: text.substring(0, start)),
          TextSpan(
            text: text.substring(start, end),
            style: const TextStyle(
              decoration: TextDecoration.underline,
              decorationColor: AppColors.mint,
              decorationThickness: 2.5,
            ),
          ),
          TextSpan(text: text.substring(end)),
        ],
      ),
    );
  }
}

/// Each piece of meaning with what the learner caught of it.
class _UnitList extends StatelessWidget {
  const _UnitList({required this.units, required this.results});

  final List<ListeningUnit> units;
  final List<UnitResult> results;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final byId = {for (final result in results) result.id: result};
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Column(
          children: [
            for (final (index, unit) in units.indexed) ...[
              if (index > 0) const Divider(height: 1, indent: 52),
              _UnitRow(
                unit: unit,
                result: byId[unit.id] ??
                    UnitResult(id: unit.id, verdict: UnitVerdict.missed),
                verdictLabel: l10n.verdictLabel,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _UnitRow extends StatelessWidget {
  const _UnitRow({
    required this.unit,
    required this.result,
    required this.verdictLabel,
  });

  final ListeningUnit unit;
  final UnitResult result;
  final String Function(UnitVerdict) verdictLabel;

  @override
  Widget build(BuildContext context) {
    final tone = verdictTone(result.verdict);
    final icon = switch (result.verdict) {
      UnitVerdict.full => Icons.check_rounded,
      UnitVerdict.partial => Icons.remove_rounded,
      UnitVerdict.missed => Icons.close_rounded,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Tooltip(
            message: verdictLabel(result.verdict),
            child: ToneBadge(icon, tone, size: 28),
          ),
          const SizedBox(width: AppSpacing.sm + 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  unit.source,
                  style: AppTypography.bodyLarge.copyWith(
                    fontWeight: unit.importance == UnitImportance.core
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
                if (unit.meaning.isNotEmpty)
                  Text(
                    unit.meaning,
                    style: AppTypography.bodyMedium
                        .copyWith(color: AppColors.textSecondary),
                  ),
                if (result.note.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    result.note,
                    style: AppTypography.bodySmall
                        .copyWith(color: tone.foreground),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MisheardList extends StatelessWidget {
  const _MisheardList({required this.phrases});

  final List<MisheardPhrase> phrases;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final phrase in phrases)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: phrase.heard,
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppColors.error,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                  const TextSpan(text: '  →  '),
                  TextSpan(
                    text: phrase.expected,
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppColors.successText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ErrorTypeBadges extends StatelessWidget {
  const _ErrorTypeBadges({required this.types});

  final List<ListeningErrorType> types;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(
          l10n.listeningWatchOut,
          icon: Icons.warning_amber_rounded,
          color: AppColors.warningText,
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs + 2,
          runSpacing: AppSpacing.xs + 2,
          children: [
            for (final type in types)
              TagPill(l10n.errorTypeLabel(type), tone: AppTone.warning),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Session summary
// ---------------------------------------------------------------------------

class _CompleteView extends StatelessWidget {
  const _CompleteView({
    required this.state,
    required this.onDone,
    required this.onAgain,
  });

  final ListeningSessionState state;
  final VoidCallback onDone;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final average = state.averageScore;
    final from = CefrBand.fromLevel(state.startDisplayBand).label;
    final to = CefrBand.fromLevel(state.displayBand).label;
    final weak = state.topSessionErrors;

    return StepPage(
      centered: true,
      actions: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          FilledButton(onPressed: onDone, child: Text(l10n.done)),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton(onPressed: onAgain, child: Text(l10n.listeningAgain)),
        ],
      ),
      children: [
        const Center(child: BrandMark(size: 40)),
        const SizedBox(height: AppSpacing.lg),
        Center(
          child: ScoreRing(
            value: average,
            color: listeningScoreTone(average).strong,
            caption: l10n.listeningAverage,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          l10n.sessionComplete,
          style: AppTypography.headingMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          from == to
              ? l10n.listeningLevelSame(to)
              : l10n.listeningLevelChange(from, to),
          style: AppTypography.bodyLarge.copyWith(
            color: AppColors.textSecondary,
          ),
          textAlign: TextAlign.center,
        ),
        if (weak.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          // A centred eyebrow (SectionLabel lays out left-aligned).
          Text(
            l10n.listeningWatchOut.toUpperCase(),
            style:
                AppTypography.eyebrow.copyWith(color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.xs + 2,
            runSpacing: AppSpacing.xs + 2,
            children: [
              for (final type in weak)
                TagPill(l10n.errorTypeLabel(type), tone: AppTone.warning),
            ],
          ),
        ],
        if (state.unsavedCount > 0) ...[
          const SizedBox(height: AppSpacing.lg),
          AppNotice(
            message: l10n.listeningUnsaved(state.unsavedCount),
            tone: AppTone.warning,
            icon: Icons.cloud_off_rounded,
            dense: true,
          ),
        ],
      ],
    );
  }
}
