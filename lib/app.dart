import 'dart:async';

import 'package:flutter/material.dart';

import 'controllers/theme_controller.dart';
import 'widgets/auth/account_navigation_scope.dart';
import 'controllers/auth_controller.dart';
import 'data/supabase_auth_repository.dart';
import 'data/community_repository.dart';
import 'data/supabase_community_repository.dart';
import 'data/share_identification_draft_store.dart';
import 'screens/community/sighting_form_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'models/species_model.dart';
import 'core/theme/app_theme.dart';
import 'screens/home/home_screen.dart';
import 'services/supabase_service.dart';
import 'widgets/intro/app_intro.dart';
import 'widgets/intro/intro_status.dart';

class EcoLensApp extends StatefulWidget {
  final SupabaseService? supabaseService;
  final Future<List<SpeciesModel>> Function()? fetchPublishedSpecies;
  final AuthController? authController;
  final ShareIdentificationDraftStore? shareDraftStore;
  final CommunityRepository? communityRepository;

  /// Mostra a abertura animada sobre a Home (desligada nos testes).
  final bool showIntro;

  const EcoLensApp({
    super.key,
    this.supabaseService,
    this.fetchPublishedSpecies,
    this.authController,
    this.shareDraftStore,
    this.communityRepository,
    this.showIntro = false,
  });

  @override
  State<EcoLensApp> createState() => _EcoLensAppState();
}

class _EcoLensAppState extends State<EcoLensApp> {
  late final ThemeController _themeController;
  late final AuthController _authController;
  late bool _showIntro = widget.showIntro;
  late final _introDone = ValueNotifier<bool>(!widget.showIntro);
  final _navigatorKey = GlobalKey<NavigatorState>();
  int _callbackRevision = 0;
  Future<void>? _profileNavigation;
  Future<void> _draftRestoration = Future.value();
  bool _restoredSharingForm = false;
  ShareIdentificationDraftStore get _draftStore =>
      widget.shareDraftStore ?? ShareIdentificationDraftStore();

  @override
  void initState() {
    super.initState();

    _themeController = ThemeController();
    _authController =
        widget.authController ??
        AuthController(
          repository: SupabaseAuthRepository(service: widget.supabaseService),
        );
    _authController.addListener(_onAuthChanged);

    // Recupera o tema salvo anteriormente
    _themeController.loadTheme();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Restore the caller independently of auth outcome, including cold starts
      // and browser cancellation. Home/SOS stay available while storage loads.
      _draftRestoration = _restoreSharingDraft();
      // A primeira tela já está disponível, mesmo sem internet ou sessão.
      unawaited(
        (widget.supabaseService ?? SupabaseService.instance).initialize(),
      );
      unawaited(_authController.initialize());
    });
  }

  @override
  void dispose() {
    _authController.removeListener(_onAuthChanged);
    if (widget.authController == null) _authController.dispose();
    _themeController.dispose();
    _introDone.dispose();
    super.dispose();
  }

  Future<void> _restoreSharingDraft() async {
    try {
      final draft = await _draftStore.load();
      if (!mounted || draft == null || _navigatorKey.currentState == null) {
        return;
      }
      _restoredSharingForm = true;
      unawaited(
        _navigatorKey.currentState!
            .push<void>(
              MaterialPageRoute(
                settings: const RouteSettings(
                  name: '/community/resume-sharing',
                ),
                builder: (_) => SightingFormScreen(
                  repository:
                      widget.communityRepository ??
                      SupabaseCommunityRepository(),
                  municipalities: draft.municipalities,
                  restoredDraft: draft,
                  draftStore: _draftStore,
                ),
              ),
            )
            .whenComplete(() => _restoredSharingForm = false),
      );
    } catch (_) {
      // Never print photo, fields, callback URI or session data.
      if (!mounted) return;
      final context = _navigatorKey.currentContext;
      if (context != null && context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível recuperar o rascunho local. Seus registros publicados não foram alterados.',
            ),
          ),
        );
      }
    }
  }

  void _onAuthChanged() {
    if (!mounted || _authController.callbackRevision == _callbackRevision) {
      return;
    }
    _callbackRevision = _authController.callbackRevision;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // A callback error/recovery must not outrun local caller restoration.
      await _draftRestoration;
      if (mounted) {
        _openProfile(
          returnLabel: _restoredSharingForm ? 'Voltar ao avistamento' : null,
        );
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _openProfile({String? returnLabel}) {
    final pending = _profileNavigation;
    if (pending != null) return pending;
    if (_navigatorKey.currentState == null) return Future.value();
    final navigation = _showProfile(returnLabel);
    _profileNavigation = navigation;
    navigation.whenComplete(() {
      _profileNavigation = null;
    });
    return navigation;
  }

  Future<void> _showProfile(String? returnLabel) async {
    if (returnLabel != null) await _authController.synchronizeSession();
    if (!mounted || _navigatorKey.currentState == null) return;
    await _navigatorKey.currentState!.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(
          controller: _authController,
          returnLabel: returnLabel,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _themeController,
      builder: (context, child) {
        return MaterialApp(
          navigatorKey: _navigatorKey,
          builder: (context, child) {
            final scale = _themeController.textScale;
            // A Home já carrega por baixo enquanto a abertura toca.
            final content = IntroStatus(
              done: _introDone,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ExcludeSemantics(
                    excluding: _showIntro,
                    child: AccountNavigationScope(
                      openAccount: _openProfile,
                      // No Android 15+ o app desenha atrás da barra de
                      // navegação (edge-to-edge). Várias telas não tinham
                      // SafeArea, e o último item ficava sob os botões do
                      // sistema. Este recuo vale para todas as telas, folhas
                      // e diálogos; as telas que já tinham SafeArea não
                      // recebem recuo em dobro.
                      child: ColoredBox(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        child: SafeArea(top: false, child: child!),
                      ),
                    ),
                  ),
                  if (_showIntro)
                    Positioned.fill(
                      child: AppIntro(
                        onFinished: () {
                          setState(() => _showIntro = false);
                          _introDone.value = true;
                        },
                      ),
                    ),
                ],
              ),
            );
            if (scale == null) return content;
            // Multiplica o ajuste do Android pela escolha feita no app.
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                textScaler: TextScaler.linear(
                  media.textScaler.scale(1) * scale,
                ),
              ),
              child: content,
            );
          },
          // O callback é processado por AuthRepository, não como rota nomeada.
          initialRoute: '/',
          title: 'EcoLens',
          debugShowCheckedModeBanner: false,

          // Temas disponíveis
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,

          // Tema controlado pelo ThemeController
          themeMode: _themeController.themeMode,

          home: HomeScreen(
            themeController: _themeController,
            fetchPublishedSpecies: widget.fetchPublishedSpecies,
            onProfileTap: _openProfile,
            showTour: widget.showIntro,
          ),
        );
      },
    );
  }
}
