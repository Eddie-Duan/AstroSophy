import 'dart:math' as math;

import 'strings.dart';
import 'orbit.dart';

/// 月相：从拍摄时刻算出来的亮面占比和盈亏。
///
/// 这个文件只做一件事——给月面分析一个**独立于图像**的对照数。从图上量出来的
/// 亮面占比，和从时刻算出来的，是两条互不相干的路径；两个数对得上，结论才
/// 站得住。只有一个的话，用户没法知道错的是哪一个。
///
/// 不从图上判断「盈还是亏」：那要看亮面朝哪一边，而相机的镜像和翻转是未知的
/// （加天顶镜的折射镜是镜像的，牛顿式是旋转的），单张图答不了这个问题。时刻
/// 能答。
class MoonPhase {
  const MoonPhase({    required this.illuminatedFraction,
    required this.waxing,
  });

  /// 亮面占整个月面的比例，0 = 新月，1 = 满月。
  final double illuminatedFraction;

  /// 盈（亮面在变大）还是亏。
  final bool waxing;

  /// 亮面占比的百分数写法，界面直接用。
  String get fractionLabel =>
      '${(illuminatedFraction * 100).round()}%';

  /// 月相名。
  ///
  /// 光有占比不够：「一半亮」在上弦和下弦是两种样子，中间隔着半个月。所以
  /// 名字必须结合 [waxing] 一起说。
  String get name {
    final k = illuminatedFraction;
    if (k < 0.02) return t('新月');
    if (k > 0.98) return t('满月');
    if (k < 0.48) return waxing ? t('娥眉月') : t('残月');
    if (k <= 0.52) return waxing ? t('上弦月') : t('下弦月');
    return waxing ? t('盈凸月') : t('亏凸月');
  }
}

/// 算 [moment]（UTC）时刻的月相。
///
/// ## 出处
///
/// Meeus, *Astronomical Algorithms*, 2nd ed.：
///
///   * 三个基本角 D、M、M′ 是第 47 章的 47.2 / 47.3 / 47.4 式（本章只用到
///     这三个，月亮平黄经 47.1 和纬度参数 47.5 在这里用不着）；
///   * 相位角与亮面占比是第 48 章的 48.4 式：`i = 180 − D − 6.289·sin M′ +
///     2.100·sin M − 1.274·sin(2D − M′) − 0.658·sin(2D) − 0.214·sin(2M′) −
///     0.110·sin D`，再取 `k = (1 + cos i) / 2`。
///
/// 48.4 的好处是**不需要两边各自的位置和距离**——那些量本来还要再抄一张
/// 六十项的周期项表，而少抄一张表就少一处抄错的机会。Meeus 说 48.4「准确到
/// 小数点后第二位」，也就是 k 的误差在 0.005 上下；这比一张手机照片能提供的
/// 精度（曝光、饱和、边缘溢出）宽裕得多。
///
/// ## 时间用 UTC 而不是 TT
///
/// 这几个式子的自变量是 TT，而 UTC 与它差 ΔT ≈ 70 秒。月亮的角距一天走
/// 12.2°，70 秒只让相位角动 0.01°，落到 k 上是 1×10⁻⁴——和 48.4 自身的
/// 0.005 差一个半数量级，不值得为它引一份每几年就要更新的闰秒/ΔT 表。
/// 和 `orbit.dart` 里行星那一套的处理一致。
MoonPhase moonPhaseAt(DateTime moment) {
  final t = julianCenturies(julianDay(moment));
  final t2 = t * t;
  final t3 = t2 * t;
  final t4 = t3 * t;

  // Meeus 47.2：月亮平角距（平黄经减去太阳平黄经）。0° 是新月方向，
  // 180° 是满月方向；随时间增大。
  final elongation = _wrapDegrees(
    297.8501921 +
        445267.1114034 * t -
        0.0018819 * t2 +
        t3 / 545868 -
        t4 / 113065000,
  );
  // Meeus 47.3：太阳平近点角。
  final sunAnomaly = _wrapDegrees(
    357.5291092 + 35999.0502909 * t - 0.0001536 * t2 + t3 / 24490000,
  );
  // Meeus 47.4：月亮平近点角。
  final moonAnomaly = _wrapDegrees(
    134.9633964 +
        477198.8675055 * t +
        0.0087414 * t2 +
        t3 / 69699 -
        t4 / 14712000,
  );

  // Meeus 48.4。
  final phaseAngle = 180.0 -
      elongation -
      6.289 * _sinDegrees(moonAnomaly) +
      2.100 * _sinDegrees(sunAnomaly) -
      1.274 * _sinDegrees(2 * elongation - moonAnomaly) -
      0.658 * _sinDegrees(2 * elongation) -
      0.214 * _sinDegrees(2 * moonAnomaly) -
      0.110 * _sinDegrees(elongation);

  // Meeus 48.1。相位角 0° 是满月、180° 是新月。
  final illuminated = (1 + _cosDegrees(phaseAngle)) / 2;

  return MoonPhase(
    illuminatedFraction: illuminated.clamp(0.0, 1.0),
    // 平角距从 0° 走到 180° 是「新月到满月」，也就是盈。
    waxing: elongation < 180,
  );
}

/// 月球的地心赤道坐标（度）。实时星图只需要把月亮画在正确的大致位置，
/// 用 Meeus 第 47 章的简化项，误差约 0.2°–0.4°，对广角叠层足够。
class MoonPosition {
  const MoonPosition(this.raDegrees, this.decDegrees);

  final double raDegrees;
  final double decDegrees;
}

/// 月球的精确位置（J2000 地心/站心赤道坐标）与地心/站心距离。
///
/// 和上面那个给实时星图用的简化版不同：这里带完整周期项和距离。月面照片里
/// 要判断「月盘旁边那个亮点是不是某颗行星」，靠的是**角距与月盘半径之比**，
/// 两者都要到角分级；简化版的 0.2°–0.4° 误差会把 1.5° 的月木距算歪四分之一。
class MoonEphemeris {
  const MoonEphemeris({
    required this.raDegrees,
    required this.decDegrees,
    required this.distanceKm,
    required this.topocentric,
  });

  final double raDegrees;
  final double decDegrees;
  final double distanceKm;

  /// 是否已经按观察者的地理位置做了站心修正。
  final bool topocentric;

  /// 月球的视半径（度）：asin(R_moon / Δ)，R_moon = 1737.4 km。
  double get angularRadiusDegrees =>
      math.asin(1737.4 / distanceKm) * 180 / math.pi;
}

/// Meeus 第 47 章周期项：经度、纬度（1e-6 度）与距离（0.001 km）。
/// 每项是 (系数, D 倍数, M 倍数, M′ 倍数, F 倍数)。
const _lrTerms = <(int, int, int, int, int)>[
  (6288774, 0, 0, 1, 0), (1274027, 2, 0, -1, 0), (658314, 2, 0, 0, 0),
  (213618, 0, 0, 2, 0), (-185116, 0, 1, 0, 0), (-114332, 0, 0, 0, 2),
  (58793, 2, 0, -2, 0), (57066, 2, -1, -1, 0), (53322, 2, 0, 1, 0),
  (45758, 2, -1, 0, 0), (-40923, 0, 1, -1, 0), (-34720, 1, 0, 0, 0),
  (-30383, 0, 1, 1, 0), (15327, 2, 0, 0, -2), (-12528, 0, 0, 1, 2),
  (10980, 0, 0, 1, -2), (10675, 4, 0, -1, 0), (10034, 0, 0, 3, 0),
  (8548, 4, 0, -2, 0), (-7888, 2, 1, -1, 0), (-6766, 2, 1, 0, 0),
  (-5163, 1, 0, -1, 0), (4987, 1, 1, 0, 0), (4036, 2, -1, 1, 0),
  (3994, 2, 0, 2, 0), (3861, 4, 0, 0, 0), (3665, 2, 0, -3, 0),
  (-2689, 0, 1, -2, 0), (-2602, 2, 0, -1, 2), (2390, 2, -1, -2, 0),
  (-2348, 1, 0, 1, 0), (2236, 2, -2, 0, 0), (2076, 2, -1, 0, -2),
  (-1773, 2, 0, 1, -2), (1215, 4, -1, -1, 0), (-1110, 0, 0, 2, 2),
  (-892, 3, 0, -1, 0), (-810, 2, 1, 1, 0), (759, 4, -1, -2, 0),
  (-713, 0, -1, 2, 0), (700, 2, 0, 2, -2), (691, 2, 0, 1, -2),
  (596, 2, -1, 0, -2), (549, 4, 0, 1, 0), (-542, 4, -2, 0, 0),
  (-509, 4, 0, -1, -2), (521, -1, 0, 1, 2),
];

const _brTerms = <(int, int, int, int, int)>[
  (5128122, 0, 0, 0, 1), (280602, 0, 0, 1, 1), (277693, 0, 0, 1, -1),
  (173237, 2, 0, 0, -1), (55413, 2, 0, -1, 1), (46271, 2, 0, -1, -1),
  (32573, 2, 0, 0, 1), (17198, 0, 0, 2, 1), (9266, 2, 0, 1, -1),
  (8822, 0, 0, 2, -1), (8216, 2, -1, 0, -1), (4324, 2, 0, -2, -1),
  (4200, 2, 0, 1, 1), (-3359, 2, 1, 0, -1), (2463, 2, -1, -1, 1),
  (2211, 2, -1, 0, 1), (2065, 2, -1, -1, -1), (-1870, 0, 1, -1, -1),
  (1828, 4, 0, -1, -1), (-1794, 0, 1, 0, 1), (-1749, 0, 0, 0, 3),
  (1615, 2, 0, 1, 1), (1565, 2, 0, -1, -1), (1477, 2, -1, 0, 1),
  (-1410, 2, 0, 1, -1), (-1344, 0, 1, 0, -1), (-1335, 2, -1, 0, 1),
  (1107, 2, 1, -1, -1), (1021, 2, 0, -2, 1), (833, 2, 0, 2, -1),
];

const _drTerms = <(int, int, int, int, int)>[
  (-20905355, 0, 0, 1, 0), (-3699111, 2, 0, -1, 0),
  (-2955968, 2, 0, 0, 0), (-569925, 0, 0, 2, 0), (48888, 0, 1, 0, 0),
  (-3149, 0, 0, 0, 2), (246158, 2, 0, -2, 0), (-152138, 2, -1, -1, 0),
  (-170733, 2, 0, 1, 0), (-204586, 2, -1, 0, 0), (-129620, 0, 1, -1, 0),
  (108743, 1, 0, 0, 0), (104755, 0, 1, 1, 0), (10321, 2, 0, 0, -2),
  (79661, 0, 0, 1, -2), (-34782, 4, 0, -1, 0), (-23210, 0, 0, 3, 0),
  (-21636, 4, 0, -2, 0), (24208, 2, 1, -1, 0), (30824, 2, 1, 0, 0),
  (-8379, 1, 0, -1, 0), (-16675, 1, 1, 0, 0), (-12831, 2, -1, 1, 0),
  (-10445, 2, 0, 2, 0), (-11650, 4, 0, 0, 0), (14403, 2, 0, -3, 0),
  (-7003, 0, 1, -2, 0), (10056, 2, 0, -1, 2), (6322, 1, 0, 1, 0),
  (-9884, 2, -2, 0, 0), (5751, 2, -1, 0, -2), (-4950, 2, 0, 1, -2),
  (4130, 4, -1, -1, 0), (-3958, 0, 0, 2, 2), (3258, 3, 0, -1, 0),
  (2616, 2, 1, 1, 0), (-1897, 4, -1, -2, 0), (-2117, 0, -1, 2, 0),
  (2354, 2, 0, 2, -2), (-1423, 4, 0, -1, 0), (-1291, 1, 0, -1, 0),
];

/// 按 Meeus 第 47 章主表算月球位置与距离；给出经纬度时再做站心修正。
///
/// 坐标系是 **J2000 平赤道**，与 `ephemeris.dart` 里行星的位置同一套，差值
/// 才能直接拿来算角距。距离用于月盘视半径，站心修正对月木角距的影响可达
/// 几十度（月球视差约 1°，而两者只隔 1.5°），所以有位置就用位置。
MoonEphemeris moonEphemerisAt(
  DateTime moment, {
  double? observerLatitudeDegrees,
  double? observerLongitudeDegrees,
}) {
  final jd = julianDay(moment);
  final t = julianCenturies(jd);
  final t2 = t * t;
  final t3 = t2 * t;
  final t4 = t3 * t;
  final d = _wrapDegrees(297.8501921 +
      445267.1114034 * t -
      0.0018819 * t2 +
      t3 / 545868 -
      t4 / 113065000);
  final m = _wrapDegrees(357.5291092 +
      35999.0502909 * t -
      0.0001536 * t2 +
      t3 / 24490000);
  final mp = _wrapDegrees(134.9633964 +
      477198.8675055 * t +
      0.0087414 * t2 +
      t3 / 69699 -
      t4 / 14712000);
  final f = _wrapDegrees(93.2720950 +
      483202.0175233 * t -
      0.0036539 * t2 -
      t3 / 3526000 +
      t4 / 863310000);
  final lp = _wrapDegrees(218.3164477 +
      481267.88123421 * t -
      0.0015786 * t2 +
      t3 / 538841 -
      t4 / 65194000);
  final a1 = _wrapDegrees(119.75 + 131.849 * t);
  final a2 = _wrapDegrees(53.09 + 479264.290 * t);

  double sum(
    List<(int, int, int, int, int)> terms,
    double Function(double radians) fn,
  ) {
    var total = 0.0;
    for (final (coefficient, cd, cm, cmp, cf) in terms) {
      final arg = (cd * d + cm * m + cmp * mp + cf * f) * math.pi / 180;
      total += coefficient * fn(arg);
    }
    return total;
  }

  var longitude =
      lp + sum(_lrTerms, math.sin) / 1000000.0 + (3958.0 * _sinDegrees(a1) +
              1962.0 * _sinDegrees(lp - f) +
              318.0 * _sinDegrees(a2)) /
          1000000.0;
  final latitude = sum(_brTerms, math.sin) / 1000000.0;
  final distance = 385000.56 + sum(_drTerms, math.cos) / 1000.0;

  // 从当天平黄道回 J2000：黄经退回岁差量，黄纬按主项处理。
  final precession = 1.396971 * t + 0.0003086 * t2;
  final lambda = ((longitude - precession) % 360) * math.pi / 180;
  final beta = latitude * math.pi / 180;
  final epsilon = obliquityJ2000 * math.pi / 180;
  final cb = math.cos(beta);
  final xb = cb * math.cos(lambda);
  final yb = cb * math.sin(lambda);
  final zb = math.sin(beta);
  final xe = xb;
  final ye = yb * math.cos(epsilon) - zb * math.sin(epsilon);
  final ze = yb * math.sin(epsilon) + zb * math.cos(epsilon);
  var ra = math.atan2(ye, xe) * 180 / math.pi;
  final dec = math.asin(ze) * 180 / math.pi;

  if (observerLatitudeDegrees == null || observerLongitudeDegrees == null) {
    return MoonEphemeris(
      raDegrees: _wrapDegrees(ra),
      decDegrees: dec,
      distanceKm: distance,
      topocentric: false,
    );
  }

  final gmst = _wrapDegrees(280.46061837 +
      360.98564736629 * (jd - 2451545.0) +
      0.000387933 * t2 -
      t3 / 38710000.0);
  final lst = (gmst + observerLongitudeDegrees) * math.pi / 180;
  final phi = observerLatitudeDegrees * math.pi / 180;
  const earthRadiusKm = 6378.14;
  final ox = earthRadiusKm * math.cos(phi) * math.cos(lst);
  final oy = earthRadiusKm * math.cos(phi) * math.sin(lst);
  final oz = earthRadiusKm * math.sin(phi);
  final raRad = ra * math.pi / 180;
  final decRad = dec * math.pi / 180;
  final mx = distance * math.cos(decRad) * math.cos(raRad) - ox;
  final my = distance * math.cos(decRad) * math.sin(raRad) - oy;
  final mz = distance * math.sin(decRad) - oz;
  ra = math.atan2(my, mx) * 180 / math.pi;
  final decTop =
      math.atan2(mz, math.sqrt(mx * mx + my * my)) * 180 / math.pi;
  final distTop = math.sqrt(mx * mx + my * my + mz * mz);
  return MoonEphemeris(
    raDegrees: _wrapDegrees(ra),
    decDegrees: decTop,
    distanceKm: distTop,
    topocentric: true,
  );
}

MoonPosition moonPositionAt(DateTime moment) {
  final t = julianCenturies(julianDay(moment));
  final lp = _wrapDegrees(218.3164477 +
      481267.88123421 * t -
      0.0015786 * t * t +
      t * t * t / 538841 -
      t * t * t * t / 65194000);
  final d = _wrapDegrees(297.8501921 +
      445267.1114034 * t -
      0.0018819 * t * t +
      t * t * t / 545868 -
      t * t * t * t / 113065000);
  final m = _wrapDegrees(357.5291092 +
      35999.0502909 * t -
      0.0001536 * t * t +
      t * t * t / 24490000);
  final mp = _wrapDegrees(134.9633964 +
      477198.8675055 * t +
      0.0087414 * t * t +
      t * t * t / 69699 -
      t * t * t * t / 14712000);
  final f = _wrapDegrees(93.2720950 +
      483202.0175233 * t -
      0.0036539 * t * t -
      t * t * t / 3526000 +
      t * t * t * t / 863310000);

  final longitude = lp +
      6.289 * _sinDegrees(mp) +
      1.274 * _sinDegrees(2 * d - mp) +
      0.658 * _sinDegrees(2 * d) +
      0.214 * _sinDegrees(2 * mp) -
      0.186 * _sinDegrees(m) -
      0.114 * _sinDegrees(2 * f) +
      0.059 * _sinDegrees(2 * d - 2 * mp) +
      0.057 * _sinDegrees(2 * d - m - mp) +
      0.053 * _sinDegrees(2 * d + mp) +
      0.046 * _sinDegrees(2 * d - m) +
      0.041 * _sinDegrees(m - mp) -
      0.035 * _sinDegrees(d) -
      0.031 * _sinDegrees(m + mp) -
      0.015 * _sinDegrees(2 * f - 2 * d) +
      0.011 * _sinDegrees(2 * d - 4 * mp);
  final latitude = 5.128 * _sinDegrees(f) +
      0.281 * _sinDegrees(mp + f) +
      0.278 * _sinDegrees(mp - f) +
      0.173 * _sinDegrees(2 * d - f) +
      0.055 * _sinDegrees(2 * d - mp + f) +
      0.046 * _sinDegrees(2 * d - mp - f) +
      0.033 * _sinDegrees(2 * d + f) +
      0.017 * _sinDegrees(2 * mp + f);

  final lambda = longitude * math.pi / 180;
  final beta = latitude * math.pi / 180;
  final epsilon = obliquityJ2000 * math.pi / 180;
  final x = math.cos(beta) * math.cos(lambda);
  final y = math.cos(beta) * math.sin(lambda);
  final z = math.sin(beta);
  final ra = math.atan2(
    y * math.cos(epsilon) - z * math.sin(epsilon),
    x,
  );
  final dec = math.asin(
    y * math.sin(epsilon) + z * math.cos(epsilon),
  );
  return MoonPosition(_wrapDegrees(ra * 180 / math.pi), dec * 180 / math.pi);
}

double _sinDegrees(double degrees) => math.sin(degrees * math.pi / 180);

double _cosDegrees(double degrees) => math.cos(degrees * math.pi / 180);

/// 归到 [0, 360)。
double _wrapDegrees(double degrees) {
  final wrapped = degrees % 360;
  return wrapped < 0 ? wrapped + 360 : wrapped;
}
