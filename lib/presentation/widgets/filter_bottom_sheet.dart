import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mappa_prezzi_benzina/core/constants/app_constants.dart';
import 'package:mappa_prezzi_benzina/presentation/theme/app_theme.dart';
import 'package:mappa_prezzi_benzina/presentation/widgets/ui/app_ui.dart';

/// Foglio "Filtri" della mappa.
///
/// Le scelte restano locali finché l'utente non tocca "Mostra risultati":
/// solo allora viene chiamato [onApply] e il foglio si chiude. "Annulla" e la
/// X chiudono senza applicare nulla.
///
/// Il foglio disegna da sé la propria superficie bianca: va aperto con
/// `showModalBottomSheet(isScrollControlled: true, ...)`; la maniglia di
/// trascinamento arriva dal tema (`bottomSheetTheme.showDragHandle`).
class FilterBottomSheet extends StatefulWidget {
  final List<String> selectedFuelTypes;
  final List<String> selectedBrands;
  final String sortBy;
  final double radiusKm;
  final String cityQuery;
  final Function(List<String>, List<String>, String, double, String) onApply;

  const FilterBottomSheet({
    Key? key,
    required this.selectedFuelTypes,
    required this.selectedBrands,
    required this.sortBy,
    required this.radiusKm,
    required this.cityQuery,
    required this.onApply,
  }) : super(key: key);

  @override
  State<FilterBottomSheet> createState() => _FilterBottomSheetState();
}

class _FilterBottomSheetState extends State<FilterBottomSheet> {
  late List<String> _selectedFuelTypes;
  late List<String> _selectedBrands;
  late String _sortBy;
  late double _radiusKm;
  late TextEditingController _cityController;

  static const List<double> _radiusOptions = [5, 10, 25, 50, 100];

  /// Larghezza massima dei contenuti su schermi larghi.
  static const double _maxContentWidth = 560;

  /// Sotto questa altezza intestazione e barra azioni non restano fisse.
  /// (Intestazione + barra ≈ 145 px: sopra la soglia restano almeno ~75 px
  /// di contenuto scorrevole, abbastanza per il campo città.)
  static const double _minHeightForFixedBar = 220;

  // Tutti i tipi carburante selezionabili (il colore del pallino arriva da
  // AppTheme.fuelColor tramite FuelDot).
  static const List<String> _fuelTypes = [
    'Benzina',
    'Benzina Speciale 100',
    'Diesel',
    'Diesel+',
    'Diesel HVO',
    'GPL',
    'Metano',
    'GNC',
    'GNL',
    'Idrogeno',
  ];

  // Opzioni di ordinamento: valore (invariato) + testi e icona.
  static const List<_SortOption> _sortOptions = [
    _SortOption('price', 'Prezzo', 'Prima i più economici', Icons.euro_rounded),
    _SortOption(
        'distance', 'Distanza', 'Prima i più vicini', Icons.near_me_rounded),
    _SortOption(
        'rating', 'Valutazione', 'Prima i più votati', Icons.star_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _selectedFuelTypes = List.from(widget.selectedFuelTypes);
    _selectedBrands = List.from(widget.selectedBrands);
    _sortBy = widget.sortBy;
    _radiusKm = widget.radiusKm;
    _cityController = TextEditingController(text: widget.cityQuery);
  }

  @override
  void dispose() {
    _cityController.dispose();
    super.dispose();
  }

  void _apply() {
    widget.onApply(
      _selectedFuelTypes,
      _selectedBrands,
      _sortBy,
      _radiusKm,
      _cityController.text,
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboard = mq.viewInsets.bottom;
    // Dentro il foglio modale il padding superiore di sistema è già stato
    // rimosso: lo rileggiamo dalla view per non finire sotto la status bar.
    final systemTop = MediaQueryData.fromView(View.of(context)).padding.top;
    final available = mq.size.height -
        systemTop -
        keyboard -
        kMinInteractiveDimension - // maniglia del tema
        AppSpace.md;
    final maxHeight =
        math.max(160.0, math.min(available, mq.size.height * 0.9));

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppTheme.surfaceColor,
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxContentWidth),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final header = Padding(
                    padding: const EdgeInsets.only(top: AppSpace.xxs),
                    child: SheetHeader(
                      title: 'Filtri',
                      subtitle: 'Scegli cosa vedere sulla mappa',
                      onClose: () => Navigator.pop(context),
                    ),
                  );
                  final sections = Padding(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpace.page, AppSpace.xs, AppSpace.page, AppSpace.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildFuelSection(),
                        const SizedBox(height: AppSpace.xl),
                        _buildSortSection(),
                        const SizedBox(height: AppSpace.xl),
                        _buildRadiusSection(),
                        const SizedBox(height: AppSpace.xl),
                        _buildCitySection(),
                        const SizedBox(height: AppSpace.xl),
                        _buildBrandSection(),
                      ],
                    ),
                  );

                  // Spazio molto ridotto (telefono in orizzontale con la
                  // tastiera aperta): intestazione e barra non starebbero
                  // fisse, quindi scorre tutto il foglio.
                  if (constraints.maxHeight < _minHeightForFixedBar) {
                    return SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [header, sections, _buildActionBar()],
                      ),
                    );
                  }

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      Flexible(child: SingleChildScrollView(child: sections)),
                      _buildActionBar(),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Tipo carburante ────────────────────────────────────────────────────────

  Widget _buildFuelSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Carburante',
          subtitle: 'Vedi i distributori che lo vendono',
          actionLabel: _selectedFuelTypes.isNotEmpty
              ? 'Deseleziona tutto'
              : 'Seleziona tutto',
          onAction: _selectedFuelTypes.isNotEmpty
              ? () => setState(() => _selectedFuelTypes.clear())
              : () => setState(() {
                    _selectedFuelTypes = List.of(_fuelTypes);
                  }),
        ),
        Wrap(
          spacing: AppSpace.xs,
          // Le chip hanno già un'area di tocco di 48 px.
          runSpacing: 0,
          children: _fuelTypes.map((fuel) {
            final isSelected = _selectedFuelTypes.contains(fuel);
            return _FuelFilterChip(
              fuel: fuel,
              isSelected: isSelected,
              onTap: () => setState(() {
                if (isSelected) {
                  _selectedFuelTypes.remove(fuel);
                } else {
                  _selectedFuelTypes.add(fuel);
                }
              }),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ── Ordina per ─────────────────────────────────────────────────────────────

  Widget _buildSortSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'Ordina per'),
        for (final option in _sortOptions) ...[
          if (option != _sortOptions.first)
            const SizedBox(height: AppSpace.xs),
          _SortTile(
            option: option,
            selected: _sortBy == option.value,
            onTap: () => setState(() => _sortBy = option.value),
          ),
        ],
      ],
    );
  }

  // ── Raggio ─────────────────────────────────────────────────────────────────

  Widget _buildRadiusSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(
          title: 'Raggio di ricerca',
          subtitle: 'Distanza massima dal centro della mappa',
        ),
        _RadiusSelector(
          options: _radiusOptions,
          value: _radiusKm,
          onChanged: (km) => setState(() => _radiusKm = km),
        ),
      ],
    );
  }

  // ── Città ──────────────────────────────────────────────────────────────────

  Widget _buildCitySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(
          title: 'Città',
          subtitle: 'Solo i distributori con questa città nell\'indirizzo',
        ),
        TextField(
          controller: _cityController,
          style: AppText.body,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            hintText: 'Es. Milano, Roma…',
            prefixIcon: const Icon(Icons.location_city_rounded, size: 20),
            suffixIcon: _cityController.text.isNotEmpty
                ? IconButton(
                    tooltip: 'Cancella',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => setState(() => _cityController.clear()),
                  )
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }

  // ── Marchi ─────────────────────────────────────────────────────────────────

  Widget _buildBrandSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Marchi',
          subtitle: 'Se non ne scegli nessuno li vedi tutti',
          // "Tutti" azzera la scelta: serve solo se qualcosa è selezionato.
          actionLabel: _selectedBrands.isNotEmpty ? 'Tutti' : null,
          onAction: _selectedBrands.isNotEmpty
              ? () => setState(() => _selectedBrands.clear())
              : null,
        ),
        Wrap(
          spacing: AppSpace.xs,
          runSpacing: 0,
          children: AppConstants.gasStationBrands.map((brand) {
            final isSelected = _selectedBrands.contains(brand);
            return FilterChip(
              label: Text(brand),
              selected: isSelected,
              labelStyle: _chipLabelStyle,
              onSelected: (selected) => setState(() {
                if (selected) {
                  _selectedBrands.add(brand);
                } else {
                  _selectedBrands.remove(brand);
                }
              }),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ── Barra azioni fissa ─────────────────────────────────────────────────────

  Widget _buildActionBar() {
    const buttonPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 14);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppTheme.surfaceColor,
        border: Border(top: BorderSide(color: AppTheme.dividerColor)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.page, AppSpace.sm, AppSpace.page, AppSpace.sm),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(padding: buttonPadding),
                  child: const Text(
                    'Annulla',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Expanded(
                flex: 3,
                child: FilledButton(
                  onPressed: _apply,
                  style: FilledButton.styleFrom(padding: buttonPadding),
                  child: const Text(
                    'Mostra risultati',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Etichetta delle chip: blu scuro quando selezionata.
final TextStyle _chipLabelStyle = AppText.label.copyWith(
  color: WidgetStateColor.resolveWith((states) =>
      states.contains(WidgetState.selected)
          ? AppTheme.primaryDark
          : AppTheme.textPrimaryColor),
);

// ── Chip carburante ──────────────────────────────────────────────────────────

/// FilterChip del tema con il pallino colore del carburante; da selezionata
/// il pallino diventa un segno di spunta (stato leggibile anche senza colore).
class _FuelFilterChip extends StatelessWidget {
  final String fuel;
  final bool isSelected;
  final VoidCallback onTap;

  const _FuelFilterChip({
    required this.fuel,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.fuelColor(fuel);
    return FilterChip(
      selected: isSelected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      labelStyle: _chipLabelStyle,
      // L'avatar riceve dalla chip un riquadro quadrato alto quanto
      // l'etichetta: pallino e spunta si adattano a quello.
      avatar: AnimatedSwitcher(
        duration: AppDurations.fast,
        transitionBuilder: (child, animation) =>
            ScaleTransition(scale: animation, child: child),
        child: isSelected
            ? Container(
                key: const ValueKey('on'),
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: const FittedBox(
                  child: Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(Icons.check_rounded,
                        size: 12, color: AppTheme.surfaceColor),
                  ),
                ),
              )
            : Center(
                key: const ValueKey('off'),
                child: FuelDot(fuel: fuel, size: 10),
              ),
      ),
      label: Text(fuel),
    );
  }
}

// ── Ordinamento ──────────────────────────────────────────────────────────────

class _SortOption {
  final String value;
  final String title;
  final String caption;
  final IconData icon;
  const _SortOption(this.value, this.title, this.caption, this.icon);
}

/// Opzione di ordinamento come riga selezionabile con indicatore radio.
class _SortTile extends StatelessWidget {
  const _SortTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final _SortOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.md);
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: selected ? AppTheme.primarySoft : AppTheme.surfaceColor,
            borderRadius: radius,
            border: Border.all(
              color: selected ? AppTheme.primaryColor : AppTheme.borderColor,
              width: 1.5,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: AppDurations.fast,
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: selected
                            ? AppTheme.surfaceColor
                            : AppTheme.surfaceMuted,
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                      ),
                      child: Icon(
                        option.icon,
                        size: 20,
                        color: selected
                            ? AppTheme.primaryColor
                            : AppTheme.textSecondaryColor,
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            option.title,
                            style: AppText.bodyStrong.copyWith(
                              color: selected
                                  ? AppTheme.primaryDark
                                  : AppTheme.textPrimaryColor,
                            ),
                          ),
                          Text(
                            option.caption,
                            style: AppText.caption.copyWith(fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpace.xs),
                    _RadioDot(selected: selected),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: AppDurations.fast,
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppTheme.surfaceColor,
        border: Border.all(
          color: selected ? AppTheme.primaryColor : AppTheme.textTertiaryColor,
          width: 2,
        ),
      ),
      child: AnimatedScale(
        duration: AppDurations.fast,
        scale: selected ? 1 : 0,
        child: Container(
          width: 10,
          height: 10,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppTheme.primaryColor,
          ),
        ),
      ),
    );
  }
}

// ── Raggio ───────────────────────────────────────────────────────────────────

/// Selettore a segmenti (stile segmented control) su una sola riga: tutte le
/// opzioni restano visibili anche su telefoni stretti.
class _RadiusSelector extends StatelessWidget {
  const _RadiusSelector({
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<double> options;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.xxs),
      decoration: BoxDecoration(
        color: AppTheme.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          for (final km in options)
            Expanded(
              child: _RadiusSegment(
                label: '${km.toInt()} km',
                selected: value == km,
                onTap: () => onChanged(km),
              ),
            ),
        ],
      ),
    );
  }
}

class _RadiusSegment extends StatelessWidget {
  const _RadiusSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.xs + 2);
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        child: AnimatedContainer(
          duration: AppDurations.fast,
          curve: Curves.easeOut,
          height: 44,
          decoration: BoxDecoration(
            color: selected ? AppTheme.surfaceColor : Colors.transparent,
            borderRadius: radius,
            boxShadow: selected ? AppShadows.card : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: AppText.label.copyWith(
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                        color: selected
                            ? AppTheme.primaryDark
                            : AppTheme.textSecondaryColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
