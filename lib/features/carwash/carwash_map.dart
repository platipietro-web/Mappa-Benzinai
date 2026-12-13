import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:mappa_prezzi_benzina/core/constants/app_constants.dart';
import 'package:mappa_prezzi_benzina/domain/entities/car_wash.dart';
import 'package:mappa_prezzi_benzina/domain/entities/user_location.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/current_location_marker.dart';

class CarWashMap extends StatelessWidget {
  final MapController mapController;
  final List<CarWash> washes;
  final CarWash? selectedWash;
  final UserLocation? userLocation;
  final bool isAddMode;
  final void Function(CarWash) onMarkerTap;
  final void Function(LatLng)? onMapTap;

  /// Altezza della parte bassa della mappa coperta da un pannello sovrapposto
  /// (es. il pannello con il carosello): l'attribuzione OSM viene spostata
  /// sopra di essa così resta sempre visibile. Solo presentazione.
  final double attributionBottomPadding;

  const CarWashMap({
    Key? key,
    required this.mapController,
    required this.washes,
    required this.onMarkerTap,
    this.selectedWash,
    this.userLocation,
    this.isAddMode = false,
    this.onMapTap,
    this.attributionBottomPadding = 0,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    // Il pin selezionato viene disegnato per ultimo, così resta sopra agli
    // altri. Stessi autolavaggi, stesse coordinate: cambia solo l'ordine.
    final selectedId = selectedWash?.id;
    final ordered = [
      ...washes.where((w) => w.id != selectedId),
      ...washes.where((w) => w.id == selectedId),
    ];

    return ClipRect(
      child: FlutterMap(
        mapController: mapController,
        options: MapOptions(
          initialCenter: userLocation != null
              ? LatLng(userLocation!.latitude, userLocation!.longitude)
              : const LatLng(
                  AppConstants.defaultLatitude, AppConstants.defaultLongitude),
          initialZoom: userLocation != null ? 13 : AppConstants.defaultZoom,
          maxZoom: 18,
          minZoom: 5,
          onTap: isAddMode && onMapTap != null
              ? (_, latLng) => onMapTap!(latLng)
              : null,
        ),
        children: [
          TileLayer(
            urlTemplate: AppConstants.tileUrlTemplate,
            evictErrorTileStrategy: EvictErrorTileStrategy.dispose,
            userAgentPackageName: 'it.mappabenzinai.app',
          ),
          // In basso a sinistra: l'angolo in basso a destra è riservato al
          // pulsante flottante "La mia posizione".
          Padding(
            padding: EdgeInsets.only(bottom: attributionBottomPadding),
            child: RichAttributionWidget(
              alignment: AttributionAlignment.bottomLeft,
              attributions: [
                TextSourceAttribution(AppConstants.tileAttribution),
              ],
            ),
          ),
          if (userLocation != null)
            MarkerLayer(markers: [_userMarker(userLocation!)]),
          MarkerLayer(
            markers: ordered.map(_washMarker).toList(),
          ),
        ],
      ),
    );
  }

  Marker _userMarker(UserLocation loc) => Marker(
        point: LatLng(loc.latitude, loc.longitude),
        width: 28,
        height: 28,
        child: const CurrentLocationMarker(),
      );

  Marker _washMarker(CarWash wash) {
    final isSelected = selectedWash?.id == wash.id;
    // Ancoraggio invariato (centro del marker sulle coordinate). Il riquadro
    // è almeno 44×44 per un tocco comodo; da selezionato include l'alone.
    final box = isSelected ? 56.0 : 44.0;
    return Marker(
      point: LatLng(wash.latitude, wash.longitude),
      width: box,
      height: box,
      child: GestureDetector(
        onTap: () => onMarkerTap(wash),
        behavior: HitTestBehavior.opaque,
        child: Semantics(
          button: true,
          selected: isSelected,
          label: 'Autolavaggio ${wash.name}',
          child: Center(child: _CarWashPin(selected: isSelected)),
        ),
      ),
    );
  }
}

/// Pin dell'autolavaggio: cerchio verde acqua con icona bianca e ombra
/// morbida. Da selezionato è più grande, con un alone colorato attorno.
class _CarWashPin extends StatelessWidget {
  const _CarWashPin({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final size = selected ? 44.0 : 34.0;
    return AnimatedContainer(
      duration: AppDurations.medium,
      curve: Curves.easeOutCubic,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.carWashColor,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: selected ? 3 : 2.5),
        boxShadow: [
          // Alone pieno attorno al pin selezionato (riempie il riquadro 56).
          BoxShadow(
            color: AppTheme.carWashColor
                .withValues(alpha: selected ? 0.28 : 0.0),
            spreadRadius: selected ? 6 : 0,
          ),
          BoxShadow(
            color: AppTheme.ink.withValues(alpha: selected ? 0.30 : 0.22),
            blurRadius: selected ? 12 : 8,
            offset: Offset(0, selected ? 4 : 3),
          ),
        ],
      ),
      child: Icon(
        Icons.local_car_wash_rounded,
        color: Colors.white,
        size: selected ? 22 : 18,
      ),
    );
  }
}
