// Tarjeta `order` (F1-6, PLAN-001 §B.1; RENDER.order, `src/lessons.js:356`).
//
// Fichas con las palabras de la frase + 2 distractores del pool (las
// demás frases de la lección). Tocar una ficha la sube a la línea de
// respuesta (y la escucha, como la PWA); tocarla en la línea la
// devuelve al banco. «Comprobar» envía la lista de fichas en orden;
// la corrección es la frase exacta (`checkEarAnswer`: tokens
// normalizados en orden). Un distractor en la selección es fallo
// (los tokens no coinciden con el objetivo).
//
// Las fichas se barajan en la tarjeta (presentación, como el barajado
// de opciones del quiz en el Bloc): el motor no prepara fichas. El
// estado local se reinicia en [didUpdateWidget] al cambiar de
// ejercicio o al reencolarse tras un fallo. Sin lógica de negocio:
// la tarjeta no puntúa, solo ordena y envía.

import 'dart:math';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:tukispeak/core/audio/voice_audio_cache.dart';
import 'package:tukispeak/features/lesson/domain/exercise.dart';
import 'package:tukispeak/features/lesson/presentation/lesson_bloc.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Palabras crudas de una frase (con su puntuación y caja originales,
/// como se muestran en las fichas).
List<String> _rawWords(String text) {
  return text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
}

/// Token normalizado de una palabra (minúsculas, sin puntuación), como
/// el `_tokens` del motor: así se comparan objetivo y distractores.
String _tokenOf(String word) {
  return word.toLowerCase().replaceAll(RegExp("[¿¡?!.,;:\"()\\[\\]]"), '');
}

/// Ordenar palabras/frases (`order`, paso 8 de `novice-greetings`).
class OrderCard extends StatefulWidget {
  const OrderCard({
    required this.exercise,
    this.feedback,
    this.checking = false,
    super.key,
  });

  /// Ejercicio presentado (`data['text']` objetivo, `data['pool']`).
  final Exercise exercise;

  /// Feedback del ejercicio, o `null` mientras se ordena.
  final Feedback? feedback;

  /// `true` mientras el Bloc comprueba la respuesta.
  final bool checking;

  @override
  State<OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends State<OrderCard> {
  /// Fichas del banco (palabras objetivo + 2 distractores, barajadas).
  late List<String> _tiles;

  /// Índices de [_tiles] elegidos, en el orden tocado (índices, no
  /// palabras: la misma palabra puede repetirse en la frase).
  List<int> _selected = [];

  @override
  void initState() {
    super.initState();
    _tiles = _buildTiles(widget.exercise);
  }

  @override
  void didUpdateWidget(OrderCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Ejercicio nuevo, o el mismo reencolado tras el feedback: las
    // fichas se vuelven a barajar y la selección se limpia.
    if (!identical(widget.exercise, oldWidget.exercise) ||
        (oldWidget.feedback != null && widget.feedback == null)) {
      _tiles = _buildTiles(widget.exercise);
      _selected = [];
    }
  }

  /// Palabras objetivo + 2 distractores del pool, barajadas (PWA:
  /// `distract = shuffle(pool sin objetivo).slice(0, 2)`).
  List<String> _buildTiles(Exercise exercise) {
    final text = exercise.data['text']?.toString() ?? '';
    final target = _rawWords(text);
    final targetTokens = target.map(_tokenOf).toSet();
    final pool = exercise.data['pool'];
    final candidates = <String>[];
    final seen = <String>{};
    if (pool is List) {
      for (final entry in pool) {
        for (final word in _rawWords(entry.toString())) {
          final token = _tokenOf(word);
          if (token.isEmpty || targetTokens.contains(token)) continue;
          if (seen.add(token)) candidates.add(word);
        }
      }
    }
    candidates.shuffle(Random());
    final tiles = [...target, ...candidates.take(2)];
    tiles.shuffle(Random());
    return tiles;
  }

  bool get _locked => widget.feedback != null || widget.checking;

  @override
  Widget build(BuildContext context) {
    final text = widget.exercise.data['text']?.toString() ?? '';
    final meaning = widget.exercise.data['es']?.toString() ?? '';
    final bank = _tiles.indexed
        .where((entry) => !_selected.contains(entry.$1))
        .toList();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            Es419.orderHeader,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(Es419.orderHint, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Text(Es419.orderTitle, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                icon: const Text('🔊'),
                tooltip: Es419.lessonListen,
                onPressed: () =>
                    context.read<VoiceAudioCache>().speak(text, rate: 0.9),
              ),
              IconButton(
                icon: const Text('🐢'),
                tooltip: Es419.lessonListenSlow,
                onPressed: () =>
                    context.read<VoiceAudioCache>().speak(text, rate: 0.54),
              ),
              if (meaning.isNotEmpty)
                Expanded(
                  child: Text(
                    meaning,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(12),
            ),
            child: _selected.isEmpty
                ? Text(
                    Es419.orderEmpty,
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _selected
                        .map(
                          (index) => OutlinedButton(
                            onPressed: _locked
                                ? null
                                : () => setState(() => _selected.remove(index)),
                            child: Text(_tiles[index]),
                          ),
                        )
                        .toList(),
                  ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: bank
                .map(
                  (entry) => OutlinedButton(
                    onPressed: _locked
                        ? null
                        : () {
                            context.read<VoiceAudioCache>().speak(entry.$2);
                            setState(() => _selected.add(entry.$1));
                          },
                    child: Text(entry.$2),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
          if (widget.feedback == null)
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _selected.isEmpty || widget.checking
                    ? null
                    : () => context.read<LessonBloc>().add(
                        AnswerSubmitted(
                          answer: _selected
                              .map((index) => _tiles[index])
                              .toList(),
                        ),
                      ),
                child: const Text(Es419.lessonCheck),
              ),
            ),
        ],
      ),
    );
  }
}
