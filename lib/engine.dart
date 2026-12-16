import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

typedef _C = Int32 Function(Float, Float, Float, Float, Float, Float, Float, Float);
typedef _D = int Function(double, double, double, double, double, double, double, double);
final _D _hit = DynamicLibrary.open('librigid.so').lookupFunction<_C, _D>('rg_hit');

const conds = {'mulai': 'Saat mulai', 'sentuh': 'Layar disentuh', 'kena': 'Kena node lain', 'x>': 'X lebih dari', 'x<': 'X kurang dari', 'y>': 'Y lebih dari', 'y<': 'Y kurang dari'};
const acts = {'gx': 'Gerak X', 'gy': 'Gerak Y', 'sx': 'Atur X', 'sy': 'Atur Y', 'hide': 'Sembunyikan', 'if': 'Jika', 'rep': 'Ulangi'};

class Actor {
  final Map n;
  double x, y;
  bool alive = true;
  Actor(this.n) : x = (n['x'] as num).toDouble(), y = (n['y'] as num).toDouble();
  double get w => (n['w'] as num).toDouble();
  double get h => (n['h'] as num).toDouble();
  bool hits(Actor o) => _hit(x, y, w, h, o.x, o.y, o.w, o.h) != 0;
}

void runBlocks(List blocks, Actor a, List<Actor> all, bool first, bool touch) {
  for (final b in blocks) {
    final v = (b['v'] as num).toDouble();
    switch (b['t']) {
      case 'gx': a.x += v;
      case 'gy': a.y += v;
      case 'sx': a.x = v;
      case 'sy': a.y = v;
      case 'hide': a.alive = false;
      case 'rep':
        for (var i = 0; i < v.clamp(0, 100); i++) {
          runBlocks(b['b'], a, all, first, touch);
        }
      case 'if':
        final ok = switch (b['c']) {
          'mulai' => first,
          'sentuh' => touch,
          'kena' => all.any((o) => o != a && o.alive && a.hits(o)),
          'x>' => a.x > v,
          'x<' => a.x < v,
          'y>' => a.y > v,
          _ => a.y < v,
        };
        if (ok) runBlocks(b['b'], a, all, first, touch);
    }
  }
}

// Dunia game berukuran 640 x 360
class Scene extends CustomPainter {
  final List<Actor> actors;
  final Map<String, ui.Image> images;
  final double time;
  final Map? selected;
  Scene(this.actors, this.images, this.time, [this.selected]);
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 640);
    const world = Rect.fromLTWH(0, 0, 640, 360);
    c.clipRect(world);
    c.drawRect(world, Paint()..color = const Color(0xFF17171A));
    for (final a in actors.where((a) => a.alive)) {
      final dst = Rect.fromLTWH(a.x, a.y, a.w, a.h);
      final img = images[a.n['img']];
      if (img == null) {
        c.drawRect(dst, Paint()..color = const Color(0xFFFF3F3F));
      } else {
        final frames = (a.n['frames'] as num).toInt().clamp(1, 512);
        final fw = img.width / frames;
        final i = (time * (a.n['fps'] as num)).floor() % frames;
        c.drawImageRect(img, Rect.fromLTWH(i * fw, 0, fw, img.height.toDouble()), dst, Paint());
      }
      if (a.n == selected) {
        c.drawRect(dst, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Colors.white);
      }
    }
  }
  @override
  bool shouldRepaint(Scene old) => true;
}
