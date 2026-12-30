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

  // The time at the server of the prayer times for a time in Kelowna. The server doesn't know yet that Kelowna stays on UTC-7. It still
  // changes to UTC-8 in winter, like Los Angeles, so its day starts at 1:00 AM in Kelowna then.
  static tz.TZDateTime serverTime(DateTime time) => tz.TZDateTime.from(
      tz.TZDateTime(location, time.year, time.month, time.day, time.hour, time.minute, time.second),
      tz.getLocation("America/Los_Angeles"));

  // Whether prayer times that were loaded at one time have to be loaded again, because it's a new day in Kelowna or for the server
  static bool isNewDay(DateTime last, DateTime now) =>
      !_isSameDay(last, now) || !_isSameDay(serverTime(last), serverTime(now));

  // The first minute of the server's day. The times are cached for the whole day, so nothing is requested until its clock is there as well.
  static bool isServerMidnight(DateTime time) {
    DateTime server = serverTime(time);
    return server.hour == 0 && server.minute == 0;
  }

  static bool _isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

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
