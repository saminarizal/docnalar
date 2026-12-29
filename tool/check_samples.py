"""Opens files that the tests converted with LibreOffice, Poppler and the Python Office libraries."""
import pathlib
import subprocess
import sys

import docx
import openpyxl
import pptx

folder = pathlib.Path(sys.argv[1])


def text(pdf):
    return subprocess.run(["pdftotext", "-layout", pdf, "-"], check=True, capture_output=True, text=True).stdout


def pages(pdf):
    info = subprocess.run(["pdfinfo", pdf], check=True, capture_output=True, text=True).stdout
    return int(next(x.split()[1] for x in info.splitlines() if x.startswith("Pages")))


def expect(ok, what):
    print("ok  " if ok else "FAIL", what)
    if not ok:
        sys.exit(1)


d = docx.Document(folder / "contoh-word.docx")
expect(any("Surat Keterangan" in p.text for p in d.paragraphs), "python-docx reads the Word file")
p = pptx.Presentation(folder / "contoh-pp.pptx")
expect(len(p.slides) == 2 and any(s.has_text_frame and "Surat" in s.text_frame.text for s in p.slides[0].shapes),
       "python-pptx reads the slides")
s = openpyxl.load_workbook(folder / "contoh-excel.xlsx").active
values = [c for row in s.iter_rows(values_only=True) for c in row]
expect(25 in values and "3171000000000001" in values, "openpyxl reads numbers and long IDs")

for name, count in (("contoh-word.docx", 2), ("contoh-pp.pptx", 2), ("contoh-excel.xlsx", None),
                    ("contoh-sertifikat.docx", 1), ("contoh-sertifikat.pptx", 1), ("contoh-surat.docx", 1)):
    subprocess.run(["soffice", "--headless", "--convert-to", "pdf", "--outdir", folder / "lo", folder / name],
                   check=True, capture_output=True)
    pdf = folder / "lo" / (pathlib.Path(name).stem + ".pdf")
    print(f"{name}: {pages(pdf)} pages", text(pdf)[:300])
    words = {"contoh-sertifikat": "Nama Contoh", "contoh-surat": "Hormat kami"}.get(pathlib.Path(name).stem, "Surat Keterangan")
    expect(words in text(pdf) and (count is None or pages(pdf) == count), f"LibreOffice opens {name}")

for name in ("dari-word.pdf", "dari-excel.pdf", "dari-pp.pdf"):
    print(f"--- {name}: {pages(folder / name)} pages")
    print("\n".join(text(folder / name).splitlines()[:45]))
