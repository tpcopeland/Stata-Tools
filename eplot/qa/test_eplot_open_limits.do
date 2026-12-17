*! test_eplot_open_limits.do - open confidence limits in every input mode
*! Data and frame modes keep a row whose limit exponentiates to zero or past
*! the largest number, as estimates and matrix modes do, with the same note;
*! a supplied missing upper limit is read as unbounded, so a frame written by
*! export() under eform replots with frame(); a missing lower limit, a pooled
*! diamond row with an open interval, and a non-eform overflow stay refused.
*! Under logscale a zero limit (lower or upper) is left out of the graph and
*! never stretches the axis, read back from SVG tick positions.  Row labels
*! ending in a backtick or holding a compound quote print verbatim in every
*! note and refusal (r(132) before), and the refusal detail survives quietly.

clear all
set varabbrev off
set graphics off
version 16.0

capture log close _all
log using "test_eplot_open_limits.log", replace text nomsg

local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
do "`qa_dir'/_eplot_qa_common.do"
quietly _eplot_qa_bootstrap

global OL_CAPN 0
local test_count 0
local pass_count 0
local fail_count 0
local failed_tests ""

* Runs a command with its console output captured in a text file and returns
* the file (r(file)) and the command's rc (r(rc)).
capture program drop _ol_capture
program define _ol_capture, rclass
    version 16.0
    gettoken cmd 0 : 0
    global OL_CAPN = $OL_CAPN + 1
    local f "`c(tmpdir)'/ol_capture_$OL_CAPN.log"
    local ls = c(linesize)
    set linesize 255
    quietly log using `"`f'"', text name(_olcap) replace
    capture noisily `cmd'
    local rc = _rc
    set linesize `ls'
    quietly log close _olcap
    return local file `"`f'"'
    return scalar rc = `rc'
end

* r(n) = occurrences in a file of the text held in global OL_NEEDLE (the
* needle travels in a global so it is never macro-expanded).
capture program drop _ol_count
program define _ol_count, rclass
    version 16.0
    args file
    mata: st_numscalar("r(n)", _ol_occ(`"`file'"', st_global("OL_NEEDLE")))
    return scalar n = r(n)
end

* r(x) = x coordinate of the SVG text element whose content is the text held
* in global OL_NEEDLE (missing when absent).
capture program drop _ol_svgx
program define _ol_svgx, rclass
    version 16.0
    args file
    mata: st_numscalar("r(x)", _ol_x(`"`file'"', st_global("OL_NEEDLE")))
    return scalar x = r(x)
end

mata:
string scalar _ol_read(string scalar fn)
{
    real scalar fh
    string scalar txt, chunk
    fh = fopen(fn, "r")
    txt = ""
    while ((chunk = fread(fh, 65536)) != J(0, 0, "")) txt = txt + chunk
    fclose(fh)
    return(txt)
}
real scalar _ol_occ(string scalar fn, string scalar needle)
{
    real scalar n
    string scalar txt
    txt = _ol_read(fn)
    n = 0
    while (strpos(txt, needle)) {
        n++
        txt = substr(txt, strpos(txt, needle) + strlen(needle), .)
    }
    return(n)
}
real scalar _ol_x(string scalar fn, string scalar label)
{
    string scalar txt, tail
    real scalar p
    txt = _ol_read(fn)
    p = strpos(txt, ">" + label + "</text>")
    if (!p) return(.)
    // The opening tag of that text element ends at p.
    tail = substr(txt, 1, p)
    tail = substr(tail, strrpos(tail, "<text"), .)
    if (!ustrregexm(tail, `"x="([0-9.]+)""')) return(.)
    return(strtoreal(ustrregexs(1)))
}
end

* Three rows on the log scale: an ordinary one, one whose limits overflow and
* underflow under eform, and one whose lower limit underflows.
capture program drop _ol_rows
program define _ol_rows
    version 16.0
    clear
    quietly set obs 3
    gen str20 lab = "a" in 1
    replace lab = "b" in 2
    replace lab = "c" in 3
    gen double es = cond(_n == 1, 0.1, cond(_n == 2, 1, -1))
    gen double lci = cond(_n == 1, -0.2, cond(_n == 2, -800, -900))
    gen double uci = cond(_n == 1, 0.4, cond(_n == 2, 800, -0.5))
end

**# Data and frame modes keep open limits under eform
**## 1. data mode: rows kept, r(table) holds 0 and missing, rows named
local ++test_count
capture noisily {
    _ol_rows
    _ol_capture `"eplot es lci uci, labels(lab) eform nodraw"'
    assert r(rc) == 0
    local f `"`r(file)'"'
    global OL_NEEDLE "(note: 2 row(s) have a zero or missing confidence limit after exponentiation: b, c;"
    _ol_count `"`f'"'
    assert r(n) == 1
    eplot es lci uci, labels(lab) eform nodraw
    matrix T = r(table)
    assert r(k) == 3 & rowsof(T) == 3
    assert !missing(T[1,1], T[1,3], T[2,1], T[3,1], T[3,3])
    assert !missing(T[1,1], T[1,3]) & abs(T[1,1] / exp(0.1) - 1) < 1e-12 & abs(T[1,3] / exp(0.4) - 1) < 1e-12
    assert !missing(T[2,1]) & abs(T[2,1] / exp(1) - 1) < 1e-12 & T[2,2] == 0 & missing(T[2,3])
    assert !missing(T[3,1]) & abs(T[3,1] / exp(-1) - 1) < 1e-12 & T[3,2] == 0
    assert !missing(T[3,3]) & abs(T[3,3] / exp(-0.5) - 1) < 1e-12
    * The axis comes from the finite values and the estimates, never 0 or .
    eplot es lci uci, labels(lab) eform logscale nodraw
    assert r(k) == 3
    * noci: no note, the same rows.
    _ol_capture `"eplot es lci uci, labels(lab) eform noci nodraw"'
    assert r(rc) == 0
    global OL_NEEDLE "zero or missing confidence limit"
    _ol_count `"`r(file)'"'
    assert r(n) == 0
}
if _rc == 0 local ++pass_count
else {
    display as error "FAIL: OL1"
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

**## 2. frame mode: the same rows and note
local ++test_count
capture noisily {
    _ol_rows
    capture frame drop ol_fr
    frame put lab es lci uci, into(ol_fr)
    _ol_capture `"eplot, frame(ol_fr) estimate(es) ll(lci) ul(uci) labels(lab) eform nodraw"'
    assert r(rc) == 0
    global OL_NEEDLE "(note: 2 row(s) have a zero or missing confidence limit after exponentiation: b, c;"
    _ol_count `"`r(file)'"'
    assert r(n) == 1
    eplot, frame(ol_fr) estimate(es) ll(lci) ul(uci) labels(lab) eform logscale nodraw
    matrix T = r(table)
    assert T[2,2] == 0 & missing(T[2,3]) & T[3,2] == 0
    frame drop ol_fr
}
if _rc == 0 local ++pass_count
else {
    display as error "FAIL: OL2"
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

**# export() then frame() round trip
**## 3. stcox with a category without events: estimates export replots
local ++test_count
capture noisily {
    clear
    set seed 1
    quietly set obs 300
    gen arm = mod(_n, 3)
    gen age = 50 + 10 * rnormal()
    gen t = rexponential(5)
    gen d = runiform() < .6
    quietly replace d = 0 if arm == 2
    quietly stset t, failure(d)
    quietly stcox i.arm age
    capture frame drop ol_rt
    eplot ., eform export(ol_rt) nodraw
    matrix E = r(table)
    assert E[2,2] == 0 & missing(E[2,3])
    frame ol_rt: assert ll == 0 & missing(ul) if label == "2.arm"
    * As documented: null(1), and logscale when the original used it.
    _ol_capture `"eplot, frame(ol_rt) null(1) nodraw"'
    assert r(rc) == 0
    global OL_NEEDLE "(note: 1 row(s) have a zero or missing confidence limit: 2.arm;"
    _ol_count `"`r(file)'"'
    assert r(n) == 1
    eplot, frame(ol_rt) null(1) nodraw
    matrix R = r(table)
    forvalues i = 1/3 {
        assert !missing(R[`i',1], E[`i',1]) & reldif(R[`i',1], E[`i',1]) < 1e-12
    }
    * The limits agree cell by cell; only 2.arm's upper limit is missing,
    * on both sides.
    forvalues i = 1/3 {
        forvalues j = 2/3 {
            if `i' == 2 & `j' == 3 {
                assert missing(R[`i',`j']) & missing(E[`i',`j'])
            }
            else {
                assert !missing(R[`i',`j'], E[`i',`j']) & ///
                    reldif(R[`i',`j'], E[`i',`j']) < 1e-12
            }
        }
    }
    eplot, frame(ol_rt) null(1) logscale nodraw
    matrix R = r(table)
    assert R[2,2] == 0 & missing(R[2,3])
    assert !missing(R[2,1], E[2,1]) & reldif(R[2,1], E[2,1]) < 1e-12
    frame drop ol_rt
}
if _rc == 0 local ++pass_count
else {
    display as error "FAIL: OL3"
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

**## 4. data-mode export under eform logscale replots via frame()
local ++test_count
capture noisily {
    _ol_rows
    capture frame drop ol_rt2
    eplot es lci uci, labels(lab) eform logscale export(ol_rt2) nodraw
    matrix E = r(table)
    eplot, frame(ol_rt2) null(1) logscale nodraw
    matrix R = r(table)
    assert rowsof(R) == 3
    forvalues i = 1/3 {
        assert !missing(R[`i',1], E[`i',1]) & reldif(R[`i',1], E[`i',1]) < 1e-12
    }
    assert R[2,2] == 0 & missing(R[2,3]) & R[3,2] == 0
    frame drop ol_rt2
}
if _rc == 0 local ++pass_count
else {
    display as error "FAIL: OL4"
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

**# Supplied limits without eform
**## 5. a missing upper limit is kept; a missing lower limit is refused
local ++test_count
capture noisily {
    clear
    quietly set obs 2
    gen double es = _n
    gen double lci = cond(_n == 1, 0.5, 1)
    gen double uci = cond(_n == 1, 1.5, .)
    _ol_capture `"eplot es lci uci, nodraw"'
    assert r(rc) == 0
    global OL_NEEDLE "(note: 1 row(s) have a zero or missing confidence limit: Row 2;"
    _ol_count `"`r(file)'"'
    assert r(n) == 1
    eplot es lci uci, nodraw
    assert r(k) == 2 & r(table)[2,2] == 1 & missing(r(table)[2,3])
    * Swapped by rescale(-1) the open bound would be the lower one: refused
    * without eform, exp(-inf) = 0 with it.
    capture eplot es lci uci, rescale(-1) nodraw
    assert _rc == 198
    eplot es lci uci, rescale(-1) eform nodraw
    matrix T = r(table)
    assert T[2,2] == 0 & !missing(T[2,3]) & abs(T[2,3] / exp(-1) - 1) < 1e-12
    assert !missing(T[2,1]) & abs(T[2,1] / exp(-2) - 1) < 1e-12
    * An upper limit that rescale() overflows is not a supplied open limit.
    quietly replace uci = 1e300 in 2
    capture eplot es lci uci, rescale(1e10) nodraw
    assert _rc == 198
    * A missing lower limit with an upper one.
    quietly replace uci = 3 in 2
    quietly replace lci = . in 2
    _ol_capture `"eplot es lci uci, nodraw"'
    assert r(rc) == 198
    local f `"`r(file)'"'
    global OL_NEEDLE "a lower confidence limit may be missing only where the upper limit is also missing;"
    _ol_count `"`f'"'
    assert r(n) == 1
    * Named before labels are built: by observation number.
    global OL_NEEDLE "1 effect row(s) have a missing lower limit: obs 2"
    _ol_count `"`f'"'
    assert r(n) == 1
}
if _rc == 0 local ++pass_count
else {
    display as error "FAIL: OL5"
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

**## 6. a pooled diamond row needs both limits; nodiamonds draws a marker
local ++test_count
capture noisily {
    _ol_rows
    gen byte t = cond(_n == 2, 5, 1)
    _ol_capture `"eplot es lci uci, labels(lab) type(t) eform nodraw"'
    assert r(rc) == 198
    local f `"`r(file)'"'
    global OL_NEEDLE "a pooled row drawn as a diamond needs both confidence limits;"
    _ol_count `"`f'"'
    assert r(n) == 1
    global OL_NEEDLE "1 row(s) affected: b; nodiamonds draws them as markers"
    _ol_count `"`f'"'
    assert r(n) == 1
    * r(k) counts regular effects; r(table) holds all three rows.
    eplot es lci uci, labels(lab) type(t) eform nodiamonds nodraw
    assert r(k) == 2 & rowsof(r(table)) == 3 & missing(r(table)[2,3])
    * On a linear axis a zero lower limit draws a diamond; on a log axis not.
    quietly replace t = cond(_n == 3, 5, 1)
    eplot es lci uci, labels(lab) type(t) eform nodraw
    assert r(k) == 2 & r(table)[3,2] == 0
    capture eplot es lci uci, labels(lab) type(t) eform logscale nodraw
    assert _rc == 198
}
if _rc == 0 local ++pass_count
else {
    display as error "FAIL: OL6"
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

**# A zero limit never stretches a log axis
**## 7. matrix mode: an upper limit of exactly 0 after eform (R-EP-3)
local ++test_count
capture noisily {
    clear
    matrix M = (0, -900, -800 \ 0.2, 0.1, 0.3)
    matrix rownames M = z w
    local svg "`c(tmpdir)'/ol_m.svg"
    _ol_capture `"eplot, matrix(M) eform logscale name(ol_m, replace)"'
    assert r(rc) == 0
    global OL_NEEDLE "(note: 1 row(s) have a zero or missing confidence limit after exponentiation: z;"
    _ol_count `"`r(file)'"'
    assert r(n) == 1
    eplot, matrix(M) eform logscale name(ol_m, replace)
    matrix T = r(table)
    assert T[1,1] == 1 & T[1,2] == 0 & T[1,3] == 0
    quietly graph export `"`svg'"', name(ol_m) replace
    * Ticks 1 and 1.46 span the plot region; with the axis stretched to the
    * smallest double they sat a few units apart at its right edge.
    global OL_NEEDLE "1"
    _ol_svgx `"`svg'"'
    local x1 = r(x)
    global OL_NEEDLE "1.46"
    _ol_svgx `"`svg'"'
    local x2 = r(x)
    assert !missing(`x1', `x2') & `x2' - `x1' > 1000
    graph drop ol_m
}
if _rc == 0 local ++pass_count
else {
    display as error "FAIL: OL7"
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

**## 8. data mode logscale: zero lower and upper limits are not drawn
local ++test_count
capture noisily {
    clear
    quietly set obs 2
    gen str5 lab = cond(_n == 1, "z", "w")
    gen double es = cond(_n == 1, 0, 0.2)
    gen double lci = cond(_n == 1, -900, 0.1)
    gen double uci = cond(_n == 1, -800, 0.3)
    local svg "`c(tmpdir)'/ol_d.svg"
    eplot es lci uci, labels(lab) eform logscale name(ol_d, replace)
    matrix T = r(table)
    assert T[1,2] == 0 & T[1,3] == 0
    quietly graph export `"`svg'"', name(ol_d) replace
    global OL_NEEDLE "1"
    _ol_svgx `"`svg'"'
    local x1 = r(x)
    global OL_NEEDLE "1.46"
    _ol_svgx `"`svg'"'
    local x2 = r(x)
    assert !missing(`x1', `x2') & `x2' - `x1' > 1000
    graph drop ol_d
}
if _rc == 0 local ++pass_count
else {
    display as error "FAIL: OL8"
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

**# Labels ending in a backtick or holding a compound quote (R-EP-2)
**## 9. every note and refusal prints the label verbatim
local ++test_count
capture noisily {
    foreach k in 1 2 {
        _ol_rows
        if `k' == 1 mata: st_global("OL_LAB", "x" + char(96))
        else mata: st_global("OL_LAB", char(96) + char(34) + "q")
        mata: st_sstore(2, "lab", st_global("OL_LAB"))
        * Open-limit note.
        _ol_capture `"eplot es lci uci, labels(lab) eform nodraw"'
        assert r(rc) == 0
        mata: st_global("OL_NEEDLE", "after exponentiation: " + st_global("OL_LAB") + ", c;")
        _ol_count `"`r(file)'"'
        assert r(n) == 1
        * Refusal: an estimate that overflows.
        quietly replace es = 800 in 2
        _ol_capture `"eplot es lci uci, labels(lab) eform nodraw"'
        assert r(rc) == 198
        mata: st_global("OL_NEEDLE", "  1 row(s) affected: " + st_global("OL_LAB") + "; drop() leaves a row out")
        _ol_count `"`r(file)'"'
        assert r(n) == 1
        * Estimate outside its own interval.
        quietly replace es = 900 in 2
        _ol_capture `"eplot es lci uci, labels(lab) nodraw"'
        assert r(rc) == 0
        mata: st_global("OL_NEEDLE", "outside their own interval: " + st_global("OL_LAB") + ";")
        _ol_count `"`r(file)'"'
        assert r(n) == 1
        * Missing estimate.
        quietly replace es = . in 2
        _ol_capture `"eplot es lci uci, labels(lab) nodraw"'
        assert r(rc) == 0
        mata: st_global("OL_NEEDLE", "the interval is missing: " + st_global("OL_LAB") + ";")
        _ol_count `"`r(file)'"'
        assert r(n) == 1
        * Missing lower limit.
        quietly replace es = 1 in 2
        quietly replace lci = . in 2
        _ol_capture `"eplot es lci uci, labels(lab) nodraw"'
        assert r(rc) == 198
        mata: st_global("OL_NEEDLE", "missing lower limit: " + st_global("OL_LAB"))
        _ol_count `"`r(file)'"'
        assert r(n) == 1
        * Diamond refusal.
        quietly replace lci = -800 in 2
        gen byte t = cond(_n == 2, 5, 1)
        _ol_capture `"eplot es lci uci, labels(lab) type(t) eform nodraw"'
        assert r(rc) == 198
        mata: st_global("OL_NEEDLE", "  1 row(s) affected: " + st_global("OL_LAB") + "; nodiamonds")
        _ol_count `"`r(file)'"'
        assert r(n) == 1
        * The row is drawn and stored under its label.
        eplot es lci uci, labels(lab) eform nodraw
        assert r(k) == 3
    }
    * quietly silences the note, and no Mata variable is left behind.
    _ol_rows
    _ol_capture `"quietly eplot es lci uci, labels(lab) eform nodraw"'
    assert r(rc) == 0
    global OL_NEEDLE "zero or missing"
    _ol_count `"`r(file)'"'
    assert r(n) == 0
    mata: st_numscalar("r(nm)", rows(direxternal("*")))
    assert r(nm) == 0
}
if _rc == 0 local ++pass_count
else {
    display as error "FAIL: OL9"
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

**# quietly keeps the refusal detail (review of R-EP-2)
**## 10. the line naming the refused rows survives quietly, as display as error does
local ++test_count
capture noisily {
    * Overflowing estimate.
    _ol_rows
    quietly replace es = 800 in 2
    _ol_capture `"quietly eplot es lci uci, labels(lab) eform nodraw"'
    assert r(rc) == 198
    local f `"`r(file)'"'
    global OL_NEEDLE "  1 row(s) affected: b; drop() leaves a row out"
    _ol_count `"`f'"'
    assert r(n) == 1
    * Plain capture stays silent, as it is for display as error.
    _ol_capture `"capture eplot es lci uci, labels(lab) eform nodraw"'
    _ol_count `"`r(file)'"'
    assert r(n) == 0
    * Negative rescale() of an unbounded upper limit without eform.
    _ol_rows
    quietly replace lci = 0.5 in 2
    quietly replace uci = . in 2
    _ol_capture `"quietly eplot es lci uci, labels(lab) rescale(-1) nodraw"'
    assert r(rc) == 198
    _ol_count `"`r(file)'"'
    assert r(n) == 1
    * Missing lower limit.
    _ol_rows
    quietly replace lci = . in 2
    _ol_capture `"quietly eplot es lci uci, labels(lab) nodraw"'
    assert r(rc) == 198
    global OL_NEEDLE "1 effect row(s) have a missing lower limit: b"
    _ol_count `"`r(file)'"'
    assert r(n) == 1
    * Pooled diamond row with an open interval.
    _ol_rows
    gen byte t = cond(_n == 2, 5, 1)
    _ol_capture `"quietly eplot es lci uci, labels(lab) type(t) eform nodraw"'
    assert r(rc) == 198
    global OL_NEEDLE "  1 row(s) affected: b; nodiamonds draws them as markers"
    _ol_count `"`r(file)'"'
    assert r(n) == 1
}
if _rc == 0 local ++pass_count
else {
    display as error "FAIL: OL10"
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

capture graph drop _all
capture frame drop ol_fr
capture frame drop ol_rt
capture frame drop ol_rt2
macro drop OL_NEEDLE OL_CAPN OL_LAB
display as result "Test Results: `pass_count'/`test_count' passed, `fail_count' failed"
_eplot_qa_result test_eplot_open_limits, tests(`test_count') pass(`pass_count') fail(`fail_count') skip(0)

if `fail_count' > 0 {
    display as error "FAILED TESTS:`failed_tests'"
    capture log close
    exit 1
}
capture log close
