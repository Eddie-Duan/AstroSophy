import 'dart:math' as math;

import 'package:astrosophy/live_sky.dart';
import 'package:astrosophy/pointing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ENU ↔ 赤道坐标', () {
    test('赤道 → ENU → 赤道 往返不变', () {
      const latitude = 40.0;
      const lst = 123.0;
      for (final (ra, dec) in const [
        (0.0, 0.0),
        (210.0, 35.0),
        (331.02, 51.53),
        (45.0, -20.0),
        (300.0, 80.0),
      ]) {
        final enu = equatorialToEnu(
          raDegrees: ra,
          decDegrees: dec,
          latitudeDegrees: latitude,
          localSiderealDegrees: lst,
        );
        final back = enuToEquatorial(
          enu: enu,
          latitudeDegrees: latitude,
          localSiderealDegrees: lst,
        );
        expect(back.raDegrees, closeTo(ra, 1e-6), reason: 'RA 往返');
        expect(back.decDegrees, closeTo(dec, 1e-6), reason: 'Dec 往返');
      }
    });
  });

  group('拍摄指向先验', () {
    const latitude = 40.0;
    const lst = 123.0;
    const centreRa = 210.0;
    const centreDec = 35.0;

    /// 构造一个「光轴指向 (ra, dec)、画面向上相对天球北转 [rollDegrees]」的姿态。
    LiveCameraBasis basisPointingAt({
      double ra = centreRa,
      double dec = centreDec,
      double rollDegrees = 0,
    }) {
      final forward = equatorialToEnu(
        raDegrees: ra,
        decDegrees: dec,
        latitudeDegrees: latitude,
        localSiderealDegrees: lst,
      ).normalized();
      final pole = LiveVec3(0, math.cos(latitude * math.pi / 180),
              math.sin(latitude * math.pi / 180))
          .normalized();
      final north = (pole - forward * pole.dot(forward)).normalized();
      final east = forward.cross(north).normalized();
      final roll = rollDegrees * math.pi / 180;
      final up = (north * math.cos(roll) + east * math.sin(roll)).normalized();
      final right = forward.cross(up).normalized();
      return LiveCameraBasis(forward: forward, up: up, right: right);
    }

    test('中心方向与滚转能还原', () {
      for (final roll in const [-30.0, 0.0, 45.0, 90.0, 135.0]) {
        final prior = priorFromLiveCamera(
          basis: basisPointingAt(rollDegrees: roll),
          latitudeDegrees: latitude,
          localSiderealDegrees: lst,
          centerRadiusDegrees: 4,
        );
        expect(prior, isNotNull);
        expect(prior!.centerRa, closeTo(centreRa, 1e-6));
        expect(prior.centerDec, closeTo(centreDec, 1e-6));
        final rollRadians = roll * math.pi / 180;
        // 把 ±π 的环绕算进来
        var difference = prior.rollRadians! - rollRadians;
        while (difference > math.pi) {
          difference -= 2 * math.pi;
        }
        while (difference < -math.pi) {
          difference += 2 * math.pi;
        }
        expect(difference.abs(), lessThan(1e-6), reason: '滚转 $roll°');
        expect(prior.fieldOfViewDegrees, isNull, reason: '没给画幅就不猜视场');
      }
    });

    test('给水平视场和画幅时换算成对角线视场', () {
      final prior = priorFromLiveCamera(
        basis: basisPointingAt(),
        latitudeDegrees: latitude,
        localSiderealDegrees: lst,
        horizontalFovDegrees: 60,
        imageWidth: 1200,
        imageHeight: 900,
        fovTolerance: 0.12,
      );
      expect(prior, isNotNull);
      // 2*atan(sqrt(1+0.75²)*tan30°) = 71.6°
      expect(prior!.fieldOfViewDegrees, closeTo(71.6, 0.2));
      expect(prior.fieldOfViewTolerance, 0.12);
    });
  });
}
