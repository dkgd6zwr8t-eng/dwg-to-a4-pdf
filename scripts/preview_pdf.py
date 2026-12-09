#!/usr/bin/env python3
"""渲染中间 PDF 为 PNG 并写质检元数据：纸张尺寸(mm)、横纵、图元数、文本量。

用法:
    python preview_pdf.py <srcdir> <outdir>

srcdir  含 page1.pdf page2.pdf ... 的目录
outdir  预览 PNG 与 _meta.txt 输出目录
"""
import fitz, os, sys, glob


def main():
    srcdir, outdir = sys.argv[1], sys.argv[2]
    os.makedirs(outdir, exist_ok=True)
    pages = sorted(
        glob.glob(os.path.join(srcdir, "page*.pdf")),
        key=lambda x: int("".join(filter(str.isdigit, os.path.basename(x)))),
    )
    lines = []
    for p in pages:
        d = fitz.open(p)
        pg = d[0]
        r = pg.rect
        mmw = r.width / 72 * 25.4
        mmh = r.height / 72 * 25.4
        dr = len(pg.get_drawings())
        tx = len(pg.get_text())
        land = r.width > r.height
        n = os.path.basename(p)
        lines.append(f"{n}: {mmw:.1f}x{mmh:.1f}mm {'L' if land else 'P'} drawings={dr} text={tx}")
        pg.get_pixmap(matrix=fitz.Matrix(1.8, 1.8)).save(os.path.join(outdir, n + ".png"))
        d.close()
    with open(os.path.join(outdir, "_meta.txt"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))
    print("OK", len(lines))


if __name__ == "__main__":
    main()
