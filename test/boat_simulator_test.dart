import 'package:flutter_test/flutter_test.dart';

import 'package:sail_race_computer/dev/boat_simulator.dart';
import 'package:sail_race_computer/utils/geo.dart';

void main() {
  group('BoatSimulator.setHeading', () {
    late BoatSimulator boat;

    setUp(() {
      boat = BoatSimulator(startPosition: const LatLng(0, 0), headingDeg: 90);
      addTearDown(boat.dispose);
    });

    test('preserves fractional headings within a turn', () {
      boat.setHeading(112.5);

      expect(boat.headingDeg, 112.5);
    });

    test('wraps to north at exactly 360 degrees', () {
      boat.setHeading(360);

      expect(boat.headingDeg, 0);
    });

    test('wraps a one-degree turn west of north to 359 degrees', () {
      boat.setHeading(-1);

      expect(boat.headingDeg, 359);
    });

    test('listeners see normalized headings after multiple turns', () {
      final observed = <double>[];
      boat.addListener(() => observed.add(boat.headingDeg));

      boat.setHeading(720 + 22.5);
      boat.setHeading(-720 - 22.5);

      expect(observed, [22.5, 337.5]);
    });
  });
}
