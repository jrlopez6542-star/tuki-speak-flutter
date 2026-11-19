/// Textos de la interfaz en español es-419 (F0).
///
/// TODOS los textos de UI de las pantallas viven aquí; ningún widget usa
/// strings literales. Los mensajes de error se portan de `errES`
/// (PWA: `src/ui.js:1094-1102`).
class Es419 {
  const Es419._();

  // ---- App ----
  static const String appTitle = 'Tuki Speak';
  static const String appTagline = 'Pronunciación en inglés gratis';
  static const String appVersion = '0.1.0+1';
  static const String applicationId = 'com.tuki.tukispeak';

  // ---- Navegación ----
  static const String navHome = 'Inicio';
  static const String navLearn = 'Aprender';
  static const String navTutor = 'Tutor IA';
  static const String navProfile = 'Perfil';

  // ---- Inicio ----
  static const String homeTitle = '¡Hola, soy Tuki!';
  static const String homeSubtitle =
      'Vamos a practicar inglés juntos, paso a paso.';
  static const String greetingMorning = 'Buenos días';
  static const String greetingAfternoon = 'Buenas tardes';
  static const String greetingEvening = 'Buenas noches';
  static const String homeSummaryTitle = 'Tu progreso';
  static const String homeSummaryEmpty =
      'Aún no hay progreso. ¡Empieza tu primera lección!';
  static const String homeStartLearning = 'Empezar a aprender';

  // ---- Aprender ----
  static const String learnTitle = 'Aprender';
  static const String learnSubtitle =
      'Elige una unidad para ver sus lecciones.';
  static const String learnComingSoon = 'Próximamente';
  static String learnLessonCount(int n) =>
      n == 1 ? '1 lección' : '$n lecciones';
  static String learnUnitMeta(int lessonCount, {bool hasPlayable = false}) =>
      hasPlayable
      ? learnLessonCount(lessonCount)
      : '${learnLessonCount(lessonCount)} · $learnComingSoon';

  /// Acción de la única lección jugable en F1 (I-F1-08): abre
  /// `novice-greetings`. Las demás lecciones muestran [learnComingSoon].
  static const String learnLessonPlay = 'Empezar';

  // ---- Tutor IA ----
  static const String tutorTitle = 'Tutor IA';
  static const String tutorComingSoon = 'Próximamente';
  static const String tutorBody =
      'El Tutor IA con conversación en vivo llega en una fase posterior. '
      'Aquí podrás practicar hablando con Tuki.';

  // ---- Perfil ----
  static const String profileTitle = 'Perfil';
  static const String profileVersionLabel = 'Versión';
  static const String profileEnvLabel = 'Entorno';
  static const String profileAppIdLabel = 'ID de aplicación';
  static const String profileAccountTitle = 'Cuenta';
  static const String profileLoginComingSoon = 'Próximamente';
  static const String profileLoginBody =
      'El inicio de sesión llega en una fase posterior. '
      'Por ahora tus datos quedan en este dispositivo.';

  // ---- Lección / voz (F1-4, C-6) ----
  // Port de `renderNoPerm` (`src/lessons.js:506`) y `renderSpeechError`
  // (`src/lessons.js:522`): modo escucha sin bloqueo y panel
  // «No te escuché». El copy de «sin permiso» adapta la PWA a Android:
  // no hay «candado de la barra de direcciones»; el permiso se activa
  // en Ajustes del sistema.
  static const String speechNoPermTitle = '🎙️ Sin permiso de micrófono';
  static const String speechNoPermBody =
      'No diste permiso para usar el micrófono, así que este ejercicio '
      'pasa a modo escucha: oye el modelo y repite en voz alta para ti. '
      'No quedas bloqueado y no pierdes vidas. Si quieres practicar con '
      'puntaje, activa el micrófono en Ajustes.';
  static const String speechNoSpeechTitle = '🎙️ No te escuché';
  static const String speechNoSpeechBody =
      'No te escuché. Toca el micrófono y habla claro, cerca del teléfono.';
  static const String speechListening = '🔴 Escuchando… habla ahora';
  static const String speechRetry = 'Intentar de nuevo';
  static const String speechSkip = 'Saltar';
  static const String speechContinueWithoutMic = 'Continuar sin micrófono';

  // ---- Lección: sin vidas / salir (F1-5) ----
  // Port de `noHeartsModal` (`src/lessons.js:694-695`): sin la frase de
  // «ganar una vida con una práctica» — F1 no tiene modo práctica
  // (PLAN-001 §A.2); la única recuperación es el temporizador de 30 min.
  static const String lessonNoHeartsTitle = '💔 Te quedaste sin vidas';
  static String lessonNoHeartsBody(int minutes) =>
      'Recuperas 1 vida cada 30 minutos '
      '(la próxima en ~$minutes min). Vuelve más tarde para seguir.';
  static const String lessonNoHeartsClose = 'Entendido';
  static const String lessonExitTitle = '¿Salir de la lección?';
  static const String lessonExitBody =
      'Si sales ahora, pierdes el progreso de esta lección.';
  static const String lessonExitConfirm = 'Salir';
  static const String lessonExitCancel = 'Seguir practicando';
  static const String lessonClose = 'Salir';

  // ---- Lección: ejercicios (F1-6) ----
  // Port de `RENDER.learn/quiz/order/speak` y `onSpeechResult`
  // (`src/lessons.js:290-470, 619-660`) y de la victoria `finishLesson`
  // (`src/main.js:737-772`). El elogio/ánimo del feedback es fijo (la
  // PWA lo elige al azar de PRAISE/ENCOURAGE); en F1 es determinista
  // para poder testearlo. Sin XP parcial en lecciones (F1): el XP solo
  // se otorga al terminar, en la victoria.
  static const String lessonNewSound = 'NUEVO SONIDO';
  static const String lessonMouthLabel = '👄 Boca y lengua:';
  static const String lessonExamplesTitle = 'Ejemplos (toca para escuchar)';
  static const String lessonPairsTitle = 'Pares mínimos: escucha la diferencia';
  static const String lessonUnderstood = '¡Entendido!';
  static const String lessonListen = 'Escuchar';
  static const String lessonListenSlow = 'Lento';
  static const String lessonCheck = 'Comprobar';
  static const String lessonChecking = 'Comprobando…';
  static String lessonProgress(int done, int total) => '$done de $total';
  static String lessonHearts(int hearts) => '❤️ $hearts';

  // Quiz (RENDER.quiz, lessons.js:346).
  static const String quizHeader = 'Profe Tuki · Desafío 🧠';
  static const String quizHint = 'Toca la opción correcta para responder.';

  // Order (RENDER.order, lessons.js:356).
  static const String orderHeader = 'Profe Tuki · Ordenar Palabras 🧩';
  static const String orderTitle = 'Escucha y ordena la frase';
  static const String orderHint =
      'Escucha la frase y conecta las palabras en el orden correcto.';
  static const String orderEmpty = 'Toca las fichas para armar la frase.';

  // Voz: speak + shadow comparten renderer (RENDER.speak = RENDER.shadow,
  // lessons.js:395; SPEAK_TITLES, lessons.js:393).
  static const String speakWordTitle = 'Pronuncia esta palabra';
  static const String speakSentenceTitle = 'Lee esta frase en voz alta';
  static const String speakShadowTitle = 'Shadowing: escucha e imita';
  static const String speakHeader = 'Profe Tuki · Pronunciación 🎤';
  static const String speakShadowHeader = 'Profe Tuki · Shadowing 👥';
  static const String speakHint =
      'Lee en voz alta y pronuncia con calma. Recuerda: ¡en voz no '
      'pierdes vidas!';
  static const String speakShadowHint =
      'Escucha 1-2 veces e imita el ritmo y la entonación como una sombra.';
  static const String speakMicTap = '🎤 Toca para hablar';
  static const String speakMicStop = '⏹ Detener';
  static const String speakListenHint = 'Toca una palabra para oírla lento.';
  static const String speakShadowListenHint =
      'Escucha 1-2 veces y repite imitando el ritmo y la entonación.';
  static const String speakListen = '🔊 Escuchar';
  static const String speakSlow = '🐢 Lento';
  static const String speakRepeat = 'Repetir';
  static const String speakContinue = 'Continuar';
  static String speakBestAttempt(int pct, int tries) =>
      'Mejor intento: $pct% · intentos: $tries';
  static String speakHeard(String heard) => 'Escuché: «$heard»';
  static const String speakLegend = '🟢 bien · 🟡 dudoso · 🔴 repetir';
  static const String speakRepeatWords = 'Repite:';
  static String speakScorePct(int pct) => '$pct%';
  static const String speakPassGreat =
      '🌟 Profe Tuki: ¡Excelente pronunciación!';
  static const String speakPassOk = '✅ Profe Tuki: ¡Bien dicho!';
  static const String speakFailTitle =
      '🔁 Profe Tuki: ¡Casi! Sigue practicando';
  static const String speakPassHint =
      'Puedes continuar o intentar mejorar tu puntaje.';
  static const String speakFailHint =
      'Escucha el modelo lento 🐢, fíjate en las palabras en rojo o '
      'amarillo y vuelve a intentarlo. En voz no pierdes vidas.';

  // Barra de feedback (feedback(), lessons.js:201-213; earResult,
  // lessons.js:236-269). El XP parcial no aplica en F1: el parámetro
  // existe para el futuro y la victoria es la única que otorga XP.
  static const String feedbackCorrect = '✅ ¡Muy bien! Estás avanzando rápido.';
  static const String feedbackIncorrect =
      '❌ ¡Casi lo tienes! Escúchalo otra vez con calma.';
  static const String feedbackContinue = 'Continuar';
  static const String feedbackCloseLesson = 'Cerrar lección';
  static const String feedbackRequeued =
      'Este ejercicio volverá a aparecer al final de la lección.';
  static String feedbackAnswer(String answer) => 'Respuesta: $answer';
  static String feedbackXp(int xp) => '+$xp XP';

  // Victoria (finishLesson, main.js:737-772). Sin tarjetas de Oído ni
  // Tiempo: `LessonResult` no lleva `ear%` ni segundos (I-F1-07 es
  // dueño del resultado; no se amplía el contrato en F1-6).
  static const String victoryTitle = '¡Lección completada!';
  static const String victoryQuotePerfect =
      '¡Increíble! ¡Lección perfecta sin un solo error!';
  static const String victoryQuoteDone =
      '¡Excelente trabajo hoy! Cada lección te acerca más a tu fluidez.';
  static const String victoryPerfectBadge =
      '⭐ ¡LECCIÓN PERFECTA! (+10 🪙 extra)';
  static String victoryGoldBadge(int pron) =>
      '💎 ¡PRONUNCIACIÓN DE ORO ($pron%)!';
  static const String victoryXpLabel = 'XP';
  static const String victoryCoinsLabel = 'Monedas';
  static const String victoryPronLabel = 'Pronunciación';
  static const String victoryErrorsLabel = 'Errores';
  static const String victoryFinish = 'Terminar';
  static String victoryPronValue(int pron) => '$pron%';
  static const String victoryPronEmpty = '—';

  // ---- Estados genéricos ----
  static const String loading = 'Cargando…';
  static const String errorTitle = 'Algo salió mal';
  static const String errorRetry = 'Reintentar';

  // ---- Errores (port de errES, PWA src/ui.js:1094-1102) ----
  static const String errorOffline =
      'Estás sin conexión a internet. Revisa tu red e intenta de nuevo.';
  static const String errorNoConnection =
      'No se pudo conectar con el servicio (sin internet, bloqueado por '
      'el navegador/antivirus, o región/URL incorrecta).';
  static const String errorTimeout =
      'Tiempo de espera agotado. Intenta de nuevo.';
  static const String errorBadRequest =
      'Solicitud inválida (revisa región, modelo o formato).';
  static const String errorUnauthorized =
      'Clave inválida o no autorizada. Revísala en Ajustes.';
  static const String errorForbidden =
      'Acceso denegado: la clave no tiene permiso para este servicio, '
      'modelo o región.';
  static const String errorNotFound =
      'No encontrado: revisa el nombre del modelo o la región.';
  static const String errorAudioTooLong = 'El audio es demasiado largo.';
  static const String errorAudioFormat = 'Formato de audio no soportado.';
  static const String errorQuota =
      'Límite de uso alcanzado (cuota agotada o demasiadas solicitudes). '
      'Espera un momento o revisa tu plan.';
  static const String errorServer =
      'Error interno del servicio. Intenta de nuevo.';
  static const String errorNotSupported =
      'El servicio no soporta esta operación con ese modelo. '
      'Prueba otro modelo.';
  static const String errorBadGateway =
      'El servicio respondió con error (502). Intenta de nuevo.';
  static const String errorUnavailable =
      'Servicio saturado o no disponible. Intenta en un minuto.';
  static const String errorGatewayTimeout =
      'El servicio tardó demasiado en responder.';
  static const String errorContentInvalid =
      'El contenido de la app está dañado o incompleto. '
      'Reinstala o actualiza la app.';
  static const String errorStorage =
      'No se pudo guardar o leer tus datos en este dispositivo.';
  static const String errorAudio =
      'No se pudo usar el audio en este dispositivo.';
  static const String errorUnknown =
      'Ocurrió un error inesperado. Intenta de nuevo.';
}
