import "dart:ui";

import "package:kelowna_islamic_center/l10n/app_localizations.dart";
import "package:shared_preferences/shared_preferences.dart";

class PrayerItem {
  final String startTime;
  final String iqamahTime;
  final String id;
  String? name;

  PrayerItem({required this.id, required this.startTime, required this.iqamahTime, this.name});

  static Future<List<PrayerItem>> listFromFetchedJson(List<dynamic> json) async {
    AppLocalizations appLocalizations = await _loadLocalizations();
    List<PrayerItem> parsedList = [];

    for (int i = 0; i < json.length; i++) {
      dynamic item = json[i];

      parsedList.add(PrayerItem(
          id: item["id"],
          name: _getLocalizedName(appLocalizations, item["id"]),
          startTime: item["start"],
          iqamahTime: item["iqamah"]));
    }

    return parsedList;
  }

  static List<String> toJsonStringFromList(List<PrayerItem> list) {
    List<String> jsonList = [];

    for (int i = 0; i < list.length; i++) {
      jsonList.add('{"id":"${list[i].id}", "start":"${list[i].startTime}", "iqamah":"${list[i].iqamahTime}"}');
    }
    return jsonList;
  }

  // The language chosen in the app or that of the phone, English if it's not supported
  static Future<AppLocalizations> _loadLocalizations() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    Locale locale = Locale(prefs.getString("locale") ?? PlatformDispatcher.instance.locale.languageCode);
    return AppLocalizations.delegate.load(
        AppLocalizations.delegate.isSupported(locale) ? locale : const Locale("en"));
  }

  static String _getLocalizedName(AppLocalizations appLocalizations, String id) {
    switch (id.toLowerCase()) {
      case "fajr":
        return appLocalizations.fajr;
      case "shurooq":
        return appLocalizations.shurooq;
      case "duhr":
        return appLocalizations.duhr;
      case "asr":
        return appLocalizations.asr;
      case "maghrib":
        return appLocalizations.maghrib;
      case "isha":
        return appLocalizations.isha;
      case "jumuah":
        return appLocalizations.jumuah;
      default:
        return appLocalizations.unknownPrayer;
    }
  }
}
