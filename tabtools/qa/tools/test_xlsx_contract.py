#!/usr/bin/env python3
# 2026-12-14 | Timothy P Copeland, Karolinska Institutet
"""Check the package-local Excel oracle against deliberately broken sheets."""
from pathlib import Path
import runpy
import subprocess
from tempfile import TemporaryDirectory

from openpyxl import Workbook
from openpyxl.styles import GradientFill, PatternFill


def main():
    checks = runpy.run_path(str(Path(__file__).with_name("check_xlsx.py")))
    sheet = Workbook().active
    nonempty = checks["check_no_empty_rows"]
    wide = checks["check_col_width_at_least"]
    assert not nonempty(sheet).passed, "An empty export passed the row check"
    sheet["B1"] = "Table"
    sheet["B3"] = "Last"
    assert not nonempty(sheet).passed, "Interior blank row went undetected"
    sheet["B2"] = "Middle"
    assert nonempty(sheet).passed, "Populated rows rejected"
    sheet.column_dimensions["B"].width = 28
    assert wide(sheet, "B", 28).passed, "In-memory width ignored"
    assert not wide(sheet, "B", 29).passed, "Width threshold ignored"

    # Exercise the same file-backed no-shading assertion as test_regtab.do.
    sheet["B1"].fill = PatternFill(patternType="darkGrid", fgColor="FFFF0000", bgColor="FF00FF00")
    sheet["B2"].fill = GradientFill(stop=("FFFF0000", "FF00FF00"))
    sheet["B3"].fill = PatternFill(patternType="solid", fgColor="FFFF0000")
    sheet["B4"] = "Unshaded"
    sheet["B4"].fill = PatternFill(fgColor="FFFF0000")
    red = checks["check_fill_color"]
    assert not red(sheet, 1, "255 0 0").passed and not red(sheet, 2, "255 0 0").passed
    assert red(sheet, 3, "255 0 0").passed
    with TemporaryDirectory() as root:
        path = Path(root) / "fills.xlsx"
        sheet.parent.save(path)
        checker = Path(__file__).with_name("check_xlsx_no_fill.py")
        results = []
        for ref in ("B1", "B2", "B3", "B4"):
            receipt = Path(root) / (ref + ".txt")
            command = ["python3", str(checker), str(path), "--sheet", sheet.title,
                       "--cell-no-fill", ref, "--result-file", str(receipt), "--quiet"]
            run = subprocess.run(command, capture_output=True, text=True)
            results.append((run.returncode, receipt.read_text()))
        assert results == [(1, "FAIL")] * 3 + [(0, "PASS")], results


if __name__ == "__main__":
    main()
