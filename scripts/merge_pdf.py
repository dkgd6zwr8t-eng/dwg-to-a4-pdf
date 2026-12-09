#!/usr/bin/env python3
"""按页序合并中间 PDF 成品到源 DWG 同目录，命名 <原名>_A4分页.pdf。

用法:
    python merge_pdf.py <srcdir> <dwg>

srcdir  含 page1.pdf ... 的目录
dwg     源 DWG 绝对路径（用于定位输出目录与成品文件名）
"""
import fitz, os, sys, glob


def main():
    srcdir, dwg = sys.argv[1], sys.argv[2]
    pages = sorted(
        glob.glob(os.path.join(srcdir, "page*.pdf")),
        key=lambda x: int("".join(filter(str.isdigit, os.path.basename(x)))),
    )
    if not pages:
        print("NO PAGES", srcdir)
        sys.exit(1)
    out = os.path.splitext(dwg)[0] + "_A4分页.pdf"
    dst = fitz.open()
    for p in pages:
        d = fitz.open(p)
        dst.insert_pdf(d)
        d.close()
    dst.save(out, deflate=True)
    n = dst.page_count
    dst.close()
    print("OK", n, "->", out, os.path.getsize(out))


if __name__ == "__main__":
    main()
