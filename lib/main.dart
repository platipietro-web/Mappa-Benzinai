import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mappa_prezzi_benzina/core/services/service_locator.dart';
import 'package:mappa_prezzi_benzina/domain/entities/gas_station.dart';
import 'package:mappa_prezzi_benzina/domain/entities/user_location.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/auth_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/dashboard_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/favorites_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/location_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/map_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/user_profile_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/auth_page.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/dashboard_page.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/main_screen.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/map_page.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/station_detail_page.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/favorites_page.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/profile_page.dart';
import 'package:mappa_prezzi_benzina/features/carwash/carwash_bloc.dart';
import 'package:mappa_prezzi_benzina/features/carwash/carwash_favorites_bloc.dart';
import 'package:mappa_prezzi_benzina/features/vehicles/vehicle_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/legal_page.dart';
import 'package:mappa_prezzi_benzina/core/platform/web_safe_area.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Licenza del font incluso nell'app (visibile nella pagina licenze).
  LicenseRegistry.addLicense(() async* {
    final ofl = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['Plus Jakarta Sans'], ofl);
  });
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  setupServiceLocator();

  // Le tile OSM annullate per cambio viewport generano ClientException con
  // "abortTrigger": è comportamento normale, non un errore reale....
  FlutterError.onError = (FlutterErrorDetails details) {
    final msg = details.exception.toString();
    if (msg.contains('abortTrigger') || msg.contains('XMLHttpRequest error')) {
      return;
    }
    FlutterError.presentError(details);
  };

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>(create: (_) => getIt<AuthBloc>()),
        BlocProvider<FavoritesBloc>(create: (_) => getIt<FavoritesBloc>()),
        BlocProvider<LocationBloc>(create: (_) => getIt<LocationBloc>()),
        BlocProvider<MapBloc>(create: (_) => getIt<MapBloc>()),
        BlocProvider<UserProfileBloc>(create: (_) => getIt<UserProfileBloc>()),
        BlocProvider<DashboardBloc>(create: (_) => getIt<DashboardBloc>()),
        BlocProvider<CarWashBloc>(create: (_) => getIt<CarWashBloc>()),
        BlocProvider<CarWashFavoritesBloc>(
            create: (_) => getIt<CarWashFavoritesBloc>()),
        BlocProvider<VehicleBloc>(create: (_) => getIt<VehicleBloc>()),
      ],
      child: MaterialApp(
        title: 'Prezzi Benzina',
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.light,
        // Sul web passa all'app le aree sicure di iPhone (Dynamic Island,
        // barra home): senza, Flutter web le considera sempre zero.
        builder: (context, child) =>
            WebSafeArea(child: child ?? const SizedBox.shrink()),
        home: BlocListener<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is Authenticated && !state.isAnonymous) {
              context
                  .read<FavoritesBloc>()
                  .add(LoadFavoritesEvent(state.userId));
              context
                  .read<CarWashFavoritesBloc>()
                  .add(LoadCarWashFavoritesEvent(state.userId));
              context
                  .read<UserProfileBloc>()
                  .add(LoadUserProfileEvent(state.userId));
              context
                  .read<DashboardBloc>()
                  .add(LoadDashboardEvent(state.userId));
              context
                  .read<VehicleBloc>()
                  .add(LoadVehiclesEvent(state.userId));
            } else if (state is Unauthenticated) {
              context.read<FavoritesBloc>().add(const ClearFavoritesEvent());
              context
                  .read<CarWashFavoritesBloc>()
                  .add(const ClearCarWashFavoritesEvent());
              context
                  .read<UserProfileBloc>()
                  .add(const ClearUserProfileEvent());
              context.read<DashboardBloc>().add(const ClearDashboardEvent());
              context.read<VehicleBloc>().add(const ClearVehiclesEvent());
            }
          },
          child: BlocBuilder<AuthBloc, AuthState>(
            builder: (context, state) {
              if (state is Authenticated) return const MainScreen();
              if (state is Unauthenticated) return AuthPage(initialSignUp: state.signUpMode);
              return const AuthPage();
            },
          ),
        ),
        routes: {
          '/auth': (context) => const AuthPage(),
          '/map': (context) => const MapPage(),
          '/profile': (context) => const ProfilePage(),
          '/favorites': (context) => const FavoritesPage(),
          '/dashboard': (context) => const DashboardPage(),
          '/legal': (context) => const LegalPage(),
          '/station-detail': (context) {
            final arguments = ModalRoute.of(context)?.settings.arguments;
            final station = arguments is Map<String, Object?>
                ? arguments['station'] as GasStation?
                : arguments as GasStation?;
            final userLocation = arguments is Map<String, Object?>
                ? arguments['userLocation'] as UserLocation?
                : null;
            return StationDetailPage(
              station: station,
              userLocation: userLocation,
            );
          },
        },
      ),
    );
  }
}
