* test_review_support.do -- Regression checks for psdash support and overlap
* Author: Timothy P Copeland, Karolinska Institutet
* Usage: cd psdash/qa && stata-mp -b do test_review_support.do
version 16.0
capture log close _all
log using test_review_support.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
discard
quietly do "`qa_dir'/_qa_state.do"
quietly do "`qa_dir'/_qa_hostile.do"
local tests = 0
local fail = 0

capture program drop _review_sup_fixture
program define _review_sup_fixture
    version 16.0
    clear
    set obs 12
    generate byte treat = mod(_n, 2)
    generate double ps = cond(_n == 1, 1/6, cond(treat, .4, .6))
    generate byte arm = mod(_n, 3)
    generate double p0 = cond(_n == 1, 1/6, .25)
    generate double p1 = .25
    generate double p2 = 1 - p0 - p1
end

**# A reserved output name must never reach drop _all, even with replace.
foreach mode in binary multi {
    capture noisily {
        _review_sup_fixture
        local args "treat ps,"
        if "`mode'" == "multi" local args "arm, psvars(p0 p1 p2)"
        qa_state_snapshot, tag(all_`mode')
        capture noisily psdash support `args' nograph generate(_all) replace
        local rc = _rc
        qa_state_compare, tag(all_`mode')
        assert `rc' == 198
    }
    local rc = _rc
    local ++tests
    if `rc' {
        display as error "FAIL: generate(_all) `mode' (rc=`rc')"
        local ++fail
    }
}

**# Stata removes output variables that share a live tempvar prefix.
foreach mode in binary multi {
    capture noisily {
        _review_sup_fixture
        local args "treat ps,"
        if "`mode'" == "multi" local args "arm, psvars(p0 p1 p2)"
        qa_state_snapshot, tag(name_`mode')
        capture noisily psdash support `args' nograph generate(__000001_user) replace
        local rc = _rc
        qa_state_compare, tag(name_`mode')
        assert `rc' == 198
    }
    local rc = _rc
    local ++tests
    if `rc' {
        display as error "FAIL: tempvar output `mode' (rc=`rc')"
        local ++fail
    }
}

**# A caller's column is not an auto-generated teffects score.
foreach cmd in overlap support {
    capture noisily {
        _review_sup_fixture
        forvalues i = 0/12 {
            local code : display %06.0f `i'
            quietly generate double __`code'_user = _n + `i'
        }
        qa_state_snapshot, tag(owned_`cmd')
        capture noisily psdash `cmd' treat ps, nograph
        local rc = _rc
        qa_state_compare, tag(owned_`cmd')
        assert `rc' == 110
    }
    local rc = _rc
    local ++tests
    if `rc' {
        display as error "FAIL: user columns `cmd' (rc=`rc')"
        local ++fail
    }
}

**# Crump et al. (2009), p. 193. The sole extreme score cannot be in
* any nonempty grid interval. For the other eleven, e*(1-e) is .24 or
* .25, so the first crossing is ceil(1000*(1-sqrt(1-2*e*(1-e)))/2).
foreach tail in 1e-16 1e-25 1e-308 {
    capture noisily {
        _review_sup_fixture
        if `tail' == 1e-25 quietly replace ps = .5
        quietly replace ps = `tail' in 1
        local v = cond(`tail' == 1e-25, .25, .24)
        local alpha = ceil(1000*(1-sqrt(1-2*`v'))/2)/1000
        psdash support treat ps, crump nograph generate(kept)
        display "Grid crossing = " r(crump_alpha) ", expected `alpha'"
        assert r(crump_alpha) == `alpha'
        assert r(n_trimmed) == 1 & r(N_remaining) == 11
        assert kept == (_n > 1)
    }
    local rc = _rc
    local ++tests
    if `rc' {
        display as error "FAIL: Crump tail `tail' (rc=`rc')"
        local ++fail
    }
}

**# A positive score whose reciprocal overflows is not a boundary case.
* Refuse the comparison before committing generate(), instead of silently
* dropping the observation with the most extreme weight.
foreach est in ate atc {
    capture noisily {
        _review_sup_fixture
        quietly replace ps = 1e-308 in 1
        generate double kept = _n + 10
        capture noisily psdash support treat ps, threshold(.1) compare ///
            estimand(`est') generate(kept) replace nograph
        local rc = _rc
        assert kept == _n + 10
        assert `rc' == 459
    }
    local rc = _rc
    local ++tests
    if `rc' {
        display as error "FAIL: compare weight overflow `est' (rc=`rc')"
        local ++fail
    }
}

**# A literal storing 1/6 is an inclusive endpoint and must survive the
* option parser. Use bit equality here to catch even a one-ULP shift.
foreach mode in binary multi {
    capture noisily {
        _review_sup_fixture
        local args "treat ps,"
        if "`mode'" == "multi" local args "arm, psvars(p0 p1 p2)"
        quietly psdash support `args' threshold(.16666666666666666) ///
            nograph generate(kept)
        display "Trim cutoff = " %21x r(trim_lower) ", expected " %21x ps[1]
        assert r(trim_lower) == ps[1]
        assert r(n_trimmed) == 0 & r(N_remaining) == 12
        assert kept == 1
    }
    local rc = _rc
    local ++tests
    if `rc' {
        display as error "FAIL: threshold endpoint `mode' (rc=`rc')"
        local ++fail
    }
}

**# Within each group, 15 ordered values give ranks 2 and 14 around
* 10%, and the two extrema when a tail contains less than one unit.
* The tiny positive request still defines a valid quantile pair even
* when 100 - qtrim rounds to 100 in double precision.
foreach q in 10.000000000000002 1e-18 {
    capture noisily {
        clear
        set obs 30
        generate byte treat = mod(_n, 2)
        generate double ps = ceil(_n / 2) / 16
        quietly psdash support treat ps, qtrim(`q') nograph generate(kept)
        local rank = cond(`q' < 1, 1, 2)
        display "Quantile request = " %21x r(qtrim) ", expected " %21x `q'
        assert r(qtrim) == `q'
        assert r(lower_bound) == `rank'/16 & r(upper_bound) == 1 - `rank'/16
        assert kept == inrange(ps, `rank'/16, 1 - `rank'/16)
    }
    local rc = _rc
    local ++tests
    if `rc' {
        display as error "FAIL: exact qtrim request `q' (rc=`rc')"
        local ++fail
    }
}

**# The upper bound must also include 1 - threshold exactly.
capture noisily {
    _review_sup_fixture
    quietly replace ps = 1 - 1/6 in 1
    quietly psdash support treat ps, threshold(.16666666666666666) ///
        nograph generate(kept)
    assert r(trim_upper) == ps[1]
    assert kept[1] == 1
}
local rc = _rc
local ++tests
if `rc' {
    display as error "FAIL: exact upper trim endpoint (rc=`rc')"
    local ++fail
}

**# The floor determines both the violation count and the untrimmed marker.
foreach cmd in overlap support {
    capture noisily {
        _review_sup_fixture
        local gen ""
        if "`cmd'" == "support" local gen "generate(kept)"
        quietly psdash `cmd' arm, psvars(p0 p1 p2) ///
            gpsfloor(.16666666666666666) nograph `gen'
        display "GPS floor = " %21x r(gps_floor) ", expected " %21x p0[1]
        assert r(gps_floor) == p0[1]
        assert r(n_gps_violate) == 0 & r(n_warnings) == 0
        if "`cmd'" == "support" assert kept == 1
    }
    local rc = _rc
    local ++tests
    if `rc' {
        display as error "FAIL: gpsfloor endpoint `cmd' (rc=`rc')"
        local ++fail
    }
}

**# Values must be exact for means as well as ranges, in both modes.
foreach mode in binary multi {
    capture noisily {
        _review_sup_fixture
        quietly replace ps = 1/7 if treat
        quietly replace p0 = 1/7 if arm == 0
        quietly replace p2 = 1 - p0 - p1
        if "`mode'" == "binary" {
            quietly psdash overlap treat ps, nograph
            assert r(mean_ps_treated) == ps[1]
        }
        else {
            quietly psdash overlap arm, psvars(p0 p1 p2) nograph
            assert r(mean_ps_group_0) == p0[3]
        }
    }
    local rc = _rc
    local ++tests
    if `rc' {
        display as error "FAIL: exact PS mean `mode' (rc=`rc')"
        local ++fail
    }
}

**# Rounding adjacent, disjoint ranges together must not hide a warning.
capture noisily {
    _review_sup_fixture
    quietly replace ps = cond(treat, .3+2^(-54), .3)
    quietly psdash support treat ps, nograph
    assert !missing(r(upper_bound), r(lower_bound))
    assert r(upper_bound) < r(lower_bound) & r(n_outside) == 12
    assert strpos("`r(warnings)'", "no common support region") > 0
}
local rc = _rc
local ++tests
if `rc' {
    display as error "FAIL: adjacent disjoint ranges (rc=`rc')"
    local ++fail
}

**# A reported minimum must recover its defining observation exactly.
foreach cmd in overlap support {
    capture noisily {
        _review_sup_fixture
        qa_hostile_times
        quietly replace p0 = `r(down)' in 1
        quietly replace p2 = 1 - p0 - p1 in 1
        quietly psdash `cmd' arm, psvars(p0 p1 p2) nograph
        display "GPS minimum = " %21x r(min_gps) ", expected " %21x p0[1]
        assert r(min_gps) == p0[1] & r(min_gps_group_0) == p0[1]
    }
    local rc = _rc
    local ++tests
    if `rc' {
        display as error "FAIL: GPS minimum `cmd' (rc=`rc')"
        local ++fail
    }
}

**# The floor sits just above the maximum of the first graph panel.
capture noisily {
    _review_sup_fixture
    quietly replace p0 = .3 if _n > 1
    quietly replace p2 = 1 - p0 - p1
    generate byte in_sample = 1
    quietly _psdash_mgps_graph, treatment(arm) samplevar(in_sample) ///
        psvars(p0 p1 p2) levels(0 1 2) name(review_gps) histogram ///
        gpsfloor(.30000000000000004)
    display "Draw floor above observed max = " r(panel_1_floor_line)
    assert r(panel_1_floor_line) == 0
    assert r(panel_1_min) == p0[1] & r(panel_1_max) == p0[2]
}
local rc = _rc
capture graph drop review_gps
local ++tests
if `rc' {
    display as error "FAIL: graph floor outside the range (rc=`rc')"
    local ++fail
}

local pass = `tests' - `fail'
display "RESULT: test_review_support tests=`tests' pass=`pass' fail=`fail' skip=0"
capture program drop _review_sup_fixture
_psdash_qa_cleanup
log close
if `fail' exit 1
