// Espejo exacto del estado `S` de la PWA (tuki-speak, main 6c96a03c).
//
// Fuentes:
// - `src/main.js:558` (`freshState` base) + envoltorios de `freshState`
//   (`main.js:2147` v2.4: summaries/interviews/challenges/hard/convoItems;
//   `main.js:2371` v2.5: tc; `main.js:2510` v2.7: pd) y `ensure24`
//   (`main.js:2136-2146`, añade `mt`).
// - `src/state.js:15-18` (`DEFAULT_SETTINGS`).
// - `src/account.js:75` (`LOCK_FIELDS`) y `src/main.js:2283`
//   (`SECRET_KEYS = [geminiKey, openaiKey, azureKey]`).
//
// Reglas del modelo:
// - `v` es 2 (migración v1→v2 en `src/state.js:24-33`).
// - `settings` NUNCA contiene claves API: `geminiKey`, `openaiKey` ni
//   `azureKey`. Se eliminan al parsear (`fromJson`) y al serializar
//   (`toJson`). La PWA sí las guarda en `S.settings` (cifradas aparte con
//   PBKDF2/AES-GCM, `src/account.js:75-92`); Flutter no replica ese esquema
//   (PLAN-001 §E.5: fuera de F0) y por tanto no las persiste en absoluto.
// - `azureRegion` NO es clave secreta (H01-09, resuelto 2026-11-24 por
//   Jonathan): `SECRET_KEYS` (`main.js:2283`) son solo las tres de arriba;
//   `azureRegion` solo está en `LOCK_FIELDS` (`account.js:75`) y la PWA
//   la excluye SOLO del documento `data/settings` en la nube (vía
//   `cloudSettings`, `account.js:169`). En local (`fromJson`/`toJson`,
//   migración) `azureRegion` SE PRESERVA; la exclusión de la nube vive
//   en `settingsForCloud` (`lib/core/sync/sync_firestore.dart`).
// - Campos desconocidos del JSON se preservan opacos en `unknownFields` y
//   se re-emiten en `toJson` (riesgo R-F0-18: no borrar `tc/pd/summaries/…`
//   ni ningún campo futuro al reescribir el blob).
// - `placement` es `null`, `'skipped'`/`'legacy'` o un mapa
//   `{date, start, score}` (`src/ui.js:1415-1423`); por eso es `Object?`.
// - Los valores dependientes del reloj (`heartTs`, `mt`) son 0 en el
//   constructor por defecto; `UserProgress.fresh()` usa la hora actual
//   (como `freshState()` + `ensure24` en la PWA).
// - `recordVoice` por defecto es `true` aquí; en la PWA es
//   `!/Android/i.test(navigator.userAgent)` (`src/state.js:16`), una
//   comprobación de plataforma que no existe en el modelo puro.

import 'package:json_annotation/json_annotation.dart';

part 'user_progress.g.dart';

/// Claves de `settings` que nunca se guardan (ver cabecera).
/// Solo `SECRET_KEYS` (`src/main.js:2283`); `azureRegion` NO está aquí
/// (H01-09): se preserva en local y solo se excluye de `data/settings`
/// en la nube (ver `settingsForCloud` en `lib/core/sync/`).
const List<String> secretSettingKeys = <String>[
  'geminiKey',
  'openaiKey',
  'azureKey',
];

/// `DEFAULT_SETTINGS` (`src/state.js:15-18`) SIN las tres claves secretas.
const Map<String, dynamic> defaultProgressSettings = <String, dynamic>{
  'rate': 0.9,
  'goal': 20,
  'sound': true,
  'autoplay': true,
  'threshold': 75,
  'recordVoice': true,
  'voice': '',
  'freeMode': false,
  'learnerLevel': 'novice',
  'model': 'gemini-2.5-flash',
  'accent': 'en-US',
  'ttsEngine': 'auto',
  'azureVoice': 'en-US-JennyNeural',
  'openaiModel': 'gpt-4o-mini',
  'openaiVoice': 'marin',
  'openaiTtsModel': 'gpt-4o-mini-tts',
  'realtimeModel': 'gpt-realtime',
  'chatProvider': 'gemini',
  'liveModel': 'gemini-3.1-flash-live-preview',
  'liveVoice': 'Kore',
  'tukiVoiceEs': '',
  'tukiVoiceEn': '',
  'theme': 'auto',
  'fontScale': 1,
  'contrast': false,
  'reduceMotion': false,
  'haptics': true,
  'remindOn': false,
  'remindTime': '19:00',
  'customScenarios': <dynamic>[],
  'livePronOptIn': false,
  'tukiVisible': true,
  'tukiGreeting': true,
  // Añadidos por los `ensure*` de la PWA, no por DEFAULT_SETTINGS:
  'autoSummary': true, // ensure24, main.js:2144
  'tcVoice': true, // ensure25, ui.js:1644
};

/// Nombres JSON conocidos; todo lo demás va a [UserProgress.unknownFields].
const Set<String> _knownKeys = <String>{
  'v',
  'xp',
  'coins',
  'streak',
  'bestStreak',
  'freezes',
  'hearts',
  'heartTs',
  'reviewed',
  'chats',
  'lives',
  'spoken',
  'sessions',
  'lastDay',
  'placement',
  'placementFree',
  'chatProfile',
  'mt',
  'fix251',
  'done',
  'unitsDone',
  'deck',
  'snd',
  'ear',
  'wd',
  'ph',
  'days',
  'stories',
  'radio',
  'badges',
  'quests',
  'plans',
  'challenges',
  'hard',
  'chests',
  'tukiSkin',
  'settings',
  'summaries',
  'interviews',
  'convoItems',
  'sumPending',
  'tc',
  'pd',
};

@JsonSerializable()
class UserProgress {
  /// Versión del esquema del blob (`v: 2`, `src/state.js:24-33`).
  final int v;

  final int xp;
  final int coins;
  final int streak;
  final int bestStreak;

  /// Protectores de racha (máx. 2, `src/main.js:1751,1838-1839`).
  final int freezes;

  /// Vidas (máx. 5) y marca temporal de regeneración (30 min).
  final int hearts;
  final int heartTs;

  final int reviewed;
  final int chats;
  final int lives;
  final int spoken;
  final int sessions;

  /// Último día con actividad (`YYYY-MM-DD`) o `null`.
  final String? lastDay;

  /// `null`, `'skipped'`/`'legacy'` o `{date, start, score}`.
  final Object? placement;

  /// Resultado de la prueba de nivel libre (`placementFree`, P11).
  final Map<String, dynamic>? placementFree;

  /// Nota de perfil del chat (P10) o `null`.
  final String? chatProfile;

  /// Marca temporal (ms) del último cambio de ajustes (`main.js:2286`).
  final int mt;

  /// Marcador de la migración v2.5.1 (`ensure251`, `ui.js:2008-2017`).
  final int fix251;

  /// `done[lessonId] = {times, best, last, placed?}` (`main.js:746-747`).
  final Map<String, dynamic> done;

  /// `unitsDone[unitId] = ms` (primera vez que se completa, `main.js:764-769`).
  final Map<String, dynamic> unitsDone;

  /// Mazo SM-2: claves `w:`/`s:`/`hw:` (`src/state.js:78-79`).
  final Map<String, dynamic> deck;

  /// `snd[soundId] = [{t, s}]`, cap 40 (`src/state.js:68-69`).
  final Map<String, dynamic> snd;

  /// `ear[soundId] = {r, w}` (`src/state.js:74`).
  final Map<String, dynamic> ear;

  /// `wd[palabra] = {n, sum, last, t, disp, sid?}` (`src/state.js:71-73`).
  final Map<String, dynamic> wd;

  /// `ph[fonema] = {n, sum}`, solo motor Azure (`src/state.js:85-86`).
  final Map<String, dynamic> ph;

  /// `days[dayKey] = {xp, n, sum, sec?}` (`src/state.js:66`).
  final Map<String, dynamic> days;

  /// `stories[sId] = {done, correct, total, t}` (`src/ui.js:3338-3339`).
  final Map<String, dynamic> stories;

  /// `radio[rId] = {done, correct, total, t}` (`src/ui.js:3388`).
  final Map<String, dynamic> radio;

  /// `badges[badgeId] = timestamp`.
  final Map<String, dynamic> badges;

  /// `quests[dayKey_q1|q2|q3] = 1`.
  final Map<String, dynamic> quests;

  /// Planes por día (`plans[dayKey]`).
  final Map<String, dynamic> plans;

  /// Retos (`challenges`, v2.4).
  final Map<String, dynamic> challenges;

  /// Palabras difíciles (`hard`, v2.4).
  final Map<String, dynamic> hard;

  /// Cofres (`chests.dailyClaimed = dayKey` o `null`).
  final Map<String, dynamic> chests;

  /// Aspecto de Tuki (`{hat, outfit, hand, plumage, owned}`).
  final Map<String, dynamic> tukiSkin;

  /// Ajustes SIN claves secretas (ver cabecera).
  final Map<String, dynamic> settings;

  /// Resúmenes de conversación (v2.4), máx. 60 en fusión.
  final List<dynamic> summaries;

  /// Entrevistas simuladas (v2.4), máx. 30 en fusión.
  final List<dynamic> interviews;

  /// Ítems de vocabulario de conversación (v2.4), máx. 60 en fusión.
  final List<dynamic> convoItems;

  /// Resúmenes pendientes (v2.5.1), máx. 10 en fusión.
  final List<dynamic> sumPending;

  /// Traduce y completa: `{items, ai, sessions, xp, ok, first}` (v2.5).
  final Map<String, dynamic> tc;

  /// Práctica diaria: `{days, recent, best}` (v2.7).
  final Map<String, dynamic> pd;

  /// Campos del JSON no modelados: se preservan opacos (R-F0-18).
  @JsonKey(includeFromJson: false, includeToJson: false)
  final Map<String, dynamic> unknownFields;

  const UserProgress({
    this.v = 2,
    this.xp = 0,
    this.coins = 50,
    this.streak = 0,
    this.bestStreak = 0,
    this.freezes = 0,
    this.hearts = 5,
    this.heartTs = 0,
    this.reviewed = 0,
    this.chats = 0,
    this.lives = 0,
    this.spoken = 0,
    this.sessions = 0,
    this.lastDay,
    this.placement,
    this.placementFree,
    this.chatProfile,
    this.mt = 0,
    this.fix251 = 0,
    this.done = const <String, dynamic>{},
    this.unitsDone = const <String, dynamic>{},
    this.deck = const <String, dynamic>{},
    this.snd = const <String, dynamic>{},
    this.ear = const <String, dynamic>{},
    this.wd = const <String, dynamic>{},
    this.ph = const <String, dynamic>{},
    this.days = const <String, dynamic>{},
    this.stories = const <String, dynamic>{},
    this.radio = const <String, dynamic>{},
    this.badges = const <String, dynamic>{},
    this.quests = const <String, dynamic>{},
    this.plans = const <String, dynamic>{},
    this.challenges = const <String, dynamic>{},
    this.hard = const <String, dynamic>{},
    this.chests = const <String, dynamic>{'dailyClaimed': null},
    this.tukiSkin = const <String, dynamic>{
      'hat': 'none',
      'outfit': 'none',
      'hand': 'none',
      'plumage': 'classic',
      'owned': <dynamic>[
        'hat:none',
        'outfit:none',
        'hand:none',
        'plumage:classic',
      ],
    },
    this.settings = defaultProgressSettings,
    this.summaries = const <dynamic>[],
    this.interviews = const <dynamic>[],
    this.convoItems = const <dynamic>[],
    this.sumPending = const <dynamic>[],
    this.tc = const <String, dynamic>{
      'items': <String, dynamic>{},
      'ai': <dynamic>[],
      'sessions': 0,
      'xp': 0,
      'ok': 0,
      'first': 0,
    },
    this.pd = const <String, dynamic>{
      'days': <String, dynamic>{},
      'recent': <dynamic>[],
      'best': 0,
    },
    this.unknownFields = const <String, dynamic>{},
  });

  /// Estado nuevo, equivalente a `freshState()` + `ensure24/25/27` de la PWA.
  factory UserProgress.fresh() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return UserProgress(heartTs: now, mt: now);
  }

  /// Parsea JSON de la PWA: funde `settings` sobre los valores por defecto
  /// (como `load()`, `src/state.js:44`), elimina las claves secretas y
  /// guarda aparte cualquier clave desconocida.
  factory UserProgress.fromJson(Map<String, dynamic> json) {
    final copy = Map<String, dynamic>.from(json);
    final rawSettings = copy['settings'];
    final mergedSettings = Map<String, dynamic>.from(defaultProgressSettings);
    if (rawSettings is Map) {
      for (final entry in rawSettings.entries) {
        mergedSettings[entry.key.toString()] = entry.value;
      }
    }
    for (final key in secretSettingKeys) {
      mergedSettings.remove(key);
    }
    copy['settings'] = mergedSettings;
    final unknown = <String, dynamic>{
      for (final entry in json.entries)
        if (!_knownKeys.contains(entry.key)) entry.key: entry.value,
    };
    return _$UserProgressFromJson(copy).copyWith(unknownFields: unknown);
  }

  /// Serializa como `S`: incluye `null`s (`placement`, `lastDay`,
  /// `chatProfile`) como `JSON.stringify(S)` y re-emite los campos
  /// desconocidos. Nunca emite claves secretas en `settings`.
  Map<String, dynamic> toJson() {
    final out = _$UserProgressToJson(this);
    final cleanSettings = Map<String, dynamic>.from(settings);
    for (final key in secretSettingKeys) {
      cleanSettings.remove(key);
    }
    out['settings'] = cleanSettings;
    out.addAll(unknownFields);
    return out;
  }

  UserProgress copyWith({
    int? v,
    int? xp,
    int? coins,
    int? streak,
    int? bestStreak,
    int? freezes,
    int? hearts,
    int? heartTs,
    int? reviewed,
    int? chats,
    int? lives,
    int? spoken,
    int? sessions,
    String? lastDay,
    Object? placement,
    Map<String, dynamic>? placementFree,
    String? chatProfile,
    int? mt,
    int? fix251,
    Map<String, dynamic>? done,
    Map<String, dynamic>? unitsDone,
    Map<String, dynamic>? deck,
    Map<String, dynamic>? snd,
    Map<String, dynamic>? ear,
    Map<String, dynamic>? wd,
    Map<String, dynamic>? ph,
    Map<String, dynamic>? days,
    Map<String, dynamic>? stories,
    Map<String, dynamic>? radio,
    Map<String, dynamic>? badges,
    Map<String, dynamic>? quests,
    Map<String, dynamic>? plans,
    Map<String, dynamic>? challenges,
    Map<String, dynamic>? hard,
    Map<String, dynamic>? chests,
    Map<String, dynamic>? tukiSkin,
    Map<String, dynamic>? settings,
    List<dynamic>? summaries,
    List<dynamic>? interviews,
    List<dynamic>? convoItems,
    List<dynamic>? sumPending,
    Map<String, dynamic>? tc,
    Map<String, dynamic>? pd,
    Map<String, dynamic>? unknownFields,
  }) {
    return UserProgress(
      v: v ?? this.v,
      xp: xp ?? this.xp,
      coins: coins ?? this.coins,
      streak: streak ?? this.streak,
      bestStreak: bestStreak ?? this.bestStreak,
      freezes: freezes ?? this.freezes,
      hearts: hearts ?? this.hearts,
      heartTs: heartTs ?? this.heartTs,
      reviewed: reviewed ?? this.reviewed,
      chats: chats ?? this.chats,
      lives: lives ?? this.lives,
      spoken: spoken ?? this.spoken,
      sessions: sessions ?? this.sessions,
      lastDay: lastDay ?? this.lastDay,
      placement: placement ?? this.placement,
      placementFree: placementFree ?? this.placementFree,
      chatProfile: chatProfile ?? this.chatProfile,
      mt: mt ?? this.mt,
      fix251: fix251 ?? this.fix251,
      done: done ?? this.done,
      unitsDone: unitsDone ?? this.unitsDone,
      deck: deck ?? this.deck,
      snd: snd ?? this.snd,
      ear: ear ?? this.ear,
      wd: wd ?? this.wd,
      ph: ph ?? this.ph,
      days: days ?? this.days,
      stories: stories ?? this.stories,
      radio: radio ?? this.radio,
      badges: badges ?? this.badges,
      quests: quests ?? this.quests,
      plans: plans ?? this.plans,
      challenges: challenges ?? this.challenges,
      hard: hard ?? this.hard,
      chests: chests ?? this.chests,
      tukiSkin: tukiSkin ?? this.tukiSkin,
      settings: settings ?? this.settings,
      summaries: summaries ?? this.summaries,
      interviews: interviews ?? this.interviews,
      convoItems: convoItems ?? this.convoItems,
      sumPending: sumPending ?? this.sumPending,
      tc: tc ?? this.tc,
      pd: pd ?? this.pd,
      unknownFields: unknownFields ?? this.unknownFields,
    );
  }
}
