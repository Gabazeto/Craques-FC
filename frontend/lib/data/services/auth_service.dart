import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_service.dart';

enum UserRole {
  user('user'),
  editor('editor'),
  admin('admin');

  const UserRole(this.dbValue);
  final String dbValue;

  bool get isEditor => this == UserRole.editor || this == UserRole.admin;

  static UserRole fromDb(String? value) {
    return UserRole.values.firstWhere(
      (r) => r.dbValue == value?.toLowerCase(),
      orElse: () => UserRole.user,
    );
  }
}

class AuthUser {
  const AuthUser({
    required this.id,
    required this.email,
    required this.name,
    required this.teamName,
    required this.role,
    this.needsTeamNameSetup = false,
  });

  final String id;
  final String email;
  final String name;
  final String teamName;
  final UserRole role;
  final bool needsTeamNameSetup;

  AuthUser copyWith({
    String? name,
    String? teamName,
    UserRole? role,
    bool? needsTeamNameSetup,
  }) {
    return AuthUser(
      id: id,
      email: email,
      name: name ?? this.name,
      teamName: teamName ?? this.teamName,
      role: role ?? this.role,
      needsTeamNameSetup: needsTeamNameSetup ?? this.needsTeamNameSetup,
    );
  }
}

class AuthResult {
  const AuthResult({
    required this.success,
    this.user,
    this.errorMessage,
    this.isPendingOAuthRedirect = false,
  });

  final bool success;
  final AuthUser? user;
  final String? errorMessage;
  final bool isPendingOAuthRedirect;
}

/// Serviço de autenticação integrado ao Supabase Auth (`supabase_flutter`)
/// com modo fallback local automático para preview imediato.
class AuthService {
  static const String _configuredEditorPin =
      String.fromEnvironment('EDITOR_ACCESS_PIN', defaultValue: '2026');

  bool get isSupabaseConfigured => SupabaseBackendService.isReady;

  SupabaseClient? get _client =>
      isSupabaseConfigured ? Supabase.instance.client : null;

  /// Restaura sessão existente do Supabase (ex: retorno de login OAuth Google/Facebook).
  Future<AuthUser?> getCurrentAuthenticatedUser() async {
    final client = _client;
    final supaUser = client?.auth.currentUser;
    if (client == null || supaUser == null) return null;

    return _loadUserProfile(
      supaUser.id,
      supaUser.email ?? '',
      fallbackName:
          supaUser.userMetadata?['full_name']?.toString() ?? 'Cartoleiro',
    );
  }

  /// Login direto com E-mail e Senha.
  Future<AuthResult> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      return const AuthResult(
        success: false,
        errorMessage: 'Informe um e-mail válido.',
      );
    }
    if (password.length < 6) {
      return const AuthResult(
        success: false,
        errorMessage: 'A senha deve ter pelo menos 6 caracteres.',
      );
    }

    final client = _client;
    if (client == null) {
      // Modo fallback local para testes imediatos
      return AuthResult(
        success: true,
        user: AuthUser(
          id: 'local_user_${cleanEmail.hashCode}',
          email: cleanEmail,
          name: cleanEmail.split('@').first,
          teamName: 'Esquadrão Azul',
          role: UserRole.user,
        ),
      );
    }

    try {
      final response = await client.auth.signInWithPassword(
        email: cleanEmail,
        password: password,
      );
      final authUser = response.user;
      if (authUser == null) {
        return const AuthResult(
          success: false,
          errorMessage: 'Não foi possível autenticar. Verifique suas credenciais.',
        );
      }

      final profile = await _loadUserProfile(
        authUser.id,
        authUser.email ?? cleanEmail,
      );
      return AuthResult(success: true, user: profile);
    } on AuthException catch (e) {
      return AuthResult(success: false, errorMessage: e.message);
    } catch (_) {
      return const AuthResult(
        success: false,
        errorMessage: 'Erro ao conectar ao serviço de autenticação.',
      );
    }
  }

  /// Criação de conta com E-mail, Senha, Nome e Nome do Time.
  Future<AuthResult> signUpWithEmail({
    required String email,
    required String password,
    required String name,
    required String teamName,
  }) async {
    final cleanEmail = email.trim();
    final cleanName = name.trim();
    final cleanTeam = teamName.trim();

    if (cleanName.length < 2) {
      return const AuthResult(
        success: false,
        errorMessage: 'Informe seu nome completo.',
      );
    }
    if (cleanTeam.length < 3) {
      return const AuthResult(
        success: false,
        errorMessage: 'Escolha um nome para o seu time (mínimo 3 caracteres).',
      );
    }
    if (cleanEmail.isEmpty || !cleanEmail.contains('@')) {
      return const AuthResult(
        success: false,
        errorMessage: 'Informe um e-mail válido.',
      );
    }
    if (password.length < 6) {
      return const AuthResult(
        success: false,
        errorMessage: 'A senha deve ter pelo menos 6 caracteres.',
      );
    }

    final client = _client;
    if (client == null) {
      return AuthResult(
        success: true,
        user: AuthUser(
          id: 'local_user_${cleanEmail.hashCode}',
          email: cleanEmail,
          name: cleanName,
          teamName: cleanTeam,
          role: UserRole.user,
        ),
      );
    }

    try {
      final response = await client.auth.signUp(
        email: cleanEmail,
        password: password,
        data: {'full_name': cleanName, 'nome_time': cleanTeam},
      );
      final authUser = response.user;
      if (authUser == null) {
        return const AuthResult(
          success: false,
          errorMessage: 'Não foi possível criar a conta.',
        );
      }

      await client.from('users').upsert({
        'id': authUser.id,
        'nome': cleanName,
        'nome_time': cleanTeam,
        'role': 'user',
      });

      return AuthResult(
        success: true,
        user: AuthUser(
          id: authUser.id,
          email: cleanEmail,
          name: cleanName,
          teamName: cleanTeam,
          role: UserRole.user,
        ),
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, errorMessage: e.message);
    } catch (_) {
      return const AuthResult(
        success: false,
        errorMessage: 'Erro ao cadastrar usuário no Supabase.',
      );
    }
  }

  /// Login social via Google (Gmail).
  Future<AuthResult> signInWithGoogle() async {
    final client = _client;
    if (client == null) {
      return const AuthResult(
        success: true,
        user: AuthUser(
          id: 'local_google_user',
          email: 'cartoleiro@gmail.com',
          name: 'Jogador Google',
          teamName: '',
          role: UserRole.user,
          needsTeamNameSetup: true,
        ),
      );
    }

    try {
      await client.auth.signInWithOAuth(OAuthProvider.google);
      return const AuthResult(
        success: true,
        isPendingOAuthRedirect: true,
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, errorMessage: e.message);
    } catch (_) {
      return const AuthResult(
        success: false,
        errorMessage: 'Não foi possível iniciar o login com Google.',
      );
    }
  }

  /// Login social via Facebook.
  Future<AuthResult> signInWithFacebook() async {
    final client = _client;
    if (client == null) {
      return const AuthResult(
        success: true,
        user: AuthUser(
          id: 'local_facebook_user',
          email: 'jogador@facebook.com',
          name: 'Jogador Facebook',
          teamName: '',
          role: UserRole.user,
          needsTeamNameSetup: true,
        ),
      );
    }

    try {
      await client.auth.signInWithOAuth(OAuthProvider.facebook);
      return const AuthResult(
        success: true,
        isPendingOAuthRedirect: true,
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, errorMessage: e.message);
    } catch (_) {
      return const AuthResult(
        success: false,
        errorMessage: 'Não foi possível iniciar o login com Facebook.',
      );
    }
  }

  /// Acesso exclusivo para Editor / Administrador (valida `role = 'editor'` ou PIN local).
  Future<AuthResult> signInAsEditor({
    String? email,
    String? password,
    String? pin,
  }) async {
    final cleanPin = pin?.trim() ?? '';
    final cleanEmail = email?.trim() ?? '';
    final cleanPass = password ?? '';

    final client = _client;
    if (client == null) {
      // Modo fallback local: aceita PIN configurado (default 2026) ou credenciais de editor
      final validPin =
          cleanPin.isNotEmpty && cleanPin == _configuredEditorPin;
      final validLocalCreds = cleanEmail.isNotEmpty &&
          cleanEmail.contains('@') &&
          cleanPass.length >= 6;

      if (!validPin && !validLocalCreds) {
        return const AuthResult(
          success: false,
          errorMessage:
              'PIN inválido ou credenciais incompletas. Use o PIN 2026 para teste local.',
        );
      }

      return AuthResult(
        success: true,
        user: AuthUser(
          id: 'local_editor_1',
          email: validLocalCreds ? cleanEmail : 'editor@craquefc.app',
          name: 'Editor CraqueFC',
          teamName: 'Esquadrão Oficial',
          role: UserRole.editor,
        ),
      );
    }

    // Com Supabase configurado: valida login e checa `users.role`
    if (cleanEmail.isEmpty || cleanPass.length < 6) {
      return const AuthResult(
        success: false,
        errorMessage: 'Informe e-mail e senha de Editor válidos.',
      );
    }

    try {
      final response = await client.auth.signInWithPassword(
        email: cleanEmail,
        password: cleanPass,
      );
      final authUser = response.user;
      if (authUser == null) {
        return const AuthResult(
          success: false,
          errorMessage: 'Credenciais inválidas.',
        );
      }

      final profile = await _loadUserProfile(
        authUser.id,
        authUser.email ?? cleanEmail,
      );

      if (!profile.role.isEditor) {
        await client.auth.signOut();
        return const AuthResult(
          success: false,
          errorMessage:
              'Acesso negado: sua conta não possui permissão de Editor (role = editor).',
        );
      }

      return AuthResult(success: true, user: profile);
    } on AuthException catch (e) {
      return AuthResult(success: false, errorMessage: e.message);
    } catch (_) {
      return const AuthResult(
        success: false,
        errorMessage: 'Erro ao verificar permissão de Editor.',
      );
    }
  }

  /// Salva o Nome do Time escolhido no primeiro acesso via login social.
  Future<AuthUser> completeTeamNameSetup({
    required AuthUser user,
    required String teamName,
  }) async {
    final cleanTeam = teamName.trim();
    final client = _client;

    if (client != null) {
      try {
        await client.from('users').upsert({
          'id': user.id,
          'nome': user.name,
          'nome_time': cleanTeam,
          'role': user.role.dbValue,
        });
      } catch (_) {
        // Segue em memória se offline
      }
    }

    return user.copyWith(
      teamName: cleanTeam,
      needsTeamNameSetup: false,
    );
  }

  Future<void> signOut() async {
    final client = _client;
    if (client != null) {
      try {
        await client.auth.signOut();
      } catch (_) {}
    }
  }

  Future<AuthUser> _loadUserProfile(
    String userId,
    String email, {
    String fallbackName = 'Cartoleiro',
  }) async {
    final client = _client;
    if (client == null) {
      return AuthUser(
        id: userId,
        email: email,
        name: fallbackName,
        teamName: 'Esquadrão Azul',
        role: UserRole.user,
      );
    }

    try {
      final row = await client
          .from('users')
          .select('nome, nome_time, role')
          .eq('id', userId)
          .maybeSingle();

      if (row == null) {
        return AuthUser(
          id: userId,
          email: email,
          name: fallbackName,
          teamName: '',
          role: UserRole.user,
          needsTeamNameSetup: true,
        );
      }

      final teamName = (row['nome_time'] ?? '').toString().trim();
      return AuthUser(
        id: userId,
        email: email,
        name: (row['nome'] ?? fallbackName).toString(),
        teamName: teamName,
        role: UserRole.fromDb(row['role']?.toString()),
        needsTeamNameSetup: teamName.isEmpty,
      );
    } catch (_) {
      return AuthUser(
        id: userId,
        email: email,
        name: fallbackName,
        teamName: 'Esquadrão Azul',
        role: UserRole.user,
      );
    }
  }
}
