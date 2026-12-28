import 'dart:math' as math;
import 'dart:typed_data';

import 'package:astrosophy/analysis.dart';
import 'package:astrosophy/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as imglib;

import 'image_fixture.dart';

void main() {
  group('SkyAnalysis', () {
    test('detects a synthetic field of compact bright sources', () async {
      final image = imglib.Image(width: 160, height: 120);
      imglib.fill(image, color: imglib.ColorRgb8(9, 12, 18));
      for (final (x, y) in [
        (20, 18),
        (56, 22),
        (98, 28),
        (137, 32),
        (29, 69),
        (76, 78),
        (126, 88),
        (45, 105),
      ]) {
        imglib.fillCircle(image, x: x, y: y, radius: 2, color: imglib.ColorRgb8(245, 238, 226));
      }

      final result = SkyAnalysis.analyze(
        Uint8List.fromList(imglib.encodePng(image)),
      );

      expect(result.stars.length, greaterThanOrEqualTo(8));
      expect(result.backgroundIndex, inInclusiveRange(0, 100));
      expect(result.width, 160);
      expect(result.height, 120);
    });

    test('flags elongated sources instead of treating them as stars', () async {
      final image = imglib.Image(width: 120, height: 90);
      imglib.fill(image, color: imglib.ColorRgb8(9, 12, 18));
      for (var y = 44; y <= 45; y++) {
        for (var x = 46; x <= 60; x++) {
          image.setPixelRgb(x, y, 245, 238, 226);
        }
      }

      final result = SkyAnalysis.analyze(
        Uint8List.fromList(imglib.encodePng(image)),
      );

      expect(result.streakCandidates, isNotEmpty);
      expect(result.compactSources, isEmpty);
      expect(
        result.diagnostics.any((message) => message.contains('单张照片不能据此确认')),
        isTrue,
      );
    });

    test('confirmed image exclusion removes overlay candidates from analysis', () {
      final image = imglib.Image(width: 160, height: 120);
      imglib.fill(image, color: imglib.ColorRgb8(9, 12, 18));
      imglib.fillCircle(
        image,
        x: 80,
        y: 90,
        radius: 3,
        color: imglib.ColorRgb8(245, 238, 226),
      );
      final bytes = Uint8List.fromList(imglib.encodePng(image));

      final unmasked = SkyAnalysis.analyze(bytes);
      final masked = SkyAnalysis.analyze(
        bytes,
        exclusions: const [
          ImageExclusion(x: 0.4, y: 0.7, width: 0.2, height: 0.2),
        ],
      );

      expect(unmasked.stars, isNotEmpty);
      expect(masked.stars, isEmpty);
      expect(masked.maskRegions, hasLength(1));
      expect(
        masked.diagnostics.any((message) => message.contains('视觉建议')),
        isTrue,
      );
      expect(
        () => SkyAnalysis.analyze(
          bytes,
          exclusions: const [
            ImageExclusion(x: 0, y: 0, width: 0.8, height: 0.8),
          ],
        ),
        throwsFormatException,
      );
    });

    test('a dragged star stays out of the display list but enters solving',
        () async {
      // 拖尾的恒星：有明确核心（中心亮、边上暗），但形态是拉长的。展示上它
      // 仍然算拉线候选——用户要能看见、能剔；解算上它必须算一颗参考星，
      // 否则窄视场里白扔一颗。
      // 高斯核沿 x 拉长到约 2.4 倍：中心还是一个集中的核，两侧挂着尾巴，
      // 和真实拖尾的形态一致。
      final image = imglib.Image(width: 160, height: 120);
      imglib.fill(image, color: imglib.ColorRgb8(9, 12, 18));
      const sigmaX = 2.4;
      const sigmaY = 1.0;
      for (var y = 50; y <= 68; y++) {
        for (var x = 54; x <= 78; x++) {
          final dx = (x - 66) / sigmaX;
          final dy = (y - 59) / sigmaY;
          final level = (9 + 236 * math.exp(-0.5 * (dx * dx + dy * dy)))
              .round()
              .clamp(0, 255);
          image.setPixelRgb(x, y, level, level, level);
        }
      }

      final result = SkyAnalysis.analyze(
        Uint8List.fromList(imglib.encodePng(image)),
      );

      expect(result.compactSources, isEmpty);
      expect(result.solverExtras, isNotEmpty,
          reason: '有核心的拖尾星应该进解算候选');
      expect(result.solveCandidates.length, result.solverExtras.length);
    });

    test('reports a uniform dark frame as weak without stars', () async {
      final image = imglib.Image(width: 64, height: 48);
      imglib.fill(image, color: imglib.ColorRgb8(0, 0, 0));

      final result = SkyAnalysis.analyze(
        Uint8List.fromList(imglib.encodePng(image)),
      );

      expect(result.stars, isEmpty);
      expect(result.quality, '较弱');
      expect(result.diagnostics, isNotEmpty);
    });

    test('rejects undecodable source image with an actionable error', () async {
      // 分析是同步的：坏字节当场抛错，调用方直接在 try/catch 里接住。
      expect(
        () => SkyAnalysis.analyze(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<FormatException>()),
      );
    });

    test('烧录在底部的字幕条会被整条遮掉', () {
      // Seestar / Dwarf 的成片底部有一条「机型 / 目标 / 时间」字幕。它比
      // 普通水印更麻烦：字大、亮，会占据解算候选里最亮的几档。这里用一排
      // 等间距的竖笔画模拟字幕，要求它整条进掩膜，且不留在解算候选里。
      final image = nightSky(width: 400, height: 300);
      scatterStars(image, count: 80, margin: 22);
      final centres = drawTextLine(
        image,
        y: 280,
        x0: 100,
        strokes: 18,
        spacing: 7,
        height: 9,
        amplitude: 210,
      );
      final result = SkyAnalysis.analyze(
        Uint8List.fromList(encodePng(image)),
      );

      final bands = result.maskRegions.where(
        (region) => region.kind == MaskKind.text && region.width == 400,
      );
      expect(bands, isNotEmpty, reason: '整条字幕应作为一个横带掩膜');
      for (final x in centres) {
        final leaked = result.solveCandidates.any(
          (star) => (star.x - x).abs() < 2 && star.y > 268,
        );
        expect(leaked, isFalse, reason: 'x=$x 的字幕笔画不应进入解算候选');
      }
      expect(result.isLikelyStarfield, isTrue, reason: '上方星场仍然成立');
    });

    test('干净星场不会凭空多出一条字幕带', () {
      final image = nightSky(width: 400, height: 300);
      scatterStars(image, count: 120, margin: 22);
      final result = SkyAnalysis.analyze(
        Uint8List.fromList(encodePng(image)),
      );
      expect(
        result.maskRegions.where((region) => region.width == 400),
        isEmpty,
      );
      expect(result.isLikelyStarfield, isTrue);
    });

    test('全是亚像素噪点的暗场不被判成星空', () {
      // 欠曝的手机夜空：背景噪声里冒出几十个三五像素的小峰。它们有核心、
      // 也够紧凑，但宽度不到一个像素，不是点源。旧判据只数个数，会给出
      // 0.95 的星空置信度；现在按可分辨宽度再数一遍。
      final image = nightSky(width: 400, height: 300, level: 8, noise: 2);
      final random = math.Random(5);
      for (var i = 0; i < 60; i++) {
        final x = 5 + random.nextInt(image.width - 10);
        final y = 5 + random.nextInt(image.height - 10);
        addGlow(image, x, y, 55);
        addGlow(image, x + 1, y, 45);
        addGlow(image, x, y + 1, 35);
      }
      final result = SkyAnalysis.analyze(
        Uint8List.fromList(encodePng(image)),
      );
      expect(result.isLikelyStarfield, isFalse);
      expect(result.starfieldConfidence, lessThan(0.45));
    });

    test('比整帧 PSF 窄一半的点源不参与解算', () {
      SkyAnalysis withStars(List<DetectedStar> stars) => SkyAnalysis(
            width: 400,
            height: 300,
            stars: stars,
            quality: '测试',
            background: 0,
            noise: 0,
            backgroundIndex: 0,
            saturatedFraction: 0,
            diagnostics: const [],
            preview: Uint8List(0),
            processedPreview: Uint8List(0),
            fwhm: 2.4,
            nonStarFraction: 0,
            maskRegions: const [],
            isLikelyStarfield: true,
            starfieldConfidence: 1,
            brightFlatFraction: 0,
          );
      final analysis = withStars(const [
        DetectedStar(10, 10, 100, 8, 0.9, 1.0, fwhm: 0.8),
        DetectedStar(20, 20, 100, 8, 0.9, 1.0, fwhm: 2.2),
      ]);
      expect(analysis.solveCandidates, hasLength(1));
      expect(analysis.solveCandidates.single.fwhm, 2.2);
    });

    test('subRegion 把星点坐标平移到子图局部原点', () {
      final analysis = SkyAnalysis(
        width: 400,
        height: 300,
        stars: const [
          DetectedStar(100, 80, 1000, 8, 0.9, 1.1),
          DetectedStar(300, 250, 800, 9, 0.8, 1.2),
        ],
        quality: '良好',
        background: 0.1,
        noise: 0.02,
        backgroundIndex: 10,
        saturatedFraction: 0,
        diagnostics: const [],
        preview: Uint8List(0),
        processedPreview: Uint8List(0),
        fwhm: 3,
        nonStarFraction: 0,
        maskRegions: const [],
        isLikelyStarfield: true,
        starfieldConfidence: 0.8,
        brightFlatFraction: 0,
      );
      final sub = analysis.subRegion(50, 40, 200, 180);
      expect(sub.width, 200);
      expect(sub.height, 180);
      expect(sub.stars, hasLength(1));
      expect(sub.stars.single.x, 50);
      expect(sub.stars.single.y, 40);
    });
  });

  test('formats right ascension as sexagesimal hours', () {
    expect(formatRa(101.287), '06h 45m 8.9s');
  });
}
