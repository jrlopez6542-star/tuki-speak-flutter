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

  // ---- Repaso SRS (F2-5) ----
  // Port de la sesión de repaso (`src/main.js:1623-1654`): botones q
  // con etiqueta de intervalo visible antes de pulsar (`:1653`),
  // `q<3` reencola y `reviewed++` (`:1654`), +5 XP al terminar
  // (`:1634`). Mazo vacío → estado «sin tarjetas vencidas», nunca
  // pantalla en blanco.
  static const String reviewTitle = 'Repaso';
  static const String reviewWhatDoesItMean = '¿Qué significa?';
  static const String reviewWordLabel = 'PALABRA';
  static const String reviewPhraseLabel = 'FRASE';
  static const String reviewAgain = 'Otra vez';
  static const String reviewHard = 'Difícil';
  static const String reviewGood = 'Bien';
  static const String reviewEasy = 'Fácil';
  static const String reviewEmptyTitle = 'Sin tarjetas vencidas';
  static const String reviewEmptyBody =
      'No tienes tarjetas para repasar ahora. Completa lecciones y '
      'cada palabra y frase se agregará aquí automáticamente.';
  static const String reviewEmptyClose = 'Volver';
  static const String reviewDoneTitle = '¡Repaso terminado!';
  static String reviewDoneBody(int reviewed) =>
      'Repasaste $reviewed tarjetas. +5 XP';
  static const String reviewDoneContinue = 'Continuar';
  static String reviewRemaining(int remaining) =>
      remaining == 1 ? 'Queda 1 tarjeta' : 'Quedan $remaining tarjetas';
  static String reviewAnswered(int answered) => 'Respondidas: $answered';

  // ---- Gamificación visible (F2-6) ----
  // Port de racha/cofre/retos/insignias de la PWA
  // (`src/main.js:1716-1760, 1838-1839, 2830-2861`,
  // `src/ui.js:4427-4478`). Los títulos y descripciones de cada
  // insignia viven en el catálogo de dominio (`badges.dart`), no
  // aquí; aquí solo va el cromo de las pantallas.
  static const String gamificationTitle = 'Racha y recompensas';
  static String streakDays(int streak) =>
      streak == 1 ? '🔥 Racha: 1 día' : '🔥 Racha: $streak días';
  static String bestStreak(int best) => 'Mejor racha: $best días';
  static String freezesCount(int freezes) =>
      '🧊 Protectores de racha: $freezes/2';
  static const String redeemFreeze = 'Canjear (100 XP)';
  static const String redeemFreezeHint =
      'Si un día no practicas, un protector mantiene tu racha. '
      'Ganas uno cada 7 días seguidos, o puedes canjear uno por 100 XP.';
  static String todayXp(int xp, int goal) => 'Hoy: $xp/$goal XP';
  static const String chestTitle = '🎁 Cofre diario';
  static const String chestClaim = 'Abrir cofre 🎁';
  static const String chestClaimed = 'Reclamado ✓';
  static const String chestLocked = 'Meta de hoy: llega a la meta para abrir.';
  static const String chestReward = '+15 XP / +45 🪙';
  static const String questsTitle = '🎯 Retos de hoy';
  static const String questQ1 = '🗣️ Pronuncia 3 frases';
  static const String questQ2 = '🎯 Cumple tu meta diaria de XP';
  static const String questQ3 = '⏱️ Practica al menos 1 minuto';
  static const String questClaim = 'Reclamar';
  static const String questClaimed = 'Listo ✓';
  static const String questRewardQ1 = '+10 XP / +20 🪙';
  static const String questRewardQ2 = '+10 XP / +30 🪙';
  static const String questRewardQ3 = '+10 XP / +20 🪙';
  static const String reviewEntry = 'Repaso';
  static String reviewDue(int due) =>
      due == 1 ? '1 tarjeta vencida' : '$due tarjetas vencidas';
  static const String reviewNoDue = 'Sin tarjetas vencidas';
  static const String badgesTitle = 'Insignias';
  static String badgesCount(int earned, int total) => '$earned/$total';
  static String badgesHeader(int earned, int total) =>
      '🏅 Insignias ($earned/$total)';
  static String badgeEarnedOn(String date) => 'Obtenida el $date';
  static const String badgeLocked = 'Bloqueada';

  // ---- Cuenta / Auth (F2-3) ----
  // Port de `acctHTML` + `bindAcct` (`src/account.js`, PWA main
  // 6c96a03c): login Google + correo/contraseña, reset, verificación,
  // estado de sesión y cierre de sesión con/sin borrado local.
  // La verificación se muestra pero NO bloquea la sync (decisión de
  // port, PLAN-001 §B.3); la sync llega en I-F2-04.
  static const String accountTitle = 'Cuenta';
  static const String accountFreeBadge = 'Gratis · opcional';
  static const String accountLoginIntro =
      'Inicia sesión para guardar tu progreso en la nube y seguir en '
      'cualquier dispositivo.';
  static const String accountGoogleButton = 'Continuar con Google';
  static const String accountOrEmail = 'o con tu correo';
  static const String accountSignIn = 'Entrar';
  static const String accountSignUp = 'Crear cuenta';
  static const String accountEmailLabel = 'Correo';
  static const String accountEmailHint = 'tu@correo.com';
  static const String accountPasswordLabel = 'Contraseña';
  static const String accountPasswordHint = 'Contraseña';
  static const String accountPasswordHintSignUp =
      'Contraseña (mínimo 6, mejor 10+)';
  static const String accountForgot = 'Olvidé mi contraseña';
  static const String accountResetSent =
      'Si existe una cuenta con ese correo, te enviamos un enlace para '
      'cambiar la contraseña. Revisa también «Spam».';
  static const String accountVerifyEmail = 'Verificar correo';
  static const String accountAlreadyVerified = 'Ya lo verifiqué';
  static String accountVerifySent(String email) =>
      'Te enviamos un correo de verificación a $email. Abre el enlace '
      'y toca «Ya lo verifiqué».';
  static const String accountVerified = '¡Correo verificado!';
  static const String accountNotVerifiedYet =
      'Todavía aparece sin verificar. Abre el enlace del correo e '
      'inténtalo de nuevo.';
  static const String accountProviderGoogle = 'Google';
  static const String accountProviderPassword = 'Correo y contraseña';
  static const String accountVerifiedBadge = 'correo verificado';
  static const String accountNotVerifiedBadge = 'correo sin verificar';
  static const String accountSignOut = 'Cerrar sesión';
  static const String accountSignOutTitle = 'Cerrar sesión';
  static const String accountSignOutBody =
      'Tu progreso queda guardado en tu cuenta. Por defecto también se '
      'queda en este dispositivo.';
  static const String accountWipeLabel = 'Borrar datos de este dispositivo';
  static const String accountWipeDesc =
      'Progreso y ajustes de este dispositivo. Tu cuenta en la nube no '
      'se toca.';
  static const String accountSignOutCancel = 'Cancelar';
  static const String accountSignedOut =
      'Sesión cerrada. Tu progreso sigue en este dispositivo.';
  static const String accountWiped = 'Datos de este dispositivo borrados.';
  static const String accountLoadingGoogle = 'Abriendo Google…';
  static const String accountLoadingSignIn = 'Entrando…';
  static const String accountLoadingSignUp = 'Creando tu cuenta…';
  static const String accountPrivacy =
      'Al iniciar sesión, tu nombre, correo y uso se guardan para '
      'mejorar la app.';
  static const String accountNoSession = 'Sin sesión iniciada';
  static const String accountOpen = 'Abrir cuenta';

  // ---- Sincronización (F2-4, I-F2-04; port de `cloudSync` /
  // `cloudFirstSync` / `askOtherOwner`, PWA src/account.js:182-258) ----
  static const String syncNoSession = 'Sin sesión';
  static const String syncUpToDate = 'Todo al día';
  static const String syncDirty = 'Cambios pendientes';
  static const String syncSyncing = 'Sincronizando…';
  static const String syncOffline =
      'Sin conexión: se sincronizará al volver internet.';
  static const String syncNow = 'Sincronizar ahora';
  static const String syncNever = 'Aún sin sincronizar';
  static String syncLastSync(String when) => 'Última sincronización: $when';
  static const String syncMerged =
      'Progreso de la nube combinado con este dispositivo';
  static const String syncUploaded = 'Tu progreso se subió a la nube';
  static const String syncCloudOnly = 'Usando el progreso de esta cuenta.';
  static const String syncManualDone = 'Sincronizado';
  static const String syncManualUpToDate = 'Todo al día';
  static const String syncCancelledKeptLocal =
      'Sesión cerrada. Tus datos locales no se tocaron.';
  static const String syncOtherOwnerTitle = 'Otra cuenta en este dispositivo';
  static String syncOtherOwnerBody(String ownerEmail, String currentEmail) =>
      'Este dispositivo tiene progreso de $ownerEmail. Estás entrando '
      'como $currentEmail.';
  static const String syncOtherOwnerHint =
      'Combinar junta ese progreso con el de tu cuenta. Usar solo mi '
      'cuenta reemplaza lo de este dispositivo por lo que tienes en la '
      'nube (o por un progreso nuevo).';
  static const String syncOtherOwnerHintNoRemote =
      'Combinar junta ese progreso con el de tu cuenta. Usar solo mi '
      'cuenta reemplaza lo de este dispositivo por un progreso nuevo.';
  static const String syncOtherOwnerMerge = 'Combinar con mi cuenta';
  static const String syncOtherOwnerCloud = 'Usar solo mi cuenta';
  static const String syncOtherOwnerCancel = 'Cancelar y cerrar sesión';

  // ---- Errores de Auth (port de AUTH_ERR, PWA src/account.js:123-137) ----
  // Textos literales de la PWA (fidelidad D-05). Nota (PLAN-001 §B.6):
  // algunos prometen reintentos que ningún mecanismo ejecuta («Se
  // reintentará mañana», «Se intentará más tarde»); se conserva el
  // texto literal y ningún reintento automático existe en F2 (F2-D-11).
  static const Map<String, String> authErrors = <String, String>{
    'auth/invalid-email': 'El correo no es válido. Revísalo.',
    'auth/missing-email': 'Escribe tu correo.',
    'auth/missing-password': 'Escribe tu contraseña.',
    'auth/user-disabled': 'Esta cuenta está desactivada.',
    'auth/user-not-found':
        'No hay ninguna cuenta con ese correo. ¿Quieres crearla?',
    'auth/wrong-password': 'Correo o contraseña incorrectos.',
    'auth/invalid-credential': 'Correo o contraseña incorrectos.',
    'auth/invalid-login-credentials': 'Correo o contraseña incorrectos.',
    'auth/email-already-in-use':
        'Ya existe una cuenta con ese correo. Toca «Entrar» o usa '
        '«Olvidé mi contraseña».',
    'auth/weak-password':
        'La contraseña es muy débil: usa al menos 6 caracteres (mejor 10 '
        'o más).',
    'auth/too-many-requests':
        'Demasiados intentos. Espera unos minutos e inténtalo de nuevo.',
    'auth/network-request-failed':
        'Sin conexión a internet. Revisa tu red e inténtalo otra vez.',
    'auth/popup-closed-by-user':
        'Cerraste la ventana de Google antes de terminar.',
    'auth/cancelled-popup-request':
        'Se canceló el inicio de sesión. Inténtalo otra vez.',
    'auth/popup-blocked':
        'El navegador bloqueó la ventana de Google. Te llevamos a la '
        'página de inicio de sesión…',
    'auth/unauthorized-domain':
        'Este sitio no está autorizado para iniciar sesión.',
    'auth/operation-not-allowed':
        'Este método de inicio de sesión no está activado.',
    'auth/requires-recent-login': 'Por seguridad, vuelve a iniciar sesión.',
    'auth/account-exists-with-different-credential':
        'Ese correo ya está registrado con otro método. Entra con correo '
        'y contraseña.',
    'auth/internal-error': 'Error interno del servicio. Inténtalo más tarde.',
    'auth/user-token-expired': 'Tu sesión venció. Vuelve a iniciar sesión.',
    'auth/web-storage-unsupported':
        'Tu navegador bloquea el almacenamiento necesario (¿modo '
        'privado?).',
    'permission-denied': 'La nube rechazó el acceso (reglas de seguridad).',
    'unavailable': 'La nube no responde. Se intentará más tarde.',
    'resource-exhausted':
        'Se alcanzó el límite gratis de hoy. Se reintentará mañana.',
    'unauthenticated': 'Tu sesión venció. Vuelve a iniciar sesión.',
    'deadline-exceeded': 'La nube tardó demasiado. Se intentará más tarde.',
  };

  /// Fallback de `authErr` (PWA `src/account.js:138`): código
  /// desconocido o error sin código mapeable.
  static const String authErrorFallback =
      'No se pudo completar. Inténtalo otra vez.';

  // ---- Aviso de migración F2 (I-F2-07) ----
  // Se muestra solo si la migración de `shared_preferences` a `sqflite`
  // no pudo completarse (cuarentena, versión más nueva o fallo). El
  // progreso queda solo en memoria y no se escribe nada hasta que el
  // usuario decida.
  static const String migrationNoticeTitle = 'Tu progreso no se pudo migrar';
  static const String migrationRetry = 'Intentar reparar';
  static const String migrationViewBackup = 'Ver respaldo';
  static const String migrationDismiss = 'Entendido';
  static const String migrationRestored = 'Progreso restaurado.';
  static const String migrationBackupTitle = 'Respaldo de tu progreso';
  static String migrationBackupBody(String date, int chars) =>
      'Respaldo del $date ($chars caracteres). El original está intacto '
      'y no se ha borrado.';
  static const String migrationBackupMissing =
      'No hay respaldo guardado. El progreso original sigue en el '
      'almacenamiento anterior.';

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
