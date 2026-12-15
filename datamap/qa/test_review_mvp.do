*! test_review_mvp.do  2026/12/15
*! datamvp export safety, by-group writes, and plotted observations and patterns
*! Author: Timothy P Copeland, Karolinska Institutet
version 16.0
clear all
set more off
capture log close _all
log using "test_review_mvp.log", replace text
do _datamap_qa_install.do "`2'"
do _qa_state.do
local tests 0
local pass 0
local fail 0

capture program drop _mvp_review_data
program define _mvp_review_data
    version 16.0
    clear
    quietly set obs 20
    generate double arm = _n > 10
    generate double x = cond(_n <= 8 | inrange(_n, 11, 12), ., 1)
    generate double y = cond(missing(x), 1, .a)
    sort arm, stable
end

capture program drop _mvp_review_export
program define _mvp_review_export
    version 16.0
    assert _N == 2 & freq == 10 & percent == 50 & nmiss == 1
    assert pattern == cond(_n == 1, "+.", ".+")
    local label : data label
    local chars : char _dta[]
    assert "`label'" == "" & "`chars'" == ""
    capture quietly label list mvp_patient
    assert _rc == 111
end

capture program drop _mvp_review_bars
program define _mvp_review_bars, rclass
    version 16.0
    local bars
    forvalues k = 0/20 {
        capture serset set `k'
        if _rc continue
        preserve
        quietly serset use, clear
        quietly describe, varlist
        local y : word 1 of `r(varlist)'
        forvalues i = 1/`=_N' {
            if !missing(`y'[`i']) local bars `bars' `=`y'[`i']'
        }
        restore
    }
    return local bars "`bars'"
end

**# Safe pattern files and frames contain no source metadata

foreach dest in file frame {
    local ++tests
    capture noisily {
        _mvp_review_data
        char _dta[private] "Patient 1001"
        notes: Clinic 303
        label data "Identifier 101"
        label define mvp_patient 1 "Patient 555"
        label values x mvp_patient
        tempfile patterns original
        quietly save "`original'", replace
        local target `"`patterns'"'
        if "`dest'" == "frame" local target "mvp_patterns"
        qa_state_snapshot, tag(mvp_save)
        quietly datamvp x y, safe save("`target'")
        assert r(N) == 20 & r(N_patterns) == 2
        if "`dest'" == "frame" {
            frame mvp_patterns: _mvp_review_export
            frame mvp_patterns: assert c(filename) == ""
            frame drop mvp_patterns
        }
        else {
            preserve
            quietly use "`target'", clear
            _mvp_review_export
            restore
        }
        qa_state_compare, tag(mvp_save)
        local label : data label
        assert "`label'" == "Identifier 101"
    }
    if _rc {
        local ++fail
        display as error "FAIL: safe `dest' metadata"
        capture restore
        capture frame drop mvp_patterns
    }
    else local ++pass
}

**# Protect the on-disk input, including a spelling with a dot segment

foreach mode in direct alias {
    local ++tests
    capture noisily {
        _mvp_review_data
        tempfile input
        local source "`input'.dta"
        quietly save "`source'", replace
        quietly checksum "`source'"
        local before = r(checksum)
        local target "`source'"
        if "`mode'" == "alias" local target = subinstr("`source'", "/", "/./", 1)
        quietly replace x = 7 in 1
        capture noisily datamvp x y, save("`target'")
        local rc = _rc
        assert _N == 20 & x[1] == 7
        quietly checksum "`source'"
        assert r(checksum) == `before' & `rc' == 198
        quietly use "`source'", clear
        assert _N == 20 & missing(x[1])
    }
    if _rc {
        local ++fail
        display as error "FAIL: save() protecting the `mode' input path"
    }
    else local ++pass
    capture erase "`source'"
}

**# Protect input and pattern files from aliased graph destinations
foreach mode in parent graph collision passthrough {
    local ++tests
    capture noisily {
        _mvp_review_data
        tempfile base
        local dir "`base'_case"
        mkdir "`dir'"
        mkdir "`dir'/alias"
        local source "`dir'/source.dta"
        local dest "`dir'/out data.dta"
        quietly save "`source'", replace
        quietly checksum "`source'"
        local before = r(checksum)
        if "`mode'" == "parent" local request `"save("`dir'/alias/../source.dta")"'
        if "`mode'" == "graph" local request `"graph(bar) gsaving("`source'", replace) nodraw"'
        if "`mode'" == "collision" local request `"save("`dest'") graph(bar) gsaving("`dir'/alias/../out data.dta",replace) nodraw"'
        if "`mode'" == "passthrough" local request `"graph(bar) graphoptions(saving("`source'", replace)) nodraw"'
        capture noisily datamvp x y, `request'
        local rc = _rc
        quietly checksum "`source'"
        display "Input checksum before `before' after " r(checksum)
        assert r(checksum) == `before' & `rc' == 198
        confirm new file "`dest'"
        quietly use "`source'", clear
        assert _N == 20 & missing(x[1])
    }
    if _rc {
        local ++fail
        display as error "FAIL: file collision (`mode')"
    }
    else local ++pass
    capture erase "`source'"
    capture erase "`dest'"
    capture rmdir "`dir'/alias"
    capture rmdir "`dir'"
}

**# Distinct quoted destinations may contain spaces and commas
local ++tests
capture noisily {
    _mvp_review_data
    tempfile base
    local dest "`base' data.dta"
    local graph "`base' plot,one.gph"
    quietly datamvp x y, graph(bar) gsaving("`graph'", replace) save("`dest'") nodraw
    assert r(N) == 20 & r(N_patterns) == 2
    quietly graph use "`graph'", nodraw
    quietly use "`dest'", clear
    assert _N == 2 & freq == 10 & percent == 50
}
if _rc {
    local ++fail
    display as error "FAIL: distinct pattern and graph exports"
}
else local ++pass
capture erase "`dest'"
capture erase "`graph'"

**# Frame names must be a single name before the first drop

local ++tests
capture noisily {
    _mvp_review_data
    frame put x, into(mvp_a)
    frame put y, into(mvp_b)
    qa_state_snapshot, tag(mvp_multi)
    capture noisily datamvp x y, save("mvp_a mvp_b")
    local rc = _rc
    qa_state_compare, tag(mvp_multi)
    assert `rc' == 198
    frame mvp_a: assert _N == 20 & missing(x[1])
    frame mvp_b: assert _N == 20 & y[1] == 1
}
if _rc {
    local ++fail
    display as error "FAIL: multi-name save() preserves both frames"
}
else local ++pass
capture frame drop mvp_a
capture frame drop mvp_b

**# A single output target cannot represent several by-groups

foreach opt in save(mvp_by) gen(stub) graph passthrough {
    local ++tests
    capture noisily {
        _mvp_review_data
        frame put arm, into(mvp_by)
        tempfile gr
        local request "`opt'"
        if "`opt'" == "graph" local request `"graph(bar) gsav("`gr'", replace) nodraw"'
        if "`opt'" == "passthrough" local request `"graph(bar) graphoptions(sav("`gr'", replace)) nodraw"'
        qa_state_snapshot, tag(mvp_by)
        capture noisily by arm: datamvp x y, `request'
        local rc = _rc
        qa_state_compare, tag(mvp_by)
        assert `rc' == 198
        frame mvp_by: assert _N == 20 & arm == (_n > 10)
        confirm new variable stub_x
        confirm new file "`gr'"
        quietly by arm: datamvp x y
        assert r(N) == 10 & r(N_patterns) == 2
    }
    if _rc {
        local ++fail
        display as error "FAIL: by-group target `opt'"
    }
    else local ++pass
    capture frame drop mvp_by
}

**# The matrix's observation numbers follow the selected input rows

local ++tests
capture noisily {
    clear
    quietly set obs 12
    generate double x = cond(_n == 12, ., 1)
    serset clear
    quietly datamvp x if mod(_n, 2) == 0, graph(matrix) nodraw
    assert r(N) == 6 & r(N_incomplete) == 1
    serset set 0
    preserve
    quietly serset use, clear
    quietly describe, varlist
    local row : word 1 of `r(varlist)'
    assert _N == 1 & `row'[1] == 6
    restore
}
if _rc {
    local ++fail
    display as error "FAIL: matrix input order"
    capture restore
}
else local ++pass

**# Facets must not repeat one group's P1 across different group rankings

local ++tests
capture noisily {
    _mvp_review_data
    serset clear
    quietly datamvp x y, graph(patterns) gby(arm) top(1) nodraw
    _mvp_review_bars
    assert "`r(bars)'" == "8 8"
    forvalues k = 1/2 {
        assert `"`.Graph.graphs[`k'].note.text[1]'"' == "Patterns ranked within each group"
    }
}
if _rc {
    local ++fail
    display as error "FAIL: panel-specific pattern ranks"
}
else local ++pass

**# At the top(1) boundary both panels use the table's tie-break

local ++tests
capture noisily {
    _mvp_review_data
    quietly replace x = cond(mod(_n, 2), 1, .)
    quietly replace y = cond(mod(_n, 2), .a, 1)
    quietly datamvp x y, graph(patterns) gby(arm) top(1) nodraw
    assert r(N_patterns) == 2 & r(N_patterns_pooled) == 1
    forvalues k = 1/2 {
        assert `"`.Graph.graphs[`k'].note.text[1]'"' == "P1=+."
    }
}
if _rc {
    local ++fail
    display as error "FAIL: tied pattern ranks"
}
else local ++pass

**# The same table marker feeds the safe frame and unstratified graph

local ++tests
capture noisily {
    clear
    quietly set obs 32
    generate double x = cond(_n <= 6, ., 1)
    generate double y = cond(_n == 7, .z, 1)
    serset clear
    quietly datamvp x y, safe graph(patterns) save(mvp_show) nodraw
    assert r(N_patterns_pooled) == 2 & r(N_patterns) == 3
    frame mvp_show: assert _N == 1 & freq == 25 & pattern == "++"
    _mvp_review_bars
    assert "`r(bars)'" == "25"
    quietly datamvp x y, safe graph(patterns) save(mvp_show) mincell(40) nodraw
    assert r(N_patterns_pooled) == 3 & r(N_patterns) == 3
    frame mvp_show: assert _N == 0
}
if _rc {
    local ++fail
    display as error "FAIL: shared safe export and graph rows"
}
else local ++pass
capture frame drop mvp_show

**# Completely filtered or masked panels return the analysis without drawing

foreach opt in minmissing(2) mincell(20) {
    local ++tests
    capture noisily {
        _mvp_review_data
        serset clear
        quietly datamvp x y, safe graph(patterns) gby(arm) `opt' nodraw
        assert r(N) == 20 & r(N_patterns) == r(N_patterns_pooled)
        _mvp_review_bars
        assert "`r(bars)'" == ""
    }
    if _rc {
        local ++fail
        display as error "FAIL: no eligible panels with `opt'"
    }
    else local ++pass
}

**# Secondary suppression and filters apply to the graph as well as the table

foreach policy in maskrare minfreq(7) minmissing(1) maxmissing(0) {
    local ++tests
    capture noisily {
        clear
        quietly set obs 32
        generate double arm = _n > 16
        generate double x = cond(_n <= 6, ., 1)
        generate double y = cond(_n == 7, .z, 1)
        serset clear
        quietly datamvp x y, graph(patterns) gby(arm) `policy' nodraw
        if "`policy'" == "maskrare" assert r(N_patterns_pooled) == 2
        _mvp_review_bars
        local bars "`r(bars)'"
        if "`policy'" == "minmissing(1)" {
            assert inlist("`bars'", "6 1", "1 6")
        }
        else assert inlist("`bars'", "9 16", "16 9")
    }
    if _rc {
        local ++fail
        display as error "FAIL: faceted graph `policy' plotted `bars'"
    }
    else local ++pass
}

**# Preflight every destination against active QA files
foreach route in patterns graph {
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
            if "`route'" == "patterns" {
                capture noisily datamvp score, save("`path'")
                local rc = _rc
            }
            else {
                capture noisily datamvp score, save("`other'") graph(bar) gsaving("`path'", replace) nodraw
                local rc = _rc
            }
            quietly checksum "`path'"
            display "Input checksum before `before' after " r(checksum)
            assert r(checksum) == `before' & `rc' == 602
            confirm new file "`other'"
            assert _N == 20 & id == _n
            if "`target'" == "ledger" & "`route'" == "graph" {
                tempfile image
                quietly datamvp score, save("`other'") graph(bar) gsaving("`image'", replace) nodraw
                quietly graph use "`image'", nodraw
                quietly use "`other'", clear
                assert _N == 2 & freq == cond(pattern == ".", 8, 12)
            }
        }
        if _rc {
            local ++fail
            display as error "FAIL: `route' must leave the session `target' intact"
        }
        else local ++pass
        quietly dataqa set clear
        capture erase "`shard'"
        capture erase "`flow'"
    }
}

**# The native graph parser trims whitespace around a filename
foreach route in gsaving graphoptions {
    foreach target in ledger source patterns {
        local ++tests
        local here "`c(pwd)'"
        capture noisily {
            _mvp_review_data
            generate double id = _n
            tempfile root
            mkdir "`root'"
            quietly cd "`root'"
            foreach ext in dta gph {
                local path "main.`ext'"
                if "`target'" == "ledger" {
                    quietly dataqa set ledger("`path'") run(check)
                    quietly dataprobe, gatesonly isid(id) name(cohort)
                }
                else if "`target'" == "source" quietly save "`path'", replace
                else {
                    preserve
                    quietly save "`path'", replace
                    restore
                }
                local filename "`path'"
                if "`ext'" == "gph" local filename "main"
                local peer ""
                if "`target'" == "patterns" local peer `"save("`path'")"'
                quietly checksum "`path'"
                local before = r(checksum)
                foreach style in quoted plain padded {
                    local token "`filename'"
                    if "`style'" == "quoted" local token `""`filename'""'
                    if "`style'" == "padded" local token `""  `filename'  ""'
                    local request `"gsaving(  `token'  , replace)"'
                    if "`route'" == "graphoptions" local request `"graphoptions(saving(  `token'  , replace))"'
                    capture noisily datamvp x y, graph(bar) `request' `peer' nodraw
                    local rc = _rc
                    quietly checksum "`path'"
                    display "`route' `target' `ext' `style' rc=`rc' intact=" (r(checksum) == `before')
                    assert r(checksum) == `before' & `rc' == cond("`target'" == "ledger", 602, 198)
                }
                erase "`path'"
            }
        }
        if _rc {
            local ++fail
            display as error "FAIL: spaced `route' path against `target'"
        }
        else local ++pass
        quietly cd "`here'"
        quietly dataqa set clear
        capture erase "`root'/main.dta"
        capture erase "`root'/main.gph"
        capture rmdir "`root'"
    }
}

local qa_result "RESULT: test_review_mvp tests=`tests' pass=`pass' fail=`fail'"
include _qa_result.do
log close
if `fail' exit 1
