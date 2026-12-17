*! run_all.do Version 2.1.0  2026/12/15
*! Curated lane runner for the datamap QA suite
*! Author: Timothy P Copeland, Karolinska Institutet

clear all
set varabbrev off
version 16.0

args mode shard extra
if "`mode'" == "" local mode "full"
if "`extra'" != "" {
    display as error "usage: run_all.do [lane [k:n]]"
    exit 198
}
if !inlist("`mode'", "quick", "core", "full", "benchmark") {
    display as error "lane must be quick, core, full, or benchmark"
    exit 198
}

local qa_dir "`c(pwd)'"
local pkg_dir "`qa_dir'/.."

local quick_suites ///
    test_datamap.do ///
    test_datamap_errors.do ///
    test_datamap_markdown_dictionary.do ///
    test_datamap_v200_removed.do ///
    test_dataprobe.do ///
    test_dataprobe_gates.do ///
    test_dataqa.do ///
    test_datamvp.do ///
    test_regressions.do ///
    test_datamap_documentation_examples.do ///
    test_help_render.do ///
    test_datamap_v168.do ///
    test_datamap_v169.do ///
    test_datamap_v171.do ///
    test_datamap_v180.do ///
    test_datamap_v182.do ///
    test_dataprobe_v190_groupstat.do ///
    test_dataprobe_v190_coverage.do ///
    test_dataqa_v190.do ///
    test_dataqa_v190_collect.do ///
    test_dataprobe_v190_byrule.do ///
    test_dataprobe_v190_smallcells.do ///
    test_dataqa_v190_defaults.do ///
    test_dataprobe_v190_groupfreq.do ///
    test_dataqa_v190_groupkeys.do ///
    test_dataprobe_v190_hostile.do ///
    test_datamap_v190_review.do ///
    test_datamap_quoting_linebreaks.do ///
    test_datamap_v193.do ///
    test_datamap_v1101.do ///
    test_datamap_v1103.do ///
    test_datamap_v1103r2.do ///
    test_dataprobe_v1103r2.do ///
    test_datamap_v1104.do ///
    test_dataprobe_v1105.do ///
    test_datamvp_graph_text.do ///
    test_profile_lifecycle.do ///
    test_review_map.do ///
    test_review_probe.do ///
    test_review_dataqa.do ///
    test_review_mvp.do ///
    test_review_dictionary.do ///
    test_review_checks.do ///
    test_review_runs.do ///
    test_review_missing.do

local core_suites ///
    validation_datamap_precision.do validation_dataqa_writer_precision.do ///
    validation_datamap_fixture_contract.do validation_datamap_fixture_primitives.do test_datamap_fixture_domains.do test_datamap_fixture_option_strings.do test_datamvp_fixture_groupgap.do test_datamvp_fixture_reshape_state.do test_datamap_fixture_files.do test_dataprobe_fixture_ledger_quotes.do validation_datamap_markdown_contract.do validation_dataqa_fixture_contract.do test_dataqa_fixture_state.do test_datamvp_fixture_state.do ///
    `quick_suites' ///
    test_datamap_bugfixes.do ///
    test_datamap_paths.do ///
    test_datamap_float_format.do ///
    test_datamap_golden.do ///
    test_datamap_privacy.do ///
    test_datamap_v2.do ///
    test_datamap_v11.do ///
    test_datamap_v15.do ///
    test_datamap_v152.do ///
    test_datamap_v154.do ///
    test_datamap_v160.do ///
    test_datamvp_labels.do ///
    test_datamvp_oracle.do ///
    test_dataprobe_v1106.do ///
    test_datamap_v1106.do ///
    test_datamap_v200_collector.do ///
    test_datamap_v200_collector_limits.do ///
    test_datamap_v200_render_fixes.do ///
    test_datamap_v200_content.do ///
    test_datamap_v200_link.do ///
    test_datamap_v200_content_qa.do ///
    test_datamap_v200_link_qa.do ///
    test_datamap_v200_upgrade.do ///
    test_dataprobe_v200_diff.do ///
    test_dataprobe_v200.do ///
    test_datamap_v200_safe.do ///
    test_datamap_v200_leftovers.do ///
    test_datamap_v210_dataqa_core.do ///
    test_datamap_v210_by_engine.do ///
    test_datamap_v210_coverage.do ///
    test_datamap_v210_disclosure.do ///
    test_datamap_v210_groupexpr.do ///
    test_datamap_v210_flowshards.do ///
    test_datamap_v210_keyset_window.do ///
    test_datamap_v210_safety.do ///
    test_datamap_v210_final.do ///
    test_datamap_v210_final_fixes.do ///
    test_review_2026_11_17_dataprobe.do ///
    test_review_2026_11_17_datamap.do ///
    test_review_2026_11_17_datamvp_dataqa.do ///
    test_review_2026_11_30_datamap_outputs.do ///
    test_review_2026_11_30_datamap_reports.do ///
    test_review_2026_11_30_datamvp.do ///
    test_review_2026_11_30_dataqa_dataprobe.do ///
    test_review_2026_11_30_followup.do ///
    test_datamap_v214_empty_bounds.do ///
    test_datamap_v215_empty_options.do ///
    validation_datamap.do ///
    validation_datamvp.do

* timing on a 1M-row file; never part of quick, core, or full
local benchmark_suites ///
    benchmark_gatesonly.do ///
    benchmark_study.do ///
    benchmark_dataqa_ledger.do

local suites "`core_suites'"
if "`mode'" == "quick" local suites "`quick_suites'"
if "`mode'" == "benchmark" local suites "`benchmark_suites'"

* Optional k:n partition. Keep the two dominant stress workloads apart.
* With two workers, give the longer search fewer of the ordinary suites.
* Extra workers share the ordinary suites in lane order.
local lane_total : word count `suites'
local distinct : list uniq suites
if `: word count `distinct'' != `lane_total' {
    display as error "duplicate suite in `mode' lane"
    exit 198
}
if "`shard'" != "" {
    if !regexm("`shard'", "^([1-9][0-9]*):([1-9][0-9]*)$") error 198
    local k = real(regexs(1))
    local n = real(regexs(2))
    if `k' > `n' | `n' > `lane_total' error 198
    local search test_dataprobe_v1106.do
    local ledger test_datamap_v210_dataqa_core.do
    local split = `n' > 1 & (`: list search in suites') & (`: list ledger in suites')
    local selected ""
    local index = 0
    foreach suite of local suites {
        if `split' & "`suite'" == "`search'" local worker = 1
        else if `split' & "`suite'" == "`ledger'" local worker = 2
        else {
            if !`split' local worker = 1 + mod(`index', `n')
            else if `n' == 2 local worker = cond(mod(`index', 3) == 0, 1, 2)
            else local worker = 3 + mod(`index', `n' - 2)
            * The example suite took 14s in a 302s/330s split. Move only
            * this suite, keeping every subsequent assignment stable.
            if `split' & `n' == 2 & "`suite'" == "test_datamap_documentation_examples.do" local worker = 1
            local ++index
        }
        if `worker' == `k' local selected "`selected' `suite'"
    }
    local suites : list retokenize selected
    local count : word count `suites'
    display "SHARD: `shard' lane=`mode' lane_total=`lane_total' count=`count'"
    foreach suite of local suites {
        display "SHARD_FILE: `suite'"
    }
}

* One install per lane. Argument 1 remains available to standalone benchmarks.
* Check every installed program, including helpers a later suite may need.
tempname manifest
file open `manifest' using "`pkg_dir'/datamap.pkg", read text
file read `manifest' line
local programs ""
while r(eof) == 0 {
    if regexm("`macval(line)'", "^[fF] +([a-zA-Z0-9_]+[.]ado) *$") {
        local programs "`programs' `=regexs(1)'"
    }
    file read `manifest' line
}
file close `manifest'
if "`programs'" == "" error 601

local old_plus : sysdir PLUS
local old_personal : sysdir PERSONAL
local old_adopath `"$S_ADO"'
local taken 1
while `taken' {
    tempfile sandbox_base
    mata: st_local("taken", strofreal(direxists(st_local("sandbox_base") + "_plus") | direxists(st_local("sandbox_base") + "_personal")))
}
local sandbox_plus "`sandbox_base'_plus/"
local sandbox_personal "`sandbox_base'_personal/"
mkdir "`sandbox_plus'"
mkdir "`sandbox_personal'"
sysdir set PLUS "`sandbox_plus'"
sysdir set PERSONAL "`sandbox_personal'"

local suite_count : word count `suites'
local suite_pass = 0
capture ado uninstall datamap
capture noisily net install datamap, from("`pkg_dir'") replace
local install_rc = _rc
if `install_rc' {
    display as error "datamap local install failed with rc `install_rc'"
}
else {
    foreach suite of local suites {
        local qa_receipt ""
        local started = clock(c(current_date) + " " + c(current_time), "DMYhms")
        capture noisily do "`qa_dir'/`suite'" "" "`sandbox_plus'"
        local suite_rc = _rc
        local elapsed = (clock(c(current_date) + " " + c(current_time), "DMYhms") - `started') / 1000
        display as text "TIME: `suite' `elapsed's"

        * Fail closed on early exits, zero tests, skips and mismatched totals.
        local name = substr("`suite'", 1, strlen("`suite'") - 3)
        if !`suite_rc' {
            local valid = regexm("`qa_receipt'", "^RESULT: `name' tests=([0-9]+) pass=([0-9]+) fail=0( skip=0)?$")
            if `valid' {
                local total = real(regexs(1))
                local passed = real(regexs(2))
                local valid = `total' > 0 & `total' < . & `total' == `passed'
            }
            if !`valid' {
                display as error "`suite' missing or inconsistent result: `qa_receipt'"
                local suite_rc = 9
            }
        }

        * Restore before another suite can touch an unintended installation.
        discard
        local plus : sysdir PLUS
        local personal : sysdir PERSONAL
        if "`c(pwd)'" != "`qa_dir'" | "`plus'" != "`sandbox_plus'" | "`personal'" != "`sandbox_personal'" {
            display as error "`suite' changed the working directory or install sandbox"
            local suite_rc = 9
            quietly cd "`qa_dir'"
            sysdir set PLUS "`sandbox_plus'"
            sysdir set PERSONAL "`sandbox_personal'"
        }
        foreach cmd of local programs {
            capture quietly findfile `cmd'
            if _rc | strpos(`"`r(fn)'"', "`sandbox_plus'") != 1 {
                display as error "`suite' left `cmd' outside the install sandbox"
                local suite_rc = 9
            }
        }
        if `"$S_ADO"' != `"`old_adopath'"' {
            display as error "`suite' changed the ado search path"
            local suite_rc = 9
            global S_ADO `"`old_adopath'"'
        }
        if `suite_rc' {
            display as error "FAILED: `suite' (rc=`suite_rc')"
            capture log close _all
            capture quietly ado uninstall datamap
            capture noisily net install datamap, from("`pkg_dir'") replace
            if _rc continue, break
        }
        else {
            display as result "PASSED: `suite'"
            local ++suite_pass
        }
    }
}
do _datamap_qa_cleanup.do "`sandbox_base'"
sysdir set PLUS "`old_plus'"
sysdir set PERSONAL "`old_personal'"
local suite_fail = `suite_count' - `suite_pass'
if "`shard'" != "" display "RESULT: run_all tests=`suite_count' pass=`suite_pass' fail=`suite_fail' skip=0"
else display "RESULT: run_all_`mode' tests=`suite_count' pass=`suite_pass' fail=`suite_fail'"
if `suite_fail' > 0 exit 1
