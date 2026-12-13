import 'dart:math' as math;

/// FSRS-4.5 spaced-repetition scheduler. Pure Dart.
///
/// Implements the published FSRS-4.5 default parameters and formulas
/// (stability / difficulty / retrievability), as used by Anki:
///   R(t, S) = (1 + 19/81 * t/S)^-0.5
///   interval for target retention r: I = S * 81/19 * (r^-2 - 1)
enum FsrsRating {
  again(1, 'もう一度'),
  hard(2, '難しい'),
  good(3, 'できた'),
  easy(4, '簡単');

  const FsrsRating(this.grade, this.label);
  final int grade;
  final String label;
}

/// Memory state of one card. [stability] == 0 means a brand-new card.
class FsrsState {
  const FsrsState({
    this.stability = 0,
    this.difficulty = 0,
    this.reps = 0,
    this.lapses = 0,
    this.lastReviewAt,
  });

  /// Days until retrievability falls to 90%.
  final double stability;

  /// 1 (easiest) .. 10 (hardest); 0 when never reviewed.
  final double difficulty;
  final int reps;
  final int lapses;
  final DateTime? lastReviewAt;

  bool get isNew => reps == 0 || stability <= 0;

  FsrsState copyWith({
    double? stability,
    double? difficulty,
    int? reps,
    int? lapses,
    DateTime? lastReviewAt,
  }) => FsrsState(
    stability: stability ?? this.stability,
    difficulty: difficulty ?? this.difficulty,
    reps: reps ?? this.reps,
    lapses: lapses ?? this.lapses,
    lastReviewAt: lastReviewAt ?? this.lastReviewAt,
  );
}

class FsrsResult {
  const FsrsResult({
    required this.state,
    required this.dueAt,
    required this.intervalDays,
    required this.retrievabilityBefore,
  });
  final FsrsState state;
  final DateTime dueAt;

  /// Scheduled interval in days; 0 for [FsrsRating.again] (relearn now).
  final double intervalDays;

  /// Recall probability just before this review (1 for a new card).
  final double retrievabilityBefore;
}

class FsrsScheduler {
  const FsrsScheduler({
    this.requestRetention = 0.9,
    this.maximumInterval = 36500,
  });

  final double requestRetention;
  final double maximumInterval;

  /// FSRS-4.5 default weights w[0..16].
  static const weights = <double>[
    0.4872,
    1.4003,
    3.7145,
    13.8206,
    5.1618,
    1.2298,
    0.8975,
    0.031,
    1.6474,
    0.1367,
    1.0461,
    2.1072,
    0.0793,
    0.3246,
    1.587,
    0.2272,
    2.8755,
  ];

  static const _factor = 19 / 81;
  static const _decay = -0.5;

  /// Probability of recall after [elapsedDays] given [stability].
  double retrievability(double stability, double elapsedDays) {
    if (stability <= 0) return 0;
    final t = math.max(0.0, elapsedDays);
    return math.pow(1 + _factor * t / stability, _decay).toDouble();
  }

  double retrievabilityAt(FsrsState s, DateTime now) {
    if (s.isNew || s.lastReviewAt == null) return 1;
    final days =
        now.difference(s.lastReviewAt!).inMicroseconds /
        Duration.microsecondsPerDay;
    return retrievability(s.stability, days);
  }

  /// Interval (days) at which retrievability reaches [requestRetention].
  double intervalFor(double stability) {
    if (stability <= 0) return 0;
    final days =
        stability /
        _factor *
        (math.pow(requestRetention, 1 / _decay).toDouble() - 1);
    return days.clamp(1.0, maximumInterval);
  }

  double _initialStability(FsrsRating r) => weights[r.grade - 1];

  double _initialDifficulty(FsrsRating r) =>
      (weights[4] - (r.grade - 3) * weights[5]).clamp(1.0, 10.0);

  double _nextDifficulty(double d, FsrsRating r) {
    final delta = -weights[6] * (r.grade - 3);
    final damped = d + delta * (10 - d) / 9;
    // Mean reversion toward the initial difficulty of a "good" card.
    final reverted =
        weights[7] * _initialDifficulty(FsrsRating.good) +
        (1 - weights[7]) * damped;
    return reverted.clamp(1.0, 10.0);
  }

  double _recallStability(double d, double s, double r, FsrsRating rating) {
    final hardPenalty = rating == FsrsRating.hard ? weights[15] : 1.0;
    final easyBonus = rating == FsrsRating.easy ? weights[16] : 1.0;
    final growth =
        math.exp(weights[8]) *
        (11 - d) *
        math.pow(s, -weights[9]).toDouble() *
        (math.exp(weights[10] * (1 - r)) - 1) *
        hardPenalty *
        easyBonus;
    return s * (1 + growth);
  }

  double _forgetStability(double d, double s, double r) {
    final v =
        weights[11] *
        math.pow(d, -weights[12]).toDouble() *
        (math.pow(s + 1, weights[13]).toDouble() - 1) *
        math.exp(weights[14] * (1 - r));
    return math.min(s, v);
  }

  /// Apply one review. [now] is injectable for tests.
  FsrsResult review(FsrsState s, FsrsRating rating, {DateTime? now}) {
    final at = now ?? DateTime.now();
    final rBefore = retrievabilityAt(s, at);
    final double stability;
    final double difficulty;
    if (s.isNew) {
      stability = _initialStability(rating);
      difficulty = _initialDifficulty(rating);
    } else {
      difficulty = _nextDifficulty(s.difficulty, rating);
      stability = rating == FsrsRating.again
          ? _forgetStability(difficulty, s.stability, rBefore)
          : _recallStability(difficulty, s.stability, rBefore, rating);
    }
    final next = FsrsState(
      stability: math.max(0.01, stability),
      difficulty: difficulty,
      reps: s.reps + 1,
      lapses: s.lapses + (rating == FsrsRating.again && !s.isNew ? 1 : 0),
      lastReviewAt: at,
    );
    // Again = relearn in this session (due immediately), matching the
    // app's previous Leitner behaviour of re-queueing failed cards.
    final interval = rating == FsrsRating.again
        ? 0.0
        : intervalFor(next.stability).roundToDouble();
    return FsrsResult(
      state: next,
      dueAt: at.add(Duration(days: interval.round())),
      intervalDays: interval,
      retrievabilityBefore: rBefore,
    );
  }

  /// Interval each rating would schedule, for rating-button labels.
  Map<FsrsRating, Duration> previewIntervals(FsrsState s, {DateTime? now}) => {
    for (final r in FsrsRating.values)
      r: Duration(days: review(s, r, now: now).intervalDays.round()),
  };

  /// Migrate a legacy Leitner card (box 0..4, intervals 0/1/3/7/16 days)
  /// to an FSRS state. A never-studied card stays new.
  static FsrsState fromLeitner({
    required int box,
    required int correctCount,
    required int wrongCount,
    required DateTime dueAt,
  }) {
    const intervals = [0, 1, 3, 7, 16];
    final total = correctCount + wrongCount;
    if (total == 0 && box == 0) return const FsrsState();
    final b = box.clamp(0, intervals.length - 1);
    final accuracy = total == 0 ? 0.5 : correctCount / total;
    return FsrsState(
      // Stability ≈ the interval the card was already surviving.
      stability: math.max(0.5, intervals[b].toDouble()),
      difficulty: (5 + (0.5 - accuracy) * 4).clamp(1.0, 10.0),
      reps: total,
      lapses: wrongCount,
      lastReviewAt: dueAt.subtract(Duration(days: intervals[b])),
    );
  }

  /// Leitner box that best mirrors a stability, kept in sync so older
  /// UI / exports that read `box` stay meaningful.
  static int boxForStability(double stability, FsrsRating? lastRating) {
    if (lastRating == FsrsRating.again) return 0;
    // Boundaries are geometric means of adjacent Leitner intervals
    // (0/1/3/7/16 days), so a first "good" review lands in box 1
    // exactly as the old Leitner scheduling did.
    if (stability < 1) return 0;
    if (stability < 4.6) return 1;
    if (stability < 10.6) return 2;
    if (stability < 25) return 3;
    return 4;
  }
}
