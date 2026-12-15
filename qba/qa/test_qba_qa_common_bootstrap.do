* test_qba_qa_common_bootstrap.do -- QA helper root and install bootstrap tests
* Package: qba
* Usage: cd qba/qa && stata-mp -b do test_qba_qa_common_bootstrap.do

clear all
version 16.0

capture do "_qba_qa_common.do"
if _rc {
    do "qa/_qba_qa_common.do"
}

local test_count = 0
local pass_count = 0
local fail_count = 0

**# B1: root detection returns package and QA directories
local ++test_count
capture noisily {
    _qba_qa_root
    local pkg_dir `"`r(pkg_dir)'"'
    local qa_dir `"`r(qa_dir)'"'
    confirm file "`pkg_dir'/qba.pkg"
    confirm file "`qa_dir'/run_all.do"
    confirm file "`qa_dir'/_qba_qa_common.do"
    * the two returned directories must be in the documented parent/child
    * relationship, not merely two paths that both happen to resolve
    assert "`qa_dir'" == "`pkg_dir'/qa"
}
if _rc == 0 {
    display as result "  PASS: B1 root detection"
    local ++pass_count
}
else {
    display as error "  FAIL: B1 root detection (error `=_rc')"
    local ++fail_count
}

**# B2: a standalone bootstrap preserves an existing installation byte for byte.
local ++test_count
_qba_qa_root
local source `"`r(pkg_dir)'"'
_qba_qa_isolate
local caller_plus `"`r(orig_plus)'"'
local caller_personal `"`r(orig_personal)'"'
local outer_plus `"`r(plusdir)'"'
local outer_personal `"`r(personaldir)'"'
capture noisily {
    * The fixture writes only within this test's outer private PLUS.
    _qba_qa_install, from("`source'")
    tempname sentinel
    file open `sentinel' using "`outer_plus'/q/qba.ado", write append text
    file write `sentinel' "* preserve this caller-owned installation" _n
    file close `sentinel'
    tempfile before_ado before_trk
    copy "`outer_plus'/q/qba.ado" "`before_ado'"
    copy "`outer_plus'/stata.trk" "`before_trk'"
    * A literal install destination otherwise keeps pointing at the outer
    * installation even after sysdir set PLUS redirects to the inner sandbox.
    net set ado "`outer_plus'"
    _qba_qa_bootstrap
    local restore `"`r(restore)'"'
    local inner `"`r(plusdir)'"'
    assert "`c(sysdir_plus)'" != "`outer_plus'/"
    assert "`c(sysdir_personal)'" != "`outer_personal'/"
    confirm file "`inner'/q/qba.ado"
    qba_misclass, a(80) b(120) c(200) d(600) seca(.8) spca(.9)
    assert !missing(r(corrected)) & r(corrected) > 0
    `restore'
    assert "`c(sysdir_plus)'" == "`outer_plus'/"
    assert "`c(sysdir_personal)'" == "`outer_personal'/"
    assert fileread("`outer_plus'/q/qba.ado") == fileread("`before_ado'")
    assert fileread("`outer_plus'/stata.trk") == fileread("`before_trk'")
    confirm file "`outer_plus'/q/qba.ado"
    * A subsequent ordinary install should land in the restored private
    * PLUS. A stale net destination may still name the deleted inner tree.
    copy "`source'/stata.toc" "`outer_personal'/stata.toc"
    file open `sentinel' using "`outer_personal'/qba_probe.pkg", write text
    file write `sentinel' "v 3" _n "d QA destination probe" _n "f qba_probe.ado" _n
    file close `sentinel'
    file open `sentinel' using "`outer_personal'/qba_probe.ado", write text
    file write `sentinel' "* QA destination probe" _n
    file close `sentinel'
    quietly net install qba_probe, from("`outer_personal'")
    confirm file "`outer_plus'/q/qba_probe.ado"
}
local outcome = _rc
net set ado PLUS
_qba_qa_restore_isolation, origplus("`caller_plus'") origpersonal("`caller_personal'") ///
    plusdir("`outer_plus'") personaldir("`outer_personal'")
if `outcome' == 0 {
    display as result "  PASS: B2 caller installation preserved"
    local ++pass_count
}
else {
    display as error "  FAIL: B2 caller installation changed (error `outcome')"
    local ++fail_count
}

**# B3: isolated bootstrap restores PLUS and PERSONAL
local ++test_count
local before_plus "`c(sysdir_plus)'"
local before_personal "`c(sysdir_personal)'"
capture noisily {
    _qba_qa_bootstrap, isolated
    local orig_plus `"`r(orig_plus)'"'
    local orig_personal `"`r(orig_personal)'"'
    local plusdir `"`r(plusdir)'"'
    local personaldir `"`r(personaldir)'"'
    assert "`c(sysdir_plus)'" == "`plusdir'/"
    assert "`c(sysdir_personal)'" == "`personaldir'/"
    which qba_misclass
    qba_misclass, a(80) b(120) c(200) d(600) seca(.8) spca(.9)
    assert !missing(r(corrected))
    assert r(corrected) > 0
    _qba_qa_restore_isolation, origplus("`orig_plus'") ///
        origpersonal("`orig_personal'") plusdir("`plusdir'") ///
        personaldir("`personaldir'") uninstall
    local got_plus "`c(sysdir_plus)'"
    local got_personal "`c(sysdir_personal)'"
    if substr("`got_plus'", -1, 1) == "/" local got_plus = substr("`got_plus'", 1, length("`got_plus'") - 1)
    if substr("`orig_plus'", -1, 1) == "/" local orig_plus = substr("`orig_plus'", 1, length("`orig_plus'") - 1)
    if substr("`got_personal'", -1, 1) == "/" local got_personal = substr("`got_personal'", 1, length("`got_personal'") - 1)
    if substr("`orig_personal'", -1, 1) == "/" local orig_personal = substr("`orig_personal'", 1, length("`orig_personal'") - 1)
    assert "`got_plus'" == "`orig_plus'"
    assert "`got_personal'" == "`orig_personal'"
    capture confirm file "`plusdir'/stata.trk"
    assert _rc != 0
}
if _rc == 0 {
    display as result "  PASS: B3 isolated bootstrap restore"
    local ++pass_count
}
else {
    display as error "  FAIL: B3 isolated bootstrap restore (error `=_rc')"
    capture _qba_qa_restore_isolation, origplus("`before_plus'") ///
        origpersonal("`before_personal'") plusdir("`plusdir'") ///
        personaldir("`personaldir'") uninstall
    local ++fail_count
}

**# B4: a failed isolated install must not leave the caller in the sandbox
local ++test_count
local cwd "`c(pwd)'"
local before_plus "`c(sysdir_plus)'"
local before_personal "`c(sysdir_personal)'"
tempfile stem
local broken "`stem'_broken"
capture noisily {
    _qba_qa_root
    local source "`r(pkg_dir)'"
    mkdir "`broken'"
    mkdir "`broken'/qa"
    copy "`source'/stata.toc" "`broken'/stata.toc"
    copy "`source'/qa/run_all.do" "`broken'/qa/run_all.do"
    tempname fh
    file open `fh' using "`broken'/qba.pkg", write text
    file write `fh' "v 3" _n "d Incomplete test distribution" _n "f missing.ado" _n
    file close `fh'
    quietly cd "`broken'/qa"
    capture _qba_qa_bootstrap, isolated
    local rc = _rc
    assert `rc' == 601
    assert c(sysdir_plus) == "`before_plus'"
    assert c(sysdir_personal) == "`before_personal'"
}
local outcome = _rc
quietly cd "`cwd'"
sysdir set PLUS "`before_plus'"
sysdir set PERSONAL "`before_personal'"
capture erase "`broken'/qa/run_all.do"
capture erase "`broken'/stata.toc"
capture erase "`broken'/qba.pkg"
capture rmdir "`broken'/qa"
capture rmdir "`broken'"
if `outcome' == 0 {
    display as result "  PASS: B4 failed install restores directories"
    local ++pass_count
}
else {
    display as error "  FAIL: B4 failed install cleanup (error `outcome')"
    local ++fail_count
}

display as result "Results: `pass_count'/`test_count' passed, `fail_count' failed"
if `fail_count' > 0 {
    display as error "SOME TESTS FAILED"
    display "RESULT: test_qba_qa_common_bootstrap tests=`test_count' pass=`pass_count' fail=`fail_count'"
    exit 1
}
display as result "ALL TESTS PASSED"
display "RESULT: test_qba_qa_common_bootstrap tests=`test_count' pass=`pass_count' fail=`fail_count'"
