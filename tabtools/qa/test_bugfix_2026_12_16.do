* test_bugfix_2026_12_16.do - fixes from the cross-package audit of 2026-12-16
*
* Each block fails on 1.2.4.
*   1. tabtools fitcount refused every mixed, xtmixed and menl fit (r(459)):
*      their variance components have one name in e(b) and another in the
*      collection, and counted as unmapped coefficients.
*   2. The mean equation of those fits keeps the full identity check.
*   3. Level labels of a fractional float variable printed the double
*      expansion (.1000000014901161) in ratetab, stratetab, survtab, crosstab
*      and desctab. Close codes must stay distinct; stored values and value
*      labels are unchanged. stratetab printed the expansion of double codes
*      too (.1000000000000000056), where the other commands print .1.
*   4. tabcell est, matrix() stopped with r(3202) instead of r(111) when the
*      one row or one column of the matrix did not match.
*   5. ratetab saving() refused legal file names holding & ; | < > or '.
*   6. hrcomptab without a rate frame lost the caller's r().

version 17.0
clear all
set more off
set varabbrev off
capture log close _all
log using "test_bugfix_2026_12_16.log", replace text name(_bf1216)

local test_count = 0
local pass_count = 0
local fail_count = 0

local pkg_dir = regexr("`c(pwd)'", "/qa$", "")
adopath ++ "`pkg_dir'"
tempfile stub
local od "`stub'_d"
mkdir "`od'"

**# Helpers
* r(n): rows of CSV `file' whose first column, trimmed, is `text'.
* r(long): lines holding a decimal of ten or more digits.
capture program drop _bf_csv
program define _bf_csv, rclass
    version 17.0
    args file text
    mata: _bf_l = cat(st_local("file"))
    mata: st_local("n", strofreal(sum(strtrim(ustrregexra(_bf_l, "[,].*$", "")) :== st_local("text"))))
    mata: st_local("long", strofreal(sum(ustrregexm(_bf_l, "[.][0-9]{10,}"))))
    mata: mata drop _bf_l
    return scalar n = `n'
    return scalar long = `long'
end

* Collect one fit, count on it, and compare with counts made from the design.
capture program drop _bf_fit
program define _bf_fit
    version 17.0
    display as text `"  fit: `0'"'
    collect clear
    quietly collect: `0'
    tabtools fitcount, events(hi) exposure(pt) people(cl)
    * every row of the fixture is complete, so the sample is the dataset
    assert r(N) == 296
    assert r(events) == scalar(BF_EV)
    assert r(people) == 12
    assert !missing(r(exposure), scalar(BF_PT))
    assert reldif(r(exposure), scalar(BF_PT)) < 1e-12
end

* 296 rows in 12 clusters; hi and pt are sums over every row.
capture program drop _bf_mixdata
program define _bf_mixdata
    version 17.0
    sysuse auto, clear
    set seed 7
    expand 4
    generate int cl = mod(_n, 12)
    bysort cl (make): generate int t = _n
    generate byte hi = price > 6000
    generate double pt = 1 + mod(_n, 5)
    generate double yy = mpg + rnormal()*3 + cl/4
    generate byte g3 = 1 + mod(_n, 3)
    assert _N == 296
    mata: st_numscalar("BF_EV", sum(st_data(., "price") :> 6000))
    mata: st_numscalar("BF_PT", sum(st_data(., "pt")))
end

**# 1 fitcount accepts linear and nonlinear mixed fits
local ++test_count
capture noisily {
    quietly _bf_mixdata
    _bf_fit mixed yy weight || cl:
    _bf_fit mixed yy weight || cl:, stddev
    _bf_fit mixed yy weight || cl: weight, cov(unstructured) reml
    _bf_fit mixed yy weight
    _bf_fit mixed yy i.foreign##c.weight || cl:, residuals(independent, by(foreign))
    _bf_fit mixed yy weight || cl:, residuals(ar 1, t(t))
    _bf_fit xtmixed yy weight || cl:
    _bf_fit menl yy = {b0} + {b1}*weight + {U[cl]}
}
if _rc == 0 {
    display as result "  PASS: 1 fitcount counts events, people and exposure of mixed, xtmixed and menl"
    local ++pass_count
}
else {
    display as error "  FAIL: 1 fitcount on mixed-type fits (rc=`=_rc')"
    local ++fail_count
}

**# 1b the stored counts reach regtab
local ++test_count
capture noisily {
    quietly _bf_mixdata
    collect clear
    quietly collect: mixed yy weight i.foreign || cl:
    tabtools fitcount, events(hi) people(cl) exposure(pt)
    regtab, stats(events people exposure) csv("`od'/mix.csv")
    local ev = strtrim(string(scalar(BF_EV), "%20.0f"))
    local px = strtrim(string(scalar(BF_PT), "%20.0f"))
    mata: _bf_l = cat("`od'/mix.csv")
    foreach pair in "Events|`ev'" "People|12" "Person-time|`px'" {
        gettoken lab val : pair, parse("|")
        local val = substr("`val'", 2, .)
        mata: st_local("k", strofreal(sum(ustrregexm(_bf_l, "^[ ]*`lab',`val'(,|$)"))))
        assert `k' == 1
    }
    mata: mata drop _bf_l
}
if _rc == 0 {
    display as result "  PASS: 1b regtab prints the counts of a mixed fit"
    local ++pass_count
}
else {
    display as error "  FAIL: 1b regtab counts of a mixed fit (rc=`=_rc')"
    local ++fail_count
}

**# 2 the mean equation is still checked: other estimates, other columns
local ++test_count
capture noisily {
    quietly _bf_mixdata
    collect clear
    quietly collect: mixed yy weight i.g3 || cl:
    tabtools fitcount, events(hi)
    * same command line and N, fixed effects moved
    quietly replace yy = yy + 1
    quietly mixed yy weight i.g3 || cl:
    capture tabtools fitcount, events(hi)
    assert _rc == 459
    * same command line and N, one fixed-effect column gone
    quietly replace yy = yy - 1
    quietly mixed yy weight i.g3 || cl:
    tabtools fitcount, events(hi)
    quietly replace g3 = 1 if g3 == 3
    quietly mixed yy weight i.g3 || cl:
    capture tabtools fitcount, events(hi)
    assert _rc == 459
}
if _rc == 0 {
    display as result "  PASS: 2 a mixed fit with other fixed effects is refused"
    local ++pass_count
}
else {
    display as error "  FAIL: 2 mean-equation check of mixed fits (rc=`=_rc')"
    local ++fail_count
}

**# 3a ratetab: float levels as typed, close codes apart, values exact
local ++test_count
capture noisily {
    clear
    set obs 40
    generate int e = mod(_n, 3)
    generate double pt = 10 + mod(_n, 7)
    generate float dose = cond(_n <= 10, .1, cond(_n <= 20, .7, cond(_n <= 30, 1/3, 1/3 + 3e-8)))
    generate double dd = 1 + ceil(_n/10)*1e-13
    generate float lab = cond(_n <= 20, 1, 2.5)
    label define BFL 1 "One"
    label values lab BFL
    format dose %4.2f
    quietly levelsof dose, hex
    assert r(r) == 4
    ratetab dose dd lab, events(e) exposure(pt) csv("`od'/rt.csv") saving("`od'/rt", replace)
    foreach t in .1 .7 .33333334 .33333337 One 2.5 {
        _bf_csv "`od'/rt.csv" "`t'"
        assert r(n) == 1
    }
    * the long decimals left are the four close double codes
    assert r(long) == 4
    use "`od'/rt.dta", clear
    quietly count if groupvar == "dose" & dose == float(.1) & level_label == ".1"
    assert r(N) == 1
    quietly count if groupvar == "dose" & dose == float(.7) & level_label == ".7"
    assert r(N) == 1
    bysort groupvar level_label: assert _N == 1
}
if _rc == 0 {
    display as result "  PASS: 3a ratetab float labels"
    local ++pass_count
}
else {
    display as error "  FAIL: 3a ratetab float labels (rc=`=_rc')"
    local ++fail_count
}

**# 3b stratetab
local ++test_count
capture noisily {
    clear
    set obs 4
    generate float cat = cond(_n == 1, .1, cond(_n == 2, .2, cond(_n == 3, 1/3, 1/3 + 3e-8)))
    generate double _D = 5*_n
    generate double _Y = 1000*_n
    generate double _Rate = _D/_Y
    generate double _Lower = _Rate*.8
    generate double _Upper = _Rate*1.2
    label variable _Lower "Lower 95% confidence limit"
    label variable _Upper "Upper 95% confidence limit"
    quietly save "`od'/st.dta"
    stratetab, using("`od'/st") outcomes(1) csv("`od'/st.csv")
    foreach t in .1 .2 .33333334 .33333337 {
        _bf_csv "`od'/st.csv" "`t'"
        assert r(n) == 1
    }
    assert r(long) == 0
    * a value label on the integer code keeps its place beside a fraction
    use "`od'/st.dta", clear
    quietly replace cat = 1 in 2
    label define BFS 1 "One"
    label values cat BFS
    quietly save "`od'/st2.dta"
    stratetab, using("`od'/st2") outcomes(1) csv("`od'/st2.csv")
    foreach t in .1 One {
        _bf_csv "`od'/st2.csv" "`t'"
        assert r(n) == 1
    }
}
if _rc == 0 {
    display as result "  PASS: 3b stratetab float labels"
    local ++pass_count
}
else {
    display as error "  FAIL: 3b stratetab float labels (rc=`=_rc')"
    local ++fail_count
}

**# 3b2 stratetab: double codes print as in the other commands, and stay apart
local ++test_count
capture noisily {
    clear
    set obs 6
    generate double cat = -.3 in 1
    quietly replace cat = .1 in 2
    quietly replace cat = .1 + 2^-56 in 3
    quietly replace cat = .7 in 4
    quietly replace cat = 1 in 5
    quietly replace cat = 1 + 2^-52 in 6
    generate double _D = 5*_n
    generate double _Y = 1000
    generate double _Rate = _D/_Y
    generate double _Lower = _Rate*.8
    generate double _Upper = _Rate*1.2
    label variable _Lower "Lower 95% confidence limit"
    label variable _Upper "Upper 95% confidence limit"
    assert cat[2] != cat[3] & cat[5] != cat[6]
    quietly save "`od'/sd.dta"
    stratetab, using("`od'/sd") outcomes(1) csv("`od'/sd.csv") frame(_bf_sd, replace)
    foreach t in -.3 .1 .7 1 {
        _bf_csv "`od'/sd.csv" "`t'"
        assert r(n) == 1
    }
    * every printed code reads back as the stored double, in file order
    forvalues i = 1/6 {
        local want = `i' + 4
        frame _bf_sd: mata: st_local("got", strtrim(st_sdata(`want', "c1")))
        assert real("`got'") == cat[`i']
    }
    * a double .1 in one exposure file is the category .1 of a float file
    keep in 1/4
    drop in 3
    quietly save "`od'/rd1.dta"
    generate float fcat = cat
    drop cat
    rename fcat cat
    order cat
    quietly replace _Rate = 2*_Rate
    quietly replace _Lower = 2*_Lower
    quietly replace _Upper = 2*_Upper
    quietly replace _D = 2*_D
    quietly save "`od'/rd2.dta"
    stratetab, using("`od'/rd1" "`od'/rd2") outcomes(1) rateratio
    matrix _bf_rr = r(ratios)
    assert rowsof(_bf_rr) == 3
    forvalues i = 1/3 {
        assert !missing(_bf_rr[`i', 1]) & reldif(_bf_rr[`i', 1], 2) < 1e-12
    }
}
if _rc == 0 {
    display as result "  PASS: 3b2 stratetab double labels"
    local ++pass_count
}
else {
    display as error "  FAIL: 3b2 stratetab double labels (rc=`=_rc')"
    local ++fail_count
}
capture frame drop _bf_sd

**# 3c survtab: the label is short, r(group_#_value) keeps the exact text
local ++test_count
capture noisily {
    clear
    set obs 60
    generate double tm = 1 + mod(_n*7, 20)
    generate byte d = mod(_n, 3) > 0
    generate float dose = cond(mod(_n, 2), .1, .7)
    quietly stset tm, failure(d)
    survtab, times(5 10) by(dose)
    assert "`r(group_1_label)'" == ".1" & "`r(group_2_label)'" == ".7"
    assert "`r(group_1_value)'" == string(float(.1), "%18.0g")
}
if _rc == 0 {
    display as result "  PASS: 3c survtab float labels"
    local ++pass_count
}
else {
    display as error "  FAIL: 3c survtab float labels (rc=`=_rc')"
    local ++fail_count
}

**# 3d crosstab, with and without value labels, rows and columns
local ++test_count
capture noisily {
    clear
    set obs 60
    generate float r = cond(_n <= 30, .1, .7)
    generate float c = cond(mod(_n, 2), .3, 1.9)
    foreach o in "" label {
        crosstab r c, `o' csv("`od'/ct.csv")
        foreach t in .1 .7 {
            _bf_csv "`od'/ct.csv" "`t'"
            assert r(n) == 1
        }
        assert r(long) == 0
        mata: st_local("k", strofreal(sum(ustrregexm(cat("`od'/ct.csv"), ",[.]3,1[.]9,"))))
        assert `k' == 1
    }
}
if _rc == 0 {
    display as result "  PASS: 3d crosstab float labels"
    local ++pass_count
}
else {
    display as error "  FAIL: 3d crosstab float labels (rc=`=_rc')"
    local ++fail_count
}

**# 3e desctab and table1_tc categorical rows
local ++test_count
capture noisily {
    clear
    set obs 60
    generate byte g = mod(_n, 2)
    generate float dose = cond(_n <= 20, .1, cond(_n <= 40, .7, 2.5))
    foreach cmd in desctab table1_tc {
        `cmd', by(g) vars(dose cat) csv("`od'/dt.csv")
        foreach t in .1 .7 2.5 {
            _bf_csv "`od'/dt.csv" "`t'"
            assert r(n) == 1
        }
        assert r(long) == 0
    }
}
if _rc == 0 {
    display as result "  PASS: 3e desctab and table1_tc float labels"
    local ++pass_count
}
else {
    display as error "  FAIL: 3e desctab and table1_tc float labels (rc=`=_rc')"
    local ++fail_count
}

**# 4 tabcell est, matrix(): an unmatched name is r(111) for one row or column
local ++test_count
capture noisily {
    matrix BF_A = (1.5, 1, 2)
    matrix rownames BF_A = x
    matrix colnames BF_A = b ll ul
    foreach row in X q:x {
        capture tabcell est, matrix(BF_A `row')
        assert _rc == 111
    }
    matrix BF_B = (1 \ 2)
    matrix rownames BF_B = x y
    matrix colnames BF_B = z
    capture tabcell est, matrix(BF_B x)
    assert _rc == 111
    * the matching name still reads the one row
    tabcell est, matrix(BF_A x) digits(1)
    assert "`r(cell)'" == "1.5 (1.0, 2.0)"
    matrix drop BF_A BF_B
}
if _rc == 0 {
    display as result "  PASS: 4 tabcell matrix() lookups on one row or column"
    local ++pass_count
}
else {
    display as error "  FAIL: 4 tabcell matrix() lookups (rc=`=_rc')"
    local ++fail_count
}

**# 5 saving(): only what Stata would expand is refused
local ++test_count
capture noisily {
    clear
    set obs 30
    generate int e = mod(_n, 3)
    generate double pt = 10
    generate byte g = ceil(_n/10)
    mkdir "`od'/R&D"
    foreach nm in "R&D/rates" "x;y" "o'brien" "p|q" "l<m>" "two words" {
        ratetab g, events(e) exposure(pt) saving("`od'/`nm'")
        assert `"`r(saving)'"' == `"`od'/`nm'"'
        preserve
        use `"`od'/`nm'.dta"', clear
        assert _N == 3
        assert !missing(persontime)
        assert reldif(persontime, 100) < 1e-12
        restore
    }
    * a literal macro reference in the name: refused, nothing written
    global BF_NAME redirected
    local before : dir "`od'" files "*.dta"
    capture ratetab g, events(e) exposure(pt) saving("`od'/a\$BF_NAME")
    assert _rc == 198
    capture ratetab g, events(e) exposure(pt) saving("`od'/a\`od'")
    assert _rc == 198
    macro drop BF_NAME
    local after : dir "`od'" files "*.dta"
    assert `: list before === after'
}
if _rc == 0 {
    display as result "  PASS: 5 saving() accepts every name Stata can save"
    local ++pass_count
}
else {
    display as error "  FAIL: 5 saving() file names (rc=`=_rc')"
    local ++fail_count
}

**# 6 hrcomptab keeps the caller's r() on a call comptab never receives
local ++test_count
capture noisily {
    sysuse auto, clear
    foreach args in ", digits(99)" "" "nosuchframe, digits(99)" "nosuchframe, badopt" {
        quietly summarize mpg
        local want = r(mean)
        local sdwant = r(sd)
        capture hrcomptab `args'
        assert _rc != 0
        assert !missing(r(mean), `want', r(sd), `sdwant')
        assert r(N) == 74 & reldif(r(mean), `want') < 1e-12 & reldif(r(sd), `sdwant') < 1e-12
    }
}
if _rc == 0 {
    display as result "  PASS: 6 hrcomptab early errors keep r()"
    local ++pass_count
}
else {
    display as error "  FAIL: 6 hrcomptab early errors keep r() (rc=`=_rc')"
    local ++fail_count
}

* Remove the work files, all of them made above
foreach sub in "`od'/R&D" "`od'" {
    local fs : dir `"`sub'"' files "*", respectcase
    foreach f of local fs {
        capture erase `"`sub'/`f'"'
    }
    capture rmdir `"`sub'"'
}
capture scalar drop BF_EV BF_PT
adopath - "`pkg_dir'"
display "RESULT: test_bugfix_2026_12_16 tests=`test_count' pass=`pass_count' fail=`fail_count'"
log close _bf1216
if `fail_count' > 0 exit 1
