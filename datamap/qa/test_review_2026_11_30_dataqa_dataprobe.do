*! test_review_2026_11_30_dataqa_dataprobe.do  2026/11/30
*! datamap: fixes from the 2026-11-30 external review (slice D: dataqa,
*! _dataqa_flow, dataprobe)
*! Author: Timothy P Copeland, Karolinska Institutet
*
*   F12   a failed dataqa set ... replace (invalid flow file) leaves the
*         prior run's ledger rows and the flow file untouched
*   F12b  positive control: replace on a valid ledger without a flow file
*         still removes that run's rows and keeps other runs
*   F12c  positive control: replace with a valid flow file clears the run's
*         ledger rows and flow steps and keeps the other run's
*   F12c  also covers a defect found in this cycle: a flow step of a second
*         run in a one-row flow file was r(3203) (Mata 1x1 selectindex)
*   F12d  a flow file that validates but cannot be written (read-only):
*         the call fails and the ledger rows removed are put back
*   F12e  replace of a run with no steps in a one-row flow file of another
*         run returns 0 and leaves that flow file as it was (same 1x1 trap)
*   F13   dataprobe saving(F) violations(F) with one frame name is refused
*         before either frame is created
*   F13b  distinct saving()/violations() frames both exist with their own
*         schemas (profile columns vs check/gate/severity)
*   F13c  saving(f.dta) violations(f.dta) with one file is refused and
*         writes no file
*   F13d  snapshot(F) violations(F) is refused and creates no frame
*   F14   dataqa compare with an absent baseline sets r(compared) = 0 (and
*         r(n_flags) = 0); a present baseline sets r(compared) = 1
*   F14b  compare, strict: an absent baseline is r(2000), no baseline at all
*         is r(198), a present one returns 0 with r(compared) = 1
version 16.0
clear all
set more off
set linesize 255
capture log close _all
log using "test_review_2026_11_30_dataqa_dataprobe.log", replace text name(main)
local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
* restored before the RESULT line so a runner's install sandbox stays in force
local _old_plus : sysdir PLUS
local _old_personal : sysdir PERSONAL
tempfile base
local W "`base'_r1130d"
capture mkdir "`W'"
capture mkdir "`W'/plus"
capture mkdir "`W'/personal"
mata: assert(direxists(st_local("W") + "/plus"))
sysdir set PLUS "`W'/plus"
sysdir set PERSONAL "`W'/personal"
capture ado uninstall datamap
quietly net install datamap, from("`pkg_dir'") replace
discard
macro drop DATAMAP_DQ
global TC 0
global PASS 0
global FAIL 0
capture program drop _ft
program define _ft
    args rc desc
    global TC = $TC + 1
    if `rc' == 0 {
        global PASS = $PASS + 1
        display as result "PASS: `desc'"
    }
    else {
        global FAIL = $FAIL + 1
        display as error "FAIL (rc `rc'): `desc'"
    }
end

local D "`W'/d"
capture mkdir "`D'"
cd "`D'"

**# F12 failed reset keeps the prior run

capture noisily {
    clear
    set obs 10
    generate x = _n
    dataprobe, gatesonly expectn(10) ledger("drift.dta", run(current))
    save drift.flow.dta, replace
    quietly checksum drift.flow.dta
    local flowsum = r(checksum)
    quietly use drift.dta, clear
    quietly count if run == "current"
    local before = r(N)
    assert !missing(`before') & `before' > 0
    quietly count
    local before_all = r(N)
    clear
    set obs 10
    generate x = _n
    capture noisily dataqa set ledger("drift.dta") run(current) replace
    assert _rc != 0
    * the artifact: reopen the ledger and the flow file
    quietly use drift.dta, clear
    quietly count if run == "current"
    assert r(N) == `before'
    quietly count
    assert r(N) == `before_all'
    quietly checksum drift.flow.dta
    assert r(checksum) == `flowsum'
}
_ft `=_rc' "F12 a failed dataqa set replace (invalid flow file) leaves the ledger rows and the flow file as they were"

**# F12b positive control

capture noisily {
    clear
    set obs 10
    generate x = _n
    dataprobe, gatesonly expectn(10) ledger("pc.dta", run(old))
    dataprobe, gatesonly expectn(10) ledger("pc.dta", run(keep))
    quietly use pc.dta, clear
    quietly count if run == "old"
    assert !missing(r(N)) & r(N) > 0
    clear
    set obs 10
    generate x = _n
    dataqa set ledger("pc.dta") run(old) replace
    quietly use pc.dta, clear
    quietly count if run == "old"
    assert r(N) == 0
    quietly count if run == "keep"
    assert !missing(r(N)) & r(N) > 0
}
_ft `=_rc' "F12b replace on a valid ledger still removes that run and keeps the other run"

**# F12c positive control with a valid flow file

capture noisily {
    clear
    set obs 10
    generate x = _n
    dataprobe, gatesonly expectn(10) ledger("fl.dta", run(old))
    dataqa flow step all, ledger("fl.dta") run(old)
    dataprobe, gatesonly expectn(10) ledger("fl.dta", run(keep))
    dataqa flow step all, ledger("fl.dta") run(keep)
    confirm file fl.flow.dta
    quietly use fl.flow.dta, clear
    quietly count if run == "old"
    assert r(N) == 1
    clear
    set obs 10
    generate x = _n
    dataqa set ledger("fl.dta") run(old) replace
    macro drop DATAMAP_DQ
    quietly use fl.dta, clear
    quietly count if run == "old"
    assert r(N) == 0
    quietly count if run == "keep"
    assert !missing(r(N)) & r(N) > 0
    quietly use fl.flow.dta, clear
    quietly count if run == "old"
    assert r(N) == 0
    quietly count if run == "keep"
    assert r(N) == 1
}
_ft `=_rc' "F12c replace with a valid flow file clears the run's ledger rows and flow steps, keeps the other run"

**# F12d restore the ledger when the flow file cannot be written

capture noisily {
    if c(os) == "Unix" {
        clear
        set obs 10
        generate x = _n
        dataprobe, gatesonly expectn(10) ledger("ro.dta", run(current))
        dataqa flow step all, ledger("ro.dta") run(current)
        quietly use ro.dta, clear
        quietly count if run == "current"
        local before = r(N)
        assert !missing(`before') & `before' > 0
        quietly checksum ro.dta
        local lsum = r(checksum)
        shell chmod a-w ro.flow.dta
        * a root session can still write: then the case cannot be staged
        local writable = 0
        tempname fh
        capture file open `fh' using ro.flow.dta, write append
        if !_rc {
            local writable = 1
            file close `fh'
        }
        if !`writable' {
            clear
            set obs 10
            generate x = _n
            capture noisily dataqa set ledger("ro.dta") run(current) replace
            local src = _rc
            macro drop DATAMAP_DQ
            shell chmod u+w ro.flow.dta
            assert `src' != 0
            quietly use ro.dta, clear
            quietly count if run == "current"
            assert r(N) == `before'
            quietly checksum ro.dta
            assert r(checksum) == `lsum'
        }
        else {
            shell chmod u+w ro.flow.dta
            display as text "F12d: the flow file stayed writable under chmod; restore path not staged"
        }
    }
}
_ft `=_rc' "F12d a flow file that cannot be written fails the reset and the ledger is put back"

**# F12e reset against a one-row flow file of another run

capture noisily {
    clear
    set obs 10
    generate x = _n
    dataprobe, gatesonly expectn(10) ledger("one.dta", run(keep))
    dataqa flow step all, ledger("one.dta") run(keep)
    dataprobe, gatesonly expectn(10) ledger("one.dta", run(other))
    quietly checksum one.flow.dta
    local fsum = r(checksum)
    clear
    set obs 10
    generate x = _n
    dataqa set ledger("one.dta") run(other) replace
    macro drop DATAMAP_DQ
    quietly checksum one.flow.dta
    assert r(checksum) == `fsum'
    quietly use one.dta, clear
    quietly count if run == "other"
    assert r(N) == 0
    quietly count if run == "keep"
    assert !missing(r(N)) & r(N) > 0
}
_ft `=_rc' "F12e replace of a run absent from a one-row flow file returns 0 and keeps that file"

**# F13 same frame for saving() and violations()

capture noisily {
    clear
    set obs 10
    generate x = _n
    capture frame drop doubleuse
    capture noisily dataprobe x, inrange(x 1 1) warn saving(doubleuse, replace) violations(doubleuse, replace)
    assert _rc == 198
    capture confirm frame doubleuse
    assert _rc != 0
}
_ft `=_rc' "F13 saving(F) and violations(F) with one frame name is refused and creates no frame"

**# F13b distinct frames

capture noisily {
    clear
    set obs 10
    generate x = _n
    capture frame drop prof13
    capture frame drop viol13
    dataprobe x, inrange(x 1 1) warn saving(prof13, replace) violations(viol13, replace)
    assert r(n_failed) == 1
    frame prof13 {
        confirm variable storage_type missing_pct mean
        capture confirm variable check gate severity
        assert _rc != 0
    }
    frame viol13 {
        confirm variable check gate severity
        capture confirm variable storage_type
        assert _rc != 0
        assert _N >= 1
    }
}
_ft `=_rc' "F13b distinct saving()/violations() frames keep their own schemas"

**# F13c same file for saving() and violations()

capture noisily {
    clear
    set obs 10
    generate x = _n
    capture erase twice13.dta
    capture noisily dataprobe x, inrange(x 1 1) warn saving("twice13.dta", replace) violations("twice13.dta", replace)
    assert _rc == 198
    capture confirm file twice13.dta
    assert _rc != 0
}
_ft `=_rc' "F13c saving(f.dta) and violations(f.dta) with one file is refused and writes no file"

**# F13d same frame for snapshot() and violations()

capture noisily {
    clear
    set obs 10
    generate x = _n
    capture frame drop snap13
    capture noisily dataprobe x, inrange(x 1 1) warn snapshot(snap13, replace) violations(snap13, replace)
    assert _rc == 198
    capture confirm frame snap13
    assert _rc != 0
}
_ft `=_rc' "F13d snapshot(F) and violations(F) with one frame name is refused and creates no frame"

**# F14 compare reports whether a comparison was performed

capture noisily {
    clear
    set obs 10
    generate x = _n
    dataprobe, gatesonly expectn(10) ledger("cmp.dta", run(current))
    dataprobe, gatesonly expectn(10) ledger("cmp.dta", run(base))
    clear
    set obs 10
    generate x = _n
    dataqa compare using cmp.dta, run(current) baseline(absent)
    assert r(n_flags) == 0
    assert !missing(r(compared))
    assert r(compared) == 0
    dataqa compare using cmp.dta, run(current) baseline(base)
    assert !missing(r(compared))
    assert r(compared) == 1
}
_ft `=_rc' "F14 compare sets r(compared) 0 for an absent baseline and 1 when rows were compared"

**# F14b compare, strict

capture noisily {
    clear
    set obs 10
    generate x = _n
    dataprobe, gatesonly expectn(10) ledger("cmps.dta", run(current))
    dataprobe, gatesonly expectn(10) ledger("cmps.dta", run(base))
    capture noisily dataqa compare using cmps.dta, run(current) baseline(absent) strict
    assert _rc == 2000
    macro drop DATAMAP_DQ
    capture noisily dataqa compare using cmps.dta, run(current) strict
    assert _rc == 198
    dataqa compare using cmps.dta, run(current) baseline(base) strict
    assert !missing(r(compared))
    assert r(compared) == 1
    assert !missing(r(n_flags))
    assert r(n_flags) == 0
}
_ft `=_rc' "F14b compare, strict refuses a baseline without rows (2000) and no baseline (198), accepts one with rows"

**# Cleanup

cd "`qa_dir'"
macro drop DATAMAP_DQ
sysdir set PLUS `"`_old_plus'"'
sysdir set PERSONAL `"`_old_personal'"'
discard
display as result "Results: $PASS/$TC passed, $FAIL failed"
display "RESULT: test_review_2026_11_30_dataqa_dataprobe tests=$TC pass=$PASS fail=$FAIL"
log close main
if $FAIL > 0 exit 1
