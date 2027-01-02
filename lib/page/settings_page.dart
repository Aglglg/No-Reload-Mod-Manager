import 'dart:io';
import 'dart:ui';

import 'package:auto_updater/auto_updater.dart';
import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:no_reload_mod_manager/linux_wine_helper/linux_wine_helper_client.dart';
import 'package:no_reload_mod_manager/main.dart';
import 'package:no_reload_mod_manager/navigation/nav_dialog.dart';
import 'package:no_reload_mod_manager/navigation/nav_item.dart';
import 'package:no_reload_mod_manager/navigation/nav_slider.dart';
import 'package:no_reload_mod_manager/utils/constant_var.dart';
import 'package:no_reload_mod_manager/utils/detect_game_wine.dart';
import 'package:no_reload_mod_manager/utils/languages_name.dart';
import 'package:no_reload_mod_manager/utils/mods_dropzone.dart';
import 'package:no_reload_mod_manager/utils/mods_path_validator.dart';
import 'package:no_reload_mod_manager/utils/shared_pref.dart';
import 'package:no_reload_mod_manager/utils/state_providers.dart';
import 'package:no_reload_mod_manager/utils/ui_dialogues.dart';
import 'package:no_reload_mod_manager/widget_prefab/widget_prefab.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:window_manager/window_manager.dart';

/// TODO:
/// Translation & better wordings
/// Pressing back button nav should not cancel out the existing important dialog window
/// Maybe better styling for alert dialog, sync with overall scale
/// Some things like "ref." failed when the page is already removed/switched to another page/disposed, but the processing hasn't finished yet
/// works fine on old settings_tab because that one never actually removed/disposed when switching to another tab
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage>
    with SingleTickerProviderStateMixin {
  @override
  void initState() {
    super.initState();
    _animController.forward();

    _getAppVersion();
    _modsFolderFieldController = TextEditingController();
    _targetProcessFieldController = TextEditingController();
    _accentColorTextController = TextEditingController();
    _bgColorTextController = TextEditingController();

    _accentColorTextController.text = rgbToHex(ref.read(accentColorProvider));
    _bgColorTextController.text = rgbToHex(ref.read(backgroundColorProvider));

    final targetGame = ref.read(targetGameProvider);
    _loadModsFolderField(targetGame);
    _loadTargetProcessField(targetGame);

    ref.listenManual(targetGameProvider, (previous, next) {
      _loadModsFolderField(next);
      _loadTargetProcessField(next);
    });

    wineHelper.onStopped =
        _helperStoppedListener; // game closed or helper crashed
  }

  @override
  void dispose() {
    _animController.dispose();
    _modsFolderFieldController.dispose();
    _targetProcessFieldController.dispose();
    _accentColorTextController.dispose();
    _bgColorTextController.dispose();

    // Only clear it if it is still ours (a newer page may have replaced it)
    if (wineHelper.onStopped == _helperStoppedListener) {
      wineHelper.onStopped = null;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sss = ref.watch(zoomScaleProvider);

    var index = 0;
    Widget enter({required Widget child}) =>
        EntranceItem(index: index++, controller: _animController, child: child);

    //Called from Column's child
    return Expanded(
      child: Stack(
        children: [
          Align(
            alignment: Alignment.bottomCenter,
            child: Text(
              appVersion,
              style: GoogleFonts.outfit(
                color: const Color.fromARGB(175, 255, 255, 255),
                fontSize: 10 * sss,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: 5 * sss, bottom: 17 * sss),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
                scrollbars: false,
              ),
              child: ListView(
                padding: EdgeInsets.only(left: 20 * sss, right: 20 * sss),
                children: [
                  /// EMPTY NAV ITEM ///
                  NavItem(
                    autofocus: true,
                    onConfirm: () {},
                    builder: (ctx, isSelected) => SizedBox(),
                  ),

                  /// SETUP ///
                  Row(
                    children: [
                      enter(
                        child: Padding(
                          padding: EdgeInsets.only(left: 5 * sss),
                          child: Text(
                            "Setup".tr(),
                            style: GoogleFonts.outfit(
                              color: Colors.white,
                              fontSize: 15 * sss,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 10 * sss),
                      Expanded(
                        child: enter(
                          child: Divider(
                            thickness: 1.5 * sss,
                            height: 0,
                            color: const Color.fromARGB(75, 255, 255, 255),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16 * sss),
                  enter(
                    child: StylizedTextField(
                      ref: ref,
                      sss: sss,
                      controller: _modsFolderFieldController,
                      labelText: "Mods Folder".tr(),
                      tooltipMessage: 'Select your "Mods" folder.'.tr(),
                      hintText: _getModsPathHintText(),
                      errorText: _modsFolderFieldErrorText,
                      suffixIcon: Icons.folder_outlined,
                      onSuffixIconClick: _pickModsFolder,
                      onChanged: (value) async {
                        _saveModsFolderPath(value);
                        await _validateModsFolderField(value);
                      },
                      inputFormatters: [
                        FilteringTextInputFormatter.deny(
                          RegExp('["\'\n\r\u0085\u2028\u2029]'),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 18 * sss),
                  enter(
                    child: StylizedTextField(
                      ref: ref,
                      sss: sss,
                      controller: _targetProcessFieldController,
                      labelText: "Game Process".tr(),
                      tooltipMessage:
                          Platform.isLinux
                              ? "Also used to connect to the game.".tr(
                                namedArgs: {
                                  "shortcut":
                                      ref.watch(hotkeyKeyboardProvider).label,
                                },
                              )
                              : "Lets {shortcut} show the right game's mods without asking."
                                  .tr(
                                    namedArgs: {
                                      "shortcut":
                                          ref
                                              .watch(hotkeyKeyboardProvider)
                                              .label,
                                    },
                                  ),
                      hintText: _getTargetProcessHintText(),
                    ),
                  ),
                  SizedBox(height: 15 * sss),
                  enter(
                    child: StylizedElevatedButton(
                      title: "Prepare Mods".tr(),
                      onPressed: _onManageModsClicked,
                      tooltipMessage:
                          "Use after adding, removing or editing mods. Changes their files so you can switch without reloading."
                              .tr(),
                      sss: sss,
                      ref: ref,
                    ),
                  ),
                  SizedBox(height: 20 * sss),

                  /// LINUX ///
                  if (Platform.isWindows) ...[
                    Row(
                      children: [
                        enter(
                          child: Padding(
                            padding: EdgeInsets.only(left: 5 * sss),
                            child: Text(
                              "Linux",
                              style: GoogleFonts.outfit(
                                color: Colors.white,
                                fontSize: 15 * sss,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: 10 * sss),
                        Expanded(
                          child: enter(
                            child: Divider(
                              thickness: 1.5 * sss,
                              height: 0,
                              color: const Color.fromARGB(75, 255, 255, 255),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 16 * sss),
                    enter(
                      child: StylizedElevatedButton(
                        title: 'Connect to Game'.tr(),
                        tooltipMessage:
                            "The mod manager won't work properly until you connect to the game."
                                .tr(),
                        onPressed:
                            _helperState == WineHelperState.connecting
                                ? null
                                : _onConnectHelperClicked,
                        ref: ref,
                        sss: sss,
                      ),
                    ),
                    SizedBox(height: 2 * sss),
                    enter(
                      child: Padding(
                        padding: EdgeInsets.only(left: 25 * sss),
                        child: Text(
                          _wineHelperStatusText(),
                          style: GoogleFonts.outfit(
                            color: _wineHelperStatusColor(),
                            fontSize: 11 * sss,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 15 * sss),
                    enter(
                      child: StylizedLabeledBox(
                        title: "Note".tr(),
                        sss: sss,
                        child: enter(
                          child: Text(
                            "If {shortcut} does nothing in-game, make sure the game itself isn't in Fullscreen. For details, see your desktop's docs (KDE Plasma, GNOME, etc.)."
                                .tr(
                                  namedArgs: {
                                    "shortcut":
                                        ref.watch(hotkeyKeyboardProvider).label,
                                  },
                                ),
                            style: GoogleFonts.outfit(
                              color: const Color.fromARGB(175, 255, 255, 255),
                              fontSize: 11 * sss,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 20 * sss),
                  ],

                  /// EXTRA TOOLS ///
                  Row(
                    children: [
                      enter(
                        child: Padding(
                          padding: EdgeInsets.only(left: 5 * sss),
                          child: Text(
                            "Extra Tools",
                            style: GoogleFonts.outfit(
                              color: Colors.white,
                              fontSize: 15 * sss,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 10 * sss),
                      Expanded(
                        child: enter(
                          child: Divider(
                            thickness: 1.5 * sss,
                            height: 0,
                            color: const Color.fromARGB(75, 255, 255, 255),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16 * sss),
                  enter(
                    child: StylizedElevatedButton(
                      title: "Save Mod Customizations".tr(),
                      tooltipMessage:
                          "Make your current mod toggles the mods' defaults.\nWon't reset your toggles when mods are disabled.",
                      onPressed: _onSaveModsCustomizationsClicked,
                      sss: sss,
                      ref: ref,
                    ),
                  ),
                  SizedBox(height: 15 * sss),
                  Stack(
                    children: [
                      enter(
                        child: SizedBox(
                          height: 110 * sss,
                          child: Stack(
                            children: [
                              if (!ref.watch(alertDialogShownProvider))
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10 * sss),
                                  child: ModsDropZone(
                                    dialogTitleText: "Restore mods".tr(),
                                    forRestorer: true,
                                    onConfirmFunction: _onModRestoreConfirm,
                                    additionalContent: TextSpan(
                                      text:
                                          "\n${'Restoring mods will remove mod manager\'s specific lines, so that it can be used again without mod manager.'.tr()}",
                                      style: GoogleFonts.outfit(
                                        color: const Color.fromARGB(
                                          255,
                                          189,
                                          170,
                                          0,
                                        ),
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ),
                              Center(
                                child: Padding(
                                  padding: EdgeInsets.all(15 * sss),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.folder_outlined,
                                        color: const Color.fromARGB(
                                          127,
                                          255,
                                          255,
                                          255,
                                        ),
                                        size: 20 * sss,
                                      ),
                                      Text(
                                        'Drop mod folders here to remove mod manager lines from ini files. Your own edits stay.\nDo this before uninstalling or sharing your mods.'
                                            .tr(),
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.outfit(
                                          color: const Color.fromARGB(
                                            175,
                                            255,
                                            255,
                                            255,
                                          ),
                                          fontSize: 11 * sss,
                                          fontWeight: FontWeight.w400,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      enter(
                        child: StylizedLabeledBox(
                          title: "Restorer".tr(),
                          borderType: BorderType.dashed,
                          padding: EdgeInsets.symmetric(horizontal: 25 * sss),
                          sss: sss,
                          child: SizedBox(height: 110 * sss),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 20 * sss),

                  /// SHORTCUTS ///
                  Row(
                    children: [
                      enter(
                        child: Padding(
                          padding: EdgeInsets.only(left: 5 * sss),
                          child: Text(
                            "Window Shortcuts",
                            style: GoogleFonts.outfit(
                              color: Colors.white,
                              fontSize: 15 * sss,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 10 * sss),
                      Expanded(
                        child: enter(
                          child: Divider(
                            thickness: 1.5 * sss,
                            height: 0,
                            color: const Color.fromARGB(75, 255, 255, 255),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16 * sss),
                  Row(
                    children: [
                      Expanded(
                        child: enter(
                          child: StylizedDropdown(
                            ref: ref,
                            sss: sss,
                            labelText: 'Keyboard',
                            items:
                                HotkeyKeyboard.values
                                    .map((hotkey) => hotkey.label)
                                    .toList(),
                            selectedItem:
                                ref.watch(hotkeyKeyboardProvider).label,
                            onChanged: (value) {
                              if (value == null) return;
                              final hotkey = HotkeyKeyboard.values.firstWhere(
                                (h) => h.label == value,
                              );
                              ref.read(hotkeyKeyboardProvider.notifier).state =
                                  hotkey;
                              SharedPrefUtils().setHotkeyKeyboard(hotkey);
                            },
                          ),
                        ),
                      ),
                      SizedBox(width: 13 * sss),
                      Expanded(
                        child: enter(
                          child: StylizedDropdown(
                            ref: ref,
                            sss: sss,
                            labelText: 'Gamepad',
                            items:
                                HotkeyGamepad.values
                                    .map((hotkey) => hotkey.label)
                                    .toList(),
                            selectedItem:
                                ref.watch(hotkeyGamepadProvider).label,
                            onChanged: (value) {
                              if (value == null) return;
                              final hotkey = HotkeyGamepad.values.firstWhere(
                                (h) => h.label == value,
                              );
                              ref.read(hotkeyGamepadProvider.notifier).state =
                                  hotkey;
                              SharedPrefUtils().setHotkeyGamepad(hotkey);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 20 * sss),

                  /// APPEARANCE ///
                  Row(
                    children: [
                      enter(
                        child: Padding(
                          padding: EdgeInsets.only(left: 5 * sss),
                          child: Text(
                            "Appearance",
                            style: GoogleFonts.outfit(
                              color: Colors.white,
                              fontSize: 15 * sss,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 10 * sss),
                      Expanded(
                        child: enter(
                          child: Divider(
                            thickness: 1.5 * sss,
                            height: 0,
                            color: const Color.fromARGB(75, 255, 255, 255),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16 * sss),
                  enter(
                    child: Padding(
                      padding: EdgeInsets.only(left: 25 * sss),
                      child: Text(
                        'Overall Scale'.tr(),
                        style: GoogleFonts.outfit(
                          color: const Color.fromARGB(175, 255, 255, 255),
                          fontSize: 11 * sss,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 5 * sss),
                  enter(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2 * sss,
                        thumbShape: RoundSliderThumbShape(
                          enabledThumbRadius: 8 * sss,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: 10 * sss,
                          vertical: 0 * sss,
                        ),
                      ),
                      child: NavSlider(
                        label:
                            "${ref.read(zoomScaleProvider).toStringAsFixed(2)}x",
                        activeColor: getAccentColor(ref),
                        divisions: 23,
                        value: sss,
                        onChangeEnd: (value) {
                          SharedPrefUtils().setOverallScale(value);
                        },
                        onChanged: (value) {
                          ref.read(zoomScaleProvider.notifier).state = value;
                          appWindow.minSize = Size(
                            ConstantVar.minWindowWidth *
                                ref.read(zoomScaleProvider),
                            ConstantVar.minWindowHeight *
                                ref.read(zoomScaleProvider),
                          );
                          appWindow.size = Size(
                            ConstantVar.minWindowWidth *
                                ref.read(zoomScaleProvider),
                            ConstantVar.minWindowHeight *
                                ref.read(zoomScaleProvider),
                          );
                        },
                        min: 0.85,
                        max: 2.0,
                      ),
                    ),
                  ),
                  enter(
                    child: Row(
                      children: [
                        Padding(
                          padding: EdgeInsets.only(left: 9 * sss),
                          child: Text(
                            "Ctrl+-",
                            style: GoogleFonts.outfit(
                              color: const Color.fromARGB(175, 255, 255, 255),
                              fontSize: 10 * sss,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                        Expanded(child: SizedBox()),
                        Padding(
                          padding: EdgeInsets.only(right: 9 * sss),
                          child: Text(
                            "Ctrl+=",
                            style: GoogleFonts.outfit(
                              color: const Color.fromARGB(175, 255, 255, 255),
                              fontSize: 10 * sss,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 8 * sss),
                  enter(
                    child: Padding(
                      padding: EdgeInsets.only(left: 25),
                      child: Text(
                        'Background Transparency'.tr(),
                        style: GoogleFonts.outfit(
                          color: const Color.fromARGB(175, 255, 255, 255),
                          fontSize: 11 * sss,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 5 * sss),
                  enter(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2 * sss,
                        thumbShape: RoundSliderThumbShape(
                          enabledThumbRadius: 8 * sss,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: 10 * sss,
                          vertical: 0 * sss,
                        ),
                      ),
                      child: NavSlider(
                        label: ref.read(bgTransparencyProvider).toString(),
                        activeColor: getAccentColor(ref),
                        value: ref.watch(bgTransparencyProvider).toDouble(),
                        divisions: 256,
                        onChangeEnd: (value) {
                          SharedPrefUtils().setBgTransparency(value.round());
                        },
                        onChanged: (value) {
                          ref.read(bgTransparencyProvider.notifier).state =
                              value.round();
                        },
                        min: 0,
                        max: 255,
                      ),
                    ),
                  ),
                  enter(
                    child: Row(
                      children: [
                        Padding(
                          padding: EdgeInsets.only(left: 9 * sss),
                          child: Text(
                            "Ctrl+,",
                            style: GoogleFonts.outfit(
                              color: const Color.fromARGB(175, 255, 255, 255),
                              fontSize: 10 * sss,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                        Expanded(child: SizedBox()),
                        Padding(
                          padding: EdgeInsets.only(right: 9 * sss),
                          child: Text(
                            "Ctrl+.",
                            style: GoogleFonts.outfit(
                              color: const Color.fromARGB(175, 255, 255, 255),
                              fontSize: 10 * sss,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 8 * sss),
                  enter(
                    child: Padding(
                      padding: EdgeInsets.only(left: 25),
                      child: Text(
                        'Window Border Opacity'.tr(),
                        style: GoogleFonts.outfit(
                          color: const Color.fromARGB(175, 255, 255, 255),
                          fontSize: 11 * sss,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  enter(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2 * sss,
                        thumbShape: RoundSliderThumbShape(
                          enabledThumbRadius: 8 * sss,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: 10 * sss,
                          vertical: 5 * sss,
                        ),
                      ),
                      child: NavSlider(
                        activeColor: getAccentColor(ref),
                        label: ref.read(borderOpacityProvider).toString(),
                        value: ref.watch(borderOpacityProvider).toDouble(),
                        divisions: 256,
                        onChangeEnd: (value) {
                          SharedPrefUtils().setBorderOpacity(value.round());
                        },
                        onChanged: (value) {
                          ref.read(borderOpacityProvider.notifier).state =
                              value.round();
                        },
                        min: 0,
                        max: 255,
                      ),
                    ),
                  ),
                  SizedBox(height: 8 * sss),
                  enter(
                    child: Padding(
                      padding: EdgeInsets.only(left: 25),
                      child: Text(
                        'Window Corner Radius'.tr(),
                        style: GoogleFonts.outfit(
                          color: const Color.fromARGB(175, 255, 255, 255),
                          fontSize: 11 * sss,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  enter(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2 * sss,
                        thumbShape: RoundSliderThumbShape(
                          enabledThumbRadius: 8 * sss,
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: 10 * sss,
                          vertical: 5 * sss,
                        ),
                      ),
                      child: NavSlider(
                        activeColor: getAccentColor(ref),
                        label: ref
                            .read(windowCornerRadiusProvider)
                            .toStringAsFixed(0),
                        value: ref.watch(windowCornerRadiusProvider),
                        divisions: 256,
                        onChangeEnd: (value) {
                          SharedPrefUtils().setWindowCornerRadius(value);
                        },
                        onChanged: (value) {
                          ref.read(windowCornerRadiusProvider.notifier).state =
                              value;
                        },
                        min: 0,
                        max: 50,
                      ),
                    ),
                  ),
                  SizedBox(height: 13 * sss),
                  Row(
                    children: [
                      Expanded(
                        child: enter(
                          child: StylizedTextField(
                            ref: ref,
                            sss: sss,
                            controller: _accentColorTextController,
                            labelText: "Accent Color".tr(),
                            onChanged: (String text) {
                              onAccentColorTextChanged(ref, text);
                            },
                            inputFormatters: [
                              // Only allow "#", 0-9, a-f, A-F
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[#0-9a-fA-F]'),
                              ),
                              // Max length: "#" + 6 digits
                              LengthLimitingTextInputFormatter(7),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(width: 13 * sss),
                      Expanded(
                        child: enter(
                          child: StylizedTextField(
                            ref: ref,
                            sss: sss,
                            controller: _bgColorTextController,
                            labelText: "Background Color".tr(),
                            onChanged: (String text) {
                              onBackgroundColorTextChanged(ref, text);
                            },
                            inputFormatters: [
                              // Only allow "#", 0-9, a-f, A-F
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[#0-9a-fA-F]'),
                              ),
                              // Max length: "#" + 6 digits
                              LengthLimitingTextInputFormatter(7),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 20 * sss),

                  /// GENERAL/OTHER ///
                  Row(
                    children: [
                      enter(
                        child: Padding(
                          padding: EdgeInsets.only(left: 5 * sss),
                          child: Text(
                            "General",
                            style: GoogleFonts.outfit(
                              color: Colors.white,
                              fontSize: 15 * sss,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 10 * sss),
                      Expanded(
                        child: enter(
                          child: Divider(
                            thickness: 1.5 * sss,
                            height: 0,
                            color: const Color.fromARGB(75, 255, 255, 255),
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 16 * sss),
                  enter(
                    child: StylizedDropdown(
                      ref: ref,
                      sss: sss,
                      labelText: 'Language'.tr(),
                      items:
                          context.supportedLocales
                              .map((locale) => locale.toLanguageName())
                              .toList(),
                      selectedItem: context.locale.toLanguageName(),
                      onChanged: (languageName) {
                        if (languageName == null) return;

                        final locale = context.supportedLocales.firstWhere(
                          (locale) => locale.toLanguageName() == languageName,
                        );

                        context.setLocale(locale);
                        ref.read(alertDialogShownProvider.notifier).state =
                            true;

                        showDialog(
                          context: context,
                          barrierDismissible: false,
                          builder:
                              (dialogContext) =>
                                  ChangeLanguageDialog(locale: locale),
                        );
                      },
                    ),
                  ),
                  SizedBox(height: 15 * sss),
                  enter(
                    child: Center(
                      child: Text(
                        "Alt+T",
                        style: GoogleFonts.outfit(
                          color: const Color.fromARGB(175, 255, 255, 255),
                          fontSize: 10 * sss,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                  enter(
                    child: StylizedElevatedButton(
                      title: "Reset Window Position".tr(),
                      onPressed: () async {
                        await windowManager.center();
                      },
                      sss: sss,
                      ref: ref,
                    ),
                  ),
                  SizedBox(height: 15 * sss),
                  enter(
                    child: StylizedElevatedButton(
                      title: "Check for Update".tr(),
                      onPressed: () async {
                        if (Platform.isWindows) {
                          await autoUpdater.checkForUpdates();
                        } else if (Platform.isLinux) {
                          try {
                            if (!await launchUrl(
                              Uri.parse(ConstantVar.urlNrmmReleases),
                            )) {}
                          } catch (_) {}
                        }
                      },
                      sss: sss,
                      ref: ref,
                    ),
                  ),
                  SizedBox(height: 15 * sss),
                  enter(
                    child: StylizedElevatedButton(
                      title: "Exit".tr(),
                      onPressed: () {
                        exit(0);
                      },
                      sss: sss,
                      ref: ref,
                    ),
                  ),
                  SizedBox(height: 15 * sss),
                  enter(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        StylizedNetworkImageButtonLaunchUrl(
                          linkToBeLaunched: ref.watch(supportLinkProvider),
                          linkImage: ConstantVar.urlSupportIcon,
                          linkImageFocused: ConstantVar.urlSupportIconOnHover,
                          tooltipMessage: "Support the development",
                          sss: sss,
                        ),
                        SizedBox(width: 30 * sss),
                        StylizedNetworkImageButtonLaunchUrl(
                          linkToBeLaunched: ref.watch(contactLinkProvider),
                          linkImage: ConstantVar.urlContactIcon,
                          linkImageFocused: ConstantVar.urlContactIconOnHover,
                          tooltipMessage: "Report a problem",
                          sss: sss,
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 15 * sss),

                  /// EMPTY NAV ITEM ///
                  NavItem(
                    onConfirm: () {},
                    builder: (ctx, isSelected) => SizedBox(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  late final AnimationController _animController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );

  String appVersion = "";
  late TextEditingController _modsFolderFieldController;
  late TextEditingController _targetProcessFieldController;
  late TextEditingController _accentColorTextController;
  late TextEditingController _bgColorTextController;
  bool _isPickingModsFolder = false;
  String? _modsFolderFieldErrorText;

  Future<void> _getAppVersion() async {
    final info = await PackageInfo.fromPlatform();
    setState(() {
      appVersion = "v${info.version}+${info.buildNumber}";
    });
  }

  void _saveModsFolderPath(String value) {
    final sanitizedPath = ModsPathValidator.sanitizePath(value);
    if (sanitizedPath == null) {
      return;
    }
    value = sanitizedPath;
    switch (ref.read(targetGameProvider)) {
      case TargetGame.Wuthering_Waves:
        SharedPrefUtils().setWuwaModsPath(value);
        break;
      case TargetGame.Genshin_Impact:
        SharedPrefUtils().setGenshinModsPath(value);
        break;
      case TargetGame.Honkai_Star_Rail:
        SharedPrefUtils().setHsrModsPath(value);
        break;
      case TargetGame.Zenless_Zone_Zero:
        SharedPrefUtils().setZzzModsPath(value);
        break;
      case TargetGame.Arknights_Endfield:
        SharedPrefUtils().setEndfieldModsPath(value);
        break;
      default:
        break;
    }
  }

  Future<void> _validateModsFolderField(String path) async {
    final modsPathStatus = await ModsPathValidator.validate(path);

    if (modsPathStatus == ModsPathStatus.valid) {
      ref.read(validModsPath.notifier).state = ModsPathValidator.sanitizePath(
        path,
      );
    } else {
      ref.read(validModsPath.notifier).state = null;
    }

    ref.read(modsPathStatusProvider.notifier).state = modsPathStatus;

    if (modsPathStatus == ModsPathStatus.invalidNotExist) {
      setState(() {
        _modsFolderFieldErrorText = "Folder not found".tr();
      });
    } else if (modsPathStatus.isFullyInvalid) {
      setState(() {
        _modsFolderFieldErrorText = "Not a valid Mods folder".tr();
      });
    } else {
      setState(() {
        _modsFolderFieldErrorText = null;
      });
    }
  }

  Future<void> _pickModsFolder() async {
    if (_isPickingModsFolder) return; // Prevent multiple triggers
    setState(() {
      _isPickingModsFolder = true;
    });

    String? initialDir =
        await Directory(_modsFolderFieldController.text).exists()
            ? _modsFolderFieldController.text
            : null;
    try {
      String? selectedDirectory = await FilePicker.platform.getDirectoryPath(
        lockParentWindow: true,
        dialogTitle: 'Please select "Mods" folder'.tr(),
        initialDirectory: initialDir,
      );

      if (selectedDirectory != null) {
        _modsFolderFieldController.text = selectedDirectory;
        _saveModsFolderPath(selectedDirectory);
        await _validateModsFolderField(selectedDirectory);
      }
    } finally {
      setState(() {
        _isPickingModsFolder = false;
      });
    }
  }

  String _getTargetProcessHintText() {
    switch (ref.watch(targetGameProvider)) {
      case TargetGame.Wuthering_Waves:
        return '${'Example:'.tr()} Client-Win64-Shipping.exe';
      case TargetGame.Genshin_Impact:
        return '${'Example:'.tr()} GenshinImpact.exe';
      case TargetGame.Honkai_Star_Rail:
        return '${'Example:'.tr()} StarRail.exe';
      case TargetGame.Zenless_Zone_Zero:
        return '${'Example:'.tr()} ZenlessZoneZero.exe';
      case TargetGame.Arknights_Endfield:
        return '${'Example:'.tr()} Endfield.exe';
      default:
        return '';
    }
  }

  String _getModsPathHintText() {
    switch (ref.watch(targetGameProvider)) {
      case TargetGame.Wuthering_Waves:
        return '${'Example:'.tr()} D:\\XXMI Launcher\\WWMI\\Mods';
      case TargetGame.Genshin_Impact:
        return '${'Example:'.tr()} D:\\XXMI Launcher\\GIMI\\Mods';
      case TargetGame.Honkai_Star_Rail:
        return '${'Example:'.tr()} D:\\XXMI Launcher\\SRMI\\Mods';
      case TargetGame.Zenless_Zone_Zero:
        return '${'Example:'.tr()} D:\\XXMI Launcher\\ZZMI\\Mods';
      case TargetGame.Arknights_Endfield:
        return '${'Example:'.tr()} D:\\XXMI Launcher\\EFMI\\Mods';
      default:
        return '';
    }
  }

  void _loadTargetProcessField(TargetGame targetGame) {
    switch (targetGame) {
      case TargetGame.Wuthering_Waves:
        _targetProcessFieldController.text =
            SharedPrefUtils().getWuwaTargetProcess();
        break;
      case TargetGame.Genshin_Impact:
        _targetProcessFieldController.text =
            SharedPrefUtils().getGenshinTargetProcess();
        break;
      case TargetGame.Honkai_Star_Rail:
        _targetProcessFieldController.text =
            SharedPrefUtils().getHsrTargetProcess();
        break;
      case TargetGame.Zenless_Zone_Zero:
        _targetProcessFieldController.text =
            SharedPrefUtils().getZzzTargetProcess();
        break;
      case TargetGame.Arknights_Endfield:
        _targetProcessFieldController.text =
            SharedPrefUtils().getEndfieldTargetProcess();
        break;
      default:
        break;
    }
  }

  void _loadModsFolderField(TargetGame targetGame) {
    switch (targetGame) {
      case TargetGame.Wuthering_Waves:
        _modsFolderFieldController.text = SharedPrefUtils().getWuwaModsPath();
        break;
      case TargetGame.Genshin_Impact:
        _modsFolderFieldController.text =
            SharedPrefUtils().getGenshinModsPath();
        break;
      case TargetGame.Honkai_Star_Rail:
        _modsFolderFieldController.text = SharedPrefUtils().getHsrModsPath();
        break;
      case TargetGame.Zenless_Zone_Zero:
        _modsFolderFieldController.text = SharedPrefUtils().getZzzModsPath();
        break;
      case TargetGame.Arknights_Endfield:
        _modsFolderFieldController.text =
            SharedPrefUtils().getEndfieldModsPath();
        break;
      default:
        break;
    }
    _validateModsFolderField(_modsFolderFieldController.text);
  }

  Future<void> _onManageModsClicked() async {
    ref.read(alertDialogShownProvider.notifier).state = true;
    await showDialog(
      barrierDismissible: false,
      context: context,
      builder:
          (context) =>
              UpdateModDialog(modsPath: _modsFolderFieldController.text),
    );
  }

  WineHelperState _helperState = WineHelperState.notConnected;
  String _helperMessage = ''; // error text when failed

  void _helperStoppedListener() {
    _setHelperState(WineHelperState.notConnected);
  }

  void _setHelperState(WineHelperState state, [String message = '']) {
    if (!mounted) return;
    setState(() {
      _helperState = state;
      _helperMessage = message;
    });
  }

  Future<void> _onConnectHelperClicked() async {
    _setHelperState(WineHelperState.connecting);

    final game = await WineGame.find(_targetProcessFieldController.text);
    if (game == null) {
      _setHelperState(WineHelperState.failed, 'Start the game first'.tr());
      return;
    }

    try {
      // Same prefix already running: instant. Other game's prefix: switches helper.
      await wineHelper.start(game);
      _setHelperState(WineHelperState.connected);
    } catch (error) {
      _setHelperState(WineHelperState.failed, error.toString());
    }
  }

  String _wineHelperStatusText() => switch (_helperState) {
    WineHelperState.notConnected => 'Start your game first, then connect.'.tr(),
    WineHelperState.connecting => 'Connecting...'.tr(),
    WineHelperState.connected => 'Connected'.tr(),
    WineHelperState.failed => _helperMessage,
  };

  Color _wineHelperStatusColor() => switch (_helperState) {
    WineHelperState.connected => Colors.green,
    WineHelperState.failed => Colors.red,
    WineHelperState.notConnected => Colors.yellow,
    _ => const Color.fromARGB(175, 255, 255, 255),
  };

  void _onSaveModsCustomizationsClicked() {
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color.fromARGB(
        100,
        0,
        0,
        0,
      ), // lighter, so the blur can be seen
      builder:
          (context) => NavDialog(
            sss: ref.watch(zoomScaleProvider),
            title: 'Restoring mods',
            canClose: false,
            content: const Text('Please wait...'),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  ref.read(alertDialogShownProvider.notifier).state = false;
                },
                child: Text(
                  'Cancel'.tr(),
                  style: GoogleFonts.outfit(color: getAccentColor(ref)),
                ),
              ),
            ],
          ),
    );
    return;
    if (ref.read(validModsPath) == null) return;
    ref.read(alertDialogShownProvider.notifier).state = true;
    showDialog(
      barrierDismissible: false,
      context: context,
      builder:
          (context) => Transform.scale(
            scale: ref.watch(zoomScaleProvider),
            child: SaveModCustomizationsDialog(
              validModsPath: ref.read(validModsPath)!,
            ),
          ),
    );
  }

  void _onModRestoreConfirm(List<Directory> modDirs, List<File> modArchives) {
    //modArchives is empty for restore function
    ref.read(alertDialogShownProvider.notifier).state = true;
    showDialog(
      barrierDismissible: false,
      context: context,
      builder: (context) => RestoreModDialog(modDirs: modDirs),
    );
  }

  final _sixDigitHex = RegExp(r'^[0-9a-fA-F]{6}$');

  /// (33, 149, 243) -> "#2195f3"
  String rgbToHex((int red, int green, int blue) rgb) {
    final red = rgb.$1.clamp(0, 255);
    final green = rgb.$2.clamp(0, 255);
    final blue = rgb.$3.clamp(0, 255);

    final rgbValue = (red << 16) | (green << 8) | blue;
    return '#${rgbValue.toRadixString(16).padLeft(6, '0')}';
  }

  /// "#FF8800" -> (255, 136, 0), or defaultRgb if invalid
  (int red, int green, int blue) hexToRgb(
    String hex,
    (int, int, int) defaultRgb,
  ) {
    final cleanHex = hex.replaceFirst('#', '');
    if (!_sixDigitHex.hasMatch(cleanHex)) return defaultRgb;

    final rgbValue = int.parse(cleanHex, radix: 16); // safe, already validated

    final red = (rgbValue >> 16) & 0xFF;
    final green = (rgbValue >> 8) & 0xFF;
    final blue = rgbValue & 0xFF;

    return (red, green, blue);
  }

  void onAccentColorTextChanged(WidgetRef ref, String text) {
    final rgb = hexToRgb(text, (33, 149, 243));
    ref.read(accentColorProvider.notifier).state = rgb;
    SharedPrefUtils().setSavedAccentColor(rgb.$1, rgb.$2, rgb.$3);
  }

  void onBackgroundColorTextChanged(WidgetRef ref, String text) {
    final rgb = hexToRgb(text, (0, 0, 0));
    ref.read(backgroundColorProvider.notifier).state = rgb;
    SharedPrefUtils().setSavedBgColor(rgb.$1, rgb.$2, rgb.$3);
  }
}
