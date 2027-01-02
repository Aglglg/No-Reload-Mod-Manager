import 'dart:io';

import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gamepads/gamepads.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:no_reload_mod_manager/utils/constant_var.dart';
import 'package:no_reload_mod_manager/utils/shared_pref.dart';
import 'package:no_reload_mod_manager/utils/state_providers.dart';
import 'package:window_manager/window_manager.dart';
import 'package:xinput_gamepad/xinput_gamepad.dart';

Future<void> registerHotkeyResetWindowPos() async {
  await hotKeyManager.register(
    _hotKeyAltT,
    keyDownHandler: (hotKey) async {
      await windowManager.center();
    },
  );
}

Future<void> registerHotkeyScale(WidgetRef ref) async {
  await hotKeyManager.register(
    _hotKeyCtrlMinus,
    keyDownHandler: (hotKey) async {
      final currentScale = ref.read(zoomScaleProvider);
      final value = (currentScale - 0.05).clamp(0.85, 2.0);

      ref.read(zoomScaleProvider.notifier).state = value;
      appWindow.minSize = Size(
        ConstantVar.minWindowWidth * ref.read(zoomScaleProvider),
        ConstantVar.minWindowHeight * ref.read(zoomScaleProvider),
      );
      appWindow.size = Size(
        ConstantVar.minWindowWidth * ref.read(zoomScaleProvider),
        ConstantVar.minWindowHeight * ref.read(zoomScaleProvider),
      );
      await SharedPrefUtils().setOverallScale(value);
    },
  );
  await hotKeyManager.register(
    _hotKeyCtrlEqual,
    keyDownHandler: (hotKey) async {
      final currentScale = ref.read(zoomScaleProvider);
      final value = (currentScale + 0.05).clamp(0.85, 2.0);

      ref.read(zoomScaleProvider.notifier).state = value;
      appWindow.minSize = Size(
        ConstantVar.minWindowWidth * ref.read(zoomScaleProvider),
        ConstantVar.minWindowHeight * ref.read(zoomScaleProvider),
      );
      appWindow.size = Size(
        ConstantVar.minWindowWidth * ref.read(zoomScaleProvider),
        ConstantVar.minWindowHeight * ref.read(zoomScaleProvider),
      );
      await SharedPrefUtils().setOverallScale(value);
    },
  );
}

Future<void> registerHotkeyOpacity(WidgetRef ref) async {
  await hotKeyManager.register(
    _hotKeyCtrlComma,
    keyDownHandler: (hotKey) async {
      final currentScale = ref.read(bgTransparencyProvider);
      final value = (currentScale - 10).clamp(0, 255);
      ref.read(bgTransparencyProvider.notifier).state = value.round();
      await SharedPrefUtils().setBgTransparency(value.round());
    },
  );
  await hotKeyManager.register(
    _hotKeyCtrlPeriod,
    keyDownHandler: (hotKey) async {
      final currentScale = ref.read(bgTransparencyProvider);
      final value = (currentScale + 10).clamp(0, 255);
      ref.read(bgTransparencyProvider.notifier).state = value.round();
      await SharedPrefUtils().setBgTransparency(value.round());
    },
  );
}

void hotkeyKeyboardChanged(
  HotkeyKeyboard? prevHotkey,
  HotkeyKeyboard currentHotkey,
  Future<void> Function() onHotkeyTrigerred,
) {
  registerHotkeyKeyboard(currentHotkey, onHotkeyTrigerred);
  if (prevHotkey != null) {
    unregisterHotkeyKeyboard(prevHotkey);
  }
}

Future<void> registerHotkeyKeyboard(
  HotkeyKeyboard hotkey,
  Future<void> Function() onHotkeyTrigerred,
) async {
  switch (hotkey) {
    case HotkeyKeyboard.altW:
      await hotKeyManager.register(
        _hotKeyAltW,
        keyDownHandler: (hotKey) {
          onHotkeyTrigerred();
        },
      );
      break;
    case HotkeyKeyboard.altS:
      await hotKeyManager.register(
        _hotKeyAltS,
        keyDownHandler: (hotKey) {
          onHotkeyTrigerred();
        },
      );
      break;
    case HotkeyKeyboard.altA:
      await hotKeyManager.register(
        _hotKeyAltA,
        keyDownHandler: (hotKey) {
          onHotkeyTrigerred();
        },
      );
      break;
    case HotkeyKeyboard.altD:
      await hotKeyManager.register(
        _hotKeyAltD,
        keyDownHandler: (hotKey) {
          onHotkeyTrigerred();
        },
      );
      break;
  }
}

Future<void> unregisterHotkeyKeyboard(HotkeyKeyboard hotkey) async {
  HotKey hotkeyToBeUnregistered = _hotKeyAltW;
  switch (hotkey) {
    case HotkeyKeyboard.altW:
      hotkeyToBeUnregistered = _hotKeyAltW;
      break;
    case HotkeyKeyboard.altS:
      hotkeyToBeUnregistered = _hotKeyAltS;
      break;
    case HotkeyKeyboard.altA:
      hotkeyToBeUnregistered = _hotKeyAltA;
      break;
    case HotkeyKeyboard.altD:
      hotkeyToBeUnregistered = _hotKeyAltD;
      break;
  }
  await hotKeyManager.unregister(hotkeyToBeUnregistered);
}

final HotKey _hotKeyAltW = HotKey(
  key: PhysicalKeyboardKey.keyW,
  modifiers: [HotKeyModifier.alt],
  scope: HotKeyScope.system,
);
final HotKey _hotKeyAltS = HotKey(
  key: PhysicalKeyboardKey.keyS,
  modifiers: [HotKeyModifier.alt],
  scope: HotKeyScope.system,
);
final HotKey _hotKeyAltA = HotKey(
  key: PhysicalKeyboardKey.keyA,
  modifiers: [HotKeyModifier.alt],
  scope: HotKeyScope.system,
);
final HotKey _hotKeyAltD = HotKey(
  key: PhysicalKeyboardKey.keyD,
  modifiers: [HotKeyModifier.alt],
  scope: HotKeyScope.system,
);

final HotKey _hotKeyAltT = HotKey(
  key: PhysicalKeyboardKey.keyT,
  modifiers: [HotKeyModifier.alt],
  scope: HotKeyScope.system,
);

final HotKey _hotKeyCtrlMinus = HotKey(
  key: PhysicalKeyboardKey.minus,
  modifiers: [HotKeyModifier.control],
  scope: HotKeyScope.inapp,
);
final HotKey _hotKeyCtrlEqual = HotKey(
  key: PhysicalKeyboardKey.equal,
  modifiers: [HotKeyModifier.control],
  scope: HotKeyScope.inapp,
);

final HotKey _hotKeyCtrlComma = HotKey(
  key: PhysicalKeyboardKey.comma,
  modifiers: [HotKeyModifier.control],
  scope: HotKeyScope.inapp,
);
final HotKey _hotKeyCtrlPeriod = HotKey(
  key: PhysicalKeyboardKey.period,
  modifiers: [HotKeyModifier.control],
  scope: HotKeyScope.inapp,
);

const linuxGamepadCombos = {
  HotkeyGamepad.lsB: {GamepadButton.leftStick, GamepadButton.b},
  HotkeyGamepad.lsA: {GamepadButton.leftStick, GamepadButton.a},
  HotkeyGamepad.lsRb: {GamepadButton.leftStick, GamepadButton.rightBumper},
  HotkeyGamepad.selectStart: {GamepadButton.back, GamepadButton.start},
  HotkeyGamepad.lsRs: {GamepadButton.leftStick, GamepadButton.rightStick},
};
final windowsGamepadCombos = {
  HotkeyGamepad.lsB: {ControllerButton.LEFT_THUMB, ControllerButton.B_BUTTON},
  HotkeyGamepad.lsA: {ControllerButton.LEFT_THUMB, ControllerButton.A_BUTTON},
  HotkeyGamepad.lsRb: {
    ControllerButton.LEFT_THUMB,
    ControllerButton.RIGHT_SHOULDER,
  },
  HotkeyGamepad.selectStart: {ControllerButton.BACK, ControllerButton.START},
  HotkeyGamepad.lsRs: {
    ControllerButton.LEFT_THUMB,
    ControllerButton.RIGHT_THUMB,
  },
};

const xbox360LinuxMapping =
    '030000005e0400008e02000000000000,Xbox 360,'
    'a:b0,b:b1,x:b2,y:b3,'
    'leftshoulder:b4,rightshoulder:b5,'
    'back:b6,start:b7,guide:b8,'
    'leftstick:b9,rightstick:b10,'
    'leftx:a0,lefty:a1,rightx:a3,righty:a4,'
    'lefttrigger:a2,righttrigger:a5,'
    'dpup:h0.1,dpright:h0.2,dpdown:h0.4,dpleft:h0.8,'
    'platform:Linux,';

void fixGamepadMapping() {
  if (!Platform.isLinux) return;
  ControllerDatabase.loadSdlMappings(
    xbox360LinuxMapping,
    platform: GamepadPlatform.linux,
  );
}
