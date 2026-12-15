*! validation_tabtools_fixture_model_paths.do -- literal path bytes at model writer entry points
*! Author: Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
set varabbrev off
if substr("`c(pwd)'", -3, .) != "/qa" exit 198
local pkg_dir = substr("`c(pwd)'", 1, strlen("`c(pwd)'") - 3)
adopath ++ "`pkg_dir'"
capture log close _all
log using validation_tabtools_fixture_model_paths.log, text replace
java set heapmax 256m
quietly do _qa_fx_a7.do
quietly do _qa_fx_a6.do
quietly do _qa_state.do
quietly tabtools set clear

python:
from pathlib import Path
from sfi import Macro
import subprocess

def _tt_mp_tree():
    root = Path(Macro.getLocal("root"))
    return {f.relative_to(root): f.read_bytes() for f in root.rglob("*") if f.is_file()}

def _tt_mp_control():
    route, mode, base, sheet = map(Macro.getLocal, ("route", "mode", "base", "tab"))
    # Even ids have mean 21, odd ids 20. Both survival arms have 10 events
    # in 30 time units. The effect matrix supplies 0.5 and 2 as rows 1 and 3.
    expected = {
        "reg": ("B4", "y", "C4", "-1.0000"),
        "eff": ("B6", "Third", "C6", "2.0000"),
        "vert": ("B5", "Third", "C5", "2.0000"),
        "rate": ("C6", "10", "D6", "30"),
    }
    a, label, b, value = expected[route]
    receipt = Path(Macro.getLocal("receipt"))
    subprocess.run(["python3", "tools/check_xlsx.py", base+".xlsx", "--sheet", sheet,
                    "--cell", a, label, "--cell", b, value, "--result-file", str(receipt)], check=True)
    assert receipt.read_text().strip() == "PASS"
    for ext, sep in (("md", " | "), ("tex", " & "), ("csv", ",")):
        if mode == "fallback" and ext == "csv":
            continue
        body = Path(base+"."+ext).read_text(encoding="utf-8-sig")
        assert label+sep+value in body
        if route == "vert":
            assert "Second" not in body
    before, after = _tt_mp_before.copy(), _tt_mp_tree()
    for ext in (["xlsx", "md", "tex"] if mode == "fallback" else ["xlsx", "md", "tex", "csv"]):
        name = Path(base+"."+ext).name
        assert after.pop(Path(name)) != before.pop(Path(name), None)
    assert before == after

def _tt_mp_refusal():
    actual = _tt_mp_tree()
    changed = [str(p) for p in set(actual) | set(_tt_mp_before) if actual.get(p) != _tt_mp_before.get(p)]
    assert not changed, f"unexpected writes: {changed}"
    option = Macro.getLocal("opt")
    if option == "excel":
        option = "xlsx"
    assert option+"() contains invalid characters" in Path(Macro.getLocal("cause")).read_text()
end

**# Inputs shared by valid and invalid destinations
qa_fx_a6_estmat, clear seed(37)
tempname E effects rates models
quietly mkmat b ll ul p, matrix(`E')
matrix rownames `E' = First Second Third
quietly effecttab, from(`E') frame(`effects') digits(4)
qa_fx_a7_labelled, clear seed(37)
tempfile source
generate byte arm = group > 2
generate double follow = 2-y
quietly stset follow, failure(y)
quietly strate arm, output(`source'.dta, replace)
quietly stratetab, using(`source') outcomes(1) outlabels("Outcome") explabels("Exposure") frame(`rates')
erase "`source'.dta"
collect clear
quietly collect: stcox i.arm, nolog
quietly regtab, noint frame(`models') models("Outcome") digits(4)
collect clear
quietly collect: regress x y

local reg "regtab, digits(4)"
local eff "effecttab, from(`E') digits(4)"
local vert "comptab `effects', rows(1 3)"
local rate `"comptab `models', rateframe(`rates') rows(3) outcomemap("Outcome")"'
local tests 0
local fail 0
global QA_MODEL_BAIT redirected

**# Compare the entire fixture tree on every refusal, including session files
foreach route in reg eff vert rate {
    local ++tests
    local root ""
    capture noisily {
        preserve
        qa_fx_a7_files, clear seed(37)
        local root "`r(root)'"
        restore
        foreach mode in direct sheet session fallback {
            tempfile receipt
            local base "`root'/`mode'"
            local tab = cond("`route'" == "reg", "Regression", cond("`route'" == "eff", "Effects", "Composite"))
            local sheet ""
            if "`mode'" != "direct" {
                local tab Selected
                local sheet sheet(Selected)
            }
            if "`mode'" == "session" {
                quietly tabtools set workbook "`root'/fallback.xlsx"
                quietly tabtools set markdown "`root'/fallback.md"
                quietly tabtools set latex "`root'/fallback.tex"
            }
            python: _tt_mp_before = _tt_mp_tree()
            if "`mode'" == "fallback" quietly ``route'' `sheet'
            else {
                local alias = cond("`mode'" == "session", "excel", "xlsx")
                quietly ``route'' `alias'("`base'.xlsx") `sheet' csv("`base'.csv") ///
                    markdown("`base'.md") latex("`base'.tex")
            }
            python: _tt_mp_control()
            if "`mode'" == "fallback" continue

            foreach opt in xlsx excel csv markdown latex {
                local ++tests
                tempfile cause
                capture noisily {
                    local ext = cond("`opt'" == "markdown", "md", cond("`opt'" == "latex", "tex", ///
                        cond("`opt'" == "csv", "csv", "xlsx")))
                    mata: st_local("bad", st_local("root")+"/"+char(36)+"QA_MODEL_BAIT."+st_local("ext"))
                    python: _tt_mp_before = _tt_mp_tree()
                    qa_state_snapshot, tag(tt_model_path)
                    log using "`cause'", text replace name(tt_path_cause) nomsg
                    * expect: REFUSED
                    capture noisily ``route'' `opt'(`"`macval(bad)'"') `sheet'
                    local call_rc = _rc
                    log close tt_path_cause
                    python: _tt_mp_refusal()
                    assert `call_rc' == 198
                    qa_state_compare, tag(tt_model_path)
                }
                local rc = _rc
                capture log close tt_path_cause
                if `rc' {
                    local ++fail
                    display as error "FAIL: `route' `mode' `opt' path, call rc=`call_rc' check rc=`rc'"
                }
                else display as result "PASS: `route' `mode' `opt' path"
            }
        }
    }
    local rc = _rc
    capture restore
    quietly tabtools set clear
    if "`root'" != "" {
        capture noisily qa_fx_a7_cleanup, root("`root'")
        if _rc & !`rc' local rc = _rc
    }
    if `rc' {
        local ++fail
        display as error "FAIL: `route' controls rc=`rc'"
    }
    else display as result "PASS: `route' controls"
}
macro drop QA_MODEL_BAIT
frame drop `effects' `rates' `models'
local pass = `tests' - `fail'
display "RESULT: validation_tabtools_fixture_model_paths tests=`tests' pass=`pass' fail=`fail' skip=0"
log close
if `fail' exit 1
