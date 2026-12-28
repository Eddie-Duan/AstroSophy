import 'dart:math' as math;
import 'strings.dart';

/// 数据模型层：只放可序列化的结果对象，不依赖 Flutter UI，便于历史记录存取和单测。
///
/// 这些类型同时被本地检测、天区解算和报告构建使用，所以按“只描述结果”来划分，
/// 一个模型内部不包含算法。

/// 图上检出的一个点源或疑似拉线。
class DetectedStar {
  const DetectedStar(
    this.x,
    this.y,
    this.flux,
    this.instrumentalMagnitude,
    this.confidence,
    this.axisRatio, {
    this.fwhm = 0,
    this.fluxError = 0,
    this.orientation = 0,
    this.isRejected = false,
  });

  final double x;
  final double y;
  final double flux;
  final double instrumentalMagnitude;
  final double confidence;
  final double axisRatio;

  /// 局部点扩散函数半高全宽（像素），来自对同一帧内多个源的统计。
  final double fwhm;

  /// 通量的一倍标准差估计（电子数/相对单位），用于给出星等误差棒。
  final double fluxError;

  /// 长轴方向（弧度，图像坐标系），拉线候选用来画椭圆和判断方向一致性。
  final double orientation;

  /// 用户把拉线候选判为“非天体”（飞机灯、卫星、镜头污点）后置位，报告里会排除。
  final bool isRejected;

  bool get isElongated => axisRatio >= 2.2;

  String get confidenceLabel => confidence >= 0.7
      ? t('较可信')
      : confidence >= 0.35
          ? t('供参考')
          : t('低可信');

  /// 由通量误差换算的星等误差；通量为 0 或误差缺失时返回 null。
  double? get magnitudeError {
    if (flux <= 0 || fluxError <= 0) return null;
    return 1.0857 * fluxError / flux;
  }

  DetectedStar copyWith({bool? isRejected}) => DetectedStar(
        x,
        y,
        flux,
        instrumentalMagnitude,
        confidence,
        axisRatio,
        fwhm: fwhm,
        fluxError: fluxError,
        orientation: orientation,
        isRejected: isRejected ?? this.isRejected,
      );

  /// 平移到子图的局部坐标。分块解算要把一整块像素区域当成一张独立小图，
  /// 星点坐标必须跟着原点一起挪，否则解出来的 WCS 会整体偏一个块偏移。
  DetectedStar translated(double dx, double dy) => DetectedStar(
        x - dx,
        y - dy,
        flux,
        instrumentalMagnitude,
        confidence,
        axisRatio,
        fwhm: fwhm,
        fluxError: fluxError,
        orientation: orientation,
        isRejected: isRejected,
      );

  Map<String, Object?> toJson() => {
        'x': x,
        'y': y,
        'flux': flux,
        'instrumental_magnitude': instrumentalMagnitude,
        'confidence': confidence,
        'axis_ratio': axisRatio,
        'fwhm': fwhm,
        'flux_error': fluxError,
        'orientation': orientation,
        'is_rejected': isRejected,
      };

  static DetectedStar fromJson(Map<String, Object?> json) => DetectedStar(
        _number(json['x']),
        _number(json['y']),
        _number(json['flux']),
        _number(json['instrumental_magnitude']),
        _number(json['confidence']),
        _number(json['axis_ratio']),
        fwhm: _number(json['fwhm']),
        fluxError: _number(json['flux_error']),
        orientation: _number(json['orientation']),
        isRejected: json['is_rejected'] == true,
      );
}

/// 一个已命名的天体：恒星、星团、星系或星云。
class SkyObject {
  const SkyObject(
    this.name,
    this.ra,
    this.dec,
    this.category, {
    this.magnitude,
    this.magnitudeBand = 'G',
    this.x = 0,
    this.y = 0,
    this.isLocal = false,
    this.angularSizeArcmin,
  });

  final String name;
  final double ra;
  final double dec;
  final String category;
  final double? magnitude;
  final String magnitudeBand;
  final double x;
  final double y;

  /// 该名称来自 APP 内置亮星目录（离线得到），而不是在线星表。
  final bool isLocal;

  /// 天体本身的角尺寸（长轴，角分）。恒星没有这个字段；深空天体有，
  /// 报告里要拿它和像场尺寸比，说明「这个目标占画面多大」。
  final double? angularSizeArcmin;

  SkyObject at(double x, double y) => SkyObject(
        name,
        ra,
        dec,
        category,
        magnitude: magnitude,
        magnitudeBand: magnitudeBand,
        x: x,
        y: y,
        isLocal: isLocal,
        angularSizeArcmin: angularSizeArcmin,
      );

  Map<String, Object?> toJson() => {
        'name': name,
        'ra': ra,
        'dec': dec,
        'category': category,
        'magnitude': magnitude,
        'magnitude_band': magnitudeBand,
        'x': x,
        'y': y,
        'is_local': isLocal,
        'angular_size_arcmin': angularSizeArcmin,
      };

  static SkyObject fromJson(Map<String, Object?> json) => SkyObject(
        json['name'] as String? ?? t('未命名'),
        _number(json['ra']),
        _number(json['dec']),
        json['category'] as String? ?? '',
        magnitude: _nullableNumber(json['magnitude']),
        magnitudeBand: json['magnitude_band'] as String? ?? 'G',
        x: _number(json['x']),
        y: _number(json['y']),
        isLocal: json['is_local'] == true,
        angularSizeArcmin: _nullableNumber(json['angular_size_arcmin']),
      );
}

/// 一颗与星表匹配上的恒星及其在图像上的投影位置。
class GaiaMatch {
  const GaiaMatch({
    required this.sourceId,
    required this.ra,
    required this.dec,
    required this.x,
    required this.y,
    required this.gMagnitude,
  });

  final String sourceId;
  final double ra;
  final double dec;
  final double x;
  final double y;
  final double gMagnitude;

  Map<String, Object?> toJson() => {
        'source_id': sourceId,
        'ra': ra,
        'dec': dec,
        'x': x,
        'y': y,
        'g_magnitude': gMagnitude,
      };

  static GaiaMatch fromJson(Map<String, Object?> json) => GaiaMatch(
        sourceId: json['source_id'] as String? ?? '',
        ra: _number(json['ra']),
        dec: _number(json['dec']),
        x: _number(json['x']),
        y: _number(json['y']),
        gMagnitude: _number(json['g_magnitude']),
      );
}

/// 一个星座在图像上的连线。
///
/// 连线本身是 HIP 星对，存在后台 isolate 的星表里；而画线要的是像素坐标。
/// 所以投影放在解算侧做完，把已经能直接画的线段随 [SolveResult] 带回界面，
/// 界面不必再持有星表，也不必知道天球坐标怎么换算。
class ConstellationFigure {
  const ConstellationFigure({
    required this.name,
    required this.segments,
    required this.labelX,
    required this.labelY,
  });

  /// 星座名，用中文名，和「星座」指标条上的写法一致。
  final String name;

  /// 线段的图像像素坐标，每条是 `[x1, y1, x2, y2]`。已经裁到图像范围内，
  /// 所以画的时候不用再管越界。
  final List<List<double>> segments;

  /// 星座名标在哪里。取各段中点的平均而不是包围盒中心：连线分布往往是
  /// 一条弯曲的折线，包围盒中心容易落在没有任何线的空白处。
  final double labelX;
  final double labelY;

  Map<String, Object?> toJson() => {
        'name': name,
        'segments': segments,
        'label_x': labelX,
        'label_y': labelY,
      };

  static ConstellationFigure fromJson(Map<String, Object?> json) =>
      ConstellationFigure(
        name: json['name'] as String? ?? '',
        segments: (json['segments'] as List<Object?>? ?? const [])
            .whereType<List<Object?>>()
            .map((row) => row.whereType<num>().map((v) => v.toDouble()).toList())
            .where((row) => row.length == 4)
            .toList(growable: false),
        labelX: _number(json['label_x']),
        labelY: _number(json['label_y']),
      );
}

/// 天球投影（World Coordinate System），同时被在线解算和本地解算产出。
class Wcs {
  const Wcs({
    required this.width,
    required this.height,
    required this.crval1,
    required this.crval2,
    required this.crpix1,
    required this.crpix2,
    required this.cd11,
    required this.cd12,
    required this.cd21,
    required this.cd22,
    this.sipA = const {},
    this.sipB = const {},
    this.sipAP = const {},
    this.sipBP = const {},
  });

  final int width;
  final int height;
  final double crval1;
  final double crval2;
  final double crpix1;
  final double crpix2;
  final double cd11;
  final double cd12;
  final double cd21;
  final double cd22;

  /// SIP 正变换系数：键是 `(p, q)`，对应 `u^p·v^q` 项，`u = x+1-crpix1`。
  ///
  /// 只有二阶及以上的项——一阶项已经并进 CD 矩阵。手机广角镜头的桶形畸变
  /// 在像面边上能到十几像素，纯 TAN 会让标注和星座线整体歪掉；这个多项式
  /// 就是补那一段的。astrometry.net 回来的 WCS 里本来就带它。
  final Map<(int, int), double> sipA;
  final Map<(int, int), double> sipB;

  /// SIP 逆变换系数（astrometry.net 的 AP/BP）。没有就靠迭代求逆。
  final Map<(int, int), double> sipAP;
  final Map<(int, int), double> sipBP;

  bool get hasSip => sipA.isNotEmpty || sipB.isNotEmpty;

  /// 去掉曲率项的同一份坐标。
  Wcs get withoutSip => hasSip
      ? Wcs(
          width: width,
          height: height,
          crval1: crval1,
          crval2: crval2,
          crpix1: crpix1,
          crpix2: crpix2,
          cd11: cd11,
          cd12: cd12,
          cd21: cd21,
          cd22: cd22,
        )
      : this;

  /// 换上新的曲率项。
  Wcs withSip({
    Map<(int, int), double>? a,
    Map<(int, int), double>? b,
    Map<(int, int), double>? inverseA,
    Map<(int, int), double>? inverseB,
  }) =>
      Wcs(
        width: width,
        height: height,
        crval1: crval1,
        crval2: crval2,
        crpix1: crpix1,
        crpix2: crpix2,
        cd11: cd11,
        cd12: cd12,
        cd21: cd21,
        cd22: cd22,
        sipA: a ?? sipA,
        sipB: b ?? sipB,
        sipAP: inverseA ?? sipAP,
        sipBP: inverseB ?? sipBP,
      );

  static double _sipValue(
    Map<(int, int), double> coefficients,
    double u,
    double v,
  ) {
    var sum = 0.0;
    coefficients.forEach((key, value) {
      sum += value * math.pow(u, key.$1) * math.pow(v, key.$2);
    });
    return sum;
  }

  /// 系数在像素侧的量纲是「像素 / 像素^(p+q)」，缩放像面时要同步换算。
  static Map<(int, int), double> _scaleSip(
    Map<(int, int), double> coefficients,
    double scaleX,
    double scaleY,
  ) {
    if (coefficients.isEmpty) return coefficients;
    final scaled = <(int, int), double>{};
    coefficients.forEach((key, value) {
      scaled[key] = value /
          (math.pow(scaleX, key.$1 - 1) * math.pow(scaleY, key.$2));
    });
    return scaled;
  }

  static List<List<double>>? _sipToJson(Map<(int, int), double> coefficients) =>
      coefficients.isEmpty
          ? null
          : [
              for (final entry in coefficients.entries)
                [entry.key.$1.toDouble(), entry.key.$2.toDouble(), entry.value],
            ];

  static Map<(int, int), double> _sipFromJson(Object? value) {
    if (value is! List) return const {};
    final result = <(int, int), double>{};
    for (final item in value) {
      if (item is! List || item.length < 3) continue;
      final p = (item[0] as num).toInt();
      final q = (item[1] as num).toInt();
      final coefficient = (item[2] as num).toDouble();
      if (coefficient.isFinite) result[(p, q)] = coefficient;
    }
    return result;
  }

  /// 由像素坐标构造：给定中心天球坐标和每个像素的角尺度（度/像素），
  /// 生成无旋转、无扭曲的 CD 矩阵。本地解算器求出旋转角后走这里。
  factory Wcs.fromPixels({
    required int width,
    required int height,
    required double centerRa,
    required double centerDec,
    required double degreesPerPixel,
    double rotationRadians = 0,
  }) {
    final scale = degreesPerPixel;
    final cosRotation = math.cos(rotationRadians);
    final sinRotation = math.sin(rotationRadians);
    // 图像坐标 y 轴向下，而天球 eta 轴向北、xi 轴向东，所以零旋转时
    // CD 矩阵是 -s·I：向右是西（赤经减小），向下是南（赤纬减小）。
    return Wcs(
      width: width,
      height: height,
      crval1: centerRa,
      crval2: centerDec,
      crpix1: (width + 1) / 2,
      crpix2: (height + 1) / 2,
      cd11: -scale * cosRotation,
      cd12: -scale * sinRotation,
      cd21: scale * sinRotation,
      cd22: -scale * cosRotation,
    );
  }

  double get determinant => cd11 * cd22 - cd12 * cd21;

  double get arcsecPerPixel =>
      3600 * math.sqrt((cd11 * cd22 - cd12 * cd21).abs());

  /// 视场对角线尺度（度），用于展示“这张照片拍了多大的天区”。
  double get fieldOfViewDegrees {
    final (raLeft, decTop) = pixelToWorld(0, 0);
    final (raRight, decBottom) = pixelToWorld(width.toDouble(), height.toDouble());
    return angularSeparationDegrees(raLeft, decTop, raRight, decBottom);
  }

  /// 把这份坐标换算到另一个像素尺寸的像面上。
  ///
  /// 在线解算要过这一步：astrometry.net 可能先把上传的图缩小再认星（上传时
  /// 的 `downsample_factor`），回来的 NAXIS 和 CRPIX/CD 就都是缩小那一帧的。
  /// 尺寸不一样**不是错误**——按比例换算过来即可。丢掉不换算的话，一次已经
  /// 成功的在线解算会被整条丢弃，用户看到的就是「交给在线服务也算不出来」。
  ///
  /// 换算是按像素中心对齐的（FITS 的 CRPIX 是 1 基、以像素中心为原点），
  /// 所以 CRPIX 走的是 `(c-0.5)·k+0.5`，不是直接乘 k。
  Wcs rescaledTo(int targetWidth, int targetHeight) {
    if (targetWidth == width && targetHeight == height) return this;
    final scaleX = targetWidth / width;
    final scaleY = targetHeight / height;
    return Wcs(
      width: targetWidth,
      height: targetHeight,
      crval1: crval1,
      crval2: crval2,
      crpix1: (crpix1 - 0.5) * scaleX + 0.5,
      crpix2: (crpix2 - 0.5) * scaleY + 0.5,
      // 像面变大，每个像素对应的天球角度就变小，所以是除不是乘。
      cd11: cd11 / scaleX,
      // CD 的列对应像素坐标的两个方向：第 2 列（cd12/cd22 里的 y 分量）
      // 跟 scaleY 走，不是 scaleX。宽高比不变时两者相同，一旦被非等比
      // 缩放（拼图、裁切后再缩放）就会差出可见的旋转误差。
      cd12: cd12 / scaleY,
      cd21: cd21 / scaleX,
      cd22: cd22 / scaleY,
      sipA: _scaleSip(sipA, scaleX, scaleY),
      sipB: _scaleSip(sipB, scaleX, scaleY),
      sipAP: _scaleSip(sipAP, scaleX, scaleY),
      sipBP: _scaleSip(sipBP, scaleX, scaleY),
    );
  }

  /// 在给定像素位置，天球北方向对应的图像方向（单位向量，y 轴向下）。
  /// 旋转过的照片用它来画 N 指示，不能假定北就是图像正上方。
  (double, double) northDirectionAt(double x, double y) {
    final (ra, dec) = pixelToWorld(x, y);
    // 沿赤纬增加一个极小量，换算回像素，就是北向的像素方向。
    final stepDegrees = math.max(arcsecPerPixel / 3600 * 4, 0.0005);
    final (northX, northY) = worldToPixel(ra, dec + stepDegrees);
    return _normalize(northX - x, northY - y);
  }

  /// 在给定像素位置，天球东方向对应的图像方向（单位向量，y 轴向下）。
  (double, double) eastDirectionAt(double x, double y) {
    final (ra, dec) = pixelToWorld(x, y);
    final stepDegrees = math.max(arcsecPerPixel / 3600 * 4, 0.0005) /
        math.max(math.cos(dec * math.pi / 180).abs(), 1e-3);
    final (eastX, eastY) = worldToPixel(ra + stepDegrees, dec);
    return _normalize(eastX - x, eastY - y);
  }

  static (double, double) _normalize(double dx, double dy) {
    final length = math.sqrt(dx * dx + dy * dy);
    if (length <= 0 || !length.isFinite) return (0, -1);
    return (dx / length, dy / length);
  }

  (double, double) get imageCenter =>
      pixelToWorld((width - 1) / 2, (height - 1) / 2);

  (double, double) pixelToWorld(double x, double y) {
    const radians = math.pi / 180;
    var u = x + 1 - crpix1;
    var v = y + 1 - crpix2;
    if (hasSip) {
      // A、B 都必须在**同一组** (u, v) 上求值，不能先改 u 再拿新 u 算 B。
      final correctionU = _sipValue(sipA, u, v);
      final correctionV = _sipValue(sipB, u, v);
      u += correctionU;
      v += correctionV;
    }
    final xi = (cd11 * u + cd12 * v) * radians;
    final eta = (cd21 * u + cd22 * v) * radians;
    final rho = math.sqrt(xi * xi + eta * eta);
    if (rho == 0) return (crval1 % 360, crval2);
    final c = math.atan(rho);
    final ra0 = crval1 * radians;
    final dec0 = crval2 * radians;
    final dec = math.asin(
      math.cos(c) * math.sin(dec0) +
          eta * math.sin(c) * math.cos(dec0) / rho,
    );
    final ra = ra0 +
        math.atan2(
          xi * math.sin(c),
          rho * math.cos(dec0) * math.cos(c) -
              eta * math.sin(dec0) * math.sin(c),
        );
    return ((ra / radians) % 360, dec / radians);
  }

  (double, double) worldToPixel(double ra, double dec) {
    const radians = math.pi / 180;
    final ra0 = crval1 * radians;
    final dec0 = crval2 * radians;
    final targetRa = ra * radians;
    final targetDec = dec * radians;
    final deltaRa = wrapRadians(targetRa - ra0);
    final denominator = math.sin(dec0) * math.sin(targetDec) +
        math.cos(dec0) * math.cos(targetDec) * math.cos(deltaRa);
    if (denominator <= 0) return (-1e9, -1e9);
    final xi = math.cos(targetDec) * math.sin(deltaRa) / denominator / radians;
    final eta = (math.cos(dec0) * math.sin(targetDec) -
            math.sin(dec0) * math.cos(targetDec) * math.cos(deltaRa)) /
        denominator /
        radians;
    final dx = (cd22 * xi - cd12 * eta) / determinant;
    final dy = (-cd21 * xi + cd11 * eta) / determinant;
    // dx、dy 是「没有曲率时应该在的像素偏移」。SIP 是像素侧的修正，
    // 所以要反解 u + A(u,v) = dx：给了 AP/BP 就直接用，没给就迭代收敛
    // （二阶多项式的迭代收敛很快，5 次足够到 1e-3 像素）。
    var u = dx;
    var v = dy;
    if (hasSip) {
      if (sipAP.isNotEmpty || sipBP.isNotEmpty) {
        u = dx + _sipValue(sipAP, dx, dy);
        v = dy + _sipValue(sipBP, dx, dy);
      } else {
        for (var iteration = 0; iteration < 6; iteration++) {
          final nextU = dx - _sipValue(sipA, u, v);
          final nextV = dy - _sipValue(sipB, u, v);
          final converged = (nextU - u).abs() < 1e-4 && (nextV - v).abs() < 1e-4;
          u = nextU;
          v = nextV;
          if (converged) break;
        }
      }
    }
    return (crpix1 + u - 1, crpix2 + v - 1);
  }

  Map<String, Object?> toJson() => {
        'width': width,
        'height': height,
        'crval1': crval1,
        'crval2': crval2,
        'crpix1': crpix1,
        'crpix2': crpix2,
        'cd11': cd11,
        'cd12': cd12,
        'cd21': cd21,
        'cd22': cd22,
        if (hasSip) 'sip_a': _sipToJson(sipA),
        if (hasSip) 'sip_b': _sipToJson(sipB),
        if (sipAP.isNotEmpty) 'sip_ap': _sipToJson(sipAP),
        if (sipBP.isNotEmpty) 'sip_bp': _sipToJson(sipBP),
      };

  static Wcs fromJson(Map<String, Object?> json) => Wcs(
        width: (_nullableNumber(json['width']) ?? 0).round(),
        height: (_nullableNumber(json['height']) ?? 0).round(),
        crval1: _number(json['crval1']),
        crval2: _number(json['crval2']),
        crpix1: _number(json['crpix1']),
        crpix2: _number(json['crpix2']),
        cd11: _number(json['cd11']),
        cd12: _number(json['cd12']),
        cd21: _number(json['cd21']),
        cd22: _number(json['cd22']),
        sipA: _sipFromJson(json['sip_a']),
        sipB: _sipFromJson(json['sip_b']),
        sipAP: _sipFromJson(json['sip_ap']),
        sipBP: _sipFromJson(json['sip_bp']),
      );

  /// 解析 FITS 头（astrometry.net 的 wcs_file 接口返回）。
  static Wcs parseFitsHeader(List<int> bytes) {
    final values = <String, String>{};
    var offset = 0;
    var ended = false;
    final asciiText = String.fromCharCodes(
      bytes.map((byte) => byte < 128 ? byte : 32),
    );
    while (offset + 80 <= asciiText.length && !ended) {
      final card = asciiText.substring(offset, offset + 80);
      offset += 80;
      final key = card.substring(0, 8).trim();
      if (key == 'END') {
        ended = true;
      } else if (card.substring(8, 10) == '= ') {
        values[key] = card.substring(10, 80).split('/').first.trim();
      }
    }
    if (!ended) throw FormatException(t('星图解算没有返回有效 FITS 天球坐标。'));
    double number(String key) {
      final raw = values[key]?.replaceAll('D', 'E');
      final value = raw == null ? null : double.tryParse(raw);
      if (value == null || !value.isFinite) {
        throw FormatException(t('解算结果缺少有效的 {0}。', [key]));
      }
      return value;
    }

    // 尺寸优先看 `IMAGEW` / `IMAGEH`，而不是 `NAXIS1` / `NAXIS2`。
    //
    // 这不是「兼容两种写法」，是**nova 给的就是前者**：它的 wcs_file 是一份
    // 「minimal header」，里面 `NAXIS = 0`，压根没有 NAXIS1/NAXIS2，尺寸只有
    // IMAGEW/IMAGEH 两个自定义键。实测一份真实返回（Job 17108772）：
    //
    //     NAXIS   = 0
    //     IMAGEW  = 763
    //     IMAGEH  = 1200
    //
    // 原来只认 NAXIS1/NAXIS2，于是**在线解算成功也读不回来**：解析在最后一步
    // 抛 FormatException，用户看到的是「在线解算未能完成」加一个空结果，而
    // astrometry.net 的页面上明明写着 Success。两份报告都撞在这一行上。
    //
    // SIP 系数（A_*/B_* 与逆变换 AP_*/BP_*）以前是按设计丢掉的，理由是「几
    // 角秒量级、比质心误差还小」。那只对窄视场成立：实测一张 83° 视场的手机
    // 广角照片，不带 SIP 的 TAN 模型星点残差中位 12′、边角最大 42′，标注会
    // 整体歪掉；把二阶 SIP 用上之后中位降到 1.8′。所以现在照读。
    final width =
        int.tryParse(values['IMAGEW'] ?? '') ?? int.tryParse(values['NAXIS1'] ?? '');
    final height =
        int.tryParse(values['IMAGEH'] ?? '') ?? int.tryParse(values['NAXIS2'] ?? '');
    if (width == null || height == null) throw FormatException(t('解算结果缺少有效图像尺寸。'));

    /// 一组 SIP 多项式系数。键是 `(p, q)`，对应 `u^p·v^q` 项；一阶项并进 CD。
    Map<(int, int), double> sipTerms(String axis) {
      final order = int.tryParse(values['${axis}_ORDER'] ?? '') ?? 3;
      final terms = <(int, int), double>{};
      for (var p = 0; p <= order; p++) {
        for (var q = 0; p + q <= order; q++) {
          if (p + q < 2) continue;
          final raw = values['${axis}_${p}_$q']?.replaceAll('D', 'E');
          final value = raw == null ? null : double.tryParse(raw);
          if (value != null && value != 0 && value.isFinite) {
            terms[(p, q)] = value;
          }
        }
      }
      return terms;
    }

    return Wcs(
      width: width,
      height: height,
      crval1: number('CRVAL1'),
      crval2: number('CRVAL2'),
      crpix1: number('CRPIX1'),
      crpix2: number('CRPIX2'),
      cd11: number('CD1_1'),
      cd12: number('CD1_2'),
      cd21: number('CD2_1'),
      cd22: number('CD2_2'),
      sipA: sipTerms('A'),
      sipB: sipTerms('B'),
      sipAP: sipTerms('AP'),
      sipBP: sipTerms('BP'),
    );
  }
}

/// 一类太阳系天体。
///
/// 分出来只有一个理由：**图上要用不同的记号**。行星和矮行星算一类，彗星和小行星
/// 算另一类——前者的视面在手机照片上完全分辨不出来（木星冲日也才 49″），记号只能
/// 表示「它在这儿」；后者的位置来自另一份根数表（构建时抓的小天体目录，不是那张
/// 近似行星根数表），精度和时效都不一样。两类混着画，用户就没法从图上判断哪个记号
/// 代表哪条判据。
enum BodyKind {
  planet('行星'),
  dwarfPlanet('矮行星'),
  asteroid('小行星'),
  comet('彗星');

  const BodyKind(this.label);

  /// 中文类别名，报告里直接写。
  final String label;

  /// 行星和矮行星画同一种记号，理由见类注释。
  bool get isMajorPlanet => this == BodyKind.planet || this == BodyKind.dwarfPlanet;

  static BodyKind parse(String? raw) {
    for (final kind in BodyKind.values) {
      if (kind.name == raw) return kind;
    }
    return BodyKind.planet;
  }
}

/// 一颗疑似运动天体：星历说它在这儿，图上这儿也真有一颗星表解释不了的亮点。
///
/// 「疑似」两个字是认真的：判据是「星表在这一带没有星」＋「星历位置对得上
/// 一颗检出」，两条都成立才写出来。行星的视面、星历近似根数本身的误差、解算
/// 带来的尺度误差都会让位置差出角分量级，所以 [separationArcsec] 要跟着结论
/// 一起呈现，让用户自己看得见这份不确定有多宽。
class MovingBodySuspicion {
  const MovingBodySuspicion({
    required this.name,
    required this.ra,
    required this.dec,
    required this.x,
    required this.y,
    required this.separationArcsec,
    this.magnitude,
    this.distanceAu,
    this.discDiameterArcsec,
    this.kind = BodyKind.planet,
    this.detected = true,
    this.magnitudeIsRough = false,
    this.catalogBuilt,
    this.moonScene = false,
  });

  /// 中文名，直接给用户看（「木星」「灶神星」）。
  final String name;

  /// 哪一类天体，决定图上用哪个记号。
  final BodyKind kind;

  /// 星历给出的位置。
  final double ra;
  final double dec;

  /// 那颗亮点在图上的像素位置。
  final double x;
  final double y;

  /// 亮点和星历位置差了多少角秒。
  final double separationArcsec;

  /// 亮点的星等。没有星等零点时为 null——宁可空着，也不报一个没有绝对含义的
  /// 仪器星等。
  final double? magnitude;

  /// 星历给的地心距离（天文单位）。
  final double? distanceAu;

  /// 星历给的视直径（角秒）。见 `moving.dart` 里 [PredictedBody] 的说明：
  /// 这一项目前恒为 null。
  final double? discDiameterArcsec;

  /// 图上到底有没有认出这颗天体。
  ///
  /// 为 false 时 [x]、[y] 是**星历预测**的位置，不是检出到的亮点：意思是「按星历
  /// 它就在这一带，但这张图上没能把它认出来」——通常是亮度不够。这种条目只进报告
  /// （说明「它今天在这儿，但拍不到」），**图上一个记号都不画**：画了就等于宣称
  /// 看见了，而这一条恰恰是「没看见」。
  final bool detected;

  /// [magnitude] 是不是只能当个大概。
  ///
  /// 彗星专用：MPC 的 k1 在八成彗星上填的是缺省值 4.0，用缺省值算出来的亮度可能
  /// 差好几等。这种数字照样参与「够不够亮」的筛选，但不写进报告——写出来就成了
  /// 一个看着精确、实际没有依据的数。
  final bool magnitudeIsRough;

  /// 小行星和彗星的位置来自哪一天构建的内置表（``YYYY-MM-DD``）。
  ///
  /// 行星那条路不用：那张近似根数表是写在代码里的，年年一样。内置小天体表不一样
  /// ——它在构建的那一天抓一次 JPL 的根数，之后就不再变。表越旧，算出来的位置越
  /// 偏（实测谷神星三年偏 20 角分），所以这个日期要跟着结论一起给出去，用户才
  /// 判断得出「该不该信」。
  final String? catalogBuilt;

  /// 月面链路：没有星点解算的 WCS，位置靠月盘半径与亮面方向核对，不是像素
  /// 级重合。界面据此换一种说法，免得写成「和星历差几角秒」。
  final bool moonScene;

  Map<String, Object?> toJson() => {
        'name': name,
        'ra_deg': ra,
        'dec_deg': dec,
        'x': x,
        'y': y,
        'separation_arcsec': separationArcsec,
        'magnitude': magnitude,
        'distance_au': distanceAu,
        'disc_diameter_arcsec': discDiameterArcsec,
        'kind': kind.name,
        'detected': detected,
        'magnitude_is_rough': magnitudeIsRough,
        'catalog_built': catalogBuilt,
        'moon_scene': moonScene,
      };

  /// 从历史记录里读回来。
  ///
  /// 必须存也必须读：这条结论依赖拍摄时刻，而从历史里重新打开一条记录时，
  /// 手头只有存下来的这张预览图（上面没有 EXIF），重新推是推不出来的。
  /// 老记录里没有这个键，读出来就是空的。
  static MovingBodySuspicion fromJson(Map<String, Object?> json) =>
      MovingBodySuspicion(
        name: json['name'] as String? ?? t('未命名'),
        ra: _number(json['ra_deg']),
        dec: _number(json['dec_deg']),
        x: _number(json['x']),
        y: _number(json['y']),
        separationArcsec: _number(json['separation_arcsec']),
        magnitude: _nullableNumber(json['magnitude']),
        distanceAu: _nullableNumber(json['distance_au']),
        discDiameterArcsec: _nullableNumber(json['disc_diameter_arcsec']),
        // 老记录里没有这几个键。缺省按「行星 ＋ 真的认出来了」读，这样一条
        // 2026 年以前存下的「木星」不会突然变成「没认出」。
        kind: BodyKind.parse(json['kind'] as String?),
        detected: json['detected'] != false,
        magnitudeIsRough: json['magnitude_is_rough'] == true,
        catalogBuilt: json['catalog_built'] as String?,
        moonScene: json['moon_scene'] == true,
      );
}

/// 天区解算的最终产出，附带匹配星表和测光标定。
class SolveResult {
  const SolveResult({
    required this.centerRa,
    required this.centerDec,
    required this.arcsecPerPixel,
    required this.namedStars,
    required this.deepSkyObjects,
    required this.matchedStars,
    required this.magnitudeZeroPoint,
    required this.magnitudeScatter,
    required this.catalogWarning,
    this.source = SolveSource.online,
    this.fieldOfViewDegrees = 0,
    this.constellations = const [],
    this.constellationFigures = const [],
    this.wcs,
    this.rotationDegrees = 0,
    this.matchedCount = 0,
    this.movingBodies = const [],
    this.primaryDeepSky,
  });

  final double centerRa;
  final double centerDec;
  final double arcsecPerPixel;
  final List<SkyObject> namedStars;
  final List<SkyObject> deepSkyObjects;
  final List<GaiaMatch> matchedStars;
  final double? magnitudeZeroPoint;
  final double? magnitudeScatter;
  final String? catalogWarning;

  /// 结果来自 APP 本地解算还是 astrometry.net，UI 上要如实区分。
  final SolveSource source;

  /// 视场对角线尺度（度）。
  final double fieldOfViewDegrees;

  /// 视场内出现的星座名称（按视场内亮星数量排序）。
  final List<String> constellations;

  /// 视场内星座连线的像素坐标，已经过 WCS 投影和裁剪，可以直接画。
  final List<ConstellationFigure> constellationFigures;

  /// 保留原始 WCS，供叠加星座连线、画方向指示和比例尺使用。
  final Wcs? wcs;

  /// 图像的旋转角（度），0 表示北向上。
  final double rotationDegrees;

  /// 与星表成功匹配的星数，用于展示解算质量。
  final int matchedCount;

  /// 疑似运动天体（行星、彗星、小行星）。
  ///
  /// 只在拍到了拍摄时刻、并且星历位置附近真有一颗星表解释不了的亮点时才有
  /// 内容。没有时刻就是空的——位置随日期变，没有日期就没有判据可说。
  final List<MovingBodySuspicion> movingBodies;

  /// 模型挑出来的「这张照片拍的是哪个深空天体」，值是 [deepSkyObjects] 里某个
  /// 编号；没挑过或者没配模型时为 null。
  ///
  /// 为什么这件事交给模型：候选清单、坐标、角尺寸全是本机算出来的**测量**，
  /// 而「这些里面哪个才是主角」是个**判断**——它需要知道哪个名字是爱好者真会
  /// 说的。本机只能靠一张手写的常用名表去近似（`deepsky_names.dart`），那张表
  /// 覆盖不到「M45 和 IC 353 之间该选哪个」这类比较。模型知道 M45 是昴星团，
  /// 而 IC 353 大部分人没听说过，这正是它擅长的。
  ///
  /// 它只被允许**排序**，不允许增删：结果要能在 [deepSkyObjects] 里找到一模一
  /// 样的编号，否则整条回答作废（见 `ModelService.pickPrimaryDeepSky`）。测量
  /// 归本机、判断归模型，这条线不能松。
  final String? primaryDeepSky;

  static const empty = SolveResult(
    centerRa: 0,
    centerDec: 0,
    arcsecPerPixel: 0,
    namedStars: [],
    deepSkyObjects: [],
    matchedStars: [],
    magnitudeZeroPoint: null,
    magnitudeScatter: null,
    catalogWarning: null,
  );

  /// 把用户手动剔除的拉线候选过滤掉，报告和星表匹配都以过滤后的结果为准。
  SolveResult withoutRejected(List<DetectedStar> stars) {
    final rejected = stars.where((star) => star.isRejected).toList();
    if (rejected.isEmpty) return this;
    bool isRejected(SkyObject object) => rejected.any(
          (star) =>
              (star.x - object.x).abs() < 0.01 && (star.y - object.y).abs() < 0.01,
        );
    return SolveResult(
      centerRa: centerRa,
      centerDec: centerDec,
      arcsecPerPixel: arcsecPerPixel,
      namedStars: namedStars.where((object) => !isRejected(object)).toList(),
      deepSkyObjects: deepSkyObjects,
      matchedStars: matchedStars,
      magnitudeZeroPoint: magnitudeZeroPoint,
      magnitudeScatter: magnitudeScatter,
      catalogWarning: catalogWarning,
      source: source,
      fieldOfViewDegrees: fieldOfViewDegrees,
      constellations: constellations,
      constellationFigures: constellationFigures,
      wcs: wcs,
      rotationDegrees: rotationDegrees,
      matchedCount: matchedCount,
      movingBodies: movingBodies,
      primaryDeepSky: primaryDeepSky,
    );
  }

  /// 补上星座信息（以及顺带补好的深空天体角尺寸）。
  ///
  /// 在线解算只带回 WCS，星座名和连线是本机用目录算的，所以拿到结果之后
  /// 还要再装饰一道。不带 WCS 的结果原样返回——没有坐标就无从投影。
  SolveResult withConstellationDecoration(
    List<String> names,
    List<ConstellationFigure> figures, {
    List<SkyObject>? deepSkyObjects,
  }) =>
      SolveResult(
        centerRa: centerRa,
        centerDec: centerDec,
        arcsecPerPixel: arcsecPerPixel,
        namedStars: namedStars,
        deepSkyObjects: deepSkyObjects ?? this.deepSkyObjects,
        matchedStars: matchedStars,
        magnitudeZeroPoint: magnitudeZeroPoint,
        magnitudeScatter: magnitudeScatter,
        catalogWarning: catalogWarning,
        source: source,
        fieldOfViewDegrees: fieldOfViewDegrees,
        constellations: names,
        constellationFigures: figures,
        wcs: wcs,
        rotationDegrees: rotationDegrees,
        matchedCount: matchedCount,
        movingBodies: movingBodies,
        primaryDeepSky: primaryDeepSky,
      );

  /// 附上「画面里的亮星名字」。
  ///
  /// 这是本机星表给的：在线解算拿回来的坐标，一样要能标出天津四、辇道增七
  /// 这些名字。在线那条路原来只靠 SIMBAD 的写法（`* alf Cyg`），对不上内置
  /// 中文名，报告里「亮星」一栏就永远是空的。
  SolveResult withNamedStars(List<SkyObject> stars) => SolveResult(
        centerRa: centerRa,
        centerDec: centerDec,
        arcsecPerPixel: arcsecPerPixel,
        namedStars: stars,
        deepSkyObjects: deepSkyObjects,
        matchedStars: matchedStars,
        magnitudeZeroPoint: magnitudeZeroPoint,
        magnitudeScatter: magnitudeScatter,
        catalogWarning: catalogWarning,
        source: source,
        fieldOfViewDegrees: fieldOfViewDegrees,
        constellations: constellations,
        constellationFigures: constellationFigures,
        wcs: wcs,
        rotationDegrees: rotationDegrees,
        matchedCount: matchedCount,
        movingBodies: movingBodies,
        primaryDeepSky: primaryDeepSky,
      );

  /// 附上疑似运动天体的判定结果。
  ///
  /// 单独一步而不是塞进 [solve]：这件事需要拍摄时刻，而时刻是主 isolate 才有
  /// 的信息；而且在线解算拿回来的坐标同样要过这一道，放在 solve 里就只能覆盖
  /// 本机那条路。
  SolveResult withMovingBodies(List<MovingBodySuspicion> bodies) => SolveResult(
        centerRa: centerRa,
        centerDec: centerDec,
        arcsecPerPixel: arcsecPerPixel,
        namedStars: namedStars,
        deepSkyObjects: deepSkyObjects,
        matchedStars: matchedStars,
        magnitudeZeroPoint: magnitudeZeroPoint,
        magnitudeScatter: magnitudeScatter,
        catalogWarning: catalogWarning,
        source: source,
        fieldOfViewDegrees: fieldOfViewDegrees,
        constellations: constellations,
        constellationFigures: constellationFigures,
        wcs: wcs,
        rotationDegrees: rotationDegrees,
        matchedCount: matchedCount,
        movingBodies: bodies,
        primaryDeepSky: primaryDeepSky,
      );

  /// 附上模型挑出来的主体。
  SolveResult withPrimaryDeepSky(String name) => SolveResult(
        centerRa: centerRa,
        centerDec: centerDec,
        arcsecPerPixel: arcsecPerPixel,
        namedStars: namedStars,
        deepSkyObjects: deepSkyObjects,
        matchedStars: matchedStars,
        magnitudeZeroPoint: magnitudeZeroPoint,
        magnitudeScatter: magnitudeScatter,
        catalogWarning: catalogWarning,
        source: source,
        fieldOfViewDegrees: fieldOfViewDegrees,
        constellations: constellations,
        constellationFigures: constellationFigures,
        wcs: wcs,
        rotationDegrees: rotationDegrees,
        matchedCount: matchedCount,
        movingBodies: movingBodies,
        primaryDeepSky: name,
      );

  Map<String, Object?> toJson() => {
        'center_ra_deg': centerRa,
        'center_dec_deg': centerDec,
        'arcsec_per_pixel': arcsecPerPixel,
        'named_stars': namedStars.map((object) => object.toJson()).toList(),
        'deep_sky_objects': deepSkyObjects.map((object) => object.toJson()).toList(),
        'matched_stars': matchedStars.map((match) => match.toJson()).toList(),
        'magnitude_zero_point': magnitudeZeroPoint,
        'magnitude_scatter': magnitudeScatter,
        'catalog_warning': catalogWarning,
        'source': source.name,
        'field_of_view_degrees': fieldOfViewDegrees,
        'constellations': constellations,
        'constellation_figures':
            constellationFigures.map((figure) => figure.toJson()).toList(),
        'wcs': wcs?.toJson(),
        'rotation_degrees': rotationDegrees,
        'matched_count': matchedCount,
        'moving_bodies': movingBodies.map((body) => body.toJson()).toList(),
        'primary_deep_sky': primaryDeepSky,
      };

  static SolveResult fromJson(Map<String, Object?> json) => SolveResult(
        centerRa: _number(json['center_ra_deg']),
        centerDec: _number(json['center_dec_deg']),
        arcsecPerPixel: _number(json['arcsec_per_pixel']),
        namedStars: _objectList(json['named_stars'], SkyObject.fromJson),
        deepSkyObjects:
            _objectList(json['deep_sky_objects'], SkyObject.fromJson),
        matchedStars: _objectList(json['matched_stars'], GaiaMatch.fromJson),
        magnitudeZeroPoint: _nullableNumber(json['magnitude_zero_point']),
        magnitudeScatter: _nullableNumber(json['magnitude_scatter']),
        catalogWarning: json['catalog_warning'] as String?,
        source: SolveSource.values.firstWhere(
          (value) => value.name == json['source'],
          orElse: () => SolveSource.online,
        ),
        fieldOfViewDegrees: _number(json['field_of_view_degrees']),
        constellations: (json['constellations'] as List<Object?>? ?? const [])
            .whereType<String>()
            .toList(),
        constellationFigures: _objectList(
          json['constellation_figures'],
          ConstellationFigure.fromJson,
        ),
        wcs: json['wcs'] is Map
            ? Wcs.fromJson(Map<String, Object?>.from(json['wcs']! as Map))
            : null,
        rotationDegrees: _number(json['rotation_degrees']),
        matchedCount: (_nullableNumber(json['matched_count']) ?? 0).round(),
        movingBodies:
            _objectList(json['moving_bodies'], MovingBodySuspicion.fromJson),
        primaryDeepSky: json['primary_deep_sky'] as String?,
      );
}

/// 解算来源。UI 需要明确告诉用户“这是本机算出来的”还是“在线服务算出来的”。
enum SolveSource {
  local('本机离线解算'),
  online('Astrometry.net 在线解算');

  const SolveSource(this.label);

  final String label;
}

/// 用户配置的模型参数。
class ModelSettings {
  const ModelSettings({
    required this.baseUrl,
    required this.lightKey,
    required this.lightModel,
    required this.strongKey,
    required this.strongModel,
  });

  final String baseUrl;
  final String lightKey;
  final String lightModel;
  final String strongKey;
  final String strongModel;

  bool get hasAnyModel => lightKey.trim().isNotEmpty || strongKey.trim().isNotEmpty;
}

/// 拍摄元信息，尽量从图片里读出来；读不到时字段为空，不猜。
///
/// 目前真正用到、也真正会填的只有**时间**三件套（[timestamp]、
/// [timestampOffsetMinutes]、[timestampSource]）——算行星位置需要它。其余字段
/// 是预留的：读出来之前不填，也不为了让卡片好看而猜一个。
class CaptureMetadata {
  const CaptureMetadata({
    this.timestamp,
    this.timestampOffsetMinutes,
    this.timestampSource,
    this.iso,
    this.exposure,
    this.fNumber,
    this.focalLength,
    this.device,
  });

  /// 拍摄时间，ISO-8601，**不带时区**（`2026-10-15T21:34:07`）。
  /// 时区单独放在 [timestampOffsetMinutes] 里，因为 EXIF 的时间本来就没有。
  final String? timestamp;

  /// 上面那个时间相对 UTC 的偏移（分钟）。为空表示时区未知。
  final int? timestampOffsetMinutes;

  /// 时间是从哪儿来的，取值见 `CaptureTimeSource` 的名字。
  final String? timestampSource;

  final String? iso;
  final String? exposure;
  final String? fNumber;
  final String? focalLength;
  final String? device;

  bool get isEmpty => timestamp == null && device == null && exposure == null;

  Map<String, Object?> toJson() => {
        'timestamp': timestamp,
        'timestamp_offset_minutes': timestampOffsetMinutes,
        'timestamp_source': timestampSource,
        'iso': iso,
        'exposure': exposure,
        'f_number': fNumber,
        'focal_length': focalLength,
        'device': device,
      };

  static CaptureMetadata fromJson(Map<String, Object?> json) => CaptureMetadata(
        timestamp: json['timestamp'] as String?,
        timestampOffsetMinutes: (json['timestamp_offset_minutes'] as num?)
            ?.toInt(),
        timestampSource: json['timestamp_source'] as String?,
        iso: json['iso'] as String?,
        exposure: json['exposure'] as String?,
        fNumber: json['f_number'] as String?,
        focalLength: json['focal_length'] as String?,
        device: json['device'] as String?,
      );
}

/// 把角度归一到 (-π, π]。
double wrapRadians(double value) {
  while (value > math.pi) {
    value -= 2 * math.pi;
  }
  while (value < -math.pi) {
    value += 2 * math.pi;
  }
  return value;
}

/// 两点间的球面角距（度）。
double angularSeparationDegrees(
  double ra1,
  double dec1,
  double ra2,
  double dec2,
) {
  const radians = math.pi / 180;
  final deltaRa = wrapRadians((ra1 - ra2) * radians);
  final deltaDec = (dec1 - dec2) * radians;
  final a = math.pow(math.sin(deltaDec / 2), 2) +
      math.cos(dec1 * radians) *
          math.cos(dec2 * radians) *
          math.pow(math.sin(deltaRa / 2), 2);
  return 2 * math.asin(math.sqrt(a.clamp(0.0, 1.0))) / radians;
}

/// 赤经按小时/分/秒输出，天文爱好者更习惯这种写法。
String formatRa(double degrees) {
  final hours = ((degrees % 360) / 15);
  final h = hours.floor();
  final minutes = (hours - h) * 60;
  final m = minutes.floor();
  final seconds = (minutes - m) * 60;
  return '${h.toString().padLeft(2, '0')}h ${m.toString().padLeft(2, '0')}m ${seconds.toStringAsFixed(1)}s';
}

/// 赤纬按度/分/秒输出，带正负号。
String formatDec(double degrees) {
  final sign = degrees < 0 ? '-' : '+';
  final absolute = degrees.abs();
  final d = absolute.floor();
  final minutes = (absolute - d) * 60;
  final m = minutes.floor();
  final seconds = (minutes - m) * 60;
  return '$sign${d.toString().padLeft(2, '0')}° '
      '${m.toString().padLeft(2, '0')}′ '
      '${seconds.toStringAsFixed(1)}″';
}

/// 视场大小用“度”或“角分”展示，小于 1 度时换成角分更好读。
String formatFieldOfView(double degrees) {
  if (degrees <= 0) return t('未知');
  if (degrees < 1) return t('{0} 角分', [(degrees * 60).toStringAsFixed(1)]);
  return '${degrees.toStringAsFixed(2)}°';
}

double _number(Object? value) => _nullableNumber(value) ?? 0;

double? _nullableNumber(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

List<T> _objectList<T>(Object? value, T Function(Map<String, Object?>) fromJson) {
  if (value is! List) return <T>[];
  return value
      .whereType<Map<Object?, Object?>>()
      .map((item) => fromJson(Map<String, Object?>.from(item)))
      .toList(growable: false);
}
