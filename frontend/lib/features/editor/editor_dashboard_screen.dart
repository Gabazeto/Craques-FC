import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/player_card.dart';
import '../../core/widgets/player_status_badge.dart';
import '../../data/models/club.dart';
import '../../data/models/player.dart';
import '../../data/models/sponsor.dart';
import '../../data/services/supabase_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/market_provider.dart';
import '../../providers/team_provider.dart';

class EditorDashboardScreen extends ConsumerStatefulWidget {
  const EditorDashboardScreen({super.key});

  @override
  ConsumerState<EditorDashboardScreen> createState() =>
      _EditorDashboardScreenState();
}

class _EditorDashboardScreenState extends ConsumerState<EditorDashboardScreen> {
  final TextEditingController _playerSearchController = TextEditingController();
  final TextEditingController _leagueIdController =
      TextEditingController(text: '477');
  final TextEditingController _seasonController =
      TextEditingController(text: '2027');
  final TextEditingController _compNameController =
      TextEditingController(text: 'Gauchão 2027');
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _publicUrlController = TextEditingController();

  String _playerQuery = '';
  bool _isSyncing = false;
  bool _obscureApiKey = true;
  double _syncProgress = 0.0;
  String _syncStatusText = '';
  SyncGauchaoResult? _syncResult;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadOnlineSettings);
  }

  Future<void> _loadOnlineSettings() async {
    final syncSvc = ref.read(apiFootballSyncServiceProvider);
    final savedKey = await syncSvc.loadSavedApiKey();
    final savedUrl = await syncSvc.loadPublicSiteUrl();
    if (!mounted) return;
    setState(() {
      if (_apiKeyController.text.isEmpty && savedKey.isNotEmpty) {
        _apiKeyController.text = savedKey;
      }
      if (_publicUrlController.text.isEmpty && savedUrl.isNotEmpty) {
        _publicUrlController.text = savedUrl;
      }
    });
  }

  @override
  void dispose() {
    _playerSearchController.dispose();
    _leagueIdController.dispose();
    _seasonController.dispose();
    _compNameController.dispose();
    _apiKeyController.dispose();
    _publicUrlController.dispose();
    super.dispose();
  }

  Future<void> _saveApiKey() async {
    final key = _apiKeyController.text.trim();
    await ref.read(apiFootballSyncServiceProvider).saveApiKey(key);
    if (!mounted) return;
    _showSnack(
      key.isEmpty
          ? 'Chave API-Football removida deste navegador.'
          : 'Chave API-Football salva com segurança neste navegador.',
    );
  }

  Future<void> _openPublicSite() async {
    final raw = _publicUrlController.text.trim();
    await ref.read(apiFootballSyncServiceProvider).savePublicSiteUrl(raw);
    final uri = Uri.tryParse(raw);
    if (uri == null || !uri.hasScheme) {
      if (mounted) {
        _showSnack('Informe uma URL válida iniciando com https://');
      }
      return;
    }
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      _showSnack('Não foi possível abrir o link automaticamente.');
    }
  }

  Future<void> _copyPublicLink() async {
    final raw = _publicUrlController.text.trim();
    if (raw.isEmpty) {
      _showSnack('Informe o link público do GitHub Pages antes de copiar.');
      return;
    }
    await ref.read(apiFootballSyncServiceProvider).savePublicSiteUrl(raw);
    await Clipboard.setData(ClipboardData(text: raw));
    if (!mounted) return;
    _showSnack('Link público copiado para compartilhar!');
  }

  Future<void> _runSync() async {
    final leagueId = int.tryParse(_leagueIdController.text.trim()) ?? 477;
    final season = int.tryParse(_seasonController.text.trim()) ?? 2027;
    final compName = _compNameController.text.trim().isEmpty
        ? 'Gauchão 2027'
        : _compNameController.text.trim();
    final directKey = _apiKeyController.text.trim();
    if (directKey.isNotEmpty) {
      await ref.read(apiFootballSyncServiceProvider).saveApiKey(directKey);
    }

    setState(() {
      _isSyncing = true;
      _syncProgress = 0.08;
      _syncStatusText = directKey.isNotEmpty
          ? 'Conectando direto à API-Football...'
          : 'Conectando ao servidor de sincronização...';
      _syncResult = null;
    });

    final result = await ref.read(competitionsProvider.notifier).syncGauchao(
          apiLeagueId: leagueId,
          targetSeason: season,
          competitionName: compName,
          directApiKey: directKey,
          onProgress: (progress, statusText) {
            if (!mounted) return;
            setState(() {
              _syncProgress = progress.clamp(0.0, 1.0);
              _syncStatusText = statusText;
            });
          },
        );

    if (!mounted) return;
    setState(() {
      _isSyncing = false;
      _syncProgress = result.success ? 1.0 : 0.0;
      _syncStatusText = result.success
          ? '${result.playersCount} jogadores com fotos importados!'
          : 'Falha ao sincronizar.';
      _syncResult = result;
    });

    _showSnack(
      result.success
          ? 'Sincronização concluída: ${result.playersCount} jogadores importados!'
          : 'Erro na sincronização: ${result.error}',
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: AppColors.cardDarkBar,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _openSponsorModal({Sponsor? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.nome ?? '');
    final bannerCtrl = TextEditingController(text: existing?.bannerUrl ?? '');
    final linkCtrl = TextEditingController(text: existing?.linkDestino ?? '');
    SponsorPlacement placement =
        existing?.localExibicao ?? SponsorPlacement.campoTopo;
    bool ativo = existing?.ativo ?? true;

    final saved = await showDialog<Sponsor>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return AlertDialog(
              backgroundColor: AppColors.surfaceCard,
              title: Text(
                existing == null
                    ? 'Novo Patrocinador'
                    : 'Editar Patrocinador',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  color: AppColors.textPrimary,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nome / Texto do Banner',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: bannerCtrl,
                      decoration: const InputDecoration(
                        labelText: 'URL do Banner (banner_url)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: linkCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Link de Destino',
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<SponsorPlacement>(
                      initialValue: placement,
                      isExpanded: true,
                      dropdownColor: AppColors.surfaceCard,
                      decoration: const InputDecoration(
                        labelText: 'Local de Exibição',
                      ),
                      items: [
                        for (final p in SponsorPlacement.values)
                          DropdownMenuItem(
                            value: p,
                            child: Text(p.label),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setModalState(() => placement = v);
                      },
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Ativo no App',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      value: ativo,
                      activeThumbColor: AppColors.pitchGreen,
                      onChanged: (v) => setModalState(() => ativo = v),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final result = Sponsor(
                      id: existing?.id ??
                          'sp_${DateTime.now().millisecondsSinceEpoch}',
                      nome: nameCtrl.text.trim().isEmpty
                          ? 'Patrocinador Oficial'
                          : nameCtrl.text.trim(),
                      bannerUrl: bannerCtrl.text.trim(),
                      linkDestino: linkCtrl.text.trim(),
                      localExibicao: placement,
                      ativo: ativo,
                      tagline: nameCtrl.text.trim().isEmpty
                          ? null
                          : nameCtrl.text.trim().toUpperCase(),
                    );
                    Navigator.of(ctx).pop(result);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.electricBlue,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Salvar'),
                ),
              ],
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    bannerCtrl.dispose();
    linkCtrl.dispose();

    if (saved != null) {
      await ref.read(sponsorsProvider.notifier).upsertSponsor(saved);
      if (mounted) _showSnack('Patrocinador "${saved.nome}" atualizado!');
    }
  }

  @override
  Widget build(BuildContext context) {
    final sponsors = ref.watch(sponsorsProvider);
    final catalogState = ref.watch(playersCatalogProvider);
    final players = catalogState.players;
    final clubs = ref.watch(clubsCatalogProvider);
    final roundState = ref.watch(roundControlProvider);
    final team = ref.watch(teamProvider);
    final competitions = ref.watch(competitionsProvider);

    final filteredPlayers = players.where((p) {
      if (_playerQuery.trim().isEmpty) return true;
      return p.nome.toLowerCase().contains(_playerQuery.trim().toLowerCase());
    }).toList();

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.surfaceCard,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.goldSoft,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.admin_panel_settings_rounded,
                  color: AppColors.goldDark,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Flexible(
                child: Text(
                  'Painel do Editor',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton.icon(
              onPressed: () => ref
                  .read(authProvider.notifier)
                  .toggleEditorPreviewMode(true),
              icon: const Icon(
                Icons.sports_soccer_rounded,
                size: 17,
                color: AppColors.electricBlue,
              ),
              label: const Text(
                'Visão do Jogo',
                style: TextStyle(
                  color: AppColors.electricBlue,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Sair',
              onPressed: () => ref.read(authProvider.notifier).signOut(),
              icon: const Icon(
                Icons.logout_rounded,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: AppColors.electricBlue,
            indicatorWeight: 3,
            labelColor: AppColors.electricBlue,
            unselectedLabelColor: AppColors.textSecondary,
            labelStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            tabs: [
              Tab(text: 'Campeonatos'),
              Tab(text: 'Patrocinadores'),
              Tab(text: 'Atletas'),
              Tab(text: 'Rodada'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // ABA 1: Campeonatos & Sincronização API-Football
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                Builder(
                  builder: (context) {
                    final playersCatalog =
                        ref.watch(playersCatalogProvider).players;
                    final withPhotoCount = playersCatalog
                        .where((p) => p.photoUrl.trim().isNotEmpty)
                        .length;
                    final supabaseReady = SupabaseBackendService.isReady;
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.public_rounded,
                                  color: AppColors.electricBlue,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'Publicação & Site Online',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15.5,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: supabaseReady
                                        ? AppColors.pitchGreenSoft
                                        : AppColors.goldSoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    supabaseReady
                                        ? 'Supabase Online'
                                        : 'Modo Local',
                                    style: TextStyle(
                                      color: supabaseReady
                                          ? AppColors.pitchGreenDark
                                          : AppColors.goldDark,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceSubtle,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppColors.borderSoft,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.photo_camera_front_rounded,
                                    size: 18,
                                    color: AppColors.electricBlue,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Atletas com foto real carregada: '
                                      '$withPhotoCount de ${playersCatalog.length}',
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12.5,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _apiKeyController,
                                    obscureText: _obscureApiKey,
                                    decoration: InputDecoration(
                                      labelText: 'API_FOOTBALL_KEY (Sync Online)',
                                      hintText: 'Cole sua chave da API-Football',
                                      suffixIcon: IconButton(
                                        tooltip: _obscureApiKey
                                            ? 'Mostrar chave'
                                            : 'Ocultar chave',
                                        onPressed: () => setState(() {
                                          _obscureApiKey = !_obscureApiKey;
                                        }),
                                        icon: Icon(
                                          _obscureApiKey
                                              ? Icons.visibility_rounded
                                              : Icons.visibility_off_rounded,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: OutlinedButton(
                                    onPressed: _saveApiKey,
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 14,
                                      ),
                                    ),
                                    child: const Text('Salvar Chave'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: _isSyncing ? null : _runSync,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.electricBlue,
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 13),
                                ),
                                icon: _isSyncing
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.sync_rounded),
                                label: Text(
                                  _isSyncing
                                      ? 'Sincronizando Online...'
                                      : 'Sincronizar Fotos e Elencos Agora',
                                ),
                              ),
                            ),
                            if (_isSyncing || _syncStatusText.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  minHeight: 7,
                                  value: _isSyncing
                                      ? (_syncProgress > 0
                                          ? _syncProgress
                                          : null)
                                      : _syncProgress,
                                  backgroundColor: AppColors.surfaceSubtle,
                                  color: (_syncResult != null &&
                                          !_syncResult!.success)
                                      ? AppColors.alertRed
                                      : AppColors.pitchGreen,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _syncStatusText,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: (_syncResult != null &&
                                          !_syncResult!.success)
                                      ? AppColors.alertRed
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            TextField(
                              controller: _publicUrlController,
                              keyboardType: TextInputType.url,
                              decoration: const InputDecoration(
                                labelText: 'URL Pública do Site (GitHub Pages)',
                                hintText:
                                    'https://SEU-USUARIO.github.io/craquefc/',
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _openPublicSite,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.pitchGreen,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Abrir Site Online',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _copyPublicLink,
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                      ),
                                    ),
                                    icon: const Icon(Icons.copy_rounded, size: 18),
                                    label: const Text(
                                      'Copiar Link',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.cloud_sync_rounded,
                              color: AppColors.electricBlue,
                              size: 20,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Sincronização API-Football',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15.5,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ActionChip(
                              label: const Text('Gauchão 2027 (ID 477)'),
                              backgroundColor: AppColors.electricBlueSoft,
                              labelStyle: const TextStyle(
                                color: AppColors.electricBlue,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                              onPressed: () {
                                _leagueIdController.text = '477';
                                _seasonController.text = '2027';
                                _compNameController.text = 'Gauchão 2027';
                              },
                            ),
                            ActionChip(
                              label: const Text('Brasileirão (ID 71)'),
                              backgroundColor: AppColors.surfaceSubtle,
                              labelStyle: const TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                              onPressed: () {
                                _leagueIdController.text = '71';
                                _seasonController.text = '2026';
                                _compNameController.text =
                                    'Brasileirão Série A';
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _leagueIdController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'API League ID',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _seasonController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  labelText: 'Temporada',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _compNameController,
                          decoration: const InputDecoration(
                            labelText: 'Nome do Campeonato',
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _isSyncing ? null : _runSync,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.pitchGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                            ),
                            icon: _isSyncing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.download_rounded),
                            label: Text(
                              _isSyncing
                                  ? 'Sincronizando...'
                                  : 'Sincronizar Gauchão 2027',
                            ),
                          ),
                        ),
                        if (_syncResult != null) ...[
                          const SizedBox(height: 12),
                          if (!_syncResult!.success)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.alertRedSoft,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppColors.alertRed.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Falha na Sincronização',
                                    style: TextStyle(
                                      color: AppColors.alertRed,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _syncResult!.error ??
                                        'Erro desconhecido ao sincronizar.',
                                    style: const TextStyle(
                                      color: AppColors.alertRed,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.pitchGreenSoft,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppColors.pitchGreen
                                      .withValues(alpha: 0.4),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Sincronizado: ${_syncResult!.clubsCount} clubes e ${_syncResult!.playersCount} fotos reais (season API=${_syncResult!.apiSeasonUsed ?? 2026})',
                                    style: const TextStyle(
                                      color: AppColors.pitchGreenDark,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  if (_syncResult!.samplePlayers.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    const Text(
                                      'Amostra importada:',
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    for (final sample
                                        in _syncResult!.samplePlayers)
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 6),
                                        child: Row(
                                          children: [
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              child: Image.network(
                                                resolvePlayerPhotoUrl(
                                                  Player(
                                                    id: '${sample.apiExternalId}',
                                                    apiExternalId:
                                                        sample.apiExternalId,
                                                    nome: sample.nome,
                                                    posicao: PlayerPosition.mei,
                                                    clubId: '',
                                                    photoUrl: sample.photoUrl,
                                                    preco: 10,
                                                    mediaPontos: 0,
                                                    ultimaPontuacao: 0,
                                                    variacaoPreco: 0,
                                                    status:
                                                        PlayerStatus.provavel,
                                                  ),
                                                ),
                                                width: 32,
                                                height: 32,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) =>
                                                    const Icon(
                                                  Icons.person_rounded,
                                                  size: 28,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '${sample.nome} (${sample.posicao} • ${sample.clube})',
                                                    style: const TextStyle(
                                                      color: AppColors.textPrimary,
                                                      fontWeight: FontWeight.w700,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                  Text(
                                                    sample.photoUrl,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: AppColors.textMuted,
                                                      fontSize: 10,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Campeonatos Visíveis para Jogadores',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14.5,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                for (final comp in competitions) ...[
                  Card(
                    child: SwitchListTile(
                      value: comp.ativo,
                      activeThumbColor: AppColors.pitchGreen,
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              comp.displayLabel,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        'API ID: ${comp.apiLeagueId} • Temporada ${comp.temporada}',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      onChanged: (val) {
                        ref
                            .read(competitionsProvider.notifier)
                            .toggleActive(comp.id, val);
                        _showSnack(
                          '${comp.nome} ${val ? 'ativado' : 'ocultado'} para jogadores.',
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),

            // ABA 2: Gerenciar Patrocinadores
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _openSponsorModal(),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.electricBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Cadastrar Patrocinador'),
                  ),
                ),
                const SizedBox(height: 14),
                for (final sponsor in sponsors) ...[
                  Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: sponsor.ativo
                              ? AppColors.goldSoft
                              : AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.campaign_rounded,
                          color: sponsor.ativo
                              ? AppColors.goldDark
                              : AppColors.textMuted,
                        ),
                      ),
                      title: Text(
                        sponsor.nome,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        '${sponsor.localExibicao.label} • ${sponsor.ativo ? 'Ativo' : 'Inativo'}',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      trailing: IconButton(
                        icon: const Icon(
                          Icons.edit_outlined,
                          color: AppColors.electricBlue,
                        ),
                        onPressed: () => _openSponsorModal(existing: sponsor),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),

            // ABA 2: Status dos Jogadores & Em Alta
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                TextField(
                  controller: _playerSearchController,
                  onChanged: (v) => setState(() => _playerQuery = v),
                  decoration: const InputDecoration(
                    hintText: 'Filtrar atleta para editar status...',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                for (final player in filteredPlayers) ...[
                  Builder(
                    builder: (context) {
                      final club = clubs.firstWhere(
                        (c) => c.id == player.clubId,
                        orElse: () => Club(
                          id: player.clubId,
                          nome: 'Clube',
                          sigla: 'CLU',
                          corPrimaria: AppColors.electricBlue,
                          corSecundaria: Colors.white,
                        ),
                      );
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  PlayerPhotoBox(
                                    player: player,
                                    club: club,
                                    width: 44,
                                    height: 44,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          player.nome,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 14.5,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        Text(
                                          '${club.sigla} • ${player.posicao.code}',
                                          style: const TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text(
                                        'Em Alta',
                                        style: TextStyle(
                                          color: AppColors.goldDark,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                      Switch(
                                        value: player.emAlta,
                                        activeThumbColor: AppColors.gold,
                                        onChanged: (val) {
                                          ref
                                              .read(playersCatalogProvider
                                                  .notifier)
                                              .updatePlayerEditorFields(
                                                playerId: player.id,
                                                emAlta: val,
                                              );
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final st in PlayerStatus.values)
                                    ChoiceChip(
                                      label: PlayerStatusBadge(status: st),
                                      selected: player.status == st,
                                      selectedColor: AppColors.electricBlueSoft,
                                      backgroundColor: AppColors.surfaceSubtle,
                                      side: BorderSide(
                                        color: player.status == st
                                            ? AppColors.electricBlue
                                            : AppColors.borderSoft,
                                      ),
                                      onSelected: (_) {
                                        ref
                                            .read(playersCatalogProvider
                                                .notifier)
                                            .updatePlayerEditorFields(
                                              playerId: player.id,
                                              status: st,
                                            );
                                        _showSnack(
                                          '${player.nome} marcado como ${st.label}.',
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),

            // ABA 3: Controle da Rodada
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Rodada ${roundState.roundNumber}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: roundState.isMarketOpen
                                    ? AppColors.pitchGreenSoft
                                    : AppColors.goldSoft,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                roundState.statusLabel,
                                style: TextStyle(
                                  color: roundState.isMarketOpen
                                      ? AppColors.pitchGreenDark
                                      : AppColors.goldDark,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  ref
                                      .read(roundControlProvider.notifier)
                                      .setRoundStatus('aberta');
                                  _showSnack('Mercado Aberto!');
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.pitchGreen,
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                ),
                                icon: const Icon(Icons.lock_open_rounded,
                                    size: 18),
                                label: const Text('Abrir Mercado'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  ref
                                      .read(roundControlProvider.notifier)
                                      .setRoundStatus('em_andamento');
                                  _showSnack(
                                    'Mercado fechado e rodada em andamento!',
                                  );
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.alertRed,
                                  foregroundColor: Colors.white,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                ),
                                icon: const Icon(Icons.lock_outline_rounded,
                                    size: 18),
                                label: const Text('Fechar Mercado'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              final fielded = team.fieldedPlayers;
                              if (fielded.isNotEmpty) {
                                ref
                                    .read(liveStatsProvider.notifier)
                                    .simulateLiveUpdate(fielded.first.id);
                              }
                              ref
                                  .read(roundControlProvider.notifier)
                                  .markManualScoreSync();
                              _showSnack(
                                'Atualização manual de pontuação disparada!',
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.electricBlue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                            ),
                            icon: const Icon(Icons.sync_rounded),
                            label: const Text(
                              'Disparar Atualização de Pontuação',
                            ),
                          ),
                        ),
                        if (roundState.lastScoreSyncAt != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            'Última sincronização manual: ${roundState.lastScoreSyncAt!.hour.toString().padLeft(2, '0')}:${roundState.lastScoreSyncAt!.minute.toString().padLeft(2, '0')}:${roundState.lastScoreSyncAt!.second.toString().padLeft(2, '0')}',
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
