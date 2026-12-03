import '../theme/colors.dart';
import 'avatar_spec.dart';

/// Builds the avatar as separate SVG layers (all on the design's 200×200 grid) so Flutter can animate
/// parts independently: breathing head, swaying ears, blinking eyes, swinging tag.
/// Ported 1:1 from `avatar()` in design/PawPilot-Design.html (SMIL animations replaced by Flutter transforms).
class AvatarLayers {
  AvatarLayers(this.spec, {required String? bg}) {
    final sp = spec.species, furHex = spec.fur;
    final fur = hexColor(furHex);
    final light = ['#F4F1EC', '#EFD9B4'].contains(furHex.toUpperCase());
    final muzzle = light ? '#FFFFFF' : '#FFF4E4';
    final earF = colorHex(shade(fur, light ? -0.18 : -0.28));
    final patch = colorHex(shade(fur, light ? -0.3 : -0.42));
    final acc = spec.accColor, accD = colorHex(shade(hexColor(acc), -0.3));
    final dog = sp == 'dog', mood = spec.mood, a = spec.acc, ears = spec.effectiveEars;
    final hrx = dog ? 56 : sp == 'cat' ? 60 : 53, hry = dog ? 52 : sp == 'cat' ? 49 : 50, hcy = dog ? 104 : 106;
    const pink = '#F2A7A0', dark = '#1F2A24';

    background = bg == null
        ? null
        : _svg('<circle cx="100" cy="100" r="100" fill="$bg"/><path d="M0 150 C40 132 80 140 110 146 C150 154 176 140 200 132 L200 200 L0 200Z" fill="${colorHex(shade(hexColor(bg), -0.08))}"/>');

    body = _svg('<path d="M30 214 C34 162 166 162 170 214Z" fill="$furHex"/><path d="M74 214 C78 174 122 174 126 214Z" fill="$muzzle"/>');

    // ears behind the head
    var back = '';
    if (ears == 'pointy') {
      back = '<path d="M56 88 L58 32 L98 58Z" fill="$earF"/><path d="M64 76 L66 46 L88 60Z" fill="$pink"/><path d="M144 88 L142 32 L102 58Z" fill="$earF"/><path d="M136 76 L134 46 L112 60Z" fill="$pink"/>';
    } else if (ears == 'round') {
      back = '<circle cx="62" cy="62" r="21" fill="$earF"/><circle cx="62" cy="62" r="10" fill="$pink"/><circle cx="138" cy="62" r="21" fill="$earF"/><circle cx="138" cy="62" r="10" fill="$pink"/>';
    } else if (ears == 'tall') {
      back = '<ellipse cx="122" cy="34" rx="14" ry="38" fill="$earF" transform="rotate(10 122 60)"/><ellipse cx="122" cy="36" rx="6" ry="27" fill="$pink" transform="rotate(10 122 60)"/>';
      tallLeft = _svg('<ellipse cx="78" cy="34" rx="14" ry="38" fill="$earF" transform="rotate(-10 78 60)"/><ellipse cx="78" cy="36" rx="6" ry="27" fill="$pink" transform="rotate(-10 78 60)"/>');
    }
    earsBack = back.isEmpty ? null : _svg(back);

    var head = '<ellipse cx="100" cy="$hcy" rx="$hrx" ry="$hry" fill="$furHex"/>';
    if (spec.pattern == 'patch') head += '<ellipse cx="123" cy="96" rx="21" ry="19" fill="$patch"/>';
    if (spec.pattern == 'spots') head += '<circle cx="74" cy="76" r="7" fill="$patch"/><circle cx="130" cy="74" r="9" fill="$patch"/><circle cx="116" cy="62" r="4.5" fill="$patch"/><circle cx="64" cy="98" r="4" fill="$patch"/>';
    if (spec.pattern == 'blaze') head += '<path d="M100 56 C92 56 90 92 86 114 L114 114 C110 92 108 56 100 56Z" fill="$muzzle"/>';
    this.head = _svg(head);

    if (ears == 'floppy') {
      floppyLeft = _svg('<path d="M66 62 C44 58 28 90 32 124 C34 140 48 144 55 133 C62 120 63 96 72 74Z" fill="$earF"/>');
      floppyRight = _svg('<path d="M134 62 C156 58 172 90 168 124 C166 140 152 144 145 133 C138 120 137 96 128 74Z" fill="$earF"/>');
    }

    String face(bool closed) {
      var s = dog
          ? '<ellipse cx="100" cy="126" rx="29" ry="21" fill="$muzzle"/>'
          : '<ellipse cx="91" cy="125" rx="13" ry="10" fill="$muzzle"/><ellipse cx="109" cy="125" rx="13" ry="10" fill="$muzzle"/>';
      s += '<ellipse cx="68" cy="120" rx="8" ry="5" fill="#FF9F8E" opacity=".55"/><ellipse cx="132" cy="120" rx="8" ry="5" fill="#FF9F8E" opacity=".55"/>';
      if (mood == 'happy') s += '<path d="M70 103 Q78 92 86 103M114 103 Q122 92 130 103" fill="none" stroke="$dark" stroke-width="4" stroke-linecap="round"/>';
      if (mood == 'sleepy') s += '<path d="M70 100 Q78 106 86 100M114 100 Q122 106 130 100" fill="none" stroke="$dark" stroke-width="3.6" stroke-linecap="round"/>';
      if (dog) {
        s += '<path d="M89 114 Q100 108 111 114 Q108 124 100 125 Q92 124 89 114Z" fill="$dark"/>';
        s += (mood == 'happy' || mood == 'bright')
            ? '<path d="M100 125 L100 130" stroke="$dark" stroke-width="2.6" stroke-linecap="round"/><path d="M89 131 Q100 150 111 131Z" fill="#6B2B2B"/><path d="M94 137 Q100 149 106 137Z" fill="#FF8C8C"/>'
            : '<path d="M100 125 L100 131 M100 131 Q94 137 88 133 M100 131 Q106 137 112 133" fill="none" stroke="$dark" stroke-width="2.6" stroke-linecap="round"/>';
      } else {
        s += '<path d="M94 116 L106 116 L100 123Z" fill="#E07F84"/><path d="M100 123 L100 127 M100 127 Q95 132 90 128 M100 127 Q105 132 110 128" fill="none" stroke="$dark" stroke-width="2.4" stroke-linecap="round"/>';
        s += '<path d="M56 118 L80 122 M56 128 L80 127 M144 118 L120 122 M144 128 L120 127" stroke="$dark" stroke-width="1.6" stroke-linecap="round" opacity=".55"/>';
        if (sp == 'rabbit') s += '<rect x="95" y="129" width="5" height="7" rx="1.5" fill="#fff" stroke="$dark" stroke-width="1.2"/><rect x="100" y="129" width="5" height="7" rx="1.5" fill="#fff" stroke="$dark" stroke-width="1.2"/>';
      }
      if (a == 'bow') s += '<path d="M130 60 L113 49 L115 71Z" fill="$acc"/><path d="M130 60 L147 49 L145 71Z" fill="$acc"/><circle cx="130" cy="60" r="5.5" fill="$accD"/>';
      return _svg(s);
    }

    faceOpen = face(false);
    faceClosed = faceOpen;
    canBlink = mood == 'calm' || mood == 'bright'; // open eyes; 'bright' = open eyes + happy smile
    // Open eyes are their own layer so they can blink and follow the pointer (calm mood only;
    // happy and sleepy eyes are drawn as curves in the face).
    if (canBlink) {
      eyesOpen = _svg('<ellipse cx="78" cy="100" rx="6.5" ry="7.5" fill="$dark"/><ellipse cx="122" cy="100" rx="6.5" ry="7.5" fill="$dark"/>'
          '<circle cx="80.5" cy="97" r="2.2" fill="#fff"/><circle cx="124.5" cy="97" r="2.2" fill="#fff"/>');
      eyesClosed = _svg('<ellipse cx="78" cy="100" rx="6.5" ry="0.6" fill="$dark"/><ellipse cx="122" cy="100" rx="6.5" ry="0.6" fill="$dark"/>');
    }
    if (a == 'glasses') {
      glasses = _svg('<circle cx="78" cy="100" r="14" fill="rgba(255,255,255,.22)" stroke="$dark" stroke-width="3"/><circle cx="122" cy="100" r="14" fill="rgba(255,255,255,.22)" stroke="$dark" stroke-width="3"/><path d="M92 99 Q100 94 108 99" fill="none" stroke="$dark" stroke-width="3" stroke-linecap="round"/>');
    }
    sleepy = mood == 'sleepy';

    if (a == 'bandana') {
      bottomAcc = _svg('<path d="M56 152 Q100 172 144 152 L100 198Z" fill="$acc"/><circle cx="88" cy="168" r="2.6" fill="#fff" opacity=".8"/><circle cx="108" cy="166" r="2.6" fill="#fff" opacity=".8"/><circle cx="99" cy="182" r="2.6" fill="#fff" opacity=".8"/>');
    } else if (a == 'collar') {
      bottomAcc = _svg('<path d="M62 154 Q100 172 138 154 L138 164 Q100 182 62 164Z" fill="$acc"/>');
      tag = _svg('<circle cx="100" cy="184" r="9" fill="#F5C04A" stroke="#B9861A" stroke-width="2"/><path d="M96 184 L104 184" stroke="#8C6410" stroke-width="2" stroke-linecap="round"/>');
    }
  }

  final AvatarSpec spec;
  late final String? background;
  late final String body;
  String? earsBack;
  String? tallLeft; // rotates ±4° around (78,70)
  late final String head;
  String? floppyLeft; // rotates 0→5° around (64,64)
  String? floppyRight; // rotates 0→-5° around (136,64)
  late final String faceOpen;
  late final String faceClosed;
  late final bool canBlink;
  String? eyesOpen; // calm and bright moods; moves to follow the pointer
  String? eyesClosed;
  String? glasses; // above the eyes
  late final bool sleepy;
  String? bottomAcc;
  String? tag; // swings ±8° around (100,172)

  static String _svg(String inner) => '<svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg">$inner</svg>';

  /// Whole avatar as one static SVG string (for exports/share cards).
  String flat() {
    String inner(String? s) => s == null ? '' : s.substring(s.indexOf('>') + 1, s.lastIndexOf('</svg>'));
    return '<svg viewBox="0 0 200 200" xmlns="http://www.w3.org/2000/svg"><defs><clipPath id="c"><circle cx="100" cy="100" r="100"/></clipPath></defs><g clip-path="url(#c)">'
        '${inner(background)}${inner(body)}${inner(earsBack)}${inner(tallLeft)}${inner(head)}${inner(floppyLeft)}${inner(floppyRight)}${inner(faceOpen)}${inner(eyesOpen)}${inner(glasses)}${inner(bottomAcc)}${inner(tag)}</g></svg>';
  }
}
