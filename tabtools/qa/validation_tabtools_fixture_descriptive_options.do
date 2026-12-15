*! validation_tabtools_fixture_descriptive_options.do -- exact cells, presentation and append behavior
*! Author: Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
set varabbrev off
set linesize 120
if substr("`c(pwd)'", -3, .) != "/qa" exit 198
local pkg_dir = substr("`c(pwd)'", 1, strlen("`c(pwd)'") - 3)
adopath ++ "`pkg_dir'"
capture log close _all
log using validation_tabtools_fixture_descriptive_options.log, text replace
quietly do _qa_fx_a7.do
quietly do _qa_state.do
local tests 0
local pass 0
local fail 0

python:
from contextlib import closing
from pathlib import Path
import re
from openpyxl import load_workbook
from sfi import Macro

def _tt_check_style():
    with closing(load_workbook(Macro.getLocal("book"))) as workbook:
        case = Macro.getLocal("case")
        sheet = workbook[case]
        for cell in sheet["B2:E2"][0]:
            assert cell.fill.patternType == "solid" and cell.fill.fgColor.rgb[-6:] == "C8DCF0"
        if case == "Cross":
            assert all(cell.border.top.style == "medium" for cell in sheet["B2:E2"][0])
            assert all(cell.font.name == "Courier New" for row in sheet["B2:E7"] for cell in row)
            for i, label in enumerate(("1", "2", "5", "9"), 3):
                assert tuple(c.value for c in sheet[i][1:]) == (label, "5 (25.0%)", "5 (25.0%)", "10")
            assert tuple(c.value for c in sheet[7][1:]) == ("Total", "20", "20", "40")
            rows, note = (3, 4, 5, 6), "B9"
        else:
            control = workbook["Control"]
            # The groups contain consecutive blocks of 20, each with variance 35.
            for s in (sheet, control):
                assert tuple(c.value for c in s[4][2:]) == ("10.5±5.9", "30.5±5.9", "3.381")
                assert tuple(c.value for c in s[5][2:]) == ("10 (50)", "10 (50)", "0.000")
            assert control["E4"].fill.patternType == "solid" and control["E5"].fill.patternType is None
            rows, note = (4, 5), "B6"
        for index, row in enumerate(rows):
            for cell in sheet[row][1:]:
                if index % 2:
                    assert cell.fill.patternType == "solid" and cell.fill.fgColor.rgb[-6:] == "F0F5FA"
                else:
                    assert cell.fill.patternType is None
        assert sheet[note].value == case + " note" and sheet[note].font.italic

def _tt_check_append():
    md = Path(Macro.getLocal("md")).read_text(encoding="utf-8")
    tex = Path(Macro.getLocal("tex")).read_text(encoding="utf-8")
    titles = ["Cross first", "Desc second", "Cross third"]
    assert re.findall(r"^### (.+)$", md, re.M) == titles
    assert re.findall(r"\\caption\{(.+?)\}", tex) == titles
    assert tex.count(r"\begin{document}") == tex.count(r"\end{document}") == 1
    assert tex.rstrip().endswith(r"\end{document}")
    assert re.findall(r"\\begin\{table\}\[(.*?)\]", tex) == ["!t", "!b", "!t"]
    assert tex.count(r"\end{table}") == 3
    for doc in (md, tex):
        _, first, middle, last = re.split("|".join(titles), doc)
        for block in (first, last):
            assert block.replace(r"\%", "%").count("5 (25.0%)") == 8
        cells = middle.replace(r"\ensuremath{\pm}", "±")
        assert cells.count("10.5±5.9") == cells.count("30.5±5.9") == 1
end

foreach case in continuous padding rowperc frequency Desc Cross append open {
    local ++tests
    tempfile token receipt
    local book "`token'.xlsx"
    local md "`token'.md"
    local tex "`token'.tex"
    capture noisily {
        qa_fx_a7_labelled, clear seed(37)
        generate byte arm = id > 20

        **# Continuous formats and progress on three distinct types
        if "`case'" == "continuous" {
            * Each group has 10 ones and 10 fours. GM=2, GSD=2^sqrt(20/19).
            generate byte geom = cond(y, 1, 4)
            generate byte rank = id
            log using "`receipt'", text replace name(desc_receipt) nomsg
            desctab, by(arm) vars(x contn \ geom contln \ rank conts) format(%9.2f) ///
                sdleft(" / ") gsdleft(" [") gsdright("]") iqrmiddle(" to ") ///
                varlabplus dots nopvalue frame(options)
            log close desc_receipt
            python: assert "Processing 3 variable(s): ..." in Path(Macro.getLocal("receipt")).read_text().splitlines()
            frame options {
                assert _N == 5
                assert factor[3] == "Exact sequence 1–40, mean / SD"
                assert factor[4] == "geom, geometric mean [GSD]"
                assert factor[5] == "rank, median (Q1 to Q3)"
                assert arm_0[3] == "10.50 / 5.92" & arm_1[3] == "30.50 / 5.92"
                assert arm_0[4] == "2.00 [2.04]" & arm_1[4] == "2.00 [2.04]"
                assert arm_0[5] == "10.50 (5.50 to 15.50)" & arm_1[5] == "30.50 (25.50 to 35.50)"
            }
        }

        **# One rare observation per group distinguishes padding from digits
        else if "`case'" == "padding" {
            generate byte rare = inlist(id, 1, 21)
            desctab, by(arm) vars(rare cat) percsign("%") percformat(%4.0f) frame(plain)
            desctab, by(arm) vars(rare cat) percsign("%") percformat(%4.0f) ///
                spacelowpercent extraspace frame(options)
            frame plain: assert arm_0[5] == "1 (5%)" & pvalue[3] == "1.00"
            frame options: assert arm_0[5] == "1 (  5%)" & arm_1[4] == "19 (95%)" & pvalue[3] == " 1.00"
        }
        else if "`case'" == "rowperc" {
            * The first category splits 19:20 and the second 1:0.
            generate byte rare = id == 1
            desctab, by(arm) vars(rare cat) catrowperc percent percsign("%") percformat(%4.1f) ///
                nopvalue frame(options)
            frame options: assert factor[2] == "Row %" & arm_0[4] == "48.7%" & arm_1[4] == "51.3%"
            frame options: assert arm_0[5] == "100.0%" & arm_1[5] == "0.0%"
        }
        else if "`case'" == "frequency" {
            generate byte freq = 100
            desctab [fw=freq], by(arm) vars(y cat) nopvalue frame(plain)
            desctab [fw=freq], by(arm) vars(y cat) nformat(%9.0f) nopvalue frame(options)
            frame plain: assert arm_0[2] == "N=2,000" & arm_1[4] == "1,000 (50)"
            frame options: assert arm_0[2] == "N=2000" & arm_1[4] == "1000 (50)"
        }

        **# Distinguish SMD highlighting from stripes and suppressed from visible cells
        else if "`case'" == "Desc" {
            desctab, by(arm) vars(x contn %9.1f \ y bin) smd nopvalue xlsx("`book'") sheet(Control)
            desctab, by(arm) vars(x contn %9.1f \ y bin) smd nopvalue nosmdhighlight ///
                xlsx("`book'") sheet(Desc) footnote("Desc note") headershade ///
                headercolor("200 220 240") zebra zebracolor("240 245 250")
            tempname smd
            matrix `smd' = r(table)
            assert !missing(`smd'[1,1]) & abs(`smd'[1,1] - 20/sqrt(35)) < 1e-12 & `smd'[2,1] == 0
            python: _tt_check_style()
        }
        else if "`case'" == "Cross" {
            tabtools set smallcells 6
            crosstab group y, frame(plain)
            assert r(N_primary_suppressed) == 8 & r(chi2) == .d & r(p) == .d
            frame plain: assert c2[3] == "<6" & c3[6] == "<6"
            crosstab group y, nosmallcells xlsx("`book'") sheet(Cross) footnote("Cross note") ///
                headershade headercolor("200 220 240") zebra zebracolor("240 245 250") ///
                borderstyle(medium) font("Courier New")
            assert r(N) == 40 & r(chi2) == 0 & r(p) == 1
            python: _tt_check_style()
            shell python3 tools/check_xlsx.py "`book'" --sheet Cross --cell E7 40 --bold-row 2 --result-file "`receipt'" --quiet
            assert strtrim(fileread("`receipt'")) == "PASS"
            crosstab group y, frame(options)
            assert r(smallcells) == 6 & r(N_primary_suppressed) == 8
            frame options: assert c2[3] == "<6" & c3[6] == "<6"
        }

        **# Both commands append to a real document without replacing its earlier tables
        else if "`case'" == "append" {
            crosstab group y, title("Cross first") markdown("`md'") latex("`tex'") ///
                texdocument texopts(placement(!t))
            desctab, by(arm) vars(x contn %9.1f) title("Desc second") markdown("`md'") ///
                mdappend latex("`tex'") texappend texdocument texopts(placement(!b))
            crosstab group y, title("Cross third") markdown("`md'") mdappend latex("`tex'") ///
                texappend texdocument texopts(placement(!t))
            python: _tt_check_append()
        }
        else {
            * The same source succeeds without open. Never request an actual desktop launch.
            desctab, by(arm) vars(x contn %9.1f) nopvalue frame(plain)
            frame plain: assert _N == 3 & arm_0[3] == "10.5±5.9" & arm_1[3] == "30.5±5.9"
            frame drop plain
            qa_state_snapshot, tag(desc_open)
            log using "`receipt'", text replace name(desc_receipt) nomsg
            * expect: REFUSED
            capture noisily desctab, by(arm) vars(x contn %9.1f) nopvalue frame(plain) open
            local code = _rc
            log close desc_receipt
            assert `code' == 498
            assert strpos(fileread("`receipt'"), "open requires excel() or xlsx()") > 0
            qa_state_compare, tag(desc_open)
        }
    }
    local rc = _rc
    capture log close desc_receipt
    if "`case'" == "Cross" quietly tabtools set smallcells clear
    capture frame drop plain
    capture frame drop options
    foreach f in book md tex {
        capture erase "``f''"
    }
    if `rc' {
        local ++fail
        display as error "FAIL: descriptive options `case' rc=`rc'"
    }
    else {
        local ++pass
        display as result "PASS: descriptive options `case'"
    }
}

display "RESULT: validation_tabtools_fixture_descriptive_options tests=`tests' pass=`pass' fail=`fail'"
log close
if `fail' exit 1
