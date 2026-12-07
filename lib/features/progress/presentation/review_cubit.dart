// Sesión de repaso SRS (I-F2-05).
//
// Conduce la sesión desde un [UserProgress] + [ProgressCubit]
// inyectado: solo lee el estado del [ProgressCubit] y escribe con
// su `update()` público. NO modifica `progress_cubit.dart`.
//
// Port de la sesión de repaso de la PWA
// (`src/main.js:1623-1654`, tuki-speak, main 6c96a03c):
// - Cola: `buildReviewQueue` (vencidas barajadas, máx. 20; si no hay
//   vencidas, 10 con `ef` más bajo).
// - Al responder (`main.js:1654`): `sm2(card, q)`, `reviewed++` por
//   tarjeta respondida y `q < 3` reencola la tarjeta al final.
// - Al vaciarse la cola (`main.js:1634`): `+5 XP` exactos VÍA
//   `addXP` (`ProgressCubit.addXp`, I-F2-06): el XP suma en
//   `days[hoy]` y actualiza la racha, como en la PWA. Antes (I-F2-05)
//   el +5 XP se sumaba solo a `xp`, sin días ni racha (divergencia
//   resuelta en I-F2-06).
//
// Los botones de la UI ofrecen q = 1/3/4/5 (`main.js:1653`); q = 2
// existe solo por voz (`src/lessons.js:660`: `pct >= threshold ? 4
// : 2`) y [answer] lo acepta por eso. q fuera de 1..5 lanza
// [ArgumentError] (la PWA no valida; aquí la validación protege el
// `sm2` de llamadas de voz con un valor inválido).

import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:tukispeak/features/progress/domain/sm2.dart';
import 'package:tukispeak/features/progress/domain/srs_stats.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';

/// XP al terminar una sesión de repaso (`addXP(5)`,
/// `src/main.js:1634`).
const int reviewSessionXp = 5;

/// Fase de la sesión de repaso.
enum ReviewStatus {
  /// Sin tarjetas para repasar (mazo vacío).
  empty,

  /// Sesión en curso.
  active,

  /// Cola vacía: sesión terminada, resumen disponible.
  finished,
}

/// Estado de la sesión de repaso.
class ReviewState {
  const ReviewState({
    required this.status,
    this.current,
    this.remaining = 0,
    this.answered = 0,
    this.total = 0,
    this.xpEarned = 0,
  });

  /// Sin tarjetas: estado inicial cuando el mazo está vacío.
  const ReviewState.empty() : this(status: ReviewStatus.empty);

  /// Fase de la sesión.
  final ReviewStatus status;

  /// Tarjeta actual, o `null` si no hay sesión en curso.
  final DeckEntry? current;

  /// Tarjetas que quedan en la cola, incluida la actual.
  final int remaining;

  /// Respuestas dadas en esta sesión (cada respuesta cuenta, también
  /// la de una tarjeta que se reencola: `R.n++`, `main.js:1654`).
  final int answered;

  /// Tamaño de la cola al empezar la sesión.
  final int total;

  /// XP ganado al terminar la sesión (0 durante la sesión, 5 al
  /// terminar).
  final int xpEarned;

  ReviewState copyWith({
    ReviewStatus? status,
    DeckEntry? current,
    bool clearCurrent = false,
    int? remaining,
    int? answered,
    int? total,
    int? xpEarned,
  }) {
    return ReviewState(
      status: status ?? this.status,
      current: clearCurrent ? null : (current ?? this.current),
      remaining: remaining ?? this.remaining,
      answered: answered ?? this.answered,
      total: total ?? this.total,
      xpEarned: xpEarned ?? this.xpEarned,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReviewState &&
          status == other.status &&
          current == other.current &&
          remaining == other.remaining &&
          answered == other.answered &&
          total == other.total &&
          xpEarned == other.xpEarned;

  @override
  int get hashCode =>
      Object.hash(status, current, remaining, answered, total, xpEarned);
}

/// Cubit de la sesión de repaso (D-01: Cubit para estados simples).
class ReviewCubit extends Cubit<ReviewState> {
  /// Construye la cola desde el estado actual de [progressCubit].
  ///
  /// [nowMs] permite fijar el instante en tests; por defecto, la
  /// hora actual. [random] permite un barajado determinista en tests.
  ReviewCubit({
    required ProgressCubit progressCubit,
    int Function()? nowMs,
    Random? random,
  }) : _progressCubit = progressCubit,
       _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
       super(const ReviewState.empty()) {
    final queue = buildReviewQueue(
      progressCubit.state.deck,
      _nowMs(),
      random: random,
    );
    if (queue.isEmpty) {
      emit(const ReviewState.empty());
      return;
    }
    _queue = queue.sublist(1);
    emit(
      ReviewState(
        status: ReviewStatus.active,
        current: queue.first,
        remaining: queue.length,
        total: queue.length,
      ),
    );
  }

  final ProgressCubit _progressCubit;
  final int Function() _nowMs;

  /// Cola restante después de la tarjeta actual.
  var _queue = <DeckEntry>[];

  /// Responde la tarjeta actual con calidad [quality] (1..5).
  ///
  /// - Aplica `sm2(card, q, nowMs)` y guarda la tarjeta en el mazo.
  /// - `reviewed++` por tarjeta respondida (`main.js:1654`).
  /// - `q < 3` reencola la tarjeta al final (`main.js:1654`).
  /// - Si la cola se vacía: `+5 XP` vía `addXP`
  ///   (`ProgressCubit.addXp`, `main.js:1634` + `main.js:1744-1760`:
  ///   suma en `days[hoy]` y actualiza la racha) y estado
  ///   [ReviewStatus.finished] con el resumen.
  ///
  /// Sin sesión en curso no hace nada. Cada respuesta persiste con
  /// UN solo `updateWithBadges()` del [ProgressCubit].
  Future<void> answer(int quality) async {
    if (quality < 1 || quality > 5) {
      throw ArgumentError.value(
        quality,
        'quality',
        'Debe estar entre 1 y 5 (q=2 solo por voz).',
      );
    }
    final current = state.current;
    if (current == null || state.status != ReviewStatus.active) return;

    final now = _nowMs();
    final updated = sm2(current.card, quality, nowMs: now);
    final progress = _progressCubit.state;
    final deck = Map<String, dynamic>.from(progress.deck);
    deck[current.key] = updated.toJson();
    final answered = state.answered + 1;

    final rest = List<DeckEntry>.of(_queue);
    if (quality < 3) {
      rest.add(DeckEntry(key: current.key, card: updated));
    }
    if (rest.isEmpty) {
      _queue = const [];
      // +5 XP vía addXP (I-F2-06): días + racha, no solo `xp`.
      await _progressCubit.addXp(
        reviewSessionXp,
        base: progress.copyWith(deck: deck, reviewed: progress.reviewed + 1),
        nowMs: now,
      );
      emit(
        state.copyWith(
          status: ReviewStatus.finished,
          clearCurrent: true,
          remaining: 0,
          answered: answered,
          xpEarned: reviewSessionXp,
        ),
      );
      return;
    }
    final next = rest.removeAt(0);
    _queue = rest;
    await _progressCubit.updateWithBadges(
      progress.copyWith(deck: deck, reviewed: progress.reviewed + 1),
      nowMs: now,
    );
    emit(
      state.copyWith(
        current: next,
        remaining: rest.length + 1,
        answered: answered,
      ),
    );
  }
}
