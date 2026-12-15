* test_review_external.do -- External data isolation and suite result contracts
* Author: Timothy P Copeland, Karolinska Institutet
* Usage: cd psdash/qa && stata-mp -b do test_review_external.do

version 16.0
capture log close _all
log using test_review_external.log, text replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
run "`qa_dir'/_psdash_qa_extdata.do"
local tests 0
local fail 0

**# Two acquisitions with the same basename cannot overwrite each other
local ++tests
capture noisily {
    tempfile first second
    tempname fh
    foreach part in first second {
        file open `fh' using "``part''", write text replace
        file write `fh' "`part'" _n
        file close `fh'
        quietly checksum "``part''"
        local len = r(filelen)
        local crc = r(checksum)
        _psdash_qa_extfile probe qa_fixture.csv, ///
            len(`len') crc(`crc') url("``part''")
        local path_`part' "`r(path)'"
        assert "`r(source)'" == "download"
    }
    display "First copy: `path_first'"
    display "Second copy: `path_second'"
    assert "`path_first'" != "`path_second'"
    assert fileread("`path_first'") == fileread("`first'")
    assert fileread("`path_second'") == fileread("`second'")
    assert strpos("`path_first'", "`_qa_sysroot'/") == 1
    assert strpos("`path_second'", "`_qa_sysroot'/") == 1
    capture _psdash_qa_extfile probe qa_fixture.csv, ///
        len(`len') crc(0) url("`second'")
    assert _rc == 459
    assert fileread("`path_first'") == fileread("`first'")
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: independent fixture copies (rc=`rc')"
}

**# The regeneration script ships with QA and must be present
local ++tests
capture noisily {
    tempfile absent
    capture _psdash_qa_extfile probe qa_fixture.csv, ///
        len(1) crc(1) regen("`absent'")
    local got = _rc
    display "Missing regeneration script rc=`got'"
    assert `got' == 601
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: missing regeneration script (rc=`rc')"
}

**# The no-data branch skips the suite with zero individual tests
foreach stem in binary_balance_cobalt binary_balance_published_imbens2015 ///
        crump_rhc_published_support multigroup_published_twang {
    local ++tests
    capture noisily {
        local file "`qa_dir'/crossval_`stem'.do"
        confirm file "`file'"
        assert strpos(fileread("`file'"), "tests=0 pass=0 fail=0 skip=1") == 0
        assert strpos(fileread("`file'"), ///
            "tests=0 pass=0 fail=0 skip=0 skipped=dependency_unavailable") > 0
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: unavailable data receipt in `stem' (rc=`rc')"
    }
}

**# Failed reference setup must appear in the suite's own log
foreach stem in external_references python_psdash {
    local ++tests
    capture noisily {
        local file "`qa_dir'/crossval_`stem'.do"
        confirm file "`file'"
        assert strpos(fileread("`file'"), "crossval_`stem'.log") > 0
        assert strpos(fileread("`file'"), "confirm file " + char(34) + char(96) + "py_run_ok'") > 0
        local failure = strpos(fileread("`file'"), "tests=1 pass=0 fail=1 skip=0")
        local abort = strpos(fileread("`file'"), "exit 9")
        assert `failure' > 0 & `abort' > `failure'
    }
    local rc = _rc
    if `rc' {
        local ++fail
        display as error "FAIL: reference failure receipt in `stem' (rc=`rc')"
    }
}

**# The no-scenario failure must be counted before the longitudinal summary
local ++tests
capture noisily {
    local file "`qa_dir'/crossval_longitudinal_cobalt_weightit.do"
    confirm file "`file'"
    local guard = strpos(fileread("`file'"), "no_scenario_ran")
    local summary = strpos(fileread("`file'"), "crossval_longitudinal_cobalt_weightit tests=$" + "PSDASH_LW_TESTS")
    assert `guard' > 0 & `summary' > `guard'
}
local rc = _rc
if `rc' {
    local ++fail
    display as error "FAIL: empty longitudinal suite receipt (rc=`rc')"
}

local pass = `tests' - `fail'
display "RESULT: test_review_external tests=`tests' pass=`pass' fail=`fail' skip=0"
_psdash_qa_cleanup
log close
if `fail' exit 1
