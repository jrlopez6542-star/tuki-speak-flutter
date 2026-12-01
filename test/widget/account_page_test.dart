// Tests widget de la pantalla Cuenta (F2-T43) y sin sesión = F1
// (F2-T41, ACCEPTANCE-001 §3.5).
//
// Sin Firebase real: [AuthCubit] con [FakeAuthRepository] y
// [ProgressCubit] en memoria. La física (Credential Manager, SHA-1,
// red real) es F2-P01 y la hace Jonathan en el HONOR.

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/features/account/presentation/account_page.dart';
import 'package:tukispeak/features/account/presentation/auth_cubit.dart';
import 'package:tukispeak/features/account/presentation/sync_cubit.dart';
import 'package:tukispeak/features/learn/data/content_repository.dart';
import 'package:tukispeak/features/progress/domain/user_progress.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

import '../core/sync/fakes.dart';
import '../test_helpers.dart';

Future<void> _pumpAccountPage(
  WidgetTester tester, {
  required AuthCubit authCubit,
  ProgressCubit? progressCubit,
  SyncCubit? syncCubit,
}) async {
  final progress = progressCubit ?? ProgressCubit();
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<AuthCubit>.value(value: authCubit),
        BlocProvider<ProgressCubit>.value(value: progress),
        BlocProvider<SyncCubit>.value(
          value:
              syncCubit ??
              SyncCubit(
                repository: FakeSyncRepository(),
                authCubit: authCubit,
                progressCubit: progress,
                connectivityChanges:
                    const Stream<List<ConnectivityResult>>.empty(),
              ),
        ),
      ],
      child: const MaterialApp(home: AccountPage()),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _emailField() => find.byType(TextField).at(0);

Finder _passwordField() => find.byType(TextField).at(1);

Future<void> _enterCredentials(
  WidgetTester tester,
  String email,
  String password,
) async {
  await tester.enterText(_emailField(), email);
  await tester.enterText(_passwordField(), password);
  await tester.pumpAndSettle();
}

void main() {
  group('F2-T43 Pantalla de cuenta', () {
    testWidgets('sin sesión: login Google + correo, textos es-419', (
      tester,
    ) async {
      await _pumpAccountPage(
        tester,
        authCubit: AuthCubit(repository: FakeAuthRepository()),
      );

      expect(find.text(Es419.accountTitle), findsOneWidget);
      expect(find.text(Es419.accountGoogleButton), findsOneWidget);
      expect(find.text(Es419.accountOrEmail), findsOneWidget);
      expect(find.text(Es419.accountSignIn), findsNWidgets(2));
      expect(find.text(Es419.accountSignUp), findsOneWidget);
      expect(find.text(Es419.accountForgot), findsOneWidget);
      expect(find.text(Es419.accountLoginIntro), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(2));
    });

    testWidgets('cambiar a Crear cuenta cambia el botón y el hint', (
      tester,
    ) async {
      await _pumpAccountPage(
        tester,
        authCubit: AuthCubit(repository: FakeAuthRepository()),
      );

      await tester.tap(find.text(Es419.accountSignUp));
      await tester.pumpAndSettle();

      expect(find.text(Es419.accountSignUp), findsNWidgets(2));
      final passwordField = tester.widget<TextField>(_passwordField());
      expect(
        passwordField.decoration?.hintText,
        Es419.accountPasswordHintSignUp,
      );
    });

    testWidgets('crear cuenta con contraseña corta: error AUTH_ERR', (
      tester,
    ) async {
      await _pumpAccountPage(
        tester,
        authCubit: AuthCubit(repository: FakeAuthRepository()),
      );

      await tester.tap(find.text(Es419.accountSignUp));
      await tester.pumpAndSettle();
      await _enterCredentials(tester, 'ana@example.com', 'corta');
      await tester.tap(find.text(Es419.accountSignUp).last);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'La contraseña es muy débil: usa al menos 6 caracteres (mejor '
          '10 o más).',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'login con correo: vista de sesión con verificación pendiente',
      (tester) async {
        await _pumpAccountPage(
          tester,
          authCubit: AuthCubit(repository: FakeAuthRepository()),
        );

        await _enterCredentials(tester, 'ana@example.com', 'secreta123');
        await tester.tap(find.text(Es419.accountSignIn).last);
        await tester.pumpAndSettle();

        expect(find.text('ana@example.com'), findsOneWidget);
        expect(
          find.text(
            '${Es419.accountProviderPassword} · '
            '${Es419.accountNotVerifiedBadge}',
          ),
          findsOneWidget,
        );
        expect(find.text(Es419.accountVerifyEmail), findsOneWidget);
        expect(find.text(Es419.accountAlreadyVerified), findsOneWidget);
      },
    );

    testWidgets('verificar correo: aviso con el correo', (tester) async {
      final repository = FakeAuthRepository();
      await _pumpAccountPage(
        tester,
        authCubit: AuthCubit(repository: repository),
      );

      await _enterCredentials(tester, 'ana@example.com', 'secreta123');
      await tester.tap(find.text(Es419.accountSignIn).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(Es419.accountVerifyEmail));
      await tester.pumpAndSettle();

      expect(
        find.text(Es419.accountVerifySent('ana@example.com')),
        findsOneWidget,
      );
      expect(repository.calls, contains('sendEmailVerification'));
    });

    testWidgets('login Google: verificado, sin botones de verificación', (
      tester,
    ) async {
      await _pumpAccountPage(
        tester,
        authCubit: AuthCubit(repository: FakeAuthRepository()),
      );

      await tester.tap(find.text(Es419.accountGoogleButton));
      await tester.pumpAndSettle();

      expect(find.text('google@example.com'), findsOneWidget);
      expect(
        find.text(
          '${Es419.accountProviderGoogle} · '
          '${Es419.accountVerifiedBadge}',
        ),
        findsOneWidget,
      );
      expect(find.text(Es419.accountVerifyEmail), findsNothing);
      expect(find.text(Es419.accountAlreadyVerified), findsNothing);
    });

    testWidgets('olvidé mi contraseña: aviso de reset', (tester) async {
      final repository = FakeAuthRepository();
      await _pumpAccountPage(
        tester,
        authCubit: AuthCubit(repository: repository),
      );

      await tester.enterText(_emailField(), 'ana@example.com');
      await tester.pumpAndSettle();
      await tester.tap(find.text(Es419.accountForgot));
      await tester.pumpAndSettle();

      expect(find.text(Es419.accountResetSent), findsOneWidget);
      expect(repository.calls, contains('sendPasswordReset'));
    });

    testWidgets('cerrar sesión sin wipe: vuelve al login, progreso intacto', (
      tester,
    ) async {
      final progressCubit = ProgressCubit(
        initial: UserProgress.fresh().copyWith(xp: 100),
      );
      await _pumpAccountPage(
        tester,
        authCubit: AuthCubit(repository: FakeAuthRepository()),
        progressCubit: progressCubit,
      );

      await _enterCredentials(tester, 'ana@example.com', 'secreta123');
      await tester.tap(find.text(Es419.accountSignIn).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(Es419.accountSignOut));
      await tester.pumpAndSettle();

      expect(find.text(Es419.accountSignOutBody), findsOneWidget);
      expect(find.text(Es419.accountWipeLabel), findsOneWidget);
      await tester.tap(find.text(Es419.accountSignOut).last);
      await tester.pumpAndSettle();

      expect(find.text(Es419.accountGoogleButton), findsOneWidget);
      expect(find.text(Es419.accountSignedOut), findsOneWidget);
      expect(progressCubit.state.xp, 100);
    });

    testWidgets('cerrar sesión con wipe: borra el progreso local', (
      tester,
    ) async {
      final progressCubit = ProgressCubit(
        initial: UserProgress.fresh().copyWith(xp: 100),
      );
      await _pumpAccountPage(
        tester,
        authCubit: AuthCubit(repository: FakeAuthRepository()),
        progressCubit: progressCubit,
      );

      await _enterCredentials(tester, 'ana@example.com', 'secreta123');
      await tester.tap(find.text(Es419.accountSignIn).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(Es419.accountSignOut));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Es419.accountWipeLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Es419.accountSignOut).last);
      await tester.pumpAndSettle();

      expect(find.text(Es419.accountGoogleButton), findsOneWidget);
      expect(find.text(Es419.accountWiped), findsOneWidget);
      expect(progressCubit.state.xp, 0);
      expect(progressCubit.state.done, isEmpty);
    });

    testWidgets('con sesión: sección sync con estado y «Sincronizar ahora»', (
      tester,
    ) async {
      final authCubit = AuthCubit(repository: FakeAuthRepository());
      final progressCubit = ProgressCubit();
      final syncRepository = FakeSyncRepository();
      final syncCubit = SyncCubit(
        repository: syncRepository,
        authCubit: authCubit,
        progressCubit: progressCubit,
        connectivityChanges: const Stream<List<ConnectivityResult>>.empty(),
      );
      addTearDown(syncCubit.close);
      await _pumpAccountPage(
        tester,
        authCubit: authCubit,
        progressCubit: progressCubit,
        syncCubit: syncCubit,
      );

      await _enterCredentials(tester, 'ana@example.com', 'secreta123');
      await tester.tap(find.text(Es419.accountSignIn).last);
      await tester.pumpAndSettle();

      // La sección sync aparece junto a la sesión (sin pestañas ni
      // tarjetas nuevas): estado + última sync + botón manual.
      expect(find.text(Es419.syncNow), findsOneWidget);
      expect(find.text(Es419.syncUpToDate), findsOneWidget);
      expect(find.text(Es419.syncNever), findsOneWidget);
      // El tap manual llega al repositorio (primer sync ya subió).
      await tester.tap(find.text(Es419.syncNow));
      await tester.pumpAndSettle();
      expect(
        syncRepository.calls,
        containsAll(<String>['cloudFirstSync', 'cloudSync:manual']),
      );
    });

    testWidgets('sin sesión: no hay sección sync (solo el login)', (
      tester,
    ) async {
      await _pumpAccountPage(
        tester,
        authCubit: AuthCubit(repository: FakeAuthRepository()),
      );
      // Sin sesión la página es el formulario de login: la sección sync
      // (que vive junto a la vista de sesión) no se renderiza y no hay
      // botón manual. El «sin sesión, cero llamadas» del Cubit es
      // F2-T36 (`sync_cubit_test.dart`).
      expect(find.text(Es419.syncNoSession), findsNothing);
      expect(find.text(Es419.syncNow), findsNothing);
    });
  });

  group('F2-T41 Sin sesión = F1', () {
    late CourseContent realContent;

    setUpAll(() async {
      realContent = await loadRealContent();
    });

    testWidgets('sin sesión: Aprender y Perfil funcionan, sin llamadas', (
      tester,
    ) async {
      setTallSurface(tester);
      final repository = FakeAuthRepository();
      final authCubit = AuthCubit(repository: repository);
      await pumpApp(
        tester,
        repository: FakeContentRepository(realContent),
        authCubit: authCubit,
      );
      await tester.pumpAndSettle();

      // Inicio como F1.
      expect(find.textContaining(Es419.homeTitle), findsOneWidget);
      expect(find.text(Es419.homeStartLearning), findsOneWidget);

      // Aprender como F1.
      await tester.tap(find.byIcon(Icons.school_outlined));
      await tester.pumpAndSettle();
      expect(find.text(Es419.learnSubtitle), findsOneWidget);

      // Perfil muestra la cuenta real (sin sesión) y abre la pantalla.
      await tester.tap(find.byTooltip(Es419.navProfile));
      await tester.pumpAndSettle();
      expect(find.text(Es419.profileTitle), findsOneWidget);
      expect(find.text(Es419.accountNoSession), findsOneWidget);
      await tester.tap(find.text(Es419.accountOpen));
      await tester.pumpAndSettle();
      expect(find.text(Es419.accountGoogleButton), findsOneWidget);
      expect(find.text(Es419.accountSignIn), findsWidgets);

      // Sin sesión, la app solo se suscribió al stream de Auth: ningún
      // widget llamó a Firebase (ni a Firestore) ni pidió login.
      expect(repository.calls, <String>['authStateChanges']);
      // Nota: el Cubit NO se cierra aquí: en `testWidgets` (zona
      // FakeAsync) el `close()` de un broadcast StreamController con
      // listeners activos (los BlocBuilder) no completa sin `pump`
      // (verificado en depuración: aislado sí completa). En
      // producción el Cubit vive toda la vida de la app y nunca se
      // cierra.
    });
  });
}
