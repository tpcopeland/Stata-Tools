*! test_review_map.do  2026/12/15
*! Check datamap disclosure, classification, Unicode names and file protection.
*! Author: Timothy P Copeland, Karolinska Institutet

version 16.0
clear all
set more off
set linesize 255
capture log close _all
log using "test_review_map.log", text replace name(main)
local pkg_dir = regexr("`c(pwd)'", "/qa$", "")
do _datamap_qa_install.do "`2'"
do _qa_md.do
do _qa_hostile.do
do _qa_state.do
macro drop DATAMAP_DQ

local tests 0
local fail 0

**# Safe must apply maxcat() to text even when categorical() is explicit
capture noisily {
    clear
    quietly set obs 18
    generate strL town = cond(_n <= 6, "Marble", cond(_n <= 12, "Slate", "Quartz"))
    generate double x = _n
    generate double y = mod(_n, 3)
    quietly regress x y
    matrix review_matrix = (2, 20)
    scalar review_scalar = 12
    tempfile md
    qa_state_snapshot, tag(map_ok)
    datamap town, categorical(town) maxcat(2) maxfreq(4) safe output("`md'")
    qa_state_compare, tag(map_ok)
    type "`md'"
    foreach token in Marble Slate Quartz {
        qa_md_contains using "`md'", needle("`token'")
        assert r(found) == 0
    }
    qa_md_rows using "`md'", var(town) cell("3 distinct; frequencies withheld (safe)")
    assert r(n) == 1
    foreach opts in "safe maxcat(3)" "maxcat(2)" {
        datamap town, categorical(town) maxfreq(4) `opts' output("`md'")
        qa_md_contains using "`md'", needle("Marble")
        assert r(found) == 1
    }
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: safe maxcat() on categorical text (rc=`rc')"
}
else display as result "PASS: safe maxcat() on categorical text"

**# A suppressed or numeric digit-bearing value still triggers datesafe
capture noisily {
    clear
    quietly set obs 18
    qa_hostile_strings
    generate strL raw = "Somewhere"
    mata: st_sstore(1, "raw", st_global("QA_HS_UNICODE"))
    generate strL mixed = cond(_n <= 7, "2018", "Elsewhere")
    tempfile md
    foreach opts in safe datesafe {
        datamap, `opts' output("`md'")
        type "`md'"
        foreach token in Somewhere Elsewhere {
            qa_md_contains using "`md'", needle("`token'")
            assert r(found) == 0
        }
        qa_md_contains using "`md'", needle("values withheld (datesafe)")
        assert r(n) == 2
    }
    datamap, output("`md'")
    foreach token in Somewhere Elsewhere {
        qa_md_contains using "`md'", needle("`token'")
        assert r(found) == 1
    }
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: datesafe on unlisted digits (rc=`rc')"
}
else display as result "PASS: datesafe on unlisted digits"

**# No nonnumeric token reaches mincell(), leaving no listed values to mask
foreach opts in safe datesafe {
    capture noisily {
        clear
        quietly set obs 20
        generate str20 mixed = cond(_n == 1, "raretext", "2008")
        generate strL code = cond(_n == 1, "2B", "2008")
        tempfile md table
        datamap, `opts' output("`md'") saving("`table'.dta", replace)
        assert r(n_string) == 2
        qa_md_contains using "`md'", needle("numeric text suppressed (complementary)")
        assert r(n) == 2
        foreach val in raretext 2B 2008 {
            qa_md_contains using "`md'", needle("`val")
            assert r(found) == 0
        }
        use "`table'.dta", clear
        assert _N == 2 & numeric_n == .s & numeric_pct == .s
    }
    local rc = _rc
    capture erase "`table'.dta"
    local ++tests
    if `rc' {
        local ++fail
        display as error "FAIL: `opts' with no listed nonnumeric tokens (rc=`rc')"
    }
    else display as result "PASS: `opts' with no listed nonnumeric tokens"
}

**# Variable names are up to 32 characters, potentially more than 32 bytes
capture noisily {
    qa_hostile_names, clear
    local prefix = "ääääääääääääääää"
    local first "`prefix'a"
    local second "`prefix'b"
    generate byte `first' = _n <= 5
    generate byte `second' = _n <= 12
    label define `first' 1 "Active"
    label values `first' `first'
    tempfile md table
    datamap, output("`md'") saving("`table'.dta", replace)
    type "`md'"
    qa_md_levels using "`md'", var(`first') expect(0:15 1:5)
    assert r(ok) == 1
    qa_md_levels using "`md'", var(`second') expect(0:8 1:12)
    assert r(ok) == 1
    use "`table'.dta", clear
    isid variable
    assert _N == 6
    assert variable[5] == "`first'" & variable[6] == "`second'"
    assert value_label[5] == "`first'"
}
local rc = _rc
capture erase "`table'.dta"
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: variable identities across UTF-8 byte 32 (rc=`rc')"
}
else display as result "PASS: variable identities across UTF-8 byte 32"

**# The shared classifier must also preserve the name on its binary route
capture noisily {
    clear
    quietly set obs 10
    local prefix "ääääääääääääääää"
    generate byte `prefix'a = _n
    generate byte `prefix'b = _n
    tempfile classes
    _datamap_classify using "`classes'", loaded saving("`classes'") exclude(`prefix'a)
    use "`classes'", clear
    list varname classification, noobs
    isid varname
    assert _N == 2
    assert varname[1] == "`prefix'a" & classification[1] == "excluded"
    assert varname[2] == "`prefix'b" & classification[2] == "categorical"
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: shared classifier UTF-8 variable names (rc=`rc')"
}
else display as result "PASS: shared classifier UTF-8 variable names"

**# The report and saved metadata must not replace the file in memory
foreach mode in report metadata parent other_report other_metadata {
    capture noisily {
        clear
        quietly set obs 9
        generate double marker = 50 + _n
        tempfile base md
        local src "`base'.dta"
        quietly save "`src'", replace
        quietly checksum "`src'"
        local before = r(checksum)
        tempfile other
        if inlist("`mode'", "other_report", "other_metadata") {
            quietly copy "`src'" "`other'.dta", replace
            quietly replace marker = 999 in 1
            if "`mode'" == "other_report" {
                capture noisily datamap, single("`other'.dta") output("`src'")
                local err = _rc
            }
            else {
                capture noisily datamap, single("`other'.dta") saving("`src'", replace) output("`md'")
                local err = _rc
            }
            assert marker[1] == 999
        }
        else if "`mode'" == "parent" {
            mkdir "`base'_sub"
            local leaf = regexr("`src'", "^.*/", "")
            capture noisily datamap, output("`base'_sub/../`leaf'")
            local err = _rc
        }
        else if "`mode'" == "report" {
            capture noisily datamap, output("`src'")
            local err = _rc
        }
        else {
            capture noisily datamap, saving("`src'", replace) output("`md'")
            local err = _rc
        }
        quietly checksum "`src'"
        display "Input checksum before `before' after " r(checksum)
        assert r(checksum) == `before'
        assert `err' == 198
        confirm new file "`md'"
        use "`src'", clear
        assert _N == 9 & marker == 50 + _n
    }
    local rc = _rc
    capture erase "`src'"
    capture erase "`other'.dta"
    capture rmdir "`base'_sub"
    local ++tests
    if `rc' {
        local ++fail
        display as error "FAIL: memory input and `mode' destination collision (rc=`rc')"
    }
    else display as result "PASS: memory input and `mode' destination collision"
}

**# An explicitly classified date can feed a detector outside the varlist
capture noisily {
    clear
    quietly set obs 14
    generate double x = _n
    generate long followup = 21345 + _n
    tempfile md
    foreach opts in safe datesafe {
        datamap x, survivalvars(followup) date(follow*) `opts' output("`md'")
        assert r(n_date) == 0
        type "`md'"
        qa_md_contains using "`md'", needle("Survival time variables")
        assert r(found) == 1
        qa_md_contains using "`md'", needle("range:")
        assert r(found) == 0
    }
    datamap x, survivalvars(followup) date(follow*) output("`md'")
    qa_md_contains using "`md'", needle("range:")
    assert r(found) == 1
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: survival detector outside the date varlist (rc=`rc')"
}
else display as result "PASS: survival detector outside the date varlist"

**# Candidate counts need their own complements without a frequency table
capture noisily {
    clear
    quietly set obs 20
    generate byte q = cond(_n <= 12, 97, cond(_n <= 19, 98, 99))
    generate long when = cond(_n <= 19, 0, mdy(1,1,1900))
    format when %td
    tempfile md table
    datamap, nofreq safe quality placeholders(97 98 99) output("`md'") saving("`table'.dta", replace)
    type "`md'"
    qa_md_contains using "`md'", needle("97: 12 rows; 98: suppressed (complementary)")
    assert r(found) == 1
    qa_md_contains using "`md'", needle("; 99:")
    assert r(found) == 0
    preserve
    use "`table'.dta", clear
    assert candidates[1] == "97: 12 rows; 98: suppressed (complementary)"
    restore
    datamap, nofreq quality placeholders(97 98) output("`md'")
    qa_md_contains using "`md'", needle("98: suppressed (complementary)")
    assert r(found) == 1
    qa_md_contains using "`md'", needle("1960/01/01: suppressed (complementary)")
    assert r(found) == 1
    datamap, nofreq quality placeholders(97 98) mincell(0) output("`md'")
    qa_md_contains using "`md'", needle("97: 12 rows; 98: 7 rows")
    assert r(found) == 1
}
local rc = _rc
capture erase "`table'.dta"
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: complementary suppression without a level table (rc=`rc')"
}
else display as result "PASS: complementary suppression without a level table"

**# A padding count must not expose the lone unpadded observation
capture noisily {
    clear
    quietly set obs 20
    generate str10 token = cond(_n == 1, "other", " padded")
    tempfile md table
    datamap, safe output("`md'") saving("`table'.dta", replace)
    type "`md'"
    qa_md_contains using "`md'", needle("leading or trailing spaces suppressed (complementary)")
    assert r(found) == 1
    use "`table'.dta", clear
    assert _N == 1 & padded_n == .s
}
local rc = _rc
capture erase "`table'.dta"
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: padding count complement (rc=`rc')"
}
else display as result "PASS: padding count complement"

**# Placeholder tokens that become the same stored float share one count
capture noisily {
    clear
    quietly set obs 20
    generate float score = cond(_n <= 12, 99.9, 0)
    tempfile md table
    datamap, quality placeholders(99.9 99.900001) output("`md'") saving("`table'.dta", replace)
    type "`md'"
    use "`table'.dta", clear
    assert _N == 1 & candidates == "99.9: 12 rows"
}
local rc = _rc
capture erase "`table'.dta"
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: distinct placeholder counts at storage precision (rc=`rc')"
}
else display as result "PASS: distinct placeholder counts at storage precision"

**# Sample rows must honor datesafe for text dates too
capture noisily {
    clear
    quietly set obs 20
    generate strL visit = cond(_n <= 10, "2019-04-15", "2019-04-16")
    generate strL code = cond(_n <= 10, "West", "East")
    tempfile md
    datamap, datesafe samples(1) output("`md'")
    type "`md'"
    qa_md_contains using "`md'", needle("2019-04-15")
    assert r(found) == 0
    qa_md_contains using "`md'", needle("| [DATE SUPPRESSED] | West |")
    assert r(found) == 1
    datamap, samples(1) output("`md'")
    qa_md_contains using "`md'", needle("| 2019-04-15 | West |")
    assert r(found) == 1
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: datesafe on text sample rows (rc=`rc')"
}
else display as result "PASS: datesafe on text sample rows"

**# A plain numeric day forced to date must follow dateformat() everywhere
capture noisily {
    clear
    quietly set obs 10
    generate long followup = td(01jan2020) + _n - 1
    local fmt : format followup
    tempfile md
    datamap, date(followup) dateformat(%tdCCYY-NN-DD) samples(1) ///
        survivalvars(followup) output("`md'")
    type "`md'"
    qa_md_contains using "`md'", needle("2020-01-01 to 2020-01-10")
    assert r(n) == 2
    qa_md_contains using "`md'", needle("| 2020-01-01 |")
    assert r(found) == 1
    assert "`: format followup'" == "`fmt'"
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: dateformat() on explicitly classified days (rc=`rc')"
}
else display as result "PASS: dateformat() on explicitly classified days"

**# Empty removed options fail before an output is written
capture noisily {
    clear
    quietly set obs 12
    generate double x = _n
    generate double y = mod(_n, 3)
    quietly regress y x
    matrix review_matrix = (2, 20)
    scalar review_scalar = 12
    tempfile md
    foreach opt in format() datevars() f() datev() {
        qa_state_snapshot, tag(map_error)
        capture noisily datamap, `opt' output("`md'")
        local err = _rc
        qa_state_compare, tag(map_error)
        assert `err' == 198
        confirm new file "`md'"
    }
}
local rc = _rc
local ++tests
if `rc' {
    local ++fail
    display as error "FAIL: empty removed options (rc=`rc')"
}
else display as result "PASS: empty removed options"

**# Preflight every destination against active QA files
foreach route in report metadata {
    foreach target in ledger baseline shard flow {
        local ++tests
        capture noisily {
            clear
            quietly set obs 20
            generate double id = _n
            generate double score = cond(_n <= 8, .a, 1)
            tempfile ledger baseline other
            quietly dataqa set ledger("`ledger'") run(before)
            quietly dataprobe, gatesonly isid(id) name(cohort)
            copy "`ledger'" "`baseline'"
            quietly dataqa set ledger("`ledger'") run(now) worker(A) ///
                baseline(before) baseledger("`baseline'")
            local shard "`r(shard)'"
            quietly dataprobe, gatesonly isid(id) name(cohort)
            quietly dataqa flow step all, id(id)
            local flow "`r(flowfile)'"
            local path "``target''"
            quietly checksum "`path'"
            local before = r(checksum)
            if "`route'" == "report" {
                capture noisily datamap score, safe output("`path'")
                local rc = _rc
            }
            else {
                capture noisily datamap score, output("`other'") saving("`path'", replace)
                local rc = _rc
            }
            quietly checksum "`path'"
            display "Input checksum before `before' after " r(checksum)
            assert r(checksum) == `before' & `rc' == 602
            confirm new file "`other'"
            assert _N == 20 & id == _n
            if "`target'" == "ledger" & "`route'" == "report" {
                tempfile metadata
                quietly datamap score, output("`other'") saving("`metadata'", replace)
                qa_md_contains using "`other'", needle("score")
                assert r(found) == 1
                quietly use "`metadata'", clear
                assert _N == 1 & variable == "score" & missing == 8
            }
        }
        if _rc {
            local ++fail
            display as error "FAIL: `route' must leave the session `target' intact"
        }
        else display as result "PASS: `route' protects the session `target'"
        quietly dataqa set clear
        capture erase "`shard'"
        capture erase "`flow'"
    }
}

local pass = `tests' - `fail'
local qa_result "RESULT: test_review_map tests=`tests' pass=`pass' fail=`fail'"
include _qa_result.do
log close main
if `fail' exit 1
