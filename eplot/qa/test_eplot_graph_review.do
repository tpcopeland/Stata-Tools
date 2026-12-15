*! test_eplot_graph_review.do - Checks for shared eplot graph helpers
*! Timothy P Copeland, Karolinska Institutet

version 16.0
clear all
set graphics off
capture log close _all
log using "test_eplot_graph_review.log", replace text nomsg

local qa_dir "`c(pwd)'"
do "`qa_dir'/_eplot_qa_common.do"
quietly _eplot_qa_bootstrap
which eplot

local test_count 0
local pass_count 0
local fail_count 0
local failed_tests ""

**# Opacity is checked before exporting, even for an unused color
local ++test_count
capture noisily {
    clear
    set varabbrev on
    quietly set obs 1
    generate double b = 2
    generate double lo = 1
    generate double hi = 3
    tempname dest
    frame put b, into(`dest')
    foreach opt in "vcolor(red%125)" "sigcolors insigncolor(navy%101)" ///
        "cicolor(red%110) noci" "mcolor(red%150)" {
        capture noisily eplot b lo hi, `opt' export(`dest', replace) nodraw
        local rc = _rc
        display as text "`opt' returned `rc'"
        assert `rc' == 198
        assert c(varabbrev) == "on"
        frame `dest': assert b == 2 & _N == 1
    }
    eplot b lo hi, mcolor(navy%0) cicolor(red%100) export(`dest', replace) nodraw
    frame `dest': assert estimate == 2 & ll == 1 & ul == 3 & _N == 1
    frame drop `dest'
}
if _rc == 0 local ++pass_count
else {
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

**# Finite values must stay finite when rounding would overflow
local ++test_count
capture noisily {
    clear
    set varabbrev off
    quietly set obs 1
    generate double b = 2.34e306
    generate double lo = 1.23e306
    generate double hi = 3.45e306
    tempname dest
    eplot b lo hi, logscale nonull values export(`dest') nodraw
    assert r(k) == 1
    frame `dest' {
        list estimate ll ul values, noobs
        assert estimate == 2.34e306 & ll == 1.23e306 & ul == 3.45e306
        assert values == "2.34e+306 (1.23e+306, 3.45e+306)"
    }
    frame drop `dest'
}
if _rc == 0 local ++pass_count
else {
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

**# A sign and a three-digit exponent must not reduce the requested precision
local ++test_count
capture noisily {
    clear
    tempname M dest
    matrix `M' = (-2.34e100, -3.45e100, -1.23e100 \ 2.34e100, 1.23e100, 3.45e100)
    eplot, matrix(`M') values dp(2) export(`dest') nodraw
    assert r(k) == 2
    frame `dest' {
        list values, noobs
        assert values[1] == "-2.34e+100 (-3.45e+100, -1.23e+100)"
        assert values[2] == "2.34e+100 (1.23e+100, 3.45e+100)"
    }
    frame drop `dest'
}
if _rc == 0 local ++pass_count
else {
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

**# Stata accepts intensity and opacity in either order
local ++test_count
capture noisily {
    clear
    quietly set obs 1
    generate double b = 2
    generate double lo = 1
    generate double hi = 3
    tempfile svg
    tempname graph
    foreach color in red%50*1.5 red*1.5%50 {
        eplot b lo hi, mcolor(`color') name(`graph', replace)
        graph export "`svg'", name(`graph') as(svg) replace
        assert strpos(fileread("`svg'"), "fill:#AA0000;fill-opacity:0.50") > 0
    }
    graph drop `graph'
}
if _rc == 0 local ++pass_count
else {
    local ++fail_count
    local failed_tests "`failed_tests' `test_count'"
}

capture graph drop _all
_eplot_qa_result test_eplot_graph_review, tests(`test_count') ///
    pass(`pass_count') fail(`fail_count') skip(0)
if `fail_count' display as error "FAILED TESTS:`failed_tests'"
log close
if `fail_count' exit 1
