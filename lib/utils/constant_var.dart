import 'package:easy_localization/easy_localization.dart';

class ConstantVar {
  static const int explorerViewImageCacheWidth = 192;
  static const int groupImageCacheWidth = 192;
  static const int modImageCacheWidth = 320;
  static const int minWindowWidth = 445;
  static const int minWindowHeight = 713;
  static const String thisProcessName = "No_Reload_Mod_Manager.exe";
  static const String managedBackupExtension = "ini_managed_backup";
  static const String managedFolderName = "_MANAGED_";
  static const String managedRemovedFolderName = "DISABLED_MANAGED_REMOVED";
  static const String noneSlotIconFileName = "icon_none.png";
  static const List<String> modIconFilenames = [
    "icon.png",
    "preview.png",
    "预览.png",
    ".jasm_cover.png",
    "cover.png",
    "preview.jpg",
    "预览.jpg",
    ".jasm_cover.jpg",
    "cover.jpg",
    "preview.jpeg",
    "预览.jpeg",
    ".jasm_cover.jpeg",
    "cover.jpeg",
    "preview.webp",
    "预览.webp",
    ".jasm_cover.webp",
    "cover.webp",
  ];
  static const String oldManagedFolderName =
      "V1_3_x_MANAGED-DO_NOT_EDIT_COPY_MOVE_CUT";
  static const String anotherOldManagedFolderName =
      "MANAGED-DO_NOT_EDIT_COPY_MOVE_CUT";
  static const String nrmmKeypressFileName = 'nrmm_keypress.txt';
  static const String nrmmIncluderFileName = 'nrmm_include.ini';
  static const String managerGroupFileName = 'manager_group.ini';
  static String defaultErrorInfo = "defaultErrorInfo".tr();
  static const String urlSupportIcon =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/icon_support.png";
  static const String urlSupportIconOnHover =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/icon_support_onhover.png";
  static const String urlTutorialIcon =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/icon_tutorial.png";
  static const String urlTutorialIconOnHover =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/icon_tutorial_onhover.png";
  static const String urlContactIcon =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/icon_contact.png";
  static const String urlContactIconOnHover =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/icon_contact_onhover.png";
  static const String urlToGetSupportLink =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/link_support.txt";
  static const String urlToGetTutorialLink =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/link_tutorial.txt";
  static const String urlToGetContactLink =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/link_contact.txt";
  static const String urlMessageWuwa =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/message_wuwa.txt";
  static const String urlMessageGenshin =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/message_genshin.txt";
  static const String urlMessageHsr =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/message_hsr.txt";
  static const String urlMessageZzz =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/message_zzz.txt";
  static const String urlMessageEndfield =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/message_endfield.txt";

  static const String urlJsonAutoIconWuwa =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/auto_icon/wuwa/_icon.json";
  static const String urlJsonAutoIconGenshin =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/auto_icon/genshin/_icon.json";
  static const String urlJsonAutoIconHsr =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/auto_icon/hsr/_icon.json";
  static const String urlJsonAutoIconZzz =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/auto_icon/zzz/_icon.json";
  static const String urlJsonAutoIconEndfield =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/auto_icon/endfield/_icon.json";

  static const String urlAutoIconInfo =
      "https://github.com/Aglglg/No-Reload-Mod-Manager/tree/main/assets/cloud_data/auto_icon";

  static const String urlJsonUpdatedKnownModdingLib =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/assets/cloud_data/common_modding_lib/common_modding_lib.json";

  static const String urlValidKeysExample =
      "https://learn.microsoft.com/en-us/windows/win32/inputdev/virtual-key-codes";

  static const String urlAppcastAppUpdate =
      "https://raw.githubusercontent.com/Aglglg/No-Reload-Mod-Manager/refs/heads/main/appcast.xml";

  static const String urlNrmmReleases =
      'https://github.com/Aglglg/No-Reload-Mod-Manager/releases';

  //LOWER CASED
  //namespace <> display name
  static final Map<String, String> knownModdingLibraries = {
    "rabbitfx": "RabbitFx",

    "gimiv8": "GIMIv8",
    "gimi": "GIMI",
    "global\\healthbar": "GIMI HealthBar Library",
    "global\\offset": "GIMI Offset Library",
    "global\\orfix": "ORFix",
    "global\\region": "GIMI Region Library",
    "global\\tracking": "GIMI Tracking Library",
    "texfx": "TexFx",

    "srmi": "SRMI",
    "srmiv1": "SRMIv1",

    "wwmiv1": "WWMIv1",

    "zzmiv1": "ZZMIv1",
    "zzmi": "ZZMI",
    "slotfix": "SlotFix",
    "healthbar": "HealthBar",

    "efmiv1": "EFMIv1",
  };
}

enum TargetGame {
  none,
  // ignore: constant_identifier_names
  Wuthering_Waves,
  // ignore: constant_identifier_names
  Genshin_Impact,
  // ignore: constant_identifier_names
  Honkai_Star_Rail,
  // ignore: constant_identifier_names
  Zenless_Zone_Zero,
  // ignore: constant_identifier_names
  Arknights_Endfield,
}

enum HotkeyKeyboard {
  altW('Alt+W'),
  altS('Alt+S'),
  altA('Alt+A'),
  altD('Alt+D');

  const HotkeyKeyboard(this.label);
  final String label;
}

enum HotkeyGamepad {
  none('None'),
  lsB('LeftStick+B'),
  lsA('LeftStick+A'),
  lsRb('LeftStick+RB'),
  selectStart('Select+Start'),
  lsRs('LeftStick+RightStick');

  const HotkeyGamepad(this.label);
  final String label;
}
