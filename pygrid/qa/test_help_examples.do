* test_help_examples.do - help-file examples run line by line as printed
* Covers: every example of pygrid.sthlp and pyattach.sthlp
*
* The example lines are read from the shipped .sthlp, never retyped here, so
* the help text itself is the input under test. Each printed line becomes one
* do-file line, and the do-file runs from an empty directory with only the
* installed package available.
*
* Run: cd pygrid/qa && stata-mp -b do test_help_examples.do

clear all
version 16.0
set varabbrev off

local qa_dir "`c(pwd)'"
if substr("`qa_dir'", -3, 3) != "/qa" {
    display as error "run test_help_examples.do from pygrid/qa"
    exit 198
}
local pkg_dir = substr("`qa_dir'", 1, strlen("`qa_dir'") - 3)

* Private PLUS/PERSONAL and an empty working directory. The caller's
* directories are restored before the verdict.
local old_plus "`c(sysdir_plus)'"
local old_personal "`c(sysdir_personal)'"
tempfile he_base he_do
* An earlier suite in the same session can leave directories under a reused
* tempfile name, so these directories carry their own tag and, if needed, a count.
local he_tag "`he_base'_he"
local he_k = 0
mata: st_local("he_taken", strofreal(direxists(st_local("he_tag") + "_plus") | direxists(st_local("he_tag") + "_personal") | direxists(st_local("he_tag") + "_run")))
while `he_taken' {
    local ++he_k
    local he_tag "`he_base'_he`he_k'"
    mata: st_local("he_taken", strofreal(direxists(st_local("he_tag") + "_plus") | direxists(st_local("he_tag") + "_personal") | direxists(st_local("he_tag") + "_run")))
}
local he_base "`he_tag'"
local he_run "`he_base'_run"
foreach d in plus personal run {
    mkdir "`he_base'_`d'"
}
sysdir set PLUS "`he_base'_plus"
sysdir set PERSONAL "`he_base'_personal"
quietly net install pygrid, from("`pkg_dir'") replace
discard

local test_count = 0
local pass_count = 0
local fail_count = 0

**# Example reader

mata:
// Text of one printed example line; "" when the line is not an example.
string scalar he_line(string scalar raw)
{
    string scalar s
    real scalar i

    s = raw
    if (substr(s, 1, 8) == "{phang2}") s = substr(s, 9, .)
    i = strpos(s, "{p_end}")
    if (i > 0) s = substr(s, 1, i - 1)
    if (substr(s, strlen(s), 1) != "}") return("")
    s = substr(s, 1, strlen(s) - 1)
    if (substr(s, 1, 7) == "{stata ") {
        i = strpos(s, char(34) + ":. ")
        return(i > 0 ? substr(s, i + 4, .) : "")
    }
    if (substr(s, 1, 5) != "{cmd:") return("")
    s = substr(s, 6, .)
    return(substr(s, 1, 2) == ". " ? substr(s, 3, .) : s)
}

// Write the example lines between two anchors to a do-file. The hook line is
// added after every completed command whose first line matches pattern.
void he_extract(string scalar src, string scalar dst, string scalar start,
    string scalar stop, string scalar pattern, string scalar hook)
{
    string colvector f
    string scalar s
    real scalar i, fh, on, hit, n

    f = cat(src)
    fh = fopen(dst, "rw")
    on = hit = n = 0
    for (i = 1; i <= rows(f); i++) {
        if (!on) {
            on = strpos(f[i], start) > 0
            continue
        }
        if (strpos(f[i], stop) > 0) {
            on = 2
            break
        }
        s = he_line(f[i])
        if (s == "") continue
        fput(fh, s)
        n++
        if (regexm(s, pattern)) hit = 1
        if (substr(s, strlen(s) - 2, 3) == "///") continue
        if (hit) fput(fh, hook)
        hit = 0
    }
    fclose(fh)
    if (on != 2) {
        errprintf("example anchors not found in %s\n", src)
        exit(111)
    }
    if (n == 0) {
        errprintf("no example lines between the anchors in %s\n", src)
        exit(2000)
    }
}
end

* Keep the named r() scalars of each hooked command as he_<k>_<name>.
capture program drop he_snap
program define he_snap
    version 16.0
    local k = scalar(he_k) + 1
    scalar he_k = `k'
    foreach s of global HE_KEEP {
        scalar he_`k'_`s' = r(`s')
    }
end

**# pygrid.sthlp calendar example

local ++test_count
capture noisily {
    quietly cd "`he_run'"
    clear
    scalar he_k = 0
    global HE_KEEP ""
    capture erase "`he_do'"
    mata: he_extract("`pkg_dir'/pygrid.sthlp", "`he_do'", "Calendar-year grid around", "Anniversary grid retaining", "^@", "")
    do "`he_do'"
    * 15jun2010-20mar2012 by hand: 200, 365 and 80 days.
    assert _N == 3
    sort rel_year
    assert rel_year[1] == -1 & rel_year[2] == 0 & rel_year[3] == 1
    assert index_date == mdy(1, 1, 2011)
    assert !missing(person_years[1], 200/365.25)
    assert reldif(person_years[1], 200/365.25) < 1e-12
    assert !missing(person_years[2], 365/365.25)
    assert reldif(person_years[2], 365/365.25) < 1e-12
    assert !missing(person_years[3], 80/365.25)
    assert reldif(person_years[3], 80/365.25) < 1e-12
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: pygrid.sthlp calendar example"
}
else {
    local ++fail_count
    display as error "FAIL: pygrid.sthlp calendar example (error `=_rc')"
}

**# pygrid.sthlp anniversary example

local ++test_count
capture noisily {
    quietly cd "`he_run'"
    clear
    scalar he_k = 0
    global HE_KEEP ""
    capture erase "`he_do'"
    mata: he_extract("`pkg_dir'/pygrid.sthlp", "`he_do'", "Anniversary grid retaining", "marker results", "^@", "")
    do "`he_do'"
    * Year widths are 365.25 days with whole-day boundaries, so the periods start
    * at days 0, 365 and 730 and the third stops before day 1095. The partial
    * fourth period is dropped.
    assert _N == 3
    quietly summarize person_years
    assert !missing(r(sum), 1095/365.25)
    assert reldif(r(sum), 1095/365.25) < 1e-12
    assert period_stop[3] == mdy(1, 1, 2010) + 1094
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: pygrid.sthlp anniversary example"
}
else {
    local ++fail_count
    display as error "FAIL: pygrid.sthlp anniversary example (error `=_rc')"
}

**# pyattach.sthlp example

local ++test_count
capture noisily {
    quietly cd "`he_run'"
    clear
    scalar he_k = 0
    global HE_KEEP ""
    capture erase "`he_do'"
    mata: he_extract("`pkg_dir'/pyattach.sthlp", "`he_do'", "Build a grid, attach", "marker results", "^@", "")
    do "`he_do'"
    assert _N == 2
    sort id
    assert visits[1] == 1 & visits[2] == 0
    assert total_cost[1] == 100 & total_cost[2] == 0
    assert !missing(visit_rate[1], 365.25/365)
    assert reldif(visit_rate[1], 365.25/365) < 1e-12 & visit_rate[2] == 0
}
if _rc == 0 {
    local ++pass_count
    display as result "PASS: pyattach.sthlp example"
}
else {
    local ++fail_count
    display as error "FAIL: pyattach.sthlp example (error `=_rc')"
}


**# Verdict

quietly cd "`qa_dir'"
macro drop HE_KEEP
sysdir set PLUS "`old_plus'"
sysdir set PERSONAL "`old_personal'"
discard

if `fail_count' > 0 display as error "SOME TESTS FAILED"
display "RESULT: test_help_examples tests=`test_count' pass=`pass_count' fail=`fail_count'"
if `fail_count' > 0 exit 1
