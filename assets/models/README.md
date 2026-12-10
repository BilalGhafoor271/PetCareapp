# On-device models

The "AI cartoon" (`lib/core/avatar/pet_toon.dart`) redraws the pet's cut-out with these models, on the phone.
They are tried in order (`_models`): the first that loads and runs draws the cartoon.

| Order | File | Style | Layout | Source | Size |
|---|---|---|---|---|---|
| 1 | `face_paint_v2.onnx` | Soft painted portrait | 1×3×512×512, RGB in -1..1 | AnimeGANv2 Face Paint v2 (`face_paint_512_v2_0.onnx`), Hugging Face `akhaliq/AnimeGANv2-ONNX` | 8.6 MB |
| 2 (fallback) | `face_portrait.onnx` | Painted portrait | 1×3×H×W, RGB in -1..1 | AnimeGAN Face Portrait, Hugging Face `frankminors123/AnimeGAN_Face_Portrait_ONNX` | 10 MB |

SHA-256:
- `face_paint_v2.onnx`: `1381b17ed988e14a1f3cf8954d88073c0884ff4b70128ebe599f0d6021bca63e`
- `face_portrait.onnx`: `116058adc1de214f42e929e157dc0f98f188d8d4771640293c0d6a92035649ce`

## Licence: check before a store release

Neither upload has a licence file, and the AnimeGAN family's original terms allow **non-commercial use
only**; commercial use needs written permission from the author. Get permission, or replace these
models, before publishing Petlee on the App Store or Google Play.
