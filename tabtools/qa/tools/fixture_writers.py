"""Workbook oracles for validation_tabtools_fixture_writers.do.
Timothy P Copeland, Karolinska Institutet
"""

from contextlib import closing
from math import log
from pathlib import Path
import re

from openpyxl import load_workbook
from sfi import Macro


def _table(sheet, expected):
    """Check all cells starting at B2, including empty cells and physical extent."""
    rows = list(sheet.iter_rows(min_row=2, min_col=2, values_only=True))
    assert len(rows) == len(expected), (sheet.title, len(rows), len(expected))
    for index, (row, want) in enumerate(zip(rows, expected), 2):
        got = tuple("" if value is None else value for value in row)
        assert got == want, (sheet.title, index, got, want)


def roundtrip():
    case = Macro.getLocal("case")
    if case == "names":
        stem = "abcdefghijklmnopqrstuvwxyz_1234"
        expected = [(stem + "a", stem + "b", "y", "Y")]
        for i in range(1, 21):
            y, cap_y = ("2", "11") if i % 2 else ("0", "-9")
            expected.append((str(i), str(-i), y, cap_y))
    elif case == "codes":
        codes = ("3000000000", "3000000001", "-7", "2", "20")
        expected = [("code", "y")] + [(codes[i // 3], str(i + 1)) for i in range(15)]
    elif case == "strings":
        names = Macro.getLocal("corpus").split()
        assert len(names) == 9
        expected = [("id", "text")] + [
            (str(i), Macro.getGlobal(name)) for i, name in enumerate(names, 1)
        ]
    else:
        labels = ["One Å", "Long label " + "L" * 120, "Five", "Nine"]
        if case == "gaps":
            labels[2] = "5"
        expected = [("id", "group", "x", "text")]
        for i in range(1, 2 if case == "single" else 41):
            expected.append((str(i), labels[(i - 1) // 10], "" if case == "missing" else str(i),
                             "Ångström" if i % 2 else "plain"))
    with closing(load_workbook(Macro.getLocal("book"))) as workbook:
        for name in ("Source", "Stack"):
            _table(workbook[name], expected)


def network():
    case = Macro.getLocal("case")
    # Micro tier has 900 observations per arm. Group odds double at each step.
    pairs = [(1, 1), (1, 2), (1, 3), (2, 2), (2, 4), (3, 3), (3, 4), (4, 1), (4, 4)]
    if case == "covariance":
        diag, off = f"{8/900:.6f}", f"{4/900:.6f}"
        expected = [("", "B_A", "C_A"), ("B_A", diag, off), ("C_A", off, diag)]
    elif case == "reversed":
        expected = [("", "study", "from", "to", "md", "logor")]
        for study, start, end in [(1, 2, 1), (1, 3, 1), (1, 3, 2), (2, 4, 2), (3, 4, 3), (4, 4, 1)]:
            delta = end - start
            rowname = f"s{study}_{'ABCD'[start-1]}{'ABCD'[end-1]}"
            expected.append((rowname, str(study), str(start), str(end), str(delta), f"{delta*log(2):.6f}"))
    else:
        if case == "disconnected":
            pairs = [(1, 1), (1, 2), (3, 3), (3, 4)]
        elif case == "study":
            pairs = pairs[:3]
        expected = [("study", "trt", "n", "events")]
        for study, trt in pairs:
            count = (450, 600, 720, 800)[trt - 1]
            if (study, trt) == (1, 1):
                count = {"zero": 0, "full": 900}.get(case, count)
            expected.append((str(study), str(trt), "900", str(count)))
    with closing(load_workbook(Macro.getLocal("book"))) as workbook:
        _table(workbook["Network"], expected)


def domain():
    """The vendored sweep exposes the actual expanded command in local cmd."""
    cmd = Macro.getLocal("cmd")
    path = re.search(r'using "([^"]+)"', cmd).group(1)
    option, value = re.search(r'(font|digits|hlines|vlines|boldrows|counts|layout|spacing)\(([^)]*)\)', cmd).groups()
    domain.last_control = (path, Path(path).read_bytes())
    with closing(load_workbook(path)) as workbook:
        if option in ("layout", "spacing"):
            first = [("1", "1"), ("2", "0")]
            second = [("3", "1"), ("4", "0")]
            if value.lower() == "hstack":
                expected = [a + b for a, b in zip(first, second)]
            else:
                gap = int(value) if option == "spacing" else 0
                expected = first + [("", "")] * gap + second
            _table(workbook["Stack"], expected)
            return
        sheet = workbook["Source"]
        digits = int(value) if option == "digits" else 2
        counts = value.split() if option == "counts" else []
        expected = [("id", "score", "y")]
        for i in range(1, 4):
            expected.append(("<3" if "id" in counts and i < 3 else str(i),
                             f"{i + .25:.{digits}f}",
                             "<3" if "y" in counts and i % 2 else str(i % 2)))
        _table(sheet, expected)
        for row in sheet.iter_rows(min_row=2, min_col=2):
            for cell in row:
                if option == "font":
                    assert cell.font.name == (value.strip('"') or "Arial")
                if option == "vlines":
                    assert cell.border.right.style == ("thin" if cell.column - 1 == int(value) else None)
                if cell.row > 2 and option == "hlines":
                    assert cell.border.top.style == ("thin" if cell.row - 2 == int(value) else None)
                if cell.row > 2 and option == "boldrows":
                    assert cell.font.bold == (cell.row - 2 == int(value))


def check_last_control():
    path = Macro.getLocal("book")
    assert domain.last_control == (path, Path(path).read_bytes())


def files():
    root = Path(Macro.getLocal("root"))
    return {p.relative_to(root): p.read_bytes() for p in root.rglob("*") if p.is_file()}


def check_files(before):
    after = files()
    assert after == before, [
        str(k) for k in after.keys() | before.keys() if after.get(k) != before.get(k)
    ]
