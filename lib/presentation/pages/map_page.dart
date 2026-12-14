import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:mappa_prezzi_benzina/core/constants/app_constants.dart';
import 'package:mappa_prezzi_benzina/core/utils/price_level.dart';
import 'package:mappa_prezzi_benzina/domain/entities/gas_station.dart';
import 'package:mappa_prezzi_benzina/domain/entities/user_location.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/auth_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/favorites_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/map_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/location_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/current_location_marker.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/station_card.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/station_pin.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/filter_bottom_sheet.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/updated_at_label.dart';
import 'package:mappa_prezzi_benzina/core/services/geocoding_service.dart';

const _kDesktopBreakpoint = 768.0;

// ── Lista desktop ─────────────────────────────────────────────────────────────
const _kCardSpacing = 12.0;

// ── Carosello mobile ──────────────────────────────────────────────────────────
// Misure concordate con StationCard: ogni card è larga 296 px e alta al
// massimo 204 px. Le stesse costanti sono usate da _scrollToStationInList per
// portare in vista la card del pin selezionato: se cambiano, lo scroll resta
// coerente da solo.
const _kCarouselCardWidth = 296.0;
const _kCarouselCardHeight = 204.0;
const _kCarouselSpacing = 12.0;
const _kCarouselLeadingPadding = 16.0;
const _kCarouselTopPadding = 4.0;
const _kCarouselBottomPadding = 12.0;
const _kCarouselHeight =
    _kCarouselTopPadding + _kCarouselCardHeight + _kCarouselBottomPadding;

// ── Pannello inferiore mobile ─────────────────────────────────────────────────
const _kPanelHandleAreaHeight = 20.0;
// Spazio sotto l'intestazione (comprende un piccolo margine di sicurezza).
const _kPanelHeaderGap = 10.0;

// ── Elementi flottanti sulla mappa ────────────────────────────────────────────
const _kFloatingBarHeight = 52.0;
const _kDesktopSearchMaxWidth = 480.0;
const _kZoomButtonSize = 44.0;
const _kMyLocationButtonSize = 52.0;
// Pillola zoom (2 pulsanti + separatore) + spazio + "la mia posizione".
const _kControlsWithZoomHeight =
    _kZoomButtonSize * 2 + 1 + AppSpace.sm + _kMyLocationButtonSize;
// Angolo in basso a destra lasciato libero per il pulsante "crediti mappa".
const _kAttributionClearance = 36.0;
// Ingombro stimato del banner "Mappa con filtri" su mobile.
const _kLockedBannerEstimate = 112.0;

// Icone della status bar scure: la mappa è chiara e arriva fino in cima.
const _kMapStatusBarStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
);

class MapPage extends StatefulWidget {
  const MapPage({Key? key}) : super(key: key);

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  final MapController _mapController = MapController();
  final ScrollController _listScrollController = ScrollController();

  List<String> _selectedFuelTypes = ['Benzina', 'Diesel'];
  List<String> _selectedBrands = [];
  String _sortBy = 'distance';
  double _selectedRadiusKm = AppConstants.stationSearchRadius;
  String _cityQuery = '';

  // Quando true, la lista/mappa mostra l'istantanea congelata in
  // _lockedStations invece di ricalcolare dai dati live: niente reload al
  // pan/zoom né refresh periodico, finché l'utente non torna alla mappa
  // standard (vedi _unlockFiltersAndReset).
  bool _filtersLocked = false;
  List<GasStation>? _lockedStations;

  Timer? _refreshTimer;
  Timer? _panDebounce;
  LatLng? _lastLoadedCenter;
  // Raggio dell'ultima query effettuata (km). Usato per sapere se il viewport
  // corrente è già coperto dai dati in cache senza bisogno di ricaricare.
  double _lastLoadedRadiusKm = 0;

  final Map<String, GlobalKey> _stationKeys = {};
  final ScrollController _mobileScrollController = ScrollController();

  // Stazione da evidenziare/centrare solo quando si naviga dai preferiti.
  // null in tutti gli altri casi → il BlocListener non sposta la telecamera.
  GasStation? _pendingHighlightStation;

  bool _searchActive = false;
  final TextEditingController _searchController = TextEditingController();
  List<GeocodingResult> _searchResults = [];
  Timer? _searchDebounce;
  bool _searchLoading = false;

  @override
  void initState() {
    super.initState();
    _requestLocationAndLoadStations();
    _startAutoRefresh();
    // Ricarica preferiti al mount della mappa (gestisce il refresh pagina web
    // in cui l'auth è già ripristinata prima che il BlocListener in main scatti)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Leggi stazione da evidenziare passata dai preferiti
      final args =
          ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      final pending = args?['highlightStation'] as GasStation?;
      if (pending != null) {
        setState(() => _pendingHighlightStation = pending);
      }

      // Ricarica preferiti (gestisce il refresh pagina web in cui
      // l'auth è già ripristinata prima che il BlocListener in main scatti)
      final authState = context.read<AuthBloc>().state;
      if (authState is Authenticated && !authState.isAnonymous) {
        final favState = context.read<FavoritesBloc>().state;
        if (favState.ids.isEmpty && !favState.isLoading) {
          context
              .read<FavoritesBloc>()
              .add(LoadFavoritesEvent(authState.userId));
        }
      }
    });
  }

  void _startAutoRefresh() {
    _refreshTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      // Risultati bloccati (filtri applicati): niente refresh finché
      // l'utente non torna esplicitamente alla mappa standard.
      if (_filtersLocked) return;
      context.read<MapBloc>().add(const RefreshStationsEvent());
    });
  }

  void _requestLocationAndLoadStations() {
    context.read<LocationBloc>().add(const RequestLocationPermissionEvent());
  }

  /// Pulsante "la mia posizione": se la abbiamo già, centra subito la mappa;
  /// altrimenti la richiede da capo (utile quando il fix GPS iniziale è
  /// fallito e la mappa è rimasta sul centro Italia di fallback).
  void _goToMyLocation(MapLoaded state) {
    final loc = state.userLocation;
    if (loc != null) {
      _mapController.move(LatLng(loc.latitude, loc.longitude), 14);
    } else {
      _requestLocationAndLoadStations();
    }
  }

  double _getVisibleRadiusKm() {
    try {
      final bounds = _mapController.camera.visibleBounds;
      final radiusMeters = const Distance().as(
            LengthUnit.Meter,
            bounds.northWest,
            bounds.southEast,
          ) /
          2;
      return (radiusMeters / 1000).clamp(5.0, 200.0);
    } catch (_) {
      return AppConstants.stationSearchRadius;
    }
  }

  void _searchThisArea() {
    final center = _mapController.camera.center;
    // Il fetch copre sempre almeno il raggio scelto nei filtri, anche se il
    // viewport corrente (in base allo zoom) sarebbe più stretto.
    final radius = math.max(_getVisibleRadiusKm(), _selectedRadiusKm);
    _lastLoadedCenter = center;
    _lastLoadedRadiusKm = radius;
    context.read<MapBloc>().add(LoadNearbyStationsEvent(
          location: UserLocation(
            latitude: center.latitude,
            longitude: center.longitude,
            timestamp: DateTime.now(),
          ),
          radiusKm: radius,
        ));
  }

  // ── Verifica copertura viewport ──────────────────────────────────────────
  // Controlla se tutti e 4 gli angoli del viewport corrente sono già coperti
  // dall'ultima query eseguita (centro + raggio). Se anche un solo angolo è
  // fuori → i dati potrebbero mancare → ricarica necessaria.
  // Buffer 15%: inizia a ricaricare un po' prima di toccare il bordo assoluto.
  bool _isViewportCovered() {
    if (_lastLoadedCenter == null || _lastLoadedRadiusKm <= 0) return false;
    try {
      final bounds = _mapController.camera.visibleBounds;
      const dist = Distance();
      final corners = [
        bounds.northWest,
        bounds.northEast,
        bounds.southWest,
        bounds.southEast,
      ];
      for (final corner in corners) {
        final d = dist.as(LengthUnit.Kilometer, _lastLoadedCenter!, corner);
        if (d > _lastLoadedRadiusKm * 0.85) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── Auto-search al movimento della mappa ─────────────────────────────────
  // Intercetta solo eventi utente (drag/fling/zoom), ignora mosse programmatiche.
  // Guards: debounce 800ms + zoom minimo 8 + viewport coverage check.
  void _onMapEvent(MapEvent event) {
    // 0. Risultati bloccati (filtri applicati): la mappa resta liberamente
    //    pannabile/zoomabile, ma non deve innescare nuovi caricamenti.
    if (_filtersLocked) return;

    // 1. Ignora mosse programmatiche (marker tap, geocoding, highlight preferiti)
    if (event.source == MapEventSource.mapController) return;

    // 2. Intercetta solo fine-movimento (non ogni frame del pan)
    final isEndEvent = event is MapEventMoveEnd ||
        event is MapEventFlingAnimationEnd ||
        event is MapEventDoubleTapZoomEnd ||
        event is MapEventScrollWheelZoom;
    if (!isEndEvent) return;

    // 3. Debounce: annulla il timer precedente e riparte
    _panDebounce?.cancel();
    _panDebounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;

      // 4. Guard zoom: sotto 8 l'area è troppo grande, saltiamo
      final zoom = _mapController.camera.zoom;
      if (zoom < 8.0) return;

      // 5. Guard viewport: se tutti gli angoli sono già coperti dai dati
      //    in cache, non serve fare una nuova query
      if (_isViewportCovered()) return;

      // 6. Viewport scoperto → carica le stazioni nella nuova area
      _searchThisArea();
    });
  }

  /// Click sul marker della mappa:
  /// - seleziona stazione nel bloc
  /// - scrolla la lista alla card corrispondente
  /// - NON apre il dettaglio
  void _onMarkerTap(GasStation station) {
    context.read<MapBloc>().add(SelectStationEvent(station));

    // Centra mappa sul marker
    _mapController.move(
      LatLng(station.latitude, station.longitude),
      _mapController.camera.zoom,
    );
    // Lo scroll nella lista è gestito dal BlocListener su MapBloc,
    // che scatta dopo che il nuovo stato è propagato e la lista ricostruita.
  }

  /// Click sulla card nella lista:
  /// 1. Pinna il marker sulla mappa (seleziona + centra)
  /// 2. Apre dettaglio full screen
  void _onCardTap(BuildContext context, GasStation station, MapLoaded state) {
    // Seleziona nel bloc → marker diventa ambra
    context.read<MapBloc>().add(SelectStationEvent(station));

    // Centra la mappa sul marker con zoom ravvicinato
    try {
      _mapController.move(
        LatLng(station.latitude, station.longitude),
        15.0,
      );
    } catch (_) {}

    // Apre il dettaglio full screen
    Navigator.pushNamed(
      context,
      '/station-detail',
      arguments: {
        'station': station,
        'userLocation': state.userLocation,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= _kDesktopBreakpoint;

    // La ricerca (barra flottante, velo e risultati) vive dentro i due
    // layout, sopra la mappa: vedi _buildFloatingTopBar.
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      body: MultiBlocListener(
        listeners: [
          BlocListener<LocationBloc, LocationState>(
            listener: (context, state) {
              if (state is LocationLoaded) {
                _lastLoadedCenter =
                    LatLng(state.location.latitude, state.location.longitude);
                _lastLoadedRadiusKm = _selectedRadiusKm;
                _loadNearbyStations(state.location);
                // Il primissimo fix GPS centra la mappa "gratis" tramite
                // initialCenter (FlutterMap non è ancora montata a quel
                // punto, quindi qui .move() fallirebbe silenziosamente).
                // Per i fix successivi (pulsante "la mia posizione",
                // retry dopo un errore) la mappa esiste già e va invece
                // spostata esplicitamente.
                try {
                  _mapController.move(_lastLoadedCenter!, 14);
                } catch (_) {}
              } else if (state is LocationPermissionDenied) {
                _showLocationDeniedDialog();
              } else if (state is LocationServiceDisabled) {
                _showLocationDisabledDialog();
              } else if (state is LocationError) {
                _showErrorSnackbar(state.message);
                // La geolocalizzazione può fallire per motivi fuori dal
                // nostro controllo (rete, provider di posizione del
                // browser/OS): senza questo fallback la mappa restava
                // vuota all'infinito. Carichiamo comunque i distributori
                // intorno al centro Italia, con isGpsLocation:false così
                // non viene scambiato per una posizione utente reale.
                if (_lastLoadedCenter == null) {
                  _lastLoadedCenter = const LatLng(
                      AppConstants.defaultLatitude,
                      AppConstants.defaultLongitude);
                  _lastLoadedRadiusKm = _selectedRadiusKm;
                  _loadNearbyStations(
                    UserLocation(
                      latitude: AppConstants.defaultLatitude,
                      longitude: AppConstants.defaultLongitude,
                      timestamp: DateTime.now(),
                    ),
                    isGpsLocation: false,
                  );
                }
              }
            },
          ),
          BlocListener<MapBloc, MapState>(
            listenWhen: (prev, curr) {
              // Preferiti (via MapBloc): caricamento completato con stazione pending
              if (prev is MapLoading &&
                  curr is MapLoaded &&
                  curr.pendingHighlightStation != null) {
                return true;
              }
              // Preferiti (via route args, percorso legacy): locale pending + load completato
              if (_pendingHighlightStation != null &&
                  prev is MapLoading &&
                  curr is MapLoaded) {
                return true;
              }
              // Tap marker/selezione: selectedStation cambiato tra due MapLoaded
              if (prev is MapLoaded && curr is MapLoaded) {
                return curr.selectedStation != null &&
                    prev.selectedStation?.id != curr.selectedStation?.id;
              }
              return false;
            },
            listener: (context, state) {
              final loaded = state as MapLoaded;

              // ── Preferiti: seleziona + camera move ──────────────────
              final station =
                  loaded.pendingHighlightStation ?? _pendingHighlightStation;
              if (station != null) {
                setState(() => _pendingHighlightStation = null);
                context
                    .read<MapBloc>()
                    .add(const ClearPendingHighlightStationEvent());
                context.read<MapBloc>().add(SelectStationEvent(station));
                try {
                  _mapController.move(
                    LatLng(station.latitude, station.longitude),
                    14.0,
                  );
                } catch (_) {}
                return;
              }

              // ── Tap marker / dopo SelectStationEvent preferiti ──────
              final stationId = loaded.selectedStation?.id;
              if (stationId == null) return;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _scrollToStationInList(
                  stationId,
                  _filterAndSortStations(loaded.stations,
                      userLocation: loaded.userLocation),
                );
              });
            },
          ),
        ],
        child: BlocBuilder<MapBloc, MapState>(
          builder: (context, state) {
            if (state is MapInitial ||
                (state is MapLoading && _lastLoadedCenter == null)) {
              return _buildSplash();
            }
            if (state is MapError && _lastLoadedCenter == null) {
              return _buildError(state.message);
            }
            final loaded = state is MapLoaded
                ? state
                : MapLoaded(
                    stations: (state as MapLoading).stations,
                    userLocation: state.userLocation,
                    selectedStation: state.selectedStation,
                  );
            return isDesktop
                ? _buildDesktopLayout(loaded)
                : _buildMobileLayout(loaded);
          },
        ),
      ),
    );
  }

  // ─── Splash ────────────────────────────────────────────────────────────────
  // In attesa della posizione: logo, stato della localizzazione e scheletro
  // della lista (pannello in basso su mobile, colonna a sinistra su desktop).

  Widget _buildSplash() {
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= _kDesktopBreakpoint;

    final hero = SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _AppLogo(size: 84),
                const SizedBox(height: AppSpace.lg),
                Text(
                  AppConstants.appName,
                  textAlign: TextAlign.center,
                  style: AppText.headline,
                ),
                const SizedBox(height: AppSpace.xs),
                _buildSplashStatus(),
              ],
            ),
          ),
        ),
      ),
    );

    if (isDesktop) {
      return ColoredBox(
        color: AppTheme.backgroundColor,
        child: Row(
          children: [
            Container(
              width: _desktopPanelWidth(width),
              decoration: const BoxDecoration(
                color: AppTheme.backgroundColor,
                border: Border(right: BorderSide(color: AppTheme.borderColor)),
              ),
              child: SafeArea(right: false, child: _buildDesktopSplashPanel()),
            ),
            Expanded(child: hero),
          ],
        ),
      );
    }

    final bottomInset = MediaQuery.of(context).padding.bottom;
    final headerHeight = _panelHeaderHeight(context);
    return ColoredBox(
      color: AppTheme.backgroundColor,
      child: Column(
        children: [
          Expanded(child: hero),
          _buildMobilePanelShell(
            contentHeight:
                _kPanelHandleAreaHeight + headerHeight + _kCarouselHeight,
            bottomInset: bottomInset,
            children: [
              SizedBox(
                height: headerHeight,
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(
                      _kCarouselLeadingPadding, 0, AppSpace.sm, 0),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Shimmer(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonBox(width: 150, height: 16),
                          SizedBox(height: AppSpace.xs),
                          SkeletonBox(width: 210, height: 12),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: _kCarouselHeight, child: _buildSkeletonList()),
            ],
          ),
        ],
      ),
    );
  }

  /// Testo sotto al logo dello splash: "sto cercando…" oppure, se la
  /// posizione è negata/disattivata, una spiegazione con "Riprova" (stessa
  /// azione del dialog), così la schermata non resta muta.
  Widget _buildSplashStatus() {
    return BlocBuilder<LocationBloc, LocationState>(
      builder: (context, locationState) {
        final denied = locationState is LocationPermissionDenied;
        final disabled = locationState is LocationServiceDisabled;
        if (denied || disabled) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                denied
                    ? 'Per mostrarti i distributori vicino a te serve il '
                        'permesso di posizione.'
                    : 'La localizzazione del dispositivo è disattivata: '
                        'attivala per vedere i distributori vicino a te.',
                textAlign: TextAlign.center,
                style: AppText.caption.copyWith(fontSize: 14),
              ),
              const SizedBox(height: AppSpace.lg),
              FilledButton.icon(
                onPressed: _requestLocationAndLoadStations,
                icon: const Icon(Icons.my_location_rounded, size: 20),
                label: const Text('Riprova'),
              ),
            ],
          );
        }
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Cerco i distributori vicino a te…',
              textAlign: TextAlign.center,
              style: AppText.caption.copyWith(fontSize: 14),
            ),
            const SizedBox(height: AppSpace.lg),
            SizedBox(
              width: 160,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                child: const LinearProgressIndicator(minHeight: 4),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildDesktopSplashPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(
              AppSpace.lg, AppSpace.lg, AppSpace.md, AppSpace.md),
          child: Shimmer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SkeletonBox(width: 40, height: 40, radius: AppRadius.sm),
                    SizedBox(width: AppSpace.sm),
                    SkeletonBox(width: 150, height: 18),
                  ],
                ),
                SizedBox(height: AppSpace.xl),
                SkeletonBox(width: 140, height: 16),
                SizedBox(height: AppSpace.xs),
                SkeletonBox(width: 220, height: 12),
              ],
            ),
          ),
        ),
        Expanded(child: _buildDesktopSkeleton()),
      ],
    );
  }

  // ─── Error ─────────────────────────────────────────────────────────────────

  Widget _buildError(String message) {
    return SafeArea(
      child: EmptyState(
        icon: Icons.cloud_off_rounded,
        color: AppTheme.errorColor,
        title: 'Non riusciamo a caricare i distributori',
        message: 'Controlla la connessione a internet e riprova.',
        primaryLabel: 'Riprova',
        primaryIcon: Icons.refresh_rounded,
        onPrimary: _requestLocationAndLoadStations,
        secondaryLabel: 'Dettagli errore',
        onSecondary: () => _showErrorDetails(message),
      ),
    );
  }

  /// Il messaggio tecnico resta consultabile, ma fuori dalla schermata.
  void _showErrorDetails(String message) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Dettagli errore'),
        content: SelectableText(message, style: AppText.caption),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Chiudi'),
          ),
        ],
      ),
    );
  }

  // ─── DESKTOP layout ────────────────────────────────────────────────────────
  // Colonna sinistra con intestazione e lista; a destra la mappa con barra di
  // ricerca, controlli e legenda flottanti.

  double _desktopPanelWidth(double screenWidth) =>
      screenWidth >= 1200 ? 420.0 : 372.0;

  Widget _buildDesktopLayout(MapLoaded state) {
    final stations = _filterAndSortStations(state.stations,
        userLocation: state.userLocation);
    final panelWidth = _desktopPanelWidth(MediaQuery.of(context).size.width);
    const margin = AppSpace.md;

    // Livello di prezzo di ogni distributore: stesso calcolo (e stessi
    // colori) dei pin sulla mappa, così card e pin raccontano la stessa cosa.
    final effectiveTypes = _expandFuelTypes(_selectedFuelTypes);
    final areaAverage = averageOfFinite(
        stations.map((s) => _relevantPrice(s, effectiveTypes)));

    return SafeArea(
      bottom: false,
      child: Stack(
        children: [
          Row(
            children: [
              // ── Pannello sinistro ───────────────────────────────────────
              Container(
                width: panelWidth,
                decoration: const BoxDecoration(
                  color: AppTheme.backgroundColor,
                  border:
                      Border(right: BorderSide(color: AppTheme.borderColor)),
                ),
                child: BlocBuilder<MapBloc, MapState>(
                  buildWhen: (p, c) => (p is MapLoading) != (c is MapLoading),
                  builder: (ctx, mapState) {
                    final loading = mapState is MapLoading;
                    final Widget body;
                    if (loading && stations.isEmpty) {
                      body = _buildDesktopSkeleton();
                    } else if (stations.isEmpty) {
                      body = _buildEmptyList(showReset: true);
                    } else {
                      // Lista verticale: ogni card ha una GlobalKey così
                      // _scrollToStationInList può portarla in vista con
                      // Scrollable.ensureVisible.
                      body = ListView.builder(
                        controller: _listScrollController,
                        padding: const EdgeInsets.fromLTRB(
                            AppSpace.md, AppSpace.xxs, AppSpace.md, AppSpace.md),
                        itemCount: stations.length,
                        itemBuilder: (ctx, index) {
                          final station = stations[index];
                          final isSelected =
                              state.selectedStation?.id == station.id;
                          final key = _stationKeys.putIfAbsent(
                              station.id, () => GlobalKey());
                          final price = _relevantPrice(station, effectiveTypes);
                          return Padding(
                            key: key,
                            padding:
                                const EdgeInsets.only(bottom: _kCardSpacing),
                            child: _DesktopStationCard(
                              station: station,
                              userLocation: state.userLocation,
                              isSelected: isSelected,
                              selectedFuels: effectiveTypes,
                              relevantPrice: price,
                              priceLevel:
                                  classifyPriceLevel(price, areaAverage),
                              onTap: () => _onCardTap(context, station, state),
                            ),
                          );
                        },
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildDesktopPanelHeader(
                            count: stations.length, loading: loading),
                        if (_filtersLocked)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                                AppSpace.md, 0, AppSpace.md, AppSpace.sm),
                            child: _buildLockedResultsBanner(),
                          ),
                        Expanded(child: body),
                      ],
                    );
                  },
                ),
              ),

              // ── Mappa ───────────────────────────────────────────────────
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // Zoom +/- solo se l'altezza lo consente (finestre basse).
                    final showZoom = constraints.maxHeight >=
                        margin * 2 +
                            _kFloatingBarHeight +
                            AppSpace.sm +
                            48 + // chip "Cerco distributori…"
                            _kControlsWithZoomHeight +
                            _kAttributionClearance;
                    return Stack(
                      children: [
                        Positioned.fill(child: _buildMap(state, stations)),
                        const Positioned(
                          left: margin,
                          bottom: margin,
                          child: PriceLevelLegend(),
                        ),
                        Positioned(
                          right: margin,
                          bottom: margin + _kAttributionClearance,
                          child: _buildMapControls(state, showZoom: showZoom),
                        ),
                        Positioned(
                          top: margin + _kFloatingBarHeight + AppSpace.sm,
                          left: 0,
                          right: 0,
                          child: Center(child: _buildAutoLoadIndicator()),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),

          // ── Ricerca: velo + barra flottante + risultati ─────────────────
          _buildSearchScrim(),
          Positioned(
            top: margin,
            left: panelWidth + margin,
            right: margin,
            bottom: margin,
            child: _buildFloatingTopBar(desktop: true),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopPanelHeader({required int count, required bool loading}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.lg, AppSpace.lg, AppSpace.md, AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _AppLogo(size: 40),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Text(
                  AppConstants.appName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.title,
                ),
              ),
              _buildProfileButton(),
            ],
          ),
          const SizedBox(height: AppSpace.lg),
          _buildListHeader(
            count: count,
            loading: loading,
            subtitleMaxLines: 2,
            refreshColor: AppTheme.surfaceColor,
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopSkeleton() {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
          AppSpace.md, AppSpace.xxs, AppSpace.md, AppSpace.md),
      itemCount: 5,
      separatorBuilder: (context, index) =>
          const SizedBox(height: _kCardSpacing),
      itemBuilder: (context, index) => const SkeletonCard(height: 150),
    );
  }

  // ─── MOBILE layout ─────────────────────────────────────────────────────────
  // Mappa a tutto schermo (anche sotto la status bar), barra di ricerca
  // flottante in alto, controlli e legenda flottanti, pannello in basso con
  // il carosello delle card.

  /// Altezza dell'intestazione del pannello (titolo + sottotitolo), calcolata
  /// con la scala del testo dell'utente: il pannello cresce con il testo
  /// invece di andare in overflow.
  double _panelHeaderHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    double lineHeight(TextStyle s) =>
        scaler.scale(s.fontSize!) * (s.height ?? 1.2);
    final text = lineHeight(AppText.titleSmall) + 2 + lineHeight(AppText.caption);
    // 44 = pulsante "Aggiorna" a destra del titolo.
    return math.max(text, 44.0) + _kPanelHeaderGap;
  }

  double _mobilePanelHeight(BuildContext context) =>
      _kPanelHandleAreaHeight + _panelHeaderHeight(context) + _kCarouselHeight;

  Widget _buildMobileLayout(MapLoaded state) {
    final stations = _filterAndSortStations(state.stations,
        userLocation: state.userLocation);
    final media = MediaQuery.of(context);
    final bottomInset = media.padding.bottom;
    final topInset = media.padding.top;
    final panelHeight = _mobilePanelHeight(context) + bottomInset;
    // La mappa prosegue sotto gli angoli arrotondati del pannello, così negli
    // angoli non resta uno "scalino" di sfondo.
    const panelOverlap = AppRadius.xl;
    const margin = AppSpace.sm;
    final barBottom = topInset + margin + _kFloatingBarHeight;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _kMapStatusBarStyle,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Zoom +/- solo se c'è spazio sopra il pannello: sui telefoni bassi
          // (o con il banner dei filtri aperto) resta il pinch-to-zoom.
          final mapVisibleHeight = constraints.maxHeight - panelHeight;
          final reservedTop = barBottom +
              margin +
              (_filtersLocked ? _kLockedBannerEstimate : 0);
          final showZoom = mapVisibleHeight -
                  reservedTop -
                  margin -
                  _kAttributionClearance >=
              _kControlsWithZoomHeight;

          return Stack(
            children: [
              Positioned.fill(
                bottom: panelHeight - panelOverlap,
                child: _buildMap(state, stations,
                    attributionBottomInset: panelOverlap),
              ),

              // Velo chiaro sotto la status bar: icone leggibili sulla mappa.
              if (topInset > 0)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: topInset + AppSpace.md,
                  child: const _StatusBarVeil(),
                ),

              // ── Legenda colori dei pin (in basso a sinistra) ───────────
              Positioned(
                left: margin,
                bottom: panelHeight + margin,
                child: const PriceLevelLegend(),
              ),

              // ── Controlli mappa (in basso a destra) ─────────────────────
              Positioned(
                right: margin,
                bottom: panelHeight + margin + _kAttributionClearance,
                child: _buildMapControls(state, showZoom: showZoom),
              ),

              // ── Banner filtri + indicatore auto-load (sotto la barra) ──
              Positioned(
                top: barBottom + margin,
                left: margin,
                right: margin,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_filtersLocked) ...[
                      _buildLockedResultsBanner(floating: true),
                      const SizedBox(height: AppSpace.xs),
                    ],
                    _buildAutoLoadIndicator(),
                  ],
                ),
              ),

              // ── Pannello stazioni ───────────────────────────────────────
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _buildMobileBottomList(state, stations, bottomInset),
              ),

              // ── Ricerca: velo + barra flottante + risultati ─────────────
              _buildSearchScrim(),
              Positioned(
                top: topInset + margin,
                left: margin,
                right: margin,
                bottom: margin,
                child: _buildFloatingTopBar(desktop: false),
              ),
            ],
          );
        },
      ),
    );
  }

  // ─── Controlli mappa ───────────────────────────────────────────────────────

  Widget _buildMapControls(MapLoaded state, {required bool showZoom}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showZoom) ...[
          _ZoomControls(
            onZoomIn: () {
              final z = (_mapController.camera.zoom + 1).clamp(5.0, 18.0);
              _mapController.move(_mapController.camera.center, z);
            },
            onZoomOut: () {
              final z = (_mapController.camera.zoom - 1).clamp(5.0, 18.0);
              _mapController.move(_mapController.camera.center, z);
            },
          ),
          const SizedBox(height: AppSpace.sm),
        ],
        // La mia posizione: unico punto dell'interfaccia, azione primaria.
        CircleIconButton(
          icon: Icons.my_location_rounded,
          tooltip: 'La mia posizione',
          filled: true,
          size: _kMyLocationButtonSize,
          iconSize: 24,
          onPressed: () => _goToMyLocation(state),
        ),
      ],
    );
  }

  // ─── Barra flottante in alto ───────────────────────────────────────────────
  // Pillola di ricerca (che diventa campo di testo), Filtri e Profilo; i
  // risultati della ricerca compaiono in una card subito sotto.

  Widget _buildFloatingTopBar({required bool desktop}) {
    Widget searchSlot(Widget child) => desktop
        ? Flexible(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: _kDesktopSearchMaxWidth),
              child: child,
            ),
          )
        : Expanded(child: child);

    final Widget bar;
    if (_searchActive && !desktop) {
      // Su telefono il campo di ricerca prende tutta la larghezza.
      bar = _buildSearchField();
    } else {
      bar = Row(
        children: [
          searchSlot(_searchActive
              ? _buildSearchField()
              : _buildSearchPill(showProfile: !desktop)),
          const SizedBox(width: 10),
          _buildFiltersButton(desktop: desktop),
        ],
      );
    }

    final results = _buildSearchResults();
    return Column(
      crossAxisAlignment:
          desktop ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: _kFloatingBarHeight, child: bar),
        if (_searchActive)
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpace.xs),
              child: desktop
                  ? ConstrainedBox(
                      constraints: const BoxConstraints(
                          maxWidth: _kDesktopSearchMaxWidth),
                      child: results,
                    )
                  : results,
            ),
          ),
      ],
    );
  }

  Widget _buildSearchPill({required bool showProfile}) {
    // L'area "cerca" e il pulsante Profilo sono fratelli, non annidati: così
    // il lettore di schermo li annuncia come due pulsanti distinti.
    return _FloatingSurface(
      child: SizedBox(
        height: _kFloatingBarHeight,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: _activateSearch,
                child: Row(
                  children: [
                    const SizedBox(width: AppSpace.md),
                    const Icon(Icons.search_rounded,
                        size: 22, color: AppTheme.textSecondaryColor),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        'Cerca città o indirizzo',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body
                            .copyWith(color: AppTheme.textSecondaryColor),
                      ),
                    ),
                    SizedBox(width: showProfile ? AppSpace.xs : AppSpace.md),
                  ],
                ),
              ),
            ),
            if (showProfile) ...[
              _buildProfileButton(),
              const SizedBox(width: 4),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProfileButton() {
    return CircleIconButton(
      icon: Icons.person_rounded,
      tooltip: 'Profilo',
      color: AppTheme.primarySoft,
      iconColor: AppTheme.primaryColor,
      shadow: false,
      onPressed: () => Navigator.pushNamed(context, '/profile'),
    );
  }

  /// Pulsante Filtri: con filtri applicati diventa blu pieno con un pallino,
  /// così si capisce a colpo d'occhio che la mappa è filtrata.
  Widget _buildFiltersButton({required bool desktop}) {
    if (desktop) {
      return _FloatingPillButton(
        icon: Icons.tune_rounded,
        label: 'Filtri',
        active: _filtersLocked,
        onTap: _showFilterBottomSheet,
      );
    }
    return CircleIconButton(
      icon: Icons.tune_rounded,
      tooltip: _filtersLocked ? 'Filtri (attivi)' : 'Filtri',
      size: _kFloatingBarHeight,
      iconSize: 24,
      filled: _filtersLocked,
      iconColor: _filtersLocked ? null : AppTheme.primaryColor,
      badge: _filtersLocked,
      onPressed: _showFilterBottomSheet,
    );
  }

  /// Velo scuro dietro la ricerca attiva: un tocco fuori la chiude.
  Widget _buildSearchScrim() {
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !_searchActive,
        child: AnimatedOpacity(
          opacity: _searchActive ? 1 : 0,
          duration: AppDurations.fast,
          child: GestureDetector(
            onTap: _deactivateSearch,
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            child: ColoredBox(color: AppTheme.ink.withValues(alpha: 0.18)),
          ),
        ),
      ),
    );
  }

  // ─── Ricerca zona ───────────────────────────────────────────────────────────

  void _activateSearch() {
    setState(() {
      _searchActive = true;
      _searchResults = [];
      _searchLoading = false;
    });
  }

  void _deactivateSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _searchActive = false;
      _searchResults = [];
      _searchLoading = false;
    });
  }

  void _onSearchChanged(String query) {
    _searchDebounce?.cancel();
    if (query.trim().length < 2) {
      setState(() {
        _searchResults = [];
        _searchLoading = false;
      });
      return;
    }
    setState(() => _searchLoading = true);
    _searchDebounce = Timer(const Duration(milliseconds: 400), () async {
      final results = await GeocodingService.search(query);
      if (mounted) {
        setState(() {
          _searchResults = results;
          _searchLoading = false;
        });
      }
    });
  }

  void _onResultSelected(GeocodingResult result) {
    _deactivateSearch();
    final target = LatLng(result.lat, result.lon);
    _lastLoadedCenter = target;
    _lastLoadedRadiusKm = 15.0;
    try {
      _mapController.move(target, 13.0);
    } catch (_) {}
    context.read<MapBloc>().add(LoadNearbyStationsEvent(
          location: UserLocation(
            latitude: result.lat,
            longitude: result.lon,
            timestamp: DateTime.now(),
          ),
          radiusKm: 15.0,
        ));
  }

  Widget _buildSearchField() {
    return _FloatingSurface(
      child: SizedBox(
        height: _kFloatingBarHeight,
        child: Row(
          children: [
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Chiudi ricerca',
              onPressed: _deactivateSearch,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: _onSearchChanged,
                onSubmitted: (v) {
                  if (_searchResults.isNotEmpty) {
                    _onResultSelected(_searchResults.first);
                  }
                },
                style: AppText.body,
                textInputAction: TextInputAction.search,
                // Il campo vive dentro la pillola: niente bordi né sfondo
                // del tema (che altrimenti si applicherebbero comunque).
                decoration: const InputDecoration(
                  hintText: 'Cerca città o indirizzo',
                  filled: false,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                ),
              ),
            ),
            if (_searchLoading)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (_searchController.text.isNotEmpty)
              IconButton(
                tooltip: 'Cancella testo',
                onPressed: () {
                  _searchController.clear();
                  setState(() {
                    _searchResults = [];
                    _searchLoading = false;
                  });
                },
                icon: const Icon(Icons.close_rounded,
                    size: 20, color: AppTheme.textSecondaryColor),
              )
            else
              const SizedBox(width: AppSpace.md),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResults() {
    final query = _searchController.text.trim();
    final searching = _searchLoading && _searchResults.isEmpty;
    final noResults =
        !_searchLoading && _searchResults.isEmpty && query.length >= 2;
    if (!searching && !noResults && _searchResults.isEmpty) {
      return const SizedBox.shrink();
    }

    return _FloatingSurface(
      radius: AppRadius.lg,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 6),
        children: [
          if (searching) _buildSearchStatus(text: 'Cerco “$query”…'),
          if (noResults)
            _buildSearchStatus(
              icon: Icons.search_off_rounded,
              text: 'Nessun risultato per “$query”',
              hint: 'Prova con il nome di una città o di una via.',
            ),
          for (var i = 0; i < _searchResults.length; i++) ...[
            if (i > 0) const Divider(indent: 64, endIndent: AppSpace.md),
            _buildResultTile(_searchResults[i]),
          ],
        ],
      ),
    );
  }

  /// Riga di stato nella card dei risultati (ricerca in corso / nessun
  /// risultato). Senza [icon] mostra uno spinner.
  Widget _buildSearchStatus({IconData? icon, required String text, String? hint}) {
    return Padding(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: AppSpace.sm),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            height: 36,
            child: Center(
              child: icon == null
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(icon, size: 22, color: AppTheme.textTertiaryColor),
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyStrong,
                ),
                if (hint != null) Text(hint, style: AppText.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultTile(GeocodingResult result) {
    return InkWell(
      onTap: () => _onResultSelected(result),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: AppTheme.primarySoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.place_rounded,
                  size: 20, color: AppTheme.primaryColor),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    result.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.bodyStrong,
                  ),
                  if (result.subtitle.isNotEmpty)
                    Text(
                      result.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Mappa ─────────────────────────────────────────────────────────────────

  /// [attributionBottomInset]: spazio sotto i crediti della mappa (su mobile
  /// la mappa prosegue sotto il bordo arrotondato del pannello).
  Widget _buildMap(MapLoaded state, List<GasStation> stations,
      {double attributionBottomInset = 0}) {
    final userLocation = state.userLocation;
    return ClipRect(
      child: FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: userLocation != null
              ? LatLng(userLocation.latitude, userLocation.longitude)
              : const LatLng(
                  AppConstants.defaultLatitude, AppConstants.defaultLongitude),
          initialZoom: userLocation != null ? 13 : AppConstants.defaultZoom,
          maxZoom: 18,
          minZoom: 5,
          onMapEvent: _onMapEvent,
        ),
        children: [
          TileLayer(
            urlTemplate: AppConstants.tileUrlTemplate,
            evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
            userAgentPackageName: 'it.mappabenzinai.app',
          ),
          Padding(
            padding: EdgeInsets.only(bottom: attributionBottomInset),
            child: RichAttributionWidget(
              popupBackgroundColor: AppTheme.surfaceColor,
              popupBorderRadius: BorderRadius.circular(AppRadius.sm),
              openButton: (context, open) => _AttributionButton(
                icon: Icons.info_outline_rounded,
                tooltip: 'Crediti della mappa',
                onPressed: open,
              ),
              closeButton: (context, close) => _AttributionButton(
                icon: Icons.close_rounded,
                tooltip: 'Chiudi crediti',
                onPressed: close,
              ),
              attributions: [
                TextSourceAttribution(AppConstants.tileAttribution),
              ],
            ),
          ),
          if (userLocation != null)
            MarkerLayer(markers: [
              Marker(
                point: LatLng(userLocation.latitude, userLocation.longitude),
                width: 28,
                height: 28,
                child: const CurrentLocationMarker(),
              ),
            ]),
          MarkerLayer(
            markers: _buildStationMarkers(state, stations),
          ),
        ],
      ),
    );
  }

  /// Colora ogni pin in base al prezzo (del carburante filtrato) rispetto
  /// alla media della zona attualmente visibile: verde = più conveniente,
  /// giallo = in linea, rosso = più caro.
  List<Marker> _buildStationMarkers(MapLoaded state, List<GasStation> stations) {
    final effectiveTypes = _expandFuelTypes(_selectedFuelTypes);
    final areaAverage = averageOfFinite(
        stations.map((s) => _relevantPrice(s, effectiveTypes)));

    return stations.map((station) {
      final isSelected = state.selectedStation?.id == station.id;
      final priceLevel = classifyPriceLevel(
          _relevantPrice(station, effectiveTypes), areaAverage);
      final pin = StationPin(
        brand: station.brand,
        selected: isSelected,
        size: isSelected ? 68 : 46,
        // Stessi colori della legenda (PriceLevelLegend); senza livello il
        // pin resta neutro.
        priceColor:
            priceLevel == null ? null : AppTheme.priceLevelColor(priceLevel),
      );
      return Marker(
        point: LatLng(station.latitude, station.longitude),
        width: pin.boxSize,
        height: pin.boxSize,
        alignment: pin.markerAlignment,
        child: GestureDetector(
          // Click marker → evidenzia nella lista, NON apre dettaglio
          onTap: () => _onMarkerTap(station),
          child: pin,
        ),
      );
    }).toList();
  }

  // ─── Mobile bottom list ────────────────────────────────────────────────────

  /// Superficie del pannello inferiore: bianca, angoli superiori arrotondati,
  /// ombra "sheet" e maniglia.
  Widget _buildMobilePanelShell({
    required double contentHeight,
    required double bottomInset,
    required List<Widget> children,
  }) {
    return Container(
      height: contentHeight + bottomInset,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        boxShadow: AppShadows.sheet,
      ),
      child: Column(
        children: [
          const _PanelHandle(),
          ...children,
        ],
      ),
    );
  }

  Widget _buildMobileBottomList(
      MapLoaded state, List<GasStation> stations, double bottomInset) {
    final headerHeight = _panelHeaderHeight(context);
    return BlocBuilder<MapBloc, MapState>(
      buildWhen: (p, c) => (p is MapLoading) != (c is MapLoading),
      builder: (ctx, mapState) {
        final loading = mapState is MapLoading;
        final List<Widget> children;
        if (!loading && stations.isEmpty) {
          children = [Expanded(child: _buildEmptyList())];
        } else {
          children = [
            // ── Intestazione: conteggio + ordinamento/filtri + aggiorna ──
            SizedBox(
              height: headerHeight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    _kCarouselLeadingPadding, 0, AppSpace.sm, 0),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: _buildListHeader(
                    count: stations.length,
                    loading: loading,
                    refreshColor: AppTheme.surfaceMuted,
                  ),
                ),
              ),
            ),
            // ── Carosello orizzontale ─────────────────────────────────────
            SizedBox(
              height: _kCarouselHeight,
              child: loading && stations.isEmpty
                  ? _buildSkeletonList()
                  : _buildCarousel(state, stations),
            ),
          ];
        }
        return _buildMobilePanelShell(
          contentHeight:
              _kPanelHandleAreaHeight + headerHeight + _kCarouselHeight,
          bottomInset: bottomInset,
          children: children,
        );
      },
    );
  }

  Widget _buildCarousel(MapLoaded state, List<GasStation> stations) {
    return ListView.builder(
      controller: _mobileScrollController,
      scrollDirection: Axis.horizontal,
      // Lascia respirare l'ombra delle card in basso.
      clipBehavior: Clip.none,
      padding: const EdgeInsets.fromLTRB(
        _kCarouselLeadingPadding,
        _kCarouselTopPadding,
        _kCarouselLeadingPadding - _kCarouselSpacing,
        _kCarouselBottomPadding,
      ),
      itemCount: stations.length,
      itemBuilder: (context, index) {
        final station = stations[index];
        final isSelected = state.selectedStation?.id == station.id;
        return Padding(
          padding: const EdgeInsets.only(right: _kCarouselSpacing),
          child: SizedBox(
            width: _kCarouselCardWidth,
            child: StationCard(
              station: station,
              userLocation: state.userLocation,
              isSelected: isSelected,
              onTap: () => _onCardTap(context, station, state),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSkeletonList() {
    return Semantics(
      label: 'Caricamento dei distributori',
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        clipBehavior: Clip.none,
        padding: const EdgeInsets.fromLTRB(
          _kCarouselLeadingPadding,
          _kCarouselTopPadding,
          _kCarouselLeadingPadding - _kCarouselSpacing,
          _kCarouselBottomPadding,
        ),
        itemCount: 3,
        itemBuilder: (context, index) => const Padding(
          padding: EdgeInsets.only(right: _kCarouselSpacing),
          child: SizedBox(
            width: _kCarouselCardWidth,
            child: SkeletonCard(height: _kCarouselCardHeight),
          ),
        ),
      ),
    );
  }

  // ─── Helpers ───────────────────────────────────────────────────────────────

  String _countLabel(int count) =>
      count == 1 ? '1 distributore' : '$count distributori';

  /// Riepilogo leggibile di ordinamento e filtri attivi (sottotitolo lista).
  String _filtersSummary() {
    final sort = switch (_sortBy) {
      'price' => 'Più economici',
      'rating' => 'Migliori valutazioni',
      _ => 'Più vicini',
    };
    final parts = <String>[
      sort,
      _selectedFuelTypes.isEmpty
          ? 'Tutti i carburanti'
          : _selectedFuelTypes.join(', '),
      if (_selectedBrands.isNotEmpty)
        _selectedBrands.length == 1
            ? _selectedBrands.first
            : '${_selectedBrands.length} marchi',
      if (_cityQuery.trim().isNotEmpty) _cityQuery.trim(),
      'entro ${_selectedRadiusKm.round()} km',
    ];
    return parts.join(' · ');
  }

  /// Intestazione della lista (pannello mobile e colonna desktop): conteggio,
  /// riepilogo filtri e pulsante "Aggiorna".
  Widget _buildListHeader({
    required int count,
    required bool loading,
    required Color refreshColor,
    int subtitleMaxLines = 1,
  }) {
    final title =
        loading && count == 0 ? 'Cerco distributori…' : _countLabel(count);
    return Row(
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.titleSmall,
                      ),
                    ),
                  ),
                  if (loading) ...[
                    const SizedBox(width: AppSpace.xs),
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                _filtersSummary(),
                maxLines: subtitleMaxLines,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption,
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.xs),
        CircleIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Aggiorna i prezzi',
          color: refreshColor,
          shadow: false,
          onPressed: () =>
              context.read<MapBloc>().add(const RefreshStationsEvent()),
        ),
      ],
    );
  }

  /// Lista vuota: spiega cosa fare e offre le azioni già esistenti (filtri,
  /// ritorno alla mappa standard).
  Widget _buildEmptyList({bool showReset = false}) {
    final canReset = showReset && _filtersLocked;
    return EmptyState(
      compact: true,
      icon: Icons.search_off_rounded,
      title: 'Nessun distributore qui intorno',
      message: _filtersLocked
          ? 'Nessun risultato con questi filtri: prova a cambiarli.'
          : 'Sposta la mappa, allarga il raggio o cambia i filtri.',
      primaryLabel: 'Modifica filtri',
      primaryIcon: Icons.tune_rounded,
      onPrimary: _showFilterBottomSheet,
      secondaryLabel: canReset ? 'Torna alla mappa standard' : null,
      onSecondary: canReset ? _unlockFiltersAndReset : null,
    );
  }

  // Chip flottante visibile solo durante il caricamento automatico dell'area
  // (MapLoading); altrimenti scompare senza occupare spazio.
  Widget _buildAutoLoadIndicator() {
    // Il BlocBuilder del parent ci passa sempre un MapLoaded: per mostrare il
    // chip anche durante MapLoading serve un BlocBuilder locale leggero.
    return BlocBuilder<MapBloc, MapState>(
      buildWhen: (prev, curr) => (prev is MapLoading) != (curr is MapLoading),
      builder: (context, mapState) {
        final isLoading = mapState is MapLoading;
        return AnimatedSwitcher(
          duration: AppDurations.medium,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, -0.25),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: isLoading
              ? const _MapStatusChip(
                  key: ValueKey('loading'),
                  label: 'Cerco distributori in quest\'area…',
                )
              : const SizedBox.shrink(key: ValueKey('idle')),
        );
      },
    );
  }

  // 'Diesel HVO' nel filtro copre anche stazioni con prezzo 'HVO' puro
  static List<String> _expandFuelTypes(List<String> selected) => [
        for (final ft in selected)
          ...({
                'Diesel HVO': ['Diesel HVO', 'HVO']
              }[ft] ??
              [ft]),
      ];

  List<GasStation> _filterAndSortStations(
    List<GasStation> stations, {
    UserLocation? userLocation,
  }) {
    // Risultati bloccati: ignora i dati live, mostra sempre l'istantanea
    // calcolata al momento di "Applica" nel foglio filtri.
    if (_filtersLocked && _lockedStations != null) return _lockedStations!;

    final effectiveTypes = _expandFuelTypes(_selectedFuelTypes);

    // ── Raggio esplicito (sostituisce il vecchio filtro sul viewport) ─────
    // Il raggio scelto nei filtri è sempre rispettato, indipendentemente da
    // quanto si è zoomati/da cosa è visibile a schermo in quel momento.
    List<GasStation> inRange = stations;
    try {
      final center = _mapController.camera.center;
      inRange = stations
          .where((s) => s.getDistanceFromCoordinates(
                  center.latitude, center.longitude) <=
              _selectedRadiusKm)
          .toList();
    } catch (_) {}

    // ── Fuel / brand / città filter ────────────────────────────────────────
    final cityQuery = _cityQuery.trim().toLowerCase();
    final filtered = inRange.where((s) {
      final fuelMatch = s.prices.isEmpty ||
          effectiveTypes.any((ft) => s.prices.containsKey(ft));
      final brandMatch = _selectedBrands.isEmpty ||
          (s.brand != null && _selectedBrands.contains(s.brand));
      final cityMatch =
          cityQuery.isEmpty || s.address.toLowerCase().contains(cityQuery);
      return fuelMatch && brandMatch && cityMatch;
    }).toList();

    // ── Sort ──────────────────────────────────────────────────────────────
    switch (_sortBy) {
      case 'price':
        filtered.sort((a, b) {
          final pa = _relevantPrice(a, effectiveTypes);
          final pb = _relevantPrice(b, effectiveTypes);
          return pa.compareTo(pb);
        });
        break;
      case 'rating':
        filtered.sort(
            (a, b) => (b.averageRating ?? 0).compareTo(a.averageRating ?? 0));
        break;
      default:
        // Ordinamento per distanza: pre-calcola UNA SOLA VOLTA per stazione
        // invece di chiamare Haversine O(n log n) volte nel comparator.
        if (userLocation != null) {
          final ulat = userLocation.latitude;
          final ulon = userLocation.longitude;
          final distCache = <String, double>{
            for (final s in filtered)
              s.id: s.getDistanceFromCoordinates(ulat, ulon),
          };
          filtered.sort(
              (a, b) => (distCache[a.id] ?? 0).compareTo(distCache[b.id] ?? 0));
        }
        break;
    }
    return filtered;
  }

  /// Calcola il prezzo rilevante per l'ordinamento in base ai filtri attivi.
  ///
  /// - 1 tipo selezionato  → prezzo esatto di quel tipo
  /// - N tipi selezionati  → minore tra i tipi selezionati presenti
  /// - Nessun tipo selezionato → prezzo medio di tutti i carburanti disponibili
  ///   (logica neutra: non privilegia né benzina né diesel)
  double _relevantPrice(GasStation station, List<String> selectedFuels) {
    if (station.prices.isEmpty) return double.infinity;

    if (selectedFuels.isEmpty) {
      // Nessun filtro → media di tutti i prezzi
      final values = station.prices.values.toList();
      return values.reduce((a, b) => a + b) / values.length;
    }

    // Prezzi dei soli carburanti selezionati e presenti in questa stazione
    final relevant = selectedFuels
        .where((ft) => station.prices.containsKey(ft))
        .map((ft) => station.prices[ft]!)
        .toList();

    if (relevant.isEmpty) return double.infinity;

    // Se è selezionato un solo tipo → quel prezzo esatto
    // Se sono selezionati più tipi → il più basso tra quelli selezionati
    return relevant.reduce((a, b) => a < b ? a : b);
  }

  /// Scrolla la lista alla card della stazione selezionata.
  /// Desktop: lista verticale con GlobalKey + Scrollable.ensureVisible.
  /// Mobile:  lista orizzontale con ScrollController + animateTo per indice.
  /// Logica condivisa di scroll: desktop usa GlobalKey + ensureVisible,
  /// mobile usa il controller della lista orizzontale + animateTo per indice.
  /// Deve essere chiamato dentro addPostFrameCallback per garantire che il
  /// BlocBuilder abbia già ricostruito la lista col nuovo stato.
  void _scrollToStationInList(
      String stationId, List<GasStation> visibleStations) {
    final isDesktop = MediaQuery.of(context).size.width >= _kDesktopBreakpoint;

    if (isDesktop) {
      final key = _stationKeys[stationId];
      if (key?.currentContext != null) {
        Scrollable.ensureVisible(
          key!.currentContext!,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
          alignment: 0.1,
        );
      }
    } else {
      if (!_mobileScrollController.hasClients) return;
      final index = visibleStations.indexWhere((s) => s.id == stationId);
      if (index < 0) return;
      // Passo di un elemento del carosello: card + spazio a destra.
      // Offset = index * passo: la card si ferma allo stesso margine
      // sinistro (_kCarouselLeadingPadding) della prima, non a filo schermo.
      const cardWidth = _kCarouselCardWidth + _kCarouselSpacing; // 296 + 12
      final target = (index * cardWidth).clamp(
        0.0,
        _mobileScrollController.position.maxScrollExtent,
      );
      _mobileScrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    }
  }

  void _loadNearbyStations(UserLocation location, {bool isGpsLocation = true}) {
    context.read<MapBloc>().add(LoadNearbyStationsEvent(
          location: location,
          radiusKm: _selectedRadiusKm,
          isGpsLocation: isGpsLocation,
        ));
  }

  void _showFilterBottomSheet() {
    // Superficie, forma e maniglia arrivano dal bottomSheetTheme: il foglio
    // filtri disegna il proprio contenuto su fondo bianco.
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FilterBottomSheet(
        selectedFuelTypes: _selectedFuelTypes,
        selectedBrands: _selectedBrands,
        sortBy: _sortBy,
        radiusKm: _selectedRadiusKm,
        cityQuery: _cityQuery,
        onApply: (fuelTypes, brands, sortBy, radiusKm, cityQuery) async {
          final mapBloc = context.read<MapBloc>();
          final radiusChanged = radiusKm != _selectedRadiusKm;
          setState(() {
            _selectedFuelTypes = fuelTypes;
            _selectedBrands = brands;
            _sortBy = sortBy;
            _selectedRadiusKm = radiusKm;
            _cityQuery = cityQuery;
          });

          if (radiusChanged) {
            // Il fetch dal backend potrebbe non coprire ancora il nuovo
            // raggio (es. utente allarga da 10 a 100km senza spostare la
            // mappa): aspettiamo che arrivino i dati freschi prima di
            // congelare l'istantanea, altrimenti bloccheremmo un risultato
            // incompleto.
            _searchThisArea();
            try {
              await mapBloc.stream.firstWhere((s) => s is MapLoaded);
            } catch (_) {}
          }

          if (!mounted) return;
          final mapState = mapBloc.state;
          if (mapState is MapLoaded) {
            setState(() {
              _lockedStations = _filterAndSortStations(mapState.stations,
                  userLocation: mapState.userLocation);
              _filtersLocked = true;
            });
          }
        },
      ),
    );
  }

  /// Bottone "torna alla mappa standard": esce dai risultati bloccati,
  /// resetta i filtri ai valori di default e riprende gli aggiornamenti live
  /// (pan/zoom + refresh periodico).
  void _unlockFiltersAndReset() {
    setState(() {
      _filtersLocked = false;
      _lockedStations = null;
      _selectedFuelTypes = ['Benzina', 'Diesel'];
      _selectedBrands = [];
      _sortBy = 'distance';
      _selectedRadiusKm = AppConstants.stationSearchRadius;
      _cityQuery = '';
    });
    _searchThisArea();
  }

  /// Banner dei risultati bloccati. [floating] = sopra la mappa (mobile),
  /// con ombra; altrimenti dentro la colonna desktop.
  Widget _buildLockedResultsBanner({bool floating = false}) {
    if (!_filtersLocked) return const SizedBox.shrink();
    final count = _lockedStations?.length ?? 0;
    final banner = InfoBanner(
      tone: Tone.primary,
      icon: Icons.lock_outline_rounded,
      title: 'Mappa con filtri · ${_countLabel(count)}',
      message: 'I risultati non cambiano quando sposti la mappa.',
      actionLabel: 'Torna alla mappa standard',
      onAction: _unlockFiltersAndReset,
    );
    if (!floating) return banner;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.md),
        boxShadow: AppShadows.floating,
      ),
      child: banner,
    );
  }

  void _showLocationDeniedDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.location_disabled_rounded,
            size: 32, color: AppTheme.primaryColor),
        title: const Text('Serve la tua posizione'),
        content: const Text(
            'Per mostrarti i distributori vicino a te abbiamo bisogno del '
            'permesso di posizione. Se l\'hai negato, puoi riattivarlo dalle '
            'impostazioni del dispositivo o del browser.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Non ora')),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              _requestLocationAndLoadStations();
            },
            child: const Text('Riprova'),
          ),
        ],
      ),
    );
  }

  void _showLocationDisabledDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.location_off_rounded,
            size: 32, color: AppTheme.primaryColor),
        title: const Text('Posizione disattivata'),
        content: const Text(
            'Attiva la localizzazione (GPS) del dispositivo per vedere i '
            'distributori vicino a te.'),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Ho capito')),
        ],
      ),
    );
  }

  void _showErrorSnackbar(String message) {
    // Stile (scuro, flottante) dal snackBarTheme.
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(
        children: [
          const Icon(Icons.location_off_rounded, color: Colors.white, size: 20),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Posizione non disponibile',
                  style: AppText.bodyStrong.copyWith(color: Colors.white),
                ),
                Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption.copyWith(
                      color: Colors.white.withValues(alpha: 0.75)),
                ),
              ],
            ),
          ),
        ],
      ),
    ));
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _panDebounce?.cancel();
    _searchDebounce?.cancel();
    _searchController.dispose();
    _mapController.dispose();
    _listScrollController.dispose();
    _mobileScrollController.dispose();
    super.dispose();
  }
}

// ═════════════════════════════════════════════════════════════════════════════
//  Widget privati di presentazione
// ═════════════════════════════════════════════════════════════════════════════

/// Superficie bianca flottante sopra la mappa (pillola o card): ombra
/// "floating", angoli arrotondati, effetto al tocco ritagliato sulla forma.
class _FloatingSurface extends StatelessWidget {
  const _FloatingSurface({
    required this.child,
    this.radius = AppRadius.pill,
    this.color = AppTheme.surfaceColor,
  });

  final Widget child;
  final double radius;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: AppShadows.floating,
      ),
      child: Material(
        color: color,
        borderRadius: shape,
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}

/// Pulsante a pillola con etichetta (Filtri su desktop). [active] = filtri
/// applicati: sfondo blu pieno e pallino.
class _FloatingPillButton extends StatelessWidget {
  const _FloatingPillButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: active ? '$label (attivi)' : label,
      excludeSemantics: true,
      onTap: onTap,
      child: _FloatingSurface(
        color: active ? AppTheme.primaryColor : AppTheme.surfaceColor,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: _kFloatingBarHeight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon,
                      size: 22,
                      color: active ? Colors.white : AppTheme.primaryColor),
                  const SizedBox(width: AppSpace.xs),
                  Text(
                    label,
                    style: AppText.button.copyWith(
                      color: active ? Colors.white : AppTheme.textPrimaryColor,
                    ),
                  ),
                  if (active) ...[
                    const SizedBox(width: AppSpace.xs),
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppTheme.accentColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Zoom +/− raggruppati in una pillola verticale compatta.
class _ZoomControls extends StatelessWidget {
  const _ZoomControls({required this.onZoomIn, required this.onZoomOut});

  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;

  Widget _button(IconData icon, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: _kZoomButtonSize,
            height: _kZoomButtonSize,
            child: Icon(icon, size: 22, color: AppTheme.textPrimaryColor),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _FloatingSurface(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _button(Icons.add_rounded, 'Zoom avanti', onZoomIn),
          Container(width: 22, height: 1, color: AppTheme.borderColor),
          _button(Icons.remove_rounded, 'Zoom indietro', onZoomOut),
        ],
      ),
    );
  }
}

/// Chip flottante di stato sulla mappa (es. caricamento dell'area).
class _MapStatusChip extends StatelessWidget {
  const _MapStatusChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: label,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppTheme.surfaceColor,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          boxShadow: AppShadows.floating,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: AppSpace.xs),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.label.copyWith(color: AppTheme.primaryDark),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pulsante compatto per i crediti della mappa (al posto dell'IconButton di
/// default, più ingombrante e finito sotto i controlli).
class _AttributionButton extends StatelessWidget {
  const _AttributionButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        onTap: onPressed,
        child: Material(
          color: AppTheme.surfaceColor.withValues(alpha: 0.92),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: 36,
              height: 36,
              child: Icon(icon, size: 18, color: AppTheme.textSecondaryColor),
            ),
          ),
        ),
      ),
    );
  }
}

/// Maniglia del pannello inferiore (stesso colore di quella dei bottom sheet).
class _PanelHandle extends StatelessWidget {
  const _PanelHandle();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).bottomSheetTheme.dragHandleColor ??
        AppTheme.borderColor;
    return SizedBox(
      height: _kPanelHandleAreaHeight,
      child: Center(
        child: Container(
          width: 40,
          height: 5,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        ),
      ),
    );
  }
}

/// Sfumatura chiara sotto la status bar, sopra la mappa.
class _StatusBarVeil extends StatelessWidget {
  const _StatusBarVeil();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppTheme.surfaceColor.withValues(alpha: 0.85),
              AppTheme.surfaceColor.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

/// Logo dell'app in un riquadro arrotondato.
class _AppLogo extends StatelessWidget {
  const _AppLogo({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: AppShadows.card,
      ),
      child: Image.asset(
        'assets/icons/logo.png',
        fit: BoxFit.cover,
        excludeFromSemantics: true,
      ),
    );
  }
}

// ─── Card della lista desktop ─────────────────────────────────────────────────
// Stesso linguaggio di StationCard (logo marchio, nome, indirizzo grigio,
// pillole prezzo, distanza, aggiornamento), più largo e con il livello di
// prezzo rispetto alla zona, lo stesso che colora il pin. Il tocco apre il
// dettaglio (dove ci sono anche indicazioni stradali e tutti i prezzi).

class _DesktopStationCard extends StatelessWidget {
  const _DesktopStationCard({
    required this.station,
    required this.userLocation,
    required this.isSelected,
    required this.onTap,
    required this.selectedFuels,
    this.relevantPrice,
    this.priceLevel,
  });

  final GasStation station;
  final UserLocation? userLocation;
  final bool isSelected;
  final VoidCallback onTap;

  /// Carburanti scelti nei filtri (già espansi, es. HVO): le loro pillole
  /// vengono mostrate per prime ed evidenziate.
  final List<String> selectedFuels;

  /// Prezzo usato per il confronto con la zona (vedi _relevantPrice).
  final double? relevantPrice;

  /// Livello rispetto alla media della zona (null = non calcolabile).
  final PriceLevel? priceLevel;

  static const int _maxPills = 3;

  static IconData _levelIcon(PriceLevel level) => switch (level) {
        PriceLevel.cheap => Icons.trending_down_rounded,
        PriceLevel.average => Icons.trending_flat_rounded,
        PriceLevel.expensive => Icons.trending_up_rounded,
      };

  // Varianti scure dei colori di livello: testo leggibile sul fondo tinto.
  static Color _levelTextColor(PriceLevel level) => switch (level) {
        PriceLevel.cheap => AppTheme.successColor,
        PriceLevel.average => AppTheme.warningColor,
        PriceLevel.expensive => AppTheme.errorColor,
      };

  @override
  Widget build(BuildContext context) {
    // context.select → la card si ricostruisce solo quando cambia il suo
    // specifico valore (come StationCard).
    final isLoggedIn = context.select<AuthBloc, bool>((b) =>
        b.state is Authenticated && !(b.state as Authenticated).isAnonymous);
    final isFav = context.select<FavoritesBloc, bool>(
        (b) => b.state.isFavorite(station.id));

    final entries = station.prices.entries;
    final ordered = [
      ...entries.where((e) => selectedFuels.contains(e.key)),
      ...entries.where((e) => !selectedFuels.contains(e.key)),
    ];
    final shown = ordered.take(_maxPills).toList();
    final hiddenCount = ordered.length - shown.length;

    final distanceKm = userLocation != null
        ? station.getDistanceFromCoordinates(
            userLocation!.latitude,
            userLocation!.longitude,
          )
        : null;
    final level = priceLevel;

    return AppCard(
      onTap: onTap,
      selected: isSelected,
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Logo + nome + indirizzo + cuore ─────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BrandLogo(brand: station.brand, size: 44),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      station.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    StationAddressLink(
                      address: station.address.isNotEmpty
                          ? station.address
                          : 'Indirizzo non disponibile',
                      onTap: () => confirmOpenStationInMaps(context, station),
                    ),
                  ],
                ),
              ),
              if (isLoggedIn)
                IconButton(
                  tooltip: isFav
                      ? 'Rimuovi dai preferiti'
                      : 'Aggiungi ai preferiti',
                  onPressed: () => _toggleFavorite(context, isFav),
                  icon: Icon(
                    isFav
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    size: 22,
                    color: isFav
                        ? AppTheme.favoriteColor
                        : AppTheme.textSecondaryColor,
                  ),
                )
              else
                const SizedBox(width: 6),
            ],
          ),
          const SizedBox(height: AppSpace.sm),

          // ── Prezzi ──────────────────────────────────────────────────────
          if (station.prices.isEmpty)
            Text('Prezzi non disponibili', style: AppText.caption)
          else
            Wrap(
              spacing: AppSpace.xs,
              runSpacing: AppSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final e in shown)
                  PricePill(
                    fuel: e.key,
                    price: e.value,
                    highlight: selectedFuels.contains(e.key),
                    // Colore solo sul prezzo che determina il colore del pin.
                    level: level != null &&
                            selectedFuels.contains(e.key) &&
                            e.value == relevantPrice
                        ? level
                        : null,
                  ),
                if (hiddenCount > 0)
                  Semantics(
                    label: 'Altri $hiddenCount prezzi nel dettaglio',
                    excludeSemantics: true,
                    child: AppTag(label: '+$hiddenCount'),
                  ),
              ],
            ),
          const SizedBox(height: AppSpace.sm),

          // ── Distanza, livello, valutazione, aggiornamento ──────────────
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (distanceKm != null)
                      Semantics(
                        label: 'A ${AppFormat.distance(distanceKm)} da te',
                        excludeSemantics: true,
                        child: AppTag(
                          icon: Icons.near_me_rounded,
                          label: AppFormat.distance(distanceKm),
                          tone: Tone.primary,
                        ),
                      ),
                    if (level != null)
                      AppTag(
                        icon: _levelIcon(level),
                        label: AppTheme.priceLevelLabel(level),
                        color: _levelTextColor(level),
                      ),
                    if (station.averageRating != null)
                      Semantics(
                        label: 'Valutazione '
                            '${AppFormat.decimal(station.averageRating!)}',
                        excludeSemantics: true,
                        child: AppTag(
                          icon: Icons.star_rounded,
                          label: AppFormat.decimal(station.averageRating!),
                          color: AppTheme.warningColor,
                        ),
                      ),
                    if (station.lastUpdated != null)
                      UpdatedAtLabel(
                        lastUpdated: station.lastUpdated!,
                        dense: true,
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: AppTheme.textTertiaryColor),
            ],
          ),
        ],
      ),
    );
  }

  // Stessi eventi (e stessa semantica) del cuore di StationCard.
  void _toggleFavorite(BuildContext context, bool isFav) {
    final authState = context.read<AuthBloc>().state;
    if (authState is! Authenticated) return;
    if (isFav) {
      context.read<FavoritesBloc>().add(RemoveFavoriteEvent(
            userId: authState.userId,
            stationId: station.id,
          ));
    } else {
      context.read<FavoritesBloc>().add(AddFavoriteEvent(
            userId: authState.userId,
            station: station,
          ));
    }
  }
}
