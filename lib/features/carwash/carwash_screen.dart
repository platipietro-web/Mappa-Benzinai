import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'package:mappa_prezzi_benzina/core/constants/app_constants.dart';
import 'package:mappa_prezzi_benzina/core/services/geocoding_service.dart';
import 'package:mappa_prezzi_benzina/core/services/service_error_logger.dart';
import 'package:mappa_prezzi_benzina/core/services/service_locator.dart';
import 'package:mappa_prezzi_benzina/domain/entities/car_wash.dart';
import 'package:mappa_prezzi_benzina/domain/entities/user_location.dart';
import 'package:mappa_prezzi_benzina/features/carwash/carwash_bloc.dart';
import 'package:mappa_prezzi_benzina/features/carwash/carwash_map.dart';
import 'package:mappa_prezzi_benzina/features/carwash/carwash_service.dart';
import 'package:mappa_prezzi_benzina/features/carwash/carwash_favorites_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/auth_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/location_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';

const _kDesktopBreakpoint = 768.0;

// ─── Misure del layout (solo presentazione) ──────────────────────────────────
const _kSearchBarHeight = 52.0;
const _kPanelHeight = 300.0;
const _kSidePanelWidth = 400.0;
const _kOverlayMaxWidth = 560.0;
const _kSheetMaxWidth = 560.0;
const _kCardMinWidth = 260.0;
const _kCardMaxWidth = 340.0;

/// Verde acqua scurito (derivato dal colore di sezione) per testi piccoli su
/// fondo tinto: più leggibile di carWashColor puro.
final Color _kCarWashInk =
    Color.lerp(AppTheme.carWashColor, AppTheme.ink, 0.3)!;

/// Filtri servizi del pannello: (valore di _filterType, etichetta, icona).
const List<(String, String, IconData)> _kFilters = [
  ('all', 'Tutti', Icons.local_car_wash_rounded),
  ('self', 'Self-service', Icons.handyman_rounded),
  ('auto', 'Rulli', Icons.settings_rounded),
  ('vacuum', 'Aspirapolvere', Icons.air_rounded),
];

String _countLabel(int n) => n == 1
    ? '1 autolavaggio nell\'area'
    : '$n autolavaggi nell\'area';

class CarWashScreen extends StatefulWidget {
  const CarWashScreen({Key? key}) : super(key: key);

  @override
  State<CarWashScreen> createState() => _CarWashScreenState();
}

class _CarWashScreenState extends State<CarWashScreen> {
  final MapController _mapController = MapController();
  final ScrollController _listScrollController = ScrollController();
  final ScrollController _mobileScrollController = ScrollController();
  Timer? _refreshTimer;
  LatLng? _lastLoadedCenter;
  bool _isImporting = false;

  // Search
  bool _searchActive = false;
  final TextEditingController _searchController = TextEditingController();
  List<GeocodingResult> _searchResults = [];
  Timer? _searchDebounce;
  bool _searchLoading = false;

  // List panel filter: 'all' | 'self' | 'auto' | 'vacuum'
  String _filterType = 'all';

  @override
  void initState() {
    super.initState();
    _startAutoRefresh();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initLocation());
  }

  void _initLocation() {
    final locationState = context.read<LocationBloc>().state;
    if (locationState is LocationLoaded) {
      _lastLoadedCenter = LatLng(
        locationState.location.latitude,
        locationState.location.longitude,
      );
      final cwState = context.read<CarWashBloc>().state;
      if (cwState is CarWashInitial) {
        context.read<CarWashBloc>().add(LoadNearbyCarWashesEvent(
              location: locationState.location,
              radiusKm: AppConstants.stationSearchRadius,
              isGpsLocation: true,
            ));
        _silentOsmImport(
          LatLng(locationState.location.latitude,
              locationState.location.longitude),
          AppConstants.stationSearchRadius,
        );
      }
    } else if (locationState is! LocationLoading) {
      context.read<LocationBloc>().add(const RequestLocationPermissionEvent());
    }
  }

  void _startAutoRefresh() {
    _refreshTimer = Timer.periodic(const Duration(minutes: 15), (_) {
      if (mounted) {
        context.read<CarWashBloc>().add(const RefreshCarWashesEvent());
      }
    });
  }

  // ─── Search zone ───────────────────────────────────────────────────────────

  void _activateSearch() => setState(() {
        _searchActive = true;
        _searchResults = [];
        _searchLoading = false;
      });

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
    try {
      _mapController.move(target, 13.0);
    } catch (_) {}
    final loc = UserLocation(
      latitude: result.lat,
      longitude: result.lon,
      timestamp: DateTime.now(),
    );
    context.read<CarWashBloc>().add(
          LoadNearbyCarWashesEvent(location: loc, radiusKm: 15.0),
        );
    _silentOsmImport(target, 15.0);
  }

  Future<void> _silentOsmImport(LatLng center, double radiusKm) async {
    if (_isImporting) return;
    setState(() => _isImporting = true);
    try {
      final washes = await getIt<CarWashService>().importFromOsm(
        center.latitude,
        center.longitude,
        radiusKm,
      );
      if (!mounted) return;
      if (washes.isNotEmpty) {
        context.read<CarWashBloc>().add(AddMultipleCarWashesEvent(washes));
      }
    } on DioException catch (e) {
      // Silent per l'utente — non disturbarlo se OSM è temporaneamente
      // non disponibile — ma logga per accorgerci se inizia a bloccarci.
      ServiceErrorLogger.log('overpass',
          detail: e.response?.statusCode?.toString() ?? e.type.name);
    } catch (_) {
      // Silent — don't bother the user if OSM is temporarily unavailable
    } finally {
      if (mounted) setState(() => _isImporting = false);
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
    _lastLoadedCenter = center;
    final radius = _getVisibleRadiusKm();
    context.read<CarWashBloc>().add(LoadNearbyCarWashesEvent(
          location: UserLocation(
            latitude: center.latitude,
            longitude: center.longitude,
            timestamp: DateTime.now(),
          ),
          radiusKm: radius,
        ));
    _silentOsmImport(center, radius);
  }

  Future<void> _openMaps(double lat, double lon) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lon',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Impossibile aprire Maps')),
        );
      }
    }
  }

  Future<void> _confirmOpenMaps(double lat, double lon, String address) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apri in Maps'),
        content: Text(address.isNotEmpty
            ? address
            : 'Vuoi aprire la posizione in Google Maps?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apri Maps'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _openMaps(lat, lon);
  }

  Future<String?> _reverseGeocode(double lat, double lon) async {
    try {
      final uri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse'
        '?format=json&lat=$lat&lon=$lon&zoom=18&addressdetails=1',
      );
      final response = await http.get(uri, headers: {
        'User-Agent': 'MappaBenzinai/1.0 (plati.pietro@gmail.com)',
      }).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final addr = data['address'] as Map<String, dynamic>?;
      if (addr == null) return null;
      final road = (addr['road'] ?? addr['pedestrian'] ?? addr['footway'] ?? '')
          as String;
      final number = (addr['house_number'] ?? '') as String;
      final city = (addr['city'] ??
          addr['town'] ??
          addr['village'] ??
          addr['municipality'] ??
          '') as String;
      final line1 = [road, number].where((s) => s.isNotEmpty).join(' ');
      return [line1, city].where((s) => s.isNotEmpty).join(', ');
    } catch (_) {
      return null;
    }
  }

  void _onMarkerTap(CarWash wash) {
    context.read<CarWashBloc>().add(SelectCarWashEvent(wash));
    try {
      _mapController.move(
          LatLng(wash.latitude, wash.longitude), _mapController.camera.zoom);
    } catch (_) {}
    _showWashDetails(wash);
  }

  @override
  Widget build(BuildContext context) {
    // La mappa arriva fino in cima (sotto la barra di stato): icone di
    // sistema scure, leggibili sulle tile chiare.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        body: BlocListener<LocationBloc, LocationState>(
          listener: (context, state) {
            if (state is LocationLoaded) {
              _lastLoadedCenter = LatLng(
                state.location.latitude,
                state.location.longitude,
              );
              final cwState = context.read<CarWashBloc>().state;
              if (cwState is CarWashInitial) {
                context.read<CarWashBloc>().add(LoadNearbyCarWashesEvent(
                      location: state.location,
                      radiusKm: AppConstants.stationSearchRadius,
                      isGpsLocation: true,
                    ));
              }
            }
          },
          child: BlocConsumer<CarWashBloc, CarWashState>(
            listenWhen: (_, curr) => curr is CarWashError,
            listener: (context, state) {
              if (state is CarWashError) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(state.message),
                  backgroundColor: AppTheme.errorColor,
                ));
              }
            },
            builder: (context, state) {
              if (state is CarWashInitial ||
                  (state is CarWashLoading && _lastLoadedCenter == null)) {
                return _buildSplash();
              }
              if (state is CarWashError && _lastLoadedCenter == null) {
                return _buildError(state.message);
              }

              final CarWashLoaded loaded;
              if (state is CarWashLoaded) {
                loaded = state;
              } else if (state is CarWashLoading) {
                loaded = CarWashLoaded(
                  washes: state.washes,
                  selectedWash: state.selectedWash,
                  userLocation: state.userLocation,
                );
              } else {
                // CarWashError with _lastLoadedCenter set — show empty map,
                // snackbar is handled by the listener above.
                loaded = const CarWashLoaded(washes: []);
              }

              // Solo per la grafica: durante un caricamento con la mappa già
              // visibile mostriamo skeleton e indicatori di avanzamento.
              final isLoading = state is CarWashLoading;
              final isDesktop =
                  MediaQuery.of(context).size.width >= _kDesktopBreakpoint;
              final filteredWashes =
                  _applyFiltersAndSort(loaded.washes, loaded.userLocation);
              return isDesktop
                  ? _buildDesktopLayout(loaded, filteredWashes,
                      isLoading: isLoading)
                  : _buildMobileLayout(loaded, filteredWashes,
                      isLoading: isLoading);
            },
          ),
        ),
      ),
    );
  }

  List<CarWash> _applyFiltersAndSort(
      List<CarWash> washes, UserLocation? userLocation) {
    var result = washes.where((w) {
      switch (_filterType) {
        case 'self':
          return w.type != 'automatic';
        case 'auto':
          return w.type != 'self-only';
        case 'vacuum':
          return w.hasVacuum == true;
        default:
          return true;
      }
    }).toList();
    if (userLocation != null) {
      result.sort((a, b) => a
          .getDistanceFromCoordinates(
              userLocation.latitude, userLocation.longitude)
          .compareTo(b.getDistanceFromCoordinates(
              userLocation.latitude, userLocation.longitude)));
    }
    return result;
  }

  // ─── Desktop layout ────────────────────────────────────────────────────────

  Widget _buildDesktopLayout(CarWashLoaded state, List<CarWash> washes,
      {required bool isLoading}) {
    final topPad = MediaQuery.of(context).padding.top;
    final barTop = topPad + AppSpace.md;

    final Widget list;
    if (isLoading && washes.isEmpty) {
      list = _buildSkeletonList();
    } else if (washes.isEmpty) {
      list = _buildEmptyList(compact: false);
    } else {
      list = ListView.builder(
        key: const ValueKey('list'),
        controller: _listScrollController,
        padding: const EdgeInsets.fromLTRB(
            AppSpace.md, AppSpace.xxs, AppSpace.md, AppSpace.xl),
        itemCount: washes.length,
        itemBuilder: (context, i) {
          final wash = washes[i];
          final isSelected = state.selectedWash?.id == wash.id;
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.sm),
            child: _CarWashCard(
              wash: wash,
              userLocation: state.userLocation,
              isSelected: isSelected,
              onTap: () => _onMarkerTap(wash),
              onAddressTap: (wash.address?.isNotEmpty ?? false)
                  ? () => _confirmOpenMaps(
                        wash.latitude,
                        wash.longitude,
                        wash.address ?? '',
                      )
                  : null,
            ),
          );
        },
      );
    }

    return Stack(
      children: [
        Row(
          children: [
            // ── Pannello laterale ──
            Container(
              width: _kSidePanelWidth,
              decoration: const BoxDecoration(
                color: AppTheme.backgroundColor,
                border: Border(right: BorderSide(color: AppTheme.borderColor)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(AppSpace.page,
                        topPad + AppSpace.lg, AppSpace.page, AppSpace.xs),
                    child: Row(
                      children: [
                        const _WashIconTile(size: 44),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text('Autolavaggi',
                                    style: AppText.title),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_countLabel(washes.length)} · tocca per i dettagli',
                                style: AppText.caption,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (isLoading) const _SmallSpinner(),
                      ],
                    ),
                  ),
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: AppSpace.md),
                    child: _buildFilterBar(),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: AppDurations.medium,
                      child: list,
                    ),
                  ),
                ],
              ),
            ),
            // ── Mappa ──
            Expanded(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CarWashMap(
                      mapController: _mapController,
                      washes: state.washes,
                      selectedWash: state.selectedWash,
                      userLocation: state.userLocation,
                      onMarkerTap: _onMarkerTap,
                    ),
                  ),
                  ..._buildMapControls(
                    state,
                    top: barTop + _kSearchBarHeight + AppSpace.sm,
                    bottom: 0,
                    isLoading: isLoading,
                  ),
                ],
              ),
            ),
          ],
        ),
        ..._buildSearchLayer(left: _kSidePanelWidth, top: barTop),
      ],
    );
  }

  // ─── Mobile layout ─────────────────────────────────────────────────────────

  Widget _buildMobileLayout(CarWashLoaded state, List<CarWash> washes,
      {required bool isLoading}) {
    final media = MediaQuery.of(context);
    final bottomInset = media.padding.bottom;
    final barTop = media.padding.top + AppSpace.sm;
    // Barra superiore piena (stato + ricerca): la mappa comincia sotto.
    final headerHeight = barTop + _kSearchBarHeight + AppSpace.xs;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Su schermi molto bassi il pannello non supera il 60% dell'altezza.
        final panelHeight =
            math.min(_kPanelHeight, constraints.maxHeight * 0.6) +
                bottomInset;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // La mappa prosegue sotto gli angoli arrotondati del pannello.
            Positioned.fill(
              top: headerHeight,
              bottom: panelHeight - AppRadius.xl,
              child: CarWashMap(
                mapController: _mapController,
                washes: state.washes,
                selectedWash: state.selectedWash,
                userLocation: state.userLocation,
                onMarkerTap: _onMarkerTap,
                attributionBottomPadding: AppRadius.xl,
              ),
            ),

            // Barra superiore piena dietro la ricerca: su iPhone il sistema
            // sfoca il bordo alto della pagina, così non tocca la mappa.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: MapHeaderBackdrop(height: headerHeight),
            ),
            ..._buildMapControls(
              state,
              top: barTop + _kSearchBarHeight + AppSpace.sm,
              bottom: panelHeight,
              isLoading: isLoading,
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildMobileBottomPanel(state, washes, bottomInset,
                  height: panelHeight, isLoading: isLoading),
            ),
            ..._buildSearchLayer(left: 0, top: barTop),
          ],
        );
      },
    );
  }

  double _carouselCardWidth() {
    final screenWidth = MediaQuery.of(context).size.width;
    // Una card intera più un pezzo della successiva, per far capire che il
    // carosello scorre.
    return math.min(_kCardMaxWidth, math.max(_kCardMinWidth, screenWidth - 56));
  }

  Widget _buildMobileBottomPanel(
      CarWashLoaded state, List<CarWash> washes, double bottomInset,
      {required double height, required bool isLoading}) {
    final cardWidth = _carouselCardWidth();

    final Widget content;
    if (isLoading && washes.isEmpty) {
      content = _buildSkeletonCarousel(cardWidth);
    } else if (washes.isEmpty) {
      content = _buildEmptyList(compact: true);
    } else {
      content = ListView.builder(
        key: const ValueKey('list'),
        controller: _mobileScrollController,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(
            AppSpace.md, 6, AppSpace.xxs, AppSpace.md),
        itemCount: washes.length,
        itemBuilder: (context, i) {
          final wash = washes[i];
          final isSelected = state.selectedWash?.id == wash.id;
          return SizedBox(
            width: cardWidth,
            child: Padding(
              padding: const EdgeInsets.only(right: AppSpace.sm),
              child: _CarWashCard(
                wash: wash,
                userLocation: state.userLocation,
                isSelected: isSelected,
                inCarousel: true,
                onTap: () => _onMarkerTap(wash),
                onAddressTap: (wash.address?.isNotEmpty ?? false)
                    ? () => _confirmOpenMaps(
                          wash.latitude,
                          wash.longitude,
                          wash.address ?? '',
                        )
                    : null,
              ),
            ),
          );
        },
      );
    }

    return _BottomPanel(
      height: height,
      bottomInset: bottomInset,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.page, 0, AppSpace.page, AppSpace.xxs),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    _countLabel(washes.length),
                    style: AppText.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              if (isLoading) const _SmallSpinner(),
            ],
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
            children: _filterChips(),
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: AppDurations.medium,
            child: content,
          ),
        ),
      ],
    );
  }

  /// Filtri su più righe (pannello laterale desktop).
  Widget _buildFilterBar() {
    return Wrap(
      spacing: AppSpace.xs,
      children: [
        for (final f in _kFilters) _filterChip(f.$1, f.$2, f.$3),
      ],
    );
  }

  /// Filtri in fila, scorrevoli in orizzontale (pannello su telefono).
  List<Widget> _filterChips() {
    return [
      for (var i = 0; i < _kFilters.length; i++) ...[
        if (i > 0) const SizedBox(width: AppSpace.xs),
        _filterChip(_kFilters[i].$1, _kFilters[i].$2, _kFilters[i].$3),
      ],
    ];
  }

  Widget _filterChip(String value, String label, IconData icon) {
    final selected = _filterType == value;
    return ChoiceChip(
      selected: selected,
      // Stessa logica di prima: il tocco seleziona sempre questo filtro.
      onSelected: (_) => setState(() => _filterType = value),
      showCheckmark: false,
      avatar: Icon(
        icon,
        size: 18,
        color: selected ? AppTheme.carWashColor : AppTheme.textSecondaryColor,
      ),
      label: Text(label),
      labelStyle: AppText.label.copyWith(
        color: AppTheme.textPrimaryColor,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
      ),
      selectedColor: AppTheme.carWashSoft,
      backgroundColor: AppTheme.surfaceColor,
      side: BorderSide(
        color: selected
            ? AppTheme.carWashColor.withValues(alpha: 0.45)
            : AppTheme.borderColor,
      ),
    );
  }

  Widget _buildEmptyList({required bool compact}) {
    final filtered = _filterType != 'all';
    final title = filtered
        ? 'Nessun autolavaggio con questo servizio'
        : 'Nessun autolavaggio nell\'area visibile';
    final message = filtered
        ? 'Prova un altro filtro o sposta la mappa su un\'altra zona.'
        : 'Sposta o allarga la mappa, poi cerca di nuovo in questa zona.';
    final actionLabel = filtered ? 'Mostra tutti' : 'Cerca in questa zona';
    final VoidCallback onAction = filtered
        ? () => setState(() => _filterType = 'all')
        : _searchThisArea;

    if (!compact) {
      return EmptyState(
        key: const ValueKey('empty'),
        icon: Icons.local_car_wash_rounded,
        color: AppTheme.carWashColor,
        title: title,
        message: message,
        primaryLabel: actionLabel,
        primaryIcon: filtered
            ? Icons.filter_alt_off_rounded
            : Icons.travel_explore_rounded,
        onPrimary: onAction,
      );
    }

    // Versione orizzontale compatta: l'area del carosello è bassa.
    return Center(
      key: const ValueKey('empty'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.page),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: const BoxDecoration(
                color: AppTheme.carWashSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.local_car_wash_rounded,
                  size: 26, color: AppTheme.carWashColor),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppText.titleSmall),
                  const SizedBox(height: 2),
                  Text(message, style: AppText.caption),
                  const SizedBox(height: AppSpace.xxs),
                  TextButton(
                    onPressed: onAction,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                    ),
                    child: Text(actionLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkeletonCarousel(double cardWidth) {
    return ListView.builder(
      key: const ValueKey('skeleton'),
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding:
          const EdgeInsets.fromLTRB(AppSpace.md, 6, AppSpace.xxs, AppSpace.md),
      itemCount: 3,
      itemBuilder: (context, i) => SizedBox(
        width: cardWidth,
        child: const Padding(
          padding: EdgeInsets.only(right: AppSpace.sm),
          child: _WashCardSkeleton(),
        ),
      ),
    );
  }

  Widget _buildSkeletonList() {
    return ListView.builder(
      key: const ValueKey('skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
          AppSpace.md, AppSpace.xxs, AppSpace.md, AppSpace.xl),
      itemCount: 5,
      itemBuilder: (context, i) => const Padding(
        padding: EdgeInsets.only(bottom: AppSpace.sm),
        child: _WashCardSkeleton(elevated: true),
      ),
    );
  }

  // ─── Controlli flottanti sopra la mappa ────────────────────────────────────

  /// "Cerca in questa zona", "Aggiorna" e "La mia posizione" (una sola volta),
  /// posizionati dentro lo Stack della mappa.
  List<Widget> _buildMapControls(
    CarWashLoaded state, {
    required double top,
    required double bottom,
    required bool isLoading,
  }) {
    return [
      Positioned(
        top: top,
        left: 0,
        right: 0,
        child: Center(child: _buildSearchAreaButton(isLoading: isLoading)),
      ),
      Positioned(
        top: top,
        right: AppSpace.md,
        child: _buildRefreshButton(),
      ),
      if (state.userLocation != null)
        Positioned(
          right: AppSpace.md,
          bottom: bottom + AppSpace.md,
          child: CircleIconButton(
            icon: Icons.my_location_rounded,
            tooltip: 'La mia posizione',
            iconColor: AppTheme.primaryColor,
            onPressed: () {
              final loc = state.userLocation!;
              _mapController.move(LatLng(loc.latitude, loc.longitude), 14);
            },
          ),
        ),
    ];
  }

  /// Barra di ricerca flottante + profilo. Con la ricerca attiva aggiunge un
  /// velo che la chiude al tocco e, sopra, l'elenco dei risultati.
  List<Widget> _buildSearchLayer({required double left, required double top}) {
    return [
      if (_searchActive)
        Positioned.fill(
          child: GestureDetector(
            onTap: _deactivateSearch,
            behavior: HitTestBehavior.opaque,
            child: ColoredBox(color: AppTheme.ink.withValues(alpha: 0.18)),
          ),
        ),
      if (_searchActive)
        Positioned(
          top: top + _kSearchBarHeight + AppSpace.xs,
          left: left + AppSpace.md,
          right: AppSpace.md,
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _kOverlayMaxWidth),
              child: _buildSearchResults(),
            ),
          ),
        ),
      Positioned(
        top: top,
        left: left + AppSpace.md,
        right: AppSpace.md,
        child: _buildTopBar(),
      ),
    ];
  }

  Widget _buildTopBar() {
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _kOverlayMaxWidth),
              child: _buildSearchPill(),
            ),
          ),
        ),
        if (!_searchActive) ...[
          const SizedBox(width: AppSpace.xs),
          CircleIconButton(
            icon: Icons.person_rounded,
            tooltip: 'Profilo',
            filled: true,
            size: _kSearchBarHeight,
            iconSize: 24,
            onPressed: () => Navigator.pushNamed(context, '/profile'),
          ),
        ],
      ],
    );
  }

  Widget _buildSearchPill() {
    return Container(
      height: _kSearchBarHeight,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        boxShadow: AppShadows.floating,
      ),
      child: Material(
        color: AppTheme.surfaceColor,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: AnimatedSwitcher(
          duration: AppDurations.fast,
          child: _searchActive ? _buildSearchField() : _buildSearchPrompt(),
        ),
      ),
    );
  }

  /// Pillola a riposo: il tocco attiva la ricerca (stessa logica di prima).
  Widget _buildSearchPrompt() {
    return InkWell(
      key: const ValueKey('prompt'),
      onTap: _activateSearch,
      child: Semantics(
        button: true,
        label: 'Cerca città o indirizzo',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Row(
            children: [
              const Icon(Icons.search_rounded,
                  size: 22, color: AppTheme.carWashColor),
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    return Padding(
      key: const ValueKey('field'),
      padding: const EdgeInsets.only(left: 18, right: AppSpace.xxs),
      child: Row(
        children: [
          const Icon(Icons.search_rounded,
              size: 22, color: AppTheme.carWashColor),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: TextField(
              controller: _searchController,
              autofocus: true,
              onChanged: _onSearchChanged,
              onSubmitted: (_) {
                if (_searchResults.isNotEmpty) {
                  _onResultSelected(_searchResults.first);
                }
              },
              decoration: InputDecoration(
                hintText: 'Cerca città o indirizzo',
                hintStyle:
                    AppText.body.copyWith(color: AppTheme.textTertiaryColor),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
              style: AppText.body,
              textInputAction: TextInputAction.search,
            ),
          ),
          if (_searchLoading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpace.sm),
              child: _SmallSpinner(size: 18),
            )
          else if (_searchController.text.isNotEmpty)
            IconButton(
              tooltip: 'Cancella',
              color: AppTheme.textSecondaryColor,
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: () => setState(() {
                _searchController.clear();
                _searchResults = [];
                _searchLoading = false;
              }),
            ),
          TextButton(
            onPressed: _deactivateSearch,
            child: const Text('Annulla'),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults() {
    final query = _searchController.text.trim();
    final noResults =
        !_searchLoading && _searchResults.isEmpty && query.length >= 2;
    if (_searchResults.isEmpty && !_searchLoading && !noResults) {
      return const SizedBox.shrink();
    }
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.floating,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_searchLoading && _searchResults.isEmpty)
                  const _ResultsSkeleton(),
                if (noResults)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.md, vertical: AppSpace.sm),
                    child: Row(
                      children: [
                        const Icon(Icons.search_off_rounded,
                            size: 20, color: AppTheme.textTertiaryColor),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Text(
                            'Nessun luogo trovato. Prova con un altro nome.',
                            style: AppText.caption,
                          ),
                        ),
                      ],
                    ),
                  ),
                for (var i = 0; i < _searchResults.length; i++) ...[
                  if (i > 0) const Divider(indent: 64),
                  _buildResultTile(_searchResults[i]),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResultTile(GeocodingResult result) {
    return InkWell(
      onTap: () => _onResultSelected(result),
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: AppSpace.sm),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: AppTheme.carWashSoft,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.place_rounded,
                  size: 20, color: AppTheme.carWashColor),
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    result.name,
                    style: AppText.bodyStrong,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (result.subtitle.isNotEmpty)
                    Text(
                      result.subtitle,
                      style: AppText.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Widgets ───────────────────────────────────────────────────────────────

  Widget _buildSearchAreaButton({required bool isLoading}) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.pill),
        boxShadow: AppShadows.floating,
      ),
      child: Material(
        color: AppTheme.surfaceColor,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _searchThisArea,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: isLoading
                        ? const CircularProgressIndicator(
                            strokeWidth: 2, color: AppTheme.carWashColor)
                        : const Icon(Icons.travel_explore_rounded,
                            size: 18, color: AppTheme.carWashColor),
                  ),
                  const SizedBox(width: AppSpace.xs),
                  Text(
                    'Cerca in questa zona',
                    style: AppText.label.copyWith(color: _kCarWashInk),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// "Aggiorna": durante l'importazione silenziosa da OSM un anello di
  /// avanzamento gira attorno al pulsante (prima era uno spinner a parte).
  Widget _buildRefreshButton() {
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          CircleIconButton(
            icon: Icons.refresh_rounded,
            tooltip: 'Aggiorna',
            onPressed: () {
              context.read<CarWashBloc>().add(const RefreshCarWashesEvent());
            },
          ),
          if (_isImporting)
            const IgnorePointer(
              child: SizedBox(
                width: 44,
                height: 44,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppTheme.carWashColor,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSplash() {
    final media = MediaQuery.of(context);
    final isDesktop = media.size.width >= _kDesktopBreakpoint;

    final message = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(
            color: AppTheme.carWashSoft,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.local_car_wash_rounded,
              color: AppTheme.carWashColor, size: 34),
        ),
        const SizedBox(height: AppSpace.md),
        Text('Autolavaggi vicino a te', style: AppText.title),
        const SizedBox(height: AppSpace.xxs),
        Text('Caricamento in corso…', style: AppText.caption),
      ],
    );

    if (isDesktop) {
      return Row(
        children: [
          Container(
            width: _kSidePanelWidth,
            decoration: const BoxDecoration(
              color: AppTheme.backgroundColor,
              border: Border(right: BorderSide(color: AppTheme.borderColor)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(AppSpace.page,
                      media.padding.top + AppSpace.lg, AppSpace.page,
                      AppSpace.md),
                  child: const Shimmer(
                    child: Row(
                      children: [
                        SkeletonBox(width: 44, height: 44, radius: 13),
                        SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SkeletonBox(width: 130, height: 16),
                              SizedBox(height: AppSpace.xs),
                              SkeletonBox(width: 190, height: 12),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(child: _buildSkeletonList()),
              ],
            ),
          ),
          Expanded(
            child: ColoredBox(
              color: AppTheme.surfaceMuted,
              child: Center(child: message),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        Expanded(
          child: ColoredBox(
            color: AppTheme.surfaceMuted,
            child: SafeArea(bottom: false, child: Center(child: message)),
          ),
        ),
        _BottomPanel(
          height: _kPanelHeight + media.padding.bottom,
          bottomInset: media.padding.bottom,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                  AppSpace.page, 2, AppSpace.page, AppSpace.sm),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Shimmer(child: SkeletonBox(width: 190, height: 16)),
              ),
            ),
            const SizedBox(
              height: 36,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: NeverScrollableScrollPhysics(),
                padding: EdgeInsets.symmetric(horizontal: AppSpace.md),
                child: Shimmer(
                  child: Row(
                    children: [
                      SkeletonBox(
                          width: 76, height: 36, radius: AppRadius.pill),
                      SizedBox(width: AppSpace.xs),
                      SkeletonBox(
                          width: 118, height: 36, radius: AppRadius.pill),
                      SizedBox(width: AppSpace.xs),
                      SkeletonBox(
                          width: 76, height: 36, radius: AppRadius.pill),
                      SizedBox(width: AppSpace.xs),
                      SkeletonBox(
                          width: 128, height: 36, radius: AppRadius.pill),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpace.xs),
            Expanded(child: _buildSkeletonCarousel(_carouselCardWidth())),
          ],
        ),
      ],
    );
  }

  Widget _buildError(String message) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  color: AppTheme.errorSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.cloud_off_rounded,
                    size: 36, color: AppTheme.errorColor),
              ),
              const SizedBox(height: AppSpace.lg),
              Text(
                'Non riusciamo a caricare gli autolavaggi',
                textAlign: TextAlign.center,
                style: AppText.title,
              ),
              const SizedBox(height: AppSpace.md),
              InfoBanner(tone: Tone.error, message: message),
              const SizedBox(height: AppSpace.xl),
              PrimaryButton(
                label: 'Riprova',
                icon: Icons.refresh_rounded,
                onPressed: _initLocation,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Bottom sheets ─────────────────────────────────────────────────────────

  void _showWashDetails(CarWash wash) {
    String? resolvedAddress = (wash.address != null && wash.address!.isNotEmpty)
        ? wash.address
        : null;
    bool isGeocoding = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: _kSheetMaxWidth),
      builder: (_) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          if (resolvedAddress == null && !isGeocoding) {
            isGeocoding = true;
            _reverseGeocode(wash.latitude, wash.longitude).then((addr) {
              if (!mounted) return;
              setSheetState(() {
                resolvedAddress = addr ?? '';
                isGeocoding = false;
              });
              if (addr != null && addr.isNotEmpty) {
                final updated = CarWash(
                  id: wash.id,
                  name: wash.name,
                  address: addr,
                  latitude: wash.latitude,
                  longitude: wash.longitude,
                  type: wash.type,
                  hasVacuum: wash.hasVacuum,
                  paymentType: wash.paymentType,
                  createdAt: wash.createdAt,
                );
                context.read<CarWashBloc>().add(UpdateCarWashEvent(updated));
              }
            });
          }

          return BlocBuilder<CarWashFavoritesBloc, CarWashFavoritesState>(
            builder: (ctx, favState) {
              final authState = ctx.read<AuthBloc>().state;
              final isLoggedIn =
                  authState is Authenticated && !authState.isAnonymous;
              final isFav = favState.isFavorite(wash.id);

              final addressText = isGeocoding
                  ? 'Recupero indirizzo...'
                  : (resolvedAddress != null && resolvedAddress!.isNotEmpty
                      ? resolvedAddress!
                      : 'Indirizzo non disponibile');

              final isAnyUnknown = wash.type == 'unknown' ||
                  wash.hasVacuum == null ||
                  wash.paymentType == 'unknown';

              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SheetHeader(
                      title: wash.name,
                      onClose: () => Navigator.pop(sheetCtx),
                      trailing: isLoggedIn
                          ? Padding(
                              padding:
                                  const EdgeInsets.only(right: AppSpace.xs),
                              child: IconButton(
                                icon: Icon(
                                  isFav
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  color: isFav
                                      ? AppTheme.favoriteColor
                                      : AppTheme.textSecondaryColor,
                                ),
                                style: IconButton.styleFrom(
                                  backgroundColor: AppTheme.surfaceMuted,
                                ),
                                tooltip: isFav
                                    ? 'Rimuovi dai preferiti'
                                    : 'Aggiungi ai preferiti',
                                onPressed: () {
                                  ctx.read<CarWashFavoritesBloc>().add(
                                        ToggleCarWashFavoriteEvent(
                                          userId: authState.userId,
                                          carWash: wash,
                                        ),
                                      );
                                },
                              ),
                            )
                          : null,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                          AppSpace.page, AppSpace.xxs, AppSpace.page, 0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Azione principale: stessa apertura di Maps
                          // (con conferma) del tocco sull'indirizzo.
                          PrimaryButton(
                            label: 'Indicazioni',
                            icon: Icons.directions_rounded,
                            onPressed: () => _confirmOpenMaps(
                              wash.latitude,
                              wash.longitude,
                              resolvedAddress ?? '',
                            ),
                          ),
                          if (isAnyUnknown) ...[
                            const SizedBox(height: AppSpace.md),
                            const InfoBanner(
                              tone: Tone.warning,
                              icon: Icons.help_outline_rounded,
                              title: 'Dati non verificati',
                              message:
                                  'Le informazioni mostrate sono indicative. Aiutaci a tenerle aggiornate!',
                            ),
                          ],
                          const SizedBox(height: AppSpace.sm),
                          InfoRow(
                            icon: Icons.place_rounded,
                            iconColor: AppTheme.carWashColor,
                            label: 'Indirizzo',
                            value: addressText,
                            trailing:
                                isGeocoding ? const _SmallSpinner() : null,
                            onTap: isGeocoding
                                ? null
                                : () => _confirmOpenMaps(
                                      wash.latitude,
                                      wash.longitude,
                                      resolvedAddress ?? '',
                                    ),
                          ),
                          const Padding(
                            padding:
                                EdgeInsets.symmetric(vertical: AppSpace.xs),
                            child: Divider(),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(
                                left: AppSpace.xxs, bottom: AppSpace.xxs),
                            child: Semantics(
                              header: true,
                              child: Text('Servizi e pagamento',
                                  style: AppText.titleSmall),
                            ),
                          ),
                          _serviceRow(
                            Icons.handyman_rounded,
                            'Self-service',
                            wash.type != 'automatic',
                          ),
                          _serviceRow(
                            Icons.settings_rounded,
                            'Automatico (rulli)',
                            wash.type != 'self-only',
                          ),
                          _serviceRow(
                            Icons.air_rounded,
                            'Aspirapolvere',
                            wash.hasVacuum != false,
                          ),
                          InfoRow(
                            icon: Icons.payments_rounded,
                            iconColor: AppTheme.carWashColor,
                            label: 'Pagamento',
                            value: _paymentLabel(wash.paymentType),
                          ),
                          const SizedBox(height: AppSpace.lg),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.edit_rounded, size: 20),
                              label: Text(isAnyUnknown
                                  ? 'Verifica e segnala aggiornamento'
                                  : 'Segnala aggiornamento'),
                              onPressed: () {
                                Navigator.pop(context);
                                _showReportForm(wash);
                              },
                            ),
                          ),
                          SizedBox(
                              height: AppSpace.lg +
                                  MediaQuery.of(context).padding.bottom),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// Riga servizio del dettaglio: testo "Disponibile/Non disponibile" più
  /// icona di stato (l'informazione non è affidata al solo colore).
  Widget _serviceRow(IconData icon, String label, bool available) {
    return InfoRow(
      icon: icon,
      label: label,
      value: available ? 'Disponibile' : 'Non disponibile',
      iconColor:
          available ? AppTheme.carWashColor : AppTheme.textTertiaryColor,
      trailing: Icon(
        available
            ? Icons.check_circle_rounded
            : Icons.remove_circle_outline_rounded,
        size: 20,
        color: available ? AppTheme.successColor : AppTheme.textTertiaryColor,
      ),
    );
  }

  void _showReportForm(CarWash wash) {
    bool hasSelfService =
        wash.type == 'unknown' ? true : wash.type != 'automatic';
    bool hasAutomatic =
        wash.type == 'unknown' ? true : wash.type != 'self-only';
    bool hasVacuum = wash.hasVacuum ?? true;
    String paymentType =
        wash.paymentType == 'unknown' ? 'both' : wash.paymentType;

    Widget switchIcon(IconData icon) => Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppTheme.carWashSoft,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Icon(icon, size: 20, color: AppTheme.carWashColor),
        );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: _kSheetMaxWidth),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SheetHeader(
                  title: 'Segnala aggiornamento',
                  subtitle: wash.name,
                  onClose: () => Navigator.pop(sheetCtx),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpace.page, 0, AppSpace.page, AppSpace.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Indica cosa offre davvero questo autolavaggio.',
                        style: AppText.caption,
                      ),
                      const SizedBox(height: AppSpace.xs),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: switchIcon(Icons.handyman_rounded),
                        title: Text('Self-service', style: AppText.bodyStrong),
                        value: hasSelfService,
                        onChanged: (v) =>
                            setSheetState(() => hasSelfService = v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: switchIcon(Icons.settings_rounded),
                        title: Text('Automatico (rulli)',
                            style: AppText.bodyStrong),
                        value: hasAutomatic,
                        onChanged: (v) =>
                            setSheetState(() => hasAutomatic = v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        secondary: switchIcon(Icons.air_rounded),
                        title:
                            Text('Aspirapolvere', style: AppText.bodyStrong),
                        value: hasVacuum,
                        onChanged: (v) => setSheetState(() => hasVacuum = v),
                      ),
                      const SizedBox(height: AppSpace.sm),
                      DropdownButtonFormField<String>(
                        value: paymentType,
                        decoration: const InputDecoration(
                          labelText: 'Pagamento',
                          prefixIcon: Icon(Icons.payments_rounded),
                        ),
                        items: const [
                          DropdownMenuItem(
                              value: 'coins', child: Text('Monete')),
                          DropdownMenuItem(value: 'card', child: Text('Carta')),
                          DropdownMenuItem(
                              value: 'both', child: Text('Monete e carta')),
                        ],
                        onChanged: (v) =>
                            setSheetState(() => paymentType = v ?? paymentType),
                      ),
                      const SizedBox(height: AppSpace.lg),
                      PrimaryButton(
                        label: 'Invia segnalazione',
                        icon: Icons.send_rounded,
                        onPressed: () {
                          final computedType = hasSelfService && hasAutomatic
                              ? 'both'
                              : hasAutomatic
                                  ? 'automatic'
                                  : hasSelfService
                                      ? 'self-only'
                                      : 'both'; // entrambi OFF → default both
                          final updated = CarWash(
                            id: wash.id,
                            name: wash.name,
                            address: wash.address,
                            latitude: wash.latitude,
                            longitude: wash.longitude,
                            type: computedType,
                            hasVacuum: hasVacuum,
                            paymentType: paymentType,
                            createdAt: wash.createdAt,
                          );
                          context
                              .read<CarWashBloc>()
                              .add(UpdateCarWashEvent(updated));
                          Navigator.pop(sheetCtx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: const Text(
                                    'Aggiornamento inviato, grazie!'),
                                backgroundColor: AppTheme.secondaryColor,
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── Label helpers ─────────────────────────────────────────────────────────

  String _paymentLabel(String paymentType) {
    switch (paymentType) {
      case 'card':
        return 'Carta';
      case 'both':
        return 'Monete e carta';
      case 'unknown':
        return 'Monete e carta';
      default:
        return 'Monete';
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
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

/// Pannello bianco ancorato in basso sopra la mappa, con maniglia.
class _BottomPanel extends StatelessWidget {
  const _BottomPanel({
    required this.height,
    required this.bottomInset,
    required this.children,
  });

  final double height;
  final double bottomInset;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        boxShadow: AppShadows.sheet,
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(
                color: Theme.of(context).bottomSheetTheme.dragHandleColor ??
                    AppTheme.borderColor,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

/// Riquadro con l'icona dell'autolavaggio (al posto del logo del marchio).
class _WashIconTile extends StatelessWidget {
  const _WashIconTile({this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.carWashSoft,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(Icons.local_car_wash_rounded,
          size: size * 0.55, color: AppTheme.carWashColor),
    );
  }
}

class _SmallSpinner extends StatelessWidget {
  const _SmallSpinner({this.size = 16});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: const CircularProgressIndicator(
        strokeWidth: 2,
        color: AppTheme.carWashColor,
      ),
    );
  }
}

/// Segnaposto delle righe dei risultati di ricerca.
class _ResultsSkeleton extends StatelessWidget {
  const _ResultsSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget row() => const Padding(
          padding: EdgeInsets.symmetric(
              horizontal: AppSpace.md, vertical: AppSpace.sm),
          child: Row(
            children: [
              SkeletonBox(width: 36, height: 36, radius: AppRadius.pill),
              SizedBox(width: AppSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 160, height: 13),
                    SizedBox(height: 6),
                    SkeletonBox(width: 110, height: 10),
                  ],
                ),
              ),
            ],
          ),
        );
    return Shimmer(child: Column(children: [row(), row(), row()]));
  }
}

/// Card segnaposto con la stessa struttura di [_CarWashCard].
class _WashCardSkeleton extends StatelessWidget {
  const _WashCardSkeleton({this.elevated = false});

  final bool elevated;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: elevated ? null : Border.all(color: AppTheme.borderColor),
        boxShadow: elevated ? AppShadows.card : null,
      ),
      child: const Shimmer(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                SkeletonBox(width: 40, height: 40, radius: AppRadius.sm),
                SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(width: 150, height: 14),
                      SizedBox(height: AppSpace.xs),
                      SkeletonBox(width: 110, height: 11),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                SkeletonBox(width: 58, height: 22, radius: AppRadius.pill),
                SkeletonBox(width: 92, height: 22, radius: AppRadius.pill),
                SkeletonBox(width: 52, height: 22, radius: AppRadius.pill),
                SkeletonBox(width: 104, height: 22, radius: AppRadius.pill),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Indirizzo grigio (non sottolineato); se toccabile apre Maps come prima.
class _AddressLine extends StatelessWidget {
  const _AddressLine({required this.address, this.onTap});

  final String address;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      address,
      style: AppText.caption,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    if (onTap == null) return text;
    return Semantics(
      button: true,
      label: 'Apri in Maps: $address',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Flexible(child: text),
              const SizedBox(width: 4),
              const Icon(Icons.open_in_new_rounded,
                  size: 13, color: AppTheme.textTertiaryColor),
            ],
          ),
        ),
      ),
    );
  }
}

class _CarWashCard extends StatelessWidget {
  final CarWash wash;
  final VoidCallback onTap;
  final bool isSelected;
  final UserLocation? userLocation;
  final VoidCallback? onAddressTap;

  /// true = card del carosello (altezza fissa data dal pannello): nome su una
  /// riga e contenuto scorrevole se il testo di sistema è molto grande.
  final bool inCarousel;

  const _CarWashCard({
    required this.wash,
    required this.onTap,
    this.isSelected = false,
    this.userLocation,
    this.onAddressTap,
    this.inCarousel = false,
  });

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final favState = context.watch<CarWashFavoritesBloc>().state;
    final isLoggedIn = authState is Authenticated && !authState.isAnonymous;
    final isFav = favState.isFavorite(wash.id);

    final isUnknownType = wash.type == 'unknown';
    final hasSelf = isUnknownType || wash.type != 'automatic';
    final hasAuto = isUnknownType || wash.type != 'self-only';
    final isAnyUnknown = isUnknownType ||
        wash.hasVacuum == null ||
        wash.paymentType == 'unknown';

    final hasAddress = wash.address != null && wash.address!.isNotEmpty;
    final paymentLabel = wash.paymentType == 'card'
        ? 'Carta'
        : wash.paymentType == 'coins'
            ? 'Monete'
            : 'Monete/Carta';

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _WashIconTile(size: 40),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    wash.name,
                    style: AppText.titleSmall,
                    maxLines: inCarousel ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (hasAddress) ...[
                    const SizedBox(height: 2),
                    _AddressLine(address: wash.address!, onTap: onAddressTap),
                  ],
                ],
              ),
            ),
            if (isLoggedIn) ...[
              const SizedBox(width: AppSpace.xxs),
              IconButton(
                tooltip:
                    isFav ? 'Rimuovi dai preferiti' : 'Aggiungi ai preferiti',
                onPressed: () {
                  context.read<CarWashFavoritesBloc>().add(
                        ToggleCarWashFavoriteEvent(
                          userId: authState.userId,
                          carWash: wash,
                        ),
                      );
                },
                icon: Icon(
                  isFav
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 22,
                  color: isFav
                      ? AppTheme.favoriteColor
                      : AppTheme.textSecondaryColor,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (userLocation != null)
              AppTag(
                label: AppFormat.distance(wash.getDistanceFromCoordinates(
                    userLocation!.latitude, userLocation!.longitude)),
                icon: Icons.near_me_rounded,
                color: _kCarWashInk,
              ),
            if (hasSelf)
              const AppTag(label: 'Self-service', icon: Icons.handyman_rounded),
            if (hasAuto)
              const AppTag(label: 'Rulli', icon: Icons.settings_rounded),
            if (wash.hasVacuum != false)
              const AppTag(label: 'Aspirapolvere', icon: Icons.air_rounded),
            AppTag(label: paymentLabel, icon: Icons.payments_rounded),
            if (isAnyUnknown)
              const AppTag(
                label: 'Dati non verificati',
                icon: Icons.help_outline_rounded,
                tone: Tone.warning,
              ),
          ],
        ),
      ],
    );

    return Semantics(
      selected: isSelected,
      child: AnimatedContainer(
        duration: AppDurations.fast,
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: AppTheme.surfaceColor,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: isSelected
                ? AppTheme.carWashColor
                : (inCarousel ? AppTheme.borderColor : Colors.transparent),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: (!inCarousel || isSelected) ? AppShadows.card : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: inCarousel
                  ? SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: content,
                    )
                  : content,
            ),
          ),
        ),
      ),
    );
  }
}
