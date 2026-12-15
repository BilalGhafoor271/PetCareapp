import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// Petlee logo mark (design v2 "Pebble"): a pebble face with two soft ears that reads as cat or dog.
class PetleeMark extends StatelessWidget {
  const PetleeMark({super.key, this.size = 28, this.fill = PPColors.yolk, this.ink = PPColors.onYolk});
  final double size;
  final Color fill;
  final Color ink;

  String _hex(Color c) => '#${[c.r, c.g, c.b].map((v) => (v * 255).round().toRadixString(16).padLeft(2, '0')).join()}';

  @override
  Widget build(BuildContext context) {
    final f = _hex(fill), k = _hex(ink);
    return SvgPicture.string(
      '<svg viewBox="0 0 48 48"><path d="M6.8 21C4.2 12.5 6.3 4.6 11.8 3.8c4.8-.6 8.6 4 9.8 9.2zM41.2 21c2.6-8.5.5-16.4-5-17.2-4.8-.6-8.6 4-9.8 9.2z" fill="$f"/>'
      '<path d="M24 9.5c11.5 0 20 7.6 20 18.2C44 38.4 35.4 44 24 44S4 38.4 4 27.7C4 17.1 12.5 9.5 24 9.5z" fill="$f"/>'
      '<circle cx="16.8" cy="27" r="2.7" fill="$k"/><circle cx="31.2" cy="27" r="2.7" fill="$k"/>'
      '<path d="M21.6 32.6h4.8L24 35.2z" fill="$k" stroke="$k" stroke-width="1.6" stroke-linejoin="round"/></svg>',
      width: size,
      height: size,
      semanticsLabel: 'Petlee',
    );
  }
}

/// "petlee" wordmark in Bricolage 700.
class PetleeWordmark extends StatelessWidget {
  const PetleeWordmark({super.key, this.size = 28, this.color = PPColors.onYolk});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Text('petlee',
      style: TextStyle(fontFamily: 'Bricolage', fontWeight: FontWeight.w700, fontVariations: const [FontVariation('wght', 700)], fontSize: size, letterSpacing: -.045 * size, height: 1, color: color));
}
