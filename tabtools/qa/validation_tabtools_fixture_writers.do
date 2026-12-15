*! validation_tabtools_fixture_writers.do -- labelled sheets, network tables and writer options
*! Author: Timothy P Copeland, Karolinska Institutet
version 17.0
clear all
set more off
set varabbrev off
if substr("`c(pwd)'", -3, .) != "/qa" exit 198
capture log close _all
log using validation_tabtools_fixture_writers.log, text replace
local pkg_dir = substr("`c(pwd)'", 1, strlen("`c(pwd)'") - 3)
adopath ++ "`pkg_dir'"
quietly do _qa_fx_a6.do
quietly do _qa_fx_a7.do
quietly do _qa_hostile.do
quietly do _qa_state.do
quietly do _qa_metamorphic.do

python:
import runpy, sys, types
writer = types.SimpleNamespace(**runpy.run_path("tools/fixture_writers.py"))
sys.modules["_tt_writer"] = writer
end

local tests 0
local pass 0
local fail 0

**# A7. Verify the source and assembled cells against the same independent table.
program define _tw_roundtrip
    args book columns last
    local n = _N
    local k : word count `columns'
    qa_state_snapshot, tag(tw_put)
    puttab `columns' using "`book'", sheet(Source)
    assert r(n_cols) == `k' & r(n_datarows) == `n' & r(n_rows) == `n' + 1
    qa_state_compare, tag(tw_put)
    qa_state_snapshot, tag(tw_stack)
    stacktab using "`book'", blocks(sheet(Source) rows(2/`=`n'+2') cols(B-`last')) sheet(Stack)
    assert r(blocks_loaded) == 1 & r(cols_out) == `k' & r(rows_written) == `n' + 1
    qa_state_compare, tag(tw_stack)
end

foreach case in friendly gaps missing single names codes strings {
    local ++tests
    tempfile token
    local book "`token'.xlsx"
    capture noisily {
        if "`case'" == "friendly" {
            qa_fx_a7_labelled, clear seed(37)
            _tw_roundtrip "`book'" "id group x text" E
        }
        else if "`case'" == "gaps" {
            * expect: EXACT
            qa_fx_a7_labelled, clear seed(37) perturb(label_gaps)
            _tw_roundtrip "`book'" "id group x text" E
        }
        else if "`case'" == "missing" {
            * expect: EXACT
            qa_fx_a7_labelled, clear seed(37) perturb(miss_all_column)
            _tw_roundtrip "`book'" "id group x text" E
        }
        else if "`case'" == "single" {
            * expect: EXACT
            qa_fx_a7_labelled, clear seed(37) perturb(single_row)
            _tw_roundtrip "`book'" "id group x text" E
        }
        else if "`case'" == "names" {
            * expect: EXACT
            qa_hostile_names, clear
            _tw_roundtrip "`book'" "`r(long)' `r(twins)'" E
        }
        else if "`case'" == "codes" {
            * expect: EXACT
            qa_hostile_codes, clear
            _tw_roundtrip "`book'" "code y" C
        }
        else {
            qa_fx_a7_labelled, clear seed(37)
            * expect: EXACT
            qa_hostile_strings
            local corpus `r(names)'
            keep in 1/9
            local i 0
            foreach g of local corpus {
                local ++i
                mata: st_sstore(`i', "text", st_global(st_local("g")))
            }
            _tw_roundtrip "`book'" "id text" C
        }
        python: writer.roundtrip()
    }
    local rc = _rc
    capture erase "`book'"
    if `rc' {
        local ++fail
        display as error "FAIL: writer round trip `case' rc=`rc'"
    }
    else {
        local ++pass
        display as result "PASS: writer round trip `case'"
    }
}
capture macro drop `corpus' QA_HS_GLB

**# A6. Render arm counts and matrix stripes. A disconnected table is still printable.
foreach case in friendly disconnected zero study full covariance reversed {
    local ++tests
    tempfile token
    local book "`token'.xlsx"
    capture noisily {
        if "`case'" == "friendly" {
            qa_fx_a6_network, clear tier(micro)
            puttab study trt n events using "`book'", sheet(Network)
        }
        else if "`case'" == "disconnected" {
            * expect: EXACT
            qa_fx_a6_network, clear tier(micro) perturb(disconnected_network)
            puttab study trt n events using "`book'", sheet(Network)
        }
        else if "`case'" == "zero" {
            * expect: EXACT
            qa_fx_a6_network, clear tier(micro) perturb(zero_cells)
            puttab study trt n events using "`book'", sheet(Network)
        }
        else if "`case'" == "study" {
            * expect: EXACT
            qa_fx_a6_network, clear tier(micro) perturb(single_study)
            puttab study trt n events using "`book'", sheet(Network)
        }
        else if "`case'" == "full" {
            * expect: EXACT
            qa_fx_a6_network, clear tier(micro) perturb(boundary_values)
            puttab study trt n events using "`book'", sheet(Network)
        }
        else if "`case'" == "covariance" {
            * expect: EXACT
            qa_fx_a6_network, clear tier(micro) perturb(multi_arm_correlation)
            puttab using "`book'", matrix(r(truth_multiarm_cov)) sheet(Network) digits(6)
            assert r(n_datarows) == 2 & r(n_cols) == 3
        }
        else {
            * expect: EXACT
            qa_fx_a6_network, clear tier(micro) perturb(reversed_contrasts)
            tempname contrasts
            matrix `contrasts' = r(truth_contrasts)
            matrix rownames `contrasts' = s1_BA s1_CA s1_CB s2_DB s3_DC s4_DA
            puttab using "`book'", matrix(`contrasts') sheet(Network) digits(6)
            assert r(n_datarows) == 6 & r(n_cols) == 6
        }
        python: writer.network()
        if "`case'" == "zero" {
            tempfile verdict
            shell python3 tools/check_xlsx.py "`book'" --sheet Network --cell E3 0 --cell E4 600 --bold-row 2 --result-file "`verdict'" --quiet
            assert strtrim(fileread("`verdict'")) == "PASS"
        }
    }
    local rc = _rc
    capture erase "`book'"
    if `rc' {
        local ++fail
        display as error "FAIL: network `case' rc=`rc'"
    }
    else {
        local ++pass
        display as result "PASS: network `case'"
    }
}

**# The literal quotes in the A7 path are illegal. Refuse before touching any file.
foreach case in puttab stacktab {
    local ++tests
    local root ""
    capture noisily {
        * expect: REFUSED
        qa_fx_a7_files, clear seed(37) perturb(path_hostile)
        local root `"`r(root)'"'
        local output `"`r(path_active)'"'
        python: before = writer.files()
        qa_fx_a7_labelled, clear seed(37)
        qa_state_snapshot, tag(tw_path)
        tempfile cause
        log using "`cause'", text replace name(tw_cause)
        if "`case'" == "puttab" {
            capture noisily puttab id y using `"`macval(output)'"', sheet(Source)
            local reason = _rc
        }
        else {
            capture noisily stacktab using `"`macval(output)'"', blocks(sheet(user_notes)) sheet(Stack)
            local reason = _rc
        }
        log close tw_cause
        assert `reason' == 198
        assert strpos(fileread("`cause'"), "using contains invalid characters") > 0
        python: assert writer.files() == before
        qa_state_compare, tag(tw_path)
    }
    local rc = _rc
    capture log close tw_cause
    if `"`macval(root)'"' != "" {
        capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
        if _rc & !`rc' local rc = _rc
    }
    if `rc' {
        local ++fail
        display as error "FAIL: `case' hostile path rc=`rc'"
    }
    else {
        local ++pass
        display as result "PASS: `case' hostile path"
    }
}

**# A literal dollar in any destination must never redirect output to a valid bait file.
global QA_WRITER_BAIT name
foreach route in puttab stacktab frames {
    foreach sink in using markdown latex csv {
        local ++tests
        local root ""
        capture noisily {
            qa_fx_a7_files, clear
            local root `"`r(root)'"'
            local book `"`r(path_xlsx)'"'
            qa_fx_a7_labelled, clear seed(37)
            puttab id y in 1/4 using "`book'", sheet(Source)
            if "`route'" == "frames" frame put id y in 1/4, into(tw_source)
            local ext = cond("`sink'" == "markdown", "md", cond("`sink'" == "latex", "tex", "csv"))
            local option ""
            if "`sink'" == "using" {
                mata: st_local("book", st_local("root") + "/" + char(36) + "QA_WRITER_BAIT.xlsx")
                local label using
            }
            else {
                mata: st_local("bait", st_local("root") + "/" + char(36) + "QA_WRITER_BAIT." + st_local("ext"))
                local option `"`sink'("`macval(bait)'")"'
                local label "`sink'()"
            }
            python: before = writer.files()
            qa_state_snapshot, tag(tw_macro)
            tempfile cause
            log using "`cause'", text replace name(tw_cause)
            if "`route'" == "puttab" {
                * expect: REFUSED
                capture noisily puttab id y in 1/4 using "`macval(book)'", sheet(Target) `macval(option)'
                local reason = _rc
            }
            else if "`route'" == "stacktab" {
                * expect: REFUSED
                capture noisily stacktab using "`macval(book)'", blocks(sheet(Source) rows(3/4) cols(B-C)) sheet(Target) `macval(option)'
                local reason = _rc
            }
            else {
                * expect: REFUSED
                capture noisily stacktab using "`macval(book)'", frames(tw_source "Panel") sheet(Target) `macval(option)'
                local reason = _rc
            }
            log close tw_cause
            python: writer.check_files(before)
            assert `reason' == 198
            assert strpos(fileread("`cause'"), "`label' contains invalid characters") > 0
            qa_state_compare, tag(tw_macro)
        }
        local rc = _rc
        capture log close tw_cause
        capture frame drop tw_source
        if `"`macval(root)'"' != "" {
            capture noisily qa_fx_a7_cleanup, root(`"`macval(root)'"')
            if _rc & !`rc' local rc = _rc
        }
        if `rc' {
            local ++fail
            display as error "FAIL: `route' `sink' literal filename rc=`rc'"
        }
        else {
            local ++pass
            display as result "PASS: `route' `sink' literal filename"
        }
    }
}
macro drop QA_WRITER_BAIT

**# Domains. Each control checks the actual cell text, rule, font or block position.
foreach case in font digits hlines vlines boldrows counts layout spacing {
    local ++tests
    tempfile token
    local book "`token'.xlsx"
    local check "check(python: __import__('_tt_writer').domain())"
    capture noisily {
        qa_fx_a7_labelled, clear seed(37)
        generate double score = id + .25
        if inlist("`case'", "layout", "spacing") {
            puttab id y in 1/4 using "`book'", sheet(Source)
            local blocks "blocks(sheet(Source) rows(3/4) cols(B-C) \ sheet(Source) rows(5/6) cols(B-C))"
        }
        if "`case'" == "font" {
            * Unrestricted text, including the default requested with empty quotes.
            * expect: EXACT
            qa_option_domain, command(puttab id score y in 1/3 using "`book'", sheet(Source) font("@v@")) ///
                inside(";Courier New;Ångström 研究") `check'
            assert r(n_cells) == 3 & r(n_violations) == 0
        }
        else if "`case'" == "digits" {
            * expect: REFUSED
            qa_option_domain, command(puttab id score y in 1/3 using "`book'", sheet(Source) digits(@v@)) ///
                inside("0;6") outside("-1;7;1.5;.;.a") `check'
            assert r(n_cells) == 7 & r(n_violations) == 0
        }
        else if "`case'" == "hlines" {
            * expect: REFUSED
            qa_option_domain, command(puttab id score y in 1/3 using "`book'", sheet(Source) hlines(@v@)) ///
                inside("1;3") outside("0;4;1.5;.;.a") `check'
            assert r(n_cells) == 7 & r(n_violations) == 0
        }
        else if "`case'" == "vlines" {
            * Academic style has no default vertical rules to mask a missing one.
            * expect: REFUSED
            qa_option_domain, command(puttab id score y in 1/3 using "`book'", sheet(Source) borderstyle(academic) vlines(@v@)) ///
                inside("1;3") outside("0;4;1.5;.;.a") `check'
            assert r(n_cells) == 7 & r(n_violations) == 0
        }
        else if "`case'" == "boldrows" {
            * expect: REFUSED
            qa_option_domain, command(puttab id score y in 1/3 using "`book'", sheet(Source) boldrows(@v@)) ///
                inside("1;3") outside("0;4;1.5;.;.a") `check'
            assert r(n_cells) == 7 & r(n_violations) == 0
        }
        else if "`case'" == "counts" {
            * expect: REFUSED
            qa_option_domain, command(puttab id score y in 1/3 using "`book'", sheet(Source) counts(@v@) smallcells(3, primary)) ///
                inside("id;y;id y") outside("id id;score;x;absent") `check'
            assert r(n_cells) == 7 & r(n_violations) == 0
        }
        else if "`case'" == "layout" {
            * expect: REFUSED
            qa_option_domain, command(stacktab using "`book'", `blocks' sheet(Stack) sheetreplace layout(@v@)) ///
                inside("vstack;hstack") outside("diagonal;vertical") `check'
            assert r(n_cells) == 4 & r(n_violations) == 0
        }
        else {
            * expect: REFUSED
            qa_option_domain, command(stacktab using "`book'", `blocks' sheet(Stack) sheetreplace spacing(@v@)) ///
                inside("0;2") outside("-1;1.5;.;.a") `check'
            assert r(n_cells) == 6 & r(n_violations) == 0
        }
        * The sweep runs controls first. No refused value may rewrite the last control.
        python: writer.check_last_control()
    }
    local rc = _rc
    capture erase "`book'"
    if `rc' {
        local ++fail
        display as error "FAIL: `case' domain rc=`rc'"
    }
    else {
        local ++pass
        display as result "PASS: `case' domain"
    }
}

display "RESULT: validation_tabtools_fixture_writers tests=`tests' pass=`pass' fail=`fail'"
log close
if `fail' exit 1
