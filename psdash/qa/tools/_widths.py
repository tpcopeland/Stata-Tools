"""Effective column width, the one reader every xlsx tool shares.

Self-contained (duck-typed worksheet, no openpyxl import) so it can be deployed
next to the standalone check_xlsx.py / excel_analyzer.py copies.

Two openpyxl traps this exists to avoid:

* ``ws.column_dimensions["D"].width`` returns 13.0 for a column the file never
  sized (openpyxl's ColumnDimension default) and silently creates the entry.
* A grouped ``<col min="3" max="5" width="25">`` is stored under its first
  letter only, so ``column_dimensions["D"]`` does not see the range.

Units are the file's own ``<col width>`` units (what an explicit width is
measured in). An unset column takes, in order, the sheet's
``<sheetFormatPr defaultColWidth>`` and then the width Excel gives
``baseColWidth`` (default 8) characters: ECMA-376 18.3.1.81 defines that as
base characters plus 5 px of padding/gridline at the maximum glyph width
(7 px, Calibri 11), and Excel rounds the pixel width up to a multiple of 8
(61 -> 64 px). 64 px is stored as 64/7 truncated to 1/256 = 9.140625 (the value
in the ``<col>`` element of a default-width column; the Excel UI shows the same
column as 8.43 because it omits the 5 px of padding).
"""
from __future__ import annotations

import re

_MAX_GLYPH_PX = 7
_PADDING_PX = 5


def _default_from_base(base_col_width: float = 8) -> float:
    pixels = int(base_col_width * _MAX_GLYPH_PX + _PADDING_PX)
    pixels = -(-pixels // 8) * 8  # Excel rounds up to a multiple of 8 px
    return int(pixels / _MAX_GLYPH_PX * 256) / 256


DEFAULT_COLUMN_WIDTH = _default_from_base(8)  # 9.140625


def sheet_default_width(ws) -> float:
    """Width of a column no ``<col>`` element covers, per the sheet's own format."""
    fmt = getattr(ws, "sheet_format", None)
    default = getattr(fmt, "defaultColWidth", None)
    if default:
        return float(default)
    base = getattr(fmt, "baseColWidth", None)
    if base and base != 8:
        return _default_from_base(base)
    return DEFAULT_COLUMN_WIDTH


def _letter_index(letters) -> int | None:
    """1-based index of a column letter ("A" -> 1, "AA" -> 27), else None."""
    if not isinstance(letters, str) or not letters.isalpha() or not letters.isascii():
        return None
    idx = 0
    for ch in letters.upper():
        idx = idx * 26 + (ord(ch) - ord("A") + 1)
    return idx


def effective_column_width(ws, idx: int) -> float:
    """Width of 1-based column ``idx``, honouring grouped ``<col min max>`` ranges."""
    dims = getattr(ws, "column_dimensions", {})
    # Read without indexing: indexing creates an entry and fabricates width 13.0.
    for dim in list(dims.values()):
        lo = getattr(dim, "min", None)
        hi = getattr(dim, "max", None)
        width = getattr(dim, "width", None)
        if lo is None or hi is None:
            # A dimension sized in memory (never saved and reloaded) has no
            # min/max yet; it covers exactly its own letter.
            lo = hi = _letter_index(getattr(dim, "index", None))
        if lo is None or hi is None or not width:
            continue
        if lo <= idx <= hi:
            return float(width)
    return sheet_default_width(ws)


# ---------------------------------------------------------------------------
# Displayed text: what a cell's content measures, for width-fit checks.
# ---------------------------------------------------------------------------

def stringify(value) -> str:
    """A cell value as text: integral floats without ".0", None as ""."""
    if value is None:
        return ""
    if isinstance(value, float):
        if value.is_integer():
            return str(int(value))
        # Python float repr is already the shortest form (no trailing zeros);
        # stripping characters would corrupt scientific notation (1e-10 ->
        # "1e-1").
        return str(value)
    return str(value).strip()


_NUMFMT_SECTION = re.compile(
    r"^(?P<int>[#0,]*[#0])?(?:\.(?P<dec>0*#*))?(?P<pct>%)?$")


def display_text(cell) -> str:
    """Estimate the text a cell DISPLAYS, for width-fit measurement.

    A number carrying a plain numeric format (digit placeholders ``0``/``#``,
    an optional thousands separator, decimals, an optional ``%``) is rendered
    through that format, so 0.123456789 under ``0.00`` measures as "0.12"
    and 1234567.891 under ``#,##0.00`` as "1,234,567.89".  Everything else
    -- text, General, dates, scientific, sectioned or literal-bearing formats
    -- is measured as the stored value.
    """
    value = cell.value
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return stringify(value)
    fmt = getattr(cell, "number_format", None) or "General"
    match = _NUMFMT_SECTION.match(fmt)
    if fmt == "General" or match is None or not (match["int"] or match["dec"]):
        return stringify(value)
    if value != value or value in (float("inf"), float("-inf")):
        return stringify(value)
    int_part, dec_part = match["int"] or "", match["dec"] or ""
    if match["pct"]:
        value = value * 100
    text = f"{abs(value):,.{len(dec_part)}f}" if "," in int_part \
        else f"{abs(value):.{len(dec_part)}f}"
    whole, _, frac = text.partition(".")
    # Optional (#) decimal places drop their trailing zeros.
    frac = frac[:dec_part.count("0")] + frac[dec_part.count("0"):].rstrip("0")
    min_int = int_part.count("0")
    if min_int == 0 and whole == "0":
        whole = ""
    elif "," not in int_part:
        whole = whole.zfill(min_int)
    text = whole + ("." + frac if "." in fmt else "")
    # Excel keeps the sign of a negative that rounds to zero ("-0.00").
    return ("-" if value < 0 else "") + text + ("%" if match["pct"] else "")
