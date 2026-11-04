"""Pull the embedded tile and rider bitmaps out of the Canva PDF."""
import sys
import fitz

S = sys.argv[1]
d = fitz.open(S + '/canva/logo.pdf')
for i, x in enumerate(d[0].get_images(full=True)):
    p = fitz.Pixmap(d, x[0])
    if p.n > 4 or p.colorspace is None or p.colorspace.n > 3:
        p = fitz.Pixmap(fitz.csRGB, p)
    p.save(S + f'/work/embed{i}.png')
    if x[1]:
        fitz.Pixmap(d, x[1]).save(S + f'/work/embed{i}_mask.png')
