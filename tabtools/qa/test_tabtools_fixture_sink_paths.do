*! test_tabtools_fixture_sink_paths.do - literal paths at sheet and forwarding boundaries
*! Author: Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
capture log close _all
log using test_tabtools_fixture_sink_paths.log, text replace
local pkg_dir = regexr("`c(pwd)'", "/qa$", "")
adopath ++ "`pkg_dir'"
quietly do _qa_fx_a7.do
quietly do _qa_state.do
java set heapmax 256m
local pass 0
local fail 0
python:
from pathlib import Path
from sfi import Macro
def _tt_sink_snapshot():
    root = Path(Macro.getLocal("root"))
    return {f.relative_to(root): f.read_bytes() for f in root.rglob("*") if f.is_file()}
end

* A real session workbook makes sheet() resolve the destinations. Neither
* it nor any explicit target may be touched when a path contains a macro.
qa_fx_a7_files, clear seed(37)
local root `"`r(root)'"'
local session `"`r(path_xlsx)'"'
qa_fx_a7_labelled, clear seed(37)
generate byte arm = group > 2
generate double days = 2-y
quietly tabtools set workbook "`session'"
global QA_TT_LITERAL redirected
local crosstab "crosstab group y,"
local desctab "desctab, by(group) vars(x contn)"
local table1_tc "table1_tc, by(group) vars(x contn)"
local outtab "outtab y, exposure(arm) estimator(poisson, irr)"
local ratetab "ratetab group, events(y) exposure(days)"
foreach cmd in crosstab desctab table1_tc outtab ratetab {
    foreach opt in xlsx excel csv markdown latex {
        local ext = cond("`opt'" == "excel", "xlsx", cond("`opt'" == "markdown", "md", cond("`opt'" == "latex", "tex", "`opt'")))
        local expected "`opt'"
        if inlist("`opt'", "xlsx", "excel") local expected = cond(inlist("`cmd'", "desctab", "table1_tc"), "excel", "xlsx")
        mata: st_local("path", st_local("root")+"/"+char(36)+"QA_TT_LITERAL."+st_local("ext"))
        tempfile cause
        capture noisily {
            python: _tt_before = _tt_sink_snapshot()
            qa_state_snapshot, tag(sink)
            log using "`cause'", text replace name(sink_cause) nomsg
            * expect: REFUSED
            capture noisily ``cmd'' sheet(Report) `opt'(`"`macval(path)'"')
            local code = _rc
            log close sink_cause
            python: assert _tt_before == _tt_sink_snapshot()
            qa_state_compare, tag(sink)
            assert `code' == 198
            python: assert Macro.getLocal("expected")+"() contains invalid characters" in Path(Macro.getLocal("cause")).read_text()
        }
        local rc = _rc
        capture log close sink_cause
        if `rc' {
            display as error "FAIL: `cmd' `opt' rc=`rc' call=`code'"
            local ++fail
        }
        else local ++pass
    }
}
**# The numeric dataset must also have one literal, distinct destination
quietly tabtools set workbook clear
foreach kind in dollar localref trailing xlsx excel csv markdown latex session {
    tempfile cause
    capture noisily {
        local opts ""
        local why "saving() contains invalid characters"
        local bad ""
        if "`kind'" == "dollar" {
            mata: st_local("bad", st_local("root")+"/"+char(36)+"QA_TT_LITERAL.dta")
        }
        else if "`kind'" == "localref" {
            mata: st_local("bad", st_local("root")+"/saved_"+char(96)+"_orig_varabbrev"+char(39)+".dta")
        }
        else if "`kind'" == "trailing" {
            local bad "`root'/first.dta"
            local why "saving() requires one file name"
        }
        else {
            local ext = cond("`kind'" == "markdown", "md", cond("`kind'" == "latex", "tex", cond("`kind'" == "csv", "csv", "xlsx")))
            local bad "`root'/./same_`kind'.`ext'"
            local opts `"`kind'("`root'/same_`kind'.`ext'")"'
            if "`kind'" == "session" {
                quietly tabtools set workbook "`root'/same_session.xlsx"
                local opts "sheet(Report)"
            }
            local why "each output option needs its own file"
        }
        python: _tt_before = _tt_sink_snapshot()
        qa_state_snapshot, tag(save)
        log using "`cause'", text replace name(sink_cause) nomsg
        if "`kind'" == "trailing" {
            * expect: REFUSED
            capture noisily ratetab group, events(y) exposure(days) saving("`bad'" extra.dta, replace)
        }
        else {
            * expect: REFUSED
            capture noisily ratetab group, events(y) exposure(days) saving(`"`macval(bad)'"', replace) `opts'
        }
        local code = _rc
        log close sink_cause
        python: assert _tt_before == _tt_sink_snapshot()
        qa_state_compare, tag(save)
        assert `code' == 198
        assert strpos(fileread("`cause'"), "`why'") > 0
    }
    local rc = _rc
    capture log close sink_cause
    if `rc' {
        display as error "FAIL: saving(`kind') rc=`rc' call=`code'"
        local ++fail
    }
    else local ++pass
}
quietly tabtools set workbook clear

* An apostrophe is not a macro reference: since 1.2.5 saving() writes the file
* (1.2.4 refused it with the characters a shell would read).
capture noisily {
    local apos "`root'/a'b.dta"
    ratetab group, events(y) exposure(days) per(3) saving(`"`apos'"', replace)
    assert `"`r(saving)'"' == `"`apos'"'
    preserve
    use `"`apos'"', clear
    assert _N == 4 & level == _n & g_group == real(word("1 2 5 9", _n)) & events == 5 & persontime == 15 & rate == 1
    restore
}
local rc = _rc
capture restore
if `rc' {
    display as error "FAIL: saving(apostrophe) rc=`rc'"
    local ++fail
}
else local ++pass

* A space and comma inside a quoted filename belong to that single file.
capture noisily {
    local safe "`root'/Rates, Å.dta"
    ratetab group, events(y) exposure(days) per(3) saving("`safe'", replace) csv("`root'/separate.csv")
    assert "`r(saving)'" == "`safe'"
    preserve
    use "`safe'", clear
    assert _N == 4 & level == _n & g_group == real(word("1 2 5 9", _n)) & events == 5 & persontime == 15 & rate == 1
    restore
    assert strpos(fileread("`root'/separate.csv"), "One Å") > 0
}
local rc = _rc
capture restore
if `rc' {
    display as error "FAIL: numeric and CSV files rc=`rc'"
    local ++fail
}
else local ++pass

macro drop QA_TT_LITERAL
quietly tabtools set workbook clear
qa_fx_a7_cleanup, root(`"`macval(root)'"')
local tests = `pass' + `fail'
display "RESULT: test_tabtools_fixture_sink_paths tests=`tests' pass=`pass' fail=`fail'"
log close _all
if `fail' exit 1
