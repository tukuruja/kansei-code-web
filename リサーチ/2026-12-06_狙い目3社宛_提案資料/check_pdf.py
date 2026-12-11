#!/usr/bin/env python3
"""PDF の点検: ①ページ数 ②本文が脚注帯（下端）にかかる・はみ出す文字 ③一覧画像（目視用）
実行: python3 check_pdf.py build/X_提案資料.pdf [...]  → review/<名前>_一覧.png
"""
import sys, pathlib, fitz
from PIL import Image
D = pathlib.Path(__file__).parent
bad_total = 0
for p in sys.argv[1:]:
    doc = fitz.open(p)
    name = pathlib.Path(p).stem
    print(f"== {name}: {doc.page_count} 枚")
    thumbs = []
    for i, pg in enumerate(doc):
        H = pg.rect.height  # 540pt = 720px
        limit = H * (672 / 720)   # 本文の下端（padding-bottom 48px）
        foot0 = H * (684 / 720)   # 脚注の文字の上端の目安
        for b in pg.get_text("dict")["blocks"]:
            for l in b.get("lines", []):
                for s in l["spans"]:
                    t = s["text"].strip()
                    if not t:
                        continue
                    y0, y1 = s["bbox"][1], s["bbox"][3]
                    is_foot = s["size"] < 9.3 and y0 >= foot0 - 2
                    if not is_foot and y1 > limit + 1:
                        bad_total += 1
                        print(f"  NG p{i+1}: 本文が下端を越える y1={y1/H*720:.0f}px size={s['size']:.1f}「{t[:30]}」")
                    if s["bbox"][2] > pg.rect.width - 1:
                        bad_total += 1
                        print(f"  NG p{i+1}: 右端を越える「{t[:30]}」")
        pix = pg.get_pixmap(matrix=fitz.Matrix(0.5, 0.5))
        thumbs.append(Image.frombytes("RGB", (pix.width, pix.height), pix.samples))
    w, h = thumbs[0].size
    cols = 4; rows = (len(thumbs) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * w + (cols + 1) * 8, rows * h + (rows + 1) * 8), "#888")
    for k, im in enumerate(thumbs):
        sheet.paste(im, (8 + (k % cols) * (w + 8), 8 + (k // cols) * (h + 8)))
    out = D / "review" / f"{name}_一覧.png"
    sheet.save(out)
    print("  一覧:", out.name)
print("NG 合計", bad_total)
