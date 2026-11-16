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
  static String learnUnitMeta(int lessonCount) =>
      '${learnLessonCount(lessonCount)} · $learnComingSoon';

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
