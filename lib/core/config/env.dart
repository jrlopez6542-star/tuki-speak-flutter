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

  static bool get isDev => env == 'dev';
  static bool get isProd => env == 'prod';
}
