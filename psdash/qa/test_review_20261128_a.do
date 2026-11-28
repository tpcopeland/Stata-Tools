* test_review_20261128_a.do -- psdash review 2026-11-28, slice A (balance)
* Author: Timothy P Copeland, Karolinska Institutet
*
*   A1  base-marked factor cells in interactions are kept as columns
*   A2  infinite VR (.a) is distinguishable from undefined VR in the xlsx
*   A3  xlsx export does not print one "file ... saved" line per cell
*
* Usage: cd psdash/qa && stata-mp -b do test_review_20261128_a.do
version 16.0
capture log close _all
log using test_review_20261128_a.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
local tests = 0
local pass = 0
local fail = 0
local skip = 0
global R1128A_FAILED ""

capture program drop _r1128a_rec
program define _r1128a_rec
    args name rc
    if `rc' {
        display as error "FAIL: `name' (rc=`rc')"
        global R1128A_FAILED "$R1128A_FAILED `name'"
    }
    else display as result "PASS: `name'"
end

**# A1a: i.cat#c.x keeps the base-marked cell 1b.cat#c.x
capture noisily {
    clear
    set seed 12
    set obs 600
    gen byte cat = 1 + mod(_n, 3)
    gen x = rnormal()
    gen byte t = runiform() < invlogit(.5*x*(cat==1) - .4*x*(cat==2))
    quietly logit t i.cat#c.x
    quietly predict double ps, pr
    quietly psdash balance t ps, covariates(i.cat#c.x) nowvar nograph
    local vl "`r(varlist)'"
    display "varlist: `vl'"
    assert `: word count `vl'' == 3
    assert `: list posof "1b.cat#c.x" in vl' > 0
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128a_rec "A1a: i.cat#c.x keeps 1b.cat#c.x" `rc'

**# A1b: i.cat#i.g keeps all 5 estimated cells
capture noisily {
    clear
    set seed 12
    set obs 600
    gen byte cat = 1 + mod(_n, 3)
    gen x = rnormal()
    gen byte g = runiform() < .5
    gen byte t = runiform() < invlogit(.5*x*(cat==1) - .4*x*(cat==2))
    quietly logit t i.cat#i.g
    quietly predict double ps, pr
    quietly psdash balance t ps, covariates(i.cat#i.g) nowvar nograph
    local vl "`r(varlist)'"
    display "varlist: `vl'"
    assert `: word count `vl'' == 5
    assert `: list posof "1b.cat#1.g" in vl' > 0
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128a_rec "A1b: i.cat#i.g keeps 5 cells" `rc'

**# A1c: auto-detected covariates from teffects ipw keep 1b.cat#c.x
capture noisily {
    clear
    set seed 12
    set obs 600
    gen byte cat = 1 + mod(_n, 3)
    gen x = rnormal()
    gen byte t = runiform() < invlogit(.5*x*(cat==1) - .4*x*(cat==2))
    gen y = rnormal() + t
    quietly teffects ipw (y) (t i.cat#c.x)
    quietly psdash balance, nowvar nograph
    local vl "`r(varlist)'"
    display "varlist: `vl'"
    assert `: list posof "1b.cat#c.x" in vl' > 0
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128a_rec "A1c: teffects auto-detect keeps 1b.cat#c.x" `rc'

**# A2: infinite VR is not a blank cell in the xlsx
capture noisily {
    clear
    set obs 200
    gen byte t = _n <= 100
    gen v = cond(t, rnormal(), 1)
    gen x = rnormal()
    tempfile xl
    local xlf "`xl'.xlsx"
    quietly psdash balance t, covariates(v x) nowvar nograph xlsx("`xlf'")
    tempname B
    matrix `B' = r(balance)
    assert el(`B', 1, 4) == .a
    import excel using "`xlf'", clear cellrange(A2) firstrow allstring
    list
    capture erase "`xlf'"
    * the first row (covariate v) must have a non-blank VR cell
    ds
    local found 0
    foreach c of varlist * {
        if strpos(lower("`c'"), "vr") & strpos(lower("`c'"), "raw") {
            local found 1
            assert !missing(`c'[1]) & `c'[1] != ""
        }
    }
    assert `found' == 1
}
local rc = _rc
local ++tests
if `rc' local ++fail
else local ++pass
_r1128a_rec "A2: infinite VR not blank in xlsx" `rc'

**# A3: xlsx export prints no per-cell 'file ... saved' lines
capture noisily {
    sysuse auto, clear
    quietly logit foreign mpg weight
    quietly predict double ps, pr
    tempfile xl cap
    local xlf "`xl'.xlsx"
    local capf "`cap'.txt"
    log using "`capf'", text replace name(r1128a_cap)
    psdash balance foreign ps, covariates(mpg weight) nograph xlsx("`xlf'")
    log close r1128a_cap
    capture erase "`xlf'"
    local n 0
    tempname fh
    file open `fh' using "`capf'", read text
    file read `fh' line
    while r(eof) == 0 {
        if regexm(strtrim(`"`line'"'), "saved$") local ++n
        file read `fh' line
    }
    file close `fh'
    capture erase "`capf'"
    display "saved-lines: `n'"
    assert `n' == 0
}
local rc = _rc
capture log close r1128a_cap
local ++tests
if `rc' local ++fail
else local ++pass
_r1128a_rec "A3: no per-cell file saved lines" `rc'

graph drop _all
display "RESULT: test_review_20261128_a tests=`tests' pass=`pass' fail=`fail' skip=`skip'"
if `fail' display as error "Failed:$R1128A_FAILED"
global R1128A_FAILED
_psdash_qa_cleanup
log close
if `fail' {
    exit 1
}
