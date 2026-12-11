import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app_shell.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'data/services/supabase_service.dart';
import 'features/auth/login_screen.dart';
import 'features/editor/editor_dashboard_screen.dart';
import 'providers/auth_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SupabaseBackendService.initializeIfConfigured();

  runApp(
    const ProviderScope(
      child: CraqueFcApp(),
    ),
  );
}

class CraqueFcApp extends StatelessWidget {
  const CraqueFcApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CraqueFC',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const AuthGate(),
    );
  }
}

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);

    if (!authState.isAuthenticated) {
      return const LoginScreen();
    }

    if (authState.isEditorMode) {
      return const EditorDashboardScreen();
    }

    return _PlayerHomeWrapper(
      needsTeamNameSetup: authState.user?.needsTeamNameSetup ?? false,
    );
  }
}

class _PlayerHomeWrapper extends ConsumerStatefulWidget {
  const _PlayerHomeWrapper({required this.needsTeamNameSetup});

  final bool needsTeamNameSetup;

  @override
  ConsumerState<_PlayerHomeWrapper> createState() => _PlayerHomeWrapperState();
}

class _PlayerHomeWrapperState extends ConsumerState<_PlayerHomeWrapper> {
  bool _dialogShown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _maybePromptTeamName();
  }

  @override
  void didUpdateWidget(covariant _PlayerHomeWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybePromptTeamName();
  }

  void _maybePromptTeamName() {
    if (!widget.needsTeamNameSetup || _dialogShown) return;
    _dialogShown = true;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final controller = TextEditingController();
      String? error;

      final chosen = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          return StatefulBuilder(
            builder: (ctx, setModalState) {
              return AlertDialog(
                backgroundColor: AppColors.surfaceCard,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                title: const Text(
                  'Nome do Seu Time',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: AppColors.textPrimary,
                  ),
                ),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Primeiro acesso detectado! Escolha o nome oficial do seu esquadrão antes de entrar em campo.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: controller,
                      autofocus: true,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        hintText: 'Ex: Esquadrão Campeão',
                        errorText: error,
                        prefixIcon: const Icon(Icons.shield_outlined),
                      ),
                    ),
                  ],
                ),
                actions: [
                  ElevatedButton(
                    onPressed: () {
                      final text = controller.text.trim();
                      if (text.length < 3) {
                        setModalState(
                          () => error = 'Digite pelo menos 3 caracteres.',
                        );
                        return;
                      }
                      Navigator.of(ctx).pop(text);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.electricBlue,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Entrar no Campo'),
                  ),
                ],
              );
            },
          );
        },
      );

      controller.dispose();
      if (chosen != null && mounted) {
        await ref.read(authProvider.notifier).completeTeamNameSetup(chosen);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return const AppShell();
  }
}
