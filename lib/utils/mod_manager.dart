import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:collection/collection.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:no_reload_mod_manager/data/mod_data.dart';
import 'package:no_reload_mod_manager/main.dart';
import 'package:no_reload_mod_manager/utils/constant_var.dart';
import 'package:no_reload_mod_manager/utils/custom_group_folder_icon.dart';
import 'package:no_reload_mod_manager/utils/force_read_as_utf8.dart';
import 'package:no_reload_mod_manager/utils/ini_handler_bridge.dart';
import 'package:no_reload_mod_manager/utils/managedfolder_watcher.dart';
import 'package:no_reload_mod_manager/utils/shared_pref.dart';
import 'package:no_reload_mod_manager/utils/stack_collection.dart';
import 'package:no_reload_mod_manager/utils/state_providers.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

bool _hasIndex(int index, int listLength) {
  return index >= 0 && index < listLength;
}

void clearImagesCache() {
  PaintingBinding.instance.imageCache.clear();
  PaintingBinding.instance.imageCache.clearLiveImages();
}

void triggerRefresh(WidgetRef ref) {
  clearImagesCache();
  try {
    TargetGame currentTargetGame = ref.read(targetGameProvider);
    ref.read(targetGameProvider.notifier).state = TargetGame.none;
    ref.read(targetGameProvider.notifier).state = currentTargetGame;
    ref.read(randomTipsProvider.notifier).state = getRandomTips(
      ref.read(randomTipsProvider),
    );
  } catch (_) {}
}

Future<List<ModGroupData>> refreshModData(Directory managedDir) async {
  final validGroupFolders = await getGroupFolders(managedDir.path);

  List<ModGroupData> results = await Future.wait(
    validGroupFolders.map((group) async {
      List<ModData> modsInGroup = await getModsOnGroup(group.$1, true);
      return ModGroupData(
        groupPath: group.$1,
        iconPath: await getModOrGroupIconPath(group.$1),

        groupName: await getGroupName(group.$1),
        favoriteDateTime: await isFavorite(group.$1),
        modsInGroup: modsInGroup,
        realIndex: group.$2,
        previousSelectedModOnGroup: await getSelectedModInGroup(
          group.$1,
          group.$2,
        ),
      );
    }),
  );
  return results;
}

/// Return path and groupIndex
Future<List<(String, int)>> getGroupFolders(
  String modsPath, {
  bool shouldThrowOnError = false,
}) async {
  final directory = Directory(modsPath);
  final List<(String, int)> matchingFolders = [];
  final regexp = RegExp(
    r'^group_([1-9]|[1-9][0-9]|[1-4][0-9]{2}|500)$',
    caseSensitive: true,
  );

  try {
    if (await directory.exists()) {
      await for (final entity in directory.list()) {
        if (entity is Directory) {
          final folderName = p.basename(entity.path);
          final match = regexp.firstMatch(folderName);

          if (match != null) {
            final index = int.parse(match.group(1)!);
            matchingFolders.add((entity.path, index));
          }
        }
      }
      matchingFolders.sort((a, b) => a.$2.compareTo(b.$2));
    }
  } catch (_) {
    if (shouldThrowOnError) {
      throw Exception("Error");
    }
  }

  return matchingFolders;
}

Future<int?> addGroup(WidgetRef ref, String managedPath) async {
  String? watchedPath = DynamicDirectoryWatcher.watcher?.path;
  DynamicDirectoryWatcher.stop();
  for (int i = 1; i <= 500; i++) {
    String folderName = 'group_$i';
    Directory folder = Directory('$managedPath/$folderName');

    if (!await folder.exists()) {
      await folder.create();
      await getGroupName(folder.path);
      await _addGroupToRiverpod(ref, folder.path, i - 1);
      if (watchedPath != null) {
        DynamicDirectoryWatcher.watch(watchedPath);
      }
      return i;
    }
  }
  if (watchedPath != null) {
    DynamicDirectoryWatcher.watch(watchedPath);
  }
  return null;
}

Future<void> _addGroupToRiverpod(
  WidgetRef ref,
  String groupPath,
  int index,
) async {
  final currentList = ref.read(modGroupDataProvider);
  final newGroup = ModGroupData(
    groupPath: groupPath,
    iconPath: await getModOrGroupIconPath(groupPath),
    groupName: p.basename(groupPath),
    favoriteDateTime: await isFavorite(groupPath),
    modsInGroup: [
      ModData(
        modPath: "None",
        iconPath: p.join(groupPath, ConstantVar.noneSlotIconFileName),
        modName: "None".tr(),
        realIndex: 0,
        isOldAutoFixed: false,
        isSyntaxErrorRemoved: false,
        isUnoptimized: false,
        isNamespaced: false,
        isDisabled: false,
        favoriteDateTime: null,
      ),
    ],
    realIndex: index + 1,
    previousSelectedModOnGroup: {},
  );

  // Add the new group at the specified index
  final updatedList = [
    ...currentList.sublist(0, index), // All elements before the index
    newGroup, // The new group to add
    ...currentList.sublist(index), // All elements after the index
  ];

  // Write it back
  ref.read(modGroupDataProvider.notifier).state = updatedList;
}

Future<String> getGroupName(String groupPath) async {
  try {
    final fileGroupName = File(p.join(groupPath, 'groupname'));

    if (await fileGroupName.exists()) {
      return await forceReadAsStringUtf8(fileGroupName);
    } else {
      final folderName = p.basename(groupPath);
      String? watchedPath = DynamicDirectoryWatcher.watcher?.path;
      DynamicDirectoryWatcher.stop();
      await fileGroupName.writeAsString(folderName);
      if (watchedPath != null) {
        DynamicDirectoryWatcher.watch(watchedPath);
      }
      return folderName;
    }
  } catch (_) {
    final folderName = p.basename(groupPath);
    return folderName;
  }
}

final RegExp _maskLinePattern = RegExp(
  r'^\$\\aglg_mm\\g[^\\]+\\m(\d+)\s*=\s*(\d+)\s*$',
  caseSensitive: false,
);

/// Returns a map of maskId &value.
Map<int, int> _readMaskValues(List<String> lines) {
  final Map<int, int> maskValues = {};

  for (final line in lines) {
    final match = _maskLinePattern.firstMatch(line.trim());
    if (match == null) continue;

    final maskId = int.parse(match.group(1)!);
    final value = int.parse(match.group(2)!);

    if (maskId < 0 || maskId > 20) continue; // only mask ids 0-20

    maskValues[maskId] = value;
  }

  return maskValues;
}

/// Get active slots in a mask
/// 0,13 = 0,2,3
/// 2,13 = 48,50,51
Set<int> _decodeMask(int maskId, int maskValue) {
  final activeSlots = <int>{};

  for (var bit = 0; bit < bitsPerMask; bit++) {
    final bitIsOn = (maskValue & (1 << bit)) != 0;
    if (bitIsOn) {
      activeSlots.add(maskId * bitsPerMask + bit);
    }
  }

  return activeSlots;
}

Future<Set<int>> getSelectedModInGroup(String groupPath, int groupIndex) async {
  try {
    final fileSelectedIndex = File(p.join(groupPath, 'selectedmods.ini'));

    if (await fileSelectedIndex.exists()) {
      //Just be direct here, and look for specified line immediately, no need to check whether it's in Constants section or not
      Set<int> selectedMods = {};
      final maskValues = _readMaskValues(
        await forceReadAsLinesUtf8(fileSelectedIndex),
      );
      for (var e in maskValues.entries) {
        final selectedModsInMask = _decodeMask(e.key, e.value);
        selectedMods.addAll(selectedModsInMask);
      }
      print(
        "TEST: GET SELECTED mods in group_$groupIndex is ${selectedMods.join(', ')}",
      );
      return selectedMods;
    } else {
      // TODO: DO I NEED TO WRITE IT IF NOTHING IS THERE YET?
      // String? watchedPath = DynamicDirectoryWatcher.watcher?.path;
      // DynamicDirectoryWatcher.stop();
      // await fileSelectedIndex.writeAsString("0");
      // if (watchedPath != null) {
      //   DynamicDirectoryWatcher.watch(watchedPath);
      // }
      return {};
    }
  } catch (_) {
    return {};
  }
}

Future<int> getSelectedGroupIndex(String managedPath, int groupLength) async {
  try {
    final fileSelectedIndex = File(p.join(managedPath, 'selectedindex'));

    if (await fileSelectedIndex.exists()) {
      int? result = int.tryParse(
        await forceReadAsStringUtf8(fileSelectedIndex),
      );
      if (result != null) {
        if (_hasIndex(result, groupLength)) {
          return result;
        } else {
          return 0;
        }
      } else {
        return 0;
      }
    } else {
      String? watchedPath = DynamicDirectoryWatcher.watcher?.path;
      DynamicDirectoryWatcher.stop();
      await fileSelectedIndex.writeAsString("0");
      if (watchedPath != null) {
        DynamicDirectoryWatcher.watch(watchedPath);
      }
      return 0;
    }
  } catch (_) {
    return 0;
  }
}

Future<void> setSelectedGroupIndex(int index, String managedPath) async {
  String? watchedPath = DynamicDirectoryWatcher.watcher?.path;
  DynamicDirectoryWatcher.stop();

  try {
    final fileSelectedIndex = File(p.join(managedPath, 'selectedindex'));
    await fileSelectedIndex.writeAsString(index.toString());
  } catch (_) {}

  if (watchedPath != null) {
    DynamicDirectoryWatcher.watch(watchedPath);
  }
}

Future<void> setGroupNameOnDisk(String groupPath, String groupName) async {
  String? watchedPath = DynamicDirectoryWatcher.watcher?.path;
  DynamicDirectoryWatcher.stop();
  try {
    final fileGroupName = File(p.join(groupPath, 'groupname'));

    await fileGroupName.writeAsString(groupName);
  } catch (_) {}
  if (watchedPath != null) {
    DynamicDirectoryWatcher.watch(watchedPath);
  }
}

Future<void> setModNameOnDisk(String modPath, String modName) async {
  String? watchedPath = DynamicDirectoryWatcher.watcher?.path;
  DynamicDirectoryWatcher.stop();
  try {
    final fileGroupName = File(p.join(modPath, 'modname'));

    await fileGroupName.writeAsString(modName);
  } catch (_) {}
  if (watchedPath != null) {
    DynamicDirectoryWatcher.watch(watchedPath);
  }
}

Future<String?> getModOrGroupIconPath(String path) async {
  for (final name in ConstantVar.modIconFilenames) {
    final exist = await File(p.join(path, name)).exists();
    if (exist) return p.join(path, name);
  }
  return null;
}

Image? getIconFromPath(String path) {
  final file = File(path);

  try {
    if (file.existsSync()) {
      return Image.file(
        file,
        cacheWidth: 156 * 2,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return Icon(
            size: 35,
            Icons.image_outlined,
            color: const Color.fromARGB(127, 255, 255, 255),
          );
        },
      );
    }
    return null;
  } catch (_) {
    return null;
  }
}

Future<void> setGroupOrModIcon(
  WidgetRef ref,
  String groupPath,
  String? oldImagePath, {
  bool fromClipboard = false,
  bool isGroup = true,
  bool isNoneMod = false,
  String? modPath,
}) async {
  String? watchedPath = DynamicDirectoryWatcher.watcher?.path;
  DynamicDirectoryWatcher.stop();

  if (oldImagePath != null) {
    await ResizeImage(
      FileImage(File(oldImagePath)),
      width:
          modPath == null
              ? ConstantVar.groupImageCacheWidth
              : ConstantVar.modImageCacheWidth,
    ).evict();
  }

  if (fromClipboard == false) {
    bool windowWasPinned = ref.read(windowIsPinnedProvider);
    ref.read(windowIsPinnedProvider.notifier).state = true;
    final pickResult = await FilePicker.platform.pickFiles(
      lockParentWindow: true,
      dialogTitle: "Select an image file".tr(),
      type: FileType.image,
    );
    if (pickResult != null) {
      if (isGroup) {
        try {
          File sourceFile = File(pickResult.files[0].path!);
          String targetDest = p.join(groupPath, "icon.png");
          await sourceFile.copy(targetDest);

          _updateGroupIconProvider(ref, groupPath, targetDest);

          //Set folder icon in Explorer
          if (SharedPrefUtils().isAutoGenerateFolderIcon()) {
            await setFolderIcon(groupPath, targetDest);
          }
        } catch (_) {}
      } else if (modPath != null) {
        try {
          File sourceFile = File(pickResult.files[0].path!);
          String targetDest =
              isNoneMod
                  ? p.join(groupPath, ConstantVar.noneSlotIconFileName)
                  : p.join(modPath, "icon.png");
          await sourceFile.copy(targetDest);

          _updateModIconProvider(ref, groupPath, modPath, targetDest);
        } catch (_) {}
      }
    }
    ref.read(windowIsPinnedProvider.notifier).state = windowWasPinned;
  } else {
    try {
      final imgBytes = await Pasteboard.image;
      if (imgBytes != null) {
        if (isGroup) {
          final targetDest = p.join(groupPath, "icon.png");

          await File(targetDest).writeAsBytes(imgBytes.toList());

          _updateGroupIconProvider(ref, groupPath, targetDest);

          //Set folder icon in Explorer
          if (SharedPrefUtils().isAutoGenerateFolderIcon()) {
            await setFolderIcon(groupPath, targetDest);
          }
        } else if (modPath != null) {
          final targetDest =
              isNoneMod
                  ? p.join(groupPath, ConstantVar.noneSlotIconFileName)
                  : p.join(modPath, "icon.png");

          await File(targetDest).writeAsBytes(imgBytes.toList());

          _updateModIconProvider(ref, groupPath, modPath, targetDest);
        }
      }
    } catch (_) {}
  }

  if (watchedPath != null) {
    DynamicDirectoryWatcher.watch(watchedPath);
  }
}

Future<void> unsetGroupOrModIcon(
  WidgetRef ref,
  String groupPath,
  String? oldImagePath, {
  bool isNoneMod = false,
  String? modPath,
}) async {
  String? watchedPath = DynamicDirectoryWatcher.watcher?.path;
  DynamicDirectoryWatcher.stop();

  if (oldImagePath != null) {
    await ResizeImage(
      FileImage(File(oldImagePath)),
      width:
          modPath == null
              ? ConstantVar.groupImageCacheWidth
              : ConstantVar.modImageCacheWidth,
    ).evict();
  }

  if (modPath == null) {
    _updateGroupIconProvider(ref, groupPath, null);
    try {
      File sourceFile = File(p.join(groupPath, "icon.png"));
      await sourceFile.delete();

      //Unset folder icon in Explorer
      if (SharedPrefUtils().isAutoGenerateFolderIcon()) {
        await unsetFolderIcon(groupPath);
      }
    } catch (_) {}
  } else {
    _updateModIconProvider(ref, groupPath, modPath, null);
    try {
      if (isNoneMod) {
        final file = File(p.join(groupPath, ConstantVar.noneSlotIconFileName));
        if (await file.exists()) {
          await file.delete();
        }
      } else {
        for (final name in ConstantVar.modIconFilenames) {
          final file = File(p.join(modPath, name));
          if (await file.exists()) {
            await file.delete();
            break;
          }
        }
      }
    } catch (_) {}
  }

  if (watchedPath != null) {
    DynamicDirectoryWatcher.watch(watchedPath);
  }
}

void _updateGroupIconProvider(
  WidgetRef ref,
  String groupPath,
  String? newIconPath,
) {
  final currentGroups = ref.read(modGroupDataProvider);

  final updatedGroups =
      currentGroups.map((group) {
        if (group.groupPath == groupPath) {
          return ModGroupData(
            groupPath: group.groupPath,
            iconPath: newIconPath,
            groupName: group.groupName,
            favoriteDateTime: group.favoriteDateTime,
            modsInGroup: group.modsInGroup,
            realIndex: group.realIndex,
            previousSelectedModOnGroup: group.previousSelectedModOnGroup,
          );
        }
        return group;
      }).toList();

  ref.read(modGroupDataProvider.notifier).state = updatedGroups;
}

void _updateModIconProvider(
  WidgetRef ref,
  String groupPath,
  String modPath,
  String? newIconPath,
) {
  final currentGroups = ref.read(modGroupDataProvider);

  final updatedGroups =
      currentGroups.map((group) {
        if (group.groupPath == groupPath) {
          final updatedMods =
              group.modsInGroup.map((mod) {
                if (mod.modPath == modPath) {
                  return ModData(
                    modPath: mod.modPath,
                    iconPath: newIconPath,
                    modName: mod.modName,
                    realIndex: mod.realIndex,
                    isOldAutoFixed: mod.isOldAutoFixed,
                    isSyntaxErrorRemoved: mod.isSyntaxErrorRemoved,
                    isUnoptimized: mod.isUnoptimized,
                    isNamespaced: mod.isNamespaced,
                    isDisabled: mod.isDisabled,
                    favoriteDateTime: mod.favoriteDateTime,
                  );
                }
                return mod;
              }).toList();

          return ModGroupData(
            groupPath: group.groupPath,
            iconPath: group.iconPath,
            groupName: group.groupName,
            favoriteDateTime: group.favoriteDateTime,
            modsInGroup: updatedMods,
            realIndex: group.realIndex,
            previousSelectedModOnGroup: group.previousSelectedModOnGroup,
          );
        }
        return group;
      }).toList();

  ref.read(modGroupDataProvider.notifier).state = updatedGroups;
}

//////////////////////////////

Future<List<ModData>> getModsOnGroup(
  String groupPath,
  bool limited, {
  int? limit,
}) async {
  try {
    final List<String> modPaths = [];

    final contents = await Directory(groupPath).list().toList();

    for (var entity in contents) {
      if (entity is Directory) {
        modPaths.add(entity.path);
      }
    }

    // Limit to only 500 mod directories
    List<String> limitedModPaths;

    if (limited) {
      limitedModPaths = modPaths.take(limit ?? 500).toList();
    } else {
      limitedModPaths = modPaths;
    }

    final List<ModData> modDatas = await Future.wait(
      limitedModPaths.asMap().entries.map((entry) async {
        final int index = entry.key;
        final modPath = entry.value;
        return ModData(
          modPath: modPath,
          iconPath: await getModOrGroupIconPath(modPath),
          modName: await getModName(modPath),
          realIndex: index + 1, //0 will be none
          isOldAutoFixed: await checkModWasMarkedAsOldAutoFixed(modPath),
          isSyntaxErrorRemoved: await checkModSyntaxErrorRemoved(modPath),
          isUnoptimized: await checkModWasMarkedAsUnoptimized(modPath),
          isNamespaced: await checkModWasMarkedAsNamespaced(modPath),
          isDisabled: isModDisabled(modPath),
          favoriteDateTime: await isFavorite(modPath),
        );
      }).toList(),
    );

    modDatas.sort((a, b) {
      // Disabled always last
      if (a.isDisabled != b.isDisabled) {
        return a.isDisabled ? 1 : -1;
      }

      final aFavorite = a.favoriteDateTime != null;
      final bFavorite = b.favoriteDateTime != null;

      // Favorites first
      if (aFavorite != bFavorite) {
        return aFavorite ? -1 : 1;
      }

      // Among favorites, newest favorite first
      if (aFavorite) {
        final cmp = b.favoriteDateTime!.compareTo(a.favoriteDateTime!);
        if (cmp != 0) return cmp;
      }

      return compareNatural(a.modName.toLowerCase(), b.modName.toLowerCase());
    });

    modDatas.insert(
      0,
      ModData(
        modPath: "None",
        iconPath: p.join(groupPath, ConstantVar.noneSlotIconFileName),
        modName: "None".tr(),
        realIndex: 0,
        isOldAutoFixed: false,
        isSyntaxErrorRemoved: false,
        isUnoptimized: false,
        isNamespaced: false,
        isDisabled: false,
        favoriteDateTime: null,
      ),
    );

    return modDatas;
  } catch (_) {
    return [];
  }
}

Future<bool> checkModWasMarkedAsOldAutoFixed(String modPath) async {
  try {
    final fileForcedName = File(p.join(modPath, 'modforced'));
    if (await fileForcedName.exists()) {
      return true;
    } else {
      return false;
    }
  } catch (_) {
    return false;
  }
}

Future<bool> checkModSyntaxErrorRemoved(String modPath) async {
  try {
    final fileForcedName = File(p.join(modPath, 'modsyntaxerrorremoved'));
    if (await fileForcedName.exists()) {
      return true;
    } else {
      return false;
    }
  } catch (_) {
    return false;
  }
}

Future<bool> checkModWasMarkedAsUnoptimized(String modPath) async {
  try {
    final fileForcedName = File(p.join(modPath, 'modunoptimized'));
    if (await fileForcedName.exists()) {
      return true;
    } else {
      return false;
    }
  } catch (_) {
    return false;
  }
}

Future<bool> checkModWasMarkedAsNamespaced(String modPath) async {
  try {
    final fileForcedName = File(p.join(modPath, 'modnamespaced'));
    if (await fileForcedName.exists()) {
      return true;
    } else {
      return false;
    }
  } catch (_) {
    return false;
  }
}

bool isModDisabled(String modPath) {
  if (p.basename(modPath).toLowerCase().startsWith('disabled')) {
    return true;
  } else {
    return false;
  }
}

Future<DateTime?> isFavorite(String folderPath) async {
  try {
    if (await File(p.join(folderPath, 'fav')).exists()) {
      return await File(p.join(folderPath, 'fav')).lastModified();
    } else {
      return null;
    }
  } catch (_) {
    return null;
  }
}

Future<String> getModName(String modPath) async {
  try {
    final fileGroupName = File(p.join(modPath, 'modname'));

    if (await fileGroupName.exists()) {
      return await forceReadAsStringUtf8(fileGroupName);
    } else {
      final folderName = p.basename(modPath);
      await fileGroupName.writeAsString(folderName);

      return folderName;
    }
  } catch (_) {
    final folderName = p.basename(modPath);
    return folderName;
  }
}

const int maskCount = 21; // mask ids 0-20
const int bitsPerMask = 24; // how many mods one mask holds

/// Builds the ini text. Each mask is a bit field: bit N = 1 means that mod is on.
String buildSelectedModsIni(int groupRealIndex, Iterable<int> selectedMods) {
  final masks = List<int>.filled(maskCount, 0);

  for (final modIndex in selectedMods) {
    final maskId = modIndex ~/ bitsPerMask;
    if (maskId >= maskCount) continue; // too many mods, no mask for it

    final bitPosition = modIndex % bitsPerMask;
    masks[maskId] |= 1 << bitPosition;
  }

  final text = StringBuffer('[Constants]\n');
  for (var maskId = 0; maskId < maskCount; maskId++) {
    if (masks[maskId] == 0) continue; // nothing selected in this mask
    text.writeln('\$\\aglg_mm\\g$groupRealIndex\\m$maskId = ${masks[maskId]}');
  }
  return text.toString();
}

Future<void> setSelectedModIndex(
  bool turnOn,
  WidgetRef ref,
  int modRealIndex,
  int groupRealIndex,
  String groupPath,
) async {
  String? watchedPath = DynamicDirectoryWatcher.watcher?.path;
  DynamicDirectoryWatcher.stop();
  final currentGroups = ref.read(modGroupDataProvider);

  final updatedGroups =
      currentGroups.map((group) {
        if (group.realIndex == groupRealIndex) {
          print(
            "TEST: SET, BEFORE update selected mods: ${group.previousSelectedModOnGroup.join(', ')}",
          );
          //remove index 0 here to automatically deselect "None", if any of the mod is selected
          group.previousSelectedModOnGroup.remove(0);
          turnOn
              ? group.previousSelectedModOnGroup.add(modRealIndex)
              : group.previousSelectedModOnGroup.remove(modRealIndex);
          return ModGroupData(
            groupPath: group.groupPath,
            iconPath: group.iconPath,
            groupName: group.groupName,
            favoriteDateTime: group.favoriteDateTime,
            modsInGroup: group.modsInGroup,
            realIndex: group.realIndex,
            previousSelectedModOnGroup:
                group.previousSelectedModOnGroup.isEmpty || modRealIndex == 0
                    ? {0}
                    : group.previousSelectedModOnGroup,
          );
        }
        return group;
      }).toList();

  ref.read(modGroupDataProvider.notifier).state = updatedGroups;

  final selectedMods =
      updatedGroups
          .firstWhere((group) => group.realIndex == groupRealIndex)
          .previousSelectedModOnGroup;
  print("TEST: SET, AFTER update selected mods: ${selectedMods.join(', ')}");

  try {
    final fileSelectedIndex = File(p.join(groupPath, 'selectedmods.ini'));
    await fileSelectedIndex.writeAsString(
      buildSelectedModsIni(groupRealIndex, selectedMods),
    );
  } catch (_) {}
  if (watchedPath != null) {
    DynamicDirectoryWatcher.watch(watchedPath);
  }
}

/////////////////////////////////////////////////////////////////////////////
/////////////////////////////////////////////////////////////////////////////

String _removeFirstFourSpaces(String input) {
  int count = 0;
  while (count < input.length && count < 4 && input[count] == ' ') {
    count++;
  }
  return input.substring(count);
}

bool _isWrappedInMatchingParens(String expr) {
  if (!expr.startsWith('(') || !expr.endsWith(')')) return false;
  int depth = 0;
  for (int i = 0; i < expr.length; i++) {
    if (expr[i] == '(') {
      depth++;
    } else if (expr[i] == ')') {
      depth--;
    }
    // if depth hits 0 before the end, the opening ( is closed early
    if (depth == 0 && i < expr.length - 1) return false;
  }
  return true;
}

String _sanitizeKeyConditionExpressionFromModManager(String expression) {
  final oldManagerConditionLineRegex = RegExp(
    r'\$managed_slot_id\s*==\s*\$(\\modmanageragl\\group_)(\d+)(\\active_slot)',
    caseSensitive: false,
  );

  // Matches:
  //   ($\aglg_mm\g2\m0 % 4) >= 2
  //   $\aglg_mm\g2\m0 % 4 >= 2
  const maskModuloPart = r'\$\\aglg_mm\\g\d+\\m\d+\s*%\s*\d+';

  final newManagerConditionLineRegex = RegExp(
    r'(?:\(\s*' + maskModuloPart + r'\s*\)|' + maskModuloPart + r')\s*>=\s*\d+',
    caseSensitive: false,
  );

  bool managerExpressionRemoved = false;

  //Naive approach, but should be fine

  //remove old manager expression
  if (oldManagerConditionLineRegex.hasMatch(expression)) {
    expression = expression.replaceAll(oldManagerConditionLineRegex, '').trim();
    managerExpressionRemoved = true;
  }

  // Remove new manager expression
  if (newManagerConditionLineRegex.hasMatch(expression)) {
    expression = expression.replaceAll(newManagerConditionLineRegex, '').trim();
    managerExpressionRemoved = true;
  }

  if (managerExpressionRemoved) {
    //"(&& $something)" to "($something)"
    if (RegExp(r'\(\s*&&\s*').hasMatch(expression)) {
      expression = expression.replaceAll(RegExp(r'\(\s*&&\s*'), '(').trim();
    }

    //"(|| $something)" to "($something)"
    if (RegExp(r'\(\s*\|\|\s*').hasMatch(expression)) {
      expression = expression.replaceAll(RegExp(r'\(\s*\|\|\s*'), '(').trim();
    }

    //"($something && )" to "($something)"
    if (RegExp(r'\s*&&\s*\)').hasMatch(expression)) {
      expression = expression.replaceAll(RegExp(r'\s*&&\s*\)'), ')').trim();
    }

    //"($something || )" to "($something)"
    if (RegExp(r'\s*\|\|\s*\)').hasMatch(expression)) {
      expression = expression.replaceAll(RegExp(r'\s*\|\|\s*\)'), ')').trim();
    }

    //remove ( ) if any, empty brackets, in case mod manager expression was inside bracket
    if (RegExp(r'\(\s*\)').hasMatch(expression)) {
      expression = expression.replaceAll(RegExp(r'\(\s*\)'), '').trim();
    }

    //in case mod manager expression was at the end
    //remove left over && such as "$something &&", only if after && is empty or empty spaces, and end of line
    if (RegExp(r'&&(?=\s*$)').hasMatch(expression)) {
      expression = expression.replaceAll(RegExp(r'&&(?=\s*$)'), '').trim();
    }

    //in case mod manager expression was at the end
    //remove left over || such as "$something ||", only if after || is empty or empty spaces, and end of line
    if (RegExp(r'\|\|(?=\s*$)').hasMatch(expression)) {
      expression = expression.replaceAll(RegExp(r'\|\|(?=\s*$)'), '').trim();
    }

    //in case mod manager expression was at the start
    //remove first && such as "&& $something"
    if (expression.startsWith("&&")) {
      expression = expression.replaceFirst("&&", "").trim();
    }

    //in case mod manager expression was at the start
    //remove first || such as "|| $something"
    if (expression.startsWith("||")) {
      expression = expression.replaceFirst("||", "").trim();
    }

    //in case mod manager expression was in the middle
    //"$something && && $anything" to "$something && $anything"
    if (RegExp(r'&&\s*&&').hasMatch(expression)) {
      expression = expression.replaceAll(RegExp(r'&&\s*&&'), '&&').trim();
    }

    //"$something && || $anything" to "$something && $anything"
    if (RegExp(r'&&\s*\|\|').hasMatch(expression)) {
      expression = expression.replaceAll(RegExp(r'&&\s*\|\|'), '||').trim();
    }

    //"$something || || $anything" to "$something || $anything"
    if (RegExp(r'\|\|\s*\|\|').hasMatch(expression)) {
      expression = expression.replaceAll(RegExp(r'\|\|\s*\|\|'), '||').trim();
    }

    //"$something || && $anything" to "$something && $anything"
    if (RegExp(r'\|\|\s*&&').hasMatch(expression)) {
      expression = expression.replaceAll(RegExp(r'\|\|\s*&&'), '&&').trim();
    }

    if (_isWrappedInMatchingParens(expression)) {
      expression = expression.substring(1, expression.length - 1).trim();
    }
  }
  return expression;
}

/// Will remove the manager if-endif, the added Constants var, and manager comments from ini file
Future<List<TextSpan>> restoreManagedMod(List<Directory> modDirs) async {
  List<TextSpan> operationLogs = [];
  bool containsError = false;

  for (Directory folder in modDirs) {
    List<String> iniFiles = await _findIniFilesRecursive(folder.path);
    for (final iniFile in iniFiles) {
      bool modified = false;
      try {
        List<String> rawLines = await forceReadAsLinesUtf8(File(iniFile));
        StackCollection<String> ifStack = StackCollection();

        for (var i = 0; i < rawLines.length; i++) {
          final trimmedLineLower = rawLines[i].trim().toLowerCase();
          final trimmedLineLowerNoSpaceNoParentheses = rawLines[i]
              .trim()
              .toLowerCase()
              .replaceAll(' ', '')
              .replaceAll('(', '')
              .replaceAll(')', '');

          //reset if stack after new section
          if (trimmedLineLower.startsWith('[')) {
            ifStack = StackCollection();
            continue;
          }

          //remove manager comment mark
          if (trimmedLineLower.startsWith(';') &&
              (trimmedLineLower.contains('no reload mod manager') ||
                  trimmedLineLower.contains('";-;" are errored') ||
                  trimmedLineLower.contains('";+;" are disabled keys') ||
                  trimmedLineLower.contains("errored conditional blocks") ||
                  trimmedLineLower.contains(
                    "if certain syntax is only available",
                  ))) {
            rawLines[i] = "-----";
            modified = true;
            continue;
          }

          //remove managed_slot_id var declaration
          if (trimmedLineLower
              .replaceAll(' ', '')
              .startsWith(r"global$managed_slot_id=")) {
            rawLines[i] = "-----";
            modified = true;
            continue;
          }

          bool startsWithSpecialComment1 = trimmedLineLower
              .replaceAll(' ', '')
              .startsWith(';-;condition=');
          bool startsWithSpecialComment2 = trimmedLineLower
              .replaceAll(' ', '')
              .startsWith(';+;condition=');
          //remove manager condition expression
          if (trimmedLineLower.replaceAll(' ', '').startsWith('condition=') ||
              startsWithSpecialComment1 ||
              startsWithSpecialComment2) {
            final indexOfEqual = rawLines[i].indexOf('=');
            final expression = rawLines[i].substring(indexOfEqual + 1).trim();
            String modifiedExpression =
                _sanitizeKeyConditionExpressionFromModManager(expression);

            if (expression != modifiedExpression) {
              if (modifiedExpression == "") {
                rawLines[i] = "-----";
              } else {
                rawLines[i] =
                    startsWithSpecialComment1
                        ? ";-;condition = $modifiedExpression"
                        : startsWithSpecialComment2
                        ? ";+;condition = $modifiedExpression"
                        : "condition = $modifiedExpression";
              }
              modified = true;
              continue;
            }
          }

          //add "if" line to ifStack and remove if it's manager "if" line
          if (trimmedLineLower.startsWith("if ")) {
            ifStack.push(trimmedLineLower);
            if (trimmedLineLowerNoSpaceNoParentheses.contains(
                  r"if$managed_slot_id==$\modmanageragl\group_",
                ) ||
                trimmedLineLowerNoSpaceNoParentheses.contains(
                  r"if$\aglg_mm\g",
                )) {
              rawLines[i] = "-----";
              modified = true;
              continue;
            }
          }

          //remove endif line that connected to manager if
          if (trimmedLineLower == "endif") {
            final ifLine = ifStack.pop();
            if (ifLine != null &&
                (ifLine
                        .replaceAll(' ', '')
                        .contains(
                          r"if$managed_slot_id==$\modmanageragl\group_",
                        ) ||
                    ifLine
                        .replaceAll(' ', '')
                        .replaceAll('(', '')
                        .replaceAll(')', '')
                        .contains(r"if$\aglg_mm\g"))) {
              rawLines[i] = "-----";
              modified = true;
              continue;
            }
          }

          rawLines[i] = _removeFirstFourSpaces(rawLines[i]);
        }

        if (modified) {
          rawLines = rawLines.where((element) => element != "-----").toList();
          await safeWriteIni(File(iniFile), rawLines.join('\n'));
        }
      } catch (_) {
        containsError = true;
        operationLogs.add(
          TextSpan(
            text:
                '${'Error restoring'.tr(args: [p.basename(folder.path)])}.\n${ConstantVar.defaultErrorInfo}\n\n',
            style: GoogleFonts.poppins(color: Colors.red, fontSize: 14),
          ),
        );
      }
    }
  }

  operationLogs.add(
    containsError
        ? TextSpan(
          text: 'Mods restored. But there are some errors.'.tr(),
          style: GoogleFonts.poppins(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        )
        : TextSpan(
          text: 'Mods restored!'.tr(),
          style: GoogleFonts.poppins(color: Colors.green, fontSize: 14),
        ),
  );
  return operationLogs;
}

//public method called from button
Future<List<TextSpan>> updateModData(
  String modsPath,
  Function setBoolIfNeedAutoReload,
  TargetGame targetGame,
  Map<String, String> knownModdingLibraries,
) async {
  List<TextSpan> operationLogs = [];
  setBoolIfNeedAutoReload(true);
  bool needReloadManual = false;

  final basePath = p.dirname(modsPath);
  final d3dxIni = p.join(basePath, "d3dx.ini");
  final dllPath = p.join(basePath, "d3d11.dll");

  Ref<bool> errorShouldTryAgain = Ref(false);
  Ref<bool> usingCustomXxmiDll = Ref(false);
  Ref<bool> usingSupportedXxmiDll = Ref(false);

  final stopwatch = Stopwatch()..start();

  try {
    //Prepare _MANAGED_ folder first, make sure it's there or old managed folder to be new _MANAGED_ folder
    //And also create some ini files from template
    final (String, bool) preparing = await _prepareManagedFolder(
      modsPath,
      operationLogs,
      errorShouldTryAgain,
      usingCustomXxmiDll,
      usingSupportedXxmiDll,
      targetGame,
      dllPath,
    );

    final managedPath = preparing.$1;
    needReloadManual = preparing.$2;

    //Get all mods for each group directly and once
    final groupFullPathsAndIndexes = await getGroupFolders(
      managedPath,
      shouldThrowOnError: true,
    );

    //filepath <> libName
    final Map<String, String> filePathsWithKnownLibNamespace = {};

    final Map<(String, int), List<ModData>> groupAndModsPair = {};

    for (final (groupPath, groupIndex) in groupFullPathsAndIndexes) {
      final normalizedPath = p.normalize(groupPath);
      final key = (normalizedPath, groupIndex);

      final mods = await getModsOnGroup(normalizedPath, false);

      groupAndModsPair[key] = mods;
    }

    //Fix duplicated namespaces first, if any + look for known lib namespaces in managed mod
    await _autoModifyDuplicateNamespaceInManagedMod(
      groupAndModsPair,
      managedPath,
      filePathsWithKnownLibNamespace,
      knownModdingLibraries,
    );

    //Get errored lines from xxmi ini handler
    final errorReport = await getErroredLines(
      d3dxIni,
      basePath,
      knownModdingLibraries,
    );

    //Show duplicate known libs, libDisplayName <> files of the lib
    for (var entry in errorReport.duplicateLibs.entries) {
      final libName = entry.key;
      final filePaths = entry.value
          .map((e) {
            return p.relative(e, from: p.dirname(basePath));
          })
          .toList()
          .join('\n');

      operationLogs.add(
        TextSpan(
          text: "Duplicate modding library".tr(args: [libName, filePaths]),
          style: GoogleFonts.poppins(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontSize: 14,
          ),
        ),
      );
      operationLogs.add(
        TextSpan(
          text: "Keep only one copy of modding library".tr(args: [libName]),
          style: GoogleFonts.poppins(
            color: Colors.red,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
      );
    }

    //Show non existent lib, libDisplayName <> first mod that use it
    for (var entry in errorReport.nonExistentLibs.entries) {
      final libName = entry.key;
      final filePath = entry.value;

      if (!p.isWithin(managedPath, filePath)) continue;

      final (groupName, modName, relativePath) = await _resolveGroupAndModName(
        filePath,
        managedPath,
      );

      operationLogs.add(
        TextSpan(
          text: "Missing modding library".tr(
            args: [
              libName,
              groupName != null && modName != null
                  ? "$groupName - $modName"
                  : p.relative(filePath, from: managedPath),
            ],
          ),
          style: GoogleFonts.poppins(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontSize: 14,
          ),
        ),
      );
    }

    //Show lib that's inside managed folder
    for (var entry in filePathsWithKnownLibNamespace.entries) {
      final libName = entry.value;
      final filePath = entry.key;

      if (!p.isWithin(managedPath, filePath)) continue;

      final (groupName, modName, relativePath) = await _resolveGroupAndModName(
        filePath,
        managedPath,
      );

      operationLogs.add(
        TextSpan(
          text: "Modding library is inside managed folder".tr(
            args: [
              libName,
              groupName != null && modName != null
                  ? "$groupName - $modName"
                  : p.relative(filePath, from: managedPath),
            ],
          ),
          style: GoogleFonts.poppins(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontSize: 14,
          ),
        ),
      );
      operationLogs.add(
        TextSpan(
          text: "Please put modding library outside managed folder".tr(
            args: [libName],
          ),
          style: GoogleFonts.poppins(
            color: Colors.red,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
      );
    }

    final allIniFiles = await findIniFilesRecursiveExcludeDisabled(managedPath);
    final longPathIniFiles =
        allIniFiles
            .where((path) => path.length >= 200)
            .map((e) => p.relative(e, from: basePath))
            .toList();

    //Show path that's too long, cannot be detected in errored lines, and can cause game crash
    if (longPathIniFiles.isNotEmpty) {
      operationLogs.add(
        TextSpan(
          text: "The following ini files have paths that are too long".tr(
            args: ["  <>  ${longPathIniFiles.join("\n  <>  ")}"],
          ),
          style: GoogleFonts.poppins(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontSize: 14,
          ),
        ),
      );
      operationLogs.add(
        TextSpan(
          text: "Please shorten the folder names".tr(),
          style: GoogleFonts.poppins(
            color: Colors.red,
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
      );
    }

    //Fix any crash line that's not in _MANAGED_ folder, if any
    await _fixNonManagedModsCrashLine(errorReport, managedPath);

    await Future.wait([
      for (final entry in groupAndModsPair.entries)
        () async {
          final (groupPath, groupIndex) = entry.key;
          final modsData = entry.value;

          await _deleteGroupIniFiles(
            groupPath,
            operationLogs,
            errorShouldTryAgain,
          );
          await _createGroupIni(
            groupPath,
            groupIndex,
            modsData.length,
            operationLogs,
            errorShouldTryAgain,
          );

          // for (var mod in modDatas) {
          //   if (mod.modIcon == null) {
          //     await _tryAutoGetModIcon(mod.modDir);
          //   }
          // }

          await Future.wait([
            for (var j = 0; j < modsData.length; j++)
              if (j != 0 &&
                  !p
                      .basename(modsData[j].modPath)
                      .toLowerCase()
                      .startsWith('disabled'))
                _manageMod(
                  modsData[j].modPath,
                  'group_$groupIndex',
                  modsData[j].realIndex,
                  groupIndex,
                  operationLogs,
                  errorReport,
                  errorShouldTryAgain,
                ),
          ]);
        }(),
    ]);

    stopwatch.stop();

    final elapsed = stopwatch.elapsed;
    final timeText =
        elapsed.inMinutes > 0
            ? '${elapsed.inMinutes}m ${elapsed.inSeconds % 60}s'
            : elapsed.inSeconds > 0
            ? '${elapsed.inSeconds}.${(elapsed.inMilliseconds % 1000) ~/ 100}s'
            : '${elapsed.inMilliseconds}ms';

    operationLogs.add(
      !errorShouldTryAgain.value
          ? TextSpan(
            children: [
              TextSpan(
                text: 'Mods successfully managed!'.tr(),
                style: GoogleFonts.poppins(
                  color: Colors.green,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextSpan(
                text: '  $timeText',
                style: GoogleFonts.poppins(
                  color: Colors.grey,
                  fontSize: 13,
                  fontWeight: FontWeight.w400,
                ),
              ),
              if (elapsed.inSeconds >= 3)
                TextSpan(
                  text:
                      'To get faster mod reload, consider disabling mods you rarely use.'
                          .tr(),
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              if (usingCustomXxmiDll.value)
                TextSpan(
                  text: 'XXMI for NRMM detected'.tr(),
                  style: GoogleFonts.poppins(
                    color: Colors.yellow,
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              if (!usingCustomXxmiDll.value && !usingSupportedXxmiDll.value)
                TextSpan(
                  text: 'Standard XXMI/3DMigoto detected'.tr(),
                  style: GoogleFonts.poppins(
                    color: Colors.grey,
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              if (!usingCustomXxmiDll.value && usingSupportedXxmiDll.value)
                TextSpan(
                  text: 'Supported XXMI/3DMigoto detected'.tr(),
                  style: GoogleFonts.poppins(
                    color: Colors.grey,
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              if (usingCustomXxmiDll.value)
                TextSpan(
                  text: '\n${'Learn more'.tr()}',
                  style: GoogleFonts.poppins(
                    color: Colors.yellow,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    decoration: TextDecoration.underline,
                    decorationThickness: 2,
                  ),
                  recognizer:
                      TapGestureRecognizer()
                        ..onTap = () async {
                          try {
                            if (!await launchUrl(
                              Uri.parse(
                                "https://github.com/Aglglg/xxmi-libs-package/releases",
                              ),
                            )) {}
                          } catch (_) {}
                        },
                ),
            ],
          )
          : TextSpan(
            text:
                'Mods managed but with some errors. Read error information above and try again.'
                    .tr(),
            style: GoogleFonts.poppins(
              color: const Color.fromARGB(255, 189, 170, 0),
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
    );

    if (needReloadManual) {
      setBoolIfNeedAutoReload(false);
      operationLogs.add(
        TextSpan(
          text: "Please do manual reload with F10".tr(),
          style: GoogleFonts.poppins(
            color: const Color.fromARGB(255, 189, 170, 0),
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      );
    }
  } on NamespaceRewriteException catch (e) {
    operationLogs.clear();
    operationLogs.add(
      TextSpan(
        text:
            "${'Duplicate namespace that cannot be automatically fixed'.tr(args: [e.groupName.toString(), e.modName])}${ConstantVar.defaultErrorInfo}",
        style: GoogleFonts.poppins(color: Colors.red, fontSize: 14),
      ),
    );
  } on IniHandlerException catch (e) {
    operationLogs.clear();
    operationLogs.add(
      TextSpan(
        text: "${'Failed to call function to detect errored lines.'.tr()}\n",
        style: GoogleFonts.poppins(color: Colors.red, fontSize: 14),
      ),
    );
    operationLogs.add(
      TextSpan(
        text: e.toString(),
        style: GoogleFonts.poppins(
          color: Colors.grey,
          fontSize: 13,
          fontWeight: FontWeight.w400,
        ),
      ),
    );
  } catch (e) {
    operationLogs.clear();
    operationLogs.add(
      TextSpan(
        text: "${'Unexpected error!'.tr()} ${ConstantVar.defaultErrorInfo}\n",
        style: GoogleFonts.poppins(color: Colors.red, fontSize: 14),
      ),
    );
    operationLogs.add(
      TextSpan(
        text: e.toString(),
        style: GoogleFonts.poppins(
          color: Colors.grey,
          fontSize: 13,
          fontWeight: FontWeight.w400,
        ),
      ),
    );
  }

  return operationLogs;
}

Future<(String? groupName, String? modName, String relativePath)>
_resolveGroupAndModName(String iniPath, String managedPath) async {
  Directory? current = File(iniPath).parent;

  Directory? modRoot;
  Directory? groupRoot;

  while (current != null && p.isWithin(managedPath, current.path)) {
    final modNameFile = File(p.join(current.path, 'modname'));
    if (modRoot == null && await modNameFile.exists()) {
      modRoot = current;
    }

    final groupNameFile = File(p.join(current.path, 'groupname'));
    if (modRoot != null && await groupNameFile.exists()) {
      groupRoot = current;
      break;
    }

    final parent = current.parent;
    if (parent.path == current.path) break;
    current = parent;
  }

  String? modName;
  String? groupName;

  if (modRoot != null) {
    try {
      modName = await File(
        p.join(modRoot.path, 'modname'),
      ).readAsString().then((s) => s.trim());
    } catch (_) {}
  }

  if (groupRoot != null) {
    try {
      groupName = await File(
        p.join(groupRoot.path, 'groupname'),
      ).readAsString().then((s) => s.trim());
    } catch (_) {}
  }

  final relativePath =
      modRoot != null
          ? p.relative(iniPath, from: modRoot.path)
          : p.relative(iniPath, from: managedPath);

  return (groupName, modName, relativePath);
}

Future<void> _fixNonManagedModsCrashLine(
  ErroredLinesReport errorReport,
  String managedPath,
) async {
  for (var entry in errorReport.crashLines.entries) {
    final filePath = entry.key;
    final erroredLines = entry.value;
    if (!p.isWithin(managedPath, filePath)) {
      try {
        final lines = await forceReadAsLinesUtf8(File(filePath));

        for (var erroredLine in erroredLines) {
          final idx = erroredLine.lineIndex;
          if (idx < 0 || idx >= lines.length) continue;

          if (lines[idx].trim().toLowerCase() ==
                  erroredLine.trimmedLine.toLowerCase() &&
              !lines[idx].trim().startsWith(";-;")) {
            lines[idx] = ";-;${lines[idx].trim()}";
          }
        }
        await safeWriteIni(File(filePath), lines.join('\n'));
      } catch (_) {}
    }
  }
}

Future<(String, bool)> _prepareManagedFolder(
  String modsPath,
  List<TextSpan> operationLogs,
  Ref<bool> errorShouldTryAgain,
  Ref<bool> usingCustomXxmiDll,
  Ref<bool> usingSupportedXxmiDll,
  TargetGame targetGame,
  String dllPath,
) async {
  final managedPath = p.join(modsPath, ConstantVar.managedFolderName);
  bool needReloadManual = false;

  //Try to rename old managed folder if managed folder not exist yet (V1 Legacy)
  if (!await Directory(managedPath).exists()) {
    await _tryRenameOldManagedFolder(modsPath);
  }
  //if still not exist, create managed folder
  if (!await Directory(managedPath).exists()) {
    await Directory(managedPath).create();
  }

  //if background keypress not exist, ask user to reload manually
  if (!await File(
        p.join(managedPath, ConstantVar.nrmmKeypressFileName),
      ).exists() ||
      !await File(
        p.join(managedPath, ConstantVar.nrmmIncluderFileName),
      ).exists()) {
    needReloadManual = true;
  }

  await _createBackgroundKeypressIni(
    managedPath,
    operationLogs,
    errorShouldTryAgain,
    usingCustomXxmiDll,
    usingSupportedXxmiDll,
    targetGame,
    dllPath,
  );
  await _createManagerGroupIni(managedPath, operationLogs, errorShouldTryAgain);

  return (managedPath, needReloadManual);
}

Future<String?> getNamespace(File iniFile) async {
  String? namespace;
  List<String> lines = [];

  try {
    lines = await forceReadAsLinesUtf8(iniFile);
  } catch (_) {}

  for (var i = 0; i < lines.length; i++) {
    final String trimmedLine = lines[i].trim();
    // only line that's not comment
    if (!trimmedLine.startsWith(';')) {
      //if line starts with [, stop this line loop, namespace won't be located any further down
      if (trimmedLine.startsWith('[')) break;
      //in case found the namespace, not case sensitive, ignore spaces temporarily, check if starts with 'namespaces='
      if (trimmedLine
          .toLowerCase()
          .replaceAll(' ', '')
          .startsWith('namespace=')) {
        //
        namespace = trimmedLine.substring(trimmedLine.indexOf('=') + 1).trim();

        break; //do not look for other lines, already found
      }
    }
  }
  return namespace;
}

Future<bool> replaceNamespace(
  String originalNamespace,
  String modifiedNamespace,
  List<String> iniFilesPath,
) async {
  List<File> backupFiles = [];
  List<File> tmpModifiedFiles = [];

  //#1, CREATE BACKUP
  for (var path in iniFilesPath) {
    try {
      //do not use copy directly because it'll transfer file permission and attribute too
      //and sometimes cause cannot delete .baknamespace file
      backupFiles.add(await _copyIniContentOnlyNamespace(path));
    } catch (_) {
      //in case failed, delete all previous created bak backup and return
      await _deleteTemporaryFiles(backupFiles);
      return false;
    }
  }

  //2#, CREATE TMP FILE
  for (final path in iniFilesPath) {
    final file = File(path);
    if (!await file.exists()) continue;

    try {
      final lines = await forceReadAsLinesUtf8(file);

      final newLines = _generateModifiedLinesNamespace(
        lines,
        originalNamespace,
        modifiedNamespace,
      );
      //if new lines is changed/modified
      if (newLines.$1) {
        //2#, CREATE TMP FILE
        try {
          final tempFile = await safeWriteIni(
            file,
            newLines.$2.join('\n'),
            immediatelyRename: false,
          );

          //If success, add to list tmp file
          if (tempFile != null) {
            tmpModifiedFiles.add(tempFile);
          }
        } catch (_) {
          //if failed to write tmp file, abort everything and delete. return false
          await _deleteTemporaryFiles(backupFiles);
          await _deleteTemporaryFiles(tmpModifiedFiles);
          return false;
        }
      }
    } catch (_) {
      //if failed to read ini file, abort everything and delete. return false
      await _deleteTemporaryFiles(backupFiles);
      await _deleteTemporaryFiles(tmpModifiedFiles);
      return false;
    }
  }

  //#3, Try rename TMP to ini file
  for (var tmpFile in tmpModifiedFiles) {
    try {
      String tmpFilename = p.basename(tmpFile.path);
      String iniFilename = tmpFilename.replaceFirst(
        ".tmp",
        "",
        tmpFilename.length - ".tmp".length,
      );
      String iniFilePath = p.join(p.dirname(tmpFile.path), iniFilename);
      await tmpFile.rename(iniFilePath);
    } catch (_) {
      await _revertToBakFilesNamespace(backupFiles);
      await _deleteTemporaryFiles(backupFiles);
      await _deleteTemporaryFiles(tmpModifiedFiles);
      return false;
    }
  }
  //Return true success if reached here, DON'T forget to delete bakFiles
  await _deleteTemporaryFiles(backupFiles);
  return true;
}

(bool, List<String>) _generateModifiedLinesNamespace(
  List<String> lines,
  String originalNamespace,
  String modifiedNamespace,
) {
  //add \namespace\, because usually namespace accessed like this, to prevent modifying other words that's the same as the namespace, but not actually referencing the namespace
  final regex = RegExp(
    RegExp.escape("\\$originalNamespace\\"),
    caseSensitive: false,
  );

  bool changed = false;
  final newLines =
      lines.map((line) {
        // skip comment
        if (line.trim().startsWith(';')) return line;

        // if starts with "namespace=", replace it manually, do not use regex, because regex, added '\' at beginning and end
        if (line
            .trim()
            .toLowerCase()
            .replaceAll(' ', '')
            .startsWith('namespace=')) {
          String namespace =
              line.trim().substring(line.trim().indexOf('=') + 1).trim();
          //only replace this namespace line, only if it's the same as original namespace, ofc
          if (namespace.toLowerCase() == originalNamespace.toLowerCase()) {
            changed = true;
            return "namespace = $modifiedNamespace";
          } else {
            return line;
          }
        }

        // Replace other, use regex like \originalNamespace\ to minimize wrong target replace
        if (regex.hasMatch(line)) {
          changed = true;
          return line.replaceAll(regex, "\\$modifiedNamespace\\");
        }

        //return original line if not modified
        return line;
      }).toList();

  return (changed, newLines);
}

Future<void> _revertToBakFilesNamespace(List<File> bakFiles) async {
  for (var bakFile in bakFiles) {
    try {
      String bakFilename = p.basename(bakFile.path);
      String iniFilename = bakFilename.replaceFirst(
        ".baknamespace",
        "",
        bakFilename.length - ".baknamespace".length,
      );
      String iniFilePath = p.join(p.dirname(bakFile.path), iniFilename);
      await bakFile.rename(iniFilePath);
    } catch (_) {}
  }
}

Future<void> _deleteTemporaryFiles(List<File> files) async {
  for (var file in files) {
    try {
      await file.delete();
    } catch (_) {}
  }
}

Future<File> _copyIniContentOnlyNamespace(String iniPath) async {
  try {
    String content = await forceReadAsStringUtf8(File(iniPath));
    return await File("$iniPath.baknamespace").writeAsString(content);
  } catch (_) {
    rethrow;
  }
}

class NamespaceRewriteException implements Exception {
  final String groupName;
  final String modName;

  const NamespaceRewriteException({
    required this.groupName,
    required this.modName,
  });

  @override
  String toString() {
    return 'NamespaceRewriteException: '
        'group=$groupName, '
        'mod="$modName"';
  }
}

Future<void> _autoModifyDuplicateNamespaceInManagedMod(
  Map<(String, int), List<ModData>> groupAndModsPair,
  String managedPath,
  Map<String, String> filePathsWithKnownLibNamespace,
  Map<String, String> knownModdingLibraries,
) async {
  final namespacesInManaged = <String>{};

  for (final entry in groupAndModsPair.entries) {
    final namespacesInGroup = <String>{};
    final mods = entry.value;
    final key = entry.key;

    for (final mod in mods) {
      final iniFiles = await findIniFilesRecursiveExcludeDisabled(mod.modPath);

      // Scan namespaces in this mod
      final namespacesInMod = <String>{};

      for (final path in iniFiles) {
        final ns = await getNamespace(File(path));
        if (ns != null) {
          namespacesInMod.add(ns.toLowerCase());

          //Also report if the namespace is the known lib namespace
          if (knownModdingLibraries.keys.contains(ns.toLowerCase())) {
            filePathsWithKnownLibNamespace[path] =
                knownModdingLibraries[ns.toLowerCase()]!;
          }
        }
      }

      // Plan namespace changes
      final plannedChanges = <String, String>{};
      final futureNamespaces = {...namespacesInMod};

      for (final namespace in namespacesInMod) {
        if ((namespacesInGroup.contains(namespace) ||
                namespacesInManaged.contains(namespace)) &&
            //if it's namespace from known modding lib, let xxmi ini handler handle it later
            !knownModdingLibraries.keys.contains(namespace)) {
          final newNamespace = _getNewNamespace(
            namespace,
            futureNamespaces,
            namespacesInGroup,
            namespacesInManaged,
          );

          plannedChanges[namespace] = newNamespace;
          futureNamespaces
            ..remove(namespace)
            ..add(newNamespace);
        }
      }

      // Apply changes
      for (final entry in plannedChanges.entries) {
        final ok = await replaceNamespace(entry.key, entry.value, iniFiles);

        if (!ok) {
          await _markAsNamespaced(mod.modPath, true);
          final (groupName, _, _) = await _resolveGroupAndModName(
            iniFiles[0],
            managedPath,
          );
          throw NamespaceRewriteException(
            groupName: groupName ?? "Group_${key.$2}",
            modName: mod.modName,
          );
        }
      }

      // Commit mod namespaces into group state
      namespacesInGroup.addAll(futureNamespaces);

      await _markAsNamespaced(mod.modPath, futureNamespaces.isNotEmpty);
    }

    // Commit group namespaces into global state
    namespacesInManaged.addAll(namespacesInGroup);
  }
}

String _getNewNamespace(
  String base,
  Set<String> namespacesInMod,
  Set<String> namespacesInGroup,
  Set<String> namespacesInManaged,
) {
  final occupied = <String>{
    ...namespacesInMod,
    ...namespacesInGroup,
    ...namespacesInManaged,
  };

  if (!occupied.contains(base)) {
    return base;
  }

  var suffix = 1;
  while (true) {
    final candidate = '${base}_$suffix';
    if (!occupied.contains(candidate)) {
      return candidate;
    }
    suffix++;
  }
}

Future<void> _tryRenameOldManagedFolder(String modsPath) async {
  final oldPath = p.join(modsPath, ConstantVar.oldManagedFolderName);
  final anotherOldPath = p.join(
    modsPath,
    ConstantVar.anotherOldManagedFolderName,
  );

  final newPath = p.join(modsPath, ConstantVar.managedFolderName);
  final oldDir = Directory(oldPath);
  final anotherOldDir = Directory(anotherOldPath);

  if (await oldDir.exists()) {
    await oldDir.rename(newPath);
  } else if (await anotherOldDir.exists()) {
    await anotherOldDir.rename(newPath);
  }
}

Future<bool> dllSupportsAdditionalForegroundWindow(String dllPath) async {
  final raf = await File(dllPath).open();
  try {
    return await _checkRdata(raf);
  } catch (_) {
    return false;
  } finally {
    await raf.close();
  }
}

Future<Uint8List> _peRead(RandomAccessFile raf, int offset, int length) async {
  await raf.setPosition(offset);
  return raf.read(length);
}

Future<bool> _checkRdata(RandomAccessFile raf) async {
  final dos = await _peRead(raf, 0, 64);
  if (dos.length < 64 || dos[0] != 0x4D || dos[1] != 0x5A) {
    return false;
  }

  final peOffset = ByteData.sublistView(dos).getUint32(0x3C, Endian.little);
  final coff = await _peRead(raf, peOffset, 24);
  if (coff.length < 24 || coff[0] != 0x50 || coff[1] != 0x45) {
    return false;
  }

  final bd = ByteData.sublistView(coff);
  final numSections = bd.getUint16(6, Endian.little);
  final optHeaderSize = bd.getUint16(20, Endian.little);
  final sectionTableStart = peOffset + 4 + 20 + optHeaderSize;

  for (int i = 0; i < numSections; i++) {
    final sh = await _peRead(raf, sectionTableStart + i * 40, 40);
    if (sh.length < 40) continue;

    final shBd = ByteData.sublistView(sh);
    final characteristics = shBd.getUint32(36, Endian.little);

    final isReadOnlyDataSection =
        (characteristics & 0x00000040) != 0 &&
        (characteristics & 0x40000000) != 0 &&
        (characteristics & 0x80000000) == 0;

    final name = String.fromCharCodes(sh.sublist(0, 8).where((b) => b != 0));
    final isTargetName = name == '.rdata' || name == '.rodata';

    if (!isReadOnlyDataSection && !isTargetName) continue;

    final rawSize = shBd.getUint32(16, Endian.little);
    final rawOffset = shBd.getUint32(20, Endian.little);
    if (rawSize == 0 || rawOffset == 0) continue;

    final section = await _peRead(raf, rawOffset, rawSize);

    if (_containsUtf16Le(section, 'additional_foreground_window')) {
      return true;
    }
  }

  return false;
}

bool _containsUtf16Le(Uint8List bytes, String str) {
  final needle = Uint8List(str.length * 2);
  for (int i = 0; i < str.length; i++) {
    needle[i * 2] = str.codeUnitAt(i);
  }

  final int needleLen = needle.length;
  final int first = needle[0], second = needle[1];
  int idx = 0;

  while (idx <= bytes.length - needleLen) {
    idx = bytes.indexOf(first, idx);
    if (idx == -1 || idx > bytes.length - needleLen) break;

    if (bytes[idx + 1] == second) {
      int j = 2;
      while (j < needleLen && bytes[idx + j] == needle[j]) j++;
      if (j == needleLen) return true;
    }
    idx++;
  }
  return false;
}

Future<bool> _isDllForNrmm(String dllPath) async {
  return Isolate.run(() {
    final file = File(dllPath);
    // Sanity check — a real d3d11.dll is between 1MB and 150MB
    final size = file.lengthSync();
    if (size < 1024 * 1024 || size > 150 * 1024 * 1024) return false;

    final bytes = file.readAsBytesSync();
    final needle = ascii.encode('"Manager" key supported in [Loader] section');
    final nLen = needle.length;

    final skip = List<int>.filled(256, nLen);
    for (int i = 0; i < nLen - 1; i++) {
      skip[needle[i]] = nLen - 1 - i;
    }

    int i = nLen - 1;
    while (i < bytes.length) {
      int j = nLen - 1, k = i;
      while (j >= 0 && bytes[k] == needle[j]) {
        k--;
        j--;
      }
      if (j == -1) return true;
      i += skip[bytes[i]];
    }
    return false;
  });
}

Future<void> _createBackgroundKeypressIni(
  String managedPath,
  List<TextSpan> operationLogs,
  Ref<bool> errorShouldTryAgain,
  Ref<bool> usingCustomXxmiDll,
  Ref<bool> usingSupportedXxmiDll,
  TargetGame targetGame,
  String dllPath,
) async {
  bool nrmmCustomXXMIDll = false;
  bool xxmiSupportAdditionalWindow = false;

  try {
    nrmmCustomXXMIDll = await _isDllForNrmm(dllPath);
  } catch (_) {}

  try {
    xxmiSupportAdditionalWindow = await dllSupportsAdditionalForegroundWindow(
      dllPath,
    );
  } catch (_) {}

  // Load the .txt template from assets
  final template = await rootBundle.loadString(
    Platform.isLinux
        ? 'assets/template_txt/listen_keypress_even_on_background.txt' // always listen on background for linux, game runs on wine/proton
        : nrmmCustomXXMIDll
        ? 'assets/template_txt/listen_keypress_manager.txt'
        : xxmiSupportAdditionalWindow
        ? 'assets/template_txt/listen_keypress_additional_window.txt'
        : 'assets/template_txt/listen_keypress_even_on_background.txt',
  );

  usingCustomXxmiDll.value = nrmmCustomXXMIDll;
  usingSupportedXxmiDll.value = xxmiSupportAdditionalWindow;

  // Create the required files
  final keypressfilePath = p.join(
    managedPath,
    ConstantVar.nrmmKeypressFileName,
  );
  final keypressFile = File(keypressfilePath);

  final includerfilePath = p.join(
    managedPath,
    ConstantVar.nrmmIncluderFileName,
  );
  final includerFile = File(includerfilePath);

  // Write content into the .ini file
  try {
    await keypressFile.writeAsString(
      template.replaceAll("{game}", targetGame.name),
    );
    await includerFile.writeAsString(
      "[IncludeKeypress]\ninclude = ${ConstantVar.nrmmKeypressFileName}",
    );
  } catch (_) {
    errorShouldTryAgain.value = true;
    operationLogs.add(
      TextSpan(
        text:
            "${'Error cannot create'.tr(args: [ConstantVar.nrmmKeypressFileName])}.\n${ConstantVar.defaultErrorInfo}\n\n",
        style: GoogleFonts.poppins(color: Colors.red, fontSize: 14),
      ),
    );
  }
}

Future<void> _createManagerGroupIni(
  String managedPath,
  List<TextSpan> operationLogs,
  Ref<bool> errorShouldTryAgain,
) async {
  // Load the .txt template from assets
  final template = await rootBundle.loadString(
    'assets/template_txt/template_manager_group.txt',
  );

  // Create the .ini file
  final filePath = p.join(managedPath, ConstantVar.managerGroupFileName);
  final iniFile = File(filePath);

  // Write content into the .ini file
  try {
    await iniFile.writeAsString(template);
  } catch (_) {
    errorShouldTryAgain.value = true;
    operationLogs.add(
      TextSpan(
        text:
            "${'Error cannot create'.tr(args: [ConstantVar.managerGroupFileName])}.\n${ConstantVar.defaultErrorInfo}\n\n",
        style: GoogleFonts.poppins(color: Colors.red, fontSize: 14),
      ),
    );
  }
}

Future<void> _deleteGroupIniFiles(
  String folderPath,
  List<TextSpan> operationLogs,
  Ref<bool> errorShouldTryAgain,
) async {
  final dir = Directory(folderPath);
  final regex = RegExp(r'^group_(?:[1-9]|[1-9][0-9]|[1-4][0-9]{2}|500)\.ini$');

  if (await dir.exists()) {
    await for (final entity in dir.list()) {
      if (entity is File) {
        final fileName = p.basename(entity.path);
        if (regex.hasMatch(fileName)) {
          try {
            await entity.delete();
          } catch (_) {
            errorShouldTryAgain.value = true;

            operationLogs.add(
              TextSpan(
                text:
                    '${'Error cannot delete previous unused group config'.tr(args: [fileName])}.\n${ConstantVar.defaultErrorInfo}\n\n',
                style: GoogleFonts.poppins(color: Colors.red),
              ),
            );
          }
        }
      }
    }
  }
}

String _buildMaskVariableDefinition(int totalModsInGroup) {
  // 501 / 24 = 20 + 1 = 21 => 0-20
  // 3 / 24 = 0 + 1 = 1 => 0
  int maskNeeded = ((totalModsInGroup / bitsPerMask).floor() + 1).clamp(
    0,
    maskCount,
  );

  final text = StringBuffer();
  for (var i = 0; i < maskNeeded; i++) {
    text.writeln("global \$m$i");
  }

  return text.toString();
}

String _buildLocalMaskVariableCalculation(int totalModsInGroup) {
  // 501 / 24 = 20 + 1 = 21 => 0-20
  // 3 / 24 = 0 + 1 = 1 => 0
  int maskNeeded = ((totalModsInGroup / bitsPerMask).floor() + 1).clamp(
    0,
    maskCount,
  );

  final text = StringBuffer();
  for (var i = 0; i < maskNeeded; i++) {
    text.writeln("\$mask_value = \$mask_value + \$m$i * (\$mask_id == $i)");
  }

  return text.toString();
}

String _buildMaskVariableCalculation(int totalModsInGroup) {
  // 501 / 24 = 20 + 1 = 21 => 0-20
  // 3 / 24 = 0 + 1 = 1 => 0
  int maskNeeded = ((totalModsInGroup / bitsPerMask).floor() + 1).clamp(
    0,
    maskCount,
  );

  final text = StringBuffer();
  for (var i = 0; i < maskNeeded; i++) {
    text.writeln("\$m$i = \$m$i + \$delta * (\$mask_id == $i)");
  }

  return text.toString();
}

String _buildMaskVariableTurnOffAll(int totalModsInGroup) {
  // 501 / 24 = 20 + 1 = 21 => 0-20
  // 3 / 24 = 0 + 1 = 1 => 0
  int maskNeeded = ((totalModsInGroup / bitsPerMask).floor() + 1).clamp(
    0,
    maskCount,
  );

  final text = StringBuffer();
  for (var i = 0; i < maskNeeded; i++) {
    text.writeln("\$m$i = ${i == 0 ? 1 : 0}");
  }

  return text.toString();
}

Future<void> _createGroupIni(
  String groupFullPath,
  int groupIndex,
  int totalModsInGroup,
  List<TextSpan> operationLogs,
  Ref<bool> errorShouldTryAgain,
) async {
  //Load the .txt template from assets
  final template = await rootBundle.loadString(
    'assets/template_txt/template_group.txt',
  );

  // Replace placeholders
  final modifiedTemplate = template
      // namespace = aglg_mm\{gx}
      .replaceAll("{gx}", "g$groupIndex")
      // global $gid = {x}
      .replaceAll("{x}", "$groupIndex")
      // global $m{x}
      .replaceAll(
        r"{global $mx}",
        _buildMaskVariableDefinition(totalModsInGroup),
      )
      .replaceAll(
        r"{$mask_value = $mask_value + $mx * ($mask_id == x)}",
        _buildLocalMaskVariableCalculation(totalModsInGroup),
      )
      .replaceAll(
        r"{$mx = $mx + $delta * ($mask_id == x)}",
        _buildMaskVariableCalculation(totalModsInGroup),
      )
      .replaceAll(r"{$mx = 0}", _buildMaskVariableTurnOffAll(totalModsInGroup));

  // Create the .ini file
  final filePath = p.join(groupFullPath, 'group_$groupIndex.ini');
  final iniFile = File(filePath);

  // Write content into the .ini file
  try {
    await iniFile.writeAsString(modifiedTemplate);
  } catch (_) {
    errorShouldTryAgain.value = true;
    operationLogs.add(
      TextSpan(
        text:
            "${'Error cannot create'.tr(args: ['group_$groupIndex.ini'])}.\n${ConstantVar.defaultErrorInfo}\n\n",
        style: GoogleFonts.poppins(color: Colors.red, fontSize: 14),
      ),
    );
  }
}

Future<void> _manageMod(
  String modFolder,
  String groupFolderName,
  int modIndex,
  int groupIndex,
  List<TextSpan> operationLogs,
  ErroredLinesReport errorReport,
  Ref<bool> errorShouldTryAgain,
) async {
  try {
    //Track file/namespace that already have "global $managed_slot_id", but on another file with same namespace
    final namespaceWithManagedVar = <String>[];

    // Find all INI files recursively
    final iniFiles = await findIniFilesRecursiveExcludeDisabled(modFolder);
    Ref<bool> oldAutoFix = Ref(false);
    Ref<bool> removedSyntaxError = Ref(false);

    // Create a list of Future objects for each INI file's backup and modification
    final futures = <Future>[];

    for (final iniFile in iniFiles) {
      // Create backup path
      final backupFile = p.setExtension(
        iniFile,
        '.${ConstantVar.managedBackupExtension}',
      );

      // Create a Future for each backup and modification
      futures.add(() async {
        // Create backup if it doesn't exist
        if (!await File(backupFile).exists()) {
          await File(iniFile).copy(backupFile);
        }

        // Modify the INI file
        await _modifyIniFile(
          iniFile,
          groupFolderName,
          modIndex,
          groupIndex,
          operationLogs,
          errorReport,
          errorShouldTryAgain,
          oldAutoFix,
          removedSyntaxError,
          namespaceWithManagedVar,
        );
      }());
    }

    // Wait for all the tasks to complete concurrently
    await Future.wait(futures);

    await _markAsOldAutoFix(modFolder, oldAutoFix.value);
    await _markAsRemovedSyntaxError(modFolder, removedSyntaxError.value);
  } catch (_) {
    errorShouldTryAgain.value = true;
    operationLogs.add(
      TextSpan(
        text:
            '${'Error in managing mod!'.tr()} ${ConstantVar.defaultErrorInfo}\n\n',
        style: GoogleFonts.poppins(color: Colors.red, fontSize: 14),
      ),
    );
  }
}

Future<void> _modifyIniFile(
  String iniFilePath,
  String groupFolderName,
  int modIndex,
  int groupIndex,
  List<TextSpan> operationLogs,
  ErroredLinesReport errorReport,
  Ref<bool> errorShouldTryAgain,
  Ref<bool> oldAutoFix,
  Ref<bool> removedSyntaxError,
  List<String> namespaceWithManagedVar,
) async {
  try {
    // Open the INI file and read it asynchronously
    final file = File(iniFilePath);
    final lines = await forceReadAsLinesUtf8(file);

    String? fileNamespace = await getNamespace(file);
    fileNamespace ??= iniFilePath;
    fileNamespace = fileNamespace.toLowerCase();

    //Modify lines based on error report first before adding or modifying anything
    _modifyLinesBasedOnError(
      lines,
      iniFilePath,
      errorReport,
      removedSyntaxError,
    );

    // Parse the INI file sections
    var parsedIni = await _parseIniSections(lines, oldAutoFix);

    // Modify the INI file sections based on the given modIndex and groupIndex
    _checkAndModifySections(
      parsedIni,
      modIndex,
      groupIndex,
      removedSyntaxError,
      fileNamespace,
      namespaceWithManagedVar,
    );

    _reorderByIniKeyPriority(parsedIni);

    //Remove manager if line, if inside that block is containing no command list line
    _removeManagerLineWhenUnused(parsedIni);

    _prettyIndentation(parsedIni);

    // Write the modified content back to the INI file
    String modifiedIni = _getLiteralIni(parsedIni);
    await safeWriteIni(file, modifiedIni);
  } catch (_) {
    errorShouldTryAgain.value = true;
    operationLogs.add(
      TextSpan(
        text:
            '${'Error! Cannot modify .ini file'.tr(args: [iniFilePath])}.\n${ConstantVar.defaultErrorInfo}\n\n',
        style: GoogleFonts.poppins(color: Colors.red, fontSize: 14),
      ),
    );
  }
}

void _modifyLinesBasedOnError(
  List<String> lines,
  String path,
  ErroredLinesReport errorReport,
  Ref<bool> removedSyntaxError,
) {
  //Create a Map of index to trimmedLine for quick lookup
  //index, trimmedLine
  final Map<int, String> expectedErrors = {};

  final fileCrashErrors = errorReport.crashLines[p.normalize(path)] ?? [];
  final fileOtherErrors = errorReport.otherError[p.normalize(path)] ?? [];
  final fileOtherErrorsMissingEndif =
      errorReport.otherErrorMissingEndif[p.normalize(path)] ?? [];

  for (var e in [
    ...fileCrashErrors,
    ...fileOtherErrors,
    ...fileOtherErrorsMissingEndif,
  ]) {
    expectedErrors[e.lineIndex] = e.trimmedLine;
  }

  final Set<int> missingEndifIndexes = {
    for (var e in fileOtherErrorsMissingEndif) e.lineIndex,
  };

  // We need to continue even if expectedErrors is empty to remove old marks, if somehow errored lines becomes valid.
  // For example, errored line because missing referenced namespace, but then user add the namespace later.

  //Iterate through every line in the file to sync state
  for (int i = 0; i < lines.length; i++) {
    final currentLine = lines[i];
    final trimmed = currentLine.trimLeft();
    final bool isMarked =
        trimmed.startsWith(';-;') || trimmed.startsWith(';;-;;');
    final bool shouldBeMarked = expectedErrors.containsKey(i);

    if (shouldBeMarked) {
      //Get the version without the mark to compare content
      String cleanLine = currentLine;

      if (currentLine.trimLeft().startsWith(';-;')) {
        cleanLine = currentLine.replaceFirst(';-;', '');
      } else if (currentLine.trimLeft().startsWith(';;-;;')) {
        cleanLine = currentLine.replaceFirst(';;-;;', '');
      }

      //Make sure the trimmed content matches the report
      if (cleanLine.trim().toLowerCase() == expectedErrors[i]!.toLowerCase()) {
        //ignore if syntax error is only "endif"
        if (expectedErrors[i]!.toLowerCase() != "endif") {
          removedSyntaxError.value = true;
        }
        //If it's on report, but not marked yet, add mark
        if (!isMarked) {
          //;;-;; for errored line "if missing endif", so it will not accidentally create problem on next Update Mod Data.
          final prefix = missingEndifIndexes.contains(i) ? ';;-;;' : ';-;';
          lines[i] = '$prefix${currentLine.trim()}';
        }
      }
    } else {
      //If a line is marked but NOT in the error report, remove the mark
      if (isMarked) {
        //replaceFirst only takes out the first occurrence of the tag, also ignore ;;-;;
        if (trimmed.startsWith(';-;')) {
          lines[i] = currentLine.replaceFirst(';-;', '');
        }
      }
    }
  }
}

Future<File?> safeWriteIni(
  File file,
  String content, {
  bool immediatelyRename = true,
}) async {
  final tempFile = File('${file.path}.tmp');

  //Write to temp file first
  try {
    await tempFile.writeAsString(content, flush: true);
  } catch (_) {
    rethrow;
  }

  //stop here if no need rename, return the temp file
  //currently, only used for change namespace, where if only 1 file cannot be modified, cancel every other files modification too.
  if (!immediatelyRename) {
    return tempFile;
  }

  //Replace original with temp
  try {
    await tempFile.rename(file.path);
  } catch (_) {
    //Don't forget to delete tmp if fail rename
    try {
      await tempFile.delete();
    } catch (_) {}
    rethrow;
  }

  return null;
}

Future<void> _markAsOldAutoFix(String modPath, bool mark) async {
  if (mark) {
    try {
      final fileMarkNamespaced = File(p.join(modPath, 'modforced'));

      if (!await fileMarkNamespaced.exists()) {
        await fileMarkNamespaced.writeAsString('');
      }
    } catch (_) {}
  } else {
    try {
      final fileMarkNamespaced = File(p.join(modPath, 'modforced'));

      if (await fileMarkNamespaced.exists()) {
        await fileMarkNamespaced.delete();
      }
    } catch (_) {}
  }
}

Future<void> _markAsRemovedSyntaxError(String modPath, bool mark) async {
  if (mark) {
    try {
      final fileMarkNamespaced = File(p.join(modPath, 'modsyntaxerrorremoved'));

      if (!await fileMarkNamespaced.exists()) {
        await fileMarkNamespaced.writeAsString('');
      }
    } catch (_) {}
  } else {
    try {
      final fileMarkNamespaced = File(p.join(modPath, 'modsyntaxerrorremoved'));

      if (await fileMarkNamespaced.exists()) {
        await fileMarkNamespaced.delete();
      }
    } catch (_) {}
  }
}

Future<void> _markAsNamespaced(String modPath, bool mark) async {
  if (mark) {
    try {
      final fileMarkNamespaced = File(p.join(modPath, 'modnamespaced'));

      if (!await fileMarkNamespaced.exists()) {
        await fileMarkNamespaced.writeAsString('');
      }
    } catch (_) {}
  } else {
    try {
      final fileMarkNamespaced = File(p.join(modPath, 'modnamespaced'));

      if (await fileMarkNamespaced.exists()) {
        await fileMarkNamespaced.delete();
      }
    } catch (_) {}
  }
}

class IniSection {
  String name;
  List<String> lines;

  IniSection(this.name, this.lines);
}

//Get last index in section, but not literal last index, because lines can be empty lines or comment lines
int _getLastIndexInSection(List<String> lines) {
  for (int j = lines.length - 1; j >= 0; j--) {
    final line = lines[j];
    final len = line.length;

    int i = 0;
    // Skip leading whitespace without allocating
    while (i < len) {
      final c = line.codeUnitAt(i);
      if (c != 32 && c != 9) break; // space or tab
      i++;
    }

    // Empty line
    if (i >= len) continue;

    // Comment line: starts with ';' BUT NOT ';-;'
    if (line.codeUnitAt(i) == 59) {
      // ';'
      if (i + 2 < len &&
          line.codeUnitAt(i + 1) == 45 && // '-'
          line.codeUnitAt(i + 2) == 59) {
        // ';'
        // ";-;" → treated as content
        return j + 1;
      }
      // Regular comment → skip
      continue;
    }

    // Real content
    return j + 1;
  }

  return lines.length;
}

String getSectionName(String trimmedLine) {
  if (trimmedLine.length == 1) return '';

  final close = trimmedLine.indexOf(']', 1);
  final raw =
      close == -1 ? trimmedLine.substring(1) : trimmedLine.substring(1, close);

  return raw.trim();
}

Future<List<IniSection>> _parseIniSections(
  List<String> allLines,
  Ref<bool> oldAutoFix,
) async {
  final List<IniSection> sections = [];
  IniSection currentSection = IniSection('__preamble__', []);
  sections.add(currentSection);

  for (var rawLine in allLines) {
    final trimmedLine = rawLine.trim();
    final trimmedLineLowerNoSpaceNoParentheses = rawLine
        .trim()
        .toLowerCase()
        .replaceAll(' ', '')
        .replaceAll('(', '')
        .replaceAll(')', '');

    if (trimmedLine.startsWith('[')) {
      // New section
      String sectionName = getSectionName(trimmedLine);
      currentSection = IniSection(sectionName, []);
      sections.add(currentSection);
    } else {
      //Add lines to current section
      if (trimmedLineLowerNoSpaceNoParentheses.contains(
            r"if$managed_slot_id==$\modmanageragl\group_",
          ) ||
          trimmedLineLowerNoSpaceNoParentheses.contains(r"if$\aglg_mm\g")) {
        //
        //but, do not add old manager if line (if$managed_slot_id==$\modmanageragl\group_) and new (if ($\aglg_mm\g1..)..)
        //
      } else if (_isConstantsSection(currentSection.name) &&
          trimmedLine
              .toLowerCase()
              .replaceAll(' ', '')
              .contains("\$managed_slot_id=") &&
          !trimmedLine.startsWith(';')) {
        //
        //also do not add $managed_slot_id on constants
        //
      } else if (trimmedLine.startsWith(';Force') &&
          trimmedLine.contains('by NRMM')) {
        //just add old auto fix mark
        oldAutoFix.value = true;
        currentSection.lines.add(rawLine);
      } else if (currentSection.name == '__preamble__' &&
          trimmedLine.startsWith(';') &&
          (trimmedLine.contains('No Reload Mod Manager') ||
              trimmedLine.contains('";-;" are errored') ||
              trimmedLine.contains('";+;" are disabled keys') ||
              trimmedLine.contains("Errored conditional blocks") ||
              trimmedLine.contains("If certain syntax is only available"))) {
        //
        //also do not NRMM mark, we'll add it back later
        //
      } else if (trimmedLine
              .replaceAll(' ', '')
              .toLowerCase()
              .startsWith('condition=') ||
          trimmedLine
              .replaceAll(' ', '')
              .toLowerCase()
              .startsWith(';-;condition=')) {
        //Condition line remove manager expression
        final indexOfEqual = trimmedLine.indexOf('=');
        final expression = trimmedLine.substring(indexOfEqual + 1).trim();
        String modifiedExpression =
            _sanitizeKeyConditionExpressionFromModManager(expression);
        if (modifiedExpression.isNotEmpty) {
          currentSection.lines.add(
            trimmedLine.startsWith(";-;")
                ? ";-;condition = $modifiedExpression"
                : "condition = $modifiedExpression",
          );
        }
      } else {
        // keep original line (with comments, etc.)
        currentSection.lines.add(rawLine);
      }
    }
  }

  // Always add a "Constants" section if needed, for $managed_slot_id var
  // NOT NEEDED ON NEW EXPRESSION
  // bool constantsSectionIsPresent = sections.any(
  //   (section) => section.name.toLowerCase() == "constants",
  // );

  // if (!constantsSectionIsPresent) {
  //   sections.add(IniSection('Constants', []));
  // }

  //Its only purpose is to remove warning overlay,
  //Keep in mind that NOT all lines in this section is a commandlist line
  for (var section in sections) {
    //TEXTUREOVERRIDE
    if (section.name.toLowerCase().startsWith('textureoverride')) {
      bool matchKeywordIsPresent = false;
      for (var line in section.lines) {
        if (line.trim().toLowerCase().startsWith('match_priority') ||
            line.trim().toLowerCase().startsWith('match_first_vertex') ||
            line.trim().toLowerCase().startsWith('match_first_index') ||
            line.trim().toLowerCase().startsWith('match_first_instance') ||
            line.trim().toLowerCase().startsWith('match_vertex_count') ||
            line.trim().toLowerCase().startsWith('match_index_count') ||
            line.trim().toLowerCase().startsWith('match_instance_count')) {
          matchKeywordIsPresent = true;
          break;
        }
      }

      if (!matchKeywordIsPresent) {
        //insert right before trailing comments/blanks
        section.lines.insert(
          _getLastIndexInSection(section.lines),
          'match_priority = 0',
        );
      }
    }
    //SHADER OVERRIDE
    else if (section.name.toLowerCase().startsWith('shaderoverride')) {
      bool allowDuplicateKeywordIsPresent = false;
      for (var line in section.lines) {
        if (line.trim().toLowerCase().startsWith('allow_duplicate_hash')) {
          allowDuplicateKeywordIsPresent = true;
          break;
        }
      }

      if (!allowDuplicateKeywordIsPresent) {
        //insert right before trailing comments/blanks
        section.lines.insert(
          _getLastIndexInSection(section.lines),
          'allow_duplicate_hash = true',
        );
      }
    }
  }

  // if (sections[0].name == "__preamble__") {
  //   // Give nrmm mark
  //   sections[0].lines.insert(
  //     0,
  //     "; \";-;\" are errored conditional lines.\n; \";+;\" are disabled keys.\n; Errored conditional blocks (if/else/elif/endif) are handled correctly (newer syntax may require further testing), including namespaced variables.\n; If certain syntax is only available in newer XXMI versions, make sure to use the latest XXMI.",
  //   );
  // }
  return sections;
}

final List<String> textureOverrideIniKeys = [
  "hash",
  "format",
  "width",
  "height",
  "width_multiply",
  "height_multiply",
  "override_byte_stride",
  "override_vertex_count",
  "uav_byte_stride",
  "iteration",
  "filter_index",
  "expand_region_copy",
  "deny_cpu_read",
  "match_priority",
  "match_type",
  "match_usage",
  "match_bind_flags",
  "match_cpu_access_flags",
  "match_misc_flags",
  "match_byte_width",
  "match_stride",
  "match_mips",
  "match_format",
  "match_width",
  "match_height",
  "match_depth",
  "match_array",
  "match_msaa",
  "match_msaa_quality",
  "match_first_vertex",
  "match_first_index",
  "match_first_instance",
  "match_vertex_count",
  "match_index_count",
  "match_instance_count",
];
final List<String> customShaderIniKeys = [
  "vs",
  "hs",
  "ds",
  "gs",
  "ps",
  "cs",
  "max_executions_per_frame",
  "flags",
  "blend",
  "alpha",
  "mask",
  "blend[0]",
  "blend[1]",
  "blend[2]",
  "blend[3]",
  "blend[4]",
  "blend[5]",
  "blend[6]",
  "blend[7]",
  "alpha[0]",
  "alpha[1]",
  "alpha[2]",
  "alpha[3]",
  "alpha[4]",
  "alpha[5]",
  "alpha[6]",
  "alpha[7]",
  "mask[0]",
  "mask[1]",
  "mask[2]",
  "mask[3]",
  "mask[4]",
  "mask[5]",
  "mask[6]",
  "mask[7]",
  "alpha_to_coverage",
  "sample_mask",
  "blend_factor[0]",
  "blend_factor[1]",
  "blend_factor[2]",
  "blend_factor[3]",
  "blend_state_merge",
  "depth_enable",
  "depth_write_mask",
  "depth_func",
  "stencil_enable",
  "stencil_read_mask",
  "stencil_write_mask",
  "stencil_front",
  "stencil_back",
  "stencil_ref",
  "depth_stencil_state_merge",
  "fill",
  "cull",
  "front",
  "depth_bias",
  "depth_bias_clamp",
  "slope_scaled_depth_bias",
  "depth_clip_enable",
  "scissor_enable",
  "multisample_enable",
  "antialiased_line_enable",
  "rasterizer_state_merge",
  "topology",
  "sampler",
];
final List<String> shaderOverrideIniKeys = [
  "hash",
  "allow_duplicate_hash",
  "depth_filter",
  "partner",
  "model",
  "disable_scissor",
  "filter_index",
];
final List<String> shaderRegexIniKeys = [
  "shader_model",
  "temps",
  "filter_index",
];

/// Called AFTER ini keys REORDERED
/// unused means the section contains no command lines such as "run = ", etc
/// and only contains lines such as "hash = "
void _removeManagerLineWhenUnused(List<IniSection> sections) {
  for (var section in sections) {
    if (_isWhitelistedSection(section.name)) {
      final lines = section.lines;

      List<String> linesAfterIf = [];

      bool foundManagerIfLine = false;
      for (var line in lines) {
        if (line
            .replaceAll(' ', '')
            .replaceAll('(', '')
            .replaceAll(')', '')
            .trim()
            .toLowerCase()
            .startsWith(r"if$\aglg_mm\g")) {
          foundManagerIfLine = true;
        }
        if (foundManagerIfLine == true) {
          linesAfterIf.add(line);
        }
      }

      final filteredLines =
          linesAfterIf.where((rawLine) {
            final line = rawLine.trim().toLowerCase();

            if (line.isEmpty) return false;
            if (line.startsWith(';')) return false;

            if (line.startsWith("if ")) return false;
            if (line.startsWith("elif ")) return false;
            if (line.startsWith("else if ")) return false;
            if (line == "else") return false;
            if (line == "endif") return false;

            return true;
          }).toList();

      if (filteredLines.isEmpty) {
        StackCollection<String> ifLines = StackCollection();
        int? indexOfManagerIfLine;
        int? indexOfManagerEndifLine;

        for (var i = 0; i < lines.length; i++) {
          final trimmedLowerCaseLine = lines[i].trim().toLowerCase();

          final bool isIfLine = trimmedLowerCaseLine.startsWith('if ');

          final bool isEndifLine = trimmedLowerCaseLine == "endif";

          if (isIfLine) {
            ifLines.push(trimmedLowerCaseLine);

            if (lines[i]
                .replaceAll(' ', '')
                .replaceAll('(', '')
                .replaceAll(')', '')
                .trim()
                .toLowerCase()
                .startsWith(r"if$\aglg_mm\g")) {
              indexOfManagerIfLine = i;
            }
          } else if (isEndifLine) {
            final poppedIf = ifLines.pop();

            if (poppedIf != null &&
                poppedIf
                    .replaceAll(' ', '')
                    .replaceAll('(', '')
                    .replaceAll(')', '')
                    .trim()
                    .toLowerCase()
                    .startsWith(r"if$\aglg_mm\g")) {
              indexOfManagerEndifLine = i;
            }
          }
        }

        if (indexOfManagerEndifLine != null) {
          lines.removeAt(indexOfManagerEndifLine);
        }
        if (indexOfManagerIfLine != null) {
          lines.removeAt(indexOfManagerIfLine);
        }
      }
    }
  }
}

void _reorderByIniKeyPriority(List<IniSection> sections) {
  for (var section in sections) {
    List<String> priorityKeys = [];

    if (_isTextureOverrideSection(section.name)) {
      priorityKeys = textureOverrideIniKeys;
    } else if (_isCustomShaderSection(section.name)) {
      priorityKeys = customShaderIniKeys;
    } else if (_isShaderOverrideSection(section.name)) {
      priorityKeys = shaderOverrideIniKeys;
    } else if (_isShaderRegexMainSection(section.name)) {
      priorityKeys = shaderRegexIniKeys;
    } else {
      continue;
    }

    final lowerKeys = priorityKeys.map((k) => k.toLowerCase()).toList();
    final lines = section.lines;

    final prioritized = <String>[];
    final rest = <String>[];
    final pendingComments =
        <String>[]; // comments waiting to see what comes next

    for (final line in lines) {
      final trimmed = line.trimLeft();

      // Buffer comment & blank lines, they follow whatever the next real line does
      if (trimmed.startsWith(';') ||
          (trimmed.isEmpty && pendingComments.isNotEmpty)) {
        pendingComments.add(line);
        continue;
      }

      final lower = trimmed.toLowerCase();
      bool matched = false;

      for (final key in lowerKeys) {
        if (!lower.startsWith(key)) continue;

        final restOfLine = lower.substring(key.length);
        final eqIndex = restOfLine.indexOf('=');
        if (eqIndex == -1) continue;

        if (restOfLine.substring(0, eqIndex).trim().isEmpty) {
          prioritized.addAll(
            pendingComments,
          ); // comments belong with this priority line
          prioritized.add(line);
          matched = true;
          break;
        }
      }

      if (!matched) {
        rest.addAll(
          pendingComments,
        ); // comments belong with this non-priority line
        rest.add(line);
      }

      pendingComments.clear();
    }

    // Any trailing comments at end of section go to rest
    rest.addAll(pendingComments);

    section.lines = [...prioritized, ...rest];
  }
}

String indent(String trimmedText, int currentIndentation) {
  if (currentIndentation <= 0) return trimmedText;
  return ' ' * currentIndentation + trimmedText;
}

void _prettyIndentation(List<IniSection> sections) {
  for (var section in sections) {
    final lines = section.lines;
    int lastIndexForInsertion = _getLastIndexInSection(section.lines);
    final int spacesPerIndent = 4;
    int currentIndentation = 0;

    for (var i = 0; i < lastIndexForInsertion; i++) {
      final trimmed = lines[i].trim();

      if (trimmed == 'endif') {
        currentIndentation = (currentIndentation - spacesPerIndent).clamp(
          0,
          currentIndentation,
        );
      }

      if (trimmed.startsWith("else if ") ||
          trimmed.startsWith("elif ") ||
          trimmed == "else") {
        lines[i] = indent(
          trimmed,
          (currentIndentation - spacesPerIndent).clamp(0, currentIndentation),
        );
      } else {
        lines[i] = indent(trimmed, currentIndentation);
      }

      if (trimmed.startsWith('if ')) {
        currentIndentation += spacesPerIndent;
      }
    }
  }
}

void _checkAndModifySections(
  List<IniSection> sections,
  int modIndex,
  int groupIndex,
  Ref<bool> removedSyntaxError,
  String fileNamespace,
  List<String> namespaceWithManagedVar,
) {
  int maskIndex = (modIndex / bitsPerMask).floor();
  int worth = pow(2, modIndex % 24).toInt();

  for (var section in sections) {
    final name = section.name;
    final lines = section.lines;

    //Whitelisted sections
    if (_isWhitelistedSection(name)) {
      //simply insert manager if line on index 0. Because, at parsing logic, the old manager if line guaranteed to be removed
      lines.insert(
        0,
        'if (\$\\aglg_mm\\g$groupIndex\\m$maskIndex % ${worth * 2}) >= $worth',
      );
      // ($\aglg_mm\gX\mY % <worth * 2>) >= <worth>

      _fixEndifLineAndTrailingFlowControlLine(section, removedSyntaxError);
    }
    //Constants section
    // NOT NEEDED WITH NEW EXPRESSION
    // else if (_isConstantsSection(name) &&
    //     !managedSlotIdVarAdded &&
    //     !namespaceWithManagedVar.contains(fileNamespace)) {
    //   //simply insert $managed_slot_id. Because, at parsing logic, the old $managed_slot_id guaranteed to be removed
    //   lines.insert(0, 'global \$managed_slot_id = $modIndex');
    //   namespaceWithManagedVar.add(fileNamespace);
    //   managedSlotIdVarAdded = true;
    // }
    //Key section
    else if (_isKeySection(name)) {
      //look for condition lines
      final conditionIndexes = <int>[];
      final realValidConditionIndexes = <int>[];

      for (int i = 0; i < lines.length; i++) {
        final normalized = lines[i].trim().toLowerCase().replaceAll(' ', '');
        if (normalized.startsWith('condition=') ||
            normalized.startsWith(';-;condition=')) {
          conditionIndexes.add(i);
          if (!normalized.startsWith(';-;')) {
            realValidConditionIndexes.add(i);
          }
        }
      }

      final managedExpr =
          '(\$\\aglg_mm\\g$groupIndex\\m$maskIndex % ${worth * 2}) >= $worth';
      // ($\aglg_mm\gX\mY % <worth * 2>) >= <worth>

      //if condition line not found, add one
      if (realValidConditionIndexes.isEmpty) {
        lines.insert(0, 'condition = $managedExpr');
      }
      //if condition line is found, append manager expression (previous manager expression should already be removed when parsing section)
      else {
        // append manager expression
        for (final index in conditionIndexes) {
          final conditionLine = lines[index];

          final parts = conditionLine.split('=');
          final lhs = parts.first.trimRight();
          final rhs = parts.length > 1 ? parts.sublist(1).join('=').trim() : '';

          if (_isWrappedInMatchingParens(rhs)) {
            lines[index] = '$lhs = $rhs && $managedExpr';
          } else {
            lines[index] = '$lhs = ($rhs) && $managedExpr';
          }
        }
      }
    }
  }
}

///Make sure no "else-elif-else if" for manager if line, because this still could be treated as valid in ini handler
///Make sure "endif" is on bottom
///Modify based on error report can only remove/mark invalid line
///We still need to make sure that the manager if scope is correct here (endif placed on bottom)
void _fixEndifLineAndTrailingFlowControlLine(
  IniSection section,
  Ref<bool> removedSyntaxError,
) {
  int lastIndexForInsertion = _getLastIndexInSection(section.lines);
  int lastContentIndex = lastIndexForInsertion - 1;
  int? indexOfEndifForManagerIf;

  final lines = section.lines;

  StackCollection<String> ifLines = StackCollection();

  //note: "if " and "else if" lines guaranted to have valid expression, error report already handles it
  //it also guaranted to have valid flow control lines
  //but does not guarantee that manager if line scope is covering from top to bottom (endif placed on bottom)
  //also does not guarantee that manager if line does not contain accidental else-elif-else if, if the mod section was previously managed with old version of this mod manager
  //so we fix that here

  for (var i = 0; i < lines.length; i++) {
    final trimmedLowerCaseLine = lines[i].trim().toLowerCase();

    final bool isIfLine =
        trimmedLowerCaseLine.startsWith('if ') &&
        !trimmedLowerCaseLine
            .replaceAll(' ', '')
            .replaceAll('(', '')
            .replaceAll(')', '')
            .startsWith(r"if$\aglg_mm\g");

    final bool isElseOrElifLine =
        trimmedLowerCaseLine.startsWith('else if ') ||
        trimmedLowerCaseLine.startsWith('elif ') ||
        trimmedLowerCaseLine == "else";

    final bool isEndifLine = trimmedLowerCaseLine == "endif";

    //add if line, that's NOT manager if line to stack
    if (isIfLine) {
      ifLines.push(trimmedLowerCaseLine);
    } else if (isElseOrElifLine) {
      final peekIf = ifLines.peek;

      //if the line is "else" or "elif" but no if line, that means this could be accidental else/elif for manager if line
      //remove/comment it out
      //usually happens if mod was managed with old version
      //newly added mod to this version won't have this, handled by error report
      if (peekIf == null) {
        lines[i] = ";-;${lines[i].trim()}";
        removedSyntaxError.value = true;
      }
    }
    //Remove if line from stack if is endif line, close if
    else if (isEndifLine) {
      final poppedIf = ifLines.pop();

      //if poppedIf is null, that means this endif line is missing if line
      //error report should already handled it, but if there's still any,
      //that means this endif line is for manager if line, because we didn't add manager if line to the stack
      if (poppedIf == null) {
        //that means this endif line for manager if line
        if (i == lastContentIndex) {
          indexOfEndifForManagerIf = i;
        }
        //but make sure it's located in the bottom, if not, comment it out
        else {
          lines[i] = ";-;${lines[i].trim()}";
        }
      }
    }
  }

  //if no endif for manager if found, add it
  if (indexOfEndifForManagerIf == null) {
    //but first make sure to check if lastcontentindex is ";-;endif"
    bool lastContentIndexIsCommentedEndif =
        lines[lastContentIndex].trim().startsWith(";-;") &&
        lines[lastContentIndex].replaceFirst(";-;", '').trim().toLowerCase() ==
            "endif";

    if (lastContentIndexIsCommentedEndif) {
      lines[lastContentIndex] = "endif";
    } else {
      lines.insert(lastIndexForInsertion, "endif");
    }
  }
}

//all sections that could run command line, such as TextureOverride, ShaderOverride, etc
//except explicit command list section, that won't run without being called first with "run = ", such as CommandList.. CustomShader..
bool _isWhitelistedSection(String sectionName) {
  final lower = sectionName.toLowerCase();

  const exact = {
    'present',
    'clearrendertargetview',
    'cleardepthstencilview',
    'clearunorderedaccessviewuint',
    'clearunorderedaccessviewfloat',
  };

  if (exact.contains(lower)) {
    return true;
  }

  const prefixes = ['shaderoverride', 'textureoverride'];

  for (final p in prefixes) {
    if (lower.startsWith(p)) {
      return true;
    }
  }

  if (lower.startsWith('shaderregex') && !lower.contains('.')) {
    return true;
  }

  return false;
}

bool _isKeySection(String sectionName) {
  final lowerSectionName = sectionName.toLowerCase();
  return lowerSectionName.startsWith("key");
}

bool _isConstantsSection(String sectionName) {
  final lowerSectionName = sectionName.toLowerCase();
  return lowerSectionName == "constants";
}

//Sections that have special keys that's ignored by Command List Parsing
//////////////
bool _isTextureOverrideSection(String sectionName) {
  final lowerSectionName = sectionName.toLowerCase();
  return lowerSectionName.startsWith("textureoverride");
}

bool _isCustomShaderSection(String sectionName) {
  final lowerSectionName = sectionName.toLowerCase();
  return lowerSectionName.startsWith("customshader");
}

bool _isShaderOverrideSection(String sectionName) {
  final lowerSectionName = sectionName.toLowerCase();
  return lowerSectionName.startsWith("shaderoverride");
}

bool _isShaderRegexMainSection(String sectionName) {
  final lowerSectionName = sectionName.toLowerCase();
  return lowerSectionName.startsWith('shaderregex') &&
      !lowerSectionName.contains('.');
}
//////////////

String _getLiteralIni(List<IniSection> sections) {
  final StringBuffer result = StringBuffer();

  for (var section in sections) {
    if (section.name != '__preamble__') {
      result.writeln('[${section.name}]');
    }

    bool needsSeparator = false;

    for (var line in section.lines) {
      result.writeln(line);

      final trimmed = line.trim();

      // Decide whether this line should force a separator after the section
      if (trimmed.isEmpty) {
        needsSeparator = false;
      } else if (trimmed.startsWith(';') && !trimmed.startsWith(';-;')) {
        needsSeparator = false; // pure comment
      } else {
        needsSeparator = true; // real content
      }
    }

    if (needsSeparator) {
      // Blank line between sections only if last line is real content
      result.writeln();
    }
  }

  return result.toString();
}

Future<List<String>> _findIniFilesRecursive(String mainFolder) async {
  Directory directory;
  if (Platform.isWindows) {
    directory = Directory(r"\\?\" + mainFolder.replaceFirst(r"\\?\", ''));
  } else {
    directory = Directory(mainFolder);
  }

  if (!await directory.exists()) return [];

  return await directory
      .list(recursive: true)
      .where((file) => file is File && file.path.endsWith('.ini'))
      .where((file) => p.basename(file.path).toLowerCase() != "desktop.ini")
      .map(
        (file) =>
            Platform.isWindows
                ? file.path.replaceFirst(r"\\?\", '')
                : file.path,
      )
      .toList();
}

Future<List<String>> findIniFilesRecursiveExcludeDisabled(
  String mainFolderPath,
) async {
  Directory directory;
  if (Platform.isWindows) {
    directory = Directory(r"\\?\" + mainFolderPath.replaceFirst(r"\\?\", ''));
  } else {
    directory = Directory(mainFolderPath);
  }

  if (!await directory.exists()) return [];

  bool containsDisabledSegment(String path) {
    for (final part in p.split(path)) {
      if (part.toLowerCase().startsWith('disabled')) {
        return true;
      }
    }
    return false;
  }

  return directory
      .list(recursive: true)
      .where((entity) => entity is File)
      .map(
        (entity) =>
            Platform.isWindows
                ? entity.path.replaceFirst(r"\\?\", '')
                : entity.path,
      )
      .where((path) => path.toLowerCase().endsWith('.ini'))
      .where((path) => p.basename(path).toLowerCase() != 'desktop.ini')
      .where(
        (path) =>
            !containsDisabledSegment(p.relative(path, from: mainFolderPath)),
      )
      .toList();
}

String getCurrentModsPath(TargetGame targetGame) {
  switch (targetGame) {
    case TargetGame.Wuthering_Waves:
      return SharedPrefUtils().getWuwaModsPath();
    case TargetGame.Genshin_Impact:
      return SharedPrefUtils().getGenshinModsPath();
    case TargetGame.Honkai_Star_Rail:
      return SharedPrefUtils().getHsrModsPath();
    case TargetGame.Zenless_Zone_Zero:
      return SharedPrefUtils().getZzzModsPath();
    case TargetGame.Arknights_Endfield:
      return SharedPrefUtils().getEndfieldModsPath();
    default:
      return '';
  }
}

Future<void> openFileExplorerToSpecifiedPath(String path) async {
  if (!await Directory(path).exists()) return;

  if (Platform.isWindows) {
    await Process.run('explorer', [path]);
  } else if (Platform.isLinux) {
    await _openFolderOnLinux(path);
  }
}

Future<void> _openFolderOnLinux(String path) async {
  final cleanEnvironment = _removeAppImageParts(Platform.environment);

  // Try each opener until one works.
  final openers = [
    ['xdg-open', path],
    ['gio', 'open', path],
  ];

  for (final opener in openers) {
    try {
      final result = await Process.run(
        opener.first,
        opener.sublist(1),
        environment: cleanEnvironment,
        includeParentEnvironment: false,
      );
      if (result.exitCode == 0) return;
      print('${opener.first} failed (${result.exitCode}): ${result.stderr}');
    } catch (error) {
      print('${opener.first} could not start: $error');
    }
  }
}

/// Removes everything that points inside the AppImage from ALL variables.
Map<String, String> _removeAppImageParts(Map<String, String> original) {
  final appDir = original['APPDIR'];
  final cleaned = <String, String>{};

  for (final entry in original.entries) {
    // Not running as AppImage: keep everything.
    if (appDir == null) {
      cleaned[entry.key] = entry.value;
      continue;
    }

    // Drop AppImage's own variables.
    if (entry.key == 'APPDIR' ||
        entry.key == 'APPIMAGE' ||
        entry.key == 'ARGV0') {
      continue;
    }

    // Keep only the parts that are NOT inside the AppImage.
    final keptParts =
        entry.value
            .split(':')
            .where((part) => !part.startsWith(appDir))
            .toList();

    if (keptParts.isNotEmpty) {
      cleaned[entry.key] = keptParts.join(':');
    }
  }

  return cleaned;
}

Future<bool> completeDisableMod(String modPath) async {
  if (p.basename(modPath).toLowerCase().startsWith('disabled')) {
    return false;
  }
  try {
    String renamedPath = p.join(
      p.dirname(modPath),
      'DISABLED${p.basename(modPath)}',
    );
    await Directory(modPath).rename(renamedPath);
    return true;
  } catch (_) {
    return false;
  }
}

Future<bool> enableMod(String modPath) async {
  try {
    String renamedPath = p.join(
      p.dirname(modPath),
      p
          .basename(modPath)
          .replaceFirst(RegExp(r'^DISABLED', caseSensitive: false), ''),
    );
    await Directory(modPath).rename(renamedPath);
    return true;
  } catch (_) {
    return false;
  }
}

class Ref<T> {
  T value;
  Ref(this.value);
}

Future<void> unwrapSingleFolderNesting(String path) async {
  final dir = Directory(path);

  try {
    while (true) {
      final entries = await dir.list().toList();

      // Exclude specific filenames
      final relevant =
          entries.where((e) {
            final basename = p.basename(e.path).toLowerCase();
            const excluded = {
              'modname',
              'modforced',
              'modsyntaxerrorremoved',
              'modunoptimized',
              'modnamespaced',
              'modlink',
              'fav',
              '.nahidamd',
            };
            return !excluded.contains(basename) &&
                !ConstantVar.modIconFilenames.contains(basename) &&
                !basename.startsWith('jasm_') &&
                !basename.startsWith('.jasm') &&
                !basename.startsWith('.imm') &&
                !basename.endsWith('.txt') &&
                !basename.endsWith('.json');
          }).toList();

      // Stop if more than 1 relevant entry, or it's empty
      if (relevant.length != 1) break;

      // Stop if the single relevant entry is a file (any type except Directory)
      final single = relevant.first;
      final isDir = await FileSystemEntity.isDirectory(single.path);
      if (!isDir) break;

      final singleSubDir = Directory(single.path);

      // Move contents of singleSubDir up to dir
      final children = await singleSubDir.list().toList();

      for (final entity in children) {
        final target = p.join(dir.path, p.basename(entity.path));
        if (entity is File) {
          await entity.rename(target); //auto overwritten
        } else if (entity is Directory) {
          // cannot overwrite folder, rename to non existing folder name
          await entity.rename(await getSafeTarget(target));
        }
      }

      // Remove the now-empty wrapper folder
      await singleSubDir.delete();
    }
  } catch (_) {}
}

Future<String> getSafeTarget(String target) async {
  if (!await Directory(target).exists()) return target;

  int i = 1;
  while (true) {
    final candidate = "${target}_$i";
    if (!await Directory(candidate).exists()) return candidate;
    i++;
  }
}
