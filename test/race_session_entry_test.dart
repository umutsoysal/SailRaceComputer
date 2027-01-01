import 'package:flutter_test/flutter_test.dart';
import 'package:sail_race_computer/services/race_session_store.dart';

void main() {
  group('RaceSessionEntry.subtitle', () {
    // Store UTC timestamps while fixing the displayed time in any local zone.
    final start = DateTime(2026, 7, 2, 9, 5).toUtc();

    RaceSessionEntry entryFor(
      Duration duration, {
      bool completed = true,
      int pointCount = 2,
    }) {
      return RaceSessionEntry(
        id: 'race:1',
        fileName: 'series.gpx',
        gpx: '',
        record: RaceSessionRecord(
          courseName: 'Summer Series',
          startedAt: start,
          finishedAt: start.add(duration),
          totalMarks: 3,
          finalMarkIndex: completed ? 2 : 0,
          completedCourse: completed,
          track: List.generate(
            pointCount,
            (i) => RaceTrackPoint(
              recordedAt: start.add(Duration(seconds: i)),
              latitude: 41.88,
              longitude: -87.62,
              accuracyM: 5,
              speedMs: 2,
              headingDeg: 45,
              altitudeM: 180,
            ),
          ),
        ),
      );
    }

    test('shows local start time and seconds just under an hour', () {
      final entry = entryFor(const Duration(minutes: 59, seconds: 59));

      expect(entry.subtitle, '07/02/2026 09:05 · 59m 59s · 2 pts · finished');
    });

    test('switches to hours and minutes at exactly one hour', () {
      final entry = entryFor(const Duration(hours: 1));

      expect(entry.subtitle, '07/02/2026 09:05 · 1h 0m · 2 pts · finished');
    });

    test('drops partial minutes and labels an early save', () {
      final entry = entryFor(
        const Duration(hours: 2, minutes: 7, seconds: 59),
        completed: false,
        pointCount: 4,
      );

      expect(entry.subtitle, '07/02/2026 09:05 · 2h 7m · 4 pts · saved early');
    });

    test('handles a recording stopped before the first GPS fix', () {
      final entry = entryFor(Duration.zero, completed: false, pointCount: 0);

      expect(entry.subtitle, '07/02/2026 09:05 · 0m 0s · 0 pts · saved early');
    });
  });
}
