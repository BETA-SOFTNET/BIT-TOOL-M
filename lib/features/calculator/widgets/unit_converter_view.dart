import 'dart:math' as math;
import 'package:flutter/material.dart';

enum ConverterKind {
  length,
  weight,
  temperature,
  energy,
  area,
  speed,
  time,
  power,
  data,
  pressure,
  angle,
  volume,
}

class _UnitDef {
  final String label;
  final String badge;
  final double factorToBase;

  const _UnitDef({
    required this.label,
    required this.badge,
    required this.factorToBase,
  });
}

/// Unified Unit Converter View supporting all 12 converter categories:
/// Length, Weight & Mass, Temperature, Energy, Area, Speed, Time, Power,
/// Data, Pressure, Angle, and Volume.
class UnitConverterView extends StatefulWidget {
  final ConverterKind kind;
  final ValueChanged<double> onUseInStandard;
  final VoidCallback? onClose;

  const UnitConverterView({
    super.key,
    required this.kind,
    required this.onUseInStandard,
    this.onClose,
  });

  /// Returns the display title for a converter category.
  static String titleFor(ConverterKind kind) {
    switch (kind) {
      case ConverterKind.length:
        return 'Length Converter';
      case ConverterKind.weight:
        return 'Weight & Mass Converter';
      case ConverterKind.temperature:
        return 'Temperature Converter';
      case ConverterKind.energy:
        return 'Energy Converter';
      case ConverterKind.area:
        return 'Area Converter';
      case ConverterKind.speed:
        return 'Speed Converter';
      case ConverterKind.time:
        return 'Time Converter';
      case ConverterKind.power:
        return 'Power Converter';
      case ConverterKind.data:
        return 'Data Converter';
      case ConverterKind.pressure:
        return 'Pressure Converter';
      case ConverterKind.angle:
        return 'Angle Converter';
      case ConverterKind.volume:
        return 'Volume Converter';
    }
  }

  /// Pure conversion function useful for UI and unit tests.
  static double convert({
    required ConverterKind kind,
    required double value,
    required String fromUnit,
    required String toUnit,
  }) {
    if (kind == ConverterKind.temperature) {
      final celsius = switch (fromUnit) {
        'Fahrenheit (°F)' => (value - 32.0) * 5.0 / 9.0,
        'Kelvin (K)' => value - 273.15,
        _ => value,
      };
      return switch (toUnit) {
        'Fahrenheit (°F)' => celsius * 9.0 / 5.0 + 32.0,
        'Kelvin (K)' => celsius + 273.15,
        _ => celsius,
      };
    }

    final list = _unitsByKind[kind]!;
    final from = list.firstWhere(
      (u) => u.label == fromUnit,
      orElse: () => list.first,
    );
    final to = list.firstWhere(
      (u) => u.label == toUnit,
      orElse: () => list.first,
    );
    final baseValue = value * from.factorToBase;
    return baseValue / to.factorToBase;
  }

  /// Formats a numeric conversion result cleanly while avoiding ugly floating-point noise.
  static String formatValue(double value) {
    if (!value.isFinite) return '0';
    if (value == 0) return '0';

    final abs = value.abs();
    if (abs >= 1e12 || (abs > 0 && abs < 1e-6)) {
      return value
          .toStringAsExponential(4)
          .replaceFirst(RegExp(r'\.?0+(?=e)'), '');
    }

    // Match clean 4-decimal display (e.g. 1 deg = 0.0175 rad, 1 C = 33.8 F)
    final decimals = abs >= 1e-3 ? 4 : 6;
    final fixed = value
        .toStringAsFixed(decimals)
        .replaceFirst(RegExp(r'\.?0+$'), '');
    if (fixed == '-0') return '0';
    return fixed;
  }

  static final Map<ConverterKind, List<_UnitDef>> _unitsByKind = {
    ConverterKind.length: const [
      _UnitDef(label: 'Meters (m)', badge: 'm', factorToBase: 1.0),
      _UnitDef(label: 'Kilometers (km)', badge: 'km', factorToBase: 1000.0),
      _UnitDef(label: 'Centimeters (cm)', badge: 'cm', factorToBase: 0.01),
      _UnitDef(label: 'Millimeters (mm)', badge: 'mm', factorToBase: 0.001),
      _UnitDef(label: 'Miles (mi)', badge: 'mi', factorToBase: 1609.344),
      _UnitDef(label: 'Yards (yd)', badge: 'yd', factorToBase: 0.9144),
      _UnitDef(label: 'Feet (ft)', badge: 'ft', factorToBase: 0.3048),
      _UnitDef(label: 'Inches (in)', badge: 'in', factorToBase: 0.0254),
    ],
    ConverterKind.weight: const [
      _UnitDef(label: 'Kilograms (kg)', badge: 'kg', factorToBase: 1.0),
      _UnitDef(label: 'Grams (g)', badge: 'g', factorToBase: 0.001),
      _UnitDef(label: 'Milligrams (mg)', badge: 'mg', factorToBase: 0.000001),
      _UnitDef(label: 'Metric tons (t)', badge: 't', factorToBase: 1000.0),
      _UnitDef(label: 'Pounds (lb)', badge: 'lb', factorToBase: 0.45359237),
      _UnitDef(label: 'Ounces (oz)', badge: 'oz', factorToBase: 0.028349523125),
    ],
    ConverterKind.temperature: const [
      _UnitDef(label: 'Celsius (°C)', badge: 'C', factorToBase: 1.0),
      _UnitDef(label: 'Fahrenheit (°F)', badge: 'F', factorToBase: 1.0),
      _UnitDef(label: 'Kelvin (K)', badge: 'K', factorToBase: 1.0),
    ],
    ConverterKind.energy: const [
      _UnitDef(label: 'Joules (J)', badge: 'J', factorToBase: 1.0),
      _UnitDef(label: 'Kilojoules (kJ)', badge: 'kJ', factorToBase: 1000.0),
      _UnitDef(label: 'Megajoules (MJ)', badge: 'MJ', factorToBase: 1e6),
      _UnitDef(label: 'Calories (cal)', badge: 'cal', factorToBase: 4.184),
      _UnitDef(label: 'Kilocalories (kcal)', badge: 'kcal', factorToBase: 4184.0),
      _UnitDef(label: 'Watt-hours (Wh)', badge: 'Wh', factorToBase: 3600.0),
      _UnitDef(
        label: 'Kilowatt-hours (kWh)',
        badge: 'kWh',
        factorToBase: 3.6e6,
      ),
      _UnitDef(label: 'BTU (BTU)', badge: 'BTU', factorToBase: 1055.05585262),
      _UnitDef(
        label: 'Electronvolts (eV)',
        badge: 'eV',
        factorToBase: 1.602176634e-19,
      ),
    ],
    ConverterKind.area: const [
      _UnitDef(label: 'Square meters (m²)', badge: 'sq_m', factorToBase: 1.0),
      _UnitDef(
        label: 'Square centimeters (cm²)',
        badge: 'sq_cm',
        factorToBase: 0.0001,
      ),
      _UnitDef(
        label: 'Square millimeters (mm²)',
        badge: 'sq_mm',
        factorToBase: 1e-6,
      ),
      _UnitDef(
        label: 'Square kilometers (km²)',
        badge: 'sq_km',
        factorToBase: 1e6,
      ),
      _UnitDef(
        label: 'Square inches (in²)',
        badge: 'sq_in',
        factorToBase: 0.00064516,
      ),
      _UnitDef(
        label: 'Square feet (ft²)',
        badge: 'sq_ft',
        factorToBase: 0.09290304,
      ),
      _UnitDef(
        label: 'Square yards (yd²)',
        badge: 'sq_yd',
        factorToBase: 0.83612736,
      ),
      _UnitDef(
        label: 'Square miles (mi²)',
        badge: 'sq_mi',
        factorToBase: 2589988.110336,
      ),
      _UnitDef(label: 'Hectares (ha)', badge: 'ha', factorToBase: 10000.0),
      _UnitDef(label: 'Acres (ac)', badge: 'ac', factorToBase: 4046.8564224),
    ],
    ConverterKind.speed: const [
      _UnitDef(
        label: 'Meters per second (m/s)',
        badge: 'm/s',
        factorToBase: 1.0,
      ),
      _UnitDef(
        label: 'Kilometers per hour (km/h)',
        badge: 'kph',
        factorToBase: 1.0 / 3.6,
      ),
      _UnitDef(
        label: 'Miles per hour (mph)',
        badge: 'mph',
        factorToBase: 0.44704,
      ),
      _UnitDef(
        label: 'Feet per second (ft/s)',
        badge: 'ft/s',
        factorToBase: 0.3048,
      ),
      _UnitDef(
        label: 'Knots (kn)',
        badge: 'kn',
        factorToBase: 0.5144444444444445,
      ),
    ],
    ConverterKind.time: const [
      _UnitDef(label: 'Seconds (s)', badge: 's', factorToBase: 1.0),
      _UnitDef(label: 'Milliseconds (ms)', badge: 'ms', factorToBase: 0.001),
      _UnitDef(label: 'Microseconds (µs)', badge: 'us', factorToBase: 1e-6),
      _UnitDef(label: 'Minutes (min)', badge: 'min', factorToBase: 60.0),
      _UnitDef(label: 'Hours (h)', badge: 'h', factorToBase: 3600.0),
      _UnitDef(label: 'Days (d)', badge: 'd', factorToBase: 86400.0),
      _UnitDef(label: 'Weeks (wk)', badge: 'wk', factorToBase: 604800.0),
      _UnitDef(label: 'Months (mo)', badge: 'mo', factorToBase: 2629746.0),
      _UnitDef(label: 'Years (yr)', badge: 'yr', factorToBase: 31556952.0),
    ],
    ConverterKind.power: const [
      _UnitDef(label: 'Watts (W)', badge: 'W', factorToBase: 1.0),
      _UnitDef(label: 'Kilowatts (kW)', badge: 'kW', factorToBase: 1000.0),
      _UnitDef(label: 'Megawatts (MW)', badge: 'MW', factorToBase: 1e6),
      _UnitDef(label: 'Milliwatts (mW)', badge: 'mW', factorToBase: 0.001),
      _UnitDef(
        label: 'Horsepower (hp)',
        badge: 'hp',
        factorToBase: 745.6998715822702,
      ),
      _UnitDef(
        label: 'BTU per hour (BTU/h)',
        badge: 'BTU/h',
        factorToBase: 0.2930710701722222,
      ),
    ],
    ConverterKind.data: const [
      _UnitDef(label: 'Bytes (B)', badge: 'B', factorToBase: 1.0),
      _UnitDef(label: 'Kilobytes (KB)', badge: 'KB', factorToBase: 1000.0),
      _UnitDef(label: 'Megabytes (MB)', badge: 'MB', factorToBase: 1e6),
      _UnitDef(label: 'Gigabytes (GB)', badge: 'GB', factorToBase: 1e9),
      _UnitDef(label: 'Terabytes (TB)', badge: 'TB', factorToBase: 1e12),
      _UnitDef(label: 'Petabytes (PB)', badge: 'PB', factorToBase: 1e15),
      _UnitDef(label: 'Bits (b)', badge: 'b', factorToBase: 0.125),
      _UnitDef(label: 'Kilobits (Kb)', badge: 'Kb', factorToBase: 125.0),
      _UnitDef(label: 'Megabits (Mb)', badge: 'Mb', factorToBase: 125000.0),
      _UnitDef(label: 'Gigabits (Gb)', badge: 'Gb', factorToBase: 125000000.0),
      _UnitDef(label: 'Kibibytes (KiB)', badge: 'KiB', factorToBase: 1024.0),
      _UnitDef(label: 'Mebibytes (MiB)', badge: 'MiB', factorToBase: 1048576.0),
      _UnitDef(
        label: 'Gibibytes (GiB)',
        badge: 'GiB',
        factorToBase: 1073741824.0,
      ),
    ],
    ConverterKind.pressure: const [
      _UnitDef(label: 'Pascals (Pa)', badge: 'Pa', factorToBase: 1.0),
      _UnitDef(label: 'Kilopascals (kPa)', badge: 'kPa', factorToBase: 1000.0),
      _UnitDef(label: 'Megapascals (MPa)', badge: 'MPa', factorToBase: 1e6),
      _UnitDef(label: 'Bar (bar)', badge: 'bar', factorToBase: 100000.0),
      _UnitDef(label: 'Millibar (mbar)', badge: 'mbar', factorToBase: 100.0),
      _UnitDef(label: 'Atmospheres (atm)', badge: 'atm', factorToBase: 101325.0),
      _UnitDef(
        label: 'PSI (psi)',
        badge: 'psi',
        factorToBase: 6894.757293168361,
      ),
      _UnitDef(
        label: 'Torr / mmHg (mmHg)',
        badge: 'mmHg',
        factorToBase: 133.322387415,
      ),
    ],
    ConverterKind.angle: const [
      _UnitDef(label: 'Degrees (°)', badge: 'deg', factorToBase: 1.0),
      _UnitDef(
        label: 'Radians (rad)',
        badge: 'rad',
        factorToBase: 180.0 / math.pi,
      ),
      _UnitDef(label: 'Gradians (grad)', badge: 'grad', factorToBase: 0.9),
      _UnitDef(label: 'Turns (turn)', badge: 'turn', factorToBase: 360.0),
      _UnitDef(
        label: "Arcminutes (')",
        badge: 'arcmin',
        factorToBase: 1.0 / 60.0,
      ),
      _UnitDef(
        label: 'Arcseconds (")',
        badge: 'arcsec',
        factorToBase: 1.0 / 3600.0,
      ),
    ],
    ConverterKind.volume: const [
      _UnitDef(label: 'Liters (L)', badge: 'L', factorToBase: 1.0),
      _UnitDef(label: 'Milliliters (mL)', badge: 'mL', factorToBase: 0.001),
      _UnitDef(label: 'Cubic meters (m³)', badge: 'm³', factorToBase: 1000.0),
      _UnitDef(
        label: 'Cubic centimeters (cm³)',
        badge: 'cm³',
        factorToBase: 0.001,
      ),
      _UnitDef(
        label: 'Gallons (US)',
        badge: 'gal',
        factorToBase: 3.785411784,
      ),
      _UnitDef(label: 'Quarts (US)', badge: 'qt', factorToBase: 0.946352946),
      _UnitDef(label: 'Pints (US)', badge: 'pt', factorToBase: 0.473176473),
      _UnitDef(label: 'Cups (US)', badge: 'cup', factorToBase: 0.2365882365),
      _UnitDef(
        label: 'Fluid ounces (fl oz)',
        badge: 'fl_oz',
        factorToBase: 0.0295735296,
      ),
    ],
  };

  @override
  State<UnitConverterView> createState() => _UnitConverterViewState();
}

class _UnitConverterViewState extends State<UnitConverterView> {
  final _inputCtrl = TextEditingController(text: '1');
  late String _fromUnit;
  late String _toUnit;

  @override
  void initState() {
    super.initState();
    _initDefaults();
  }

  @override
  void didUpdateWidget(covariant UnitConverterView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind) {
      _inputCtrl.text = '1';
      _initDefaults();
    }
  }

  void _initDefaults() {
    final list = UnitConverterView._unitsByKind[widget.kind]!;
    _fromUnit = list.first.label;
    _toUnit = list.length > 1 ? list[1].label : list.first.label;
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const blue = Color(0xFF2563EB);
    final surfaceText = isDark ? Colors.white : const Color(0xFF0F172A);
    final subText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final fieldFill = isDark ? const Color(0xFF0F172A) : Colors.white;
    final heroBg = isDark
        ? const Color(0xFF1E3A8A).withValues(alpha: 0.24)
        : const Color(0xFFF3F8FF);
    final heroBorder = isDark
        ? const Color(0xFF3B82F6).withValues(alpha: 0.4)
        : const Color(0xFFDCEAFE);

    final units = UnitConverterView._unitsByKind[widget.kind]!;
    final unitLabels = units.map((u) => u.label).toList();
    final toDef = units.firstWhere(
      (u) => u.label == _toUnit,
      orElse: () => units.first,
    );

    final rawInput = _inputCtrl.text.trim();
    final inputVal = double.tryParse(rawInput) ?? 0.0;
    final result = UnitConverterView.convert(
      kind: widget.kind,
      value: inputVal,
      fromUnit: _fromUnit,
      toUnit: _toUnit,
    );
    final formattedInput = UnitConverterView.formatValue(inputVal);
    final formattedResult = UnitConverterView.formatValue(result);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Header Bar: Back | <Category> Converter | Close ──
        Row(
          children: [
            if (widget.onClose != null)
              IconButton(
                onPressed: widget.onClose,
                tooltip: 'Back to Calculator',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                icon: Icon(
                  Icons.arrow_back_rounded,
                  size: 20,
                  color: subText,
                ),
              ),
            Expanded(
              child: Text(
                UnitConverterView.titleFor(widget.kind),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: surfaceText,
                ),
              ),
            ),
            if (widget.onClose != null)
              IconButton(
                onPressed: widget.onClose,
                tooltip: 'Close Converter',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                icon: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: subText,
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),

        // ── Converted Value Hero Card ──
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: heroBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: heroBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'CONVERTED VALUE',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                  color: isDark ? const Color(0xFF93C5FD) : const Color(0xFF4F74B3),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formattedResult,
                        style: TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.5,
                          color: surfaceText,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: blue.withValues(alpha: isDark ? 0.25 : 0.11),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      toDef.badge,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '$formattedInput $_fromUnit = $formattedResult $_toUnit',
                style: TextStyle(
                  fontSize: 12,
                  color: subText,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ── Enter Value Field ──
        Text(
          'Enter Value:',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _inputCtrl,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          onChanged: (_) => setState(() {}),
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: surfaceText,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: fieldFill,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: blue, width: 1.4),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // ── From Unit & To Unit Selectors ──
        LayoutBuilder(
          builder: (context, constraints) {
            final stackVertically = constraints.maxWidth < 290;
            final fromSelector = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'From Unit:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: subText,
                  ),
                ),
                const SizedBox(height: 6),
                _unitDropdown(
                  value: _fromUnit,
                  units: unitLabels,
                  isDark: isDark,
                  border: border,
                  fill: fieldFill,
                  onChanged: (v) {
                    if (v != null) setState(() => _fromUnit = v);
                  },
                ),
              ],
            );

            final toSelector = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'To Unit:',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: subText,
                  ),
                ),
                const SizedBox(height: 6),
                _unitDropdown(
                  value: _toUnit,
                  units: unitLabels,
                  isDark: isDark,
                  border: border,
                  fill: fieldFill,
                  onChanged: (v) {
                    if (v != null) setState(() => _toUnit = v);
                  },
                ),
              ],
            );

            if (stackVertically) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  fromSelector,
                  const SizedBox(height: 10),
                  toSelector,
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: fromSelector),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4, left: 4, right: 4),
                  child: IconButton(
                    onPressed: () {
                      setState(() {
                        final tmp = _fromUnit;
                        _fromUnit = _toUnit;
                        _toUnit = tmp;
                      });
                    },
                    tooltip: 'Swap units',
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.swap_horiz_rounded,
                      color: blue,
                      size: 20,
                    ),
                  ),
                ),
                Expanded(child: toSelector),
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // ── Chosen Conversion Result Card ──
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'CHOSEN CONVERSION RESULT:',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                  color: subText,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E293B)
                      : const Color(0xFFFCFDFF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: border.withValues(alpha: 0.8)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'From:',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: subText,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '$formattedInput $_fromUnit',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: surfaceText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'To:',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? const Color(0xFF93C5FD)
                                  : const Color(0xFF1D4ED8),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '$formattedResult $_toUnit',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: isDark ? const Color(0xFF60A5FA) : blue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // ── Primary CTA: Use <value> in Calculator ──
        SizedBox(
          height: 46,
          child: ElevatedButton(
            onPressed: () => widget.onUseInStandard(result),
            style: ElevatedButton.styleFrom(
              backgroundColor: blue,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Use $formattedResult in Calculator',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _unitDropdown({
    required String value,
    required List<String> units,
    required bool isDark,
    required Color border,
    required Color fill,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: Color(0xFF64748B),
          ),
          items: units
              .map(
                (u) => DropdownMenuItem<String>(
                  value: u,
                  child: Text(u, overflow: TextOverflow.ellipsis),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}
