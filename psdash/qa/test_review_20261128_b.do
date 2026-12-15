* test_review_20261128_b.do -- psdash review 2026-11-28, slice B (weights + support)
* Author: Timothy P Copeland, Karolinska Institutet
*
*   B1  failing trim() must not destroy the replace() target nor leave generate()
*   B2  binary support generate() must not overwrite a psvars() component
*   B3  supplied wvar() rows dropped for missing PS are ledgered
*   B4  psvars() help claim for a binary treatment matches behaviour
*   B5  detail help claim matches output
*
* Usage: cd psdash/qa && stata-mp -b do test_review_20261128_b.do
version 16.0
capture log close _all
log using test_review_20261128_b.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
local tests = 0
local pass = 0
local fail = 0
local skip = 0
global RV28B_FAILED ""

capture program drop _rv28b_rec
program define _rv28b_rec
    args name rc
    if `rc' {
        display as error "FAIL: `name' (rc=`rc')"
        global RV28B_FAILED "$RV28B_FAILED `name'"
    }
    else display as result "PASS: `name'"
end

**# B1a: failing trim() keeps the replace() target intact
capture noisily {
    clear
    set obs 1100
    generate byte t = _n <= 100
    generate double w = cond(t, 1, cond(_n <= 200, 1, 0))
    generate double keepme = 42
    capture psdash weights t, wvar(w) trim(80) generate(keepme) replace
    assert _rc != 0
    quietly summarize keepme
    assert r(N) == 1100 & !missing(r(mean)) & abs(r(mean) - 42) < 1e-9
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_rv28b_rec "B1a: failed trim() leaves replace() target untouched" `rc'

**# B1b: failing trim() leaves no partial generate() variable
capture noisily {
    clear
    set obs 1100
    generate byte t = _n <= 100
    generate double w = cond(t, 1, cond(_n <= 200, 1, 0))
    capture psdash weights t, wvar(w) trim(80) generate(newv)
    assert _rc != 0
    capture confirm variable newv, exact
    assert _rc == 111
    assert _N == 1100 & w == (_n <= 200)
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_rv28b_rec "B1b: failed trim() leaves no generate() variable" `rc'

**# B2: binary support generate() cannot overwrite psvars() component
capture noisily {
    clear
    set obs 300
    set seed 4
    generate double x = rnormal()
    generate byte t = runiform() < invlogit(x)
    quietly mlogit t x
    quietly predict double p0 p1, pr
    quietly summarize p0
    local m0 = r(mean)
    capture psdash support t, psvars(p0 p1) threshold(.1) generate(p0) replace nograph
    assert _rc != 0
    quietly summarize p0
    assert !missing(r(mean)) & abs(r(mean) - `m0') < 1e-12
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_rv28b_rec "B2: support generate() refuses a psvars() component" `rc'

**# B3: missing-PS rows dropped under supplied wvar() are ledgered
capture noisily {
    clear
    set seed 101
    set obs 400
    generate double x = rnormal()
    generate byte t = runiform() < invlogit(.5*x)
    generate double ps = invlogit(.5*x)
    generate double w = cond(t, 1/ps, 1/(1-ps))
    replace ps = . in 1/40
    quietly psdash weights t ps, wvar(w)
    assert r(N) == 360
    assert r(n_wt_dropped) == 40
    * the missing-PS rows are a finding, not only a count
    assert !missing(r(n_warnings)) & r(n_warnings) >= 1
    assert strpos(`"`r(warnings)'"', "40 obs dropped (missing PS)") > 0
    assert strpos(`"`r(warnings)'"', "(missing weight)") == 0
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_rv28b_rec "B3: n_wt_dropped counts missing-PS rows under wvar()" `rc'

**# B4: binary psvars() uses the P(A=1|X) column, as documented
capture noisily {
    tempname fh
    tempfile h
    local claims 0
    findfile psdash_weights.sthlp
    file open `fh' using "`r(fn)'", read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`macval(line)'"', "For a binary treatment it is ignored") local claims 1
        file read `fh' line
    }
    file close `fh'
    clear
    set obs 300
    set seed 4
    generate double x = rnormal()
    generate byte t = runiform() < invlogit(x)
    generate double junk1 = runiform()
    generate double junk2 = 1 - junk1
    quietly psdash weights t junk2
    local ess_j2 = r(ess)
    assert !missing(`ess_j2')
    capture psdash weights t, psvars(junk1 junk2)
    local rc2 = _rc
    local ess_p = .
    if !`rc2' local ess_p = r(ess)
    * Documented behaviour (psdash_weights.sthlp psvars()): for a binary
    * treatment two psvars() are taken in ascending-level order and the second,
    * P(A=1|X), is the PS, so the result equals the positional junk2 run.
    assert `rc2' == 0
    assert !missing(`ess_p') & abs(`ess_p' - `ess_j2') < 1e-9
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_rv28b_rec "B4: binary psvars() uses the P(A=1) column as documented" `rc'

**# B5: help claim that detail adds arm-specific diagnostics matches output
capture noisily {
    tempname fh
    local claims 0
    findfile psdash_weights.sthlp
    file open `fh' using "`r(fn)'", read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`macval(line)'"', "det:ail}") & strpos(`"`macval(line)'"', "arm") local claims 1
        file read `fh' line
    }
    file close `fh'
    sysuse auto, clear
    quietly logit foreign mpg weight
    quietly predict double ps, pr
    tempfile l1 l2
    quietly log using "`l1'", text replace name(rv28b_plain)
    psdash weights foreign ps
    quietly log close rv28b_plain
    quietly log using "`l2'", text replace name(rv28b_det)
    psdash weights foreign ps, detail
    quietly log close rv28b_det
    * collect plain lines
    local plain ""
    file open `fh' using "`l1'", read text
    file read `fh' line
    local np 0
    while r(eof) == 0 {
        local ++np
        local P`np' `"`macval(line)'"'
        file read `fh' line
    }
    file close `fh'
    local armnew 0
    local inpct 0
    file open `fh' using "`l2'", read text
    file read `fh' line
    while r(eof) == 0 {
        local s `"`macval(line)'"'
        if strpos(`"`s'"', "Percentile Distribution") local inpct 1
        else if strpos(`"`s'"', "Effective Sample Size") | strpos(`"`s'"', "Extreme Weight") local inpct 0
        if substr(`"`s'"', 1, 2) == ". " | substr(`"`s'"', 1, 2) == "> " {
        }
        else if !`inpct' {
            local found 0
            forvalues i = 1/`np' {
                if `"`macval(P`i')'"' == `"`s'"' local found 1
            }
            if !`found' local ++armnew
        }
        else if strpos(`"`s'"', "Treated") | strpos(`"`s'"', "Control") local armnew = `armnew' + 1
        file read `fh' line
    }
    file close `fh'
    capture erase "`l1'"
    capture erase "`l2'"
    if `claims' assert `armnew' > 0
}
local rc = _rc
capture log close rv28b_plain
capture log close rv28b_det
local ++tests
if `rc' local ++fail
else local ++pass
_rv28b_rec "B5: detail adds arm-specific output if help says so" `rc'

graph drop _all
display "RESULT: test_review_20261128_b tests=`tests' pass=`pass' fail=`fail' skip=`skip'"
if `fail' display as error "Failed:$RV28B_FAILED"
global RV28B_FAILED
_psdash_qa_cleanup
log close
if `fail' {
    exit 1
}
