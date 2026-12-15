*! test_tabtools_fixture_rreturns.do -- exact refusal r() boundary
*! Author: Timothy P Copeland, Karolinska Institutet
version 17
clear all
set more off
capture log close _all
log using test_tabtools_fixture_rreturns.log, text replace
local pkg_dir=substr("`c(pwd)'",1,strlen("`c(pwd)'")-3)
adopath ++ "`pkg_dir'"
do _qa_fx_a7.do
do _qa_state.do
program define _tt_seed_r, rclass
    args kind
    return clear
    if "`kind'"=="empty" exit
    tempname payload
    matrix `payload'=(1,-2\3,4)
    matrix rownames `payload'=First second
    matrix colnames `payload'=X y
    return scalar exact=123.125
    return scalar extended=.a
    local opaque ""
    mata: st_local("opaque",char(36)+"UNSET"+char(96)+"missing"+char(39)+char(34)+"opaque")
    return local bytes `"`macval(opaque)'"'
    return matrix payload=`payload'
end
local tests 0
local pass 0
local fail 0
python:
from pathlib import Path
from sfi import Macro
import hashlib
def _tt_r_tree():
    root=Path(Macro.getLocal('root'))
    return {str(p.relative_to(root)):hashlib.sha256(p.read_bytes()).hexdigest() for p in root.rglob('*') if p.is_file()}
end

**# crosstab_xlsx_full
local ++tests
local root ""
capture noisily {
    qa_fx_a7_files, clear seed(37) perturb(path_hostile)
    local root `"`r(root)'"'
    local output `"`r(path_hostile)'"'
    python: _tt_r_before=_tt_r_tree()
    qa_fx_a7_labelled, clear seed(37)
    tempfile causefile
    capture log close tt_rcause
    log using `"`causefile'"', text replace name(tt_rcause)
    _tt_seed_r full
    qa_state_snapshot, tag(tt_r) rreturn
    * expect: REFUSED
    capture noisily crosstab group y, xlsx(`"`macval(output)'"')
    local call_rc=_rc
    qa_state_compare, tag(tt_r)
    assert `call_rc'==198
    log close tt_rcause
    python: assert 'contains invalid characters' in Path(Macro.getLocal('causefile')).read_text()
    python: assert _tt_r_tree()==_tt_r_before
}
local outcome=_rc
capture log close tt_rcause
if `"`macval(root)'"'!="" capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
if `outcome' {
    local ++fail
    display as error "FAIL: crosstab_xlsx_full rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: crosstab_xlsx_full"
}

**# crosstab_xlsx_empty
local ++tests
local root ""
capture noisily {
    qa_fx_a7_files, clear seed(37) perturb(path_hostile)
    local root `"`r(root)'"'
    local output `"`r(path_hostile)'"'
    python: _tt_r_before=_tt_r_tree()
    qa_fx_a7_labelled, clear seed(37)
    tempfile causefile
    capture log close tt_rcause
    log using `"`causefile'"', text replace name(tt_rcause)
    _tt_seed_r empty
    qa_state_snapshot, tag(tt_r) rreturn
    * expect: REFUSED
    capture noisily crosstab group y, xlsx(`"`macval(output)'"')
    local call_rc=_rc
    qa_state_compare, tag(tt_r)
    assert `call_rc'==198
    log close tt_rcause
    python: assert 'contains invalid characters' in Path(Macro.getLocal('causefile')).read_text()
    python: assert _tt_r_tree()==_tt_r_before
}
local outcome=_rc
capture log close tt_rcause
if `"`macval(root)'"'!="" capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
if `outcome' {
    local ++fail
    display as error "FAIL: crosstab_xlsx_empty rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: crosstab_xlsx_empty"
}

**# crosstab_excel_full
local ++tests
local root ""
capture noisily {
    qa_fx_a7_files, clear seed(37) perturb(path_hostile)
    local root `"`r(root)'"'
    local output `"`r(path_hostile)'"'
    python: _tt_r_before=_tt_r_tree()
    qa_fx_a7_labelled, clear seed(37)
    tempfile causefile
    capture log close tt_rcause
    log using `"`causefile'"', text replace name(tt_rcause)
    _tt_seed_r full
    qa_state_snapshot, tag(tt_r) rreturn
    * expect: REFUSED
    capture noisily crosstab group y, excel(`"`macval(output)'"')
    local call_rc=_rc
    qa_state_compare, tag(tt_r)
    assert `call_rc'==198
    log close tt_rcause
    python: assert 'contains invalid characters' in Path(Macro.getLocal('causefile')).read_text()
    python: assert _tt_r_tree()==_tt_r_before
}
local outcome=_rc
capture log close tt_rcause
if `"`macval(root)'"'!="" capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
if `outcome' {
    local ++fail
    display as error "FAIL: crosstab_excel_full rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: crosstab_excel_full"
}

**# crosstab_excel_empty
local ++tests
local root ""
capture noisily {
    qa_fx_a7_files, clear seed(37) perturb(path_hostile)
    local root `"`r(root)'"'
    local output `"`r(path_hostile)'"'
    python: _tt_r_before=_tt_r_tree()
    qa_fx_a7_labelled, clear seed(37)
    tempfile causefile
    capture log close tt_rcause
    log using `"`causefile'"', text replace name(tt_rcause)
    _tt_seed_r empty
    qa_state_snapshot, tag(tt_r) rreturn
    * expect: REFUSED
    capture noisily crosstab group y, excel(`"`macval(output)'"')
    local call_rc=_rc
    qa_state_compare, tag(tt_r)
    assert `call_rc'==198
    log close tt_rcause
    python: assert 'contains invalid characters' in Path(Macro.getLocal('causefile')).read_text()
    python: assert _tt_r_tree()==_tt_r_before
}
local outcome=_rc
capture log close tt_rcause
if `"`macval(root)'"'!="" capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
if `outcome' {
    local ++fail
    display as error "FAIL: crosstab_excel_empty rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: crosstab_excel_empty"
}

**# desctab_xlsx_full
local ++tests
local root ""
capture noisily {
    qa_fx_a7_files, clear seed(37) perturb(path_hostile)
    local root `"`r(root)'"'
    local output `"`r(path_hostile)'"'
    python: _tt_r_before=_tt_r_tree()
    qa_fx_a7_labelled, clear seed(37)
    tempfile causefile
    capture log close tt_rcause
    log using `"`causefile'"', text replace name(tt_rcause)
    _tt_seed_r full
    qa_state_snapshot, tag(tt_r) rreturn
    * expect: REFUSED
    capture noisily desctab x, by(group) xlsx(`"`macval(output)'"')
    local call_rc=_rc
    qa_state_compare, tag(tt_r)
    assert `call_rc'==198
    log close tt_rcause
    python: assert 'contains invalid characters' in Path(Macro.getLocal('causefile')).read_text()
    python: assert _tt_r_tree()==_tt_r_before
}
local outcome=_rc
capture log close tt_rcause
if `"`macval(root)'"'!="" capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
if `outcome' {
    local ++fail
    display as error "FAIL: desctab_xlsx_full rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: desctab_xlsx_full"
}

**# desctab_xlsx_empty
local ++tests
local root ""
capture noisily {
    qa_fx_a7_files, clear seed(37) perturb(path_hostile)
    local root `"`r(root)'"'
    local output `"`r(path_hostile)'"'
    python: _tt_r_before=_tt_r_tree()
    qa_fx_a7_labelled, clear seed(37)
    tempfile causefile
    capture log close tt_rcause
    log using `"`causefile'"', text replace name(tt_rcause)
    _tt_seed_r empty
    qa_state_snapshot, tag(tt_r) rreturn
    * expect: REFUSED
    capture noisily desctab x, by(group) xlsx(`"`macval(output)'"')
    local call_rc=_rc
    qa_state_compare, tag(tt_r)
    assert `call_rc'==198
    log close tt_rcause
    python: assert 'contains invalid characters' in Path(Macro.getLocal('causefile')).read_text()
    python: assert _tt_r_tree()==_tt_r_before
}
local outcome=_rc
capture log close tt_rcause
if `"`macval(root)'"'!="" capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
if `outcome' {
    local ++fail
    display as error "FAIL: desctab_xlsx_empty rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: desctab_xlsx_empty"
}

**# desctab_excel_full
local ++tests
local root ""
capture noisily {
    qa_fx_a7_files, clear seed(37) perturb(path_hostile)
    local root `"`r(root)'"'
    local output `"`r(path_hostile)'"'
    python: _tt_r_before=_tt_r_tree()
    qa_fx_a7_labelled, clear seed(37)
    tempfile causefile
    capture log close tt_rcause
    log using `"`causefile'"', text replace name(tt_rcause)
    _tt_seed_r full
    qa_state_snapshot, tag(tt_r) rreturn
    * expect: REFUSED
    capture noisily desctab x, by(group) excel(`"`macval(output)'"')
    local call_rc=_rc
    qa_state_compare, tag(tt_r)
    assert `call_rc'==198
    log close tt_rcause
    python: assert 'contains invalid characters' in Path(Macro.getLocal('causefile')).read_text()
    python: assert _tt_r_tree()==_tt_r_before
}
local outcome=_rc
capture log close tt_rcause
if `"`macval(root)'"'!="" capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
if `outcome' {
    local ++fail
    display as error "FAIL: desctab_excel_full rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: desctab_excel_full"
}

**# desctab_excel_empty
local ++tests
local root ""
capture noisily {
    qa_fx_a7_files, clear seed(37) perturb(path_hostile)
    local root `"`r(root)'"'
    local output `"`r(path_hostile)'"'
    python: _tt_r_before=_tt_r_tree()
    qa_fx_a7_labelled, clear seed(37)
    tempfile causefile
    capture log close tt_rcause
    log using `"`causefile'"', text replace name(tt_rcause)
    _tt_seed_r empty
    qa_state_snapshot, tag(tt_r) rreturn
    * expect: REFUSED
    capture noisily desctab x, by(group) excel(`"`macval(output)'"')
    local call_rc=_rc
    qa_state_compare, tag(tt_r)
    assert `call_rc'==198
    log close tt_rcause
    python: assert 'contains invalid characters' in Path(Macro.getLocal('causefile')).read_text()
    python: assert _tt_r_tree()==_tt_r_before
}
local outcome=_rc
capture log close tt_rcause
if `"`macval(root)'"'!="" capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
if `outcome' {
    local ++fail
    display as error "FAIL: desctab_excel_empty rc=" `outcome'
}
else {
    local ++pass
    display as result "PASS: desctab_excel_empty"
}

**# Refusals before a table exists must keep the original r() payload
qa_fx_a7_labelled, clear seed(37)
generate double days = 2-y
quietly stset days, failure(y)
tempfile source stub
quietly strate group, output(`source'.dta, replace)
tempname effects display
matrix `effects' = (1, .5, 1.5, .2)
matrix colnames `effects' = b ll ul p
matrix rownames `effects' = Treatment
quietly effecttab, from(`effects') frame(`display')
collect clear
quietly collect: regress x y
local regtab "regtab,"
local effecttab "effecttab, from(`effects')"
local comptab "comptab `display', rows(1)"
local puttab "puttab id x,"
local stacktab "stacktab, blocks(sheet(Source)) sheet(Results)"
local panels "stacktab, frames(default) sheet(Results)"
local stratetab "stratetab, using(`source') outcomes(1)"
local survtab "survtab, by(group) times(1)"
local outtab "outtab y, exposure(group)"
local ratetab "ratetab group, events(y) exposure(days)"
local tabcell "tabcell est, b(0) se(1)"
foreach cmd in regtab effecttab comptab puttab stacktab panels stratetab survtab outtab ratetab tabcell {
    foreach kind in full empty {
        local ++tests
        tempfile cause
        capture noisily {
            local reject `"csv("`stub';invalid.csv")"'
            local diagnostic "csv() contains invalid characters"
            if "`cmd'" == "tabcell" {
                local reject "digits(11)"
                local diagnostic "digits() must be between 0 and 10"
            }
            log using "`cause'", name(tt_rcause) text replace nomsg
            _tt_seed_r `kind'
            qa_state_snapshot, tag(refuse) rreturn
            * expect: REFUSED
            capture noisily ``cmd'' `reject'
            local call_rc = _rc
            qa_state_compare, tag(refuse)
            log close tt_rcause
            assert `call_rc' == 198
            assert strpos(fileread("`cause'"), "`diagnostic'") > 0
        }
        local status = _rc
        capture log close tt_rcause
        if `status' {
            local ++fail
            display as error "FAIL: `cmd' `kind' caller results rc=`status' call=`call_rc'"
        }
        else local ++pass
    }
}
capture erase "`source'.dta"
capture erase "`stub';invalid.csv"

display "RESULT: test_tabtools_fixture_rreturns tests=`tests' pass=`pass' fail=`fail'"
log close _all
if `fail' exit 1
