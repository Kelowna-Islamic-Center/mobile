import "package:timezone/data/latest.dart" as tz_data;
import "package:timezone/timezone.dart" as tz;

class KelownaTimezone {
  static const String id = "America/Vancouver";
  static const Set<String> britishColumbiaAndYukonIds = <String>{
    "America/Vancouver",
    "America/Dawson_Creek",
    "America/Fort_Nelson",
    "America/Creston",
    "America/Whitehorse",
    "America/Pacific",
    "Canada/Pacific",
    "Canada/Yukon",
  };

  static const int _permanentOffsetMilliseconds = -7 * 60 * 60 * 1000;
  // The bundled tzdb predates BC's final switch to permanent UTC-7.
  static final int _permanentOffsetStart =
      DateTime.utc(2026, DateTime.march, 8, 10).millisecondsSinceEpoch;

  static tz.Location? _location;

  static tz.Location get location {
    if (_location != null) {
      return _location!;
    }

    tz_data.initializeTimeZones();
    tz.Location vancouver = tz.getLocation(id);
    tz.TZDateTime januaryAfterChange = tz.TZDateTime(vancouver, 2027, 1, 1);

    _location =
        januaryAfterChange.timeZone.offset == _permanentOffsetMilliseconds
            ? vancouver
            : _applyPermanentOffset(vancouver);
    return _location!;
  }

  static tz.TZDateTime now() => tz.TZDateTime.now(location);

  static bool isBritishColumbiaOrYukon(String timezoneId) =>
      britishColumbiaAndYukonIds.contains(timezoneId);

  static tz.Location _applyPermanentOffset(tz.Location location) {
    List<int> transitions = <int>[];
    List<int> transitionZones = <int>[];
    for (int i = 0; i < location.transitionAt.length; i++) {
      if (location.transitionAt[i] < _permanentOffsetStart) {
        transitions.add(location.transitionAt[i]);
        transitionZones.add(location.transitionZone[i]);
      }
    }

    List<tz.TimeZone> zones = List<tz.TimeZone>.of(location.zones)
      ..add(const tz.TimeZone(
        _permanentOffsetMilliseconds,
        isDst: false,
        abbreviation: "MST",
      ));
    transitions.add(_permanentOffsetStart);
    transitionZones.add(zones.length - 1);

    return tz.Location(location.name, transitions, transitionZones, zones);
  }
}
