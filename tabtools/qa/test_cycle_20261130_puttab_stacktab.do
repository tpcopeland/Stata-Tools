* test_cycle_20261130_puttab_stacktab.do - puttab/stacktab review cycle 2026-11-30
* F2: puttab frame() and stacktab frames() saved the caller's frame to a
*     tempfile, which reset its c(filename) and c(changed).
* F3: puttab wrote csv() (and markdown()/latex()) before the workbook, so a
*     workbook that failed (Excel cell limit, missing directory, unreadable
*     existing file) had already replaced the requested files.
* F5: a date/time display such as %tcHH-MM "12-00" lost its separator ("1200")
*     to the negative-zero cleanup, in puttab, stacktab frames() and the
*     shared xlsx writer; the cleanup stays for numeric columns.

clear all
set more off
set varabbrev off
version 17.0

capture log close _cyc
log using "test_cycle_20261130_puttab_stacktab.log", replace text name(_cyc)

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

* r(text): the whole file, lines joined by "|"
capture program drop _cyc_slurp
program define _cyc_slurp, rclass
    args f
    tempname fh
    local out ""
    file open `fh' using `"`f'"', read text
    file read `fh' line
    while r(eof) == 0 {
        local out `"`out'|`macval(line)'"'
        file read `fh' line
    }
    file close `fh'
    return local text `"`macval(out)'"'
end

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

* a source frame saved to disk, then edited (dirty), as a user would have it
capture program drop _cyc_dirty_frame
program define _cyc_dirty_frame
    args fr file
    capture frame drop `fr'
    frame create `fr'
    frame `fr' {
        quietly set obs 2
        quietly generate x = _n
        quietly generate str3 s = cond(_n == 1, "one", "two")
        quietly save `"`file'"', replace
        quietly replace x = 99 in 1
    }
end

**# F2: the source frame keeps its filename, changed flag and values

**## F2a: puttab, frame()
local ++test_count
capture noisily {
    _cyc_dirty_frame _cyc_src "`output_dir'/cyc30_src_a.dta"
    * c(filename) is read inside the frame block: a frame prefix expands
    * the macro in the calling frame
    frame _cyc_src {
        local fn0 `"`c(filename)'"'
        local ch0 = c(changed)
    }
    assert `ch0' == 1
    assert strpos(`"`fn0'"', "cyc30_src_a.dta") > 0
    quietly frame dir
    local nfr0 : word count `r(frames)'
    puttab, frame(_cyc_src) csv("`output_dir'/cyc30_f2a.csv")
    frame _cyc_src {
        assert `"`c(filename)'"' == `"`fn0'"'
        assert c(changed) == 1
    }
    frame _cyc_src: assert _N == 2 & x[1] == 99 & x[2] == 2 & s[1] == "one"
    * a varlist and if: subset of the frame
    puttab x s if x > 50, frame(_cyc_src) csv("`output_dir'/cyc30_f2a_if.csv")
    _cyc_slurp "`output_dir'/cyc30_f2a_if.csv"
    assert `"`r(text)'"' == "|x,s|99,one"
    frame _cyc_src {
        assert `"`c(filename)'"' == `"`fn0'"'
        assert c(changed) == 1
    }
    frame _cyc_src: assert _N == 2 & x[1] == 99 & x[2] == 2 & s[1] == "one"
    quietly frame dir
    assert `: word count `r(frames)'' == `nfr0'
}
local _r = _rc
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": F2a puttab frame() keeps c(filename)/c(changed)/values (rc=`_r')"

**## F2b: stacktab, frames()
local ++test_count
capture noisily {
    _cyc_dirty_frame _cyc_src "`output_dir'/cyc30_src_b.dta"
    frame _cyc_src {
        local fn0 `"`c(filename)'"'
    }
    assert strpos(`"`fn0'"', "cyc30_src_b.dta") > 0
    local book "`output_dir'/cyc30_f2b.xlsx"
    capture erase "`book'"
    quietly frame dir
    local nfr0 : word count `r(frames)'
    stacktab using "`book'", frames(_cyc_src) sheet(S) csv("`output_dir'/cyc30_f2b.csv")
    frame _cyc_src {
        assert `"`c(filename)'"' == `"`fn0'"'
        assert c(changed) == 1
    }
    frame _cyc_src: assert _N == 2 & x[1] == 99 & x[2] == 2 & s[2] == "two"
    quietly frame dir
    assert `: word count `r(frames)'' == `nfr0'
}
local _r = _rc
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": F2b stacktab frames() keeps c(filename)/c(changed)/values (rc=`_r')"

**## F2c: a clean saved source stays clean, and the current frame as source
local ++test_count
capture noisily {
    capture frame drop _cyc_src
    frame create _cyc_src
    frame _cyc_src {
        quietly set obs 2
        quietly generate x = _n
        quietly save "`output_dir'/cyc30_src_c.dta", replace
    }
    frame _cyc_src {
        local fn0 `"`c(filename)'"'
    }
    assert strpos(`"`fn0'"', "cyc30_src_c.dta") > 0
    puttab, frame(_cyc_src) csv("`output_dir'/cyc30_f2c.csv")
    frame _cyc_src {
        assert `"`c(filename)'"' == `"`fn0'"' & c(changed) == 0
    }
    * the current frame named in frame()
    frame _cyc_src {
        quietly replace x = 7 in 2
        puttab, frame(_cyc_src) csv("`output_dir'/cyc30_f2c2.csv")
        assert `"`c(filename)'"' == `"`fn0'"' & c(changed) == 1 & x[2] == 7
    }
    capture frame drop _cyc_src
}
local _r = _rc
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": F2c clean source and current-frame source unchanged (rc=`_r')"

**## F2 control: puttab on the data in memory (never saved) is unchanged
local ++test_count
capture noisily {
    clear
    quietly set obs 2
    quietly generate x = _n
    quietly save "`output_dir'/cyc30_mem.dta", replace
    quietly replace x = 5 in 1
    local fn0 `"`c(filename)'"'
    puttab x, csv("`output_dir'/cyc30_f2ctl.csv")
    assert `"`c(filename)'"' == `"`fn0'"' & c(changed) == 1 & x[1] == 5
}
local _r = _rc
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": F2 control in-memory source unchanged (rc=`_r')"

**# F3: a workbook that cannot be written leaves every requested file as it was

**## F3a: a cell over Excel's 32,767 characters, csv() kept byte-identical
local ++test_count
capture noisily {
    local csv "`output_dir'/cyc30_f3a.csv"
    local xl  "`output_dir'/cyc30_f3a.xlsx"
    capture erase "`xl'"
    _cyc_seed "`csv'" "SENTINEL"
    _cyc_sum "`csv'"
    local s0 = r(sum)
    local l0 = r(len)
    clear
    quietly set obs 1
    quietly generate strL body = "a"
    forvalues j = 1/16 {
        quietly replace body = body + body
    }
    assert ustrlen(body[1]) == 65536
    capture noisily puttab body using "`xl'", csv("`csv'")
    assert _rc == 198
    capture confirm file "`xl'"
    assert _rc == 601
    _cyc_sum "`csv'"
    assert r(sum) == `s0' & r(len) == `l0'
    _cyc_slurp "`csv'"
    assert `"`r(text)'"' == "|SENTINEL"
}
local _r = _rc
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": F3a over-long cell refused before csv() is replaced (rc=`_r')"

**## F3b: a missing workbook directory, csv() and markdown() kept
local ++test_count
capture noisily {
    local csv "`output_dir'/cyc30_f3b.csv"
    local md  "`output_dir'/cyc30_f3b.md"
    _cyc_seed "`csv'" "SENTINEL"
    _cyc_seed "`md'" "MDSENTINEL"
    _cyc_sum "`csv'"
    local s0 = r(sum)
    _cyc_sum "`md'"
    local m0 = r(sum)
    clear
    quietly set obs 2
    quietly generate a = _n
    capture noisily puttab a using "`output_dir'/cyc30_no_such_dir/t.xlsx", csv("`csv'") markdown("`md'")
    local prc = _rc
    * the payload is still returned
    local nd = r(n_datarows)
    local rcsv `"`r(csv)'"'
    local rmd `"`r(markdown)'"'
    _cyc_sum "`csv'"
    assert r(sum) == `s0'
    _cyc_sum "`md'"
    assert r(sum) == `m0'
    assert `prc' == 603
    assert `nd' == 2 & `"`rcsv'"' == "" & `"`rmd'"' == ""
}
local _r = _rc
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": F3b missing directory refused before csv()/markdown() are replaced (rc=`_r')"

**## F3c: an existing using file that is not a workbook, csv() kept
local ++test_count
capture noisily {
    local csv "`output_dir'/cyc30_f3c.csv"
    local xl  "`output_dir'/cyc30_f3c.xlsx"
    _cyc_seed "`xl'" "not a workbook"
    _cyc_seed "`csv'" "SENTINEL"
    _cyc_sum "`csv'"
    local s0 = r(sum)
    _cyc_sum "`xl'"
    local x0 = r(sum)
    clear
    quietly set obs 2
    quietly generate a = _n
    capture noisily puttab a using "`xl'", csv("`csv'")
    assert _rc == 16103
    _cyc_sum "`csv'"
    assert r(sum) == `s0'
    _cyc_sum "`xl'"
    assert r(sum) == `x0'
}
local _r = _rc
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": F3c unreadable existing workbook refused before csv() is replaced (rc=`_r')"

**## F3 control: a writable workbook plus csv() writes both, with or without title
local ++test_count
capture noisily {
    local csv "`output_dir'/cyc30_f3ctl.csv"
    local xl  "`output_dir'/cyc30_f3ctl.xlsx"
    capture erase "`xl'"
    _cyc_seed "`csv'" "SENTINEL"
    clear
    quietly set obs 2
    quietly generate a = _n
    puttab a using "`xl'", csv("`csv'") sheet(T1)
    _cyc_slurp "`csv'"
    assert `"`r(text)'"' == "|a|1|2"
    * second sheet into the same (now existing) workbook, with a title
    puttab a using "`xl'", csv("`csv'") sheet(T2) title("Ttl")
    _cyc_slurp "`csv'"
    assert `"`r(text)'"' == "|Ttl,|a,|1,|2," | `"`r(text)'"' == "|Ttl|a|1|2"
    quietly import excel using "`xl'", sheet(T1) clear allstring
    assert B[2] == "a" & B[3] == "1" & B[4] == "2"
    quietly import excel using "`xl'", sheet(T2) clear allstring
    assert A[1] == "Ttl" & B[2] == "a" & B[4] == "2"
}
local _r = _rc
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": F3 control writable workbook and csv() both written (rc=`_r')"

**# F5: date/time display kept as formatted; numeric -0 cleanup kept

**## F5a: puttab csv() and workbook, %tcHH-MM
local ++test_count
capture noisily {
    clear
    quietly set obs 3
    quietly generate double stamp = clock("01jan2020 12:00:00", "DMYhms")
    quietly replace stamp = clock("01jan2020 10:05:00", "DMYhms") in 2
    quietly replace stamp = clock("01jan2020 00:00:00", "DMYhms") in 3
    format stamp %tcHH-MM
    forvalues i = 1/3 {
        local e`i' = string(stamp[`i'], "%tcHH-MM")
    }
    assert "`e1'" == "12-00" & "`e3'" == "00-00"
    local csv "`output_dir'/cyc30_f5a.csv"
    local xl  "`output_dir'/cyc30_f5a.xlsx"
    capture erase "`xl'"
    puttab stamp using "`xl'", csv("`csv'")
    _cyc_slurp "`csv'"
    assert `"`r(text)'"' == "|stamp|`e1'|`e2'|`e3'"
    quietly import excel using "`xl'", clear allstring
    assert B[3] == "`e1'" & B[4] == "`e2'" & B[5] == "`e3'"
}
local _r = _rc
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": F5a puttab keeps %tcHH-MM text (rc=`_r')"

**## F5b: stacktab frames(), %tcHH-MM
local ++test_count
capture noisily {
    capture frame drop _cyc_tm
    frame create _cyc_tm
    frame _cyc_tm {
        quietly set obs 2
        quietly generate str4 lab = cond(_n == 1, "noon", "dawn")
        quietly generate double stamp = clock("01jan2020 12:00:00", "DMYhms")
        quietly replace stamp = clock("01jan2020 06:00:00", "DMYhms") in 2
        format stamp %tcHH-MM
        local e1 = string(stamp[1], "%tcHH-MM")
        local e2 = string(stamp[2], "%tcHH-MM")
    }
    local book "`output_dir'/cyc30_f5b.xlsx"
    local csv "`output_dir'/cyc30_f5b.csv"
    capture erase "`book'"
    stacktab using "`book'", frames(_cyc_tm) sheet(S) csv("`csv'")
    _cyc_slurp "`csv'"
    assert strpos(`"`r(text)'"', "noon,`e1'") > 0
    assert strpos(`"`r(text)'"', "dawn,`e2'") > 0
    assert strpos(`"`r(text)'"', "1200") == 0 & strpos(`"`r(text)'"', "0600") == 0
    quietly import excel using "`book'", sheet(S) clear allstring
    local hits 0
    foreach v of varlist _all {
        quietly count if `v' == "`e1'"
        local hits = `hits' + r(N)
        quietly count if `v' == "`e2'"
        local hits = `hits' + r(N)
    }
    assert `hits' == 2
    capture frame drop _cyc_tm
}
local _r = _rc
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": F5b stacktab frames() keeps %tcHH-MM text (rc=`_r')"

**## F5c: the shared xlsx writer on a numeric %tcHH-MM column
local ++test_count
capture noisily {
    clear
    quietly set obs 1
    quietly generate double stamp = clock("01jan2020 12:00:00", "DMYhms")
    format stamp %tcHH-MM
    local e1 = string(stamp[1], "%tcHH-MM")
    local xl "`output_dir'/cyc30_f5c.xlsx"
    capture erase "`xl'"
    tempname bk
    _tabtools_xlsx_write using "`xl'", sheet(S) book(`bk')
    mata: `bk'.close_book()
    capture mata: mata drop `bk'
    quietly import excel using "`xl'", clear allstring
    assert A[1] == "`e1'"
}
local _r = _rc
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": F5c xlsx writer keeps %tcHH-MM text (rc=`_r')"

**## F5d: the same numeric time and a rounded negative zero in text writers
foreach writer in markdown latex {
    local ++test_count
    capture noisily {
        clear
        quietly set obs 2
        generate double stamp = clock("01jan2020 12:00:00", "DMYhms")
        format stamp %tcHH-MM
        generate double delta = -0.0001
        format delta %9.2f
        local ext = cond("`writer'" == "markdown", "md", "tex")
        local file "`output_dir'/cyc30_f5d.`ext'"
        _tabtools_`writer'_write using "`file'", headerstart(1) datastart(2)
        _cyc_slurp "`file'"
        assert strpos(`"`r(text)'"', "12-00") > 0
        assert strpos(`"`r(text)'"', "0.00") > 0 & !strpos(`"`r(text)'"', "-0.00")
    }
    local _r = _rc
    if `_r' == 0 local ++pass_count
    else local ++fail_count
    display cond(`_r' == 0, "  PASS", "  FAIL") ": F5d `writer' time separators and numeric zero (rc=`_r')"
}

**## F5 control: numeric negative zero cleaned; hyphenated dates and strings unchanged
local ++test_count
capture noisily {
    clear
    quietly set obs 2
    quietly generate double v = -0.0001
    quietly replace v = -3 in 2
    format v %9.2f
    quietly generate double d = mdy(1, 5, 2020)
    format d %tdCCYY-NN-DD
    quietly generate str5 s = "12-00"
    local ed = string(d[1], "%tdCCYY-NN-DD")
    local csv "`output_dir'/cyc30_f5ctl.csv"
    local xl  "`output_dir'/cyc30_f5ctl.xlsx"
    capture erase "`xl'"
    puttab v d s using "`xl'", csv("`csv'")
    _cyc_slurp "`csv'"
    assert `"`r(text)'"' == "|v,d,s|0.00,`ed',12-00|-3.00,`ed',12-00"
    tempname bk
    _tabtools_xlsx_write using "`output_dir'/cyc30_f5ctl2.xlsx", sheet(S) book(`bk')
    mata: `bk'.close_book()
    capture mata: mata drop `bk'
    quietly import excel using "`output_dir'/cyc30_f5ctl2.xlsx", clear allstring
    assert A[1] == "0.00" & A[2] == "-3.00"
    assert B[1] == "`ed'" & C[1] == "12-00"
}
local _r = _rc
if `_r' == 0 local ++pass_count
else local ++fail_count
display cond(`_r' == 0, "  PASS", "  FAIL") ": F5 control numeric -0 cleanup and other formats unchanged (rc=`_r')"

display as result "puttab/stacktab cycle 2026-11-30 QA summary: `pass_count' passed, `fail_count' failed"
local _tc = `pass_count' + `fail_count'
display "RESULT: test_cycle_20261130_puttab_stacktab tests=`_tc' pass=`pass_count' fail=`fail_count'"
log close _cyc
if `fail_count' > 0 exit 1
