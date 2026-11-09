import 'dart:math' as math;

import 'live_sky.dart';
import 'solver.dart';

/// 把「实时星图此刻的相机姿态 + 位置 + 时间」换算成解算器的拍摄指向先验。
///
/// 这是 v0.6.0 的接线点：实时星图本来就知道手机正对着哪片天（IMU + 磁力计，
/// 经 EKF/用户校准修正），拍照时把这一刻的姿态冻下来，解算器就不用再全天盲搜。
/// 只做纯数学，不碰传感器和 UI，方便单测。
///
/// 参数：
/// - [basis]：拍摄瞬间的相机姿态（见 [LiveCameraBasis]）；
/// - [latitudeDegrees]、[localSiderealDegrees]：当地纬度与恒星时，用来做
///   ENU ↔ 赤道坐标换算；没有定位就算不出中心方向，返回 null；
/// - [centerRadiusDegrees]：指向的置信半径。磁力计绝对指向通常几度以内，
///   默认 5°；测试里给多少就用多少。
/// - [horizontalFovDegrees]、[imageWidth]、[imageHeight]：画幅信息。给了就
///   顺便估算对角线视场；不给也没关系——先验只给中心+滚转时解算器会自己
///   在场景允许的范围里搜视场（实测 83° 照片仍能解出，只是慢几秒）。
/// - [fovTolerance]：视场估计的相对误差，默认 15%。
SkyPrior? priorFromLiveCamera({
  required LiveCameraBasis basis,
  required double latitudeDegrees,
  required double localSiderealDegrees,
  double centerRadiusDegrees = 5.0,
  double? horizontalFovDegrees,
  int? imageWidth,
  int? imageHeight,
  double fovTolerance = 0.15,
}) {
  final forward = basis.forward.normalized();
  if (forward.length <= 0) return null;
  final centre = enuToEquatorial(
    enu: forward,
    latitudeDegrees: latitudeDegrees,
    localSiderealDegrees: localSiderealDegrees,
  );
  if (!centre.raDegrees.isFinite || !centre.decDegrees.isFinite) return null;

  // 天球北在画面中心处的切向方向：指向天极的切向（对 forward 正交化）。
  final pole = _poleEnu(latitudeDegrees);
  var northTangent = pole - forward * pole.dot(forward);
  if (northTangent.length < 1e-6) {
    // 正对天极：北向没有定义，滚转随便给，视场搜索仍能收敛。
    return SkyPrior(
      centerRa: centre.raDegrees % 360,
      centerDec: centre.decDegrees,
      radiusDegrees: centerRadiusDegrees,
      fieldOfViewDegrees: _diagonalFov(
        horizontalFovDegrees,
        imageWidth,
        imageHeight,
      ),
      fieldOfViewTolerance: fovTolerance,
    );
  }
  northTangent = northTangent.normalized();
  final eastTangent = forward.cross(northTangent).normalized();
  final screenUp = basis.up - forward * basis.up.dot(forward);
  if (screenUp.length < 1e-6) return null;
  final up = screenUp.normalized();
  // Wcs.fromPixels 的 rotationRadians：画面「上」相对天球北、向天球东为正。
  final roll = math.atan2(up.dot(eastTangent), up.dot(northTangent));
  return SkyPrior(
    centerRa: centre.raDegrees % 360,
    centerDec: centre.decDegrees,
    radiusDegrees: centerRadiusDegrees,
    rollRadians: roll,
    fieldOfViewDegrees: _diagonalFov(
      horizontalFovDegrees,
      imageWidth,
      imageHeight,
    ),
    fieldOfViewTolerance: fovTolerance,
  );
}

/// 天极在 ENU 里的方向（与当地纬度有关，和恒星时无关）。
LiveVec3 _poleEnu(double latitudeDegrees) {
  final latitude = latitudeDegrees * math.pi / 180;
  return LiveVec3(0, math.cos(latitude), math.sin(latitude)).normalized();
}

/// 水平视场 → 画面对角线视场。
///
/// 相机预览的 FOV 和成片画幅可能不同，所以这个值只作为「估算 + 容差」用；
/// 拿不到画幅就返回 null，让解算器自己搜。
double? _diagonalFov(
  double? horizontalFovDegrees,
  int? imageWidth,
  int? imageHeight,
) {
  if (horizontalFovDegrees == null ||
      !horizontalFovDegrees.isFinite ||
      horizontalFovDegrees <= 0) {
    return null;
  }
  final width = imageWidth?.toDouble();
  final height = imageHeight?.toDouble();
  final aspect = (width == null || height == null || width <= 0 || height <= 0)
      ? 4 / 3
      : height / width;
  final half = horizontalFovDegrees * math.pi / 360;
  final diagonalHalf = math.atan(math.sqrt(1 + aspect * aspect) * math.tan(half));
  return diagonalHalf * 360 / math.pi;
}
