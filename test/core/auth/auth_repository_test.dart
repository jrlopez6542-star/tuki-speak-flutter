// Tests de [AuthFirebase] con fakes de firebase_auth / google_sign_in
// (F2-3, ACCEPTANCE-001 §3.3). Nunca Firebase real en unit tests.
//
// `FirebaseAuthException` tiene constructor protegido: se usa un mock
// de mocktail con el `code` stubbeado. `GoogleSignInAccount` tiene
// constructor privado: también mock. `GoogleSignInAuthentication` y
// `GoogleAuthProvider.credential` son constructores públicos puros y
// se usan tal cual.

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tukispeak/core/auth/auth_errors.dart';
import 'package:tukispeak/core/auth/auth_firebase.dart';
import 'package:tukispeak/core/auth/auth_repository.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/l10n/es_419.dart';

class MockFirebaseAuth extends Mock implements FirebaseAuth {}

class MockUser extends Mock implements User {}

class MockUserCredential extends Mock implements UserCredential {}

class MockUserInfo extends Mock implements UserInfo {}

class MockGoogleSignIn extends Mock implements GoogleSignIn {}

class MockGoogleSignInAccount extends Mock implements GoogleSignInAccount {}

class MockFirebaseAuthException extends Mock implements FirebaseAuthException {}

/// Usuario Firebase falso con los getters stubbeados.
MockUser mockUser({
  String uid = 'uid-1',
  String? email = 'ana@example.com',
  String? displayName = 'Ana',
  bool verified = true,
  String providerId = 'password',
}) {
  final user = MockUser();
  when(() => user.uid).thenReturn(uid);
  when(() => user.email).thenReturn(email);
  when(() => user.displayName).thenReturn(displayName);
  when(() => user.emailVerified).thenReturn(verified);
  final info = MockUserInfo();
  when(() => info.providerId).thenReturn(providerId);
  when(() => user.providerData).thenReturn(<UserInfo>[info]);
  when(() => user.reload()).thenAnswer((_) async {});
  when(() => user.sendEmailVerification()).thenAnswer((_) async {});
  return user;
}

MockUserCredential mockCredential(MockUser user) {
  final credential = MockUserCredential();
  when(() => credential.user).thenReturn(user);
  return credential;
}

FirebaseAuthException authExceptionWithCode(String code) {
  final exception = MockFirebaseAuthException();
  when(() => exception.code).thenReturn(code);
  return exception;
}

void main() {
  setUpAll(() {
    registerFallbackValue(GoogleAuthProvider.credential(idToken: 'fallback'));
  });

  group('F2-T27 Auth con fakes (correo)', () {
    late MockFirebaseAuth auth;
    late MockGoogleSignIn google;
    late AuthFirebase repository;

    setUp(() {
      auth = MockFirebaseAuth();
      google = MockGoogleSignIn();
      repository = AuthFirebase(auth: auth, googleSignIn: google);
      when(() => auth.authStateChanges())
          .thenAnswer((_) => const Stream<User?>.empty());
      when(() => auth.currentUser).thenReturn(null);
    });

    test('registro con correo devuelve el AppUser mapeado', () async {
      final user = mockUser();
      final credential = mockCredential(user);
      when(
        () => auth.createUserWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async => credential);

      final result = await repository.signUpWithEmail(
        email: '  ana@example.com ',
        password: 'secreta123',
      );

      expect(result.uid, 'uid-1');
      expect(result.email, 'ana@example.com');
      expect(result.displayName, 'Ana');
      expect(result.emailVerified, isTrue);
      expect(result.providerId, 'password');
      verify(
        () => auth.createUserWithEmailAndPassword(
          email: 'ana@example.com',
          password: 'secreta123',
        ),
      ).called(1);
    });

    test('registro con menos de 6 caracteres no llama a Firebase', () async {
      expect(
        () => repository.signUpWithEmail(
          email: 'ana@example.com',
          password: 'corta',
        ),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'auth/weak-password',
          ),
        ),
      );
      verifyNever(
        () => auth.createUserWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
      expect(
        authErrorMessage(const AuthException('auth/weak-password')),
        Es419.authErrors['auth/weak-password'],
      );
    });

    test('registro sin correo ni contraseña: errores de cliente', () async {
      expect(
        () => repository.signUpWithEmail(email: '  ', password: 'secreta123'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'auth/missing-email',
          ),
        ),
      );
      expect(
        () => repository.signUpWithEmail(email: 'a@b.com', password: ''),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'auth/missing-password',
          ),
        ),
      );
      verifyNever(
        () => auth.createUserWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
    });

    test('login con correo devuelve el AppUser mapeado', () async {
      final user = mockUser(providerId: 'password');
      final credential = mockCredential(user);
      when(
        () => auth.signInWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenAnswer((_) async => credential);

      final result = await repository.signInWithEmail(
        email: 'ana@example.com',
        password: 'secreta123',
      );

      expect(result.email, 'ana@example.com');
      expect(result.providerId, 'password');
    });

    test('login con user-not-found mapea a AUTH_ERR', () async {
      final exception = authExceptionWithCode('user-not-found');
      when(
        () => auth.signInWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(exception);

      Object? caught;
      try {
        await repository.signInWithEmail(
          email: 'nadie@example.com',
          password: 'secreta123',
        );
      } catch (e) {
        caught = e;
      }
      expect(caught, isNotNull);
      expect(
        authErrorMessage(caught!),
        'No hay ninguna cuenta con ese correo. ¿Quieres crearla?',
      );
    });

    test('currentUser: null sin sesión, mapeado con sesión', () async {
      expect(repository.currentUser, isNull);
      final user = mockUser();
      when(() => auth.currentUser).thenReturn(user);
      expect(repository.currentUser?.uid, 'uid-1');
      expect(repository.currentUser?.email, 'ana@example.com');
    });

    test(
      'logout llama a Firebase y no a Google sin initialize previo',
      () async {
        when(() => auth.signOut()).thenAnswer((_) async {});

        await repository.signOut();

        verify(() => auth.signOut()).called(1);
        verifyNever(() => google.signOut());
      },
    );

    test('logout con Google inicializado cierra también Google', () async {
      when(() => google.initialize()).thenAnswer((_) async {});
      final account = MockGoogleSignInAccount();
      when(() => account.authentication)
          .thenReturn(const GoogleSignInAuthentication(idToken: 'id-token-1'));
      when(() => google.authenticate()).thenAnswer((_) async => account);
      final user = mockUser(providerId: 'google.com');
      final credential = mockCredential(user);
      when(() => auth.signInWithCredential(any()))
          .thenAnswer((_) async => credential);
      when(() => auth.signOut()).thenAnswer((_) async {});
      when(() => google.signOut()).thenAnswer((_) async {});

      await repository.signInWithGoogle();
      await repository.signOut();

      verify(() => google.signOut()).called(1);
    });

    test('un fallo de Google en logout no invalida el cierre', () async {
      when(() => google.initialize()).thenAnswer((_) async {});
      final account = MockGoogleSignInAccount();
      when(() => account.authentication)
          .thenReturn(const GoogleSignInAuthentication(idToken: 'id-token-1'));
      when(() => google.authenticate()).thenAnswer((_) async => account);
      final user = mockUser(providerId: 'google.com');
      final credential = mockCredential(user);
      when(() => auth.signInWithCredential(any()))
          .thenAnswer((_) async => credential);
      when(() => auth.signOut()).thenAnswer((_) async {});
      when(() => google.signOut()).thenThrow(Exception('boom'));

      await repository.signInWithGoogle();
      await repository.signOut();

      verify(() => auth.signOut()).called(1);
    });

    test('reset envía el correo; vacío no llama a Firebase', () async {
      when(() => auth.sendPasswordResetEmail(email: any(named: 'email')))
          .thenAnswer((_) async {});

      await repository.sendPasswordReset(email: 'ana@example.com');

      expect(
        () => repository.sendPasswordReset(email: '  '),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'auth/missing-email',
          ),
        ),
      );
      // Una sola llamada en total: el correo vacío no llegó a Firebase.
      verify(() => auth.sendPasswordResetEmail(email: 'ana@example.com'))
          .called(1);
    });

    test(
      'verificación envía el correo; sin usuario es sesión vencida',
      () async {
        final user = mockUser();
        when(() => auth.currentUser).thenReturn(user);

        await repository.sendEmailVerification();

        verify(() => user.sendEmailVerification()).called(1);

        when(() => auth.currentUser).thenReturn(null);
        expect(
          () => repository.sendEmailVerification(),
          throwsA(
            isA<AuthException>().having(
              (e) => e.code,
              'code',
              'auth/user-token-expired',
            ),
          ),
        );
      },
    );

    test(
      'reload devuelve el usuario actualizado; sin usuario es null',
      () async {
        final user = mockUser(verified: true);
        when(() => auth.currentUser).thenReturn(user);

        final result = await repository.reloadUser();

        expect(result?.emailVerified, isTrue);
        verify(() => user.reload()).called(1);

        when(() => auth.currentUser).thenReturn(null);
        expect(await repository.reloadUser(), isNull);
      },
    );

    test(
      'authStateChanges emite el usuario mapeado y null al cerrar',
      () async {
        final controller = StreamController<User?>();
        when(() => auth.authStateChanges())
            .thenAnswer((_) => controller.stream);
        final user = mockUser(providerId: 'google.com');

        final emitted = <AppUser?>[];
        final subscription = repository.authStateChanges().listen(emitted.add);
        controller.add(user);
        controller.add(null);
        await Future<void>.delayed(Duration.zero);
        await subscription.cancel();
        await controller.close();

        expect(emitted.length, 2);
        expect(emitted[0]?.providerId, 'google.com');
        expect(emitted[0]?.isGoogle, isTrue);
        expect(emitted[1], isNull);
      },
    );
  });

  group('F2-T28 Auth con fakes (Google)', () {
    late MockFirebaseAuth auth;
    late MockGoogleSignIn google;
    late AuthFirebase repository;

    setUp(() {
      auth = MockFirebaseAuth();
      google = MockGoogleSignIn();
      repository = AuthFirebase(auth: auth, googleSignIn: google);
      when(() => auth.authStateChanges())
          .thenAnswer((_) => const Stream<User?>.empty());
      when(() => auth.currentUser).thenReturn(null);
      when(() => google.initialize()).thenAnswer((_) async {});
    });

    test(
      'flujo authenticate -> idToken -> credential -> signInWithCredential',
      () async {
        final account = MockGoogleSignInAccount();
        when(
          () => account.authentication,
        ).thenReturn(const GoogleSignInAuthentication(idToken: 'id-token-1'));
        when(() => google.authenticate()).thenAnswer((_) async => account);
        final user = mockUser(providerId: 'google.com');
        final credential = mockCredential(user);
        when(() => auth.signInWithCredential(any()))
            .thenAnswer((_) async => credential);

        final result = await repository.signInWithGoogle();

        expect(result.providerId, 'google.com');
        expect(result.emailVerified, isTrue);
        verify(() => google.initialize()).called(1);
        verify(() => google.authenticate()).called(1);
        final usedCredential =
            verify(() => auth.signInWithCredential(captureAny()))
                    .captured
                    .single
                as AuthCredential;
        expect(usedCredential.providerId, 'google.com');
      },
    );

    test(
      'initialize se llama una sola vez aunque se entre dos veces',
      () async {
        final account = MockGoogleSignInAccount();
        when(
          () => account.authentication,
        ).thenReturn(const GoogleSignInAuthentication(idToken: 'id-token-1'));
        when(() => google.authenticate()).thenAnswer((_) async => account);
        final user = mockUser(providerId: 'google.com');
        final credential = mockCredential(user);
        when(() => auth.signInWithCredential(any()))
            .thenAnswer((_) async => credential);

        await repository.signInWithGoogle();
        await repository.signInWithGoogle();

        verify(() => google.initialize()).called(1);
        verify(() => google.authenticate()).called(2);
      },
    );

    test('idToken nulo no llama a signInWithCredential', () async {
      final account = MockGoogleSignInAccount();
      when(() => account.authentication)
          .thenReturn(const GoogleSignInAuthentication(idToken: null));
      when(() => google.authenticate()).thenAnswer((_) async => account);

      expect(
        () => repository.signInWithGoogle(),
        throwsA(
          isA<AuthException>().having(
            (e) => e.code,
            'code',
            'auth/internal-error',
          ),
        ),
      );
      verifyNever(() => auth.signInWithCredential(any()));
    });

    test(
      'cancelar el selector de Google mapea a popup-closed-by-user',
      () async {
        when(() => google.authenticate()).thenThrow(
          const GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
        );

        Object? caught;
        try {
          await repository.signInWithGoogle();
        } catch (e) {
          caught = e;
        }
        expect(caught, isA<GoogleSignInException>());
        expect(
          authErrorMessage(caught!),
          'Cerraste la ventana de Google antes de terminar.',
        );
      },
    );
  });

  group('F2-T29 Auth: errores y estados', () {
    test('AUTH_ERR: cada código mapea a su mensaje es-419', () {
      const cases = <String, String>{
        'user-disabled': 'Esta cuenta está desactivada.',
        'wrong-password': 'Correo o contraseña incorrectos.',
        'invalid-credential': 'Correo o contraseña incorrectos.',
        'invalid-login-credentials': 'Correo o contraseña incorrectos.',
        'email-already-in-use':
            'Ya existe una cuenta con ese correo. Toca «Entrar» o usa '
            '«Olvidé mi contraseña».',
        'too-many-requests':
            'Demasiados intentos. Espera unos minutos e inténtalo de nuevo.',
        'network-request-failed':
            'Sin conexión a internet. Revisa tu red e inténtalo otra vez.',
        'user-token-expired': 'Tu sesión venció. Vuelve a iniciar sesión.',
        'operation-not-allowed':
            'Este método de inicio de sesión no está activado.',
        'account-exists-with-different-credential':
            'Ese correo ya está registrado con otro método. Entra con '
            'correo y contraseña.',
      };
      for (final entry in cases.entries) {
        expect(
          authErrorMessage(authExceptionWithCode(entry.key)),
          entry.value,
          reason: 'código ${entry.key}',
        );
        // También con prefijo `auth/` (por robustez).
        expect(
          authErrorMessage(authExceptionWithCode('auth/${entry.key}')),
          entry.value,
          reason: 'código auth/${entry.key}',
        );
      }
    });

    test('código desconocido cae en el fallback, sin crash', () {
      expect(
        authErrorMessage(authExceptionWithCode('some-future-code')),
        Es419.authErrorFallback,
      );
      expect(authErrorMessage(Exception('boom')), Es419.authErrorFallback);
    });

    test('AuthException con código desconocido usa su mensaje', () {
      expect(
        authErrorMessage(
          const AuthException('auth/future-code', 'detalle técnico'),
        ),
        'detalle técnico',
      );
      expect(
        authErrorMessage(const AuthException('auth/future-code')),
        Es419.authErrorFallback,
      );
    });

    test('AppUser: igualdad por valor y toString', () {
      const a = AppUser(
        uid: 'u1',
        email: 'a@b.com',
        displayName: 'Ana',
        emailVerified: true,
        providerId: 'google.com',
      );
      const b = AppUser(
        uid: 'u1',
        email: 'a@b.com',
        displayName: 'Ana',
        emailVerified: true,
        providerId: 'google.com',
      );
      const c = AppUser(
        uid: 'u2',
        email: 'a@b.com',
        displayName: 'Ana',
        emailVerified: true,
        providerId: 'google.com',
      );
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
      expect(a.isGoogle, isTrue);
      expect(a.toString(), contains('uid: u1'));
      expect(
        const AuthException('auth/x', 'm').toString(),
        'AuthException(auth/x: m)',
      );
      expect(const AuthException('auth/x').toString(), 'AuthException(auth/x)');
    });

    test('interrupted de Google mapea a cancelled-popup-request', () {
      expect(
        authErrorMessage(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.interrupted,
          ),
        ),
        'Se canceló el inicio de sesión. Inténtalo otra vez.',
      );
      expect(
        authErrorMessage(
          const GoogleSignInException(
            code: GoogleSignInExceptionCode.unknownError,
          ),
        ),
        Es419.authErrorFallback,
      );
    });

    test('un fallo no reintenta: una sola llamada a Firebase', () async {
      final auth = MockFirebaseAuth();
      final google = MockGoogleSignIn();
      final repository = AuthFirebase(auth: auth, googleSignIn: google);
      final exception = authExceptionWithCode('user-not-found');
      when(
        () => auth.signInWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).thenThrow(exception);

      await expectLater(
        () => repository.signInWithEmail(
          email: 'a@b.com',
          password: 'secreta123',
        ),
        throwsA(isA<FirebaseAuthException>()),
      );
      verify(
        () => auth.signInWithEmailAndPassword(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      ).called(1);
    });
  });

  group('F2-T30 Sobre de claves', () {
    test('ninguna clave secreta sobrevive en settings (fromJson/toJson)', () {
      final parsed = UserProgress.fromJson(<String, dynamic>{
        'xp': 10,
        'settings': <String, dynamic>{
          'theme': 'dark',
          'geminiKey': 'SECRETA-1',
          'openaiKey': 'SECRETA-2',
          'azureKey': 'SECRETA-3',
        },
      });
      expect(parsed.settings.containsKey('geminiKey'), isFalse);
      expect(parsed.settings.containsKey('openaiKey'), isFalse);
      expect(parsed.settings.containsKey('azureKey'), isFalse);
      expect(parsed.settings['theme'], 'dark');
      final serialized = parsed.toJson();
      final settings = serialized['settings'] as Map<String, dynamic>;
      expect(settings.containsKey('geminiKey'), isFalse);
      expect(settings.containsKey('openaiKey'), isFalse);
      expect(settings.containsKey('azureKey'), isFalse);
    });

    test(
      'AppUser no lleva claves: solo uid/email/nombre/verificado/proveedor',
      () {
        const user = AppUser(
          uid: 'uid-1',
          email: 'ana@example.com',
          displayName: 'Ana',
          emailVerified: true,
          providerId: 'google.com',
        );
        // Sin campo de claves por construcción: el texto del usuario
        // no contiene material secreto ni nombres de claves.
        expect(user.toString(), isNot(contains('geminiKey')));
        expect(user.toString(), isNot(contains('openaiKey')));
        expect(user.toString(), isNot(contains('azureKey')));
        expect(user.toString(), isNot(contains('azureRegion')));
      },
    );

    // F2-T30 (H01-09 RESUELTO en I-F2-04): `azureRegion` NO es clave
    // secreta (`SECRET_KEYS`, main.js:2283): se preserva en
    // `fromJson`/`toJson` y solo se excluye del documento
    // `data/settings` en la nube (ver `settingsForCloud` en
    // `lib/core/sync/`).
    test('F2-T30 azureRegion se preserva en fromJson/toJson (H01-09)', () {
      final progress = UserProgress.fromJson(<String, dynamic>{
        'settings': <String, dynamic>{'azureRegion': 'eastus'},
      });
      expect(progress.settings['azureRegion'], 'eastus');
      expect(
        (progress.toJson()['settings'] as Map<String, dynamic>)['azureRegion'],
        'eastus',
      );
    });
  });
}
