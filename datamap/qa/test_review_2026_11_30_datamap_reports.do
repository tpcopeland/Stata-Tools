*! test_review_2026_11_30_datamap_reports.do  2026/11/30
*! datamap: report-content fixes from the 2026-11-30 external review (slice B)
*! Author: Timothy P Copeland, Karolinska Institutet
*
*   F5   survey weight named like a date: under safe the Structure line
*        prints no raw %td endpoints or mean (detect(survey), autodetect);
*        a plain weight still prints its range
*   F5b  without safe/datesafe a plain weight keeps range and mean, and a
*        date weight prints its range in the date format (control)
*   F6   safe + quality + placeholders(): a code found only in a cell below
*        mincell() is not named in the Candidates section or the saved
*        candidates column; a code in a large cell still is (control)
*   F7   directory() and directory() recursive list first.dta, second.Dta and
*        third.DTA; a non-dataset file is still ignored (control)
*   F7b  a non-dataset file whose name holds $ is skipped, not refused
*   F9   sample rows show .a and .z as written, not "."; system missing "."
version 16.0
clear all
set more off
set linesize 255
capture log close _all
log using "test_review_2026_11_30_datamap_reports.log", replace text name(main)
local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
* restored before the RESULT line so a runner's install sandbox stays in force
local _old_plus : sysdir PLUS
local _old_personal : sysdir PERSONAL
tempfile base
local W "`base'_r1130b"
capture mkdir "`W'"
capture mkdir "`W'/plus"
capture mkdir "`W'/personal"
mata: assert(direxists(st_local("W") + "/plus"))
sysdir set PLUS "`W'/plus"
sysdir set PERSONAL "`W'/personal"
capture ado uninstall datamap
quietly net install datamap, from("`pkg_dir'") replace
discard
macro drop DATAMAP_DQ
global TC 0
global PASS 0
global FAIL 0
capture program drop _ft
program define _ft
    args rc desc
    global TC = $TC + 1
    if `rc' == 0 {
        global PASS = $PASS + 1
        display as result "PASS: `desc'"
    }
    else {
        global FAIL = $FAIL + 1
        display as error "FAIL (rc `rc'): `desc'"
    }
end

**# Helpers

* _rv_has file needle: local _has 1 when file holds needle (literal; {bq}
* stands for a backtick), else 0
capture program drop _rv_has
program define _rv_has
    args f needle
    mata: st_local("_h", strofreal(strpos(invtokens(cat(st_local("f"))', char(10)), subinstr(st_local("needle"), "{bq}", char(96))) > 0))
    c_local _has `_h'
end

local D "`W'/d"
capture mkdir "`D'"
cd "`D'"

**# F5 survey weight that is a date

capture noisily {
    clear
    quietly set obs 20
    generate int weight_date = td(12mar2019) + _n - 1
    format weight_date %td
    datamap, safe detect(survey) output("f5.md")
    * the Structure line exists, so the survey writer ran
    _rv_has "f5.md" "Survey weight {bq}weight_date{bq}"
    assert `_has' == 1
    foreach n in 21620 21639 21629 {
        _rv_has "f5.md" "`n'"
        assert `_has' == 0
    }
    datamap, safe autodetect output("f5a.md")
    _rv_has "f5a.md" "Survey weight {bq}weight_date{bq}"
    assert `_has' == 1
    foreach n in 21620 21639 21629 {
        _rv_has "f5a.md" "`n'"
        assert `_has' == 0
    }
    * datesafe alone withholds too
    datamap, datesafe detect(survey) output("f5d.md")
    foreach n in 21620 21639 21629 {
        _rv_has "f5d.md" "`n'"
        assert `_has' == 0
    }
}
_ft `=_rc' "F5 safe/datesafe: a date-formatted survey weight prints no raw date endpoints or mean (detect(survey), autodetect)"

capture noisily {
    clear
    quietly set obs 20
    generate double pweight = 1 + _n / 2
    datamap, safe detect(survey) output("f5b.md")
    _rv_has "f5b.md" "Survey weight {bq}pweight{bq}: range 1.5 to 11; mean "
    assert `_has' == 1
    * a non-safe date weight still reports a survey line
    clear
    quietly set obs 20
    generate int weight_date = td(12mar2019) + _n - 1
    format weight_date %td
    datamap, detect(survey) output("f5c.md")
    _rv_has "f5c.md" "Survey weight {bq}weight_date{bq}: range 2019/03/12 to 2019/03/31"
    assert `_has' == 1
    _rv_has "f5c.md" "21620"
    assert `_has' == 0
}
_ft `=_rc' "F5b control: a plain numeric weight keeps its range and mean under safe; unsafe date weight still gets a survey line"

**# F6 rare placeholder candidate under safe

capture noisily {
    clear
    quietly set obs 20
    generate x = cond(_n == 1, 97, 0)
    datamap, safe quality placeholders(97 98) output("f6.md") saving("f6.dta", replace)
    * the rare-level cell stays masked in the Variables table
    _rv_has "f6.md" "other values: suppressed (<5 each)"
    assert `_has' == 1
    * but no placeholder is named as a candidate
    _rv_has "f6.md" "97: suppressed"
    assert `_has' == 0
    _rv_has "f6.md" "98: "
    assert `_has' == 0
    preserve
    use "f6.dta", clear
    quietly count if strpos(candidates, "97") | strpos(candidates, "98")
    assert r(N) == 0
    restore
}
_ft `=_rc' "F6 safe: a placeholder found only in a cell below mincell() is named in neither the Candidates section nor saved candidates"

capture noisily {
    clear
    quietly set obs 20
    generate x = cond(_n <= 10, 97, 0)
    datamap, safe quality placeholders(97 98) output("f6c.md") saving("f6c.dta", replace)
    _rv_has "f6c.md" "- {bq}x{bq}: 97: 10 rows"
    assert `_has' == 1
    preserve
    use "f6c.dta", clear
    quietly count if candidates == "97: 10 rows"
    assert r(N) == 1
    restore
}
_ft `=_rc' "F6 control: a placeholder in a cell at or above mincell() is still reported with its count"

**# F7 mixed-case extensions in folder scans

capture noisily {
    clear
    quietly set obs 3
    generate a = _n
    capture mkdir "mixed"
    capture mkdir "mixed/sub"
    quietly save "mixed/first.dta", replace
    quietly save "mixed/second.Dta", replace
    quietly save "mixed/third.DTA", replace
    quietly save "mixed/sub/fourth.dTa", replace
    file open _fh using "mixed/notes.txt", write text replace
    file write _fh "not a dataset" _n
    file close _fh
    clear
    quietly set obs 1
    generate z = 1
    datamap, directory("mixed") output("f7.md")
    assert r(nfiles) == 3
    assert strpos(r(files), "mixed/second.Dta") > 0
    assert strpos(r(files), "mixed/first.dta") > 0
    assert strpos(r(files), "mixed/third.DTA") > 0
    assert strpos(r(files), "notes.txt") == 0
    _rv_has "f7.md" "second"
    assert `_has' == 1
    datamap, directory("mixed") recursive output("f7r.md")
    assert r(nfiles) == 4
    assert strpos(r(files), "mixed/second.Dta") > 0
    assert strpos(r(files), "mixed/sub/fourth.dTa") > 0
    _rv_has "f7r.md" "fourth"
    assert `_has' == 1
}
_ft `=_rc' "F7 directory() and recursive scans list .dta, .Dta, .DTA and .dTa datasets and still skip non-datasets"

capture noisily {
    clear
    quietly set obs 3
    generate a = _n
    capture mkdir "dollar"
    quietly save "dollar/only.dta", replace
    * a text file named no$te.txt: the scan lists every file now, so it
    * must be filtered before the $ guard sees it
    mata: _fh = fopen("dollar/no" + char(36) + "te.txt", "w"); fput(_fh, "x"); fclose(_fh)
    mata: assert(fileexists("dollar/no" + char(36) + "te.txt"))
    clear
    quietly set obs 1
    generate z = 1
    datamap, directory("dollar") output("f7b.md")
    assert r(nfiles) == 1
    assert r(files) == "dollar/only.dta"
    datamap, directory("dollar") recursive output("f7br.md")
    assert r(nfiles) == 1
    assert r(files) == "dollar/only.dta"
}
_ft `=_rc' "F7b a non-dataset file whose name holds a dollar sign is skipped by both scans, not refused"

**# F9 extended missing in sample rows

capture noisily {
    clear
    quietly set obs 4
    generate double y = cond(_n == 1, .a, cond(_n == 2, ., cond(_n == 3, .z, 5)))
    datamap, samples(4) mincell(0) output("f9.md")
    * row by row, in order: the cell value is the whole line
    mata: L = cat("f9.md"); k = selectindex(L :== "| y |"); st_local("k", strofreal(k[1]))
    mata: st_local("r1", L[`k' + 2]); st_local("r2", L[`k' + 3]); st_local("r3", L[`k' + 4]); st_local("r4", L[`k' + 5])
    assert `"`r1'"' == "| .a |"
    assert `"`r2'"' == "| . |"
    assert `"`r3'"' == "| .z |"
    assert `"`r4'"' == "| 5 |"
}
_ft `=_rc' "F9 sample rows show .a and .z as written; system missing stays . and values stay as is"

**# Cleanup

cd "`qa_dir'"
macro drop DATAMAP_DQ
sysdir set PLUS `"`_old_plus'"'
sysdir set PERSONAL `"`_old_personal'"'
discard
display as result "Results: $PASS/$TC passed, $FAIL failed"
display "RESULT: test_review_2026_11_30_datamap_reports tests=$TC pass=$PASS fail=$FAIL"
log close main
if $FAIL > 0 exit 1
