# Extended Gallery design

The app is a quiet frame for personal photographs. Its visual hierarchy is:
photo, playback, folder selection, then preferences. Product slogans and routine
engine status do not occupy the viewing area. Engine errors remain actionable.

## Interface

- Warm, neutral chrome (`#F4F3F1`) and an off-white empty state (`#FAF9F7`).
- Graphite text (`#252527`), secondary labels (`#68686C`) and fine separators.
- A near-black photo canvas (`#111112`) keeps UI colors from competing with images.
- One restrained primary action in the empty state; standard controls for playback.
- Fullscreen chrome overlays the photo and fades away without resizing it. Motion
  respects the operating system's reduced-animation preference.
- System typography on Windows: Segoe UI, with Malgun Gothic for Korean. No Apple
  fonts, Apple symbols, Apple logos or imitation macOS window buttons are bundled.
- Existing keyboard navigation and Korean/English support are retained.

Apple's Human Interface Guidelines informed the emphasis on simplicity, hierarchy,
consistent controls and branding that defers to content. This is an independent
Windows application, not an Apple application or an exact copy of an Apple UI.

References:
- https://developer.apple.com/design/human-interface-guidelines/design-principles
- https://developer.apple.com/design/human-interface-guidelines/layout
- https://developer.apple.com/design/human-interface-guidelines/branding

## Opening animation

On launch, the 96 px mark starts as one centered square. The plus fades and scales
into the square, then a second square emerges behind it. Both frames move equally
in opposite directions while the `ExtendedGallery` wordmark fades in below.
The completed logo and wordmark stay centered together. The sequence lasts
one second including its fade into the app; the image engine starts in parallel.
It runs once per app launch, can be skipped by a click or key press, and is skipped
when the operating system requests reduced animation. Language changes and normal
screen rebuilds do not replay it.

## Original logo: Offset Frame

Two square photographic frames share the same proportions and move diagonally.
The second frame extends beyond the first: several folders, one continuous gallery.
The centered plus in the front frame represents adding folders and extending the gallery.
Rounded inside corners keep the mark legible in small Windows icons. The logo uses
one foreground color and works without a gradient, a mountain pictogram or a font.

- `flutter_app/assets/brand/logo.svg`: full application icon, scalable vector.
- `flutter_app/assets/brand/mark.svg`: transparent monochrome symbol.
- `flutter_app/assets/brand/logo.png`: 1024 px transparent PNG application icon.
- `flutter_app/windows/runner/resources/app_icon.ico`: 16–256 px Windows icon.
- `GalleryMark` in `lib/gallery_design.dart`: matching native Flutter vector drawing.

Keep the proportions and the clear space around the frames. Use the dark tile on
light surfaces and the light symbol on dark surfaces. Avoid decorative effects.
To regenerate the PNG and ICO from the original geometry:

```powershell
python scripts/generate_brand.py
```

The logo was drawn specifically for this project from simple vector geometry.
Project artwork retains the project's existing LICENSE; third-party assets retain
their own licenses. No stock logo or external icon generator is used for the mark.
