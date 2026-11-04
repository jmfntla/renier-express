// Pixel comparison of two folders of screenshots.
//
//   dart run tool/visual_diff.dart BASE_DIR HEAD_DIR OUT_DIR
//       [--top=N] [--bottom=N] [--threshold=N] [--fail-over=PCT]
//
// Matches PNGs by file name and writes OUT_DIR/<name>.png (base | head | diff,
// changed pixels in magenta) for every pair that differs, plus report.json and
// report.md. A screen in only one folder is reported, never skipped silently.
//
// --top/--bottom ignore that many rows at each edge: device status bars carry a
// clock. --threshold is the per-channel difference that counts as a change.
// --fail-over exits 1 when any screen changed more than PCT percent.
//
// A height change is a real change: rows past the shorter image count as
// changed, so layout growth cannot hide in the overlap.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

// ignore: depend_on_referenced_packages
import 'package:image/image.dart' as img;

class Result {
  Result(this.name, this.status, this.percent, this.box, this.sizes);
  final String name;
  final String status;
  final double percent;
  final List<int>? box;
  final String sizes;

  Map<String, Object?> toJson() => {
    'name': name,
    'status': status,
    'percent': double.parse(percent.toStringAsFixed(3)),
    'box': box,
    'sizes': sizes,
  };
}

int intArg(List<String> args, String name, int fallback) {
  for (final arg in args) {
    if (arg.startsWith('--$name=')) return int.parse(arg.split('=').last);
  }
  return fallback;
}

Set<String> pngNames(String dir) => Directory(dir)
    .listSync()
    .whereType<File>()
    .map((f) => f.uri.pathSegments.last)
    .where((n) => n.endsWith('.png'))
    .toSet();

Result compare(
  String name,
  String baseDir,
  String headDir,
  String outDir, {
  required int top,
  required int bottom,
  required int threshold,
}) {
  final base = img.decodePng(File('$baseDir/$name').readAsBytesSync())!;
  final head = img.decodePng(File('$headDir/$name').readAsBytesSync())!;
  final width = math.max(base.width, head.width);
  final height = math.max(base.height, head.height);
  final diff = img.Image(width: width, height: height);
  img.fill(diff, color: img.ColorRgb8(255, 255, 255));

  var changed = 0;
  var counted = 0;
  var minX = width, minY = height, maxX = -1, maxY = -1;
  for (var y = top; y < height - bottom; y++) {
    for (var x = 0; x < width; x++) {
      counted++;
      final inBase = x < base.width && y < base.height;
      final inHead = x < head.width && y < head.height;
      var isChanged = inBase != inHead;
      if (inBase && inHead) {
        final a = base.getPixel(x, y);
        final b = head.getPixel(x, y);
        isChanged =
            (a.r - b.r).abs() > threshold ||
            (a.g - b.g).abs() > threshold ||
            (a.b - b.b).abs() > threshold;
      }
      if (isChanged) {
        changed++;
        minX = math.min(minX, x);
        minY = math.min(minY, y);
        maxX = math.max(maxX, x);
        maxY = math.max(maxY, y);
        diff.setPixelRgb(x, y, 255, 0, 200);
      } else if (inHead) {
        final p = head.getPixel(x, y);
        // Unchanged pixels fade out so the magenta reads at a glance.
        diff.setPixelRgb(
          x,
          y,
          (p.r + 3 * 255) ~/ 4,
          (p.g + 3 * 255) ~/ 4,
          (p.b + 3 * 255) ~/ 4,
        );
      }
    }
  }

  final sizes =
      '${base.width}x${base.height} -> ${head.width}x${head.height}';
  if (changed == 0) return Result(name, 'identical', 0, null, sizes);

  const gap = 24;
  final sheet = img.Image(width: width * 3 + gap * 2, height: height);
  img.fill(sheet, color: img.ColorRgb8(40, 40, 40));
  img.compositeImage(sheet, base, dstX: 0, dstY: 0);
  img.compositeImage(sheet, head, dstX: width + gap, dstY: 0);
  img.compositeImage(sheet, diff, dstX: (width + gap) * 2, dstY: 0);
  File('$outDir/$name').writeAsBytesSync(img.encodePng(sheet));
  return Result(name, 'changed', changed * 100 / counted, [
    minX,
    minY,
    maxX,
    maxY,
  ], sizes);
}

void main(List<String> args) {
  final paths = args.where((a) => !a.startsWith('--')).toList();
  if (paths.length != 3) {
    stderr.writeln('usage: visual_diff.dart BASE HEAD OUT [options]');
    exit(2);
  }
  final [baseDir, headDir, outDir] = paths;
  final top = intArg(args, 'top', 0);
  final bottom = intArg(args, 'bottom', 0);
  final threshold = intArg(args, 'threshold', 8);
  final failOver = intArg(args, 'fail-over', -1);
  Directory(outDir).createSync(recursive: true);

  final baseNames = pngNames(baseDir);
  final headNames = pngNames(headDir);
  final results = <Result>[
    for (final name in baseNames.difference(headNames))
      Result(name, 'missing-in-head', 100, null, ''),
    for (final name in headNames.difference(baseNames))
      Result(name, 'missing-in-base', 100, null, ''),
    for (final name in baseNames.intersection(headNames).toList()..sort())
      compare(
        name,
        baseDir,
        headDir,
        outDir,
        top: top,
        bottom: bottom,
        threshold: threshold,
      ),
  ]..sort((a, b) => b.percent.compareTo(a.percent));

  File('$outDir/report.json').writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert(results),
  );
  final table = StringBuffer('| screen | status | changed | size |\n|---|---|---|---|\n');
  for (final r in results) {
    table.writeln(
      '| ${r.name} | ${r.status} | ${r.percent.toStringAsFixed(2)}% | ${r.sizes} |',
    );
  }
  File('$outDir/report.md').writeAsStringSync(table.toString());
  stdout.write(table);

  final count = {
    for (final s in results.map((r) => r.status).toSet())
      s: results.where((r) => r.status == s).length,
  };
  stdout.writeln('\n$count');
  if (failOver >= 0 && results.any((r) => r.percent > failOver)) exit(1);
  if (results.any((r) => r.status.startsWith('missing'))) exit(1);
}
