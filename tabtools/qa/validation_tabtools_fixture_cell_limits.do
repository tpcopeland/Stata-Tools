*! validation_tabtools_fixture_cell_limits.do -- option boundaries for tabcell and ratetab
*! Author: Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
set varabbrev off
capture log close _all
log using "validation_tabtools_fixture_cell_limits.log", text replace name(_cell_limits)
if substr("`c(pwd)'", -3, .) != "/qa" {
    log close _cell_limits
    exit 198
}
local pkg_dir = substr("`c(pwd)'", 1, strlen("`c(pwd)'") - 3)
adopath ++ "`pkg_dir'"
quietly do _qa_fx_a6.do
quietly do _qa_fx_a7.do
quietly do _qa_metamorphic.do
local tests 0
local pass 0
local fail 0

**# Matrix edge columns, positive scale and display precision
local ++tests
capture noisily {
    * expect: EXACT
    qa_fx_a6_estmat, clear seed(37) perturb(boundary_values)
    assert r(perturb_n_boundary_values) == 1
    tempname estimates
    mkmat b p se ll ul, matrix(`estimates')
    * Remove default b/ll/ul names so an ignored cols() cannot pass.
    matrix colnames `estimates' = point p se lower upper
    * expect: REFUSED
    qa_option_domain, command(tabcell est, matrix(`estimates' 3) cols(@v@ 4 5)) ///
        inside(1) outside(0 6)
    assert strtrim("`r(cells)'") == "1:inside:0 0:outside:125 6:outside:198"
    * expect: REFUSED
    qa_option_domain, command(tabcell est, matrix(`estimates' 1) cols(1 4 5) scale(@v@)) ///
        inside(.000001) outside(0 -1 .) check(assert abs(r(estimate) - .0000005) < 1e-14)
    assert r(n_cells) == 4 & r(n_violations) == 0
    * expect: REFUSED
    qa_option_domain, command(tabcell est, matrix(`estimates' 3) cols(1 4 5) digits(@v@)) ///
        range(0 10) integer inside(9) outside(1.5)
    assert r(n_cells) == 6 & r(n_violations) == 0

    * The null coefficient has SE 1. Half the 97.5th normal percentile = .979981992270027.
    tabcell est, matrix(`estimates' 3) cols(1 4 5) scale(.5) digits(10)
    assert r(estimate) == 0 & r(scale) == .5
    assert abs(r(lb) + .979981992270027) < 1e-12 & abs(r(ub) - .979981992270027) < 1e-12
    assert "`r(cell)'" == "0.0000000000 (-0.9799819923, 0.9799819923)"
    tabcell iqr, median(b) q1(ll) q3(ul) digits(9) generate(iqr)
    assert r(N) == 3 & r(N_missing) == 0
    assert iqr[3] == "0.000000000 (-1.959963985, 1.959963985)"
    tabcell est, matrix(`estimates' 1) cols(1 4 5) scale(4) digits(0)
    assert r(estimate) == 2 & "`r(cell)'" == "2 (0, 4)"
}
if _rc {
    local ++fail
    display as error "FAIL: tabcell matrix, scale and digits"
}
else local ++pass

**# P-value endpoints and the longest legal local name
local ++tests
capture noisily {
    * expect: EXACT
    qa_fx_a6_estmat, clear seed(37) perturb(boundary_values)
    assert r(perturb_n_boundary_values) == 1 & p[3] == 1
    * expect: REFUSED
    qa_option_domain, command(tabcell p, p(@v@)) range(0 1)
    assert r(n_cells) == 4 & r(n_violations) == 0
    local longest abcdefghijklmnopqrstuvwxyz12345
    * expect: REFUSED
    qa_option_domain, command(tabcell p, p(1) local(@v@)) ///
        inside(`longest') outside(`longest'6)
    assert r(n_cells) == 2 & strpos("`r(cells)'", "`longest'6:outside:198")
    tabcell p, p(`=p[3]') local(`longest')
    assert "`r(cell)'" == "1.00" & "``longest''" == "1.00"
    capture noisily tabcell p, p(0) local(`longest'6)
    local rc = _rc
    assert `rc' == 198 & "``longest''" == "1.00"
    tabcell p, p(0) local(`longest')
    assert "`r(cell)'" == "<0.001" & "``longest''" == "<0.001"
}
if _rc {
    local ++fail
    display as error "FAIL: tabcell p and local"
}
else local ++pass

**# The leap day has zero events. Its neighbours each have one.
local ++tests
capture noisily {
    * expect: EXACT
    qa_fx_a7_labelled, clear seed(37) perturb(boundary_values)
    assert r(perturb_n_boundary_values) == 3
    keep if inrange(date, td(28feb2020), td(01mar2020))
    assert _N == 3 & y == (date != td(29feb2020))
    generate byte days = date - td(27feb2020)
    * expect: REFUSED
    qa_option_domain, command(tabcell rate, e(@v@) pt(2) per(1)) ///
        inside(0 1) outside(-1 .5)
    assert strtrim("`r(cells)'") == "0:inside:0 1:inside:0 -1:outside:198 .5:outside:459"
    * expect: REFUSED
    qa_option_domain, command(tabcell rate, e(0) pt(2) per(@v@)) ///
        inside(.000001) outside(0 -1 .)
    assert r(n_cells) == 4 & r(n_violations) == 0
    * expect: REFUSED
    qa_option_domain, command(tabcell rate, e(0) pt(2) per(1) level(@v@)) ///
        range(10 99.99) eps(.000001)
    assert r(n_cells) == 4 & r(n_violations) == 0
    * expect: REFUSED
    qa_option_domain, command(tabcell n, n(1) mincell(@v@)) ///
        inside(0 1 2) outside(-1 .5)
    assert r(n_cells) == 5 & r(n_violations) == 0

    tabcell rate, e(`=y[2]') pt(`=days[2]') per(.5) level(10) digits(9)
    assert r(rate) == 0 & r(lb) == 0 & r(level) == 10 & r(per) == .5
    * Solving Pr(D=0) = .45 gives the upper limit -ln(.45) times .5/2.
    assert abs(r(ub) + ln(.45)/4) < 1e-12
    assert "`r(cell)'" == "0.000000000 (0.000000000, 0.199626924)"
    tabcell enp, e(y) n(days) mincell(0) generate(visible)
    assert visible[1] == "1/1 (100.0)" & visible[2] == "0/2 (0.0)" & visible[3] == "1/3 (33.3)"
    tabcell enp, e(y) n(days) mincell(2) generate(masked)
    assert r(N) == 3 & r(N_missing) == 0
    assert masked[1] == "<2" & masked[2] == "0/2 (0.0)" & masked[3] == "<2/3"
}
if _rc {
    local ++fail
    display as error "FAIL: tabcell events, per, level and mincell"
}
else local ++pass

**# One zero-event day and two adjacent days with a combined four days at risk
local ++tests
tempname table rates
capture noisily {
    * expect: EXACT
    qa_fx_a7_labelled, clear seed(37) perturb(boundary_values)
    assert r(perturb_n_boundary_values) == 3
    keep if inrange(date, td(28feb2020), td(01mar2020))
    generate byte days = date - td(27feb2020)
    generate byte leap = date == td(29feb2020)
    assert _N == 3 & days == id & y == 1 - leap
    * expect: REFUSED
    qa_option_domain, command(ratetab leap, events(y) exposure(days) per(@v@)) ///
        inside(.000001) outside(0 -1 .)
    assert r(n_cells) == 4 & r(n_violations) == 0
    * expect: REFUSED
    qa_option_domain, command(ratetab leap, events(y) exposure(days) pyscale(@v@)) ///
        inside(.000001) outside(0 -1 .)
    assert r(n_cells) == 4 & r(n_violations) == 0
    * expect: REFUSED
    qa_option_domain, command(ratetab leap, events(y) exposure(days) level(@v@)) ///
        range(10 99.99) eps(.000001)
    assert r(n_cells) == 4 & r(n_violations) == 0
    * expect: REFUSED
    qa_option_domain, command(ratetab leap, events(y) exposure(days) pydigits(@v@)) ///
        range(0 10) integer outside(1.5)
    assert r(n_cells) == 5 & r(n_violations) == 0

    ratetab leap, events(y) exposure(days) pyscale(.8) per(.5) ///
        level(99.99) pydigits(10) digits(5) frame(`table')
    matrix `rates' = r(estimates)
    * For level = 99.99 the upper tail probability is .00005.
    assert r(N) == 3 & r(N_zero) == 1 & r(per) == .5 & abs(r(level) - 99.99) < 1e-12
    assert rowsof(`rates') == 2 & colsof(`rates') == 8
    assert `rates'[1,4] == 2 & `rates'[1,5] == 5 & abs(`rates'[1,6] - .2) < 1e-12
    assert `rates'[2,4] == 0 & `rates'[2,5] == 2.5 & `rates'[2,6] == 0
    assert `rates'[2,7] == 0 & abs(`rates'[2,8] + ln(.00005)/5) < 1e-12
    frame `table': assert c2[5] == "2" & c3[5] == "5.0000000000"
    frame `table': assert c2[6] == "0" & c3[6] == "2.5000000000"
    frame `table': assert c4[6] == "0.00000 (0.00000, 1.98070)"
}
if _rc {
    local ++fail
    display as error "FAIL: ratetab per, pyscale, level and pydigits"
}
else local ++pass
capture frame drop `table'

**# Summary
display "RESULT: validation_tabtools_fixture_cell_limits tests=`tests' pass=`pass' fail=`fail'"
log close _cell_limits
if `fail' exit 1
