*! validation_tabtools_fixture_rate_options.do - synthetic rate, survival and cell exports
*! Author: Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
set varabbrev off
capture log close _all
if substr("`c(pwd)'", -3, .) != "/qa" exit 198
log using validation_tabtools_fixture_rate_options.log, text replace
local pkg_dir = regexr("`c(pwd)'", "/qa$", "")
adopath ++ "`pkg_dir'"
quietly do _qa_fx_a7.do
local pass 0
local fail 0
qa_fx_a7_labelled, clear seed(37)
assert _N == 40 & x == _n & y == mod(_n,2)
generate double days = 2-y

**# Odd x average 20 and even x average 21. The second contrast is twice the difference.
capture noisily {
    quietly regress x y
    quietly nlcom (first: _b[_cons]) (second: 2*_b[y])
    tempname V
    matrix `V' = r(V)
    tabcell est second, nlcom cformat(%12.4f)
    assert "`r(source)'" == "nlcom" & abs(r(estimate) + 2) < 1e-10
    local half = invnormal(.975)*sqrt(`V'[2,2])
    assert !missing(`half') & `half' > 0
    assert abs(r(lb)+2+`half') < 1e-10 & abs(r(ub)+2-`half') < 1e-10
    assert "`r(cell)'" == "-2.0000 (" + strtrim(string(-2-`half',"%12.4f")) + ", " + strtrim(string(-2+`half',"%12.4f")) + ")"
}
if _rc {
    local ++fail
    display as error "FAIL: tabcell nlcom column and cformat"
}
else local ++pass

**# Each group has five events in fifteen days. Read the formatted rate and both limits.
capture noisily {
    tempname rows raw
    ratetab group, events(y) exposure(days) per(1) cformat(%12.5f) sep(" to ") frame(`rows')
    matrix `raw' = r(estimates)
    assert rowsof(`raw') == 4 & colsof(`raw') == 8
    local lower = invchi2(10,.025)/30
    local upper = invchi2(12,.975)/30
    forvalues i = 1/4 {
        assert abs(`raw'[`i',6]-1/3) < 1e-12
        assert abs(`raw'[`i',7]-`lower') < 1e-12 & abs(`raw'[`i',8]-`upper') < 1e-12
    }
    local want = "0.33333 (" + strtrim(string(`lower',"%12.5f")) + " to " + strtrim(string(`upper',"%12.5f")) + ")"
    frame `rows': assert c2 == "5" & c3 == "15" & c4 == "`want'" in 5/8
}
if _rc {
    local ++fail
    display as error "FAIL: ratetab rate and interval"
}
else local ++pass
capture frame drop `rows'

quietly stset days, failure(y)
tempfile source stub cause
local book "`stub'.xlsx"
local tex "`stub'.tex"
quietly strate group, output(`source'.dta, replace)
**# Check both a legal font with a space and open without any destination
capture noisily {
    stratetab, using(`source') outcomes(1) ratescale(1) digits(4) ///
        font("Courier New") xlsx("`book'") sheet(Rates) title("Known cases")
    python: from openpyxl import load_workbook
    python: from sfi import Macro
    python: _opts_book = load_workbook(Macro.getLocal("book"))
    python: _opts_sheet = _opts_book["Rates"]
    python: assert _opts_sheet["E5"].value == "0.3333 (0.1387, 0.8008)"
    python: assert all(_opts_sheet[k].font.name == "Courier New" for k in ("B5","C5","E8"))
    python: _opts_book.close()
    log using "`cause'", name(nobook) text replace nomsg
    capture noisily stratetab, using(`source') outcomes(1) open
    local rc = _rc
    log close nobook
    assert `rc' == 198 & strpos(fileread("`cause'"),"open requires xlsx() or excel()") > 0
}
if _rc {
    local ++fail
    display as error "FAIL: stratetab workbook font and open"
}
else local ++pass
capture log close nobook
capture erase "`book'"
capture erase "`source'.dta"

**# The second table must append, preserving the first custom row and all group columns
capture noisily {
    survtab, by(group) times(1) events timeunit(days) latex("`tex'") addrow("Earlier" 1 2 3 4)
    local before = fileread("`tex'")
    assert strpos(`"`macval(before)'"', "Earlier & 1 & 2 & 3 & 4") > 0
    tempname km
    survtab, by(group) times(1) events timeunit(days) latex("`tex'") texappend ///
        addrow("Later" 9 8 7 6) frame(`km')
    frame `km': assert c1[_N] == "Later" & c2[_N] == "9" & c3[_N] == "8" & c4[_N] == "7" & c5[_N] == "6"
    frame `km': assert c2[3] == "5 / 10" & c5[5] == "50.0%"
    python: from pathlib import Path
    python: from sfi import Macro
    python: _opts_body = Path(Macro.getLocal("tex")).read_text()
    python: assert _opts_body.startswith(Macro.getLocal("before")) and _opts_body.count("Later & 9 & 8 & 7 & 6") == 1
}
if _rc {
    local ++fail
    display as error "FAIL: survtab custom row and TeX append"
}
else local ++pass
capture erase "`tex'"
capture frame drop `km'
local tests = `pass' + `fail'
display "RESULT: validation_tabtools_fixture_rate_options tests=`tests' pass=`pass' fail=`fail'"
log close _all
if `fail' exit 1
