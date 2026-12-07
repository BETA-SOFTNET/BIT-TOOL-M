# Bit Tool Keyboard Module

A self-contained, zero-dependency Flutter virtual keyboard widget with tactile mechanical deck styling, key-press animations, themes, emoji quick-bar, WPM counter, and smart input controls.

## Files

- `keyboard_screen.dart` — Complete `KeyboardScreen` widget, including all UI, themes (`Studio`, `Classic`, `Midnight`, `Ocean`), animations (`_TactileKey`), sound/haptic feedback, emoji bar, and case/symbol modes.

## Dependencies

None outside the Flutter SDK (`dart:async`, `package:flutter/material.dart`, `package:flutter/services.dart`).

## Integration

1. Copy `keyboard_screen.dart` into your target Flutter project (e.g., `lib/features/keyboard/keyboard_screen.dart`).
2. Import and render `KeyboardScreen`:

```dart
import 'package:your_app/features/keyboard/keyboard_screen.dart';

// Inside your widget tree:
const KeyboardScreen()
```
