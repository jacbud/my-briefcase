"""Run against the packaged worker using synthetic bilingual documents."""
import io, subprocess, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

worker = Path(sys.argv[1]).resolve()
def extract(ext,data):
    return subprocess.run([worker,ext],input=data,stdout=subprocess.PIPE,timeout=60,check=True).stdout.decode().lower()

image=Image.new("RGB",(1500,440),"white")
ImageDraw.Draw(image).multiline_text((55,60),"Faktura za energię elektryczną\nŁódź 2026\nInvoice number 987654",font=ImageFont.truetype("arial.ttf",65),fill="black",spacing=22)
for ext in ("png","pdf"):
    buf=io.BytesIO()
    image.save(buf,format=ext)
    text=extract(ext,buf.getvalue())
    print(ext,ascii(text))
    assert all(w in text for w in ("faktura","invoice","987654","łódź"))
assert "invoice" in extract("txt",b"invoice")
print("Bilingual image and scanned PDF passed")

# A tiny white text layer cannot be recognized visually.
content = b"BT /F1 1 Tf 1 g 30 400 Td (EmbeddedInvoice7823) Tj ET"
objects = [
    b"<< /Type /Catalog /Pages 2 0 R >>",
    b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>",
    b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>",
    b"<< /Length %d >>\nstream\n" % len(content) + content + b"\nendstream",
]
pdf = bytearray(b"%PDF-1.4\n")
offsets = []
for number, obj in enumerate(objects,1):
    offsets.append(len(pdf))
    pdf.extend(b"%d 0 obj\n" % number + obj + b"\nendobj\n")
start = len(pdf)
pdf.extend(b"xref\n0 6\n0000000000 65535 f \n")
for offset in offsets:
    pdf.extend(b"%010d 00000 n \n" % offset)
pdf.extend(b"trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % start)
assert "embeddedinvoice7823" in extract("pdf",pdf)
print("Embedded PDF text passed")
