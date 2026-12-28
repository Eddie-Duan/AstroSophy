import 'dart:math' as math;
import 'dart:typed_data';

import 'ephemeris.dart';
import 'models.dart';
import 'moon.dart';
import 'moon_disc.dart';
import 'moving.dart';
import 'orbit.dart';

/// 月面照片里的行星候选：月盘外的一个紧凑亮点。
class MoonSpot {
  const MoonSpot({
    required this.x,
    required this.y,
    required this.peak,
    required this.flux,
    required this.area,
  });

  /// 亮点的通量加权质心（与月盘同一套像素坐标）。
  final double x;
  final double y;

  /// 峰值灰度（0–255）。
  final double peak;

  /// 阈值以上的灰度总和。
  final double flux;

  /// 阈值以上的像素数。
  final int area;
}

/// 找月盘外的紧凑亮点（行星/亮星）。
///
/// 月面模式下星点链路整个跳过，所以这里只做最朴素的事：在月盘外按「天空 +
/// 若干 σ」取阈值、找连通域、按亮度排序。字幕条（Seestar / Dwarf 的烧录水印）
/// 的笔画会聚成一条横带，单独剔除——它不是天体。
List<MoonSpot> findMoonSpots({
  required Uint8List gray,
  required int width,
  required int height,
  required double centerX,
  required double centerY,
  required double discRadius,
  required double skyMean,
  required double skySigma,
}) {
  if (width <= 0 || height <= 0 || gray.length < width * height) {
    return const [];
  }
  final threshold = skyMean + math.max(8.0, 5.0 * skySigma);
  final clearance = discRadius * 1.2 + 3;
  final clearanceSq = clearance * clearance;
  final margin = 2;
  final mask = Uint8List(width * height);
  for (var y = margin; y < height - margin; y++) {
    final dy = y - centerY;
    for (var x = margin; x < width - margin; x++) {
      final dx = x - centerX;
      if (dx * dx + dy * dy <= clearanceSq) continue;
      if (gray[y * width + x] >= threshold) mask[y * width + x] = 1;
    }
  }

  final visited = Uint8List(width * height);
  final spots = <MoonSpot>[];
  final maxArea = math.max(64, (width * height * 0.0015).round());
  final stack = <int>[];
  for (var start = 0; start < mask.length; start++) {
    if (mask[start] == 0 || visited[start] != 0) continue;
    stack.add(start);
    visited[start] = 1;
    var area = 0;
    var peak = 0.0;
    var flux = 0.0;
    var sumX = 0.0;
    var sumY = 0.0;
    var minX = width;
    var maxX = 0;
    var minY = height;
    var maxY = 0;
    while (stack.isNotEmpty) {
      final index = stack.removeLast();
      final x = index % width;
      final y = index ~/ width;
      final value = gray[index].toDouble();
      final weight = value - threshold + 1;
      area++;
      flux += weight;
      sumX += x * weight;
      sumY += y * weight;
      if (value > peak) peak = value;
      if (x < minX) minX = x;
      if (x > maxX) maxX = x;
      if (y < minY) minY = y;
      if (y > maxY) maxY = y;
      for (var oy = -1; oy <= 1; oy++) {
        final ny = y + oy;
        if (ny < 0 || ny >= height) continue;
        for (var ox = -1; ox <= 1; ox++) {
          if (ox == 0 && oy == 0) continue;
          final nx = x + ox;
          if (nx < 0 || nx >= width) continue;
          final neighbor = ny * width + nx;
          if (mask[neighbor] == 0 || visited[neighbor] != 0) continue;
          visited[neighbor] = 1;
          stack.add(neighbor);
        }
      }
    }
    if (area < 2 || area > maxArea || flux <= 0) continue;
    // 形状太拉长的不是点源（拉线、云边、水印的笔画）。
    final boxWidth = maxX - minX + 1;
    final boxHeight = maxY - minY + 1;
    if (boxWidth > math.max(8, width * 0.08) ||
        boxHeight > math.max(8, height * 0.08)) {
      continue;
    }
    if (boxWidth > 3 * boxHeight || boxHeight > 3 * boxWidth) continue;
    spots.add(MoonSpot(
      x: sumX / flux,
      y: sumY / flux,
      peak: peak,
      flux: flux,
      area: area,
    ));
  }

  // 字幕条：同一高度附近、横跨大半画面的多个小亮点。只认靠画面上下边缘的带。
  final rejected = <int>{};
  final order = List<int>.generate(spots.length, (i) => i)
    ..sort((a, b) => spots[a].y.compareTo(spots[b].y));
  final tolerance = math.max(6.0, height * 0.02);
  var begin = 0;
  while (begin < order.length) {
    var end = begin + 1;
    while (end < order.length &&
        spots[order[end]].y - spots[order[end - 1]].y <= tolerance) {
      end++;
    }
    final count = end - begin;
    if (count >= 4) {
      var minX = width.toDouble();
      var maxX = 0.0;
      var midY = 0.0;
      for (var i = begin; i < end; i++) {
        final spot = spots[order[i]];
        if (spot.x < minX) minX = spot.x;
        if (spot.x > maxX) maxX = spot.x;
        midY += spot.y;
      }
      midY /= count;
      final nearEdge = midY < height * 0.2 || midY > height * 0.8;
      if (nearEdge && maxX - minX > width * 0.25) {
        for (var i = begin; i < end; i++) {
          rejected.add(order[i]);
        }
      }
    }
    begin = end;
  }

  final kept = <MoonSpot>[
    for (var i = 0; i < spots.length; i++)
      if (!rejected.contains(i)) spots[i],
  ]..sort((a, b) => b.flux.compareTo(a.flux));
  return kept.take(40).toList(growable: false);
}

/// 月面照片里核对行星：用月盘半径定角尺度、亮面偏移定方位。
///
/// 不依赖星点 WCS，所以误差比星场路径大得多：有观察者位置时顶心修正是准的，
/// 径向容差给 12%、方位给 15°；没有位置时只能用个月球地心位置，误差可达
/// 径向 25%、方位 45°，仍然能把 8–9 成的「月亮旁边的亮行星」认出来，但要在
/// 报告里说清楚它只是按时钟和月面亮边核对过的候选。
List<MovingBodySuspicion> matchMoonBodies({
  required MoonDisc disc,
  required List<MoonSpot> spots,
  required DateTime moment,
  double? observerLatitudeDegrees,
  double? observerLongitudeDegrees,
}) {
  if (spots.isEmpty || disc.radiusPixels <= 0) return const [];
  final offset = math.sqrt(
    disc.litOffsetX * disc.litOffsetX + disc.litOffsetY * disc.litOffsetY,
  );
  // 接近满月：亮面质心几乎在月心，方向不可靠，宁可不认。
  if (offset < 0.015) return const [];

  var latitude = observerLatitudeDegrees;
  var longitude = observerLongitudeDegrees;
  if (latitude == null || longitude == null) {
    latitude = null;
    longitude = null;
  } else if (!_moonAboveHorizon(moment, latitude, longitude)) {
    // 存下来的位置是用户以前在别处记录的；月亮在地平线下说明这次不能用它。
    latitude = null;
    longitude = null;
  }
  final moon = moonEphemerisAt(
    moment,
    observerLatitudeDegrees: latitude,
    observerLongitudeDegrees: longitude,
  );
  if (moon.angularRadiusDegrees <= 0) return const [];

  final sun = sunPosition(moment);
  final sunSeparation = _separationDegrees(
    moon.raDegrees,
    moon.decDegrees,
    sun.ra,
    sun.dec,
  );
  final sunPa = _positionAngleDegrees(
    moon.raDegrees,
    moon.decDegrees,
    sun.ra,
    sun.dec,
  );
  // 图像坐标 y 向下，atan2(dy, dx) 与天球位置角（北起逆时针）的符号约定
  // 正好相反：正片映射是 θ = C − PA。
  // 亮面形状的短轴比质心方向稳（见 MoonDisc.litAxisX 的说明）；旧存档没有
  // 这两个字段时退回质心方向。
  final axisLength =
      math.sqrt(disc.litAxisX * disc.litAxisX + disc.litAxisY * disc.litAxisY);
  final directionX = axisLength > 0.5 ? disc.litAxisX : disc.litOffsetX;
  final directionY = axisLength > 0.5 ? disc.litAxisY : disc.litOffsetY;
  final sunScreen = math.atan2(directionY, directionX) * 180 / math.pi;
  final directConstant = sunScreen + sunPa;
  final mirroredConstant = sunScreen - sunPa;

  final radialTolerance = moon.topocentric ? 0.12 : 0.25;
  final angleTolerance = moon.topocentric ? 15.0 : 45.0;
  final arcsecPerPixel =
      moon.angularRadiusDegrees * 3600 / disc.radiusPixels;

  final candidates = <_MoonCandidate>[];
  final bodies = predictedBodies(moment).take(5).toList(growable: false);
  for (final body in bodies) {
    if (body.kind != BodyKind.planet) continue;
    final separation = _separationDegrees(
      moon.raDegrees,
      moon.decDegrees,
      body.ra,
      body.dec,
    );
    if (separation <= 0 || sunSeparation < 0) continue;
    final predictedRatio = separation / moon.angularRadiusDegrees;
    if (predictedRatio < 0.5) continue;
    final pa = _positionAngleDegrees(
      moon.raDegrees,
      moon.decDegrees,
      body.ra,
      body.dec,
    );
    for (final spot in spots) {
      final dx = spot.x - disc.centerX;
      final dy = spot.y - disc.centerY;
      final radiusPx = math.sqrt(dx * dx + dy * dy);
      final observedRatio = radiusPx / disc.radiusPixels;
      final radialError = (observedRatio - predictedRatio) / predictedRatio;
      if (radialError.abs() > radialTolerance) continue;
      final observedAngle = math.atan2(dy, dx) * 180 / math.pi;
      final directAngle = directConstant - pa;
      final mirroredAngle = mirroredConstant + pa;
      final directError = _angleDifference(observedAngle, directAngle);
      final mirroredError = _angleDifference(observedAngle, mirroredAngle);
      final directFits = directError.abs() <= angleTolerance;
      final mirroredFits = mirroredError.abs() <= angleTolerance;
      if (!directFits && !mirroredFits) continue;
      // 正片和镜像都说得通时不能认，否则会靠一个自选的镜像假设凑出答案。
      if (directFits && mirroredFits) continue;
      final angleError = directFits ? directError : mirroredError;
      final score = math.pow(radialError / radialTolerance, 2).toDouble() +
          math.pow(angleError / angleTolerance, 2).toDouble();
      final radialOffsetPx = radialError.abs() * predictedRatio * disc.radiusPixels;
      final angularOffsetPx = predictedRatio *
          disc.radiusPixels *
          math.sin(angleError.abs() * math.pi / 180);
      final residualArcsec =
          math.sqrt(radialOffsetPx * radialOffsetPx + angularOffsetPx * angularOffsetPx) *
              arcsecPerPixel;
      candidates.add(_MoonCandidate(
        body: body,
        spot: spot,
        score: score,
        residualArcsec: residualArcsec,
        radialError: radialError,
        angleError: angleError,
      ));
    }
  }

  candidates.sort((a, b) => a.score.compareTo(b.score));
  final usedBodies = <String>{};
  final usedSpots = <int>{};
  final bodies_ = <MovingBodySuspicion>[];
  for (final candidate in candidates) {
    if (usedBodies.contains(candidate.body.name)) continue;
    if (usedSpots.contains(identityHashCode(candidate.spot))) continue;
    usedBodies.add(candidate.body.name);
    usedSpots.add(identityHashCode(candidate.spot));
    bodies_.add(MovingBodySuspicion(
      name: candidate.body.name,
      ra: candidate.body.ra,
      dec: candidate.body.dec,
      x: candidate.spot.x,
      y: candidate.spot.y,
      separationArcsec: candidate.residualArcsec,
      distanceAu: candidate.body.distanceAu,
      discDiameterArcsec: candidate.body.discDiameterArcsec,
      kind: candidate.body.kind,
      detected: true,
      magnitudeIsRough: candidate.body.magnitudeIsRough,
      catalogBuilt: candidate.body.catalogBuilt,
      moonScene: true,
    ));
  }
  return bodies_.toList(growable: false);
}

class _MoonCandidate {
  const _MoonCandidate({
    required this.body,
    required this.spot,
    required this.score,
    required this.residualArcsec,
    required this.radialError,
    required this.angleError,
  });

  final PredictedBody body;
  final MoonSpot spot;
  final double score;
  final double residualArcsec;
  final double radialError;
  final double angleError;
}

bool _moonAboveHorizon(
  DateTime moment,
  double latitudeDegrees,
  double longitudeDegrees,
) {
  final moon = moonEphemerisAt(moment);
  final jd = julianDay(moment);
  final t = julianCenturies(jd);
  final gmst = _wrap(280.46061837 +
      360.98564736629 * (jd - 2451545.0) +
      0.000387933 * t * t -
      t * t * t / 38710000.0);
  final hourAngle = (gmst + longitudeDegrees - moon.raDegrees) * math.pi / 180;
  final phi = latitudeDegrees * math.pi / 180;
  final dec = moon.decDegrees * math.pi / 180;
  final sinAlt = math.sin(phi) * math.sin(dec) +
      math.cos(phi) * math.cos(dec) * math.cos(hourAngle);
  return sinAlt > 0.02;
}

double _separationDegrees(
  double ra1,
  double dec1,
  double ra2,
  double dec2,
) {
  final dRa = (ra2 - ra1) * math.pi / 180;
  final dDec = (dec2 - dec1) * math.pi / 180;
  final a = math.pow(math.sin(dDec / 2), 2).toDouble() +
      math.cos(dec1 * math.pi / 180) *
          math.cos(dec2 * math.pi / 180) *
          math.pow(math.sin(dRa / 2), 2).toDouble();
  return 2 * math.atan2(math.sqrt(a), math.sqrt(math.max(0.0, 1 - a))) * 180 / math.pi;
}

double _positionAngleDegrees(
  double ra1,
  double dec1,
  double ra2,
  double dec2,
) {
  final dRa = (ra2 - ra1) * math.pi / 180;
  final dec1Rad = dec1 * math.pi / 180;
  final dec2Rad = dec2 * math.pi / 180;
  final y = math.sin(dRa) * math.cos(dec2Rad);
  final x = math.cos(dec1Rad) * math.sin(dec2Rad) -
      math.sin(dec1Rad) * math.cos(dec2Rad) * math.cos(dRa);
  return _wrap(math.atan2(y, x) * 180 / math.pi);
}

double _angleDifference(double a, double b) {
  var difference = (a - b) % 360;
  if (difference > 180) difference -= 360;
  if (difference < -180) difference += 360;
  return difference;
}

double _wrap(double degrees) {
  final wrapped = degrees % 360;
  return wrapped < 0 ? wrapped + 360 : wrapped;
}
