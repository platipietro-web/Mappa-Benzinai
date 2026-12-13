import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mappa_prezzi_benzina/core/services/service_locator.dart';
import 'package:mappa_prezzi_benzina/domain/entities/gas_station.dart';
import 'package:mappa_prezzi_benzina/domain/entities/price_snapshot.dart';
import 'package:mappa_prezzi_benzina/domain/entities/user_location.dart';
import 'package:mappa_prezzi_benzina/domain/repositories/repositories.dart';
import 'package:mappa_prezzi_benzina/features/vehicles/vehicle_bloc.dart';
import 'package:mappa_prezzi_benzina/features/vehicles/vehicle_repository.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/auth_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/favorites_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/location_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/map_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/station_detail_page.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';

// ─── Fake minimi ─────────────────────────────────────────────────────────────
// Implementano solo i metodi che la pagina usa davvero in questo scenario;
// qualunque altra chiamata finisce in noSuchMethod e fa fallire il test.

/// Usato da PricePredictionBloc (initState) e da VehicleBloc.
class _FakeAnalyticsRepository implements AnalyticsRepository {
  @override
  Future<void> savePriceSnapshot(
      String stationId, String fuelType, double price) async {}

  @override
  Future<List<PriceSnapshot>> getPriceSnapshots(
          String stationId, String fuelType) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// AuthBloc ascolta authStateChanges() già nel costruttore.
class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository({this.userId});

  final String? userId;

  @override
  Stream<String?> authStateChanges() =>
      userId == null ? const Stream.empty() : Stream.value(userId);

  @override
  bool isCurrentUserAnonymous() => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Richiesto da FavoritesBloc e MapBloc; la stazione del test ha già i prezzi,
/// quindi getStationDetails non viene chiamato.
class _FakeGasStationRepository implements GasStationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLocationRepository implements LocationRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeVehicleRepository implements VehicleRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ─── Dati reali di esempio ───────────────────────────────────────────────────

const station = GasStation(
  id: 'station-1',
  name: 'Eni Via Test',
  address: 'Via Test 10 - Bergamo - BG',
  latitude: 45.703246,
  longitude: 9.730959,
  phoneNumber: '+39 035 123456',
  website: 'https://example.com',
  openingHours: '24/7',
  prices: {
    'Benzina': 1.799,
    'Diesel': 1.689,
  },
);

void main() {
  late AnalyticsRepository analytics;
  late AuthBloc authBloc;
  late FavoritesBloc favoritesBloc;
  late LocationBloc locationBloc;
  late MapBloc mapBloc;
  late VehicleBloc vehicleBloc;

  void createBlocs({String? userId}) {
    authBloc = AuthBloc(_FakeAuthRepository(userId: userId));
    favoritesBloc = FavoritesBloc(_FakeGasStationRepository());
    locationBloc = LocationBloc(_FakeLocationRepository());
    mapBloc = MapBloc(_FakeGasStationRepository());
    vehicleBloc = VehicleBloc(_FakeVehicleRepository(), analytics);
    // Dipendenze lette dalla pagina tramite GetIt.
    getIt.registerSingleton<AnalyticsRepository>(analytics);
    getIt.registerSingleton<VehicleBloc>(vehicleBloc);
  }

  Future<void> pumpDetail(WidgetTester tester,
      {UserLocation? userLocation}) async {
    // Telefono piccolo: fa emergere eventuali overflow del layout.
    tester.view.physicalSize = const Size(360 * 3, 780 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: authBloc),
          BlocProvider<FavoritesBloc>.value(value: favoritesBloc),
          BlocProvider<LocationBloc>.value(value: locationBloc),
          BlocProvider<MapBloc>.value(value: mapBloc),
          BlocProvider<VehicleBloc>.value(value: vehicleBloc),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: StationDetailPage(
            station: station,
            userLocation: userLocation,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    analytics = _FakeAnalyticsRepository();
  });

  tearDown(() async {
    await getIt.reset();
    await authBloc.close();
    await favoritesBloc.close();
    await locationBloc.close();
    await mapBloc.close();
    await vehicleBloc.close();
  });

  testWidgets('shows real station data instead of mock data', (tester) async {
    createBlocs();
    await pumpDetail(tester);

    expect(find.text('Eni Via Test'), findsOneWidget);
    expect(find.text('Via Test 10 - Bergamo - BG'), findsWidgets);
    expect(find.text('+39 035 123456'), findsOneWidget);
    expect(find.text('https://example.com'), findsOneWidget);
    expect(find.text('24/7'), findsOneWidget);
    expect(find.text('1,799 €'), findsOneWidget);
    expect(find.text('1,689 €'), findsOneWidget);
    expect(find.text('Coordinate 45.703246, 9.730959'), findsOneWidget);
    expect(find.text('Indicazioni'), findsOneWidget);
    expect(find.text('Q8 SELF SERVICE'), findsNothing);
  });

  testWidgets('logged-in user keeps every action reachable', (tester) async {
    createBlocs(userId: 'user-1');
    final userLocation = UserLocation(
      latitude: 45.70,
      longitude: 9.72,
      timestamp: DateTime(2026),
    );
    await pumpDetail(tester, userLocation: userLocation);

    final km = station.getDistanceFromCoordinates(
        userLocation.latitude, userLocation.longitude);
    expect(find.text(AppFormat.distance(km)), findsOneWidget);
    expect(find.text('Indicazioni'), findsOneWidget);
    expect(find.byTooltip('Aggiungi ai preferiti'), findsOneWidget);
    expect(find.text('Registra rifornimento'), findsOneWidget);
    expect(find.text('Segnala prezzo aggiornato'), findsOneWidget);
    // Nessuna auto configurata: invito ad aggiungerla.
    expect(find.text('Configura'), findsOneWidget);
  });
}
