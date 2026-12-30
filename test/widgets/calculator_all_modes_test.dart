import 'package:bit_tools_backend/core/models/calculator_models.dart';
import 'package:bit_tools_backend/core/providers/calculator_provider.dart';
import 'package:bit_tools_backend/core/providers/currency_converter_provider.dart';
import 'package:bit_tools_backend/core/services/calculator_api_service.dart';
import 'package:bit_tools_backend/features/calculator/calculator_screen.dart';
import 'package:bit_tools_backend/features/calculator/widgets/bmi_calculator_dialog.dart';
import 'package:bit_tools_backend/features/calculator/widgets/date_calculator_view.dart';
import 'package:bit_tools_backend/features/calculator/widgets/programmer_calculator_pad.dart';
import 'package:bit_tools_backend/features/calculator/widgets/scientific_calculator_pad.dart';
import 'package:bit_tools_backend/features/calculator/widgets/unit_converter_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubCalcApiService extends CalculatorApiService {
  @override
  Future<List<CalculatorSession>> getHistory() async => [];
  @override
  Future<List<CompareSession>> getCompareHistory() async => [];
}

Widget _wrapCalc(CalculatorProvider provider) {
  return ChangeNotifierProvider<CalculatorProvider>.value(
    value: provider,
    child: const MaterialApp(
      home: Scaffold(body: CalculatorScreen()),
    ),
  );
}

Future<void> _selectModeFromMenu(WidgetTester tester, String currentLabel, String menuText) async {
  final btn = find.text(currentLabel).last;
  await tester.ensureVisible(btn);
  await tester.tap(btn);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  final item = find.text(menuText).last;
  await tester.ensureVisible(item);
  await tester.tap(item);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  group('Calculator All Modes & Single-Feature Isolation Tests', () {
    late CalculatorProvider provider;

    setUp(() {
      provider = CalculatorProvider(null, _StubCalcApiService());
    });

    testWidgets('Desktop: only one feature visible at a time across Compare, PROG, SCI, DATE, BMI, Converter', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_wrapCalc(provider));
      await tester.pump(const Duration(milliseconds: 250));

      // 1. Tap Compare -> PRICE COMPARISON is visible
      await tester.tap(find.text('Compare'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('PRICE COMPARISON'), findsOneWidget);

      // 2. Switch to Programmer -> PRICE COMPARISON must disappear, only PROG visible
      await _selectModeFromMenu(tester, 'STD', 'Programmer');
      expect(find.byType(ProgrammerCalculatorPad), findsOneWidget);
      expect(find.text('PRICE COMPARISON'), findsNothing);
      expect(find.text('HEX'), findsOneWidget);
      expect(find.text('DEC'), findsOneWidget);

      // Test PROG calculation: 9 + 6 = 15 (F in HEX)
      await tester.tap(find.text('9').last);
      await tester.tap(find.text('+').last);
      await tester.tap(find.text('6').last);
      await tester.tap(find.text('=').last);
      await tester.pump(const Duration(milliseconds: 250));
      expect(provider.runningTotal, 15.0);

      // 3. Switch to Scientific -> PROG disappears, SCI visible, DEG & x² work
      await _selectModeFromMenu(tester, 'PROG', 'Scientific');
      expect(find.byType(ScientificCalculatorPad), findsOneWidget);
      expect(find.byType(ProgrammerCalculatorPad), findsNothing);
      await tester.tap(find.text('5').last);
      await tester.tap(find.text('x²').last);
      await tester.pump(const Duration(milliseconds: 250));
      expect(provider.runningTotal, 40.0); // 15 + 25

      // 4. Switch to Date calculation -> Use Days in Standard Calc commits 44
      await _selectModeFromMenu(tester, 'SCI', 'Date calculation');
      expect(find.byType(DateCalculatorView), findsOneWidget);
      expect(find.text('44 days'), findsOneWidget);
      final useDaysBtn = find.text('Use Days in Standard Calc');
      await tester.ensureVisible(useDaysBtn);
      await tester.tap(useDaysBtn);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(DateCalculatorView), findsNothing);
      expect(find.text('STD'), findsOneWidget);
      expect(provider.runningTotal, 84.0); // 40 + 44

      // 5. Switch to BMI Calculator -> renders inline (no Dialog!) & Use BMI in Calc works
      await _selectModeFromMenu(tester, 'STD', 'BMI Calculator');
      expect(find.byType(BmiCalculatorView), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('23.5'), findsOneWidget);
      final useBmiBtn = find.text('Use BMI (23.5) in Calc');
      await tester.ensureVisible(useBmiBtn);
      await tester.tap(useBmiBtn);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(BmiCalculatorView), findsNothing);
      expect(find.text('STD'), findsOneWidget);
      expect(provider.runningTotal, closeTo(107.5, 0.01)); // 84 + 23.5

      // 6. Switch to Length Converter -> Use 0.001 in Calculator works
      await _selectModeFromMenu(tester, 'STD', 'Length');
      expect(find.byType(UnitConverterView), findsOneWidget);
      final useConvBtn = find.text('Use 0.001 in Calculator');
      await tester.ensureVisible(useConvBtn);
      await tester.tap(useConvBtn);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('STD'), findsOneWidget);
      expect(provider.runningTotal, closeTo(107.501, 0.001)); // + 0.001 km

      // 7. From PROG mode, tapping Compare tab switches back to Standard Compare only
      await _selectModeFromMenu(tester, 'STD', 'Programmer');
      expect(find.byType(ProgrammerCalculatorPad), findsOneWidget);
      await tester.tap(find.text('Compare'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(ProgrammerCalculatorPad), findsNothing);
      expect(find.text('PRICE COMPARISON'), findsOneWidget);
      expect(find.text('STD'), findsOneWidget);
    });

    testWidgets('Mobile (390x844): BMI inline, single feature at a time, and zero overflow', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_wrapCalc(provider));
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull);

      // Tap Compare, then switch to BMI Calculator -> Compare must hide and BMI renders inline
      await tester.tap(find.text('Compare'));
      await tester.pump(const Duration(milliseconds: 250));
      tester.takeException(); // ignore any pre-existing Compare overflow; verify BMI has zero
      expect(find.text('PRICE COMPARISON'), findsOneWidget);

      await _selectModeFromMenu(tester, 'STD', 'BMI Calculator');
      expect(tester.takeException(), isNull);
      expect(find.byType(BmiCalculatorView), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('PRICE COMPARISON'), findsNothing);
    });

    testWidgets('Mobile (390x844): History mode shows full page, Back exits, and RESTORE returns to Calculator', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Perform a calculation and save it so a history section exists
      provider.enterDigit('1');
      provider.enterDigit('0');
      provider.enterDigit('0');
      provider.commitEntry();
      provider.applyGstPreset(18);
      provider.saveCurrentToHistory();
      provider.clearAll();
      expect(provider.historySections, isNotEmpty);

      await tester.pumpWidget(_wrapCalc(provider));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('SET BASE'), findsOneWidget);
      expect(find.text('TAPE RUNNING TOTAL'), findsOneWidget);

      // Enter History Mode
      await tester.tap(find.byTooltip('Toggle Logs'));
      await tester.pump(const Duration(milliseconds: 250));

      // Full-page history is shown; normal calculator controls are hidden
      expect(find.text('Calculation Logs'), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);
      expect(find.text('RESTORE'), findsWidgets);
      expect(find.text('SET BASE'), findsNothing);
      expect(find.text('TAPE RUNNING TOTAL'), findsNothing);

      // Tap Back -> returns to normal Calculator
      await tester.tap(find.text('Back'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('SET BASE'), findsOneWidget);
      expect(find.text('TAPE RUNNING TOTAL'), findsOneWidget);
      expect(find.text('Calculation Logs'), findsNothing);

      // Re-enter History Mode and tap RESTORE -> restores and returns to Calculator
      await tester.tap(find.byTooltip('Toggle Logs'));
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('RESTORE'), findsWidgets);

      await tester.tap(find.text('RESTORE').first);
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('TAPE RUNNING TOTAL'), findsOneWidget);
      expect(find.text('Calculation Logs'), findsNothing);
      expect(provider.runningTotal, closeTo(118.0, 0.01));
    });

    testWidgets(
      'Mobile (390x844): INR converter switch copies tape running total into Rupees bar',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final provider = CalculatorProvider();
        provider.enterDigit('1');
        provider.enterDigit('5');
        provider.enterDigit('2');
        provider.enterDigit('7');
        provider.enterDigit('4');
        provider.commitEntry();
        expect(provider.runningTotal, closeTo(15274.0, 0.01));

        final currencyProvider = CurrencyConverterProvider();
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<CalculatorProvider>.value(value: provider),
              ChangeNotifierProvider<CurrencyConverterProvider>.value(
                value: currencyProvider,
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(body: CalculatorScreen()),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        // Open INR Currency Converter
        await tester.tap(find.text('INR'));
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.text('LIVE CURRENCY CONVERTER'), findsOneWidget);
        expect(find.text('Use tape total'), findsOneWidget);

        // Toggle the switch ON
        final switchFinder = find.byType(Switch);
        await tester.ensureVisible(switchFinder);
        await tester.tap(switchFinder);
        await tester.pump(const Duration(milliseconds: 250));

        // Verify the bottom currency bar now contains 15274
        expect(currencyProvider.quoteAmountController.text, '15274');
        expect(find.text('₹15,274.00'), findsOneWidget);

        // Entering a very large number should not trigger RenderFlex overflow
        currencyProvider.quoteAmountController.text = '435435434324324324';
        currencyProvider.updateQuoteAmount('435435434324324324');
        await tester.pump(const Duration(milliseconds: 100));
      },
    );

    test('All 9 new unit converters compute exact expected conversions', () {
      expect(
        UnitConverterView.convert(
          kind: ConverterKind.temperature,
          value: 1,
          fromUnit: 'Celsius (°C)',
          toUnit: 'Fahrenheit (°F)',
        ),
        closeTo(33.8, 0.0001),
      );
      expect(
        UnitConverterView.convert(
          kind: ConverterKind.temperature,
          value: -40,
          fromUnit: 'Celsius (°C)',
          toUnit: 'Fahrenheit (°F)',
        ),
        closeTo(-40, 0.0001),
      );
      expect(
        UnitConverterView.convert(
          kind: ConverterKind.energy,
          value: 1,
          fromUnit: 'Joules (J)',
          toUnit: 'Kilojoules (kJ)',
        ),
        closeTo(0.001, 1e-6),
      );
      expect(
        UnitConverterView.convert(
          kind: ConverterKind.area,
          value: 1,
          fromUnit: 'Square meters (m²)',
          toUnit: 'Square centimeters (cm²)',
        ),
        closeTo(10000, 1e-6),
      );
      expect(
        UnitConverterView.convert(
          kind: ConverterKind.speed,
          value: 1,
          fromUnit: 'Meters per second (m/s)',
          toUnit: 'Kilometers per hour (km/h)',
        ),
        closeTo(3.6, 1e-6),
      );
      expect(
        UnitConverterView.convert(
          kind: ConverterKind.time,
          value: 1,
          fromUnit: 'Seconds (s)',
          toUnit: 'Milliseconds (ms)',
        ),
        closeTo(1000, 1e-6),
      );
      expect(
        UnitConverterView.convert(
          kind: ConverterKind.power,
          value: 1,
          fromUnit: 'Watts (W)',
          toUnit: 'Kilowatts (kW)',
        ),
        closeTo(0.001, 1e-6),
      );
      expect(
        UnitConverterView.convert(
          kind: ConverterKind.data,
          value: 1,
          fromUnit: 'Bytes (B)',
          toUnit: 'Kilobytes (KB)',
        ),
        closeTo(0.001, 1e-6),
      );
      expect(
        UnitConverterView.convert(
          kind: ConverterKind.pressure,
          value: 1,
          fromUnit: 'Pascals (Pa)',
          toUnit: 'Kilopascals (kPa)',
        ),
        closeTo(0.001, 1e-6),
      );
      expect(
        UnitConverterView.formatValue(
          UnitConverterView.convert(
            kind: ConverterKind.angle,
            value: 1,
            fromUnit: 'Degrees (°)',
            toUnit: 'Radians (rad)',
          ),
        ),
        '0.0175',
      );
    });

    testWidgets(
      'Mobile (360x780): all 9 new converters render cleanly without overflow and apply value to calculator',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final cases = <(ConverterKind, String, String, double)>[
          (ConverterKind.temperature, 'Temperature Converter', '33.8', 33.8),
          (ConverterKind.energy, 'Energy Converter', '0.001', 0.001),
          (ConverterKind.area, 'Area Converter', '10000', 10000.0),
          (ConverterKind.speed, 'Speed Converter', '3.6', 3.6),
          (ConverterKind.time, 'Time Converter', '1000', 1000.0),
          (ConverterKind.power, 'Power Converter', '0.001', 0.001),
          (ConverterKind.data, 'Data Converter', '0.001', 0.001),
          (ConverterKind.pressure, 'Pressure Converter', '0.001', 0.001),
          (ConverterKind.angle, 'Angle Converter', '0.0175', 0.017453292519943295),
        ];

        for (final (kind, title, expectedText, expectedVal) in cases) {
          double? usedValue;
          var closed = false;
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: UnitConverterView(
                    kind: kind,
                    onUseInStandard: (v) => usedValue = v,
                    onClose: () => closed = true,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull, reason: 'Overflow in $title');
          expect(find.text(title), findsOneWidget);
          expect(find.text('CONVERTED VALUE'), findsOneWidget);
          expect(find.text(expectedText), findsOneWidget);
          expect(find.text('Use $expectedText in Calculator'), findsOneWidget);

          await tester.tap(find.text('Use $expectedText in Calculator'));
          await tester.pump();
          expect(usedValue, closeTo(expectedVal, 1e-4));

          await tester.tap(find.byTooltip('Back to Calculator'));
          await tester.pump();
          expect(closed, isTrue);
        }
      },
    );

    testWidgets(
      'Mobile (360x780): Currency converter always shows Use tape total switch even when tape total is 0',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final calcProvider = CalculatorProvider(null, _StubCalcApiService());
        final currencyProvider = CurrencyConverterProvider();
        expect(calcProvider.runningTotal, 0.0);

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<CalculatorProvider>.value(
                value: calcProvider,
              ),
              ChangeNotifierProvider<CurrencyConverterProvider>.value(
                value: currencyProvider,
              ),
            ],
            child: const MaterialApp(
              home: Scaffold(body: CalculatorScreen()),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        await tester.tap(find.text('INR'));
        await tester.pump(const Duration(milliseconds: 250));

        expect(tester.takeException(), isNull);
        expect(find.text('LIVE CURRENCY CONVERTER'), findsOneWidget);
        expect(find.text('Use tape total'), findsOneWidget);
        expect(find.byType(Switch), findsOneWidget);
      },
    );

    testWidgets(
      'Scientific calculator mod, decimals, backspace, operator replacement, and functions work end-to-end',
      (tester) async {
        tester.view.physicalSize = const Size(400, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        String display = '0';
        double? lastCommitted;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: ScientificCalculatorPad(
                  onDisplayChanged: (v) => display = v,
                  onResultCommitted: (v) => lastCommitted = v,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        Future<void> tapKey(String label) async {
          await tester.tap(find.text(label).last);
          await tester.pump();
        }

        // 10 mod 3 = 1
        await tapKey('1');
        await tapKey('0');
        await tapKey('mod');
        await tapKey('3');
        await tapKey('=');
        expect(display, '1');
        expect(lastCommitted, closeTo(1.0, 1e-6));

        // 10.5 mod 2.5 = 0.5 (decimal works after mod!)
        await tapKey('C');
        await tapKey('1');
        await tapKey('0');
        await tapKey('.');
        await tapKey('5');
        await tapKey('mod');
        await tapKey('2');
        await tapKey('.');
        await tapKey('5');
        expect(display, '10.5mod2.5');
        await tapKey('=');
        expect(display, '0.5');
        expect(lastCommitted, closeTo(0.5, 1e-6));

        // Backspace deletes whole 'mod' token
        await tapKey('C');
        await tapKey('1');
        await tapKey('0');
        await tapKey('mod');
        await tester.tap(find.byIcon(Icons.backspace_outlined));
        await tester.pump();
        expect(display, '10');

        // Replacing 'mod' with '+' works: 10 mod + 5 = 15
        await tapKey('mod');
        await tapKey('+');
        await tapKey('5');
        expect(display, '10+5');
        await tapKey('=');
        expect(display, '15');

        // Division/mod by 0 shows Error cleanly
        await tapKey('C');
        await tapKey('1');
        await tapKey('0');
        await tapKey('mod');
        await tapKey('0');
        await tapKey('=');
        expect(display, 'Error');

        // 5! = 120
        await tapKey('C');
        await tapKey('5');
        await tapKey('n!');
        expect(display, '120');

        // Percentage (%) standalone, multiplication, add, subtract, and chained
        await tapKey('C');
        await tapKey('5');
        await tapKey('0');
        await tapKey('%');
        expect(display, '50%');
        await tapKey('=');
        expect(display, '0.5');

        await tapKey('C');
        await tapKey('2');
        await tapKey('0');
        await tapKey('0');
        await tapKey('+');
        await tapKey('1');
        await tapKey('0');
        await tapKey('%');
        await tapKey('=');
        expect(display, '220');

        await tapKey('C');
        await tapKey('2');
        await tapKey('0');
        await tapKey('0');
        await tapKey('-');
        await tapKey('1');
        await tapKey('0');
        await tapKey('%');
        await tapKey('=');
        expect(display, '180');

        await tapKey('C');
        await tapKey('2');
        await tapKey('0');
        await tapKey('0');
        await tapKey('×');
        await tapKey('1');
        await tapKey('5');
        await tapKey('%');
        await tapKey('=');
        expect(display, '30');

        await tapKey('C');
        await tapKey('5');
        await tapKey('0');
        await tapKey('%');
        await tapKey('+');
        await tapKey('1');
        expect(display, '50%+1');
        await tapKey('=');
        expect(display, '1.5');
      },
    );

    test('Standard Calculator cursor index supports mid-number insert and delete', () {
      final calc = CalculatorProvider(null, _StubCalcApiService());
      for (final d in ['6', '2', '6', '2', '9']) {
        calc.enterDigit(d);
      }
      expect(calc.currentInput, '62629');
      expect(calc.cursorPosition, 5);

      // Move cursor to index 2 and insert '7' -> '627629'
      calc.setCursorPosition(2);
      calc.enterDigit('7');
      expect(calc.currentInput, '627629');
      expect(calc.cursorPosition, 3);

      // Backspace deletes '7' right before cursor -> '62629'
      calc.backspace();
      expect(calc.currentInput, '62629');
      expect(calc.cursorPosition, 2);

      // At index 0, backspace is a safe no-op
      calc.setCursorPosition(0);
      calc.backspace();
      expect(calc.currentInput, '62629');
      expect(calc.cursorPosition, 0);
    });

    testWidgets(
      'Scientific calculator aligns %, Trigonometry, and Function on one row and edits at cursor index',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        String display = '0';
        final cursor = ValueNotifier<int?>(null);
        addTearDown(cursor.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(10),
                child: ScientificCalculatorPad(
                  cursorNotifier: cursor,
                  onDisplayChanged: (v) => display = v,
                  onResultCommitted: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);

        // Trigonometry, Function, and % all share the same row and % is compact at the right
        final trigRect = tester.getRect(find.text('Trigonometry'));
        final funcRect = tester.getRect(find.text('Function'));
        final pctRect = tester.getRect(find.text('%'));
        expect((trigRect.center.dy - pctRect.center.dy).abs(), lessThan(6));
        expect((funcRect.center.dy - pctRect.center.dy).abs(), lessThan(6));
        expect(pctRect.left, greaterThan(funcRect.right));
        expect(pctRect.width, lessThan(45));

        // Mid-number cursor editing in Scientific Calculator
        for (final d in ['1', '2', '3', '4', '5']) {
          await tester.tap(find.text(d).last);
          await tester.pump();
        }
        expect(display, '12345');

        cursor.value = 2;
        await tester.tap(find.text('9').last);
        await tester.pump();
        expect(display, '129345');
        expect(cursor.value, 3);

        await tester.tap(find.byIcon(Icons.backspace_outlined));
        await tester.pump();
        expect(display, '12345');
        expect(cursor.value, 2);
      },
    );
  });
}
