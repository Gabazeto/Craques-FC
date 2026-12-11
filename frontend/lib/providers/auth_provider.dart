import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/services/auth_service.dart';
import 'team_provider.dart';

final authServiceProvider = Provider<AuthService>((ref) => AuthService());

class AuthState {
  const AuthState({
    this.user,
    this.isLoading = false,
    this.errorMessage,
    this.editorPreviewAsPlayer = false,
  });

  final AuthUser? user;
  final bool isLoading;
  final String? errorMessage;
  final bool editorPreviewAsPlayer;

  bool get isAuthenticated => user != null;
  bool get isEditorMode =>
      (user?.role.isEditor ?? false) && !editorPreviewAsPlayer;

  AuthState copyWith({
    AuthUser? user,
    bool clearUser = false,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
    bool? editorPreviewAsPlayer,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      editorPreviewAsPlayer:
          editorPreviewAsPlayer ?? this.editorPreviewAsPlayer,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._service, this._ref) : super(const AuthState()) {
    _restoreSession();
  }

  final AuthService _service;
  final Ref _ref;

  Future<void> _restoreSession() async {
    final existing = await _service.getCurrentAuthenticatedUser();
    if (existing != null && mounted) {
      if (existing.teamName.isNotEmpty) {
        _ref.read(teamProvider.notifier).setTeamIdentity(
              teamName: existing.teamName,
              managerName: existing.name,
            );
      }
      state = state.copyWith(user: existing, clearError: true);
    }
  }

  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    final res = await _service.signInWithEmail(email: email, password: password);
    return _applyResult(res);
  }

  Future<bool> signUpWithEmail({
    required String email,
    required String password,
    required String name,
    required String teamName,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    final res = await _service.signUpWithEmail(
      email: email,
      password: password,
      name: name,
      teamName: teamName,
    );
    return _applyResult(res);
  }

  Future<bool> signInWithGoogle() async {
    state = state.copyWith(isLoading: true, clearError: true);
    final res = await _service.signInWithGoogle();
    return _applyResult(res);
  }

  Future<bool> signInWithFacebook() async {
    state = state.copyWith(isLoading: true, clearError: true);
    final res = await _service.signInWithFacebook();
    return _applyResult(res);
  }

  Future<bool> signInAsEditor({
    String? email,
    String? password,
    String? pin,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    final res = await _service.signInAsEditor(
      email: email,
      password: password,
      pin: pin,
    );
    return _applyResult(res);
  }

  Future<void> completeTeamNameSetup(String teamName) async {
    final current = state.user;
    if (current == null) return;
    final updated = await _service.completeTeamNameSetup(
      user: current,
      teamName: teamName,
    );
    _ref.read(teamProvider.notifier).setTeamIdentity(
          teamName: updated.teamName,
          managerName: updated.name,
        );
    state = state.copyWith(user: updated, clearError: true);
  }

  void toggleEditorPreviewMode(bool previewAsPlayer) {
    state = state.copyWith(editorPreviewAsPlayer: previewAsPlayer);
  }

  Future<void> signOut() async {
    await _service.signOut();
    state = const AuthState();
  }

  bool _applyResult(AuthResult res) {
    if (!mounted) return false;
    if (!res.success) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: res.errorMessage ?? 'Erro de autenticação.',
      );
      return false;
    }

    if (res.isPendingOAuthRedirect) {
      state = state.copyWith(isLoading: false, clearError: true);
      return true;
    }

    final user = res.user;
    if (user != null && user.teamName.isNotEmpty) {
      _ref.read(teamProvider.notifier).setTeamIdentity(
            teamName: user.teamName,
            managerName: user.name,
          );
    }

    state = state.copyWith(
      user: user,
      isLoading: false,
      clearError: true,
      editorPreviewAsPlayer: false,
    );
    return true;
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>(
  (ref) => AuthNotifier(ref.watch(authServiceProvider), ref),
);
