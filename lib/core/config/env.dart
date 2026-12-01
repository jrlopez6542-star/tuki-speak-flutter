/// Configuración por entorno (F0, C-5).
///
/// Se lee con `--dart-define` en build/CI. Valores por defecto seguros:
/// entorno `dev`, API compartida de producción (el backend no cambia en
/// F0/F1) y uso de la API compartida activado. Sin claves ni secretos.
class Env {
  const Env._();

  /// Entorno: `dev` (defecto) o `prod`.
  static const String env = String.fromEnvironment('ENV', defaultValue: 'dev');

  /// Base de la API compartida de Tuki Speak.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://tuki-speak.vercel.app/api/',
  );

  /// Reserva para F3+: en F0 no se usa (sin llamadas de red).
  static const bool useSharedApi = bool.fromEnvironment(
    'USE_SHARED_API',
    defaultValue: true,
  );

  /// Flavor de build: `dev` (defecto) o `prod` (F2-2, PLAN-001 §B.7).
  ///
  /// Se pasa con `--dart-define=FLAVOR=dev|prod` en build/CI, junto a
  /// `--flavor`. El flavor elige el proyecto Firebase; `ENV` sigue
  /// eligiendo el entorno lógico.
  static const String flavor = String.fromEnvironment(
    'FLAVOR',
    defaultValue: 'dev',
  );

  /// Proyecto Firebase que debe usar el flavor activo.
  ///
  /// dev → `tuki-speak-dev`; prod → `tuki-speak` (prod no existe hasta
  /// F6: su `google-services.json` falta y el build falla explícito).
  static String get expectedProjectId =>
      flavor == 'prod' ? 'tuki-speak' : 'tuki-speak-dev';

  static bool get isDevFlavor => flavor == 'dev';
  static bool get isProdFlavor => flavor == 'prod';

  static bool get isDev => env == 'dev';
  static bool get isProd => env == 'prod';
}
