*! validation_tabtools_fixture_export_options.do -- synthetic effecttab and puttab exports
*! Author: Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
set varabbrev off
capture log close _all
log using validation_tabtools_fixture_export_options.log, text replace name(_export_options)
if substr("`c(pwd)'", -3, .) != "/qa" {
    log close _export_options
    exit 198
}
local pkg_dir = substr("`c(pwd)'", 1, strlen("`c(pwd)'") - 3)
adopath ++ "`pkg_dir'"
quietly do _qa_fx_a6.do
quietly do _qa_fx_a7.do
quietly do _qa_state.do
local tests 0
local pass 0
local fail 0

python:
from pathlib import Path
from sfi import Macro
import subprocess

def _tt_export_path(ext):
    return Path(Macro.getLocal("base") + "." + ext)

def _tt_export_sheet(sheet, *checks):
    subprocess.run(["python3", "tools/check_xlsx.py", str(_tt_export_path("xlsx")),
                    "--sheet", sheet, *checks], check=True)

def _tt_export_tex(first, second):
    tex = _tt_export_path("tex").read_text(encoding="utf-8")
    assert tex.count(r"\begin{table}") == tex.count(r"\end{table}") == 2
    assert tex.count(r"\caption{" + first + "}") == tex.count(r"\caption{" + second + "}") == 1
    assert tex.index(first) < tex.index(second)
    return tex

def _tt_export_effects():
    _tt_export_sheet("Effects", "--cell", "A1", "Primary effects", "--cell", "D3", "90% CI",
        "--cell", "B4", "Long coefficient label for test", "--cell", "C4", "0.50",
        "--cell", "D4", "(0.09, 0.91)", "--cell", "E4", "0.046",
        "--col-width-at-least", "B", "16", "--col-width-at-most", "B", "17",
        "--font", "Courier New", "--cell-border", "C3", "bottom", "medium",
        "--fill-color", "3", "10 20 30", "--fill-color", "5", "70 80 90", "--cell-no-fill", "C4", "C6",
        "--cell", "B7", "Shown in points", "--italic-cell", "B7")
    md = _tt_export_path("md").read_text(encoding="utf-8")
    assert md.count("### Primary effects") == md.count("### Sensitivity") == 1
    assert md.index("### Primary effects") < md.index("*Shown in points*") < md.index("### Sensitivity")
    assert md.count("| Decrease | -1.00 | (-1.82, -0.18) | 0.046 |") == 2
    tex = _tt_export_tex("Primary effects", "Sensitivity")
    assert tex.count(r"\begin{document}") == tex.count(r"\end{document}") == 1
    assert tex.index(r"\begin{document}") < tex.index(r"\begin{table}[!t]") < tex.index("Primary effects")
    assert tex.rstrip().endswith(r"\end{document}")
    assert tex.count(r"Increase & 2.00 & (0.36, 3.64) & 0.046") == 2

def _tt_export_rows():
    _tt_export_sheet("Rows", "--sheet-count", "2", "--cell", "B2", "id", "--cell", "C2", "y",
        "--font", "Courier New", "--fontsize", "14", "--cell", "B4", "2", "--cell", "C4", "0",
        "--fill-color", "2", "10 20 30", "--fill-color", "4", "70 80 90", "--cell-no-fill", "C3", "C5")
    _tt_export_sheet("Plain", "--cell-no-fill", "B2", "C2", "--cell", "B2", "id",
        "--cell", "C2", "y", "--cell", "B4", "5", "--cell", "C4", "1")
    tex = _tt_export_tex("First rows", "Next rows")
    lines = [row.split(" & ") for row in tex.splitlines() if row[:1].isdigit()]
    assert [(int(i), int(y.split()[0])) for i, y in lines] == [(i, i%2) for i in range(1,7)]
end

* Suspend session destinations so open cannot resolve to a caller's workbook.
foreach sink in workbook markdown latex headershade {
    local old_`sink' : copy global TABTOOLS_set_`sink'
    global TABTOOLS_set_`sink'
}

**# Matrix effects have |b/se| = 2 and a two-sided p-value of 0.0455
local ++tests
tempfile base
capture noisily {
    qa_fx_a6_estmat, clear seed(37)
    tempname estimates
    quietly replace ll = b - invnormal(.95)*se
    quietly replace ul = b + invnormal(.95)*se
    mkmat b ll ul p, matrix(`estimates')
    matrix rownames `estimates' = Long_coefficient_label_for_test Decrease Increase
    effecttab, from(`estimates') effect(Change) level(90) digits(2) ///
        excel("`base'.xlsx") sheet(Effects) title("Primary effects") footnote("Shown in points") ///
        labelwidth(16) font("Courier New") borderstyle(medium) headershade headercolor("10 20 30") ///
        zebra zebracolor("70 80 90") markdown("`base'.md") latex("`base'.tex") ///
        texdocument texopts(placement(!t))
    assert r(ci_level) == 90 & r(markdown_rows) == 3 & r(latex_rows) == 3
    assert "`r(sheet)'" == "Effects" & "`r(xlsx)'" == "`base'.xlsx"
    effecttab, from(`estimates') effect(Change) level(90) digits(2) title("Sensitivity") ///
        markdown("`base'.md") mdappend latex("`base'.tex") texappend
    assert r(ci_level) == 90 & r(markdown_cols) == 4 & r(latex_cols) == 4
    python: _tt_export_effects()
}
local rc = _rc
foreach ext in xlsx md tex {
    capture erase "`base'.`ext'"
}
if `rc' {
    local ++fail
    display as error "FAIL: effecttab workbook and appended documents, rc=" `rc'
}
else local ++pass

**# Odd rows average 20, even rows average 21. Only the latter are the reference.
local ++tests
tempname cells plot
capture noisily {
    qa_fx_a7_labelled, clear seed(37)
    quietly regress x i.y
    collect clear
    quietly collect: margins, dydx(y)
    effecttab, effect(Change) refcat("Even rows") frame(`cells') eplotframe(`plot')
    frame `cells': assert strtrim(A[5]) == "0" & c1[5] == "Even rows" & c1[6] == "-1.00"
    frame `plot': assert _N == 2 & rowtype[1] == "reference" & missing(estimate[1])
    frame `plot': assert rowtype[2] == "effect" & abs(estimate[2]+1) < 1e-12
}
local rc = _rc
capture frame drop `cells'
capture frame drop `plot'
collect clear
if `rc' {
    local ++fail
    display as error "FAIL: effecttab reference label and contrast, rc=" `rc'
}
else local ++pass

**# Alternating outcomes, session shading and a call-specific override
local ++tests
tempfile base
capture noisily {
    qa_fx_a7_labelled, clear seed(37)
    tabtools set headershade on
    puttab id y in 1/3 using "`base'.xlsx", sheet(Rows) title("First rows") ///
        font("Courier New") fontsize(14) headercolor("10 20 30") ///
        zebra zebracolor("70 80 90") latex("`base'.tex")
    assert r(n_datarows) == 3 & r(latex_rows) == 3
    puttab id y in 4/6 using "`base'.xlsx", sheet(Plain) title("Next rows") ///
        noheadershade latex("`base'.tex") texappend
    assert r(n_datarows) == 3 & r(latex_cols) == 2 & "$TABTOOLS_set_headershade" == "on"
    python: _tt_export_rows()
}
local rc = _rc
global TABTOOLS_set_headershade
capture erase "`base'.xlsx"
capture erase "`base'.tex"
if `rc' {
    local ++fail
    display as error "FAIL: puttab workbook and appended rows, rc=" `rc'
}
else local ++pass

**# Without an Excel target, open must leave both the file and caller results alone
local ++tests
tempfile base cause
capture noisily {
    qa_fx_a6_estmat, clear seed(37)
    tempname estimates
    mkmat b ll ul p, matrix(`estimates')
    effecttab, from(`estimates') markdown("`base'.md")
    python: _tt_export_before = _tt_export_path("md").read_bytes()
    capture log close tt_open
    log using "`cause'", text replace name(tt_open) nomsg
    qa_fx_a6_estmat, clear seed(37)
    qa_state_snapshot, tag(tt_open_effect) rreturn
    * expect: REFUSED
    capture noisily effecttab, from(`estimates') markdown("`base'.md") title("Overwrite") open
    local refusal = _rc
    qa_state_compare, tag(tt_open_effect)
    log close tt_open
    assert `refusal' == 198
    python: assert "open requires xlsx() or excel()" in Path(Macro.getLocal("cause")).read_text()
    python: assert _tt_export_path("md").read_bytes() == _tt_export_before
}
local rc = _rc
capture log close tt_open
capture erase "`base'.md"
if `rc' {
    local ++fail
    display as error "FAIL: effecttab open without a workbook, rc=" `rc'
}
else local ++pass

**# puttab must copy its r() input before any helper overwrites it
local ++tests
tempfile base cause
capture noisily {
    qa_fx_a6_estmat, clear seed(37)
    puttab, matrix(r(b)) markdown("`base'.md")
    assert r(n_datarows) == 1 & r(markdown_rows) == 1
    python: assert "| b | 0.50 | -1 | 2 |" in _tt_export_path("md").read_text()
    python: _tt_export_before = _tt_export_path("md").read_bytes()
    capture log close tt_open
    log using "`cause'", text replace name(tt_open) nomsg
    qa_fx_a6_estmat, clear seed(37)
    qa_state_snapshot, tag(tt_open_put) rreturn
    * expect: REFUSED
    capture noisily puttab, matrix(r(b)) markdown("`base'.md") title("Overwrite") open
    local refusal = _rc
    qa_state_compare, tag(tt_open_put)
    log close tt_open
    assert `refusal' == 198
    python: assert "open requires using" in Path(Macro.getLocal("cause")).read_text()
    python: assert _tt_export_path("md").read_bytes() == _tt_export_before
}
local rc = _rc
capture log close tt_open
capture erase "`base'.md"
if `rc' {
    local ++fail
    display as error "FAIL: puttab open without a workbook, rc=" `rc'
}
else local ++pass

foreach sink in workbook markdown latex headershade {
    global TABTOOLS_set_`sink' : copy local old_`sink'
}

**# Summary
display "RESULT: validation_tabtools_fixture_export_options tests=`tests' pass=`pass' fail=`fail'"
log close _export_options
if `fail' exit 1
