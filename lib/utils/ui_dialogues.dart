import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:no_reload_mod_manager/data/mod_data.dart';
import 'package:no_reload_mod_manager/main.dart';
import 'package:no_reload_mod_manager/utils/archive_manager.dart';
import 'package:no_reload_mod_manager/utils/auto_group_icon.dart';
import 'package:no_reload_mod_manager/utils/constant_var.dart';
import 'package:no_reload_mod_manager/utils/custom_group_folder_icon.dart';
import 'package:no_reload_mod_manager/utils/force_read_as_utf8.dart';
import 'package:no_reload_mod_manager/utils/keypress_simulator_manager.dart';
import 'package:no_reload_mod_manager/utils/mod_manager.dart';
import 'package:no_reload_mod_manager/utils/mods_path_validator.dart';
import 'package:no_reload_mod_manager/utils/shared_pref.dart';
import 'package:no_reload_mod_manager/utils/state_providers.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

class GenerateGroupIcoFileDialog extends ConsumerStatefulWidget {
  final String validModsPath;
  const GenerateGroupIcoFileDialog({super.key, required this.validModsPath});

  @override
  ConsumerState<GenerateGroupIcoFileDialog> createState() =>
      _GenerateGroupIcoFileDialogState();
}

class _GenerateGroupIcoFileDialogState
    extends ConsumerState<GenerateGroupIcoFileDialog> {
  final ScrollController _scrollController = ScrollController();
  bool _showConfirm = true;
  bool _isLoading = false;
  List<TextSpan> contents = [];

  @override
  void initState() {
    super.initState();
    showWarning();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void showWarning() {
    setState(() {
      contents = [
        TextSpan(
          text: "Generate ico files for all group folders?".tr(),
          style: GoogleFonts.outfit(
            color: Colors.grey,
            fontWeight: FontWeight.w400,
            fontSize: 14,
          ),
        ),

        TextSpan(
          text:
              "It may takes some times depending on how many groups you have."
                  .tr(),
          style: GoogleFonts.outfit(
            color: const Color.fromARGB(255, 255, 255, 255),
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
      ];
    });
  }

  Future<void> generateIcons() async {
    setState(() {
      _showConfirm = false;
      _isLoading = true;
    });

    final String managedPath = p.join(
      widget.validModsPath,
      ConstantVar.managedFolderName,
    );

    setState(() {
      contents = [];
    });

    final modGroups = await getGroupFolders(managedPath);

    for (var group in modGroups) {
      setState(() {
        contents = [
          ...contents,
          TextSpan(
            text: "Generating folder icon".tr(args: [p.basename(group.$1)]),
            style: GoogleFonts.outfit(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ];
      });

      await setFolderIcon(group.$1, p.join(group.$1, 'icon.png'));

      setState(() {
        final newContents = List<TextSpan>.from(contents);
        newContents.removeLast();
        newContents.add(
          TextSpan(
            text: "Generated folder icon".tr(args: [p.basename(group.$1)]),
            style: GoogleFonts.outfit(color: Colors.white, fontSize: 14),
          ),
        );
        contents = newContents;
      });
      await _scrollToBottom();
    }

    setState(() {
      _isLoading = false;
      contents = [
        ...contents,
        TextSpan(
          text: "Task completed!".tr(),
          style: GoogleFonts.outfit(
            color: Colors.green,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ];
    });
  }

  Future<void> _scrollToBottom() async {
    // Wait until scrollController has a valid position
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_scrollController.hasClients) return;

    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            "Generate group folder icon".tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                child: RichText(text: TextSpan(children: contents)),
              ),
            ),
          ),
          actions:
              _showConfirm
                  ? [
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                      },
                      child: Text(
                        'Cancel'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await generateIcons();
                      },
                      child: Text(
                        'Confirm'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ]
                  : _isLoading
                  ? []
                  : [
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                      },
                      child: Text(
                        'Confirm'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ],
        ),
      ],
    );
  }
}

class ChangeLanguageDialog extends ConsumerWidget {
  final Locale locale;
  const ChangeLanguageDialog({super.key, required this.locale});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            'Change language'.tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: SingleChildScrollView(
              child: RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: 'Language changed, please Restart.'.tr(),
                      style: GoogleFonts.outfit(color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                ref.read(alertDialogShownProvider.notifier).state = false;
                checkToRelaunch(forcedRelaunch: true);
              },
              child: Text(
                'Restart'.tr(),
                style: GoogleFonts.outfit(color: getAccentColor(ref)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class PrefCorruptedDialog extends ConsumerStatefulWidget {
  const PrefCorruptedDialog({super.key});

  @override
  ConsumerState<PrefCorruptedDialog> createState() =>
      _PrefCorruptedDialogState();
}

class _PrefCorruptedDialogState extends ConsumerState<PrefCorruptedDialog> {
  final ScrollController _scrollController = ScrollController();
  List<TextSpan> contents = [];

  @override
  void initState() {
    super.initState();
    showCorruptedPrefInfo();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> showCorruptedPrefInfo() async {
    setState(() {
      contents = [];
      contents.add(
        TextSpan(
          text:
              "Settings data corrupted. Data automatically deleted to prevent error."
                  .tr(),
          style: GoogleFonts.outfit(color: Colors.white),
        ),
      );
      contents.add(
        TextSpan(
          text:
              "Make sure to re-check 'Mods Path' and anything else, on Settings tab."
                  .tr(),
          style: GoogleFonts.outfit(
            color: Colors.white,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
      contents.add(
        TextSpan(
          text: "Don't worry, mod datas are still fine!".tr(),
          style: GoogleFonts.outfit(
            color: Colors.green,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    });

    await _scrollToBottom();
  }

  Future<void> _scrollToBottom() async {
    // Wait until scrollController has a valid position
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_scrollController.hasClients) return;

    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            'Warning'.tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                child: RichText(text: TextSpan(children: contents)),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                ref.read(alertDialogShownProvider.notifier).state = false;
              },
              child: Text(
                'Close'.tr(),
                style: GoogleFonts.outfit(color: getAccentColor(ref)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class SupportAndStatsDialog extends ConsumerStatefulWidget {
  const SupportAndStatsDialog({super.key});

  @override
  ConsumerState<SupportAndStatsDialog> createState() =>
      _SupportAndStatsDialogState();
}

class _SupportAndStatsDialogState extends ConsumerState<SupportAndStatsDialog> {
  final ScrollController _scrollController = ScrollController();
  int _modsCount = 0;
  int _groupsCount = 0;
  int _daysUsed = 0;
  bool _usedSinceV1 = false;

  bool _answered = false;
  String? _choice;
  bool _isYes = false;
  Timer? _closeTimer;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadStats() async {
    _modsCount = 0;
    _groupsCount = ref.read(modGroupDataProvider).length;

    for (var group in ref.read(modGroupDataProvider)) {
      _modsCount += group.modsInGroup.length - 1;
    }

    DateTime? firstLaunch;
    final prefDir = Directory(
      p.dirname(await SharedPrefUtils().getSharedPrefPath()),
    );
    if (await prefDir.exists()) {
      final ttfFiles =
          await prefDir
              .list()
              .where(
                (entity) =>
                    entity is File && p.extension(entity.path) == '.ttf',
              )
              .cast<File>()
              .toList();

      for (final file in ttfFiles) {
        final modified = await file.lastModified();
        if (firstLaunch == null || modified.isBefore(firstLaunch)) {
          firstLaunch = modified;
        }
      }
    }

    _daysUsed =
        firstLaunch != null ? DateTime.now().difference(firstLaunch).inDays : 0;

    final modsPath = ref.read(validModsPath);
    if (modsPath != null) {
      final oldJsonPath = p.join(
        modsPath,
        ConstantVar.managedFolderName,
        "moddata.json",
      );

      if (await File(oldJsonPath).exists()) {
        final oldJsonFileModification = await File(oldJsonPath).lastModified();

        if (oldJsonFileModification.year == 2025) {
          _usedSinceV1 = true;
        }
      }
    }

    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToBottom();
    });
  }

  Future<void> _handleAnswer(String choice, {required bool isYes}) async {
    setState(() {
      _answered = true;
      _choice = choice;
      _isYes = isYes;
    });

    _closeTimer = Timer(const Duration(seconds: 1), () {
      if (mounted) {
        Navigator.of(context).pop();
        ref.read(alertDialogShownProvider.notifier).state = false;
      }
    });

    if (!_isYes) return;
    try {
      if (!await launchUrl(Uri.parse(ref.read(supportLinkProvider)))) {}
    } catch (_) {}

    await _scrollToBottom();
  }

  Future<void> _scrollToBottom() async {
    // Wait until scrollController has a valid position
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_scrollController.hasClients) return;

    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Center(
            child: Text(
              'Statistics'.tr(),
              style: GoogleFonts.outfit(
                fontWeight: FontWeight.w600,
                fontSize: 18,
              ),
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
                scrollbars: false,
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children:
                      _answered
                          ? _buildAnsweredContent()
                          : _buildQuestionContent(),
                ),
              ),
            ),
          ),
          contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 10),
          actionsAlignment: MainAxisAlignment.center,
          actions:
              _answered
                  ? []
                  : [
                    TextButton(
                      onPressed: () => _handleAnswer('No'.tr(), isYes: false),
                      child: Text(
                        'No'.tr(),
                        style: GoogleFonts.outfit(
                          color: getAccentColor(ref),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _handleAnswer('Yes'.tr(), isYes: true),
                      child: Text(
                        'Yes'.tr(),
                        style: GoogleFonts.outfit(
                          color: getAccentColor(ref),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
        ),
      ],
    );
  }

  List<Widget> _buildQuestionContent() {
    return [
      Image.asset('assets/images/camellya_peek.webp', height: 100),
      const SizedBox(height: 16),
      Text(
        '${'Groups'.tr()}: $_groupsCount',
        style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      const SizedBox(height: 4),
      Text(
        '${'Mods'.tr()}: $_modsCount',
        style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      const SizedBox(height: 4),
      Text(
        'Days used'.tr(args: [_daysUsed.toString()]),
        style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      if (_usedSinceV1) ...[
        const SizedBox(height: 4),
        Text(
          "Using NRMM since v1".tr(),
          style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ],
      const SizedBox(height: 15),
      Text(
        "NRMM runs on donations alone".tr(),
        textAlign: TextAlign.center,
        style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      Text(
        "Support the dev?".tr(),
        style: GoogleFonts.outfit(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: Colors.green,
        ),
      ),
    ];
  }

  List<Widget> _buildAnsweredContent() {
    return [
      Text(
        "Support the dev?".tr(),
        style: GoogleFonts.outfit(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Colors.green,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        _choice ?? '',
        style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      const SizedBox(height: 16),
      Image.asset(
        _isYes
            ? 'assets/images/encore_wow.webp'
            : 'assets/images/verina_sad.webp',
        height: 100,
      ),
    ];
  }
}

//-------------------------------------MOD MANAGER--------------------------------------
//-------------------------------------MOD MANAGER--------------------------------------
//-------------------------------------MOD MANAGER--------------------------------------
class OnDropModFolderDialog extends ConsumerStatefulWidget {
  final String dialogTitleText;
  final List<Directory> droppedFolders;
  final List<File> droppedArchives;
  final String? copyDestination;
  final Function onConfirmFunction;
  final TextSpan? additionalContent;
  final bool forRestorer;

  const OnDropModFolderDialog({
    super.key,
    required this.dialogTitleText,
    required this.droppedFolders,
    required this.copyDestination,
    required this.onConfirmFunction,
    required this.additionalContent,
    required this.droppedArchives,
    this.forRestorer = false,
  });

  @override
  ConsumerState<OnDropModFolderDialog> createState() =>
      _OnDropFolderDialogState();
}

class _OnDropFolderDialogState extends ConsumerState<OnDropModFolderDialog> {
  final ScrollController _scrollController = ScrollController();
  bool _showClose = false;
  List<Directory> validFolders = [];
  List<File> validArchives = [];
  List<Directory> foldersOnManagedPath = [];
  List<Directory> foldersOnThisToolPath = [];
  List<Directory> parentFolderOfManagedPath = [];
  List<Directory> parentFolderOfThisToolPath = [];
  List<Directory> parentFolderOfDestPath = [];
  List<TextSpan> contents = [
    TextSpan(
      text: "Checking folders...".tr(),
      style: GoogleFonts.outfit(color: Colors.white, fontSize: 14),
    ),
  ];

  Future<bool> isValidFolder(Directory f) async {
    if (widget.forRestorer ||
        (!isUnderManagedFolder(f.path) &&
            !isFolderOnThisToolPath(f) &&
            !await isParentOfManagedFolder(f.path) &&
            !isParentOfThisToolPath(f) &&
            !isParentOfDestFolder(f))) {
      return true;
    }
    return false;
  }

  bool isUnderManagedFolder(String inputPath) {
    var dir = Directory(p.normalize(inputPath));

    // Walk up to root
    while (true) {
      final folderName = p.basename(dir.path);
      if (folderName.toLowerCase() == '_managed_') {
        return true;
      }

      final parent = dir.parent;
      if (parent.path == dir.path) break; // Reached root
      dir = parent;
    }

    return false;
  }

  bool isFolderOnThisToolPath(Directory f) {
    String thisToolExePath = Platform.resolvedExecutable;
    String thisToolPath = p.dirname(thisToolExePath);
    if (p.isWithin(thisToolPath, p.normalize(f.path))) {
      return true;
    }
    return false;
  }

  ///////////////
  /// Recursively checks if the given [dirPath] or any of its subdirectories
  /// contains a folder named '_MANAGED_' (case-insensitive).
  Future<bool> isParentOfManagedFolder(String dirPath) async {
    Directory dir;

    if (Platform.isWindows) {
      dir = Directory(r"\\?\" + dirPath.replaceFirst(r"\\?\", ''));
    } else {
      dir = Directory(dirPath);
    }

    if (!await dir.exists()) return false;

    // Check if the base name of the given path is '_MANAGED_'
    final currentName = p.basename(dirPath);
    if (currentName.toLowerCase() == '_managed_') return true;

    // Recursively list all subdirectories
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is Directory) {
        final folderName = p.basename(entity.path);
        if (folderName.toLowerCase() == '_managed_') {
          return true;
        }
      }
    }

    return false;
  }

  bool isParentOfThisToolPath(Directory f) {
    String thisToolExePath = Platform.resolvedExecutable;
    String thisToolPath = p.dirname(thisToolExePath);
    if (p.isWithin(f.path, p.normalize(thisToolPath)) ||
        f.path == thisToolPath) {
      return true;
    }
    return false;
  }

  bool isParentOfDestFolder(Directory f) {
    if (widget.copyDestination != null) {
      if (p.isWithin(f.path, p.normalize(widget.copyDestination!))) {
        return true;
      }
    }
    return false;
  }

  Future<List<Directory>> getParentFoldersWithManaged(
    List<Directory> droppedFolders,
  ) async {
    final results = await Future.wait(
      droppedFolders.map((f) async => await isParentOfManagedFolder(f.path)),
    );

    // Now filter using the results
    final filteredFolders = <Directory>[];
    for (int i = 0; i < results.length; i++) {
      if (results[i]) {
        filteredFolders.add(droppedFolders[i]);
      }
    }

    return filteredFolders;
  }

  Future<List<Directory>> getValidFolders(
    List<Directory> droppedFolders,
  ) async {
    final results = await Future.wait(
      droppedFolders.map((f) async => await isValidFolder(f)),
    );

    // Now filter using the results
    final filteredFolders = <Directory>[];
    for (int i = 0; i < results.length; i++) {
      if (results[i]) {
        filteredFolders.add(droppedFolders[i]);
      }
    }

    return filteredFolders;
  }

  @override
  void initState() {
    super.initState();
    checkFoldersAndArchives();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> checkFoldersAndArchives() async {
    final mValidFolders = await getValidFolders(widget.droppedFolders);
    ////////////////////
    final mFoldersOnManagedPath =
        widget.droppedFolders
            .where((f) => isUnderManagedFolder(f.path))
            .toList();
    final mFoldersOnThisToolPath =
        widget.droppedFolders.where((f) => isFolderOnThisToolPath(f)).toList();
    //////////////////////
    final mParentFolderOfManagedPath = await getParentFoldersWithManaged(
      widget.droppedFolders,
    );
    final mParentFolderOfThisToolPath =
        widget.droppedFolders.where((f) => isParentOfThisToolPath(f)).toList();
    final mParentFolderOfDestPath =
        widget.droppedFolders.where((f) => isParentOfDestFolder(f)).toList();
    /////////////////////
    setState(() {
      validFolders = mValidFolders;
      if (!widget.forRestorer) {
        validArchives = widget.droppedArchives;
        foldersOnManagedPath = mFoldersOnManagedPath;
        foldersOnThisToolPath = mFoldersOnThisToolPath;
        parentFolderOfManagedPath = mParentFolderOfManagedPath;
        parentFolderOfThisToolPath = mParentFolderOfThisToolPath;
        parentFolderOfDestPath = mParentFolderOfDestPath;
      }
    });

    await addContent();
  }

  Future<void> addContent() async {
    List<TextSpan> resultLogs = [];
    resultLogs.add(
      TextSpan(
        text: "Valid folders detected:".tr(),
        style: GoogleFonts.outfit(
          color: Colors.green,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    );
    for (File archive in validArchives) {
      resultLogs.add(
        TextSpan(
          text: "${p.basename(archive.path)}\n",
          style: GoogleFonts.outfit(
            color: Colors.grey,
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      );
    }
    for (Directory folder in validFolders) {
      resultLogs.add(
        TextSpan(
          text: "${p.basename(folder.path)}\n",
          style: GoogleFonts.outfit(
            color: Colors.grey,
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      );
    }
    if (validFolders.isEmpty && validArchives.isEmpty) {
      resultLogs.add(
        TextSpan(
          text: "${'None'.tr()}\n",
          style: GoogleFonts.outfit(
            color: Colors.grey,
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      );
    }

    //IN _MANAGED_ PATH
    if (foldersOnManagedPath.isNotEmpty) {
      resultLogs.add(
        TextSpan(
          text: "Folders excluded (on _MANAGED_ path):".tr(),
          style: GoogleFonts.outfit(
            color: Colors.red,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      );
    }
    for (Directory folder in foldersOnManagedPath) {
      resultLogs.add(
        TextSpan(
          text: "${p.basename(folder.path)}\n",
          style: GoogleFonts.outfit(
            color: Colors.grey,
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      );
    }
    if (foldersOnManagedPath.isNotEmpty) {
      resultLogs.add(
        TextSpan(
          text: "Please move these folders outside first".tr(),
          style: GoogleFonts.outfit(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontWeight: FontWeight.w400,
            fontSize: 13,
          ),
        ),
      );
    }

    //IN TOOL PATH
    if (foldersOnThisToolPath.isNotEmpty) {
      resultLogs.add(
        TextSpan(
          text: "Folders excluded for safety (on this tool exe path):".tr(),
          style: GoogleFonts.outfit(
            color: Colors.red,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      );
    }
    for (Directory folder in foldersOnThisToolPath) {
      resultLogs.add(
        TextSpan(
          text: "${p.basename(folder.path)}\n",
          style: GoogleFonts.outfit(
            color: Colors.grey,
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      );
    }
    if (foldersOnThisToolPath.isNotEmpty) {
      resultLogs.add(
        TextSpan(
          text:
              "Adding folders from this tool path might break this tool functionality"
                  .tr(),
          style: GoogleFonts.outfit(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontWeight: FontWeight.w400,
            fontSize: 13,
          ),
        ),
      );
    }

    //IS PARENT OF TOOL PATH
    if (parentFolderOfThisToolPath.isNotEmpty) {
      resultLogs.add(
        TextSpan(
          text:
              "Folders excluded for safety (parent folder of this tool exe path):"
                  .tr(),
          style: GoogleFonts.outfit(
            color: Colors.red,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      );
    }
    for (Directory folder in parentFolderOfThisToolPath) {
      resultLogs.add(
        TextSpan(
          text: "${p.basename(folder.path)}\n",
          style: GoogleFonts.outfit(
            color: Colors.grey,
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      );
    }
    if (parentFolderOfThisToolPath.isNotEmpty) {
      resultLogs.add(
        TextSpan(
          text: "This folder contains this tool exe file".tr(),
          style: GoogleFonts.outfit(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontWeight: FontWeight.w400,
            fontSize: 13,
          ),
        ),
      );
    }

    //IS PARENT OF DEST FOLDER
    if (parentFolderOfDestPath.isNotEmpty) {
      resultLogs.add(
        TextSpan(
          text:
              "Folders excluded because folder is parent folder of target group folder:"
                  .tr(),
          style: GoogleFonts.outfit(
            color: Colors.red,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      );
    }
    for (Directory folder in parentFolderOfDestPath) {
      resultLogs.add(
        TextSpan(
          text: "${p.basename(folder.path)}\n",
          style: GoogleFonts.outfit(
            color: Colors.grey,
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      );
    }
    if (parentFolderOfDestPath.isNotEmpty) {
      resultLogs.add(
        TextSpan(
          text:
              "This folder contains the target group folder/parent folder of target group"
                  .tr(),
          style: GoogleFonts.outfit(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontWeight: FontWeight.w400,
            fontSize: 13,
          ),
        ),
      );
    }

    //IS PARENT OF MANAGED FOLDER
    if (parentFolderOfManagedPath.isNotEmpty) {
      resultLogs.add(
        TextSpan(
          text: "Folders excluded to prevent unexpected error:".tr(),
          style: GoogleFonts.outfit(
            color: Colors.red,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      );
    }
    for (Directory folder in parentFolderOfManagedPath) {
      resultLogs.add(
        TextSpan(
          text: "${p.basename(folder.path)}\n",
          style: GoogleFonts.outfit(
            color: Colors.grey,
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      );
    }
    if (parentFolderOfManagedPath.isNotEmpty) {
      resultLogs.add(
        TextSpan(
          text:
              "This folder contains subfolders with name _MANAGED_ or is parent folder of _MANAGED_ folder"
                  .tr(),
          style: GoogleFonts.outfit(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontWeight: FontWeight.w400,
            fontSize: 13,
          ),
        ),
      );
    }

    if (widget.additionalContent != null) {
      resultLogs.add(widget.additionalContent!);
    }

    setState(() {
      _showClose = true;
      contents = resultLogs;
    });

    await _scrollToBottom();
  }

  Future<void> _scrollToBottom() async {
    // Wait until scrollController has a valid position
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_scrollController.hasClients) return;

    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            widget.dialogTitleText,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                child: RichText(text: TextSpan(children: contents)),
              ),
            ),
          ),
          actions:
              _showClose
                  ? [
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                      },
                      child: Text(
                        'Cancel'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                    if (validFolders.isNotEmpty || validArchives.isNotEmpty)
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).pop();
                          ref.read(alertDialogShownProvider.notifier).state =
                              false;
                          widget.onConfirmFunction(validFolders, validArchives);
                        },
                        child: Text(
                          'Confirm'.tr(),
                          style: GoogleFonts.outfit(color: Colors.green),
                        ),
                      ),
                  ]
                  : [],
        ),
      ],
    );
  }
}

class CopyModDialog extends ConsumerStatefulWidget {
  final List<Directory> modDirs;
  final List<File> modArchives;
  final String modsPath;
  final String targetGroupPath;
  const CopyModDialog({
    super.key,
    required this.modDirs,
    required this.modArchives,
    required this.modsPath,
    required this.targetGroupPath,
  });

  @override
  ConsumerState<CopyModDialog> createState() => _CopyModDialogState();
}

class _CopyModDialogState extends ConsumerState<CopyModDialog> {
  final ScrollController _scrollController = ScrollController();
  bool _showConfirm = false;
  bool _showClose = false;
  bool _showPasswordTextfield = true;
  List<TextSpan> contents = [];
  Map<String, String> passwordedArchives = {};
  bool needUpdateModData = false;

  @override
  void initState() {
    super.initState();
    copyMods();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> copyMods({bool proceed = false}) async {
    //ARCHIVE CHECK PASSWORD
    if (!proceed) {
      for (var archive in widget.modArchives) {
        bool isPassworded = await SevenZip.instance.isEncrypted(archive.path);
        if (isPassworded) {
          setState(() {
            passwordedArchives = {...passwordedArchives, archive.path: ''};
          });
        }
      }

      if (passwordedArchives.isNotEmpty) {
        setState(() {
          _showConfirm = true;
        });
        return;
      } else {
        proceed = true;
      }
    }

    if (proceed) {
      setState(() {
        contents = [];
        _showPasswordTextfield = false;
        contents.add(
          TextSpan(
            text: 'Copying mods...'.tr(),
            style: GoogleFonts.outfit(color: Colors.white),
          ),
        );
      });
    }

    List<TextSpan> operationLogs = [];

    //MOD FOLDERs
    for (var folder in widget.modDirs) {
      Directory? disabledFolder = await renameSourceFolderToBeDisabledPrefix(
        folder,
      );
      if (disabledFolder != null) {
        String destFolderName = removeAllDisabledPrefixes(
          p.basename(disabledFolder.path),
        );

        try {
          String destDirPath = p.join(widget.targetGroupPath, destFolderName);
          destDirPath = await checkForDuplicateFolderName(destDirPath);

          await copyDirectory(disabledFolder, Directory(destDirPath));

          //Even though source folder already disabled, after successfully copied, just delete it. Actually just simulating cut/move.
          //Rename source folder is also the same as testing whether that folder is used by other programs or not.
          await deleteUnusedFolder(disabledFolder);

          //make sure the mod folder directly contains files not another nested folder
          await unwrapSingleFolderNesting(destDirPath);
          operationLogs.add(
            TextSpan(
              text: 'Folder copied'.tr(args: [p.basename(folder.path)]),
              style: GoogleFonts.outfit(
                color: Colors.green,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
          );
          needUpdateModData = true;
        } catch (_) {
          operationLogs.add(
            TextSpan(
              text:
                  '${'Error! Cannot copy folder'.tr(args: [p.basename(folder.path)])}.\n${ConstantVar.defaultErrorInfo}\n\n',
              style: GoogleFonts.outfit(color: Colors.red, fontSize: 14),
            ),
          );
        }
      } else {
        operationLogs.add(
          TextSpan(
            text:
                '${'Error! Cannot copy folder'.tr(args: [p.basename(folder.path)])}.\n${ConstantVar.defaultErrorInfo}\n\n',
            style: GoogleFonts.outfit(color: Colors.red, fontSize: 14),
          ),
        );
      }
    }

    //MOD ARCHIVEs
    for (var archive in widget.modArchives) {
      String destFolderName = removeAllDisabledPrefixes(
        p.basenameWithoutExtension(archive.path),
      );
      try {
        //group_x/archiveName
        String destDirPath = p.join(widget.targetGroupPath, destFolderName);
        destDirPath = await checkForDuplicateFolderName(destDirPath);

        //extract
        final extractResult = await SevenZip.instance.extract(
          archive.path,
          outputDir: destDirPath,
          password: passwordedArchives[archive.path] ?? '',
        );

        if (extractResult.success) {
          //make sure the mod folder directly contains files not another nested folder
          await unwrapSingleFolderNesting(destDirPath);
        } else {
          try {
            if (Platform.isWindows) {
              await Directory(
                r"\\?\" + destDirPath.replaceFirst(r"\\?\", ''),
              ).delete(recursive: true);
            } else {
              await Directory(destDirPath).delete(recursive: true);
            }
          } catch (_) {}
          if (extractResult.wrongPassword) {
            throw Exception("Wrong password");
          } else {
            throw Exception("Failed to extract");
          }
        }

        operationLogs.add(
          TextSpan(
            text: 'Archive extracted'.tr(args: [p.basename(archive.path)]),
            style: GoogleFonts.outfit(
              color: Colors.green,
              fontSize: 13,
              fontWeight: FontWeight.w400,
            ),
          ),
        );
        needUpdateModData = true;
      } catch (e) {
        if (e.toString().contains("Wrong password")) {
          operationLogs.add(
            TextSpan(
              text: 'Archive wrong password'.tr(
                args: [p.basename(archive.path)],
              ),
              style: GoogleFonts.outfit(color: Colors.red, fontSize: 14),
            ),
          );
        } else if (e.toString().contains("Failed to extract")) {
          operationLogs.add(
            TextSpan(
              text: 'Error! Archive not supported'.tr(
                args: [p.basename(archive.path)],
              ),
              style: GoogleFonts.outfit(color: Colors.red, fontSize: 14),
            ),
          );
        } else {
          operationLogs.add(
            TextSpan(
              text:
                  '${'Error! Cannot extract mod archive'.tr(args: [p.basename(archive.path)])}.\n${ConstantVar.defaultErrorInfo}\n\n',
              style: GoogleFonts.outfit(color: Colors.red, fontSize: 14),
            ),
          );
        }
      }
    }

    setState(() {
      _showClose = true;
      contents = operationLogs;
    });

    await _scrollToBottom();
  }

  Future<Directory?> renameSourceFolderToBeDisabledPrefix(
    Directory folder,
  ) async {
    final parent = folder.parent.path;
    final originalName = p.basename(folder.path);
    final newName = 'DISABLED$originalName';
    final newPath = p.join(parent, newName);

    if (originalName.toLowerCase().startsWith('disabled')) {
      return folder;
    } else {
      try {
        return await folder.rename(newPath);
      } catch (_) {
        return null;
      }
    }
  }

  Future<void> deleteUnusedFolder(Directory folder) async {
    Directory dir;
    if (Platform.isWindows) {
      dir = Directory(r"\\?\" + folder.path.replaceFirst(r"\\?\", ''));
    } else {
      dir = Directory(folder.path);
    }
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  }

  String removeAllDisabledPrefixes(String input) {
    return input.replaceFirst(
      RegExp(r'^(disabled\s*)+', caseSensitive: false),
      '',
    );
  }

  Future<String> checkForDuplicateFolderName(String destPath) async {
    String fixedDestPath = destPath;
    while (await Directory(fixedDestPath).exists()) {
      fixedDestPath = '${fixedDestPath}_';
    }
    return fixedDestPath;
  }

  Future<void> copyDirectory(Directory source, Directory destination) async {
    final Directory sourceDir;
    final Directory destDir;

    if (Platform.isWindows) {
      sourceDir = Directory(r"\\?\" + source.path.replaceFirst(r"\\?\", ''));
      destDir = Directory(r"\\?\" + destination.path.replaceFirst(r"\\?\", ''));
    } else {
      sourceDir = Directory(source.path);
      destDir = Directory(destination.path);
    }
    try {
      if (!await destDir.exists()) {
        await destDir.create(recursive: true);
      }

      await for (FileSystemEntity entity in sourceDir.list(recursive: false)) {
        final newPath = p.join(destDir.path, p.basename(entity.path));
        if (entity is File) {
          await entity.copy(newPath);
        } else if (entity is Directory) {
          await copyDirectory(entity, Directory(newPath));
        }
      }
    } catch (_) {
      throw Exception("Error");
    }
  }

  Future<void> _scrollToBottom() async {
    // Wait until scrollController has a valid position
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_scrollController.hasClients) return;

    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  void _onCloseClicked() {
    if (needUpdateModData) {
      showUpdateModSnackbar(
        context,
        ProviderScope.containerOf(context, listen: false),
      );
      triggerRefresh(ref);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            'Copy mods'.tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_showPasswordTextfield)
                      ...passwordedArchives.entries.map((e) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.basename(e.key),
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w400,
                                color: Colors.grey,
                                fontSize: 12,
                              ),
                              textAlign: TextAlign.start,
                            ),
                            SizedBox(height: 3),
                            TextField(
                              obscureText: true,
                              decoration: InputDecoration(
                                isDense: true,
                                disabledBorder: InputBorder.none,
                                hintText: 'Archive password'.tr(),
                                hintStyle: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w300,
                                  color: const Color.fromARGB(
                                    80,
                                    255,
                                    255,
                                    255,
                                  ),
                                  fontSize: 13,
                                ),
                              ),
                              maxLines: 1,
                              keyboardType: TextInputType.none,
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w400,
                                color: Colors.white,
                                fontSize: 13,
                              ),
                              inputFormatters: [
                                FilteringTextInputFormatter.deny(
                                  RegExp(r'[\n\r\u0085\u2028\u2029]'),
                                ),
                              ],
                              onChanged: (value) {
                                passwordedArchives[e.key] = value;
                              },
                              onSubmitted: (value) {
                                passwordedArchives[e.key] = value;
                              },
                            ),
                            SizedBox(height: 16),
                          ],
                        );
                      }),

                    RichText(text: TextSpan(children: contents)),
                  ],
                ),
              ),
            ),
          ),
          actions:
              _showClose
                  ? [
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                        _onCloseClicked();
                      },
                      child: Text(
                        'Close'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ]
                  : _showConfirm
                  ? [
                    TextButton(
                      onPressed: () {
                        copyMods(proceed: true);
                      },
                      child: Text(
                        'Confirm'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ]
                  : [],
        ),
      ],
    );
  }
}

class UpdateModDialog extends ConsumerStatefulWidget {
  final String modsPath;
  const UpdateModDialog({super.key, required this.modsPath});

  @override
  ConsumerState<UpdateModDialog> createState() => _UpdateModDialogState();
}

class _UpdateModDialogState extends ConsumerState<UpdateModDialog> {
  final ScrollController _scrollController = ScrollController();
  bool _showClose = false;
  bool _needReload = false;
  List<TextSpan> contents = [];

  @override
  void initState() {
    super.initState();
    validatingModsPath();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> validatingModsPath() async {
    setState(() {
      contents = [];
      contents.add(
        TextSpan(
          text: 'Validating Mods Path...'.tr(),
          style: GoogleFonts.outfit(color: Colors.white),
        ),
      );
    });

    final modsPathStatus = await ModsPathValidator.validate(widget.modsPath);
    ref.read(modsPathStatusProvider.notifier).state = modsPathStatus;

    switch (modsPathStatus) {
      case ModsPathStatus.invalidNotExist:
        setState(() {
          _showClose = true;
          contents = [
            TextSpan(
              text: "Mods path does not exist.".tr(),
              style: GoogleFonts.outfit(color: Colors.red),
            ),
          ];
        });
        break;
      case ModsPathStatus.invalidNotModsFolder:
        setState(() {
          _showClose = true;
          contents = [
            TextSpan(
              text:
                  "Invalid Mods path. Make sure you're targeting the \"Mods\" folder."
                      .tr(),
              style: GoogleFonts.outfit(color: Colors.red),
            ),
          ];
        });
        break;
      case ModsPathStatus.invalidMissingD3dx:
        setState(() {
          _showClose = true;
          contents = [
            TextSpan(
              text:
                  "Invalid Mods path. Cannot find d3dx.ini next to the \"Mods\" folder."
                      .tr(),
              style: GoogleFonts.outfit(color: Colors.red),
            ),
          ];
        });
        break;
      case ModsPathStatus.invalidMissingDll:
        setState(() {
          _showClose = true;
          contents = [
            TextSpan(
              text:
                  "Invalid Mods path. Cannot find d3d11.dll next to the \"Mods\" folder."
                      .tr(),
              style: GoogleFonts.outfit(color: Colors.red),
            ),
          ];
        });
        break;
      default:
        setState(() {
          contents = [
            TextSpan(
              text: "Modifying mods...".tr(),
              style: GoogleFonts.outfit(color: Colors.white),
            ),
          ];
        });
    }

    if (!modsPathStatus.isFullyInvalid) {
      await manageMods(p.normalize(widget.modsPath));
    }
  }

  Future<void> manageMods(String modsPath) async {
    final operationResults = await updateModData(
      modsPath,
      (needReload) {
        setState(() {
          _needReload = needReload;
        });
      },
      ref.read(targetGameProvider),
      ref.read(updatedKnownModdingLibsProvider),
    );
    setState(() {
      _showClose = true;
      contents = operationResults;
    });
    await _scrollToBottom();
    final groupFolders = await getGroupFolders(
      p.join(modsPath, ConstantVar.managedFolderName),
    );

    //No need to update mod data
    await SharedPrefUtils().setCurrentTargetGameNeedUpdateMod(
      ref.read(targetGameProvider),
      false,
    );

    //Auto group Icon
    final futures = <Future>[];

    for (var group in groupFolders) {
      final iconPath = p.join(group.$1, 'icon.png');
      final iconFile = File(iconPath);

      if (!await iconFile.exists()) {
        if (!context.mounted) return;
        futures.add(tryGetIcon(group.$1, ref.read(targetGameProvider)));
      }
    }

    await Future.wait(futures);
  }

  Future<void> _scrollToBottom() async {
    // Wait until scrollController has a valid position
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_scrollController.hasClients) return;

    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            'Manage mods'.tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
                scrollbars: false,
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                child: RichText(text: TextSpan(children: contents)),
              ),
            ),
          ),
          actions:
              _showClose
                  ? [
                    _needReload
                        ? TextButton(
                          onPressed: () async {
                            Navigator.of(context).pop();
                            ref.read(alertDialogShownProvider.notifier).state =
                                false;
                            await simulateKeyF10();
                            triggerRefresh(ref);
                          },
                          child: Text(
                            'Close & Reload'.tr(),
                            style: GoogleFonts.outfit(
                              color: getAccentColor(ref),
                            ),
                          ),
                        )
                        : TextButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            ref.read(alertDialogShownProvider.notifier).state =
                                false;
                            triggerRefresh(ref);
                          },
                          child: Text(
                            'Close'.tr(),
                            style: GoogleFonts.outfit(
                              color: getAccentColor(ref),
                            ),
                          ),
                        ),
                  ]
                  : [],
        ),
      ],
    );
  }
}

class RestoreModDialog extends ConsumerStatefulWidget {
  final List<Directory> modDirs;
  const RestoreModDialog({super.key, required this.modDirs});

  @override
  ConsumerState<RestoreModDialog> createState() => _RestoreModDialogState();
}

class _RestoreModDialogState extends ConsumerState<RestoreModDialog> {
  final ScrollController _scrollController = ScrollController();
  bool _showClose = false;
  List<TextSpan> contents = [];

  @override
  void initState() {
    super.initState();
    restoreMods();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> restoreMods() async {
    setState(() {
      contents = [];
      contents.add(
        TextSpan(
          text: 'Restoring mods...'.tr(),
          style: GoogleFonts.outfit(color: Colors.white),
        ),
      );
    });
    final operationResults = await restoreManagedMod(widget.modDirs);
    setState(() {
      _showClose = true;
      contents = operationResults;
    });
    await _scrollToBottom();
  }

  Future<void> _scrollToBottom() async {
    // Wait until scrollController has a valid position
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_scrollController.hasClients) return;

    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            'Restore mods'.tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                child: RichText(text: TextSpan(children: contents)),
              ),
            ),
          ),
          actions:
              _showClose
                  ? [
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                      },
                      child: Text(
                        'Close'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ]
                  : [],
        ),
      ],
    );
  }
}

class ExtractModCasualDialog extends ConsumerStatefulWidget {
  final String archivePath;
  const ExtractModCasualDialog({super.key, required this.archivePath});

  @override
  ConsumerState<ExtractModCasualDialog> createState() =>
      _ExtractModCasualDialogState();
}

class _ExtractModCasualDialogState
    extends ConsumerState<ExtractModCasualDialog> {
  final ScrollController _scrollController = ScrollController();
  bool _showConfirm = false;
  bool _showConfirmExtract = true;
  bool _showClose = false;
  bool _showPasswordTextfield = true;
  List<TextSpan> contents = [];
  Map<String, String> passwordedArchives = {};

  @override
  void initState() {
    super.initState();
    setState(() {
      contents = [
        TextSpan(
          text: 'Extract this archive here?'.tr(),
          style: GoogleFonts.outfit(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      ];
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> extractFile({bool proceed = false}) async {
    setState(() {
      _showConfirmExtract = false;
      contents = [];
    });
    //ARCHIVE CHECK PASSWORD
    if (!proceed) {
      bool isPassworded = await SevenZip.instance.isEncrypted(
        widget.archivePath,
      );
      if (isPassworded) {
        setState(() {
          passwordedArchives = {...passwordedArchives, widget.archivePath: ''};
        });
      }

      if (passwordedArchives.isNotEmpty) {
        setState(() {
          _showConfirm = true;
        });
        return;
      } else {
        proceed = true;
      }
    }

    if (proceed) {
      setState(() {
        contents = [];
        _showPasswordTextfield = false;
        contents.add(
          TextSpan(
            text: 'Extracting file...'.tr(),
            style: GoogleFonts.outfit(color: Colors.white),
          ),
        );
      });
    }

    List<TextSpan> operationLogs = [];

    //MOD ARCHIVEs
    String destFolderName = p.basenameWithoutExtension(widget.archivePath);
    String destPath = p.dirname(widget.archivePath);
    try {
      //group_x/archiveName
      String destDirPath = p.join(destPath, destFolderName);
      destDirPath = await checkForDuplicateFolderName(destDirPath);

      //extract
      final extractResult = await SevenZip.instance.extract(
        widget.archivePath,
        outputDir: destDirPath,
        password: passwordedArchives[widget.archivePath] ?? '',
      );

      if (extractResult.success) {
        //make sure the mod folder directly contains files not another nested folder
        await unwrapSingleFolderNesting(destDirPath);
      } else {
        try {
          if (Platform.isWindows) {
            await Directory(
              r"\\?\" + destDirPath.replaceFirst(r"\\?\", ''),
            ).delete(recursive: true);
          } else {
            await Directory(destDirPath).delete(recursive: true);
          }
        } catch (_) {}
        if (extractResult.wrongPassword) {
          throw Exception("Wrong password");
        } else {
          throw Exception("Failed to extract");
        }
      }

      operationLogs.add(
        TextSpan(
          text: 'Archive extracted'.tr(args: [p.basename(widget.archivePath)]),
          style: GoogleFonts.outfit(
            color: Colors.green,
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
        ),
      );
    } catch (e) {
      if (e.toString().contains("Wrong password")) {
        operationLogs.add(
          TextSpan(
            text: 'Archive wrong password'.tr(
              args: [p.basename(widget.archivePath)],
            ),
            style: GoogleFonts.outfit(color: Colors.red, fontSize: 14),
          ),
        );
      } else if (e.toString().contains("Failed to extract")) {
        operationLogs.add(
          TextSpan(
            text: 'Error! Archive not supported'.tr(
              args: [p.basename(widget.archivePath)],
            ),
            style: GoogleFonts.outfit(color: Colors.red, fontSize: 14),
          ),
        );
      } else {
        operationLogs.add(
          TextSpan(
            text:
                '${'Error! Cannot extract mod archive'.tr(args: [p.basename(widget.archivePath)])}.\n${ConstantVar.defaultErrorInfo}\n\n',
            style: GoogleFonts.outfit(color: Colors.red, fontSize: 14),
          ),
        );
      }
    }

    setState(() {
      _showClose = true;
      contents = operationLogs;
    });

    await _scrollToBottom();
  }

  Future<String> checkForDuplicateFolderName(String destPath) async {
    String fixedDestPath = destPath;
    while (await Directory(fixedDestPath).exists()) {
      fixedDestPath = '${fixedDestPath}_';
    }
    return fixedDestPath;
  }

  Future<void> _scrollToBottom() async {
    // Wait until scrollController has a valid position
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_scrollController.hasClients) return;

    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  void _onCloseClicked() {
    triggerRefresh(ref);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            'Extract file'.tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_showPasswordTextfield)
                      ...passwordedArchives.entries.map((e) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.basename(e.key),
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w400,
                                color: Colors.grey,
                                fontSize: 12,
                              ),
                              textAlign: TextAlign.start,
                            ),
                            SizedBox(height: 3),
                            TextField(
                              obscureText: true,
                              decoration: InputDecoration(
                                isDense: true,
                                disabledBorder: InputBorder.none,
                                hintText: 'Archive password'.tr(),
                                hintStyle: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w300,
                                  color: const Color.fromARGB(
                                    80,
                                    255,
                                    255,
                                    255,
                                  ),
                                  fontSize: 13,
                                ),
                              ),
                              maxLines: 1,
                              keyboardType: TextInputType.none,
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.w400,
                                color: Colors.white,
                                fontSize: 13,
                              ),
                              inputFormatters: [
                                FilteringTextInputFormatter.deny(
                                  RegExp(r'[\n\r\u0085\u2028\u2029]'),
                                ),
                              ],
                              onChanged: (value) {
                                passwordedArchives[e.key] = value;
                              },
                              onSubmitted: (value) {
                                passwordedArchives[e.key] = value;
                              },
                            ),
                            SizedBox(height: 16),
                          ],
                        );
                      }),

                    RichText(text: TextSpan(children: contents)),
                  ],
                ),
              ),
            ),
          ),
          actions:
              _showClose
                  ? [
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                        _onCloseClicked();
                      },
                      child: Text(
                        'Close'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ]
                  : _showConfirmExtract
                  ? [
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                      },
                      child: Text(
                        'Close'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        extractFile(proceed: false);
                      },
                      child: Text(
                        'Confirm'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ]
                  : _showConfirm
                  ? [
                    TextButton(
                      onPressed: () {
                        extractFile(proceed: true);
                      },
                      child: Text(
                        'Confirm'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ]
                  : [],
        ),
      ],
    );
  }
}

class DuplicatedUtilitiesDialog extends ConsumerStatefulWidget {
  final List<String> utilityPaths;
  const DuplicatedUtilitiesDialog({super.key, required this.utilityPaths});

  @override
  ConsumerState<DuplicatedUtilitiesDialog> createState() =>
      _DuplicatedUtilitiesDialogState();
}

class _DuplicatedUtilitiesDialogState
    extends ConsumerState<DuplicatedUtilitiesDialog> {
  final ScrollController _scrollController = ScrollController();
  List<TextSpan> contents = [];

  @override
  void initState() {
    super.initState();
    showPaths();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> showPaths() async {
    setState(() {
      contents = [];
      for (var path in widget.utilityPaths) {
        contents.add(
          TextSpan(
            text: '$path\n\n',
            style: GoogleFonts.outfit(color: Colors.white),
          ),
        );
      }
    });

    await _scrollToBottom();
  }

  Future<void> _scrollToBottom() async {
    // Wait until scrollController has a valid position
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_scrollController.hasClients) return;

    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  Future<void> _disableAllUtilities() async {
    for (var path in widget.utilityPaths) {
      String newPath = p.join(p.dirname(path), "DISABLED${p.basename(path)}");
      try {
        await File(path).rename(newPath);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            'Details'.tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                child: RichText(text: TextSpan(children: contents)),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                Navigator.of(context).pop();
                ref.read(alertDialogShownProvider.notifier).state = false;
                await _disableAllUtilities();
              },
              child: Text(
                'Disable all'.tr(),
                style: GoogleFonts.outfit(color: getAccentColor(ref)),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                ref.read(alertDialogShownProvider.notifier).state = false;
              },
              child: Text(
                'Close'.tr(),
                style: GoogleFonts.outfit(color: getAccentColor(ref)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

////////////////////////
///
///

class RemoveModGroupDialog extends ConsumerStatefulWidget {
  final String name;
  final String validModsPath;
  final String modOrGroupPath;
  final bool isGroup;
  const RemoveModGroupDialog({
    super.key,
    required this.name,
    required this.validModsPath,
    required this.modOrGroupPath,
    required this.isGroup,
  });

  @override
  ConsumerState<RemoveModGroupDialog> createState() =>
      _RemoveModGroupDialogState();
}

class _RemoveModGroupDialogState extends ConsumerState<RemoveModGroupDialog> {
  final ScrollController _scrollController = ScrollController();
  bool _showConfirm = true;
  bool _isLoading = false;
  List<TextSpan> contents = [];

  @override
  void initState() {
    super.initState();
    showWarning();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void showWarning() {
    setState(() {
      contents = [
        TextSpan(
          text: "${widget.name}\n",
          style: GoogleFonts.outfit(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        TextSpan(
          text:
              widget.isGroup
                  ? "Removing group will make the mods inside the group can be used again without mod manager."
                      .tr()
                  : "Removing mod will make the mod can be used again without mod manager."
                      .tr(),
          style: GoogleFonts.outfit(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        TextSpan(
          text: "Folder will be moved".tr(
            args: ["Mods/${ConstantVar.managedRemovedFolderName}"],
          ),
          style: GoogleFonts.outfit(color: Colors.grey, fontSize: 14),
        ),
      ];
    });
  }

  Future<void> renameOrMoveFolder() async {
    setState(() {
      _showConfirm = false;
      _isLoading = true;
      contents = [
        TextSpan(
          text: "Loading...".tr(),
          style: GoogleFonts.outfit(color: Colors.white, fontSize: 14),
        ),
      ];
    });
    String baseFolderName = p.basename(widget.modOrGroupPath);
    String managedPath = p.join(
      widget.validModsPath,
      ConstantVar.managedRemovedFolderName,
    );
    String availableFolderName = await _getAvailableFolderName(
      baseFolderName,
      managedPath,
    );
    String destPath = p.join(managedPath, availableFolderName);

    try {
      if (!await Directory(managedPath).exists()) {
        if (Platform.isWindows) {
          await Directory(
            r"\\?\" + managedPath.replaceFirst(r"\\?\", ''),
          ).create(recursive: true);
        } else {
          await Directory(managedPath).create(recursive: true);
        }
      }

      Directory movedDir = await Directory(
        widget.modOrGroupPath,
      ).rename(destPath);
      List<TextSpan> operationLogs = await restoreManagedMod([movedDir]);
      operationLogs.insert(
        0,
        TextSpan(
          text: "Folder moved to unmanaged".tr(
            args: ['Mods/${ConstantVar.managedRemovedFolderName}'],
          ),
          style: GoogleFonts.outfit(color: Colors.green, fontSize: 14),
        ),
      );

      setState(() {
        contents = operationLogs;
      });
    } catch (_) {
      setState(() {
        contents = [
          TextSpan(
            text:
                "${'Failed to move folder'.tr()}.\n${ConstantVar.defaultErrorInfo}",
            style: GoogleFonts.outfit(color: Colors.red, fontSize: 14),
          ),
        ];
      });
    }

    setState(() {
      _isLoading = false;
    });

    await _scrollToBottom();
  }

  Future<String> _getAvailableFolderName(
    String baseFolderName,
    String destParentPath,
  ) async {
    String folderName = baseFolderName;
    while (await Directory(p.join(destParentPath, folderName)).exists()) {
      folderName = "${folderName}_";
    }
    return folderName;
  }

  Future<void> _scrollToBottom() async {
    // Wait until scrollController has a valid position
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_scrollController.hasClients) return;

    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  void _onConfirmToUpdateModClicked() {
    String? modsPath = ref.read(validModsPath);
    if (modsPath != null) {
      showUpdateModSnackbar(
        context,
        ProviderScope.containerOf(context, listen: false),
      );
      triggerRefresh(ref);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            widget.isGroup ? 'Remove group'.tr() : 'Remove mod'.tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                child: RichText(text: TextSpan(children: contents)),
              ),
            ),
          ),
          actions:
              _showConfirm
                  ? [
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                      },
                      child: Text(
                        'Cancel'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await renameOrMoveFolder();
                      },
                      child: Text(
                        'Confirm'.tr(),
                        style: GoogleFonts.outfit(color: Colors.red),
                      ),
                    ),
                  ]
                  : _isLoading
                  ? []
                  : [
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                        _onConfirmToUpdateModClicked();
                      },
                      child: Text(
                        'Confirm'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ],
        ),
      ],
    );
  }
}

class EditModLinkDialog extends ConsumerStatefulWidget {
  final File modLinkFile;
  const EditModLinkDialog({super.key, required this.modLinkFile});

  @override
  ConsumerState<EditModLinkDialog> createState() => _EditModLinkDialogState();
}

class _EditModLinkDialogState extends ConsumerState<EditModLinkDialog> {
  final textController = TextEditingController();
  @override
  void initState() {
    super.initState();
    loadModLink();
  }

  Future<void> loadModLink() async {
    try {
      String url = await forceReadAsStringUtf8(widget.modLinkFile);
      textController.text = url;
    } catch (_) {}
  }

  @override
  void dispose() {
    textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            'Mod link'.tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: TextField(
            controller: textController,
            decoration: InputDecoration(
              isDense: true,
              disabledBorder: InputBorder.none,
              hintText: 'https://modlink.example',
              hintStyle: GoogleFonts.outfit(
                fontWeight: FontWeight.w400,
                color: const Color.fromARGB(30, 255, 255, 255),
                fontSize: 14,
              ),
            ),
            maxLines: null,
            keyboardType: TextInputType.none,
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w400,
              color: Colors.white,
              fontSize: 13,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.deny(
                RegExp(r'[\n\r\u0085\u2028\u2029]'),
              ),
            ],
          ),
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
            TextButton(
              onPressed: () async {
                Navigator.of(context).pop();
                await widget.modLinkFile.writeAsString(textController.text);
              },
              child: Text(
                'Confirm'.tr(),
                style: GoogleFonts.outfit(color: getAccentColor(ref)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class SaveModCustomizationsDialog extends ConsumerStatefulWidget {
  final String validModsPath;
  const SaveModCustomizationsDialog({super.key, required this.validModsPath});

  @override
  ConsumerState<SaveModCustomizationsDialog> createState() =>
      _SaveModCustomizationsDialogState();
}

class _SaveModCustomizationsDialogState
    extends ConsumerState<SaveModCustomizationsDialog> {
  final ScrollController _scrollController = ScrollController();
  bool _showConfirm = true;
  bool _isLoading = false;
  bool _showClose = false;
  List<TextSpan> contents = [];

  @override
  void initState() {
    super.initState();
    showWarning();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> showWarning() async {
    setState(() {
      contents = [
        TextSpan(
          text: 'Save mod customizations?'.tr(),
          style: GoogleFonts.outfit(
            color: Colors.grey,
            fontWeight: FontWeight.w400,
            fontSize: 14,
          ),
        ),
        TextSpan(
          text:
              "It is recommended to reload the mods with F10 first and wait until the process is complete"
                  .tr(),
          style: GoogleFonts.outfit(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
      ];
    });
  }

  ({bool isAscii, String result}) checkAscii(String s) {
    final buffer = StringBuffer();
    bool allAscii = true;
    bool inNonAscii = false;

    for (final rune in s.runes) {
      final isCharAscii = rune <= 127;
      if (!isCharAscii) allAscii = false;

      if (!isCharAscii && !inNonAscii) {
        buffer.write('|');
        inNonAscii = true;
      } else if (isCharAscii && inNonAscii) {
        buffer.write('|');
        inNonAscii = false;
      }
      buffer.writeCharCode(rune);
    }
    if (inNonAscii) buffer.write('|');

    return (isAscii: allAscii, result: buffer.toString());
  }

  List<InlineSpan> _buildPathSpans(String relativePath) {
    final (isAscii: _, result: marked) = checkAscii(relativePath);
    final parts = marked.split('|');
    final spans = <InlineSpan>[];
    for (var i = 0; i < parts.length; i++) {
      if (parts[i].isEmpty) continue;
      final isNonAscii = i.isOdd;
      spans.add(
        TextSpan(
          text: parts[i],
          style: GoogleFonts.outfit(
            color: isNonAscii ? Colors.red : Colors.grey,
            fontWeight: FontWeight.w400,
            fontSize: 13,
          ),
        ),
      );
    }
    return spans;
  }

  Future<void> saveModsCustomizations() async {
    setState(() {
      _showConfirm = false;
      _isLoading = true;
    });

    setState(() {
      contents = [
        TextSpan(
          text: "Loading...".tr(),
          style: GoogleFonts.outfit(color: Colors.white, fontSize: 14),
        ),
      ];
    });

    final String d3dxUserPath = p.join(
      p.dirname(widget.validModsPath),
      "d3dx_user.ini",
    );

    if (!await File(d3dxUserPath).exists()) {
      setState(() {
        _showClose = true;
        contents = [
          TextSpan(
            text: "File d3dx_user.ini does not exist".tr(),
            style: GoogleFonts.outfit(color: Colors.red),
          ),
        ];
      });
    } else if (!await Directory(widget.validModsPath).exists()) {
      setState(() {
        _showClose = true;
        contents = [
          TextSpan(
            text:
                "Only mods inside the _MANAGED_ folder can have their customizations saved. Try pressing \"Update Mod Data\" first to create the folder."
                    .tr(),
            style: GoogleFonts.outfit(color: Colors.red),
          ),
        ];
      });
    } else {
      //SAVE LOGIC
      final d3dxUserFile = File(d3dxUserPath);

      // Read d3dx_user.ini file as lines
      List<String> d3dxUserLines = [];
      try {
        d3dxUserLines = await forceReadAsLinesUtf8(d3dxUserFile);
      } catch (_) {}

      final rawSavedValues = _getRawSavedValues(
        d3dxUserLines,
      ); // Example: mods\_managed_\something = 1

      // Malformed line (contains $\, or contains multiple $) which can occurs in old version of 3dmigoto/XXMI DLL
      // Example: mods\something\$\mods\abc = 1
      // Example: mods\something\abc$\mods\abc = 1
      // (after "something\" should actually be non ascii chars, but not handled correctly)

      bool malformedD3dxUserFile = false;
      final potentiallyTriggeringBugPaths = <String>{};

      for (final rawSavedValue in rawSavedValues) {
        if (!rawSavedValue.contains(r"$\")) continue;

        malformedD3dxUserFile = true;

        final folderPaths =
            rawSavedValue.split(r"$\").where((e) => e.startsWith("mods")).map((
              e,
            ) {
              final lastSlash = e.lastIndexOf(r"\");
              if (lastSlash != -1) {
                return e.substring(0, lastSlash + 1);
              }

              return e;
            }).toList();

        if (folderPaths.length > 1) {
          folderPaths.removeLast(); //last entry is not malformed
        }

        for (final relFolderPath in folderPaths) {
          final Directory mentionedFolder;
          if (Platform.isWindows) {
            mentionedFolder = Directory(
              r"\\?\" +
                  p
                      .join(p.dirname(widget.validModsPath), relFolderPath)
                      .replaceFirst(r"\\?\", ''),
            );
          } else {
            mentionedFolder = Directory(
              p.join(p.dirname(widget.validModsPath), relFolderPath),
            );
          }

          if (!await mentionedFolder.exists()) continue;

          await for (final e in mentionedFolder.list(recursive: false)) {
            final name = p.basename(e.path);

            final isRelevant =
                (e is Directory) || (e is File && name.endsWith("ini"));

            if (isRelevant) {
              final (isAscii: ok, result: markedName) = checkAscii(name);
              if (!ok) {
                potentiallyTriggeringBugPaths.add(
                  Platform.isWindows
                      ? e.path.replaceFirst(r"\\?\", '')
                      : e.path,
                );
              }
            }
          }
        }
      }

      // NamespaceAndVarName, Value
      final List<(String, double)> keyValues = [];

      // For each string, split it into key-value pairs based on the last '='
      for (final rawSavedValue in rawSavedValues) {
        final parts = rawSavedValue.split('=');
        final valStr = parts.last.trim();

        final val = double.tryParse(valStr);
        if (val == null) continue;

        final key = parts.first.trim();
        keyValues.add((key, val));
      }

      // Namespace, VarName, Value
      List<(String, String, double)> finalKeyValues = [];

      for (final (key, value) in keyValues) {
        final lastSlash = key.lastIndexOf(r'\');
        if (lastSlash == -1) continue;

        final prefix = key.substring(0, lastSlash);
        final varName = key.substring(lastSlash + 1).trim();

        finalKeyValues.add((prefix, varName, value));
      }

      final iniFilePaths = await findIniFilesRecursiveExcludeDisabled(
        widget.validModsPath,
      );

      // Namespace, FullPath
      final List<(String, String)> namespaceAndPathPairs = [];

      final basePath = File(d3dxUserPath).parent.path;

      for (final iniFilePath in iniFilePaths) {
        var namespace = await getNamespace(File(iniFilePath));

        namespace ??= p.relative(iniFilePath, from: basePath);

        namespaceAndPathPairs.add((namespace.toLowerCase(), iniFilePath));
      }

      // ini full path <> list of (varName, value)
      final Map<String, List<(String, double)>> plannedModifications = {};

      for (final (namespace, iniPath) in namespaceAndPathPairs) {
        for (final (kvNamespace, varName, value) in finalKeyValues) {
          if (kvNamespace == namespace) {
            plannedModifications.putIfAbsent(iniPath, () => []).add((
              varName,
              value,
            ));
          }
        }
      }

      await _modifyFiles(plannedModifications);

      //
      setState(() {
        _showClose = true;
        contents = [
          TextSpan(
            text:
                "Current mod customizations have been set as the default.".tr(),
            style: GoogleFonts.outfit(
              color: Colors.green,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),

          if (!malformedD3dxUserFile)
            TextSpan(
              text: "If mod customizations are still not saved".tr(),
              style: GoogleFonts.outfit(
                color: Colors.grey,
                fontWeight: FontWeight.w400,
                fontSize: 13,
              ),
            ),

          if (malformedD3dxUserFile)
            TextSpan(
              text:
                  "Some malformed entries were detected in the d3dx_user.ini file"
                      .tr(),
              style: GoogleFonts.outfit(
                color: const Color.fromARGB(255, 189, 170, 0),
                fontWeight: FontWeight.w400,
                fontSize: 14,
              ),
            ),

          if (malformedD3dxUserFile && potentiallyTriggeringBugPaths.isNotEmpty)
            TextSpan(
              text:
                  "Update to a newer XXMI DLL or rename the following files/folders"
                      .tr(),
              style: GoogleFonts.outfit(
                color: Colors.white,
                fontWeight: FontWeight.w400,
                fontSize: 14,
              ),
            ),

          if (malformedD3dxUserFile && potentiallyTriggeringBugPaths.isNotEmpty)
            TextSpan(
              children: [
                for (final e in potentiallyTriggeringBugPaths) ...[
                  const TextSpan(text: '\n'),
                  ..._buildPathSpans(
                    p.relative(e, from: p.dirname(widget.validModsPath)),
                  ),
                ],
              ],
            ),
        ];
      });
    }
    //
    await _scrollToBottom();
  }

  Future<void> _scrollToBottom() async {
    // Wait until scrollController has a valid position
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_scrollController.hasClients) return;

    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  List<String> _getRawSavedValues(List<String> lines) {
    final List<String> results = [];
    bool inConstantsSection = false;

    for (final rawLine in lines) {
      final line = rawLine.trim();

      if (line.startsWith(";")) {
        continue;
      }

      if (line.startsWith('[')) {
        final sectionName = getSectionName(line);
        inConstantsSection = (sectionName.toLowerCase() == "constants");
        continue;
      }

      if (inConstantsSection && line.startsWith(r"$") && line.contains('=')) {
        results.add(line.replaceFirst(r"$\", ""));
      }
    }

    return results;
  }

  Future<void> _modifyFiles(
    Map<String, List<(String, double)>> plannedModifications,
  ) async {
    for (final entry in plannedModifications.entries) {
      final iniPath = entry.key;
      final modifications = entry.value;

      List<String> rawLines = [];

      try {
        rawLines = await forceReadAsLinesUtf8(File(iniPath));
      } catch (_) {
        continue;
      }

      bool inConstantsSection = false;
      bool modified = false;

      for (var i = 0; i < rawLines.length; i++) {
        final line = rawLines[i].trim();

        if (line.startsWith(";")) {
          continue;
        }

        // Look for constants section
        if (line.startsWith("[")) {
          final sectionName = getSectionName(line);
          inConstantsSection = (sectionName.toLowerCase() == "constants");
          continue;
        }

        // Only if line is in constants section and line contains "$", which mean a var declaration
        if (inConstantsSection && line.contains(r'$')) {
          // Split between var and prefixes (global persist)
          final split = line.split('\$');
          final prefixes = split.first;
          // Still could be var name and its value
          final rawVarName = split.length > 1 ? split[1] : '';

          // Split prefixes
          final splitPrefixes =
              prefixes
                  .split(' ')
                  .map((p) => p.trim())
                  .where((p) => p.isNotEmpty)
                  .toList();

          bool validLine = true;
          for (final pref in splitPrefixes) {
            // Is not a valid variable line if prefixes contains word that is not "global" or "persist"
            if (!["global", "persist"].contains(pref)) {
              validLine = false;
            }
          }

          // Also not a valid line if prefixes doesn't contain "persist" and "global"
          if (!splitPrefixes.contains("persist") ||
              !splitPrefixes.contains("global")) {
            validLine = false;
          }

          // Valid only if prefixes is exactly "global" and "persist"
          if (!validLine) {
            continue;
          }

          final lastEqual = rawVarName.lastIndexOf("=");

          // Skip if the line is something like "global persist $" (empty var name)
          if (lastEqual == -1 && rawVarName.trim() == "") {
            continue;
          }

          // No value assigned yet, a var name could be written without default value ("=")
          if (lastEqual == -1) {
            // Get the var name, raw var name is something like "my_var   "
            // "   my_var  " is not valid line (e.g: "global persist $  my_var  ")
            final varName = rawVarName.trimRight();

            for (final (name, value) in modifications) {
              if (varName.toLowerCase() == name) {
                rawLines[i] = "${rawLines[i]} = $value";
                modified = true;
                break;
              }
            }
          }
          // Value already exists, which mean line contains "=", sync the value
          else {
            // Get the var name, raw var name is something like "my_var   = 0"
            // "   my_var  " is not valid line (e.g: "global persist $  my_var  = 0")

            // from "my_var  = 0" to be "my_var"
            final varName = rawVarName.substring(0, lastEqual).trimRight();

            // make sure value is valid float (or double in dart)
            final existingVal = double.tryParse(
              rawVarName.substring(lastEqual + 1).trim(),
            );

            for (final (name, value) in modifications) {
              // Only if value is not the same yet (or can't be parsed)
              if (varName.toLowerCase() == name && value != existingVal) {
                rawLines[i] = "global persist \$$varName = $value";
                modified = true;
                break;
              }
            }
          }
        }
      }

      if (modified) {
        try {
          await safeWriteIni(File(iniPath), rawLines.join('\n'));
        } catch (_) {}
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            "Save Mod Customizations".tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                child: RichText(text: TextSpan(children: contents)),
              ),
            ),
          ),
          actions:
              _showClose
                  ? [
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                      },
                      child: Text(
                        'Close'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ]
                  : _showConfirm
                  ? [
                    TextButton(
                      onPressed: () async {
                        await simulateKeyF10();
                      },
                      child: Text(
                        'Reload (F10)'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                      },
                      child: Text(
                        'Cancel'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                    TextButton(
                      onPressed: () async {
                        await saveModsCustomizations();
                      },
                      child: Text(
                        'Confirm'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ]
                  : _isLoading
                  ? []
                  : [],
        ),
      ],
    );
  }
}

sealed class _FlatItem {}

final class _GroupRow extends _FlatItem {
  final ModGroupData group;
  final int groupIndex;
  _GroupRow(this.group, this.groupIndex);
}

final class _ModRow extends _FlatItem {
  final ModData mod;
  _ModRow(this.mod);
}

class BatchDisableOrEnableModsDialog extends ConsumerStatefulWidget {
  final List<ModGroupData> groupAndModsPair;
  const BatchDisableOrEnableModsDialog({
    super.key,
    required this.groupAndModsPair,
  });

  @override
  ConsumerState<BatchDisableOrEnableModsDialog> createState() =>
      _BatchDisableOrEnableModsDialogState();
}

class _BatchDisableOrEnableModsDialogState
    extends ConsumerState<BatchDisableOrEnableModsDialog> {
  final ScrollController _scrollController = ScrollController();

  bool _showConfirm = true;
  bool _isLoading = false;
  List<TextSpan> contents = [];

  late final Map<String, (ModData, bool)> _modChecked;
  late final Map<ModGroupData, List<ModData>> _filteredMods;

  int? _expandedIndex;
  late List<_FlatItem> _flatItems;

  late final TextStyle _groupTitleStyle;
  late final TextStyle _groupPathStyle;
  late final TextStyle _modNameStyle;
  late final TextStyle _modPathStyle;
  late final TextStyle _infoStyle;

  @override
  void initState() {
    super.initState();

    _filteredMods = {
      for (final group in widget.groupAndModsPair)
        group: group.modsInGroup.where((m) => m.modPath != 'None').toList(),
    };

    _modChecked = {
      for (final e in _filteredMods.entries)
        for (final mod in e.value)
          mod.modPath: (
            mod,
            !p.basename(mod.modPath).toLowerCase().startsWith('disabled'),
          ),
    };

    _rebuildFlatItems();

    _groupTitleStyle = GoogleFonts.outfit(
      color: Colors.white,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );
    _groupPathStyle = GoogleFonts.outfit(
      color: Colors.grey,
      fontSize: 12,
      fontWeight: FontWeight.w400,
    );
    _modNameStyle = GoogleFonts.outfit(
      color: const Color.fromARGB(230, 255, 255, 255),
      fontSize: 13,
      fontWeight: FontWeight.w400,
    );
    _modPathStyle = GoogleFonts.outfit(
      color: Colors.grey,
      fontSize: 12,
      fontWeight: FontWeight.w400,
    );
    _infoStyle = GoogleFonts.outfit(
      color: Colors.grey,
      fontSize: 13,
      fontWeight: FontWeight.w400,
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _rebuildFlatItems() {
    final groups = widget.groupAndModsPair;
    _flatItems = [
      for (int i = 0; i < groups.length; i++) ...[
        _GroupRow(groups[i], i),
        if (_expandedIndex == i)
          for (final mod in _filteredMods[groups[i]]!) _ModRow(mod),
      ],
    ];
  }

  bool? _groupValue(ModGroupData group) {
    final mods = _filteredMods[group]!;
    if (mods.isEmpty) return false;

    var count = 0;
    for (final mod in mods) {
      if (_modChecked[mod.modPath]!.$2) count++;
    }
    if (count == mods.length) return true;
    if (count == 0) return false;
    return null;
  }

  void _toggleExpansion(int index) {
    setState(() {
      _expandedIndex = _expandedIndex == index ? null : index;
      _rebuildFlatItems();
    });
  }

  void _toggleGroup(ModGroupData group, bool? value) {
    final target = value ?? false;
    setState(() {
      for (final mod in _filteredMods[group]!) {
        _modChecked[mod.modPath] = (_modChecked[mod.modPath]!.$1, target);
      }
    });
  }

  void _setAll(bool value) {
    setState(() {
      for (final key in _modChecked.keys) {
        _modChecked[key] = (_modChecked[key]!.$1, value);
      }
    });
  }

  Future<void> batchDisableEnableMods() async {
    setState(() {
      _isLoading = true;
      _showConfirm = false;
      contents = [
        TextSpan(
          text: "Enabling/disabling mods...".tr(),
          style: GoogleFonts.outfit(color: Colors.white, fontSize: 14),
        ),
      ];
    });

    final failed = <(Directory, ModData)>[];

    for (final entry in _modChecked.entries) {
      final baseName = p.basename(entry.key).toLowerCase();
      final isDisabled = baseName.startsWith('disabled');
      final wantEnabled = entry.value.$2;

      if (!wantEnabled && !isDisabled) {
        if (!await completeDisableMod(entry.key)) {
          failed.add((Directory(p.dirname(entry.key)), entry.value.$1));
        }
      } else if (wantEnabled && isDisabled) {
        if (!await enableMod(entry.key)) {
          failed.add((Directory(p.dirname(entry.key)), entry.value.$1));
        }
      }
    }

    final failSpans = <TextSpan>[];
    for (final item in failed) {
      String groupName = '';
      try {
        groupName = await forceReadAsStringUtf8(
          File(p.join(item.$1.path, 'groupname')),
        );
      } catch (_) {}
      failSpans.add(
        TextSpan(
          text: "$groupName - ${item.$2.modName}\n${item.$2.modPath}\n\n",
          style: GoogleFonts.outfit(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w400,
          ),
        ),
      );
    }

    setState(() {
      _isLoading = false;
      contents =
          failed.isEmpty
              ? [
                TextSpan(
                  text: "Managed mods have been disabled/enabled".tr(),
                  style: GoogleFonts.outfit(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ]
              : [
                ...failSpans,
                TextSpan(
                  text:
                      "Some mods can't be enabled/disabled, please rename these mods manually with File Explorer."
                          .tr(),
                  style: GoogleFonts.outfit(
                    color: const Color.fromARGB(255, 189, 170, 0),
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ];
    });

    await _scrollToBottom();
  }

  Future<void> _scrollToBottom() async {
    await Future.delayed(const Duration(milliseconds: 100));
    if (!_scrollController.hasClients) return;
    await _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  Widget _buildGroupHeader(_GroupRow item) {
    final isExpanded = _expandedIndex == item.groupIndex;
    return InkWell(
      onTap: () => _toggleExpansion(item.groupIndex),
      child: Row(
        children: [
          Checkbox(
            activeColor: getAccentColor(ref),
            tristate: true,
            value: _groupValue(item.group),
            onChanged: (v) => _toggleGroup(item.group, v),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    item.group.groupName,
                    overflow: TextOverflow.ellipsis,
                    style: _groupTitleStyle,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    p.basename(item.group.groupPath),
                    overflow: TextOverflow.ellipsis,
                    style: _groupPathStyle,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            isExpanded ? Icons.expand_less : Icons.expand_more,
            color: Colors.grey,
            size: 20,
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildModRow(_ModRow item) {
    final path = item.mod.modPath;
    return Row(
      children: [
        const SizedBox(width: 25),
        Checkbox(
          activeColor: getAccentColor(ref),
          value: _modChecked[path]!.$2,
          onChanged:
              (v) => setState(() {
                _modChecked[path] = (_modChecked[path]!.$1, v!);
              }),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  item.mod.modName,
                  overflow: TextOverflow.ellipsis,
                  style: _modNameStyle,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  p.basename(path),
                  overflow: TextOverflow.ellipsis,
                  style: _modPathStyle,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scrollBehavior = ScrollConfiguration.of(context).copyWith(
      dragDevices: {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
      },
    );

    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            "Enable/disable mods".tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.7,
              minWidth:
                  !_showConfirm ? 0 : MediaQuery.of(context).size.width * 0.8,
            ),
            child:
                !_showConfirm
                    ? ScrollConfiguration(
                      behavior: scrollBehavior,
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        child: RichText(text: TextSpan(children: contents)),
                      ),
                    )
                    : SizedBox(
                      width: MediaQuery.of(context).size.width * 0.6,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ScrollConfiguration(
                              behavior: scrollBehavior,
                              child: ListView.builder(
                                controller: _scrollController,
                                itemCount: _flatItems.length,
                                itemBuilder:
                                    (_, i) => switch (_flatItems[i]) {
                                      _GroupRow item => _buildGroupHeader(item),
                                      _ModRow item => _buildModRow(item),
                                    },
                              ),
                            ),
                          ),

                          const SizedBox(height: 10),

                          Row(
                            children: [
                              SizedBox(
                                width: 35,
                                height: 35,
                                child: FittedBox(
                                  fit: BoxFit.fill,
                                  child: Checkbox(
                                    value: true,
                                    onChanged: null,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ),
                              ),
                              Text("Enabled".tr(), style: _infoStyle),
                              const SizedBox(width: 15),
                              SizedBox(
                                width: 35,
                                height: 35,
                                child: FittedBox(
                                  fit: BoxFit.fill,
                                  child: Checkbox(
                                    value: false,
                                    onChanged: null,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                ),
                              ),
                              Text("Disabled".tr(), style: _infoStyle),
                            ],
                          ),

                          const SizedBox(height: 10),
                          Text(
                            "Before disabling the mods, click Save Mod Customizations to save your changes to the mod toggles/states."
                                .tr(),
                            style: _infoStyle.copyWith(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
          ),

          actions:
              _showConfirm
                  ? [
                    TextButton(
                      onPressed: () => _setAll(true),
                      child: Text(
                        'Enable all mods'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _setAll(false),
                      child: Text(
                        'Disable all mods'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                      },
                      child: Text(
                        'Cancel'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                    TextButton(
                      onPressed: batchDisableEnableMods,
                      child: Text(
                        'Confirm'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ]
                  : _isLoading
                  ? const []
                  : [
                    TextButton(
                      onPressed: () async {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            true;
                        await showDialog(
                          barrierDismissible: false,
                          context: context,
                          builder:
                              (context) => UpdateModDialog(
                                modsPath: ref.read(validModsPath)!,
                              ),
                        );
                      },
                      child: Text(
                        'Update Mod Data'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ],
        ),
      ],
    );
  }
}

class ChangeNamespaceDialog extends ConsumerStatefulWidget {
  final String modPath;
  const ChangeNamespaceDialog({super.key, required this.modPath});

  @override
  ConsumerState<ChangeNamespaceDialog> createState() =>
      _ChangeNamespaceDialogState();
}

class _ChangeNamespaceDialogState extends ConsumerState<ChangeNamespaceDialog> {
  final ScrollController _scrollController = ScrollController();
  bool _showSaveButton = false;
  bool _isLoading = false;
  bool _wasSaved = false;
  bool _namespaceChanged = false;
  List<TextSpan> contents = [];

  List<String> iniFilesPath = [];
  //original, modified
  Map<String, String> namespacesMap = {};
  Map<String, TextEditingController> textControllersMap = {};

  @override
  void initState() {
    super.initState();
    readNamespaces();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> readNamespaces() async {
    setState(() {
      _isLoading = true;
      _showSaveButton = false;
      contents = [
        TextSpan(
          text: 'Loading mods'.tr(),
          style: GoogleFonts.outfit(
            color: const Color.fromARGB(255, 255, 255, 255),
            fontWeight: FontWeight.w400,
            fontSize: 14,
          ),
        ),
      ];
    });

    //get all ini files within specified mod folder
    iniFilesPath = await findIniFilesRecursiveExcludeDisabled(widget.modPath);

    //get the namespaces
    for (var path in iniFilesPath) {
      final namespace = await getNamespace(File(path));
      if (namespace != null) {
        //ignore case
        bool alreadyExist = namespacesMap.keys.any(
          (k) => k.toLowerCase() == namespace.toLowerCase(),
        );
        //Only add to list, if wasn't previously found.
        //Sometimes there's a mod that separate constants and commandlist, but still using same namespace (no problem)
        //Or sometimes there's a situation that clearly contains multiple duplicated namespaces, don't care
        if (!alreadyExist) {
          namespacesMap[namespace] = namespace;
        }
      }
    }

    //Generate controller based on namespaceMap
    for (var entry in namespacesMap.entries) {
      final controller = TextEditingController();
      controller.text = entry.value;
      textControllersMap[entry.key] = controller;
    }

    setState(() {
      _isLoading = false;
      _showSaveButton = true;
      contents = [
        TextSpan(
          text:
              "Change the namespace if it's duplicated with another mod.".tr(),
          style: GoogleFonts.outfit(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
        TextSpan(
          text:
              'To avoid duplication, it should be unique and easy to read, not generic or too long.'
                  .tr(),
          style: GoogleFonts.outfit(
            color: const Color.fromARGB(255, 255, 255, 255),
            fontWeight: FontWeight.w400,
            fontSize: 14,
          ),
        ),
      ];
    });
  }

  Future<void> saveNamespace() async {
    setState(() {
      _isLoading = true;
      _showSaveButton = false;
    });

    //Update namespaceMap based on text controllers & its pair
    for (var entry in textControllersMap.entries) {
      if (namespacesMap.containsKey(entry.key)) {
        namespacesMap[entry.key] = entry.value.text;
      }
    }

    //detect if duplcated values
    final values = namespacesMap.values.map((v) => v.toLowerCase()).toList();
    var uniqueValues = values.toSet();
    bool containsEmptyValue = uniqueValues.any(
      (element) => element.trim().isEmpty,
    );

    //Check if current namespace contains previously used namespace but on another file/slot.
    bool valueWasUsedPreviously = false;
    for (var entry in textControllersMap.entries) {
      if (namespacesMap.containsKey(entry.value.text) &&
          entry.key != entry.value.text) {
        valueWasUsedPreviously = true;
        break;
      }
    }

    //Do not save if empty
    if (containsEmptyValue) {
      setState(() {
        contents = [
          ...contents.take(
            2,
          ), // only take that namespace informations from previous assignment, do not take "can't save...", incase user press it multiple times
        ];
      });
      await Future.delayed(
        Duration(milliseconds: 50),
      ); //small delay to simulate blinking text
      setState(() {
        contents = [
          ...contents,
          TextSpan(
            text: "Can't save empty values.".tr(),
            style: GoogleFonts.outfit(
              color: const Color.fromARGB(255, 189, 170, 0),
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ];
      });

      setState(() {
        _isLoading = false;
        _showSaveButton = true;
      });
    }
    //If Duplicated, just show warning, do not save
    else if (uniqueValues.length != values.length) {
      setState(() {
        contents = [
          ...contents.take(
            2,
          ), // only take that namespace informations from previous assignment, do not take "can't save...", incase user press it multiple times
        ];
      });
      await Future.delayed(
        Duration(milliseconds: 50),
      ); //small delay to simulate blinking text
      setState(() {
        contents = [
          ...contents,
          TextSpan(
            text: "Can't save duplicated values.".tr(),
            style: GoogleFonts.outfit(
              color: const Color.fromARGB(255, 189, 170, 0),
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ];
      });

      setState(() {
        _isLoading = false;
        _showSaveButton = true;
      });
    } else if (valueWasUsedPreviously) {
      //Check if current namespace contains previously used namespace but on another file/slot.
      for (var entry in textControllersMap.entries) {
        if (namespacesMap.containsKey(entry.value.text) &&
            entry.key != entry.value.text) {
          setState(() {
            contents = [
              ...contents.take(
                2,
              ), // only take that namespace informations from previous assignment, do not take "can't save...", incase user press it multiple times
            ];
          });
          await Future.delayed(
            Duration(milliseconds: 50),
          ); //small delay to simulate blinking text
          setState(() {
            contents = [
              ...contents,
              TextSpan(
                text:
                    "Namespace is already used by another slot in this mod."
                        .tr(),
                style: GoogleFonts.outfit(
                  color: const Color.fromARGB(255, 189, 170, 0),
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ];
          });

          setState(() {
            _isLoading = false;
            _showSaveButton = true;
          });
        }
      }
    }
    //IF not duplicated, try save
    else {
      bool success = true;

      for (final entry in namespacesMap.entries) {
        //skip if nothing changed
        if (entry.key == entry.value) {
          continue;
        }
        _namespaceChanged = true;
        success = await replaceNamespace(entry.key, entry.value, iniFilesPath);
        if (!success) {
          break;
        }
      }

      setState(() {
        _isLoading = false;
        _showSaveButton = false;
        _wasSaved = true;
        contents = [
          success
              ? TextSpan(
                text:
                    _namespaceChanged
                        ? 'Namespace modified.'.tr()
                        : 'Nothing changed.'.tr(),
                style: GoogleFonts.outfit(
                  color: const Color.fromARGB(255, 255, 255, 255),
                  fontWeight: FontWeight.w400,
                  fontSize: 14,
                ),
              )
              : TextSpan(
                text:
                    '${'Failed to modify namespaces.'.tr()}\n\n${ConstantVar.defaultErrorInfo}',
                style: GoogleFonts.outfit(
                  color: const Color.fromARGB(255, 189, 170, 0),
                  fontWeight: FontWeight.w400,
                  fontSize: 14,
                ),
              ),
        ];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MoveWindow(onDoubleTap: () {}),
        AlertDialog(
          title: Text(
            "Change namespace".tr(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w600,
              fontSize: 18,
            ),
          ),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.6,
            ),
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: SingleChildScrollView(
                controller: _scrollController,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RichText(text: TextSpan(children: contents)),
                    if (namespacesMap.isEmpty && !_isLoading)
                      Text(
                        'No namespaces found.'.tr(),
                        style: GoogleFonts.outfit(
                          color: Colors.green,
                          fontSize: 14,
                        ),
                      )
                    else if (!_wasSaved)
                      ...textControllersMap.entries.map((controller) {
                        return TextField(
                          readOnly: _isLoading,
                          controller: controller.value,
                          decoration: InputDecoration(
                            disabledBorder: InputBorder.none,
                            hintText: 'A-Z a-z 0-9 _ \\',
                            hintStyle: GoogleFonts.outfit(
                              fontWeight: FontWeight.w400,
                              color: const Color.fromARGB(71, 255, 255, 255),
                              fontSize: 14,
                            ),
                          ),
                          maxLines: null,
                          keyboardType: TextInputType.none,
                          style: GoogleFonts.outfit(
                            fontWeight: FontWeight.w400,
                            color: Colors.white,
                            fontSize: 13,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9a-zA-Z\\_]'),
                            ),
                            FilteringTextInputFormatter.deny(
                              RegExp(r'[\n\r\u0085\u2028\u2029]'),
                            ),
                          ],
                        );
                      }),
                  ],
                ),
              ),
            ),
          ),
          actions:
              _showSaveButton
                  ? [
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                      },
                      child: Text(
                        'Cancel'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                    if (namespacesMap.isNotEmpty)
                      TextButton(
                        onPressed: () async {
                          await saveNamespace();
                        },
                        child: Text(
                          'Confirm'.tr(),
                          style: GoogleFonts.outfit(color: getAccentColor(ref)),
                        ),
                      ),
                  ]
                  : _isLoading
                  ? []
                  : [
                    TextButton(
                      onPressed: () async {
                        Navigator.of(context).pop();
                        ref.read(alertDialogShownProvider.notifier).state =
                            false;
                        if (_namespaceChanged) {
                          await simulateKeyF10();
                        }
                      },
                      child: Text(
                        _namespaceChanged
                            ? 'Close & Reload'.tr()
                            : 'Close'.tr(),
                        style: GoogleFonts.outfit(color: getAccentColor(ref)),
                      ),
                    ),
                  ],
        ),
      ],
    );
  }
}
