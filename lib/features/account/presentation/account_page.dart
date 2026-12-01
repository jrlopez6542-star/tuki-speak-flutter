// Pantalla Cuenta (F2-3/F2-4).
//
// Port de `acctHTML` + `bindAcct` (PWA `src/account.js`): login Google
// + correo/contraseña, reset, verificación, estado de sesión y cierre
// de sesión con/sin borrado local. La verificación se muestra pero NO
// bloquea la sync (decisión de port, PLAN-001 §B.3).
//
// Nada de Firebase directo aquí: toda la E/S pasa por [AuthCubit] y
// [SyncCubit]. El diálogo de otra cuenta (Combinar / Usar solo mi
// cuenta / Cancelar) vive aquí: se fija como `SyncCubit.onOtherOwner`
// y lo dispara `cloudFirstSync` al primer login. Al cerrar sesión con
// `dirty`, primero se intenta un sync con timeout de 5 s (F2-T54);
// el borrado local (wipe) lo coordina esta página con
// `ProgressCubit.wipeLocal()` solo si el cierre de sesión completó;
// el wipe nunca toca la nube.

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tukispeak/core/auth/auth_repository.dart';
import 'package:tukispeak/core/sync/sync_repository.dart';
import 'package:tukispeak/features/account/presentation/auth_cubit.dart';
import 'package:tukispeak/features/account/presentation/sync_cubit.dart';
import 'package:tukispeak/features/progress/presentation/progress_cubit.dart';
import 'package:tukispeak/l10n/es_419.dart';

/// Pantalla Cuenta.
class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  static Route<void> route() =>
      MaterialPageRoute<void>(builder: (_) => const AccountPage());

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  /// Modo del formulario: entrar o crear cuenta (PWA `acMode`).
  bool _signUp = false;

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  /// Aviso de éxito de la última acción (reset/verificación/cierre);
  /// los errores vienen del estado [AuthError].
  String? _notice;

  @override
  void initState() {
    super.initState();
    // Diálogo «Otra cuenta en este dispositivo» (port de `askOtherOwner`,
    // PWA `src/account.js:225-242`): lo dispara `cloudFirstSync` al
    // primer login si el dispositivo tiene progreso de otra cuenta.
    context.read<SyncCubit>().onOtherOwner = _askOtherOwner;
  }

  /// Diálogo de 3 modos: Combinar / Usar solo mi cuenta / Cancelar y
  /// cerrar sesión (sin tocar lo local). «Combinar» es la acción
  /// primaria; «Usar solo mi cuenta» reemplaza lo local (con su aviso
  /// en el texto del diálogo).
  Future<FirstSyncChoice> _askOtherOwner({
    required String ownerEmail,
    required bool hasRemote,
  }) async {
    final currentEmail =
        context.read<AuthCubit>().currentUser?.email ?? 'otra cuenta';
    final choice = await showDialog<FirstSyncChoice>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text(Es419.syncOtherOwnerTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(Es419.syncOtherOwnerBody(ownerEmail, currentEmail)),
            const SizedBox(height: 8),
            Text(
              hasRemote
                  ? Es419.syncOtherOwnerHint
                  : Es419.syncOtherOwnerHintNoRemote,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(FirstSyncChoice.cancel),
            child: const Text(Es419.syncOtherOwnerCancel),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(FirstSyncChoice.cloud),
            child: const Text(Es419.syncOtherOwnerCloud),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(FirstSyncChoice.merge),
            child: const Text(Es419.syncOtherOwnerMerge),
          ),
        ],
      ),
    );
    // Sin elección (no debería pasar: no es descartable): Combinar,
    // la opción segura (nunca reemplaza ni cierra en silencio).
    return choice ?? FirstSyncChoice.merge;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitEmail() async {
    setState(() => _notice = null);
    final cubit = context.read<AuthCubit>();
    if (_signUp) {
      await cubit.signUpWithEmail(
        _emailController.text,
        _passwordController.text,
      );
    } else {
      await cubit.signInWithEmail(
        _emailController.text,
        _passwordController.text,
      );
    }
  }

  Future<void> _submitGoogle() async {
    setState(() => _notice = null);
    await context.read<AuthCubit>().signInWithGoogle();
  }

  Future<void> _forgotPassword() async {
    setState(() => _notice = null);
    final ok = await context.read<AuthCubit>().sendPasswordReset(
      _emailController.text,
    );
    if (!mounted) return;
    if (ok) setState(() => _notice = Es419.accountResetSent);
  }

  Future<void> _sendVerification() async {
    setState(() => _notice = null);
    final cubit = context.read<AuthCubit>();
    final ok = await cubit.sendEmailVerification();
    if (!mounted) return;
    if (ok) {
      setState(
        () => _notice = Es419.accountVerifySent(cubit.currentUser?.email ?? ''),
      );
    }
  }

  Future<void> _reloadUser() async {
    setState(() => _notice = null);
    final cubit = context.read<AuthCubit>();
    final ok = await cubit.reloadUser();
    if (!mounted) return;
    if (ok) {
      setState(
        () => _notice = cubit.currentUser?.emailVerified == true
            ? Es419.accountVerified
            : Es419.accountNotVerifiedYet,
      );
    }
  }

  Future<void> _confirmSignOut() async {
    var wipe = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text(Es419.accountSignOutTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(Es419.accountSignOutBody),
              const SizedBox(height: 12),
              CheckboxListTile(
                value: wipe,
                onChanged: (value) =>
                    setDialogState(() => wipe = value ?? false),
                title: const Text(Es419.accountWipeLabel),
                subtitle: const Text(Es419.accountWipeDesc),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(Es419.accountSignOutCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(Es419.accountSignOut),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    final authCubit = context.read<AuthCubit>();
    final progressCubit = context.read<ProgressCubit>();
    // Cierre con `dirty` (F2-T54): un solo intento de sync con timeout
    // de 5 s antes de cerrar; si expira, el cierre procede y `dirty`
    // sobrevive hasta el próximo login (`cloudFirstSync`).
    await context.read<SyncCubit>().syncBeforeSignOut();
    if (!mounted) return;
    final ok = await authCubit.signOut();
    if (!mounted) return;
    // Wipe solo si el cierre completó: borra el progreso local
    // (sqflite + claves prefs de respaldo) y NUNCA toca la nube.
    if (ok && wipe) {
      await progressCubit.wipeLocal();
      if (!mounted) return;
      setState(() => _notice = Es419.accountWiped);
    } else if (ok) {
      setState(() => _notice = Es419.accountSignedOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(Es419.accountTitle)),
      body: BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) {
          final loading = state is AuthLoading;
          final error = state is AuthError ? state.message : null;
          final user = state is AuthAuthenticated
              ? state.user
              : state is AuthError
              ? state.user
              : null;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (user != null)
                _SignedInView(
                  user: user,
                  loading: loading,
                  onSendVerification: _sendVerification,
                  onReloadUser: _reloadUser,
                  onSignOut: _confirmSignOut,
                )
              else
                _SignInForm(
                  signUp: _signUp,
                  loading: loading,
                  emailController: _emailController,
                  passwordController: _passwordController,
                  onModeChanged: (signUp) => setState(() => _signUp = signUp),
                  onSubmitEmail: _submitEmail,
                  onSubmitGoogle: _submitGoogle,
                  onForgotPassword: _forgotPassword,
                ),
              if (loading) ...[
                const SizedBox(height: 16),
                const Center(child: CircularProgressIndicator()),
              ] else if (error != null) ...[
                const SizedBox(height: 16),
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ] else if (_notice != null) ...[
                const SizedBox(height: 16),
                Text(_notice!),
              ],
              const SizedBox(height: 16),
              const Text(Es419.accountPrivacy),
            ],
          );
        },
      ),
    );
  }
}

/// Formulario de entrada (PWA `acctHTML` sin sesión).
class _SignInForm extends StatelessWidget {
  const _SignInForm({
    required this.signUp,
    required this.loading,
    required this.emailController,
    required this.passwordController,
    required this.onModeChanged,
    required this.onSubmitEmail,
    required this.onSubmitGoogle,
    required this.onForgotPassword,
  });

  final bool signUp;
  final bool loading;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final void Function(bool signUp) onModeChanged;
  final VoidCallback onSubmitEmail;
  final VoidCallback onSubmitGoogle;
  final VoidCallback onForgotPassword;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(Es419.accountLoginIntro),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: loading ? null : onSubmitGoogle,
          child: const Text(Es419.accountGoogleButton),
        ),
        const SizedBox(height: 16),
        const Row(
          children: [
            Expanded(child: Divider()),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text(Es419.accountOrEmail),
            ),
            Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment<bool>(value: false, label: Text(Es419.accountSignIn)),
            ButtonSegment<bool>(value: true, label: Text(Es419.accountSignUp)),
          ],
          selected: {signUp},
          onSelectionChanged: (selection) => onModeChanged(selection.first),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: emailController,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: Es419.accountEmailLabel,
            hintText: Es419.accountEmailHint,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: passwordController,
          obscureText: true,
          decoration: InputDecoration(
            labelText: Es419.accountPasswordLabel,
            hintText: signUp
                ? Es419.accountPasswordHintSignUp
                : Es419.accountPasswordHint,
          ),
          onSubmitted: (_) => onSubmitEmail(),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: loading ? null : onSubmitEmail,
          child: Text(signUp ? Es419.accountSignUp : Es419.accountSignIn),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: loading ? null : onForgotPassword,
          child: const Text(Es419.accountForgot),
        ),
      ],
    );
  }
}

/// Sesión iniciada (PWA `acctHTML` con sesión).
class _SignedInView extends StatelessWidget {
  const _SignedInView({
    required this.user,
    required this.loading,
    required this.onSendVerification,
    required this.onReloadUser,
    required this.onSignOut,
  });

  final AppUser user;
  final bool loading;
  final VoidCallback onSendVerification;
  final VoidCallback onReloadUser;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final name = (user.displayName ?? user.email ?? '?').trim();
    final initial = name.isEmpty ? '?' : name[0].toUpperCase();
    final provider = user.isGoogle
        ? Es419.accountProviderGoogle
        : Es419.accountProviderPassword;
    final verified = user.emailVerified
        ? Es419.accountVerifiedBadge
        : Es419.accountNotVerifiedBadge;
    // La verificación solo se ofrece para correo/contraseña (PWA:
    // `!u.verified && u.provider === 'password'`); Google ya viene
    // verificada.
    final showVerify = !user.emailVerified && !user.isGoogle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CircleAvatar(child: Text(initial)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.email ?? user.displayName ?? Es419.accountTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text('$provider · $verified'),
                ],
              ),
            ),
          ],
        ),
        if (showVerify) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              OutlinedButton(
                onPressed: loading ? null : onSendVerification,
                child: const Text(Es419.accountVerifyEmail),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: loading ? null : onReloadUser,
                child: const Text(Es419.accountAlreadyVerified),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: loading ? null : onSignOut,
          child: const Text(Es419.accountSignOut),
        ),
        const SizedBox(height: 16),
        const _SyncSection(),
      ],
    );
  }
}

/// Estado de sync + «Sincronizar ahora» (F2-4, I-F2-04).
///
/// Va junto al estado de sesión, sin pestañas ni tarjetas nuevas en
/// Inicio (techos de densidad): solo esta sección dentro de Cuenta.
class _SyncSection extends StatelessWidget {
  const _SyncSection();

  String _lastSyncText(DateTime? lastSyncAt) {
    if (lastSyncAt == null) return Es419.syncNever;
    final local = lastSyncAt.toLocal();
    final date =
        '${local.year}-${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    return Es419.syncLastSync(date);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SyncCubit, SyncState>(
      builder: (context, state) {
        final cubit = context.read<SyncCubit>();
        final syncing = state is SyncSyncing;
        final (
          String status,
          String? detail,
          DateTime? lastSyncAt,
        ) = switch (state) {
          SyncNoSession() => (Es419.syncNoSession, null, null),
          SyncUpToDate(:final lastSyncAt) => (
            Es419.syncUpToDate,
            null,
            lastSyncAt,
          ),
          SyncDirty(:final lastSyncAt) => (Es419.syncDirty, null, lastSyncAt),
          SyncSyncing(:final dirty) => (
            Es419.syncSyncing,
            dirty ? Es419.syncDirty : null,
            cubit.repository.lastSyncAt,
          ),
          SyncOffline(:final message) => (
            message,
            null,
            cubit.repository.lastSyncAt,
          ),
          SyncError(:final message) => (
            message,
            null,
            cubit.repository.lastSyncAt,
          ),
        };
        final notice = cubit.lastMessage;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(status),
            if (detail != null) Text(detail),
            Text(_lastSyncText(lastSyncAt)),
            if (notice != null) ...[const SizedBox(height: 8), Text(notice)],
            const SizedBox(height: 8),
            // Sin sesión no hay nada que sincronizar: el botón solo
            // aparece con sesión (F2-T36: cero llamadas sin sesión).
            if (state is! SyncNoSession)
              OutlinedButton(
                onPressed: syncing ? null : () => cubit.syncNow(),
                child: const Text(Es419.syncNow),
              ),
          ],
        );
      },
    );
  }
}
