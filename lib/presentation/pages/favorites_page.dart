import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:mappa_prezzi_benzina/core/constants/app_constants.dart';
import 'package:mappa_prezzi_benzina/core/utils/price_level.dart';
import 'package:mappa_prezzi_benzina/domain/entities/gas_station.dart';
import 'package:mappa_prezzi_benzina/domain/entities/saved_station.dart';
import 'package:mappa_prezzi_benzina/domain/entities/user_location.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/auth_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/favorites_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/location_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/current_location_marker.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/station_card.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/station_pin.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';

const _kDesktopBreakpoint = 768.0;
const _kCardSpacing = 12.0;

/// Altezza del pannello con la lista su mobile (senza inset di sistema).
const _kMobilePanelHeight = 266.0;

/// Carosello mobile: stesse misure della mappa principale (card 296 px,
/// spaziatura 12, margine iniziale 16).
const _kCarouselCardWidth = 296.0;
const _kCarouselSpacing = 12.0;
const _kCarouselLeadingPadding = 16.0;
const _kCarouselItemWidth = _kCarouselCardWidth + _kCarouselSpacing;

/// Larghezza della colonna lista su desktop.
const _kDesktopListWidth = 400.0;

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({Key? key}) : super(key: key);

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  final MapController _mapController = MapController();
  final ScrollController _listScrollController = ScrollController();
  final ScrollController _mobileScrollController = ScrollController();
  final Map<String, GlobalKey> _stationKeys = {};
  GasStation? _selectedStation;

  @override
  void dispose() {
    _mapController.dispose();
    _listScrollController.dispose();
    _mobileScrollController.dispose();
    super.dispose();
  }

  GasStation _toStation(SavedStation s) => GasStation(
        id: s.id,
        name: s.name,
        address: s.address,
        latitude: s.latitude,
        longitude: s.longitude,
        prices: s.prices,
        brand: s.brand,
      );

  void _onMarkerTap(GasStation station, List<GasStation> stations) {
    setState(() => _selectedStation = station);
    try {
      _mapController.move(
        LatLng(station.latitude, station.longitude),
        _mapController.camera.zoom,
      );
    } catch (_) {}
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToStation(station.id, stations);
    });
  }

  void _onCardTap(
      BuildContext context, GasStation station, UserLocation? userLoc) {
    setState(() => _selectedStation = station);
    try {
      _mapController.move(LatLng(station.latitude, station.longitude), 15.0);
    } catch (_) {}
    Navigator.pushNamed(
      context,
      '/station-detail',
      arguments: {'station': station, 'userLocation': userLoc},
    );
  }

  void _scrollToStation(String stationId, List<GasStation> stations) {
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
      final index = stations.indexWhere((s) => s.id == stationId);
      if (index < 0) return;
      // Offset = index * passo: la card si ferma allo stesso margine
      // sinistro della prima.
      final target = (index * _kCarouselItemWidth).clamp(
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

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final isLoggedIn = authState is Authenticated && !authState.isAnonymous;

    if (!isLoggedIn) return const _GuestFavoritesView();

    final locState = context.watch<LocationBloc>().state;
    final userLocation = locState is LocationLoaded ? locState.location : null;

    return BlocBuilder<FavoritesBloc, FavoritesState>(
      builder: (context, favState) {
        final stations = favState.stations.map(_toStation).toList();
        final isDesktop =
            MediaQuery.of(context).size.width >= _kDesktopBreakpoint;

        final Widget content;
        if (favState.isLoading) {
          content = _buildLoading(isDesktop);
        } else if (stations.isEmpty) {
          content = _buildEmptyList();
        } else if (isDesktop) {
          content = _buildDesktopLayout(context, stations, userLocation);
        } else {
          content = _buildMobileLayout(context, stations, userLocation);
        }

        return Scaffold(
          backgroundColor: AppTheme.backgroundColor,
          body: SafeArea(
            top: true,
            bottom: false,
            child: Column(
              children: [
                _buildAppBar(stations),
                Expanded(child: content),
              ],
            ),
          ),
        );
      },
    );
  }

  // ─── Intestazione ──────────────────────────────────────────────────────────

  Widget _buildAppBar(List<GasStation> stations) {
    final canPop = Navigator.of(context).canPop();
    final count = stations.length;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        canPop ? AppSpace.xs : AppSpace.page,
        AppSpace.sm,
        AppSpace.page,
        AppSpace.sm,
      ),
      child: Row(
        children: [
          if (canPop) ...[
            IconButton(
              tooltip: 'Indietro',
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => Navigator.pop(context),
            ),
            const SizedBox(width: AppSpace.xxs),
          ],
          Expanded(
            child: Semantics(
              header: true,
              child: Text('Preferiti', style: AppText.headline),
            ),
          ),
          if (count > 0)
            Semantics(
              label: count == 1
                  ? '1 stazione preferita'
                  : '$count stazioni preferite',
              excludeSemantics: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.sm, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.favoriteColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.favorite_rounded,
                        size: 16, color: AppTheme.favoriteColor),
                    const SizedBox(width: 6),
                    Text(
                      '$count',
                      style: AppText.numeric.copyWith(
                        fontSize: 14,
                        color: AppTheme.favoriteColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ─── Desktop ───────────────────────────────────────────────────────────────

  Widget _buildDesktopLayout(BuildContext context, List<GasStation> stations,
      UserLocation? userLocation) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Lista verticale sinistra
        SizedBox(
          width: _kDesktopListWidth,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.page, 0, AppSpace.md, AppSpace.sm),
                child: _ListHint(count: stations.length),
              ),
              Expanded(
                child: ListView(
                  controller: _listScrollController,
                  padding: const EdgeInsets.fromLTRB(
                      AppSpace.page, AppSpace.xxs, AppSpace.md, AppSpace.page),
                  children: stations.map((station) {
                    final isSelected = _selectedStation?.id == station.id;
                    final key = _stationKeys.putIfAbsent(
                        station.id, () => GlobalKey());
                    return Padding(
                      key: key,
                      padding: const EdgeInsets.only(bottom: _kCardSpacing),
                      child: StationCard(
                        station: station,
                        userLocation: userLocation,
                        isSelected: isSelected,
                        onTap: () =>
                            _onCardTap(context, station, userLocation),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),

        // Mappa destra, in una card arrotondata
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.xs, 0, AppSpace.page, AppSpace.page),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                boxShadow: AppShadows.card,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: Stack(
                  children: [
                    Positioned.fill(child: _buildMap(stations, userLocation)),
                    const Positioned(
                      top: AppSpace.sm,
                      left: AppSpace.sm,
                      child: PriceLevelLegend(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ─── Mobile ────────────────────────────────────────────────────────────────

  Widget _buildMobileLayout(BuildContext context, List<GasStation> stations,
      UserLocation? userLocation) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final bottomSheetHeight = _kMobilePanelHeight + bottomInset;

    return Stack(
      children: [
        // La mappa prosegue sotto gli angoli arrotondati del pannello.
        Positioned.fill(
          bottom: bottomSheetHeight - AppRadius.xl,
          child: _buildMap(
            stations,
            userLocation,
            bottomOverlap: AppRadius.xl,
          ),
        ),
        const Positioned(
          top: AppSpace.sm,
          left: 0,
          right: 0,
          child: Center(child: PriceLevelLegend(dense: true)),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _buildMobileBottomList(
              context, stations, userLocation, bottomInset),
        ),
      ],
    );
  }

  // ─── Mappa ─────────────────────────────────────────────────────────────────

  /// [bottomOverlap]: parte della mappa coperta dal pannello (mobile), da
  /// lasciare libera per pin e attribuzione.
  Widget _buildMap(List<GasStation> stations, UserLocation? userLocation,
      {double bottomOverlap = 0}) {
    // Con almeno un preferito, la camera si posiziona/adatta per contenere
    // tutte le stazioni salvate (non solo la prima), così si "arriva" già
    // sui benzinai preferiti invece che sulla posizione dell'utente.
    final cameraFit = stations.isNotEmpty
        ? CameraFit.coordinates(
            coordinates: stations
                .map((s) => LatLng(s.latitude, s.longitude))
                .toList(),
            // Margine extra in alto per la legenda flottante e in basso
            // per la parte coperta dal pannello.
            padding: EdgeInsets.fromLTRB(60, 60 + 32, 60, 60 + bottomOverlap),
            maxZoom: 15,
          )
        : null;
    final initialCenter = stations.isNotEmpty
        ? LatLng(stations.first.latitude, stations.first.longitude)
        : userLocation != null
            ? LatLng(userLocation.latitude, userLocation.longitude)
            : const LatLng(
                AppConstants.defaultLatitude, AppConstants.defaultLongitude);

    return ClipRect(
      child: FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: initialCenter,
          initialZoom: stations.isNotEmpty ? 12 : AppConstants.defaultZoom,
          initialCameraFit: cameraFit,
          maxZoom: 18,
          minZoom: 5,
        ),
        children: [
          TileLayer(
            urlTemplate: AppConstants.tileUrlTemplate,
            evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
            userAgentPackageName: 'it.mappabenzinai.app',
          ),
          // Il padding tiene l'attribuzione visibile sopra il pannello.
          Padding(
            padding: EdgeInsets.only(bottom: bottomOverlap),
            child: RichAttributionWidget(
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
            markers: _buildStationMarkers(stations),
          ),
        ],
      ),
    );
  }

  /// Prezzo rappresentativo di una stazione: media di tutti i carburanti
  /// disponibili (qui non c'è un filtro per tipo come nella mappa
  /// principale).
  double _representativePrice(GasStation station) {
    if (station.prices.isEmpty) return double.infinity;
    final values = station.prices.values;
    return values.reduce((a, b) => a + b) / values.length;
  }

  /// Colora ogni pin in base al prezzo rispetto alla media dei soli
  /// preferiti: verde = più conveniente, giallo = in linea, rosso = più caro.
  List<Marker> _buildStationMarkers(List<GasStation> stations) {
    final areaAverage =
        averageOfFinite(stations.map(_representativePrice));

    return stations.map((station) {
      final isSelected = _selectedStation?.id == station.id;
      final priceLevel = classifyPriceLevel(
          _representativePrice(station), areaAverage);
      final pin = StationPin(
        brand: station.brand,
        selected: isSelected,
        size: isSelected ? 68 : 46,
        priceColor: _priceLevelColor(priceLevel),
      );
      return Marker(
        point: LatLng(station.latitude, station.longitude),
        width: pin.boxSize,
        height: pin.boxSize,
        alignment: pin.markerAlignment,
        child: GestureDetector(
          onTap: () => _onMarkerTap(station, stations),
          child: pin,
        ),
      );
    }).toList();
  }

  /// Stessi colori della legenda (token del tema); null → pin neutro.
  Color? _priceLevelColor(PriceLevel? level) =>
      level == null ? null : AppTheme.priceLevelColor(level);

  // ─── Lista mobile (orizzontale) ────────────────────────────────────────────

  Widget _buildMobileBottomList(BuildContext context, List<GasStation> stations,
      UserLocation? userLocation, double bottomInset) {
    return Container(
      height: _kMobilePanelHeight + bottomInset,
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
            padding: const EdgeInsets.fromLTRB(
                AppSpace.page, AppSpace.md, AppSpace.page, AppSpace.xxs),
            child: _ListHint(count: stations.length, horizontal: true),
          ),
          Expanded(
            // Il passo degli elementi (_kCarouselItemWidth) è lo stesso usato
            // in _scrollToStation.
            child: ListView.builder(
              controller: _mobileScrollController,
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.fromLTRB(_kCarouselLeadingPadding, AppSpace.xs,
                  _kCarouselLeadingPadding - _kCarouselSpacing, 14 + bottomInset),
              itemCount: stations.length,
              itemBuilder: (context, index) {
                final station = stations[index];
                final isSelected = _selectedStation?.id == station.id;
                return SizedBox(
                  width: _kCarouselItemWidth,
                  child: Padding(
                    padding: const EdgeInsets.only(right: _kCarouselSpacing),
                    child: StationCard(
                      station: station,
                      userLocation: userLocation,
                      isSelected: isSelected,
                      onTap: () => _onCardTap(context, station, userLocation),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ─── Caricamento ───────────────────────────────────────────────────────────

  Widget _buildLoading(bool isDesktop) {
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isDesktop ? _kDesktopListWidth : double.infinity,
        ),
        child: ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
              AppSpace.page, AppSpace.xxs, AppSpace.page, AppSpace.page),
          itemCount: 3,
          separatorBuilder: (_, __) => const SizedBox(height: _kCardSpacing),
          itemBuilder: (_, __) => const SkeletonCard(),
        ),
      ),
    );
  }

  // ─── Empty state ───────────────────────────────────────────────────────────

  Widget _buildEmptyList() {
    return const EmptyState(
      icon: Icons.favorite_border_rounded,
      color: AppTheme.favoriteColor,
      title: 'Nessun preferito ancora',
      message: 'Tocca il cuore su un distributore per aggiungerlo: '
          'lo ritroverai qui, a portata di tap.',
    );
  }
}

// ─── Riga di aiuto sopra la lista ────────────────────────────────────────────

class _ListHint extends StatelessWidget {
  const _ListHint({required this.count, this.horizontal = false});

  final int count;

  /// true = carosello orizzontale (mobile): suggerisce anche di scorrere.
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.touch_app_rounded,
            size: 16, color: AppTheme.textTertiaryColor),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Tocca una stazione per i dettagli',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption,
          ),
        ),
        if (horizontal && count > 1) ...[
          const SizedBox(width: AppSpace.xs),
          Text(
            'Scorri',
            style: AppText.labelSmall.copyWith(
              color: AppTheme.textTertiaryColor,
            ),
          ),
          const Icon(Icons.chevron_right_rounded,
              size: 16, color: AppTheme.textTertiaryColor),
        ],
      ],
    );
  }
}

// ─── Schermata invito per utenti non registrati ────────────────────────────

class _GuestFavoritesView extends StatelessWidget {
  const _GuestFavoritesView();

  static const _benefits = [
    (Icons.favorite_rounded, 'Salva le stazioni con i prezzi migliori'),
    (Icons.bolt_rounded, 'Raggiungi i tuoi preferiti con un tocco'),
    (Icons.price_change_rounded, 'Tieni d\'occhio i prezzi nel tempo'),
    (Icons.directions_car_rounded, 'Calcola il costo reale per il tuo veicolo'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundColor,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Preferiti'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.xl, AppSpace.md, AppSpace.xl, AppSpace.xxl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Badge illustrativo (stesso stile di EmptyState)
                  Center(
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppTheme.favoriteColor.withValues(alpha: 0.16),
                            AppTheme.favoriteColor.withValues(alpha: 0.06),
                          ],
                        ),
                      ),
                      child: const Icon(Icons.favorite_rounded,
                          size: 44, color: AppTheme.favoriteColor),
                    ),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  Text(
                    'Salva le tue stazioni preferite',
                    textAlign: TextAlign.center,
                    style: AppText.headline,
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    'Crea un account gratuito e accedi ai tuoi benzinai preferiti con un tap, ovunque tu sia.',
                    textAlign: TextAlign.center,
                    style: AppText.caption.copyWith(fontSize: 14.5),
                  ),
                  const SizedBox(height: AppSpace.xl),

                  // Vantaggi
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.md, vertical: AppSpace.sm),
                    child: Column(
                      children: _benefits
                          .map((b) => Padding(
                                padding: const EdgeInsets.symmetric(
                                    vertical: AppSpace.xs),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: AppTheme.primarySoft,
                                        borderRadius: BorderRadius.circular(
                                            AppRadius.sm),
                                      ),
                                      child: Icon(b.$1,
                                          size: 20,
                                          color: AppTheme.primaryColor),
                                    ),
                                    const SizedBox(width: AppSpace.sm),
                                    Expanded(
                                      child: Text(b.$2,
                                          style: AppText.bodyStrong),
                                    ),
                                  ],
                                ),
                              ))
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: AppSpace.xl),

                  PrimaryButton(
                    label: 'Crea account gratuito',
                    onPressed: () => context
                        .read<AuthBloc>()
                        .add(const SignOutEvent(signUpMode: true)),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  OutlinedButton(
                    onPressed: () =>
                        context.read<AuthBloc>().add(const SignOutEvent()),
                    child: const Text('Hai già un account? Accedi'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
