import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;
import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';

import '../../../../core/widgets/image_viewer_tools.dart';
import '../../data/toolbox_image_source.dart';
import '../../logic/color_analysis.dart';
import '../../logic/geometry.dart';
import '../../logic/image_filters.dart';
import '../../logic/image_ops.dart';
import '../widgets/image_job.dart';

/// 看图页底部的工具，顺序就是工具栏上的顺序。
enum ViewerTool {
  original,
  gray,
  levels,
  blur,
  temperature,
  mirror,
  grid,
  perspective,
  color,
  measure,
}

/// 冷暖分布的面积占比（0–1，合计为 1）。
typedef ViewerTemperatureShares = ({double warm, double cool, double neutral});

/// 换掉画面像素的处理，同一时间只有一种。
enum ViewerFilter { none, gray, levels, blur, temperature }

/// 点画面时做的事，同一时间只有一种。
enum ViewerTapMode { color, measure, perspective }

/// 构图线，可以同时打开几种。
enum ViewerGridLine { nine, quarters, diagonal }

/// 看图页的工具状态。
///
/// - 灰度、明度色阶、眯眼模糊、冷暖分布互斥，「原图」把所有工具都关掉；
/// - 镜像和构图网格可以和它们叠加；
/// - 取色、比例测量和透视辅助都靠点画面，同一时间只开一个；透视辅助的灭点还可以按住拖动；
/// - 翻到别的图时工具保持打开，取色点、测量线清掉，灭点回到默认位置（它们属于那一张图）。
///
/// 色阶、模糊和冷暖在后台算，只算最后一次请求，结果按「哪张图 + 哪种处理 + 参数」缓存。
class ViewerToolsController extends ChangeNotifier {
  ViewerToolsController() {
    _job = LatestImageJob<_FilterRequest, ViewerTemperatureShares?>(
      run: _process,
      onResult: (request, result) {
        _store(request.key, result.image, result.info);
        if (_pending == request.key) {
          _pending = null;
        }
        _notify();
      },
      onError: (_) {
        _pending = null;
        _failed = true;
        _notify();
      },
    );
  }

  static const levelOptions = <int>[2, 3, 5];
  static const blurOptions = <int>[3, 6, 9];
  static const _cacheSize = 8;

  /// 手指离灭点多近算按住了它（屏幕上的长度）。比灭点圆点大一圈，好抓。
  static const double grabReach = 56;

  late final LatestImageJob<_FilterRequest, ViewerTemperatureShares?> _job;
  bool _disposed = false;

  ViewerFilter _filter = ViewerFilter.none;
  int _levels = 3;
  int _blurLevel = 6;
  int _neutralChroma = kDefaultNeutralChroma;
  bool _keepShading = true;
  bool _mirrorX = false;
  bool _mirrorY = false;
  final Set<ViewerGridLine> _grid = <ViewerGridLine>{};
  ViewerTapMode? _tapMode;
  ViewerTool? _focus;

  ImageViewerItem? _item;
  ui.Image? _source;
  int _imageVersion = 0;
  Future<ArtImageData?>? _data;
  Future<ArtImageData?>? _work;
  bool _failed = false;
  String? _pending;
  final LinkedHashMap<String, ui.Image> _results =
      LinkedHashMap<String, ui.Image>();
  final Map<String, ViewerTemperatureShares> _shares =
      <String, ViewerTemperatureShares>{};

  /// 当前图最近显示过的那张冷暖图。调参数时新的一张还没算好，先留着它，画面不会闪回原图。
  String? _shownTemperature;

  Offset? _pickAt;
  RgbColor? _picked;
  final List<Offset> _measure = <Offset>[];
  int _vanishingCount = 1;
  List<Offset> _vanishing = defaultVanishingPoints(1);
  int? _dragging;
  Offset _grabOffset = Offset.zero;

  ViewerFilter get filter => _filter;
  int get levels => _levels;
  int get blurLevel => _blurLevel;

  /// 冷暖分布：色度低于这个值的颜色算中性灰。
  int get neutralChroma => _neutralChroma;

  /// 冷暖分布：冷暖图是否随原图的明暗深浅变化。
  bool get keepShading => _keepShading;
  bool get mirrorX => _mirrorX;
  bool get mirrorY => _mirrorY;
  Set<ViewerGridLine> get grid => UnmodifiableSetView(_grid);
  ViewerTapMode? get tapMode => _tapMode;

  /// 设置行当前显示哪个工具的选项。
  ViewerTool? get focus => _focus;
  ImageViewerItem? get item => _item;

  /// 透视辅助：一点、两点还是三点透视。
  int get vanishingCount => _vanishingCount;

  /// 灭点（相对图片 0–1，未镜像时的位置），前两个在同一条视平线上。
  List<Offset> get vanishingPoints =>
      List<Offset>.unmodifiable(_vanishing.take(_vanishingCount));

  /// 正被手指拖着的灭点，没有在拖时为 null。
  int? get draggingVanishing => _dragging;

  /// 当前图的冷暖面积占比，还没算好时为 null。调参数期间是上一张冷暖图的占比。
  ViewerTemperatureShares? get temperatureShares {
    final item = _item;
    final key = item == null ? null : _resultKey(item);
    if (key == null || _filter != ViewerFilter.temperature) {
      return null;
    }
    return _shares[key] ?? _shares[_shownTemperature];
  }

  /// 当前这张图的像素尺寸，加载完成前为 null。
  ui.Size? get imageSize => _source == null
      ? null
      : ui.Size(_source!.width.toDouble(), _source!.height.toDouble());

  /// 正在后台处理当前图。
  bool get processing => _pending != null;

  /// 当前图读不出像素（色阶、模糊、冷暖、取色用不了）。
  bool get failed => _failed;

  /// 取色点（相对图片 0–1，未镜像时的位置）与取到的颜色。
  Offset? get pickAt => _pickAt;
  RgbColor? get picked => _picked;

  /// 测量点（相对图片 0–1，未镜像时的位置），每两个点一段：A 段、B 段。
  List<Offset> get measurePoints => List<Offset>.unmodifiable(_measure);

  bool isActive(ViewerTool tool) => switch (tool) {
    ViewerTool.original =>
      _filter == ViewerFilter.none &&
          !_mirrorX &&
          !_mirrorY &&
          _grid.isEmpty &&
          _tapMode == null,
    ViewerTool.gray => _filter == ViewerFilter.gray,
    ViewerTool.levels => _filter == ViewerFilter.levels,
    ViewerTool.blur => _filter == ViewerFilter.blur,
    ViewerTool.temperature => _filter == ViewerFilter.temperature,
    ViewerTool.mirror => _mirrorX || _mirrorY,
    ViewerTool.grid => _grid.isNotEmpty,
    ViewerTool.perspective => _tapMode == ViewerTapMode.perspective,
    ViewerTool.color => _tapMode == ViewerTapMode.color,
    ViewerTool.measure => _tapMode == ViewerTapMode.measure,
  };

  /// 当前最相关的工具，「更多工具」据此打开工具箱里对应的那一个。
  ViewerTool? get leadTool {
    final focus = _focus;
    if (focus != null && isActive(focus)) {
      return focus;
    }
    for (final tool in ViewerTool.values.skip(1)) {
      if (isActive(tool)) {
        return tool;
      }
    }
    return null;
  }

  /// 点工具栏上的一项：没打开就打开并显示它的选项；打开着但选项没显示就显示选项；
  /// 选项正显示着就关掉它。
  void tap(ViewerTool tool) {
    if (tool == ViewerTool.original) {
      _filter = ViewerFilter.none;
      _mirrorX = false;
      _mirrorY = false;
      _grid.clear();
      _tapMode = null;
      _focus = null;
      _clearMarks();
      _refresh();
      return;
    }
    final active = isActive(tool);
    if (active && _focus != tool && tool != ViewerTool.gray) {
      _focus = tool;
      _notify();
      return;
    }
    if (active) {
      _turnOff(tool);
      _focus = null;
    } else {
      _turnOn(tool);
      _focus = tool == ViewerTool.gray ? null : tool;
    }
    _refresh();
  }

  void _turnOn(ViewerTool tool) {
    switch (tool) {
      case ViewerTool.gray:
        _filter = ViewerFilter.gray;
      case ViewerTool.levels:
        _filter = ViewerFilter.levels;
      case ViewerTool.blur:
        _filter = ViewerFilter.blur;
      case ViewerTool.temperature:
        _filter = ViewerFilter.temperature;
      case ViewerTool.mirror:
        _mirrorX = true;
      case ViewerTool.grid:
        _grid.add(ViewerGridLine.nine);
      case ViewerTool.perspective:
        _clearMarks();
        _tapMode = ViewerTapMode.perspective;
      case ViewerTool.color:
        _clearMarks();
        _tapMode = ViewerTapMode.color;
      case ViewerTool.measure:
        _clearMarks();
        _tapMode = ViewerTapMode.measure;
      case ViewerTool.original:
        break;
    }
  }

  void _turnOff(ViewerTool tool) {
    switch (tool) {
      case ViewerTool.gray ||
          ViewerTool.levels ||
          ViewerTool.blur ||
          ViewerTool.temperature:
        _filter = ViewerFilter.none;
      case ViewerTool.mirror:
        _mirrorX = false;
        _mirrorY = false;
      case ViewerTool.grid:
        _grid.clear();
      case ViewerTool.color || ViewerTool.measure || ViewerTool.perspective:
        _tapMode = null;
        _clearMarks();
      case ViewerTool.original:
        break;
    }
  }

  void setLevels(int value) {
    _levels = value;
    _refresh();
  }

  void setBlurLevel(int value) {
    _blurLevel = value;
    _refresh();
  }

  /// 冷暖分布的「中性灰范围」，和工具箱里的同一个参数。
  void setNeutralChroma(int value) {
    final next = value.clamp(kMinNeutralChroma, kMaxNeutralChroma);
    if (next == _neutralChroma) {
      return;
    }
    _neutralChroma = next;
    _refresh();
  }

  /// 冷暖分布的「保留明暗」。
  void setKeepShading(bool value) {
    if (value == _keepShading) {
      return;
    }
    _keepShading = value;
    _refresh();
  }

  void toggleMirror({required bool horizontal}) {
    if (horizontal) {
      _mirrorX = !_mirrorX;
    } else {
      _mirrorY = !_mirrorY;
    }
    _notify();
  }

  void toggleGrid(ViewerGridLine line) {
    if (!_grid.remove(line)) {
      _grid.add(line);
    }
    _notify();
  }

  /// 换成一点、两点或三点透视，灭点回到默认位置。
  void setVanishingCount(int count) {
    _vanishingCount = count.clamp(1, 3);
    _vanishing = defaultVanishingPoints(_vanishingCount);
    _dragging = null;
    _notify();
  }

  void clearMeasure() {
    _measure.clear();
    _notify();
  }

  /// 点在画面上（相对图片 0–1，看到的位置，镜像后的）。
  void tapImage(Offset visible) {
    final point = this.visible(visible);
    switch (_tapMode) {
      case ViewerTapMode.color:
        _pickAt = point;
        _focus = ViewerTool.color;
        _notify();
        unawaited(_sample(point));
      case ViewerTapMode.measure:
        if (_measure.length >= 4) {
          _measure.clear();
        }
        _measure.add(point);
        _focus = ViewerTool.measure;
        _notify();
      case ViewerTapMode.perspective:
        _vanishing = moveVanishingPoint(
          _vanishing,
          _nearestVanishing(point),
          point,
        );
        _focus = ViewerTool.perspective;
        _notify();
      case null:
        break;
    }
  }

  /// 手指按在画面上（位置同 [tapImage]，可以在图外）。透视辅助打开着、按在一个灭点上时
  /// 返回 true，接下来的 [dragUpdate] 都归这个灭点。[pictureSize] 是画面在屏幕上的逻辑尺寸，
  /// 用来把相对位置换算成屏幕上的距离，判断有没有按住灭点。
  bool dragStart(Offset visible, Size pictureSize) {
    if (_tapMode != ViewerTapMode.perspective || pictureSize.isEmpty) {
      return false;
    }
    final point = this.visible(visible);
    final index = _nearestVanishing(point, pictureSize);
    if (_displayDistance(_vanishing[index], point, pictureSize) > grabReach) {
      return false;
    }
    _dragging = index;
    // 按在灭点边上时记下偏移，灭点不会一下跳到手指正下方。
    _grabOffset = _vanishing[index] - point;
    _focus = ViewerTool.perspective;
    _notify();
    return true;
  }

  /// 拖着的灭点跟着手指走，停在画面以内（可以贴着边）。
  void dragUpdate(Offset visible) {
    final index = _dragging;
    if (index == null) {
      return;
    }
    final point = this.visible(visible) + _grabOffset;
    _vanishing = moveVanishingPoint(
      _vanishing,
      index,
      Offset(point.dx.clamp(0.0, 1.0), point.dy.clamp(0.0, 1.0)),
    );
    _notify();
  }

  void dragEnd() {
    if (_dragging == null) {
      return;
    }
    _dragging = null;
    _notify();
  }

  /// 离 [point] 最近的灭点，按画面上的远近算。
  int _nearestVanishing(Offset point, [Size? pictureSize]) {
    final size = pictureSize ?? imageSize ?? const ui.Size(1, 1);
    var nearest = 0;
    var best = double.infinity;
    for (var i = 0; i < _vanishingCount; i++) {
      final distance = _displayDistance(_vanishing[i], point, size);
      if (distance < best) {
        best = distance;
        nearest = i;
      }
    }
    return nearest;
  }

  /// 两个相对位置在画面上隔着多少逻辑像素。
  double _displayDistance(Offset a, Offset b, Size pictureSize) {
    final d = a - b;
    return Offset(
      d.dx * pictureSize.width,
      d.dy * pictureSize.height,
    ).distance;
  }

  /// 存的位置和看到的位置互相换算（镜像时左右或上下对调，换两次回到原处）。
  /// 画取色点、测量线和灭点时用它，把手指的位置换成存的位置时也用它。
  Offset visible(Offset point) => Offset(
    _mirrorX ? 1 - point.dx : point.dx,
    _mirrorY ? 1 - point.dy : point.dy,
  );

  Future<void> _sample(Offset point) async {
    final version = _imageVersion;
    final data = await _ensureData();
    if (_disposed || version != _imageVersion || _pickAt != point) {
      return;
    }
    if (data == null) {
      _failed = true;
      _notify();
      return;
    }
    _picked = pixelAt(
      data,
      (point.dx * data.width).floor(),
      (point.dy * data.height).floor(),
    );
    _notify();
  }

  /// A 段和 B 段的长度（按图片像素），还没量完的段不在里面。
  List<double> get segmentLengths {
    final size = imageSize;
    if (size == null) {
      return const <double>[];
    }
    final points = [
      for (final p in _measure) Offset(p.dx * size.width, p.dy * size.height),
    ];
    return [for (final (a, b) in segmentsOf(points)) segmentLength(a, b)];
  }

  /// 切到 [item]，或这张图刚加载完。
  void show(ImageViewerItem item, ui.Image? image) {
    final previous = _item;
    final same =
        previous != null &&
        previous.index == item.index &&
        previous.src == item.src;
    if (!same) {
      _imageVersion++;
      _source?.dispose();
      _source = null;
      _data = null;
      _work = null;
      _failed = false;
      _pending = null;
      _shownTemperature = null;
      _clearMarks();
    }
    _item = item;
    if (image != null && _source == null) {
      _source = image.clone();
    }
    _refresh();
  }

  /// [item] 这张图在当前处理下的结果；还没算好或不需要处理时为 null，显示原图。
  ui.Image? resultFor(ImageViewerItem item) {
    final key = _resultKey(item);
    if (key == null) {
      return null;
    }
    final result = _results[key];
    if (result != null || _filter != ViewerFilter.temperature) {
      return result;
    }
    final shown = _shownTemperature;
    return shown != null && shown.startsWith(_temperaturePrefix(item))
        ? _results[shown]
        : null;
  }

  String? _resultKey(ImageViewerItem item) => switch (_filter) {
    ViewerFilter.levels => '${item.index}|${item.src}|levels|$_levels',
    ViewerFilter.blur => '${item.index}|${item.src}|blur|$_blurLevel',
    ViewerFilter.temperature =>
      '${_temperaturePrefix(item)}$_neutralChroma|${_keepShading ? 1 : 0}',
    _ => null,
  };

  static String _temperaturePrefix(ImageViewerItem item) =>
      '${item.index}|${item.src}|temperature|';

  void _refresh() {
    final item = _item;
    final key = item == null ? null : _resultKey(item);
    if (key != null &&
        _filter == ViewerFilter.temperature &&
        _results.containsKey(key)) {
      _shownTemperature = key;
    }
    if (key == null || _results.containsKey(key) || _source == null) {
      _pending = null;
      _notify();
      return;
    }
    if (_pending == key) {
      _notify();
      return;
    }
    _pending = key;
    _notify();
    final filter = _filter;
    final levels = _levels;
    final blurLevel = _blurLevel;
    final neutralChroma = _neutralChroma;
    final keepShading = _keepShading;
    final version = _imageVersion;
    final data = filter == ViewerFilter.levels ? _ensureData() : _ensureWork();
    unawaited(
      data.then((data) {
        if (_disposed || version != _imageVersion || _pending != key) {
          return;
        }
        if (data == null) {
          _pending = null;
          _failed = true;
          _notify();
          return;
        }
        _job.request(
          _FilterRequest(
            key: key,
            filter: filter,
            levels: levels,
            blurLevel: blurLevel,
            neutralChroma: neutralChroma,
            keepShading: keepShading,
            data: data,
          ),
        );
      }),
    );
  }

  Future<ArtImageData?> _ensureData() {
    final source = _source;
    if (source == null) {
      return Future<ArtImageData?>.value();
    }
    return _data ??= artImageFromUiImage(source).catchError((Object _) => null);
  }

  Future<ArtImageData?> _ensureWork() => _work ??= _downscaleForWork();

  Future<ArtImageData?> _downscaleForWork() async {
    final data = await _ensureData();
    return data == null ? null : compute(downscaleForWork, data);
  }

  static Future<(ArtImageData, ViewerTemperatureShares?)> _process(
    _FilterRequest request,
  ) async {
    if (request.filter == ViewerFilter.temperature) {
      final map = await compute(
        temperatureMap,
        TemperatureRequest(
          request.data,
          neutralChroma: request.neutralChroma,
          keepShading: request.keepShading,
        ),
      );
      return (
        map.image,
        (warm: map.warm, cool: map.cool, neutral: map.neutral),
      );
    }
    final image = await switch (request.filter) {
      ViewerFilter.blur => compute(
        blurImage,
        BlurRequest(
          request.data,
          blurRadiusForLevel(
            request.blurLevel,
            request.data.width > request.data.height
                ? request.data.width
                : request.data.height,
          ),
        ),
      ),
      _ => compute(_posterize, PosterizeRequest(request.data, request.levels)),
    };
    return (image, null);
  }

  void _store(String key, ui.Image image, ViewerTemperatureShares? shares) {
    final previous = _results.remove(key);
    disposeImageLater(previous);
    if (_disposed) {
      image.dispose();
      return;
    }
    _results[key] = image;
    if (shares != null) {
      _shares[key] = shares;
    }
    final item = _item;
    if (item != null &&
        _filter == ViewerFilter.temperature &&
        key.startsWith(_temperaturePrefix(item)) &&
        (key == _resultKey(item) || !_results.containsKey(_resultKey(item)))) {
      // 拖滑块途中算好的每一张都先显示出来，画面跟着手走。
      _shownTemperature = key;
    }
    while (_results.length > _cacheSize) {
      // 正显示着的那张冷暖图不清。
      final oldest = _results.keys.firstWhere((k) => k != _shownTemperature);
      _shares.remove(oldest);
      disposeImageLater(_results.remove(oldest));
    }
  }

  void _clearMarks() {
    _pickAt = null;
    _picked = null;
    _measure.clear();
    _vanishing = defaultVanishingPoints(_vanishingCount);
    _dragging = null;
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _job.dispose();
    _source?.dispose();
    for (final image in _results.values) {
      disposeImageLater(image);
    }
    _results.clear();
    super.dispose();
  }
}

class _FilterRequest {
  const _FilterRequest({
    required this.key,
    required this.filter,
    required this.levels,
    required this.blurLevel,
    required this.neutralChroma,
    required this.keepShading,
    required this.data,
  });

  final String key;
  final ViewerFilter filter;
  final int levels;
  final int blurLevel;
  final int neutralChroma;
  final bool keepShading;
  final ArtImageData data;
}

ArtImageData _posterize(PosterizeRequest request) =>
    posterize(request.image, request.levels);
