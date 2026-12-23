#!/usr/bin/env python3
"""Render sample pages of the printable books for the shop (app + anacan.az/books).

Usage: python3 scripts/books/render-previews.py <pdf_dir> <out_dir>
  <pdf_dir> holds <book_id>.pdf (e.g. 2_03.pdf); writes <out_dir>/<book_id>-1..3.webp.

Page 1 of every PDF is the cover, which the shop already shows, so the samples are the first three
pages after it (the "about this book" page and the first activities). Each page is rendered small
(900 px wide) with a light "NÜMUNƏ · Anacan" mark, so it shows the quality without being a print copy.
Upload the files to the public `book-covers` bucket under `previews/` (docs/PRINTABLE_BOOKS.md).
Needs pdftoppm (poppler) and Pillow.
"""
import pathlib, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFont

FIRST_PAGE, COUNT, WIDTH = 2, 3, 900
FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'


def mark(page: Image.Image) -> Image.Image:
    page = page.convert('RGBA')
    layer = Image.new('RGBA', page.size, (0, 0, 0, 0))
    font = ImageFont.truetype(FONT, int(page.width * 0.075))
    text = 'NÜMUNƏ · Anacan'
    box = ImageDraw.Draw(layer).textbbox((0, 0), text, font=font)
    stamp = Image.new('RGBA', (box[2] - box[0] + 40, box[3] - box[1] + 40), (0, 0, 0, 0))
    ImageDraw.Draw(stamp).text((20 - box[0], 20 - box[1]), text, font=font, fill=(214, 64, 69, 70))
    stamp = stamp.rotate(35, expand=True, resample=Image.BICUBIC)
    for y in (0.18, 0.62):
        layer.alpha_composite(stamp, ((page.width - stamp.width) // 2, int(page.height * y) - stamp.height // 4))
    return Image.alpha_composite(page, layer).convert('RGB')


def main(pdf_dir: str, out_dir: str) -> None:
    out = pathlib.Path(out_dir); out.mkdir(parents=True, exist_ok=True)
    pdfs = sorted(pathlib.Path(pdf_dir).glob('*.pdf'))
    for pdf in pdfs:
        with tempfile.TemporaryDirectory() as tmp:
            last = FIRST_PAGE + COUNT - 1
            subprocess.run(['pdftoppm', '-f', str(FIRST_PAGE), '-l', str(last), '-scale-to-x', str(WIDTH), '-scale-to-y', '-1',
                            '-png', str(pdf), f'{tmp}/p'], check=True)
            pages = sorted(pathlib.Path(tmp).glob('p-*.png'))
            if len(pages) != COUNT: raise SystemExit(f'{pdf.name}: expected {COUNT} pages, got {len(pages)}')
            for index, png in enumerate(pages, 1):
                mark(Image.open(png)).save(out / f'{pdf.stem}-{index}.webp', 'WEBP', quality=72, method=6)
    print(f'{len(pdfs)} books, {len(pdfs) * COUNT} pages -> {out}')


if __name__ == '__main__':
    if len(sys.argv) != 3: raise SystemExit(__doc__)
    main(sys.argv[1], sys.argv[2])
