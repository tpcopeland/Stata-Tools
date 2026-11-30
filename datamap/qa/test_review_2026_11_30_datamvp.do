*! test_review_2026_11_30_datamvp.do  2026/11/30
*! datamvp: fixes from the 2026-11-30 external review (slice C)
*! Author: Timothy P Copeland, Karolinska Institutet
*
*   F10  a rejected `by: datamvp, safe` call on a %td group variable prints
*        no group header carrying the date (the check runs before any header)
*   F10b a by-group call on a digit-free numeric group still succeeds under
*        safe, and a date group without safe still prints its header
*   F10c safe from the session (dataqa set agent), and safe typed with
*        nomaskrare, are refused under by: before any group header too
*   F10d the onecall dispatch keeps r() (last group under by:, whole data
*        otherwise), if-restrictions per group, and literal macro text
*   F11  safe save() holds only the patterns the displayed table shows: with
*        top(1) one pattern row, not the three pooled-out patterns
*   F11b safe save() without top() still writes every pattern at or above
*        mincell, and plain maskrare save() stays unmasked
*   F11c safe save() applies the default 20-pattern cut of the table: 22
*        patterns of 5 rows each give a 20-row file matching the table
version 16.0
clear all
set more off
set linesize 255
capture log close _all
log using "test_review_2026_11_30_datamvp.log", replace text name(main)
local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
* restored before the RESULT line so a runner's install sandbox stays in force
local _old_plus : sysdir PLUS
local _old_personal : sysdir PERSONAL
tempfile base
local W "`base'_r1130"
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
* bait: a wrongly expanded global R1130 shows up as EXPANDED
global R1130 "EXPANDED"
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

**# F10 rejected by: datamvp, safe prints no protected date

capture noisily {
    clear
    quietly set obs 30
    generate double day = mdy(3, 12, 2019) + (_n > 15)
    format day %td
    generate x = .
    generate y = .
    quietly replace x = 1 if _n <= 15
    capture log close t10
    quietly log using "f10.txt", text replace name(t10)
    capture noisily bysort day: datamvp x y, safe
    local _rc10 = _rc
    quietly log close t10
    assert `_rc10' == 198
    _rv_has "f10.txt" "12mar2019"
    assert `_has' == 0
    _rv_has "f10.txt" "13mar2019"
    assert `_has' == 0
    * the refusal itself is still reported
    _rv_has "f10.txt" "safe: a group variable"
    assert `_has' == 1
}
_ft `=_rc' "F10 rejected by-date safe call prints no group header with the date, and still reports the refusal r(198)"

**# F10b positive controls

capture noisily {
    clear
    quietly set obs 30
    generate byte grp = 1 + (_n > 15)
    generate double day = mdy(3, 12, 2019) + (_n > 15)
    format day %td
    generate x = .
    generate y = .
    quietly replace x = 1 if _n <= 15
    quietly replace y = 1 if _n <= 8 | _n > 20
    capture log close t10b
    quietly log using "f10b.txt", text replace name(t10b)
    capture noisily bysort grp: datamvp x y, safe
    local _rc_a = _rc
    capture noisily bysort day: datamvp x y
    local _rc_b = _rc
    quietly log close t10b
    assert `_rc_a' == 0
    assert `_rc_b' == 0
    _rv_has "f10b.txt" "-> grp = 1"
    assert `_has' == 1
    _rv_has "f10b.txt" "-> day = 12mar2019"
    assert `_has' == 1
}
_ft `=_rc' "F10b safe by-group on a digit-free numeric group runs and prints its header; a date group without safe still runs"

**# F10c session safe and nomaskrare under by: refused before the header

capture noisily {
    clear
    quietly set obs 30
    generate double day = mdy(3, 12, 2019) + (_n > 15)
    format day %td
    generate x = cond(_n <= 15, ., 1)
    generate y = cond(_n >= 20, ., 1)
    sort day
    quietly dataqa set agent
    capture log close t10c
    quietly log using "f10c.txt", text replace name(t10c)
    capture noisily by day: datamvp x y
    local _rc_a = _rc
    capture noisily by day: datamvp x y, nomaskrare
    local _rc_b = _rc
    capture noisily by day: datamvp x y, safe nomaskrare
    local _rc_c = _rc
    quietly log close t10c
    quietly dataqa set clear
    assert `_rc_a' == 198
    assert `_rc_b' == 198
    assert `_rc_c' == 198
    _rv_has "f10c.txt" "12mar2019"
    assert `_has' == 0
    _rv_has "f10c.txt" "-> day"
    assert `_has' == 0
    _rv_has "f10c.txt" "safe: a group variable"
    assert `_has' == 1
    _rv_has "f10c.txt" "safe cannot be combined with nomaskrare"
    assert `_has' == 1
}
local _rc10c = _rc
capture quietly dataqa set clear
macro drop DATAMAP_DQ
_ft `_rc10c' "F10c session safe and safe+nomaskrare under by: on a date are refused with no group header"

**# F10d onecall dispatch keeps r(), if, and literal macro text

capture noisily {
    clear
    quietly set obs 30
    generate byte grp = 1 + (_n > 15)
    generate x = cond(_n <= 10, ., 1)
    generate y = cond(_n >= 20, ., 1)
    sort grp
    * by: r() is the last group's; if restricts within each group
    quietly by grp: datamvp x y if _n > 2
    assert !missing(r(N)) & r(N) == 15
    assert !missing(r(N_incomplete)) & r(N_incomplete) == 11
    quietly by grp: datamvp x y if _n > 5 & _n < 25
    assert !missing(r(N)) & r(N) == 9
    * no by: r() covers the whole data
    quietly datamvp x y
    assert !missing(r(N)) & r(N) == 30
    assert !missing(r(N_patterns)) & r(N_patterns) == 3
    * a literal dollar-global in a title is not expanded on the way through
    quietly datamvp x y, graph(bar) title(`"cost \$R1130"') nodraw gname(_g10d)
    assert !missing(r(N)) & r(N) == 30
    capture log close t10d
    quietly log using "f10d.txt", text replace name(t10d)
    graph describe _g10d
    quietly log close t10d
    _rv_has "f10d.txt" "R1130"
    assert `_has' == 1
    _rv_has "f10d.txt" "EXPANDED"
    assert `_has' == 0
    capture graph drop _g10d
}
_ft `=_rc' "F10d by: and plain calls keep r(), per-group if, and literal macro text through the dispatch"

**# F11 safe save() holds only the displayed patterns

capture noisily {
    clear
    quietly set obs 30
    generate x = .
    generate y = .
    quietly replace x = 1 if _n <= 25
    quietly replace y = 1 if _n <= 15 | _n > 25
    datamvp x y, safe top(1) save("masked.dta")
    use "masked.dta", clear
    * the table shows one pattern (freq 15) and an aggregate
    assert _N == 1
    assert freq[1] == 15
    assert !missing(freq[1])
    capture confirm variable cumpct
    assert _rc != 0
    count if freq == 10 | freq == 5
    assert r(N) == 0
}
_ft `=_rc' "F11 safe top(1) save() writes the one displayed pattern, not the patterns pooled out of the table"

**# F11b controls

capture noisily {
    clear
    quietly set obs 30
    generate x = .
    generate y = .
    quietly replace x = 1 if _n <= 25
    quietly replace y = 1 if _n <= 15 | _n > 25
    datamvp x y, safe save("allpat.dta")
    use "allpat.dta", clear
    assert _N == 3
    quietly summarize freq
    assert !missing(r(sum)) & r(sum) == 30
    * plain maskrare is documented as unmasked in the file
    clear
    quietly set obs 30
    generate x = .
    generate y = .
    quietly replace x = 1 if _n <= 25
    quietly replace y = 1 if _n <= 15 | _n > 25
    datamvp x y, maskrare top(1) save("plain.dta")
    use "plain.dta", clear
    assert _N == 3
}
_ft `=_rc' "F11b safe save() without top() keeps all three patterns at or above mincell; maskrare alone save() stays unmasked"

**# F11c default top-20 cut applies to the safe file

capture noisily {
    clear
    * 22 distinct patterns over 5 variables, 5 rows each, decreasing size
    * order fixed by adding one extra row to the first 20 (6 rows each)
    quietly set obs 130
    generate long id = _n
    generate int p = .
    quietly replace p = ceil(_n / 6) if _n <= 120
    quietly replace p = 20 + ceil((_n - 120) / 5) if _n > 120
    forvalues j = 1/5 {
        generate v`j' = cond(mod(floor(p / 2^(`j' - 1)), 2) == 1, ., 1)
    }
    quietly levelsof p
    assert r(r) == 22
    drop id p
    capture log close t11c
    quietly log using "f11c.txt", text replace name(t11c)
    datamvp v1-v5, safe save("top20.dta")
    quietly log close t11c
    use "top20.dta", clear
    assert _N == 20
    quietly count if freq == 6
    assert r(N) == 20
    quietly count if freq < 6
    assert r(N) == 0
    capture confirm variable cumpct
    assert _rc != 0
    * the table pooled the other two (10 rows) into one aggregate row
    _rv_has "f11c.txt" "other patterns (beyond top 20"
    assert `_has' == 1
}
_ft `=_rc' "F11c safe save() applies the table's default top-20 cut: 20 rows, the pooled two left out"

**# Cleanup

cd "`qa_dir'"
macro drop DATAMAP_DQ
macro drop R1130
sysdir set PLUS `"`_old_plus'"'
sysdir set PERSONAL `"`_old_personal'"'
discard
display as result "Results: $PASS/$TC passed, $FAIL failed"
display "RESULT: test_review_2026_11_30_datamvp tests=$TC pass=$PASS fail=$FAIL"
log close main
if $FAIL > 0 exit 1
