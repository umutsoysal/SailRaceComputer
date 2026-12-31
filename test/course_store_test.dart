import 'package:flutter_test/flutter_test.dart';
import 'package:sail_race_computer/services/course_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prefsKey = 'sail_race_course_v1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CourseStore.load', () {
    test('restores the saved course in rounding order', () async {
      SharedPreferences.setMockInitialValues({
        _prefsKey: '''
          {
            "name": "Wednesday Race",
            "buoys": [
              {
                "name": "Start",
                "position": {"lat": 41.85, "lng": -87.55},
                "roundingRadiusM": 12.5
              },
              {
                "name": "Finish",
                "position": {"lat": 41.87, "lng": -87.56}
              }
            ]
          }
        ''',
      });

      final course = (await CourseStore().load())!;

      expect(course.name, 'Wednesday Race');
      expect(course.buoys.map((buoy) => buoy.name), ['Start', 'Finish']);
      expect(course.buoys.first.position.lat, 41.85);
      expect(course.buoys.first.position.lng, -87.55);
      expect(course.buoys.first.roundingRadiusM, 12.5);
      expect(course.buoys.last.roundingRadiusM, 25);
    });

    test('returns null when no course has been saved', () async {
      SharedPreferences.setMockInitialValues({});

      expect(await CourseStore().load(), isNull);
    });

    test('returns null for an empty preference', () async {
      SharedPreferences.setMockInitialValues({_prefsKey: ''});

      expect(await CourseStore().load(), isNull);
    });

    test('returns null for truncated JSON', () async {
      SharedPreferences.setMockInitialValues({_prefsKey: '{"name":'});

      expect(await CourseStore().load(), isNull);
    });

    test('returns null when a buoy is missing its position', () async {
      SharedPreferences.setMockInitialValues({
        _prefsKey: '{"name":"Wednesday Race","buoys":[{"name":"Start"}]}',
      });

      expect(await CourseStore().load(), isNull);
    });
  });
}
