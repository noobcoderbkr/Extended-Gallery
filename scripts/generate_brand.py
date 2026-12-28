"""Render the project's original vector geometry into Windows/PNG brand assets."""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / 'flutter_app/assets/brand'
INK = '#252527'
PAPER = '#FAF9F7'


def render(size: int, *, tile: bool = True, white: bool = False) -> Image.Image:
    factor = 4
    scale = size * factor / 64
    image = Image.new('RGBA', (size * factor, size * factor))
    draw = ImageDraw.Draw(image)
    def rect(box, radius, *, fill=None, outline=None, width=0):
        draw.rounded_rectangle(tuple(round(n * scale) for n in box),
            radius=round(radius * scale), fill=fill, outline=outline,
            width=round(width * scale))
    background = INK if tile else PAPER
    foreground = PAPER if tile or white else INK
    if tile:
        rect((0, 0, 64, 64), 15, fill=background)
    # Pillow strokes sit inside the rectangle; expand by half the SVG stroke.
    rect((10.5, 10.5, 42.5, 42.5), 6, outline=foreground, width=3)
    rect((21, 21, 54, 54), 6.5, fill=background)
    rect((21.5, 21.5, 53.5, 53.5), 6, outline=foreground, width=3)
    rect((30.5, 36, 44.5, 39), 1.5, fill=foreground)
    rect((36, 30.5, 39, 44.5), 1.5, fill=foreground)
    return image.resize((size, size), Image.Resampling.LANCZOS)


def main():
    DEST.mkdir(parents=True, exist_ok=True)
    render(1024).save(DEST / 'logo.png')
    render(256).save(ROOT / 'flutter_app/windows/runner/resources/app_icon.ico',
        sizes=[(16, 16), (20, 20), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    (DEST / 'logo.svg').write_text('''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
  <title>Extended Gallery — Offset Frame</title>
  <rect width="64" height="64" rx="15" fill="#252527"/>
  <rect x="12" y="12" width="29" height="29" rx="4.5" fill="none" stroke="#FAF9F7" stroke-width="3"/>
  <rect x="21" y="21" width="33" height="33" rx="6.5" fill="#252527"/>
  <rect x="23" y="23" width="29" height="29" rx="4.5" fill="none" stroke="#FAF9F7" stroke-width="3"/>
  <path d="M32 37.5h11M37.5 32v11" fill="none" stroke="#FAF9F7" stroke-width="3" stroke-linecap="round"/>
</svg>
''', encoding='utf-8')
    (DEST / 'mark.svg').write_text('''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
  <title>Extended Gallery — Offset Frame mark</title>
  <defs><mask id="front"><rect width="64" height="64" fill="white"/><rect x="21" y="21" width="33" height="33" rx="6.5" fill="black"/></mask></defs>
  <g fill="none" stroke="#252527" stroke-width="3">
    <rect x="12" y="12" width="29" height="29" rx="4.5" mask="url(#front)"/>
    <rect x="23" y="23" width="29" height="29" rx="4.5"/>
    <path d="M32 37.5h11M37.5 32v11" stroke-linecap="round"/>
  </g>
</svg>
''', encoding='utf-8')
    print('Original Offset Frame logo, PNG and multi-resolution Windows icon generated.')


if __name__ == '__main__':
    main()
