# Asset preparation guide

Put the five public model galleries in the following folders. The matching
filenames are registered in `pubspec.yaml` and centralized in
`lib/core/constants/asset_paths.dart`.

| Model | Folder |
| --- | --- |
| Dacia Logan | `assets/images/cars/dacia_logan/` |
| Dacia Sandero | `assets/images/cars/dacia_sandero/` |
| Peugeot 208 | `assets/images/cars/peugeot_208/` |
| Renault Clio 5 | `assets/images/cars/renault_clio_5/` |
| MG ZS | `assets/images/cars/mg_zs/` |

For each model, use these filenames:

- `front.png`
- `rear.png`
- `side.png`
- `interior.png`

You can add further views (for example, `front_three_quarter.png` or
`dashboard.png`) after adding their paths to the asset manifest and gallery.

Other folders:

- `assets/images/logo/`: company logos and brand marks.
- `assets/images/general/`: banners and other static promotional imagery.
- `assets/images/icons/`: custom static icon artwork.

Prefer transparent PNG for isolated vehicle cutouts and optimized WebP/JPEG
for photographic scenes. Keep image dimensions and framing consistent between
models. Do not bundle individual rental-vehicle condition or inspection
photographs here: those are runtime records and should be stored in Firebase
Storage, associated with the relevant physical vehicle and inspection.

After adding or replacing image files locally, run:

```bash
flutter pub get
flutter run -d chrome
```
