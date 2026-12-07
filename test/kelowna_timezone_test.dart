import "package:flutter_test/flutter_test.dart";
import "package:kelowna_islamic_center/services/kelowna_timezone.dart";
import "package:timezone/timezone.dart" as tz;

void main() {
  test("Vancouver keeps standard offset after the BC permanent-time change",
      () {
    var location = KelownaTimezone.location;

    expect(
      location.timeZone(DateTime.utc(2026, 1, 1).millisecondsSinceEpoch).offset,
      -8 * 60 * 60 * 1000,
    );
    expect(
      location
          .timeZone(DateTime.utc(2026, 3, 8, 10).millisecondsSinceEpoch)
          .offset,
      -7 * 60 * 60 * 1000,
    );
    expect(
      location
          .timeZone(DateTime.utc(2026, 12, 1).millisecondsSinceEpoch)
          .offset,
      -7 * 60 * 60 * 1000,
    );
    expect(
      location.timeZone(DateTime.utc(2027, 1, 1).millisecondsSinceEpoch).offset,
      -7 * 60 * 60 * 1000,
    );
    expect(
      tz
          .getLocation("America/Los_Angeles")
          .timeZone(DateTime.utc(2026, 12, 1).millisecondsSinceEpoch)
          .offset,
      -8 * 60 * 60 * 1000,
    );
  });

  test("accepts BC and Yukon timezone identifiers only", () {
    expect(
      KelownaTimezone.isBritishColumbiaOrYukon("America/Whitehorse"),
      isTrue,
    );
    expect(
      KelownaTimezone.isBritishColumbiaOrYukon("America/Creston"),
      isTrue,
    );
    expect(KelownaTimezone.isBritishColumbiaOrYukon("America/Los_Angeles"),
        isFalse);
    expect(
        KelownaTimezone.isBritishColumbiaOrYukon("America/Edmonton"), isFalse);
  });
}
