import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/colors.dart';
import '../theme/motion.dart';
import 'avatar_spec.dart';

/// Side view of the pet for the AI body map ("Where's the problem?"), 350×236 grid.
/// Ported from `dogSide()` in the design: wagging tail, breathing head, blinking eye, swaying ear,
/// fur colour and eye patch / bandana from the pet's avatar.
/// Body-map hotspot coordinates (in the same 350×236 grid, see design SPOTS):
///   eyes (96,62) ears (134,74) mouth (58,104) skin (212,84) belly (204,146) legs (154,178) paws (266,206) tail (304,50)
class DogSide extends StatefulWidget {
  const DogSide({super.key, required this.spec, this.width = 350});
  final AvatarSpec spec;
  final double width;
  static const gridW = 350.0, gridH = 236.0;

  @override
  State<DogSide> createState() => _DogSideState();
}

class _DogSideState extends State<DogSide> with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  final _t = ValueNotifier<double>(0);

  @override
  void dispose() {
    _ticker?.dispose();
    _t.dispose();
    super.dispose();
  }

  static double _w(double t, double p) => (1 - math.cos(2 * math.pi * t / p)) / 2;
  static String _svg(String inner) => '<svg viewBox="0 0 350 236" xmlns="http://www.w3.org/2000/svg">$inner</svg>';

  @override
  Widget build(BuildContext context) {
    final animate = !PPMotion.reduced(context);
    if (animate && _ticker == null) _ticker = createTicker((d) => _t.value = d.inMicroseconds / 1e6)..start();
    if (!animate && _ticker != null) {
      _ticker!.dispose();
      _ticker = null;
    }
    final m = widget.spec, furHex = m.fur, fur = hexColor(furHex);
    final light = ['#F4F1EC', '#EFD9B4'].contains(furHex.toUpperCase());
    final earF = colorHex(shade(fur, light ? -0.18 : -0.28)), patch = colorHex(shade(fur, light ? -0.3 : -0.42));
    final muz = light ? '#FFFFFF' : '#FFF4E4', muz2 = colorHex(shade(hexColor(muz), -0.06));
    final k = widget.width / DogSide.gridW;

    final tail = _svg('<path d="M282 98 C306 82 316 62 306 42" fill="none" stroke="$furHex" stroke-width="13" stroke-linecap="round"/>');
    final body = _svg('<ellipse cx="200" cy="222" rx="130" ry="9" fill="#1F3A2E" opacity=".1"/>'
        '<rect x="142" y="140" width="22" height="70" rx="11" fill="$earF"/><rect x="250" y="140" width="22" height="70" rx="11" fill="$earF"/>'
        '<ellipse cx="208" cy="122" rx="86" ry="46" fill="$furHex"/><ellipse cx="204" cy="148" rx="58" ry="16" fill="$muz"/>'
        '<rect x="164" y="140" width="22" height="72" rx="11" fill="$furHex"/><rect x="272" y="138" width="22" height="74" rx="11" fill="$furHex"/>'
        '<ellipse cx="175" cy="212" rx="15" ry="7" fill="$muz"/><ellipse cx="283" cy="212" rx="15" ry="7" fill="$muz"/><ellipse cx="153" cy="210" rx="14" ry="6" fill="$muz2"/><ellipse cx="261" cy="210" rx="14" ry="6" fill="$muz2"/>'
        '<path d="M120 112 C128 92 150 86 160 92 L150 130 Z" fill="$furHex"/>');
    String head(bool closed) => _svg('<circle cx="108" cy="80" r="42" fill="$furHex"/>${m.pattern == 'patch' ? '<ellipse cx="100" cy="68" rx="15" ry="13" fill="$patch"/>' : ''}'
        '<ellipse cx="72" cy="96" rx="27" ry="18" fill="$muz"/><ellipse cx="50" cy="90" rx="8" ry="7" fill="#1F2A24"/>'
        '<path d="M58 106 Q68 112 80 106" fill="none" stroke="#1F2A24" stroke-width="2.4" stroke-linecap="round"/>'
        '<ellipse cx="98" cy="70" rx="5" ry="${closed ? .5 : 5.5}" fill="#1F2A24"/>${closed ? '' : '<circle cx="100" cy="68" r="1.6" fill="#fff"/>'}'
        '${m.acc == 'bandana' ? '<path d="M128 108 Q146 128 160 116 L150 146 Z" fill="${m.accColor}"/>' : ''}');
    final ear = _svg('<path d="M116 46 C140 38 152 70 142 104 C134 110 124 96 122 72 Z" fill="$earF"/>');
    final open = head(false), closed = head(true);
    Alignment pivot(double x, double y) => Alignment(x / DogSide.gridW * 2 - 1, y / DogSide.gridH * 2 - 1);

    return SizedBox(
      width: widget.width,
      height: DogSide.gridH * k,
      child: ValueListenableBuilder<double>(
        valueListenable: _t,
        builder: (_, t, _) {
          final phase = (t % 4.2) / 4.2, blink = t > 0 && phase > .93 && phase < .99;
          return Stack(children: [
            Positioned.fill(child: Transform.rotate(angle: (-6 + 16 * _w(t, 1.4)) * math.pi / 180, alignment: pivot(284, 98), child: SvgPicture.string(tail, fit: BoxFit.fill))),
            Positioned.fill(child: RepaintBoundary(child: SvgPicture.string(body, fit: BoxFit.fill))),
            Positioned.fill(
              child: Transform.translate(
                offset: Offset(0, -2 * _w(t, 3.6) * k),
                child: Stack(children: [
                  Positioned.fill(child: SvgPicture.string(blink ? closed : open, fit: BoxFit.fill)),
                  Positioned.fill(child: Transform.rotate(angle: 6 * _w(t, 3) * math.pi / 180, alignment: pivot(122, 48), child: SvgPicture.string(ear, fit: BoxFit.fill))),
                ]),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
