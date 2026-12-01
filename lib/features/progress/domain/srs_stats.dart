// Estadísticas SRS y cola de repaso: port puro de la PWA.
//
// DOMINIO PURO: sin imports de Flutter, sin E/S. Trabaja sobre el
// `deck` (`Map<String, dynamic>`, claves `w:`/`s:`/`hw:`) tal como
// vive en [UserProgress.deck].
//
// Fuentes (tuki-speak, main 6c96a03c):
// - `dueCards()` (`src/state.js:87`): tarjetas con `due <= ahora`.
// - `srsStats()` (`src/ui.js:2953-2958`): `{total, due, learn, mature}`
//   con `learn: reps < 3` y `mature: reps >= 3`.
// - Cola de repaso (`src/main.js:1623-1626`): si hay vencidas, se
//   barajan y se toman 20; si no hay vencidas, las 10 tarjetas con
//   `ef` más bajo (desempate por `due` más antiguo) y luego también
//   se barajan y se cortan a 20.
//
// Identidad de la tarjeta (R-F2-20): la clave COMPLETA del mazo
// (`w:/s:/hw:` + texto) es la identidad. El inglés NO es clave
// única: el mismo texto en inglés puede aparecer en dos lecciones
// con claves distintas, y cada clave es una tarjeta distinta.

import 'dart:math';

import 'package:tukispeak/features/progress/domain/sm2.dart';

/// Máximo de tarjetas por sesión de repaso
/// (`shuffle(q).slice(0, 20)`, `src/main.js:1626`).
const int reviewSessionMaxCards = 20;

/// Tarjetas del fallback cuando no hay vencidas
/// (`.slice(0, 10)`, `src/main.js:1624`).
const int reviewFallbackCount = 10;

/// Una tarjeta del mazo con su clave: la clave completa es la
/// identidad (R-F2-20); el [card] lleva `en`/`es`/`kind`/`lesson` en
/// [SrsCard.extra].
class DeckEntry {
  const DeckEntry({required this.key, required this.card});

  /// Clave del mazo (`w:…`, `s:…` o `hw:…`).
  final String key;

  /// Tarjeta SM-2.
  final SrsCard card;

  // `SrsCard` no define `==`: se comparan sus campos uno a uno.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeckEntry &&
          key == other.key &&
          card.reps == other.card.reps &&
          card.interval == other.card.interval &&
          card.due == other.card.due &&
          card.ef == other.card.ef &&
          card.lapses == other.card.lapses;

  @override
  int get hashCode => Object.hash(
    key,
    card.reps,
    card.interval,
    card.due,
    card.ef,
    card.lapses,
  );
}

/// Estadísticas del mazo (`srsStats`, `src/ui.js:2953-2958`).
class SrsStats {
  const SrsStats({
    required this.total,
    required this.due,
    required this.learn,
    required this.mature,
  });

  /// Tarjetas totales del mazo.
  final int total;

  /// Tarjetas vencidas (`due <= ahora`).
  final int due;

  /// Tarjetas en aprendizaje (`reps < 3`).
  final int learn;

  /// Tarjetas maduras (`reps >= 3`).
  final int mature;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SrsStats &&
          total == other.total &&
          due == other.due &&
          learn == other.learn &&
          mature == other.mature;

  @override
  int get hashCode => Object.hash(total, due, learn, mature);
}

/// Todas las entradas del mazo como [DeckEntry].
///
/// Las entradas cuyo valor no es un mapa se saltan (mazo corrupto:
/// nunca rompen la sesión; la PWA las trataría como tarjetas con
/// `due`/`reps` indefinidos).
List<DeckEntry> deckEntries(Map<String, dynamic> deck) {
  final out = <DeckEntry>[];
  for (final entry in deck.entries) {
    final value = entry.value;
    if (value is! Map) continue;
    out.add(
      DeckEntry(
        key: entry.key,
        card: SrsCard.fromJson(Map<String, dynamic>.from(value)),
      ),
    );
  }
  return out;
}

/// Tarjetas vencidas: `due <= nowMs` (`dueCards`, `src/state.js:87`).
List<DeckEntry> dueCards(Map<String, dynamic> deck, int nowMs) {
  return deckEntries(deck).where((entry) => entry.card.due <= nowMs).toList();
}

/// Estadísticas del mazo (`srsStats`, `src/ui.js:2953-2958`).
SrsStats srsStats(Map<String, dynamic> deck, int nowMs) {
  final all = deckEntries(deck);
  return SrsStats(
    total: all.length,
    due: all.where((entry) => entry.card.due <= nowMs).length,
    learn: all.where((entry) => entry.card.reps < 3).length,
    mature: all.where((entry) => entry.card.reps >= 3).length,
  );
}

/// Cola de una sesión de repaso (`startReview`, `src/main.js:1623-1626`).
///
/// - Si hay tarjetas vencidas: se barajan y se toman como máximo
///   [reviewSessionMaxCards] (20).
/// - Si no hay vencidas: las [reviewFallbackCount] (10) tarjetas con
///   `ef` más bajo (desempate: `due` más antiguo) y luego también se
///   barajan (`shuffle(q)` se aplica a ambos casos en la PWA).
///
/// [random] permite un barajado determinista en tests; sin él se usa
/// el aleatorio por defecto.
List<DeckEntry> buildReviewQueue(
  Map<String, dynamic> deck,
  int nowMs, {
  Random? random,
}) {
  final due = dueCards(deck, nowMs);
  final List<DeckEntry> queue;
  if (due.isNotEmpty) {
    queue = List<DeckEntry>.of(due);
  } else {
    final all = deckEntries(deck)
      ..sort((a, b) {
        final byEf = a.card.ef.compareTo(b.card.ef);
        if (byEf != 0) return byEf;
        return a.card.due.compareTo(b.card.due);
      });
    queue = all.take(reviewFallbackCount).toList();
  }
  queue.shuffle(random);
  return queue.take(reviewSessionMaxCards).toList();
}
