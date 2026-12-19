library bit_tool_calculator_module;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'calculator_screen.dart';
import 'providers/calculator_provider.dart';
import 'providers/currency_converter_provider.dart';

export 'calculator_screen.dart';
export 'models/calculator_models.dart';
export 'models/cross_app_history_models.dart';
export 'models/currency_models.dart';
export 'providers/calculator_provider.dart';
export 'providers/currency_converter_provider.dart';

/// Drop-in standalone Calculator widget with its own local providers
/// (no backend API connection required).
class BitToolCalculatorModule extends StatelessWidget {
  final ValueNotifier<int>? mobileTabNotifier;

  const BitToolCalculatorModule({
    super.key,
    this.mobileTabNotifier,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<CalculatorProvider>(
          create: (_) => CalculatorProvider(),
        ),
        ChangeNotifierProvider<CurrencyConverterProvider>(
          create: (_) => CurrencyConverterProvider(),
        ),
      ],
      child: CalculatorScreen(mobileTabNotifier: mobileTabNotifier),
    );
  }
}
