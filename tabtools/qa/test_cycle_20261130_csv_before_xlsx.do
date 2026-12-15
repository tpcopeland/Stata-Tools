* test_cycle_20261130_csv_before_xlsx.do - review cycle 2026-11-30, finding 3 siblings
* crosstab, survtab, comptab (model and rate paths) and stratetab wrote csv(),
* markdown(), latex() and frame() before the workbook, so a workbook refused
* for a deterministic reason (missing directory, an existing file that is not
* a workbook, a cell over Excel's 32,767 characters) had already replaced
* every requested output. A footnote over the cell limit failed even later,
* after the sheet was written, with r(16116). Each command now runs the
* workbook's checks first; the analytical r() payload is still returned.

clear all
set more off
set varabbrev off
version 17.0

capture log close _cyc
log using "test_cycle_20261130_csv_before_xlsx.log", replace text name(_cyc)

local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
local output_dir "`qa_dir'/output"
if "$TABTOOLS_QA_OUTPUT_DIR" != "" local output_dir "$TABTOOLS_QA_OUTPUT_DIR"
capture mkdir "`output_dir'"

* Install from the package tree when run from <pkg>/qa; a scratch copy run
* elsewhere uses the tabtools already on the adopath.
capture confirm file "`pkg_dir'/tabtools.pkg"
if !_rc {
    capture ado uninstall tabtools
    quietly net install tabtools, from("`pkg_dir'") replace
}
discard

local test_count = 0
local pass_count = 0
local fail_count = 0

* write one line to a file (the "earlier output" a refused export must keep)
capture program drop _cyc_seed
program define _cyc_seed
    args f text
    tempname fh
    file open `fh' using `"`f'"', write text replace
    file write `fh' `"`text'"' _n
    file close `fh'
end

* r(sum) r(len): checksum of a file
capture program drop _cyc_sum
program define _cyc_sum, rclass
    args f
    quietly checksum `"`f'"'
    return scalar sum = r(checksum)
    return scalar len = r(filelen)
end

* seed <stem>.csv/.md/.tex with SENTINEL text; r(csv) r(md) r(tex) checksums
capture program drop _cyc_seed3
program define _cyc_seed3, rclass
    args stem
    foreach e in csv md tex {
        _cyc_seed "`stem'.`e'" "SENTINEL"
        _cyc_sum "`stem'.`e'"
        local s_`e' = r(sum)
        local l_`e' = r(len)
    }
    foreach e in csv md tex {
        return scalar `e' = `s_`e''
        return scalar `e'_len = `l_`e''
    }
end

* assert <stem>.csv/.md/.tex still match the seeded checksums
capture program drop _cyc_kept3
program define _cyc_kept3
    args stem s_csv s_md s_tex
    foreach e in csv md tex {
        _cyc_sum "`stem'.`e'"
        if r(sum) != `s_`e'' {
            display as error "    `stem'.`e' was replaced"
            exit 9
        }
    }
end

* r(has): 1 when workbook `f' stores a cell of exactly `len' "x" characters,
* read from its XML: import excel and xl() both read a 32,767-character cell
* back short (32,766 and 32,765)
capture program drop _cyc_xmlhas
program define _cyc_xmlhas, rclass
    args f len
    local here "`c(pwd)'"
    local d "`f'_unz"
    capture mkdir "`d'"
    quietly cd "`d'"
    capture noisily unzipfile "`f'", replace
    local urc = _rc
    quietly cd "`here'"
    if `urc' exit `urc'
    mata: st_numscalar("r(has)", strpos(invtokens(cat(st_local("d") + "/xl/sharedStrings.xml")', ""), ">" + "x" * strtoreal(st_local("len")) + "<") > 0)
    return scalar has = r(has)
end

* r(n): cells of the workbook's first sheet (rows 1-60, columns 1-12) holding
* exactly `len' characters, read through xl() (exact below 32,765)
capture program drop _cyc_ncells
program define _cyc_ncells, rclass
    args f len
    mata: _cyc_b = xl()
    mata: _cyc_b.load_book(st_local("f"))
    mata: _cyc_b.set_sheet(_cyc_b.get_sheets()[1])
    mata: st_numscalar("r(n)", sum(ustrlen(_cyc_b.get_string((1, 60), (1, 12))) :== strtoreal(st_local("len"))))
    mata: _cyc_b.close_book()
    mata: mata drop _cyc_b
    return scalar n = r(n)
end

* a strate-style result file, saved as <file>.dta
capture program drop _cyc_strate
program define _cyc_strate
    args file
    clear
    quietly set obs 2
    generate exposure = _n - 1
    generate double _D = cond(_n == 1, 10, 20)
    generate double _Y = cond(_n == 1, 1000, 1100)
    generate double _Rate = _D / _Y
    generate double _Lower = _Rate * 0.80
    generate double _Upper = _Rate * 1.20
    label variable _Lower "Lower 95% confidence limit"
    label variable _Upper "Upper 95% confidence limit"
    label define _cyc_exp 0 "None" 1 "Current", replace
    label values exposure _cyc_exp
    quietly save `"`file'.dta"', replace
end

local o "`output_dir'"
local nodir "`o'/cyc30c_no_such_dir"
capture rmdir "`nodir'"
* an existing file that is not a workbook
local notwb "`o'/cyc30c_notwb.xlsx"
_cyc_seed "`notwb'" "not a workbook"
_cyc_sum "`notwb'"
local notwb_sum = r(sum)
* 65,536 characters: over Excel's 32,767 per cell
local long "x"
forvalues j = 1/16 {
    local long "`long'`long'"
}
* 20,000 characters: one footnote paragraph within the limit
local half = substr("`long'", 1, 20000)

* fixtures: regtab frames for comptab, a strate file for stratetab and the
* rate frame comptab's rate path reads
quietly sysuse auto, clear
collect clear
quietly collect: regress price mpg
quietly regtab, frame(_cyc_m1, replace)
collect clear
quietly collect: regress price weight
quietly regtab, frame(_cyc_m2, replace)
local rate1 "`o'/cyc30c_rate1"
_cyc_strate "`rate1'"
clear
quietly stratetab, using("`rate1'") outcomes(1) frame(_cyc_rf, replace)
clear
quietly set obs 120
set seed 20260427
generate byte treated = mod(_n, 2)
generate double time = 1 + 10 * runiform() * exp(-0.30 * treated)
generate byte failed = mod(_n, 4) != 0
quietly stset time, failure(failed)
collect clear
quietly collect: stcox treated, nolog
quietly regtab, models("Event") frame(_cyc_mf) noint

* one command per tag; `data' loads its input, `cmd' runs it with the
* destinations appended
local data_ct  `"quietly sysuse auto, clear"'
local cmd_ct   `"crosstab foreign rep78,"'
local data_sv  `"quietly sysuse cancer, clear"'
local data_sv2 `"quietly stset studytime, failure(died)"'
local cmd_sv   `"survtab, times(10 20) by(drug)"'
local data_cv  `"clear"'
local cmd_cv   `"comptab _cyc_m1 _cyc_m2, rows(1\1)"'
local data_cr  `"clear"'
local cmd_cr   `"comptab, rateframe(_cyc_rf) modelframes(_cyc_mf) rows(1) outcomemap(Event)"'
local data_st  `"clear"'
local cmd_st   `"stratetab, using("`rate1'") outcomes(1)"'
* commands whose frame() is written before the workbook
local frame_tags "ct sv cv"

**# A: a workbook in a missing directory leaves csv(), markdown(), latex() and frame() as they were

foreach t in ct sv cv cr st {
    local ++test_count
    capture noisily {
        local stem "`o'/cyc30c_a_`t'"
        _cyc_seed3 "`stem'"
        local s_csv = r(csv)
        local s_md = r(md)
        local s_tex = r(tex)
        `data_`t''
        if "`t'" == "sv" `data_sv2'
        local fopt ""
        if `: list t in frame_tags' {
            capture frame drop _cyc_keep
            frame create _cyc_keep
            frame _cyc_keep {
                quietly set obs 1
                generate keepme = 42
            }
            local fopt "frame(_cyc_keep, replace)"
        }
        return clear
        capture noisily `cmd_`t'' csv("`stem'.csv") markdown("`stem'.md") ///
            latex("`stem'.tex") xlsx("`nodir'/t.xlsx") `fopt'
        local prc = _rc
        * the analytical payload is still returned; no path return is
        local rcsv `"`r(csv)'"'
        local rmd `"`r(markdown)'"'
        local rx `"`r(xlsx)'"'
        if inlist("`t'", "ct", "sv") local pay = rowsof(r(table))
        else local pay = r(N_rows)
        assert `prc' == 603
        _cyc_kept3 "`stem'" `s_csv' `s_md' `s_tex'
        assert `pay' > 0 & `pay' < .
        assert `"`rcsv'`rmd'`rx'"' == ""
        if "`fopt'" != "" {
            frame _cyc_keep {
                assert _N == 1 & keepme[1] == 42
            }
        }
    }
    local _r = _rc
    if `_r' == 0 local ++pass_count
    else local ++fail_count
    display cond(`_r' == 0, "  PASS", "  FAIL") ": A `t' missing workbook directory refused before csv/markdown/latex/frame are replaced (rc=`_r')"
}

**# B: an existing using file that is not a workbook: refused, both files kept

foreach t in ct sv cv cr st {
    local ++test_count
    capture noisily {
        local stem "`o'/cyc30c_b_`t'"
        _cyc_seed3 "`stem'"
        local s_csv = r(csv)
        local s_md = r(md)
        local s_tex = r(tex)
        `data_`t''
        if "`t'" == "sv" `data_sv2'
        capture noisily `cmd_`t'' csv("`stem'.csv") markdown("`stem'.md") ///
            latex("`stem'.tex") xlsx("`notwb'")
        assert _rc == 16103
        _cyc_kept3 "`stem'" `s_csv' `s_md' `s_tex'
        _cyc_sum "`notwb'"
        assert r(sum) == `notwb_sum'
    }
    local _r = _rc
    if `_r' == 0 local ++pass_count
    else local ++fail_count
    display cond(`_r' == 0, "  PASS", "  FAIL") ": B `t' unreadable existing workbook refused before csv/markdown/latex are replaced (rc=`_r')"
}

**# C: a title over Excel's cell limit: refused, nothing written

foreach t in ct sv st {
    local ++test_count
    capture noisily {
        local stem "`o'/cyc30c_c_`t'"
        local xl "`stem'.xlsx"
        capture erase "`xl'"
        _cyc_seed3 "`stem'"
        local s_csv = r(csv)
        local s_md = r(md)
        local s_tex = r(tex)
        `data_`t''
        if "`t'" == "sv" `data_sv2'
        capture noisily `cmd_`t'' csv("`stem'.csv") markdown("`stem'.md") ///
            latex("`stem'.tex") xlsx("`xl'") title("`long'")
        assert _rc == 198
        _cyc_kept3 "`stem'" `s_csv' `s_md' `s_tex'
        capture confirm file "`xl'"
        assert _rc == 601
    }
    local _r = _rc
    if `_r' == 0 local ++pass_count
    else local ++fail_count
    display cond(`_r' == 0, "  PASS", "  FAIL") ": C `t' over-long title refused before any file is written (rc=`_r')"
}

**# D: a footnote over Excel's cell limit: refused before any file, workbook not created

foreach t in ct sv cv cr st {
    local ++test_count
    capture noisily {
        local stem "`o'/cyc30c_d_`t'"
        local xl "`stem'.xlsx"
        capture erase "`xl'"
        _cyc_seed3 "`stem'"
        local s_csv = r(csv)
        local s_md = r(md)
        local s_tex = r(tex)
        `data_`t''
        if "`t'" == "sv" `data_sv2'
        capture noisily `cmd_`t'' csv("`stem'.csv") markdown("`stem'.md") ///
            latex("`stem'.tex") xlsx("`xl'") footnote("`long'")
        assert _rc == 198
        _cyc_kept3 "`stem'" `s_csv' `s_md' `s_tex'
        capture confirm file "`xl'"
        assert _rc == 601
        * workbook alone: refused too, nothing created (was a half-styled
        * sheet under r(16116))
        capture noisily `cmd_`t'' xlsx("`xl'") footnote("`long'")
        assert _rc == 198
        capture confirm file "`xl'"
        assert _rc == 601
    }
    local _r = _rc
    if `_r' == 0 local ++pass_count
    else local ++fail_count
    display cond(`_r' == 0, "  PASS", "  FAIL") ": D `t' over-long footnote refused before any file is written (rc=`_r')"
}

**# Controls: a writable workbook still writes every requested file

**## a valid export writes csv, markdown, latex and the workbook, with returns
foreach t in ct sv cv cr st {
    local ++test_count
    capture noisily {
        local stem "`o'/cyc30c_ok_`t'"
        local xl "`stem'.xlsx"
        capture erase "`xl'"
        _cyc_seed3 "`stem'"
        local s_csv = r(csv)
        local s_md = r(md)
        local s_tex = r(tex)
        `data_`t''
        if "`t'" == "sv" `data_sv2'
        `cmd_`t'' csv("`stem'.csv") markdown("`stem'.md") latex("`stem'.tex") ///
            xlsx("`xl'") sheet(T1)
        assert `"`r(xlsx)'"' == "`xl'" & `"`r(markdown)'"' == "`stem'.md"
        foreach e in csv md tex {
            _cyc_sum "`stem'.`e'"
            assert !missing(r(sum)) & r(sum) != `s_`e''
        }
        quietly import excel using "`xl'", sheet(T1) clear allstring
        assert _N > 2
    }
    local _r = _rc
    if `_r' == 0 local ++pass_count
    else local ++fail_count
    display cond(`_r' == 0, "  PASS", "  FAIL") ": control `t' writable workbook and csv/markdown/latex all written (rc=`_r')"
}

**## footnote paragraphs within the limit pass even when the whole footnote is longer
* comptab and stratetab write one cell per " \ " paragraph; crosstab and
* survtab write the footnote as one cell, so 32,767 characters is its limit
foreach t in cv cr st {
    local ++test_count
    capture noisily {
        local stem "`o'/cyc30c_fp_`t'"
        local xl "`stem'.xlsx"
        capture erase "`xl'"
        `data_`t''
        `cmd_`t'' csv("`stem'.csv") xlsx("`xl'") footnote("`half' \ `half'")
        _cyc_ncells "`xl'" 20000
        assert r(n) == 2
    }
    local _r = _rc
    if `_r' == 0 local ++pass_count
    else local ++fail_count
    display cond(`_r' == 0, "  PASS", "  FAIL") ": control `t' two 20,000-character footnote paragraphs written (rc=`_r')"
}
local lim = substr("`long'", 1, 32767)
foreach t in ct sv {
    local ++test_count
    capture noisily {
        local stem "`o'/cyc30c_fl_`t'"
        local xl "`stem'.xlsx"
        capture erase "`xl'"
        `data_`t''
        if "`t'" == "sv" `data_sv2'
        `cmd_`t'' csv("`stem'.csv") xlsx("`xl'") footnote("`lim'")
        _cyc_xmlhas "`xl'" 32767
        assert r(has) == 1
        * one character more is refused, nothing written
        capture erase "`xl'"
        capture noisily `cmd_`t'' xlsx("`xl'") footnote("`lim'x")
        assert _rc == 198
        capture confirm file "`xl'"
        assert _rc == 601
    }
    local _r = _rc
    if `_r' == 0 local ++pass_count
    else local ++fail_count
    display cond(`_r' == 0, "  PASS", "  FAIL") ": control `t' a 32,767-character footnote is written, 32,768 refused (rc=`_r')"
}

**# E: a fresh session workbook exempts only itself from the workbook check
* tabtools set workbook starts its own file over on the first write, so the
* preflight must not test that file; any OTHER existing target still has to
* load as a workbook (cross-slice review, 2026-11-30).

local ++test_count
capture noisily {
    local stem "`o'/cyc30c_e1"
    _cyc_seed3 "`stem'"
    local s_csv = r(csv)
    local s_md = r(md)
    local s_tex = r(tex)
    tabtools set workbook "`o'/cyc30c_e_session.xlsx"
    `data_ct'
    capture noisily `cmd_ct' csv("`stem'.csv") markdown("`stem'.md") ///
        latex("`stem'.tex") xlsx("`notwb'")
    local rc1 = _rc
    tabtools set workbook clear
    assert `rc1' == 16103
    _cyc_kept3 "`stem'" `s_csv' `s_md' `s_tex'
    _cyc_sum "`notwb'"
    assert r(sum) == `notwb_sum'
}
local _r = _rc
capture tabtools set workbook clear
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": E1 fresh session workbook set, another unreadable target refused before csv/markdown/latex (rc=`_r')"

local ++test_count
capture noisily {
    local sess "`o'/cyc30c_e2_session.xlsx"
    _cyc_seed "`sess'" "not a workbook yet"
    local stem "`o'/cyc30c_e2"
    capture erase "`stem'.csv"
    tabtools set workbook "`sess'"
    `data_ct'
    capture noisily `cmd_ct' csv("`stem'.csv") xlsx("`sess'")
    local rc2 = _rc
    tabtools set workbook clear
    assert `rc2' == 0
    confirm file "`stem'.csv"
    * the session workbook was started over: it now loads as a workbook
    import excel using "`sess'", clear
    assert _N > 0
}
local _r = _rc
capture tabtools set workbook clear
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": E2 control the fresh session workbook itself is started over, not refused (rc=`_r')"

capture frame drop _cyc_keep
capture frame drop _cyc_m1
capture frame drop _cyc_m2
capture frame drop _cyc_rf
capture frame drop _cyc_mf

display as result "csv-before-xlsx cycle 2026-11-30 QA summary: `pass_count' passed, `fail_count' failed"
local _tc = `pass_count' + `fail_count'
display "RESULT: test_cycle_20261130_csv_before_xlsx tests=`_tc' pass=`pass_count' fail=`fail_count'"
log close _cyc
if `fail_count' > 0 exit 1
