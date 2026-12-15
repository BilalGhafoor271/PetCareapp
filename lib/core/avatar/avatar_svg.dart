import '../theme/colors.dart';
import 'avatar_spec.dart';

/// Builds the avatar as separate SVG layers (all on a 200×200 grid) so Flutter can animate parts
/// independently: breathing head, swaying ears, blinking eyes, swinging tag.
///
/// Style: a sticker cartoon with thick navy outlines, two-tone shading, a big head with a white
/// muzzle, and paws resting at the bottom. Colours come from [AvatarSpec] (fur read from the pet's photo).
class AvatarLayers {
  AvatarLayers(this.spec, {required String? bg}) {
    final sp = spec.species, furHex = spec.fur;
    final fur = hexColor(furHex);
    final light = ['#F4F1EC', '#EFD9B4'].contains(furHex.toUpperCase()) || fur.computeLuminance() > .62; // cream, white and pale coats from photos
    final white = light ? '#FFFFFF' : '#FFF8EE';
    final shadeC = colorHex(shade(fur, light ? -0.1 : -0.18)); // shadow side of the fur
    final earF = colorHex(shade(fur, light ? -0.2 : -0.3));
    final earIn = colorHex(shade(fur, light ? -0.3 : -0.42));
    final patch = colorHex(shade(fur, light ? -0.32 : -0.45));
    final acc = spec.accColor, accD = colorHex(shade(hexColor(acc), -0.28));
    final dog = sp == 'dog', cat = sp == 'cat', mood = spec.mood, a = spec.acc, ears = spec.effectiveEars;
    const ink = '#2B2650', pink = '#F4A3B4', tongue = '#F27C93', mouth = '#3A1F3D';
    const o = 'stroke="$ink" stroke-width="4" stroke-linejoin="round" stroke-linecap="round"';
    const thin = 'stroke="$ink" stroke-width="3" stroke-linejoin="round" stroke-linecap="round"';

    // head outline: dogs and rabbits a little taller, cats a little wider
    final top = cat ? 58 : 52, half = cat ? 54 : 52;
    final l = 100 - half, r = 100 + half;
    final headD = 'M100 $top C${r - 16} $top $r ${top + 20} $r 102 C$r 132 130 150 100 150 C70 150 $l 132 $l 102 C$l ${top + 20} ${l + 16} $top 100 ${top}Z';

    background = bg == null
        ? null
        : _svg('<circle cx="100" cy="100" r="100" fill="$bg"/><path d="M0 154 C40 138 80 144 110 150 C150 158 176 144 200 136 L200 200 L0 200Z" fill="${colorHex(shade(hexColor(bg), -0.07))}"/>');

    // body, chest and the two front paws resting on the edge
    body = _svg('<path d="M36 206 C38 172 62 150 100 150 C138 150 162 172 164 206Z" fill="$furHex" $o/>'
        '<path d="M40 206 C42 182 52 166 68 157 C58 172 55 188 56 206Z" fill="$shadeC"/>'
        '<path d="M78 206 C78 180 88 166 100 166 C112 166 122 180 122 206Z" fill="$white"/>'
        '<path d="M58 206 C58 184 66 175 78 175 C90 175 98 184 98 206Z" fill="$white" $o/>'
        '<path d="M102 206 C102 184 110 175 122 175 C134 175 142 184 142 206Z" fill="$white" $o/>'
        '<path d="M72 186 L72 193 M84 186 L84 193 M116 186 L116 193 M128 186 L128 193" $thin fill="none"/>');

    // ears behind the head
    var back = '';
    if (ears == 'pointy') {
      back = '<path d="M58 88 L54 34 Q55 28 61 31 L100 60Z" fill="$earF" $o/><path d="M64 76 L62 44 L86 60Z" fill="$pink"/>'
          '<path d="M142 88 L146 34 Q145 28 139 31 L100 60Z" fill="$earF" $o/><path d="M136 76 L138 44 L114 60Z" fill="$pink"/>';
    } else if (ears == 'round') {
      back = '<circle cx="60" cy="62" r="21" fill="$earF" $o/><circle cx="60" cy="62" r="10" fill="$pink"/>'
          '<circle cx="140" cy="62" r="21" fill="$earF" $o/><circle cx="140" cy="62" r="10" fill="$pink"/>';
    } else if (ears == 'tall') {
      back = '<ellipse cx="122" cy="34" rx="14" ry="38" fill="$earF" $o transform="rotate(10 122 60)"/><ellipse cx="122" cy="36" rx="6" ry="26" fill="$pink" transform="rotate(10 122 60)"/>';
      tallLeft = _svg('<ellipse cx="78" cy="34" rx="14" ry="38" fill="$earF" $o transform="rotate(-10 78 60)"/><ellipse cx="78" cy="36" rx="6" ry="26" fill="$pink" transform="rotate(-10 78 60)"/>');
    }
    earsBack = back.isEmpty ? null : _svg(back);

    // head: fur, markings, shadow under the cheeks, a soft highlight (reads as round), then the outline
    var head = '<path d="$headD" fill="$furHex"/>';
    if (spec.pattern == 'patch') head += '<ellipse cx="121" cy="97" rx="19" ry="17" fill="$patch"/>';
    if (spec.pattern == 'spots') head += '<circle cx="72" cy="78" r="7" fill="$patch"/><circle cx="130" cy="74" r="9" fill="$patch"/><circle cx="116" cy="62" r="4.5" fill="$patch"/><circle cx="62" cy="100" r="4" fill="$patch"/>';
    if (spec.pattern == 'blaze') head += '<path d="M100 ${top + 2} C93 ${top + 2} 91 84 89 110 L111 110 C109 84 107 ${top + 2} 100 ${top + 2}Z" fill="$white"/>';
    head += '<path d="M$l 102 C$l 132 70 150 100 150 C130 150 $r 132 $r 102 C${r - 6} 126 128 141 100 141 C72 141 ${l + 6} 126 $l 102Z" fill="$shadeC"/>';
    head += '<ellipse cx="80" cy="${top + 16}" rx="20" ry="9" fill="#FFFFFF" opacity=".22" transform="rotate(-18 80 ${top + 16})"/>';
    head += '<path d="$headD" fill="none" $o/>';
    this.head = _svg(head);

    if (ears == 'floppy') {
      // long ears hanging down the sides of the head, darker inside
      floppyLeft = _svg('<path d="M82 58 C60 48 40 58 35 88 C32 108 37 124 48 126 C59 127 63 113 65 99 C67 86 72 72 86 62Z" fill="$earF" $o/>'
          '<path d="M70 66 C54 66 45 80 43 98 C42 110 45 118 50 118 C55 118 58 108 59 98 C60 86 64 76 74 68Z" fill="$earIn" opacity=".55"/>');
      floppyRight = _svg('<path d="M118 58C140 48 160 58 165 88C168 108 163 124 152 126C141 127 137 113 135 99C133 86 128 72 114 62Z" fill="$earF" $o/>'
          '<path d="M130 66C146 66 155 80 157 98C158 110 155 118 150 118C145 118 142 108 141 98C140 86 136 76 126 68Z" fill="$earIn" opacity=".55"/>');
    }

    String face() {
      var s = '';
      // muzzle
      s += dog
          ? '<path d="M100 104 C113 104 120 112 121 119 C131 121 135 132 128 140 C121 146 111 147 100 147 C89 147 79 146 72 140 C65 132 69 121 79 119 C80 112 87 104 100 104Z" fill="$white"/>'
          : '<ellipse cx="90" cy="126" rx="13" ry="10" fill="$white"/><ellipse cx="110" cy="126" rx="13" ry="10" fill="$white"/>';
      // cheeks
      s += '<ellipse cx="64" cy="120" rx="8" ry="5" fill="#FF8FA3" opacity=".45"/><ellipse cx="136" cy="120" rx="8" ry="5" fill="#FF8FA3" opacity=".45"/>';
      // eyes drawn as curves (happy, sleepy); open eyes are their own layer
      if (mood == 'happy') s += '<path d="M71 102 Q79 91 87 102 M113 102 Q121 91 129 102" fill="none" stroke="$ink" stroke-width="4.5" stroke-linecap="round"/>';
      if (mood == 'sleepy') s += '<path d="M71 100 Q79 106 87 100 M113 100 Q121 106 129 100" fill="none" stroke="$ink" stroke-width="4" stroke-linecap="round"/>';
      if (mood == 'calm' || mood == 'bright') s += '<path d="M71 86 Q78 81 86 84 M114 84 Q122 81 129 86" fill="none" $thin/>';
      final open = mood == 'happy' || mood == 'bright';
      if (dog) {
        s += '<path d="M91 116 Q100 111 109 116 Q108 124 100 126 Q92 124 91 116Z" fill="$ink"/><ellipse cx="96" cy="116" rx="3" ry="1.6" fill="#fff" opacity=".7"/>';
        s += open
            ? '<path d="M100 126 L100 130" $thin/><path d="M86 131 Q100 134 114 131 Q113 147 100 147 Q87 147 86 131Z" fill="$mouth" $thin/><path d="M92 141 Q100 135 108 141 Q106 147 100 147 Q94 147 92 141Z" fill="$tongue"/>'
            : '<path d="M100 126 L100 132 M100 132 Q94 138 88 134 M100 132 Q106 138 112 134" fill="none" $thin/>';
      } else {
        s += '<path d="M94 117 L106 117 L100 124Z" fill="#E87F8E" $thin/>';
        s += open
            ? '<path d="M100 124 L100 128" $thin/><path d="M90 129 Q100 131 110 129 Q109 140 100 140 Q91 140 90 129Z" fill="$mouth" $thin/><path d="M94 136 Q100 132 106 136 Q104 140 100 140 Q96 140 94 136Z" fill="$tongue"/>'
            : '<path d="M100 124 L100 128 M100 128 Q95 133 90 129 M100 128 Q105 133 110 129" fill="none" $thin/>';
        s += '<path d="M54 118 L78 122 M54 128 L78 127 M146 118 L122 122 M146 128 L122 127" stroke="$ink" stroke-width="1.8" stroke-linecap="round" opacity=".6"/>';
        if (sp == 'rabbit' && !open) s += '<rect x="95" y="129" width="5" height="7" rx="1.5" fill="#fff" $thin/><rect x="100" y="129" width="5" height="7" rx="1.5" fill="#fff" $thin/>';
      }
      if (a == 'bow') {
        s += '<path d="M130 58 L112 46 Q109 58 112 72Z" fill="$acc" $thin/><path d="M130 58 L148 46 Q151 58 148 72Z" fill="$acc" $thin/><circle cx="130" cy="59" r="6" fill="$accD" $thin/>';
      }
      return _svg(s);
    }

    faceOpen = face();
    faceClosed = faceOpen;
    canBlink = mood == 'calm' || mood == 'bright'; // open eyes; 'bright' = open eyes + open smile
    // Open eyes are their own layer so they can blink and follow the pointer.
    if (canBlink) {
      eyesOpen = _svg('<ellipse cx="79" cy="100" rx="7" ry="8.5" fill="$ink"/><ellipse cx="121" cy="100" rx="7" ry="8.5" fill="$ink"/>'
          '<circle cx="81.5" cy="96.5" r="2.6" fill="#fff"/><circle cx="123.5" cy="96.5" r="2.6" fill="#fff"/>'
          '<circle cx="76.5" cy="103" r="1.2" fill="#fff" opacity=".8"/><circle cx="118.5" cy="103" r="1.2" fill="#fff" opacity=".8"/>');
      eyesClosed = _svg('<path d="M72 101 Q79 105 86 101 M114 101 Q121 105 128 101" fill="none" stroke="$ink" stroke-width="4" stroke-linecap="round"/>');
    }
    if (a == 'glasses') {
      glasses = _svg('<circle cx="79" cy="100" r="15" fill="rgba(255,255,255,.22)" $o/><circle cx="121" cy="100" r="15" fill="rgba(255,255,255,.22)" $o/><path d="M94 99 Q100 94 106 99" fill="none" $o/>');
    }
    sleepy = mood == 'sleepy';

    if (a == 'bandana') {
      bottomAcc = _svg('<path d="M58 150 Q100 170 142 150 L100 196Z" fill="$acc" $o/><circle cx="88" cy="166" r="2.8" fill="#fff" opacity=".85"/><circle cx="110" cy="164" r="2.8" fill="#fff" opacity=".85"/><circle cx="99" cy="180" r="2.8" fill="#fff" opacity=".85"/>');
    } else if (a == 'collar') {
      // band with a buckle; the tag hangs from it
      bottomAcc = _svg('<path d="M64 148 Q100 166 136 148 L138 160 Q100 180 62 160Z" fill="$acc" $o/>'
          '<path d="M70 156 Q100 170 130 156" fill="none" stroke="$accD" stroke-width="2" opacity=".6"/>'
          '<rect x="89" y="157" width="22" height="15" rx="3.5" fill="#C9CEDA" $thin/><rect x="95" y="161" width="10" height="7" rx="1.5" fill="$acc"/>');
      tag = _svg('<circle cx="100" cy="182" r="7.5" fill="#F5C04A" $thin/><path d="M97 182 L103 182" stroke="#9A6E12" stroke-width="2" stroke-linecap="round"/>');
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
