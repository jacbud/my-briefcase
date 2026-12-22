"""Prepare pinned Windows OCR runtime. Run once before building, never at app startup."""
from pathlib import Path
from urllib.request import urlopen
from hashlib import sha256
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1] / ".local"
ocr = root / "ocr"
(ocr / "tessdata").mkdir(parents=True, exist_ok=True)

def fetch(path, url, expected):
    data = path.read_bytes() if path.exists() else urlopen(url, timeout=90).read()
    if sha256(data).hexdigest().upper() != expected:
        raise ValueError(f"Unexpected digest for {path.name}")
    path.write_bytes(data)

fetch(root / "tess.zip", "https://api.nuget.org/v3-flatcontainer/tesseract/5.2.0/tesseract.5.2.0.nupkg",
      "202D82FC7C7D8384DF7DA57206D5E1F456CCDABD648C46E67CDFAA3A911D4795")
with ZipFile(root / "tess.zip") as package:
    for dll in ("leptonica-1.82.0.dll", "tesseract50.dll"):
        (ocr / dll).write_bytes(package.read("x64/" + dll))
for lang, digest in {
    "eng":"7D4322BD2A7749724879683FC3912CB542F19906C83BCC1A52132556427170B2",
    "pol":"C4476CDBC0E33D898D32345122B7BE1CBF85ACE15F920F06C7714756E1EF79B2",
}.items():
    fetch(ocr / "tessdata" / (lang+".traineddata"),
          f"https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/4.1.0/{lang}.traineddata", digest)
fetch(ocr / "LICENSE-Leptonica.txt", "https://raw.githubusercontent.com/DanBloomberg/leptonica/1.82.0/leptonica-license.txt",
      "87829ABB5BBB00B55A107365DA89E9A33F86C4250169E5A1E5588505BE7D5806")
fetch(ocr / "LICENSE-Tesseract.txt", "https://raw.githubusercontent.com/tesseract-ocr/tesseract/5.2.0/LICENSE",
      "CFC7749B96F63BD31C3C42B5C471BF756814053E847C10F3EB003417BC523D30")
