import 'package:flutter/material.dart';
import 'package:mappa_prezzi_benzina/core/services/service_locator.dart';
import 'package:mappa_prezzi_benzina/features/carwash/carwash_screen.dart';
import 'package:mappa_prezzi_benzina/features/vehicles/vehicles_screen.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/favorites_page.dart';
import 'package:mappa_prezzi_benzina/presentation/pages/map_page.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';

// Sempre 4 tab fissi: 0=Carburante, 1=Preferiti, 2=Autolavaggio, 3=Auto.
// FavoritesPage gestisce internamente il caso utente non loggato.
const int vehiclesTabIndex = 3;

class MainScreen extends StatefulWidget {
  const MainScreen({Key? key}) : super(key: key);

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _index = 0;
  late final ValueNotifier<int> _tabNotifier;

  static const _pages = [
    MapPage(),
    FavoritesPage(),
    CarWashScreen(),
    VehiclesScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _tabNotifier = getIt<ValueNotifier<int>>(instanceName: 'mainTabIndex');
    _tabNotifier.addListener(_onExternalTabChange);
  }

  @override
  void dispose() {
    _tabNotifier.removeListener(_onExternalTabChange);
    super.dispose();
  }

  void _onExternalTabChange() {
    if (mounted && _tabNotifier.value != _index) {
      setState(() => _index = _tabNotifier.value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: _pages,
      ),
      // Colori, altezza e stile etichette arrivano da navigationBarTheme.
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppTheme.surfaceColor,
          border: Border(top: BorderSide(color: AppTheme.dividerColor)),
        ),
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) {
            setState(() => _index = i);
            // Tiene allineato il notifier condiviso: senza, un salto esterno
            // al tab già memorizzato (es. "Le tue auto" dal profilo) non
            // scatterebbe perché il valore non cambia.
            _tabNotifier.value = i;
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.local_gas_station_outlined),
              selectedIcon: Icon(Icons.local_gas_station_rounded),
              label: 'Carburante',
            ),
            NavigationDestination(
              icon: Icon(Icons.favorite_border_rounded),
              selectedIcon: Icon(Icons.favorite_rounded),
              label: 'Preferiti',
            ),
            NavigationDestination(
              icon: Icon(Icons.local_car_wash_outlined),
              selectedIcon: Icon(Icons.local_car_wash_rounded),
              label: 'Autolavaggio',
            ),
            NavigationDestination(
              icon: Icon(Icons.directions_car_outlined),
              selectedIcon: Icon(Icons.directions_car_filled_rounded),
              label: 'Auto',
            ),
          ],
        ),
      ),
    );
  }
}
