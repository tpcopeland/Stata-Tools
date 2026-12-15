*! test_review_runner.do  2026/12/14
*! The lane must not count an aborted or inconsistent suite as passing
*! Author: Timothy P Copeland, Karolinska Institutet
* qa-hygiene: no-package-code (standalone log parser and fixtures)
version 16.0
capture log close _all
log using test_review_runner.log, replace nomsg
tempname fh
tempfile fixture
local tests 0
local fail 0
foreach case in missing wrongname empty failed mismatched duplicate indented overflow malformed good wrapped {
    capture noisily {
        file open `fh' using "`fixture'", write text replace
        file write `fh' "some output" _n
        local prefix = "RESULT" + ": test_probe"
        if "`case'" == "wrongname" file write `fh' "RESULT" ": test_other tests=1 pass=1 fail=0" _n
        if "`case'" == "empty" file write `fh' "`prefix' tests=0 pass=0 fail=0" _n
        if "`case'" == "failed" file write `fh' "`prefix' tests=2 pass=1 fail=1" _n
        if "`case'" == "mismatched" file write `fh' "`prefix' tests=9 pass=1 fail=0" _n
        if "`case'" == "malformed" file write `fh' "`prefix' tests=1 pass=1 fail= 0" _n
        if "`case'" == "duplicate" file write `fh' "`prefix' tests=1 pass=1 fail=0" _n
        if "`case'" == "indented" file write `fh' "  `prefix' tests=1 pass=1 fail=0" _n
        if "`case'" == "overflow" file write `fh' "`prefix' tests=9007199254740993 pass=9007199254740992 fail=0" _n
        if inlist("`case'", "duplicate", "indented", "good") file write `fh' "`prefix' tests=1 pass=1 fail=0" _n
        if "`case'" == "wrapped" file write `fh' "`prefix' tests=3 pass=2 fail=0 sk" _n "> ip=1" _n
        file close `fh'
        capture quietly do "`c(pwd)'/_psdash_qa_result.do" "`fixture'" test_probe
        local rc = _rc
        assert `rc' == cond(inlist("`case'", "good", "wrapped"), 0, 9)
        assert fileexists("`fixture'")
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`case'"
}
local pass = `tests' - `fail'
display "RESULT: test_review_runner tests=`tests' pass=`pass' fail=`fail'"
log close
if `fail' exit 1
