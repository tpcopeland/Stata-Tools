*! test_review_help.do  2026/12/14
*! Render installed help and check corrected descriptions
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
capture log close _all
log using test_review_help.log, replace nomsg
do "`c(pwd)'/_psdash_bootstrap.do"
local tests 0
local fail 0
* Render each .sthlp through Stata's SMCL interpreter and flag any file that
* prints literal markup -- the axis every source-text check is blind to.
capture program drop _qa_sthlp_render
program define _qa_sthlp_render, rclass
    version 16.0
    syntax anything(name=files id="help files")

    * Keep quoted paths intact when iterating over the supplied files.
    local nbad 0
    local badfiles ""

    foreach f of local files {
        capture confirm file "`f'"
        if _rc {
            display as error "  render: file not found: `f'"
            local ++nbad
            local badfiles "`badfiles' `f'"
            continue
        }

        tempfile rlog rcmd
        * Pause the enclosing QA log, render into a private named log, resume.
        * The render runs from a two-line do-file so a lane's batch log shows
        * it as an echoed type ..., smcl block closed by the comment line:
        * run qa then reads the help prose as documentation, not as results.
        capture log off
        log using "`rlog'", replace text name(_qarender)
        global PSDASH_QA_RENDER_FILE `"`f'"'
        tempname ch
        file open `ch' using "`rcmd'", write text
        file write `ch' `"type "\$PSDASH_QA_RENDER_FILE", smcl"' _n
        file write `ch' "* end of the rendered help file" _n
        file close `ch'
        do "`rcmd'"
        global PSDASH_QA_RENDER_FILE
        log close _qarender
        capture log on

        local hits 0
        local nlines 0
        tempname fh
        file open `fh' using "`rlog'", read text
        file read `fh' line
        while r(eof) == 0 {
            local ++nlines
            if regexm(`"`line'"', "\{(pstd|phang|pmore|pin|p_end|psee|synopt|p2col|cmd:|it:|bf:|opt |opth |helpb |hline|title:|marker |dlgtab:|break)") {
                * Park the braces on control chars first: the SMCL escapes
                * {c -(} and {c )-} themselves contain braces, so substituting
                * them in place corrupts each other. Without this, `display`
                * renders the markup away and the log shows a line that looks
                * perfectly fine -- hiding the very defect being reported.
                local shown = subinstr(`"`line'"',  "{",     char(1), .)
                local shown = subinstr(`"`shown'"', "}",     char(2), .)
                local shown = subinstr(`"`shown'"', char(1), "{c -(}", .)
                local shown = subinstr(`"`shown'"', char(2), "{c )-}", .)
                display as error "  literal SMCL: `shown'"
                local ++hits
            }
            file read `fh' line
        }
        file close `fh'

        * An oracle that did not run must never read as clean.
        if `nlines' == 0 {
            display as error "  render produced no output for `f' -- FAILING"
            local ++nbad
            local badfiles "`badfiles' `f'"
            continue
        }
        if `hits' > 0 {
            local ++nbad
            local badfiles "`badfiles' `f'"
        }
    }

    return scalar nbad = `nbad'
    return local badfiles "`badfiles'"
end
capture noisily {
    tempfile broken
    tempname fh
    file open `fh' using "`broken'", write text replace
    file write `fh' "{c -(}it:broken{c )-}" _n
    file close `fh'
    _qa_sthlp_render "`broken'"
    assert r(nbad) == 1
}
local rc = _rc
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "literal markup control"

capture noisily {
    tempfile copy
    local spaced "`copy' with spaces.sthlp"
    findfile psdash.sthlp
    copy "`r(fn)'" "`spaced'"
    _qa_sthlp_render "`spaced'"
    assert r(nbad) == 0
}
local rc = _rc
capture erase "`spaced'"
local ++tests
if `rc' local ++fail
display cond(`rc', "FAIL: ", "PASS: ") "help path with spaces"

foreach topic in psdash psdash_detect psdash_balance psdash_overlap psdash_weights psdash_support psdash_combined {
    capture noisily {
        findfile `topic'.sthlp
        local path "`r(fn)'"
        _qa_sthlp_render "`path'"
        assert r(nbad) == 0
        if inlist("`topic'", "psdash", "psdash_balance", "psdash_weights", "psdash_combined") {
            assert !strpos(fileread("`path'"), "}}supplied-weight observations dropped for a missing weight or propensity score")
            assert strpos(fileread("`path'"), "{cmd:r(n_wt_dropped)}") > 0
        }
        if "`topic'" == "psdash" {
            assert !strpos(fileread("`path'"), "deterministic function of the SMD")
            assert strpos(fileread("`path'"), "temporary variable names") > 0
        }
    }
    local rc = _rc
    local ++tests
    if `rc' local ++fail
    display cond(`rc', "FAIL: ", "PASS: ") "`topic' help"
}
_psdash_qa_cleanup
local pass = `tests' - `fail'
display "RESULT: test_review_help tests=`tests' pass=`pass' fail=`fail'"
log close
if `fail' exit 1
