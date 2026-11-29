"""Extract WBC, neutrophils %, lymphocytes %, and CRP from uploaded lab PDFs or images."""

import os
import re
import subprocess
import tempfile
from pathlib import Path

from api.validation import LAB_RANGES

_PATTERNS = {
    "wbc": [
        r"(?:wbc|white\s+blood\s+cells?|total\s+leukocyte\s+count|tlc)\b[^\d\n]{0,25}(\d+(?:\.\d+)?)",
    ],
    "neutrophils": [
        r"(?:neutrophils?|neut|polymorphs?)\b[^\d\n]{0,25}(\d+(?:\.\d+)?)",
    ],
    "lymphocytes": [
        r"(?:lymphocytes?|lymph)\b[^\d\n]{0,25}(\d+(?:\.\d+)?)",
    ],
    "crp": [
        r"(?:c[\s-]*reactive\s+protein|crp|hs[\s-]*crp)\b[^\d\n]{0,25}(\d+(?:\.\d+)?)",
    ],
}


def _run_pdftotext(pdf_path: Path) -> str:
    try:
        res = subprocess.run(
            ["pdftotext", str(pdf_path), "-"],
            capture_output=True,
            text=True,
            timeout=10,
        )
        return res.stdout if res.returncode == 0 else ""
    except Exception:
        return ""


def _run_tesseract(img_path: Path) -> str:
    try:
        res = subprocess.run(
            ["tesseract", str(img_path), "stdout", "--psm", "6"],
            capture_output=True,
            text=True,
            timeout=15,
        )
        return res.stdout if res.returncode == 0 else ""
    except Exception:
        return ""


def extract_text_from_bytes(data: bytes, filename: str = "", mime_type: str = "") -> str:
    """Extract readable text from a PDF or image byte payload."""
    ext = Path(filename).suffix.lower()
    is_pdf = ext == ".pdf" or "pdf" in mime_type.lower()

    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)
        if is_pdf:
            pdf_file = tmp / "report.pdf"
            pdf_file.write_bytes(data)
            text = _run_pdftotext(pdf_file)
            if len(text.strip()) >= 15:
                return text
            # Scanned PDF fallback: render first page and run OCR
            try:
                prefix = tmp / "page"
                subprocess.run(
                    ["pdftoppm", "-png", "-r", "200", "-f", "1", "-l", "1", str(pdf_file), str(prefix)],
                    capture_output=True,
                    timeout=15,
                )
                imgs = sorted(tmp.glob("page*.png"))
                if imgs:
                    return _run_tesseract(imgs[0])
            except Exception:
                return text
            return text

        img_ext = ext if ext in {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".tif", ".tiff"} else ".png"
        img_file = tmp / f"report{img_ext}"
        img_file.write_bytes(data)
        return _run_tesseract(img_file)


def parse_labs_from_text(text: str) -> dict[str, float]:
    """Parse lab values from extracted report text, keeping only values inside valid clinical bounds."""
    out: dict[str, float] = {}
    for field, patterns in _PATTERNS.items():
        lo, hi, _ = LAB_RANGES[field]
        for pat in patterns:
            m = re.search(pat, text, re.IGNORECASE)
            if m:
                try:
                    val = float(m.group(1))
                    if lo <= val <= hi:
                        out[field] = val
                        break
                except ValueError:
                    continue
    # Normalize WBC if reported in cells/uL (e.g. 8500 -> 8.5)
    if "wbc" not in out:
        m = re.search(r"(?:wbc|white\s+blood\s+cells?|tlc)\b[^\d\n]{0,25}(\d{4,5}(?:\.\d+)?)", text, re.IGNORECASE)
        if m:
            try:
                val = float(m.group(1)) / 1000.0
                lo, hi, _ = LAB_RANGES["wbc"]
                if lo <= val <= hi:
                    out["wbc"] = round(val, 2)
            except ValueError:
                pass
    return out


def extract_labs(data: bytes, filename: str = "", mime_type: str = "") -> dict:
    """Extract and parse lab biomarkers from an uploaded PDF or image."""
    text = extract_text_from_bytes(data, filename=filename, mime_type=mime_type)
    extracted = parse_labs_from_text(text)
    return {"extracted": extracted, "text_found": bool(text.strip())}
