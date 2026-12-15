* test_qba_qa_assert_helpers.do -- numeric assertion helper tests
* Package: qba
* Usage: cd qba/qa && stata-mp -b do test_qba_qa_assert_helpers.do

clear all
version 16.0

capture do "_qba_qa_common.do"
if _rc {
    do "qa/_qba_qa_common.do"
}

local test_count = 0
local pass_count = 0
local fail_count = 0

**# A1: numeric close accepts exact and within-tolerance values
local ++test_count
capture noisily {
    _qba_qa_assert_close 1 1
    _qba_qa_assert_close 1.0000001 1 0.000001
    _assert_close 2.5 2.50000001 0.000001
}
if _rc == 0 {
    display as result "  PASS: A1 numeric close success cases"
    local ++pass_count
}
else {
    display as error "  FAIL: A1 numeric close success cases (error `=_rc')"
    local ++fail_count
}

**# A2: numeric close rejects out-of-tolerance values
local ++test_count
capture noisily {
    capture _qba_qa_assert_close 1.1 1 0.001
    assert _rc == 9
    capture _assert_close 1 1.1 0.001
    assert _rc == 9
}
if _rc == 0 {
    display as result "  PASS: A2 numeric close failure cases"
    local ++pass_count
}
else {
    display as error "  FAIL: A2 numeric close failure cases (error `=_rc')"
    local ++fail_count
}

**# A3: missing values compare only to missing values
local ++test_count
capture noisily {
    _qba_qa_assert_close . .
    capture _qba_qa_assert_close . 1
    assert _rc == 9
    capture _qba_qa_assert_close 1 .
    assert _rc == 9
}
if _rc == 0 {
    display as result "  PASS: A3 missing-value comparison"
    local ++pass_count
}
else {
    display as error "  FAIL: A3 missing-value comparison (error `=_rc')"
    local ++fail_count
}

**# A4: reject unusable tolerances and evaluate whole expressions
local ++test_count
capture noisily {
    capture _qba_qa_assert_close 10 5 .
    assert _rc == 9
    capture _qba_qa_assert_close 1 2+1 0
    assert _rc == 9
    _assert_close 3 2+1 0
    * The very next representable difference is outside tolerance.
    capture _qba_qa_assert_close 1+c(epsdouble) 0 1
    assert _rc == 9
}
if _rc == 0 {
    display as result "  PASS: A4 tolerance and expression checks"
    local ++pass_count
}
else {
    display as error "  FAIL: A4 tolerance and expression checks (error `=_rc')"
    local ++fail_count
}

**# A5: a successful suite has exactly one matching, fully passed RESULT
local ++test_count
capture noisily {
    tempfile report
    tempname fh
    foreach sample in empty partial failed zero skipped wrong duplicate failure skip indented valid {
        file open `fh' using "`report'", write text replace
        file write `fh' ". display RESULT: example tests=1 pass=1 fail=0" _n
        if "`sample'" == "partial" file write `fh' "RESULT: example tests=2 pass=1 fail=0" _n
        if "`sample'" == "failed" file write `fh' "RESULT: example tests=1 pass=0 fail=1" _n
        if "`sample'" == "zero" file write `fh' "RESULT: example tests=0 pass=0 fail=0" _n
        if "`sample'" == "skipped" file write `fh' "RESULT: example tests=2 pass=1 fail=0 skip=1" _n
        if "`sample'" == "wrong" file write `fh' "RESULT: example_more tests=1 pass=1 fail=0" _n
        if "`sample'" == "duplicate" file write `fh' "RESULT: example tests=1 pass=1 fail=0" _n
        if "`sample'" == "failure" file write `fh' "  FAIL: incorrect cell" _n
        if "`sample'" == "skip" file write `fh' "SKIPPED: example.do" _n
        if "`sample'" == "indented" file write `fh' "  RESULT: example tests=1 pass=0 fail=1" _n
        if inlist("`sample'", "duplicate", "failure", "skip", "indented", "valid") {
            file write `fh' "RESULT: example tests=1 pass=1 fail=0 skip=0" _n
        }
        file close `fh'
        capture _qba_qa_check_result using "`report'", suite(example)
        local rc = _rc
        assert `rc' == cond("`sample'" == "valid", 0, 9)
    }
}
if _rc == 0 {
    display as result "  PASS: A5 lane result checks"
    local ++pass_count
}
else {
    display as error "  FAIL: A5 lane result checks (error `=_rc')"
    local ++fail_count
}

display as result "Results: `pass_count'/`test_count' passed, `fail_count' failed"
if `fail_count' > 0 {
    display as error "SOME TESTS FAILED"
    display "RESULT: test_qba_qa_assert_helpers tests=`test_count' pass=`pass_count' fail=`fail_count'"
    exit 1
}
display as result "ALL TESTS PASSED"
display "RESULT: test_qba_qa_assert_helpers tests=`test_count' pass=`pass_count' fail=`fail_count'"
