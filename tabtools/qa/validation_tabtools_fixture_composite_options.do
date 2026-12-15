*! validation_tabtools_fixture_composite_options.do -- synthetic contrasts and keyed rate rows
*! Author: Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
set varabbrev off
if substr("`c(pwd)'", -3, .) != "/qa" exit 198
local pkg_dir = substr("`c(pwd)'", 1, strlen("`c(pwd)'") - 3)
adopath ++ "`pkg_dir'"
capture log close _all
log using validation_tabtools_fixture_composite_options.log, text replace
quietly do _qa_fx_a6.do
quietly do _qa_fx_a7.do
quietly do _qa_state.do
quietly tabtools set clear
java set heapmax 256m
local tests 0
local pass 0
local fail 0

* The companion carries full precision. The source display rounds to one
* decimal, too few to recover either of the first row's confidence limits.
program define _tt_comp_source
    args effects companion
    tempname estimates
    quietly mkmat b ll ul p, matrix(`estimates')
    matrix rownames `estimates' = First Second Third
    quietly effecttab, from(`estimates') frame(`effects') eplotframe(`companion') digits(1)
end

python:
from pathlib import Path
from openpyxl import load_workbook
from sfi import Macro
import subprocess

def _tt_comp_check():
    base = Macro.getLocal("base")
    book = base + ".xlsx"
    subprocess.run(["python3", "tools/check_xlsx.py", book, "--sheet", "Results",
                    "--exact-rows", "8", "--exact-cols", "5", "--cell", "B4", "Effects",
                    "--cell", "B5", "Population with a long row label", "--cell", "C5", "0.500",
                    "--cell", "D6", "(-1.980 to -0.020)", "--cell", "B8", "Intervals shown"], check=True)
    wb = load_workbook(book)
    s = wb["Results"]
    assert s["A1"].value == "Known contrasts" and s["B4"].font.bold
    assert s["B4"].border.top.style == "medium"
    assert s["C5"].font.name == "Courier New" and s["C5"].font.sz == 12
    assert s["B8"].font.italic and s["B8"].font.sz == 10
    assert 16 <= s.column_dimensions["B"].width < 17 and s["B5"].alignment.wrap_text
    assert s["C3"].fill.fgColor.rgb[-6:] == "C8DCF0"
    assert s["E5"].font.bold and s["E6"].font.bold and not s["E7"].font.bold
    for row, color in [(5,"FFFFCC"), (6,"FFFFCC"), (7,"F0F5FA")]:
        assert all(s[f"{col}{row}"].fill.fgColor.rgb[-6:] == color for col in "BCDE")
    wb.close()
    subprocess.run(["python3", "tools/check_latex.py", base+".tex", "--document", "yes",
                    "--tables", "1", "--cols", "4", "--layout", "size=small", "--layout", "label=tab:known",
                    "--contains", "Second & -1.000 & (-1.980 to -0.020) & 0.046",
                    "--contains", "Intervals shown"], check=True)

def _tt_comp_append():
    for ext, before in _tt_comp_before.items():
        data = Path(Macro.getLocal("base")+ext).read_bytes()
        assert data.startswith(before)
        extra = data[len(before):].decode("utf-8")
        sep = " | " if ext == ".md" else " & "
        assert "First"+sep+"0.500"+sep+"(0.010 to 0.990)" in before.decode("utf-8")
        assert "Second"+sep+"-1.000"+sep+"(-1.980 to -0.020)" in extra
        assert "First" not in extra and "Third" not in data.decode("utf-8")
    subprocess.run(["python3", "tools/check_latex.py", Macro.getLocal("base")+".tex",
                    "--document", "no", "--tables", "2", "--table", "2", "--cols", "4"], check=True)
end

**# b = (.5,-1,0), SE = (.25,.5,1) and normal limits b +/- 1.959964 SE
* Only the two |z| = 2 contrasts merit emphasis. The null row retains
* its zebra stripe even though the preceding striped row is highlighted.
local ++tests
tempname effects companion out
tempfile base
capture noisily {
    * expect: EXACT
    qa_fx_a6_estmat, clear seed(37) perturb(boundary_values)
    assert b[3] == 0 & p[3] == 1
    _tt_comp_source `effects' `companion'
    * expect: EXACT
    quietly comptab `effects', rows(1/3) section("Effects") relabel(2 "Population with a long row label") ///
        cformat(%9.3f) cisep(" to ") excel("`base'.xlsx") sheet(Results) title("Known contrasts") ///
        footnote("Intervals shown") font("Courier New") fontsize(12) labelwidth(16) ///
        borderstyle(medium) headershade headercolor("200 220 240") zebra zebracolor("240 245 250") ///
        highlight(.05) boldp(.05) frame(`out') latex("`base'.tex") texdocument texopts(size(small) label(tab:known))
    assert r(N_rows) == 7 & r(N_cols) == 5 & r(N_models) == 1 & r(N_frames) == 1
    assert r(latex_rows) == 4 & r(latex_cols) == 4 & "`r(sheet)'" == "Results"
    frame `out' {
        assert _N == 7 & A[4] == "Effects" & A[5] == "Population with a long row label"
        assert c1[5] == "0.500" & c2[5] == "(0.010 to 0.990)" & c3[5] == "0.046"
        assert c1[6] == "-1.000" & c2[6] == "(-1.980 to -0.020)" & c3[6] == "0.046"
        assert c1[7] == "0.000" & c2[7] == "(-1.960 to 1.960)" & c3[7] == "1.00"
    }
    python: _tt_comp_check()
}
local outcome = _rc
capture erase "`base'.xlsx"
capture erase "`base'.tex"
foreach f in `effects' `companion' `out' {
    capture frame drop `f'
}
if `outcome' {
    local ++fail
    display as error "FAIL: composite style and numeric formats rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: composite style and numeric formats"
}

**# Append a different contrast without changing any bytes of the first
local ++tests
tempname effects companion
tempfile base
capture noisily {
    qa_fx_a6_estmat, clear seed(37)
    _tt_comp_source `effects' `companion'
    quietly comptab `effects', rows(1) cformat(%9.3f) cisep(" to ") markdown("`base'.md") latex("`base'.tex")
    python: _tt_comp_before = {ext: Path(Macro.getLocal("base")+ext).read_bytes() for ext in (".md",".tex")}
    quietly comptab `effects', rows(2) cformat(%9.3f) cisep(" to ") ///
        markdown("`base'.md") mdappend latex("`base'.tex") texappend
    assert r(markdown_rows) == 1 & r(latex_rows) == 1 & r(markdown_cols) == 4 & r(latex_cols) == 4
    python: _tt_comp_append()
}
local outcome = _rc
capture erase "`base'.md"
capture erase "`base'.tex"
capture frame drop `effects'
capture frame drop `companion'
if `outcome' {
    local ++fail
    display as error "FAIL: append contrasts rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: append contrasts"
}

**# Rate mode must keep the adjustment term out of the treatment section
* Arm sizes are 20 with 10 and 12 failures at the single tied time.
* Adjustment is balanced within each risk set and event group. The
* Breslow scores give HR = 12/10 for treatment and 1 for adjustment.
local ++tests
tempname rates models out
capture noisily {
    qa_fx_a7_labelled, clear seed(37)
    generate byte arm = group > 2
    label variable arm "Treatment"
    label define arms 0 "Placebo" 1 "Active"
    label values arm arms
    generate byte cov = mod(floor((id-1)/2),2)
    label variable cov "Adjustment"
    quietly replace y = 1 if inlist(id,22,24)
    generate byte follow = 2-y
    quietly stset follow, failure(y)
    quietly ratetab arm, outlabels("Outcome") frame(`rates') per(1) digits(3)
    collect clear
    quietly collect: stcox i.arm cov, nolog
    quietly regtab, noint frame(`models') models("Outcome") digits(3)
    quietly comptab `models', rateframe(`rates') allmodels modelonly rows(all) ///
        effect("HR") reflabel("Comparator") frame(`out')
    assert r(N_rows) == 7 & r(N_sections) == 1 & r(N_modelonly) == 1
    frame `out' {
        assert strtrim(c1[5]) == "Placebo" & c2[5] == "10" & c3[5] == "30" & c5[5] == "Comparator"
        assert strtrim(c1[6]) == "Active" & c2[6] == "12" & c3[6] == "28" & word(c5[6],1) == "1.200"
        assert strtrim(c1[7]) == "Adjustment" & c2[7] == "" & c3[7] == "" & c4[7] == ""
        assert word(c5[7],1) == "1.000" & c6[7] == "1.00"
    }
}
local outcome = _rc
foreach f in `rates' `models' `out' {
    capture frame drop `f'
}
if `outcome' {
    local ++fail
    display as error "FAIL: keyed model-only term rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: keyed model-only term"
}

**# open without a workbook is a validation error, never a desktop launch
local ++tests
tempname effects companion
tempfile cause
capture noisily {
    qa_fx_a6_estmat, clear seed(37)
    _tt_comp_source `effects' `companion'
    quietly comptab `effects', rows(1)
    assert r(N_rows) == 4 & r(N_models) == 1
    qa_state_snapshot, tag(compopen)
    log using "`cause'", text replace name(compcause) nomsg
    * expect: REFUSED
    capture noisily comptab `effects', rows(1) open
    local rc = _rc
    log close compcause
    assert `rc' == 198
    python: assert "open requires xlsx() or excel()" in Path(Macro.getLocal("cause")).read_text()
    qa_state_compare, tag(compopen)
}
local outcome = _rc
capture log close compcause
capture frame drop `effects'
capture frame drop `companion'
if `outcome' {
    local ++fail
    display as error "FAIL: open without a workbook rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: open without a workbook"
}

display "RESULT: validation_tabtools_fixture_composite_options tests=`tests' pass=`pass' fail=`fail'"
log close _all
if `fail' exit 1
