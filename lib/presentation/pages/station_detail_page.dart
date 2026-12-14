import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:mappa_prezzi_benzina/core/services/real_cost_calculator.dart';
import 'package:mappa_prezzi_benzina/core/services/service_locator.dart';
import 'package:mappa_prezzi_benzina/core/utils/price_level.dart';
import 'package:mappa_prezzi_benzina/domain/entities/gas_station.dart';
import 'package:mappa_prezzi_benzina/domain/entities/price_update.dart';
import 'package:mappa_prezzi_benzina/domain/entities/user_location.dart';
import 'package:mappa_prezzi_benzina/domain/repositories/repositories.dart';
import 'package:mappa_prezzi_benzina/features/vehicles/vehicle_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/auth_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/favorites_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/location_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/map_bloc.dart'
    show MapBloc, MapLoaded, MapLoading, UpdateStationPricesEvent;
import 'package:mappa_prezzi_benzina/presentation/bloc/price_prediction_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/main_screen.dart'
    show vehiclesTabIndex;
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/price_trend_widget.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/real_cost_widget.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/refueling_sheet.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/updated_at_label.dart';
import 'package:uuid/uuid.dart';

// Ordine di visualizzazione preferito
const _fuelOrder = [
  'Benzina', 'Benzina Speciale 100', 'Benzina Servita',
  'Diesel', 'Diesel+', 'Diesel Servito', 'Diesel HVO', 'HVO',
  'GPL', 'Metano', 'GNC', 'GNL', 'Idrogeno',
];

List<MapEntry<String, double>> _sortedPrices(Map<String, double> prices) {
  final entries = prices.entries.toList();
  entries.sort((a, b) {
    final ia = _fuelOrder.indexWhere(
        (k) => a.key.toLowerCase().contains(k.toLowerCase()));
    final ib = _fuelOrder.indexWhere(
        (k) => b.key.toLowerCase().contains(k.toLowerCase()));
    final ra = ia == -1 ? 999 : ia;
    final rb = ib == -1 ? 999 : ib;
    return ra.compareTo(rb);
  });
  return entries;
}

/// Larghezza massima dei contenuti su schermi larghi (web/desktop).
const double _maxContentWidth = 640;

class StationDetailPage extends StatefulWidget {
  final GasStation? station;
  final UserLocation? userLocation;

  const StationDetailPage({
    Key? key,
    required this.station,
    this.userLocation,
  }) : super(key: key);

  @override
  State<StationDetailPage> createState() => _StationDetailPageState();
}

class _StationDetailPageState extends State<StationDetailPage> {
  late Future<GasStation?> _stationDetailsFuture;
  late final PricePredictionBloc _predictionBloc;

  @override
  void initState() {
    super.initState();
    _predictionBloc = PricePredictionBloc(getIt<AnalyticsRepository>());

    final station = widget.station;
    if (station != null &&
        station.prices.isEmpty &&
        !station.id.startsWith('osm-')) {
      _stationDetailsFuture = getIt<GasStationRepository>()
          .getStationDetails(station.id)
          .then((details) {
            final s = details ?? station;
            _dispatchPrediction(s);
            return s;
          })
          .catchError((_) {
            _dispatchPrediction(station);
            return station;
          });
    } else {
      _stationDetailsFuture = Future.value(station);
      if (station != null && station.prices.isNotEmpty) {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _dispatchPrediction(station));
      }
    }
  }

  void _dispatchPrediction(GasStation? station) {
    if (station == null ||
        station.prices.isEmpty ||
        station.id.startsWith('osm-')) {
      return;
    }
    final fuelType =
        getIt<VehicleBloc>().state.defaultVehicle?.fuelType ?? 'Benzina';
    final price =
        station.prices[fuelType] ?? station.prices.values.first;
    _predictionBloc.add(LoadPredictionEvent(
      stationId: station.id,
      fuelType: fuelType,
      currentPrice: price,
    ));
  }

  @override
  void dispose() {
    _predictionBloc.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = context.watch<AuthBloc>().state;
    final authenticated = authState is Authenticated ? authState : null;
    final favState = context.watch<FavoritesBloc>().state;
    final isLoggedIn = authenticated != null && !authenticated.isAnonymous;
    final stationId = widget.station?.id ?? '';
    final isFav = favState.isFavorite(stationId);

    // Preferito: stessa azione che prima stava nella AppBar, ora nella riga
    // azioni dell'intestazione.
    VoidCallback? onToggleFavorite;
    if (authenticated != null && isLoggedIn && stationId.isNotEmpty) {
      onToggleFavorite = () {
        final station = widget.station;
        if (station == null) return;
        if (isFav) {
          context.read<FavoritesBloc>().add(RemoveFavoriteEvent(
                userId: authenticated.userId,
                stationId: station.id,
              ));
        } else {
          context.read<FavoritesBloc>().add(AddFavoriteEvent(
                userId: authenticated.userId,
                station: station,
              ));
        }
      };
    }

    return BlocProvider.value(
      value: _predictionBloc,
      child: Scaffold(
        backgroundColor: AppTheme.backgroundColor,
        appBar: AppBar(
          title: Text('Distributore', style: AppText.titleSmall),
        ),
        body: FutureBuilder<GasStation?>(
          future: _stationDetailsFuture,
          builder: (context, snapshot) {
            final station = snapshot.data ?? widget.station;

            if (station == null) {
              return EmptyState(
                icon: Icons.local_gas_station_rounded,
                title: 'Distributore non disponibile',
                message: 'Torna indietro e scegline un altro dalla mappa.',
                primaryLabel: 'Torna indietro',
                onPrimary: () => Navigator.of(context).maybePop(),
              );
            }

            if (snapshot.connectionState == ConnectionState.waiting &&
                station.prices.isEmpty) {
              return const _DetailSkeleton();
            }

            // Usa il GPS reale se disponibile, altrimenti il centro mappa
            // passato dal widget.
            final locState = context.read<LocationBloc>().state;
            final userLocation = locState is LocationLoaded
                ? locState.location
                : widget.userLocation;

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.page, AppSpace.xs, AppSpace.page, AppSpace.xxl),
              child: Center(
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(maxWidth: _maxContentWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(
                        station,
                        userLocation,
                        isFav: isFav,
                        onToggleFavorite: onToggleFavorite,
                      ),
                      const SizedBox(height: AppSpace.md),
                      _prices(context, station, userLocation,
                          isLoggedIn: isLoggedIn),
                      const SizedBox(height: AppSpace.md),
                      _details(station),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // ─── Segnalazione prezzo ──────────────────────────────────────────────────

  void _showPriceReportSheet(
      BuildContext context, GasStation station, String userId) {
    final sorted = _sortedPrices(station.prices);
    String selectedFuel = sorted.first.key;
    final priceCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final currentPrice = station.prices[selectedFuel]!;
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: AppSpace.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SheetHeader(
                      title: 'Segnala prezzo aggiornato',
                      subtitle:
                          'Accettato solo entro ±0,20 € dal prezzo attuale.',
                      onClose: () => Navigator.pop(sheetCtx),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.page),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: AppSpace.xs),
                          DropdownButtonFormField<String>(
                            value: selectedFuel,
                            style: AppText.body,
                            decoration: const InputDecoration(
                              labelText: 'Tipo carburante',
                              prefixIcon: Icon(
                                  Icons.local_gas_station_rounded,
                                  size: 20),
                            ),
                            items: sorted
                                .map((e) => DropdownMenuItem(
                                      value: e.key,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          FuelDot(fuel: e.key, size: 10),
                                          const SizedBox(width: AppSpace.xs),
                                          Text(e.key),
                                        ],
                                      ),
                                    ))
                                .toList(),
                            onChanged: (v) => setSheetState(
                                () => selectedFuel = v ?? selectedFuel),
                          ),
                          const SizedBox(height: AppSpace.sm),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceMuted,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.md),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text('Prezzo attuale',
                                      style: AppText.caption),
                                ),
                                Text(
                                  AppFormat.euroPerLiter(currentPrice),
                                  style: AppText.price,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpace.md),
                          TextField(
                            controller: priceCtrl,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true),
                            style: AppText.body,
                            decoration: const InputDecoration(
                              labelText: 'Nuovo prezzo (€/L)',
                              hintText: 'Es. 1,899',
                              suffixText: '€/L',
                              prefixIcon:
                                  Icon(Icons.edit_rounded, size: 20),
                            ),
                          ),
                          const SizedBox(height: AppSpace.lg),
                          PrimaryButton(
                            label: 'Invia segnalazione',
                            icon: Icons.send_rounded,
                            onPressed: () {
                              final raw = priceCtrl.text
                                  .trim()
                                  .replaceAll(',', '.');
                              final newPrice = double.tryParse(raw);
                              if (newPrice == null || newPrice <= 0) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content:
                                          Text('Inserisci un prezzo valido')),
                                );
                                return;
                              }
                              if ((newPrice - currentPrice).abs() > 0.20) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Il prezzo deve essere entro ±0,20 € '
                                      'dal valore attuale '
                                      '(${AppFormat.euroPerLiter(currentPrice)})',
                                    ),
                                    backgroundColor: AppTheme.errorColor,
                                  ),
                                );
                                return;
                              }
                              final update = PriceUpdate(
                                id: const Uuid().v4(),
                                stationId: station.id,
                                userId: userId,
                                fuelType: selectedFuel,
                                price: newPrice,
                                timestamp: DateTime.now(),
                              );
                              final submission =
                                  getIt<GasStationRepository>()
                                      .submitPriceUpdate(update,
                                          stationName: station.name);
                              Navigator.pop(sheetCtx);
                              submission.then((_) {
                                if (!context.mounted) return;
                                context.read<MapBloc>().add(
                                      UpdateStationPricesEvent(
                                        stationId: station.id,
                                        fuelType: selectedFuel,
                                        price: newPrice,
                                      ),
                                    );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content:
                                        Text('Prezzo aggiornato, grazie!'),
                                    backgroundColor: AppTheme.secondaryColor,
                                  ),
                                );
                              }).catchError((_) {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                        'Invio non riuscito, riprova più tardi'),
                                    backgroundColor: AppTheme.errorColor,
                                  ),
                                );
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ─── Intestazione ─────────────────────────────────────────────────────────

  Widget _header(
    GasStation station,
    UserLocation? userLocation, {
    required bool isFav,
    VoidCallback? onToggleFavorite,
  }) {
    final hasBrand = station.brand != null && station.brand!.isNotEmpty;
    final isOsm = station.id.startsWith('osm-');
    final distanceKm = userLocation != null
        ? station.getDistanceFromCoordinates(
            userLocation.latitude, userLocation.longitude)
        : null;

    final tags = <Widget>[
      if (hasBrand)
        AppTag(label: station.brand!, tone: Tone.primary)
      else if (isOsm)
        const AppTag(
          label: 'OpenStreetMap',
          tone: Tone.warning,
          icon: Icons.public_rounded,
        ),
      if (distanceKm != null)
        Semantics(
          label: 'A ${AppFormat.distance(distanceKm)} dalla tua posizione',
          excludeSemantics: true,
          child: AppTag(
            label: AppFormat.distance(distanceKm),
            icon: Icons.near_me_rounded,
          ),
        ),
    ];

    return AppCard(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BrandLogo(brand: station.brand, size: 56),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(station.name, style: AppText.headline),
                    ),
                    if (tags.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.xs),
                      Wrap(spacing: 6, runSpacing: 6, children: tags),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.place_rounded,
                    size: 18, color: AppTheme.textTertiaryColor),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  station.address.isNotEmpty
                      ? station.address
                      : 'Indirizzo non disponibile',
                  style: AppText.body
                      .copyWith(color: AppTheme.textSecondaryColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.lg),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _openMaps(
                      station.latitude, station.longitude, station.address),
                  icon: const Icon(Icons.directions_rounded, size: 22),
                  label: const Text('Indicazioni'),
                ),
              ),
              if (onToggleFavorite != null) ...[
                const SizedBox(width: AppSpace.sm),
                _FavoriteButton(
                  isFavorite: isFav,
                  onPressed: onToggleFavorite,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ─── Prezzi ────────────────────────────────────────────────────────────────

  Widget _prices(
    BuildContext context,
    GasStation station,
    UserLocation? userLoc, {
    required bool isLoggedIn,
  }) {
    final vehicle = context.watch<VehicleBloc>().state.defaultVehicle;

    // Prezzo medio zona per il carburante preferito
    final mapState = context.read<MapBloc>().state;
    final nearbyStations = mapState is MapLoaded
        ? mapState.stations
        : mapState is MapLoading
            ? mapState.stations
            : <GasStation>[];
    final fuelType = vehicle?.fuelType ?? 'Benzina';
    final areaAvgPrice = RealCostCalculator.areaAverage(nearbyStations
        .where((s) => s.id != station.id && s.prices.containsKey(fuelType))
        .map((s) => s.prices[fuelType]!));

    final fuelPrice = station.prices[fuelType];
    final distanceKm = userLoc != null
        ? station.getDistanceFromCoordinates(
            userLoc.latitude, userLoc.longitude)
        : 0.0;

    // Livello (conveniente/media/caro) noto solo per il carburante di cui la
    // pagina conosce già la media zona; gli altri prezzi restano neutri.
    final fuelLevel = classifyPriceLevel(fuelPrice, areaAvgPrice);
    final sorted = _sortedPrices(station.prices);
    final isOsm = station.id.startsWith('osm-');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.lg, AppSpace.lg, AppSpace.lg, AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'Prezzi',
                subtitle:
                    station.prices.isEmpty ? null : 'Prezzo al litro',
                padding: const EdgeInsets.only(bottom: AppSpace.xs),
              ),
              if (station.prices.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.xs),
                  child: _noPricesBox(station),
                )
              else
                for (var i = 0; i < sorted.length; i++) ...[
                  if (i > 0) const Divider(),
                  _PriceRow(
                    fuel: sorted[i].key,
                    price: sorted[i].value,
                    level: sorted[i].key == fuelType ? fuelLevel : null,
                  ),
                ],
              if (station.lastUpdated != null) ...[
                const SizedBox(height: AppSpace.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: UpdatedAtLabel(lastUpdated: station.lastUpdated!),
                ),
              ],

              // Registra rifornimento (prima era il pulsante flottante):
              // stesse condizioni, solo utenti registrati e prezzi noti.
              if (isLoggedIn && station.prices.isNotEmpty) ...[
                const SizedBox(height: AppSpace.md),
                OutlinedButton.icon(
                  onPressed: () => showRefuelingSheet(context, station: station),
                  icon: const Icon(Icons.local_gas_station_rounded, size: 20),
                  label: const Text('Registra rifornimento'),
                ),
              ],

              // Segnala prezzo (solo utenti registrati, solo se ci sono
              // prezzi noti)
              if (station.prices.isNotEmpty && !isOsm)
                BlocBuilder<AuthBloc, AuthState>(
                  builder: (context, authState) {
                    final isLoggedIn = authState is Authenticated &&
                        !authState.isAnonymous;
                    if (!isLoggedIn) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: AppSpace.xxs),
                      child: TextButton.icon(
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        label: const Text('Segnala prezzo aggiornato'),
                        onPressed: () => _showPriceReportSheet(
                            context, station, authState.userId),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),

        // Costo reale personalizzato
        Builder(builder: (context) {
          final authState = context.read<AuthBloc>().state;
          final isLoggedIn =
              authState is Authenticated && !authState.isAnonymous;

          if (vehicle != null &&
              fuelPrice != null &&
              distanceKm > 0 &&
              areaAvgPrice > 0) {
            return RealCostWidget(
              distanceKm: distanceKm,
              fuelPrice: fuelPrice,
              areaAvgPrice: areaAvgPrice,
              consumption: vehicle.declaredConsumptionL100km ?? 10.0,
              tankSize: vehicle.tankSizeLiters ?? 50.0,
              vehicleLabel: vehicle.name,
              fuelType: fuelType,
            );
          }

          if (isLoggedIn && vehicle == null && distanceKm > 0) {
            return _noVehiclePrompt(context);
          }

          return const SizedBox.shrink();
        }),

        // Trend previsione prezzi
        if (!isOsm && station.prices.isNotEmpty) const PriceTrendWidget(),
      ],
    );
  }

  Widget _noPricesBox(GasStation station) {
    final isOsm = station.id.startsWith('osm-');
    if (isOsm) {
      return const InfoBanner(
        tone: Tone.warning,
        icon: Icons.info_outline_rounded,
        title: 'Dati da OpenStreetMap — prezzi non disponibili',
        message:
            'Per i prezzi aggiornati contatta direttamente il distributore.',
      );
    }
    return const InfoBanner(
      tone: Tone.warning,
      icon: Icons.info_outline_rounded,
      message: 'Prezzi non disponibili per questo distributore.',
    );
  }

  // ─── Informazioni ─────────────────────────────────────────────────────────

  Widget _details(GasStation station) {
    final hasPhone = station.phoneNumber?.trim().isNotEmpty ?? false;
    final hasWebsite = station.website?.trim().isNotEmpty ?? false;
    final hasType =
        station.openingHours != null && station.openingHours!.isNotEmpty;
    final coordinates = '${station.latitude.toStringAsFixed(6)}, '
        '${station.longitude.toStringAsFixed(6)}';

    return AppCard(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.lg, AppSpace.lg, AppSpace.lg, AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionHeader(
            title: 'Informazioni',
            padding: EdgeInsets.only(bottom: AppSpace.xxs),
          ),
          if (hasType)
            InfoRow(
              icon: Icons.local_gas_station_rounded,
              label: 'Tipo impianto',
              value: station.openingHours!,
            ),
          if (hasPhone)
            InfoRow(
              icon: Icons.phone_rounded,
              label: 'Telefono',
              value: station.phoneNumber!,
            ),
          if (hasWebsite)
            InfoRow(
              icon: Icons.language_rounded,
              label: 'Sito web',
              value: station.website!,
            ),
          if (!hasPhone && !hasWebsite)
            Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.xxs, vertical: AppSpace.xs),
              child: Text('Telefono e sito non disponibili.',
                  style: AppText.caption),
            ),
          const SizedBox(height: AppSpace.xs),
          const Divider(),
          const SizedBox(height: AppSpace.sm),
          // Coordinate: utili di rado, restano in fondo e in piccolo.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.xxs),
            child: Row(
              children: [
                const Icon(Icons.my_location_rounded,
                    size: 14, color: AppTheme.textTertiaryColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Coordinate $coordinates',
                    style: AppText.labelSmall.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textTertiaryColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Widget helpers ────────────────────────────────────────────────────────

  Future<void> _openMaps(double lat, double lon, String address) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apri in Maps'),
        content: Text(
          address.isNotEmpty ? address : 'Vuoi aprire la posizione in Google Maps?',
        ),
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
    if (confirmed != true) return;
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

  Widget _noVehiclePrompt(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: AppSpace.md),
      padding: const EdgeInsets.fromLTRB(
          AppSpace.md, AppSpace.md, AppSpace.xs, AppSpace.xs),
      decoration: BoxDecoration(
        color: AppTheme.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.surfaceColor,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: const Icon(Icons.directions_car_rounded,
                size: 20, color: AppTheme.primaryColor),
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: AppSpace.xs),
                  child: Text(
                    'Aggiungi la tua auto nella sezione Auto per vedere il costo reale del rifornimento',
                    style: AppText.caption
                        .copyWith(color: AppTheme.textPrimaryColor),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      getIt<ValueNotifier<int>>(instanceName: 'mainTabIndex')
                          .value = vehiclesTabIndex;
                      Navigator.of(context).popUntil((r) => r.isFirst);
                    },
                    child: const Text('Configura'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Componenti privati ──────────────────────────────────────────────────────

/// Riga prezzo: pallino carburante, nome e prezzo grande. Il prezzo è
/// colorato solo se il livello è noto (e affiancato da un'etichetta, così
/// l'informazione non passa solo dal colore).
class _PriceRow extends StatelessWidget {
  const _PriceRow({required this.fuel, required this.price, this.level});

  final String fuel;
  final double price;
  final PriceLevel? level;

  Color get _priceColor {
    switch (level) {
      case null:
        return AppTheme.textPrimaryColor;
      // L'ambra dei pin è troppo chiara per un testo: uso il tono di avviso.
      case PriceLevel.average:
        return AppTheme.warningColor;
      case PriceLevel.cheap:
      case PriceLevel.expensive:
        return AppTheme.priceLevelColor(level);
    }
  }

  Tone get _levelTone {
    switch (level) {
      case PriceLevel.cheap:
        return Tone.success;
      case PriceLevel.average:
        return Tone.warning;
      case PriceLevel.expensive:
      case null:
        return Tone.error;
    }
  }

  @override
  Widget build(BuildContext context) {
    final levelLabel = level != null ? AppTheme.priceLevelLabel(level!) : null;
    return Semantics(
      label: '$fuel, ${AppFormat.euroPerLiter(price)} al litro'
          '${levelLabel != null ? ', $levelLabel' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      FuelDot(fuel: fuel, size: 10),
                      const SizedBox(width: AppSpace.sm),
                      Flexible(child: Text(fuel, style: AppText.bodyStrong)),
                    ],
                  ),
                  if (levelLabel != null)
                    Padding(
                      // Allineata al nome, oltre il pallino (10 + 12).
                      padding: const EdgeInsets.only(
                          left: 22, top: AppSpace.xxs),
                      child: AppTag(label: levelLabel, tone: _levelTone),
                    ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.sm),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: AppFormat.price(price)),
                const TextSpan(
                  text: ' €',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ]),
              style: AppText.priceLarge.copyWith(color: _priceColor),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pulsante preferito accanto a "Indicazioni", stessa altezza (52).
class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.isFavorite, required this.onPressed});

  final bool isFavorite;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: isFavorite ? 'Rimuovi dai preferiti' : 'Aggiungi ai preferiti',
      onPressed: onPressed,
      style: IconButton.styleFrom(
        minimumSize: const Size(52, 52),
        backgroundColor: isFavorite
            ? AppTheme.favoriteColor.withValues(alpha: 0.1)
            : AppTheme.surfaceMuted,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      icon: AnimatedSwitcher(
        duration: AppDurations.fast,
        child: Icon(
          isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          key: ValueKey(isFavorite),
          color: isFavorite
              ? AppTheme.favoriteColor
              : AppTheme.textPrimaryColor,
        ),
      ),
    );
  }
}

/// Segnaposto durante il caricamento dei dettagli del distributore.
class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Caricamento del distributore',
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.page, AppSpace.xs, AppSpace.page, AppSpace.xxl),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpace.lg),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceColor,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    boxShadow: AppShadows.card,
                  ),
                  child: const Shimmer(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            SkeletonBox(width: 56, height: 56, radius: 16),
                            SizedBox(width: AppSpace.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SkeletonBox(width: 180, height: 20),
                                  SizedBox(height: 10),
                                  SkeletonBox(
                                      width: 80,
                                      height: 18,
                                      radius: AppRadius.pill),
                                ],
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: AppSpace.md),
                        SkeletonBox(height: 14),
                        SizedBox(height: AppSpace.lg),
                        SkeletonBox(height: 52, radius: AppRadius.md),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                const SkeletonCard(height: 200),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
