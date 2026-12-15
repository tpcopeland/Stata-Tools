*! test_eplot_runner.do - Verify the evidence required to credit a suite
*! Author: Timothy P Copeland, Karolinska Institutet

version 16.0
clear all
set varabbrev off
do "_eplot_qa_common.do"
quietly _eplot_qa_bootstrap

local tests 0
local pass 0
local fail 0
local good "RESULT: mock tests=2 pass=2 fail=0 skip=0"
* Suite names are do-file stems, which can exceed Stata's name limit.
local longname "RESULT: validation_eplot_fixture_contract tests=28 pass=28 fail=0 skip=0"
local partial "RESULT: mock tests=2 pass=1 fail=0 skip=1"
local failed "RESULT: mock tests=2 pass=1 fail=1 skip=0"
local empty "RESULT: mock tests=0 pass=0 fail=0 skip=0"
local skipped "RESULT: mock tests=2 pass=0 fail=0 skip=2"
local wrong "RESULT: other tests=2 pass=2 fail=0 skip=0"
local inconsistent "RESULT: mock tests=2 pass=1 fail=0 skip=0"
local malformed "RESULT: mock tests=2 pass=2"
local duplicate "`good'"
local fullskip "`partial'"

foreach case in good longname partial fullskip failed empty skipped wrong inconsistent malformed duplicate absent {
    local ++tests
    capture noisily {
        tempfile result
        if "`case'" != "absent" {
            tempname fh
            file open `fh' using "`result'", write text
            file write `fh' "``case''" _n
            if "`case'" == "duplicate" file write `fh' "`failed'" _n
            file close `fh'
        }
        local lane = cond("`case'" == "fullskip", "full", "quick")
        local suite = cond("`case'" == "longname", "validation_eplot_fixture_contract", "mock")
        capture _eplot_qa_read_result using "`result'", suite(`suite') mode(`lane')
        local rc = _rc
        if "`case'" == "longname" {
            assert `rc' == 0
            assert r(cases) == 28
        }
        else if inlist("`case'", "good", "partial") {
            assert `rc' == 0
            assert r(cases) == cond("`case'" == "good", 2, 1)
        }
        else assert `rc' == cond("`case'" == "absent", 601, 459)
    }
    if _rc == 0 local ++pass
    else {
        local ++fail
        display as error "Failed sentinel check for `case'"
    }
}

_eplot_qa_result test_eplot_runner, tests(`tests') pass(`pass') fail(`fail') skip(0)
if `fail' exit 1
