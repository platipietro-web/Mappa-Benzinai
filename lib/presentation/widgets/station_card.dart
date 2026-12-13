import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:mappa_prezzi_benzina/domain/entities/gas_station.dart';
import 'package:mappa_prezzi_benzina/domain/entities/user_location.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/auth_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/bloc/favorites_bloc.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/updated_at_label.dart';
import 'package:url_launcher/url_launcher.dart';

/// Card compatta di un distributore (carosello della mappa, liste desktop,
/// Preferiti).
///
/// Composizione:
///  1. logo del marchio + nome (max 2 righe) + indirizzo (tocco → "Apri in
///     Maps") + cuore preferito (solo utenti registrati);
///  2. prezzi in pillole orizzontali scorrevoli;
///  3. distanza, valutazione e data di aggiornamento.
///
/// Ingombro: con larghezza 296 px e testo a scala 1.0 il caso peggiore (nome
/// su 2 righe, prezzi, riga finale completa) è alto circa 185 px; quando la
/// card riceve un'altezza fissa (carosello) la scala del testo viene limitata
/// a [_maxTextScaleInFixedHeight] così da restare entro 204 px.
class StationCard extends StatelessWidget {
  final GasStation station;
  final VoidCallback onTap;
  final bool isSelected;
  final UserLocation? userLocation;

  const StationCard({
    Key? key,
    required this.station,
    required this.onTap,
    this.isSelected = false,
    this.userLocation,
  }) : super(key: key);

  /// Scala massima del testo quando la card ha un'altezza vincolata.
  static const double _maxTextScaleInFixedHeight = 1.15;

  /// Margine orizzontale interno della card.
  static const double _hPad = 14;

  /// Sfondo leggermente tinto di blu per la card selezionata.
  static final Color _selectedTint = Color.alphaBlend(
    AppTheme.primaryColor.withValues(alpha: 0.05),
    AppTheme.surfaceColor,
  );

  @override
  Widget build(BuildContext context) {
    // context.select → questa card si ricostruisce SOLO quando cambia
    // il suo specifico valore, non ad ogni cambio di auth o preferiti.
    final isLoggedIn = context.select<AuthBloc, bool>((b) =>
        b.state is Authenticated &&
        !(b.state as Authenticated).isAnonymous);
    final isFav = context.select<FavoritesBloc, bool>(
        (b) => b.state.isFavorite(station.id));
    final authState = context.read<AuthBloc>().state;

    final distanceKm = userLocation != null
        ? station.getDistanceFromCoordinates(
            userLocation!.latitude,
            userLocation!.longitude,
          )
        : null;
    final hasFooter = distanceKm != null ||
        station.averageRating != null ||
        station.lastUpdated != null;

    final card = AppCard(
      onTap: onTap,
      selected: isSelected,
      color: isSelected ? _selectedTint : null,
      // Il margine orizzontale è applicato riga per riga: così i prezzi
      // scorrono fino al bordo della card invece di tagliarsi a metà.
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        // Se la card riceve più altezza del necessario (carosello), la riga
        // finale resta ancorata in basso.
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Logo + nome + indirizzo + cuore ─────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: _hPad),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BrandLogo(brand: station.brand, size: 40),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            station.name,
                            style: AppText.titleSmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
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
                      // Spostato verso l'angolo: l'area di tocco resta
                      // 48x48 ma l'icona si allinea al bordo della card.
                      Transform.translate(
                        offset: const Offset(10, -4),
                        child: _FavoriteButton(
                          isFavorite: isFav,
                          onPressed: () =>
                              _toggleFavorite(context, authState, isFav),
                        ),
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // ── Prezzi ──────────────────────────────────────────────────
              if (station.prices.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _hPad),
                  child: Text('Prezzi non disponibili', style: AppText.caption),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: _hPad),
                  child: Row(
                    children: [
                      for (final (i, entry) in station.prices.entries.indexed) ...[
                        if (i > 0) const SizedBox(width: AppSpace.xs),
                        // La card non conosce la media della zona: prezzo
                        // in colore testo, carburante riconoscibile dal
                        // pallino.
                        PricePill(fuel: entry.key, price: entry.value),
                      ],
                    ],
                  ),
                ),
            ],
          ),

          // ── Distanza, valutazione, aggiornamento ─────────────────────────
          if (hasFooter)
            Padding(
              padding: const EdgeInsets.fromLTRB(_hPad, 10, _hPad, 0),
              child: Row(
                children: [
                  if (distanceKm != null) ...[
                    Semantics(
                      label: 'A ${AppFormat.distance(distanceKm)} da te',
                      excludeSemantics: true,
                      child: AppTag(
                        icon: Icons.near_me_rounded,
                        label: AppFormat.distance(distanceKm),
                        tone: Tone.primary,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (station.averageRating != null) ...[
                    _RatingTag(rating: station.averageRating!),
                    const SizedBox(width: 6),
                  ],
                  if (station.lastUpdated != null)
                    Flexible(
                      child: UpdatedAtLabel(
                        lastUpdated: station.lastUpdated!,
                        dense: true,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );

    // Con altezza vincolata (carosello) limitiamo la crescita del testo per
    // non sforare; nelle liste verticali la card cresce liberamente.
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedHeight) return card;
        return MediaQuery.withClampedTextScaling(
          maxScaleFactor: _maxTextScaleInFixedHeight,
          child: card,
        );
      },
    );
  }

  void _toggleFavorite(
      BuildContext context, AuthState authState, bool isFav) {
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

// ─── Apri in Maps ────────────────────────────────────────────────────────────

/// Chiede conferma e apre le indicazioni verso [station] in Google Maps.
/// Condiviso da StationCard e dalla card della lista desktop.
Future<void> confirmOpenStationInMaps(
    BuildContext context, GasStation station) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Apri in Maps'),
      content: Text(station.address.isNotEmpty
          ? station.address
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
  if (confirmed != true) return;
  final uri = Uri.parse(
    'https://www.google.com/maps/dir/?api=1&destination='
    '${station.latitude},${station.longitude}',
  );
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossibile aprire Maps')),
      );
    }
  }
}

// ─── Indirizzo toccabile ─────────────────────────────────────────────────────

/// Indirizzo grigio su una riga con icona "indicazioni": al tocco apre il
/// dialog "Apri in Maps".
class StationAddressLink extends StatelessWidget {
  const StationAddressLink({super.key, required this.address, required this.onTap});

  final String address;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  address,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.directions_rounded,
                size: 16,
                color: AppTheme.primaryColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Cuore preferito ─────────────────────────────────────────────────────────

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.isFavorite, required this.onPressed});

  final bool isFavorite;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: isFavorite ? 'Rimuovi dai preferiti' : 'Aggiungi ai preferiti',
      onPressed: onPressed,
      icon: AnimatedSwitcher(
        duration: AppDurations.fast,
        transitionBuilder: (child, animation) =>
            ScaleTransition(scale: animation, child: child),
        child: Icon(
          isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          key: ValueKey<bool>(isFavorite),
          size: 22,
          color: isFavorite
              ? AppTheme.favoriteColor
              : AppTheme.textSecondaryColor,
        ),
      ),
    );
  }
}

// ─── Valutazione ─────────────────────────────────────────────────────────────

/// Stesse misure di [AppTag], ma con stella dorata e numero scuro (un
/// [AppTag] ambra si confonderebbe con l'avviso "prezzo non aggiornato").
class _RatingTag extends StatelessWidget {
  const _RatingTag({required this.rating});

  final double rating;

  @override
  Widget build(BuildContext context) {
    final value = AppFormat.decimal(rating);
    return Semantics(
      label: 'Valutazione media $value',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.surfaceMuted,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star_rounded,
                size: 14, color: AppTheme.accentColor),
            const SizedBox(width: 3),
            Text(
              value,
              style: AppText.labelSmall.copyWith(
                color: AppTheme.textPrimaryColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
