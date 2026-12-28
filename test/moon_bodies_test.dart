import 'dart:math' as math;
import 'dart:typed_data';

import 'package:astrosophy/analysis.dart';
import 'package:astrosophy/moon.dart';
import 'package:astrosophy/moon_bodies.dart';
import 'package:astrosophy/moon_disc.dart';
import 'package:astrosophy/report.dart';
import 'package:astrosophy/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// 2026-12-27 23:32 北京时间（UTC+8），用户拍的月亮和木星。
final DateTime _moment = DateTime.utc(2026, 12, 27, 15, 32);

SkyAnalysis _analysis({
  MoonDisc? moonDisc,
  List<MovingBodySuspicion> moonBodies = const [],
}) =>
    SkyAnalysis(
      width: 675,
      height: 1200,
      stars: const [],
      quality: '良好',
      background: 0.0,
      noise: 0.0,
      backgroundIndex: 0,
      saturatedFraction: 0,
      diagnostics: const [],
      preview: Uint8List(0),
      processedPreview: Uint8List(0),
      fwhm: 3.0,
      nonStarFraction: 0,
      maskRegions: const [],
      isLikelyStarfield: false,
      starfieldConfidence: 0,
      brightFlatFraction: 0,
      moonDisc: moonDisc,
      moonBodies: moonBodies,
    );

const _disc = MoonDisc(
  centerX: 555.5235,
  centerY: 613.7829,
  radiusPixels: 78.9567,
  litPixels: 16700,
  frameArea: 675 * 1200,
  litOffsetX: -0.0425,
  litOffsetY: 0.0486,
  // 亮面形状短轴指向画面上方偏左（方向约 105.7°）。
  litAxisX: -0.2706,
  litAxisY: 0.9627,
);

const _jupiterSpot = MoonSpot(
  x: 101.0,
  y: 390.5,
  peak: 160,
  flux: 500,
  area: 20,
);

void main() {
  group('月面定角尺度的月历', () {
    test('站心修正把月亮往地平方向拉，距离更近、视半径更大', () {
      final geo = moonEphemerisAt(_moment);
      final topo = moonEphemerisAt(
        _moment,
        observerLatitudeDegrees: 40,
        observerLongitudeDegrees: 116,
      );
      expect(geo.topocentric, isFalse);
      expect(topo.topocentric, isTrue);
      // 与独立脚本（Meeus 47.A/B 主表 + 站心视差）对齐。
      expect(geo.raDegrees, closeTo(147.7449, 0.002));
      expect(geo.decDegrees, closeTo(12.5950, 0.002));
      expect(topo.raDegrees, closeTo(148.4444, 0.002));
      expect(topo.decDegrees, closeTo(12.0405, 0.002));
      expect(topo.distanceKm, closeTo(363368, 80));
      expect(topo.angularRadiusDegrees, closeTo(0.2740, 0.0005));
      expect((topo.raDegrees - geo.raDegrees).abs(), greaterThan(0.5));
      expect((topo.decDegrees - geo.decDegrees).abs(), greaterThan(0.4));
    });
  });

  group('月面照片核对行星', () {
    test('有位置时用站心月位置，月盘外亮点认出木星', () {
      final bodies = matchMoonBodies(
        disc: _disc,
        spots: const [_jupiterSpot],
        moment: _moment,
        observerLatitudeDegrees: 40,
        observerLongitudeDegrees: 116,
      );
      expect(bodies, hasLength(1));
      final jupiter = bodies.single;
      expect(jupiter.name, '木星');
      expect(jupiter.moonScene, isTrue);
      expect(jupiter.detected, isTrue);
      expect(jupiter.x, closeTo(101.0, 0.5));
      expect(jupiter.y, closeTo(390.5, 0.5));
      // 真实照片的残差约 12′（744″），量级对得上就行。
      expect(jupiter.separationArcsec, lessThan(900));
      expect(jupiter.separationArcsec, greaterThan(300));
    });

    test('没有位置时退回地心月位置，仍然能认但误差更大', () {
      final bodies = matchMoonBodies(
        disc: _disc,
        spots: const [_jupiterSpot],
        moment: _moment,
      );
      expect(bodies.map((b) => b.name), contains('木星'));
      final jupiter = bodies.firstWhere((b) => b.name == '木星');
      expect(jupiter.moonScene, isTrue);
      expect(jupiter.separationArcsec, greaterThan(2500));
    });

    test('满月亮面偏移接近于零，不给方位', () {
      const full = MoonDisc(
        centerX: 555,
        centerY: 614,
        radiusPixels: 79,
        litPixels: 19500,
        frameArea: 675 * 1200,
        litOffsetX: 0.005,
        litOffsetY: -0.004,
        litAxisX: 1,
        litAxisY: 0,
      );
      final bodies = matchMoonBodies(
        disc: full,
        spots: const [_jupiterSpot],
        moment: _moment,
        observerLatitudeDegrees: 40,
        observerLongitudeDegrees: 116,
      );
      expect(bodies, isEmpty);
    });

    test('旧存档没有亮面轴字段时退回质心方向', () {
      const legacy = MoonDisc(
        centerX: 555.5235,
        centerY: 613.7829,
        radiusPixels: 78.9567,
        litPixels: 16700,
        frameArea: 675 * 1200,
        litOffsetX: -0.0425,
        litOffsetY: 0.0486,
      );
      final bodies = matchMoonBodies(
        disc: legacy,
        spots: const [_jupiterSpot],
        moment: _moment,
        observerLatitudeDegrees: 40,
        observerLongitudeDegrees: 116,
      );
      // 质心方向会偏二十度，顶心 15° 容差下不认——这正是要加亮面轴的原因；
      // 只要求它不崩、不把别的行星认出来。
      expect(bodies, isEmpty);
    });

    test('亮面轴判定太阳方向比质心稳', () {
      // 合成一张亮面占比约八成的月盘，太阳方向 25°（图像坐标）。
      const size = 300;
      const cx = 150.5;
      const cy = 150.5;
      const radius = 60.0;
      final gray = Uint8List(size * size);
      final angle = 25 * math.pi / 180;
      final ux = math.cos(angle);
      final uy = math.sin(angle);
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          final dx = x - cx;
          final dy = y - cy;
          if (dx * dx + dy * dy > radius * radius) continue;
          gray[y * size + x] = (dx * ux + dy * uy) >= -0.5 * radius ? 190 : 0;
        }
      }
      final disc = measureMoonDisc(
        gray: gray,
        width: size,
        height: size,
      );
      expect(disc, isNotNull);
      final measured = math.atan2(disc!.litAxisY, disc.litAxisX) * 180 / math.pi;
      expect(measured, closeTo(25.0, 4.0));
      expect(disc.illuminatedFraction, closeTo(0.8, 0.08));
    });
  });

  group('月盘外亮点检出', () {
    test('只收月盘外的紧凑亮点，整排字幕条剔除', () {
      const width = 400;
      const height = 600;
      final gray = Uint8List(width * height);
      void block(int x, int y, int w, int h, int value) {
        for (var yy = y; yy < y + h; yy++) {
          for (var xx = x; xx < x + w; xx++) {
            gray[yy * width + xx] = value;
          }
        }
      }

      // 天空里的一个亮点。
      block(70, 110, 3, 3, 200);
      // 月盘里的亮像素：不参与。
      block(195, 295, 6, 6, 250);
      // 靠近上边缘的一排水印：4 个点横跨大半画面，整排应剔除。
      for (final x in [40, 130, 220, 310]) {
        block(x, 20, 2, 2, 220);
      }

      final spots = findMoonSpots(
        gray: gray,
        width: width,
        height: height,
        centerX: 200,
        centerY: 300,
        discRadius: 60,
        skyMean: 0,
        skySigma: 0,
      );
      expect(spots, hasLength(1));
      expect(spots.single.x, closeTo(71.0, 1.0));
      expect(spots.single.y, closeTo(111.0, 1.0));
    });
  });

  group('月面照片的报告', () {
    const jupiter = MovingBodySuspicion(
      name: '木星',
      ra: 148.8855,
      dec: 13.5974,
      x: 101.0,
      y: 390.5,
      separationArcsec: 744.8,
      distanceAu: 4.4,
      kind: BodyKind.planet,
      detected: true,
      moonScene: true,
    );

    test('月旁核对写进标题段，标注不是星点解算', () {
      final analysis = _analysis(moonDisc: _disc, moonBodies: const [jupiter]);
      final markdown = buildHeadlineMarkdown(analysis, null);
      expect(markdown, contains('月旁核对（按月盘定角距）'));
      expect(markdown, contains('木星'));
      expect(markdown, contains('偏差约 745″'));
      expect(markdown, contains('不是星点解算'));
    });

    test('报告数据里带月旁核对条目和说明', () {
      final analysis = _analysis(moonDisc: _disc, moonBodies: const [jupiter]);
      final report = buildAgentReport(analysis, null);
      expect(report['moving_bodies'], isNotEmpty);
      expect(report['moving_body_caution'], moonBodyCaution);
      final entries = buildMoonBodyEntries(analysis);
      expect(entries.single.moonScene, isTrue);
      expect(entries.single.separationLabel, contains('按月盘尺度和亮面方向核对'));
    });

    test('月面观测记录格式也能回放月旁条目', () {
      final analysis = _analysis(moonDisc: _disc, moonBodies: const [jupiter]);
      final markdown = buildObservationRecord(
        analysis,
        null,
        moon: moonFactsOf(analysis, _moment),
      );
      expect(markdown.summary, contains('木星'));
      expect(markdown.summary, contains('月盘外一个亮点对上了'));
      expect(markdown.movingBodies.single.moonScene, isTrue);
    });
  });
}
