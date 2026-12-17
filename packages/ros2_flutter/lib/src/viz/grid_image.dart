import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:ros2_client/ros2_client.dart';

/// How [gridImage] colours an occupancy grid.
enum GridPalette {
  map('Map'),
  costmap('Costmap');

  const GridPalette(this.label);
  final String label;

  /// The colour of a cell value as RGB plus its own opacity.
  (int, int, int, double) colorOf(int v) => switch (this) {
        // Inverted from RViz: on a dark background its black walls would look the
        // same as unknown space.
        map => switch (v) {
            < 0 || > 100 => (0, 0, 0, 0),
            _ => (
                _mix(50, 226, v / 100),
                _mix(59, 231, v / 100),
                _mix(70, 238, v / 100),
                1,
              ),
          },
        // RViz's costmap scheme: 99 is inscribed, 100 lethal.
        costmap => switch (v) {
            <= 0 || > 100 => (0, 0, 0, 0),
            99 => (0, 230, 230, 1),
            100 => (235, 40, 220, 1),
            _ => (_mix(40, 240, v / 98), 50, _mix(240, 40, v / 98), 0.75),
          },
      };

  static int _mix(int a, int b, double t) => (a + (b - a) * t).round();
}

/// RGBA pixels for [grid], row 0 at the grid's origin.
///
/// Premultiplied, as `decodeImageFromPixels` requires. A grid larger than
/// [maxSide] is reduced, keeping the highest value of each block: a thin wall
/// must not disappear because the map is big.
({Uint8List pixels, int width, int height}) gridPixels(
  OccupancyGrid grid,
  GridPalette palette,
  double opacity, {
  int maxSide = 4096,
}) {
  final w = grid.info.width, h = grid.info.height;
  final step = math.max(1, (math.max(w, h) / maxSide).ceil());
  final outW = (w + step - 1) ~/ step, outH = (h + step - 1) ~/ step;
  final lut = Uint32List(256);
  for (var i = 0; i < 256; i++) {
    final (r, g, b, a) = palette.colorOf(i < 128 ? i : i - 256);
    final alpha = a * opacity;
    lut[i] = (r * alpha).round() |
        (g * alpha).round() << 8 |
        (b * alpha).round() << 16 |
        (255 * alpha).round() << 24;
  }
  final pixels = Uint32List(outW * outH);
  final cells = grid.data;
  final usable = math.min(cells.length, w * h);
  if (step == 1) {
    for (var i = 0; i < usable; i++) {
      pixels[i] = lut[cells[i] & 0xFF];
    }
  } else {
    final best = Int8List(outW * outH)..fillRange(0, outW * outH, -1);
    for (var i = 0; i < usable; i++) {
      final at = (i ~/ w ~/ step) * outW + (i % w) ~/ step;
      if (cells[i] > best[at]) best[at] = cells[i];
    }
    for (var i = 0; i < best.length; i++) {
      pixels[i] = lut[best[i] & 0xFF];
    }
  }
  return (pixels: pixels.buffer.asUint8List(), width: outW, height: outH);
}

/// [gridPixels] as an image, for [SceneCanvas.floorImage].
Future<ui.Image> gridImage(
  OccupancyGrid grid,
  GridPalette palette,
  double opacity,
) {
  final (:pixels, :width, :height) = gridPixels(grid, palette, opacity);
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels,
    width,
    height,
    ui.PixelFormat.rgba8888,
    done.complete,
  );
  return done.future;
}
