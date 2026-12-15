* test_package_release.do - release gates: manifest, inventory, documentation, demo and baseline artifacts
* Consolidated in v1.7.0 from: test_baseline_artifacts.do, test_demo_artifacts.do, test_documentation_contracts.do, test_public_inventory_v136.do, test_review_package_contracts.do, test_review_v1013.do, test_ssc_release_gates.do

clear all
set more off
set varabbrev off
version 17.0

capture log close _pkgrel
log using "test_package_release.log", replace text name(_pkgrel)

local test_count = 0
local pass_count = 0
local fail_count = 0

**# Bootstrap
local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
local pkg_root "`pkg_dir'"
local output_dir "`qa_dir'/output"
if "$TABTOOLS_QA_OUTPUT_DIR" != "" local output_dir "$TABTOOLS_QA_OUTPUT_DIR"
capture mkdir "`output_dir'"
local tools_dir "`qa_dir'/tools"
local checker "`tools_dir'/check_xlsx.py"
local md_checker "`tools_dir'/check_markdown.py"
local summary_tool "`tools_dir'/summarize_xlsx.py"
local sthlp_width_checker "`tools_dir'/check_sthlp_width.py"

* the Stata shell never sets _rc, so the python3 probe here and its python
* fallback could not fire and python_cmd was always python3. python3 is a
* required QA dependency, so it is named directly rather than
* pretend-detected. See _devkit/automation/scan_shell_rc.py.
local python_cmd "python3"

capture ado uninstall tabtools
quietly net install tabtools, from("`pkg_dir'") replace
discard
tabtools set clear


**# Migrated: SSC release gates


**# Package integrity
**## Required package artifacts exist
capture noisily {
    foreach f in README.md stata.toc tabtools.pkg ///
        tabtools.ado tabtools.sthlp table1_tc.ado table1_tc.sthlp ///
        regtab.ado regtab.sthlp effecttab.ado effecttab.sthlp ///
        stratetab.ado stratetab.sthlp hrcomptab.ado hrcomptab.sthlp ///
        comptab.ado comptab.sthlp survtab.ado survtab.sthlp ///
        crosstab.ado crosstab.sthlp ///
        tabtools_tips.ado tabtools_tips.sthlp {
        confirm file "`pkg_dir'/`f'"
        * existence alone would pass on a truncated/empty stub file
        assert strlen(fileread("`pkg_dir'/`f'")) > 0
    }
}
if _rc == 0 {
    display as result "  PASS: required package artifacts exist"
    local ++pass_count
}
else {
    display as error "  FAIL: required package artifacts exist (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' artifacts"
}

**## stata.toc and .pkg metadata are present and well formed
capture noisily {
    tempname toc_fh pkg_fh

    file open `toc_fh' using "`pkg_dir'/stata.toc", read text
    file read `toc_fh' toc1
    file read `toc_fh' toc2
    file read `toc_fh' toc3
    file read `toc_fh' toc4
    file read `toc_fh' toc5
    file close `toc_fh'

    assert strtrim(`"`toc1'"') == "v 3"
    assert strtrim(`"`toc2'"') == "d Stata-Tools: tabtools"
    assert strtrim(`"`toc3'"') == "d Timothy P Copeland, Karolinska Institutet"
    assert strtrim(`"`toc4'"') == "d https://github.com/tpcopeland/Stata-Tools"
    assert strtrim(`"`toc5'"') == "p tabtools"

    local saw_date = 0
    local saw_author = 0
    file open `pkg_fh' using "`pkg_dir'/tabtools.pkg", read text
    file read `pkg_fh' line
    while r(eof) == 0 {
        local raw = strtrim(`"`line'"')
        if regexm(`"`raw'"', "^d Distribution-Date: [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]$") {
            local saw_date = 1
        }
        if strtrim(`"`raw'"') == "d Author: Timothy P Copeland, Karolinska Institutet" {
            local saw_author = 1
        }
        file read `pkg_fh' line
    }
    file close `pkg_fh'

    assert `saw_date' == 1
    assert `saw_author' == 1
}
if _rc == 0 {
    display as result "  PASS: stata.toc and .pkg metadata look well formed"
    local ++pass_count
}
else {
    display as error "  FAIL: stata.toc/.pkg metadata check (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' metadata"
}

**## .pkg manifest matches shipped ado/sthlp files
capture noisily {
    local pkg_files ""
    tempname fh

    file open `fh' using "`pkg_dir'/tabtools.pkg", read text
    file read `fh' line
    while r(eof) == 0 {
        local raw = strtrim(`"`line'"')
        if substr(`"`raw'"', 1, 2) == "f " {
            local pkg_file = strtrim(substr(`"`raw'"', 3, .))
            capture confirm file "`pkg_dir'/`pkg_file'"
            assert _rc == 0
            local pkg_files : list pkg_files | pkg_file
        }
        file read `fh' line
    }
    file close `fh'

    local ado_files : dir "`pkg_dir'" files "*.ado"
    local sthlp_files : dir "`pkg_dir'" files "*.sthlp"
    local dist_files : list ado_files | sthlp_files

    foreach f of local dist_files {
        local in_pkg : list f in pkg_files
        assert `in_pkg'
    }

    local n_pkg : word count `pkg_files'
    local n_dist : word count `dist_files'
    assert `n_pkg' == `n_dist'

    * corrtab was removed before the first SSC release and must not ship
    assert !`: list posof "corrtab.ado" in pkg_files'
    assert !`: list posof "corrtab.sthlp" in pkg_files'
    capture confirm file "`pkg_dir'/corrtab.ado"
    assert _rc != 0
    capture confirm file "`pkg_dir'/corrtab.sthlp"
    assert _rc != 0
}
if _rc == 0 {
    display as result "  PASS: .pkg manifest matches shipped ado/sthlp files"
    local ++pass_count
}
else {
    display as error "  FAIL: .pkg manifest completeness (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' pkg_manifest"
}

**## Every shipped Stata program declares a class and restores varabbrev
* Internal helpers are callable programs too. A public wrapper cannot protect
* direct helper calls or future call sites, so enforce the session-state
* contract on every program block in every shipped .ado file.
capture noisily {
    tempfile _program_contract_status
    shell `python_cmd' "`tools_dir'/check_program_contracts.py" "`pkg_dir'" ///
        --status-file "`_program_contract_status'"
    tempname _program_contract_fh
    file open `_program_contract_fh' using "`_program_contract_status'", read text
    file read `_program_contract_fh' _program_contract_line
    file close `_program_contract_fh'
    * 128 programs since smallcells() in comptab and puttab (1.2.0) added
    * _comptab_sc_rates, _comptab_sc_vertical, _puttab_sc_parse and
    * _puttab_sc_apply;
    * 124 programs since texopts() (2026-10-31) added _tabtools_texopts;
    * 123 programs since LaTeX export (2026-10-31) added _tabtools_latex_write;
    * 122 programs since the 1.0.0 SSC pass added _tabtools_export_done (the
    * shared completion line);
    * 121 programs since corrtab was removed for the 1.0.0 release; before that,
    * 122 programs since 2.6.4 added _desctab_misscell (Missing-row cell);
    * 121 programs since 2.6.3 added _tabtools_export_hint (export hint);
    * 120 programs since 2.6.2 added _tabtools_collect_atmatrix,
    * _tabtools_st_timescale, and _tabtools_fvterm_label with its
    * _tabtools_fvterm_atrow and _tabtools_fvterm_num (row labels);
    * 115 programs since 2.6.0 added _tabtools_fmt_pct (percentage rule);
    * 114 programs since _tabtools_fitcount_rec (fitcount's long records);
    * 113 programs since round 2 added _regtab_bnotes, _regtab_classes,
    * _regtab_fitrec, _regtab_mincount, and _regtab_keys;
    * 108 programs since _regtab_cmdsets; 107 since _regtab_activeb; 106 since _regtab_collabels (transpose collabels()); 105
    * since the regtab.ado split moved seven blocks of regtab
    * into _regtab_* helpers and added _regtab_fvbase; 97 since 2.3.1 added
    * six _regtab_* helpers; 131 since the 1.2.0 audit added _effecttab_ucut,
    * _regtab_ambscale and _tabcell_barevar;
    * 76 programs since 2.1.20 added _tabtools_companion_id; 75 since
    * 2.1.18 added _tabtools_xlsx_deferred_styles; 74 since
    * the codex audit of 2026-09-26 (C8) removed the unused
    * _stacktab_get_subopt with the substring block parser.
    * 130 since 1.2.1 (S2) moved the dead _tabtools_xlsx_read to qa/tools/;
    * 134 since 1.2.2 added _outtab_optlevel, _outtab_ccmark, _comptab_fn_check
    * and _stratetab_fn_check.
    * 135 since 1.2.3 added _tabtools_levels.
    * 137 since 1.2.4 added _tabtools_validate_outputs and _ratetab_check_saving.
    assert `"`_program_contract_line'"' == ///
        "PASS programs=137 class_missing=0 wrapper_missing=0"
}
if _rc == 0 {
    display as result "  PASS: all shipped programs declare a class and restore varabbrev"
    local ++pass_count
}
else {
    display as error "  FAIL: shipped program class/varabbrev contract (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' program_runtime_contract"
}

**## Shipped text artifacts do not contain dev-only paths or legacy repo refs
capture noisily {
    * Distribution surface: what installs/ships to users, plus the demo doc.
    * Zero tolerance: any dev-only token is a release blocker here.
    local ship_files "README.md stata.toc tabtools.pkg demo/demo_tabtools.do"

    local root_ado : dir "`pkg_dir'" files "*.ado"
    foreach f of local root_ado {
        local ship_files `"`ship_files' `f'"'
    }

    local root_sthlp : dir "`pkg_dir'" files "*.sthlp"
    foreach f of local root_sthlp {
        local ship_files `"`ship_files' `f'"'
    }

    * QA tooling is also self-contained. This release gate test itself
    * builds dev-token probes below, so it is excluded from the scanned set.
    local qa_files "qa/README.md qa/run_all.do qa/crossval_tabtools_companion.R qa/baseline/baseline_manifest.tsv"
    foreach ext in do py R md {
        local rootfiles : dir "`pkg_dir'/qa" files "*.`ext'"
        foreach f of local rootfiles {
            if "`f'" == "test_package_release.do" continue
            local qa_files `"`qa_files' qa/`f'"'
        }
        local toolfiles : dir "`pkg_dir'/qa/tools" files "*.`ext'"
        foreach f of local toolfiles {
            local qa_files `"`qa_files' qa/tools/`f'"'
        }
    }

    local devref_count = 0
    local home_user "/home/"
    local home_user "`home_user'tpcopeland/"
    local tools_ref "~/"
    local tools_ref "`tools_ref'Stata-Tools"
    local dev_name "Stata"
    local dev_suffix "-D"
    local dev_suffix "`dev_suffix'ev"
    local dev_name "`dev_name'`dev_suffix'"
    local dev_ref "~/"
    local dev_ref "`dev_ref'`dev_name'"
    local codex_ref ".codex"
    local codex_ref "`codex_ref'/skills/"
    local examples_ref "_"
    local examples_ref "`examples_ref'examples/"
    local slash_dev "/"
    local slash_dev "`slash_dev'`dev_name'"
    local patterns_ship "`home_user'|`tools_ref'|`dev_ref'|`codex_ref'|`examples_ref'|`slash_dev'"
    local patterns_qa   "`home_user'|`tools_ref'|`dev_ref'|`codex_ref'|`examples_ref'|`slash_dev'"
    tempfile _grep_out
    foreach relpath of local ship_files {
        capture confirm file "`pkg_dir'/`relpath'"
        if _rc continue

        shell grep -cE "`patterns_ship'" "`pkg_dir'/`relpath'" > "`_grep_out'" 2>/dev/null
        tempname gfh
        file open `gfh' using "`_grep_out'", read text
        file read `gfh' _gline
        file close `gfh'
        if real("`_gline'") > 0 {
            display as error "  DEV REF (shipped): `relpath'"
            local ++devref_count
        }
    }
    foreach relpath of local qa_files {
        capture confirm file "`pkg_dir'/`relpath'"
        if _rc continue

        shell grep -cE "`patterns_qa'" "`pkg_dir'/`relpath'" > "`_grep_out'" 2>/dev/null
        tempname gfhqa
        file open `gfhqa' using "`_grep_out'", read text
        file read `gfhqa' _gline
        file close `gfhqa'
        if real("`_gline'") > 0 {
            display as error "  DEV REF (qa): `relpath'"
            local ++devref_count
        }
    }

    assert `devref_count' == 0
}
if _rc == 0 {
    display as result "  PASS: shipped text artifacts are free of dev-only paths"
    local ++pass_count
}
else {
    display as error "  FAIL: shipped text artifacts include dev-only paths (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' dev_refs"
}

**## Advertised Stata version matrix matches the version statements in the code
* The package now has one universal Stata 17 baseline.  This gate checks that
* every public command agrees with that advertised requirement.
capture noisily {
    local all_commands "tabtools tabtools_tips table1_tc desctab regtab effecttab comptab hrcomptab survtab crosstab stratetab puttab stacktab"

    local matrix_bad = 0
    foreach c of local all_commands {
        local want = 17

        tempname _vfh
        tempfile _vout
        shell grep -m1 -oE 'version 1[0-9]+' "`pkg_dir'/`c'.ado" > "`_vout'" 2>/dev/null
        file open `_vfh' using "`_vout'", read text
        file read `_vfh' _vline
        file close `_vfh'
        local got = real(subinstr("`_vline'", "version ", "", 1))
        if `got' != `want' {
            display as error "  version matrix: `c'.ado declares `got', docs advertise `want'"
            local ++matrix_bad
        }
    }
    assert `matrix_bad' == 0
}
if _rc == 0 {
    display as result "  PASS: advertised version matrix matches the ado version statements"
    local ++pass_count
}
else {
    display as error "  FAIL: advertised Stata version matrix disagrees with the code (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' version_matrix"
}

**## Baseline manifest gate labels match what this suite actually recomputes
* I10 regression gate. Fifteen rows were advertised as golden baselines, but
* only three are regenerated from the current commands and digest-compared
* (T3/T4/T5 below); the other twelve are only checked for a stored summary that
* says PASS, so a stale summary stayed green forever. The manifest now carries
* a `gate' column -- `regenerated' or `stored-only' -- and this check keeps it
* honest: every row claiming `regenerated' must correspond to a summary file
* this suite actually compares, and vice versa. Adding or removing an active
* comparison without relabelling the manifest fails here.
capture noisily {
    local active_scenarios "crosstab_2x2_chi2 regtab_single_model table1_tc_autodetect"

    * every active comparison must be reachable from this file.
    * NOTE: summary_dir is not defined until the baseline section far below, so
    * this gate builds the path from pkg_dir directly.
    foreach sc of local active_scenarios {
        confirm file "`pkg_dir'/qa/baseline/summaries/`sc'.tsv"
    }

    tempname _mfh
    file open `_mfh' using "`pkg_dir'/qa/baseline/baseline_manifest.tsv", read text
    file read `_mfh' _mline
    * header: locate the scenario and gate columns by name
    local _hdr `"`_mline'"'
    local _sc_col = 0
    local _gate_col = 0
    local _k = 0
    while `"`_hdr'"' != "" {
        gettoken _tok _hdr : _hdr, parse("`=char(9)'")
        if `"`_tok'"' == "`=char(9)'" continue
        local ++_k
        if `"`_tok'"' == "scenario" local _sc_col = `_k'
        if `"`_tok'"' == "gate"     local _gate_col = `_k'
    }
    assert `_sc_col' > 0 & `_gate_col' > 0

    local _n_regen = 0
    local _mismatch = 0
    file read `_mfh' _mline
    while r(eof) == 0 {
        if strtrim(`"`_mline'"') != "" {
            local _row `"`_mline'"'
            local _k = 0
            local _sc ""
            local _gate ""
            while `"`_row'"' != "" {
                gettoken _tok _row : _row, parse("`=char(9)'")
                if `"`_tok'"' == "`=char(9)'" continue
                local ++_k
                if `_k' == `_sc_col'   local _sc `"`_tok'"'
                if `_k' == `_gate_col' local _gate `"`_tok'"'
            }
            local _is_active : list posof "`_sc'" in active_scenarios
            if `_is_active' > 0 {
                local ++_n_regen
                if "`_gate'" != "regenerated" {
                    display as error "  manifest: `_sc' is actively compared but labelled `_gate'"
                    local ++_mismatch
                }
            }
            else if "`_gate'" == "regenerated" {
                display as error "  manifest: `_sc' claims gate=regenerated but nothing recomputes it"
                local ++_mismatch
            }
        }
        file read `_mfh' _mline
    }
    file close `_mfh'

    local _n_active : list sizeof active_scenarios
    assert `_n_regen' == `_n_active'
    assert `_mismatch' == 0
}
if _rc == 0 {
    display as result "  PASS: baseline manifest gate labels match actual coverage"
    local ++pass_count
}
else {
    display as error "  FAIL: baseline manifest overstates its golden gates (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' baseline_manifest_labels"
}

**## QA export targets resolve through output_dir, never a literal relative path
* C05 regression gate. Every suite defines
*     local output_dir "`qa_dir'/output"
*     if "$TABTOOLS_QA_OUTPUT_DIR" != "" local output_dir "$TABTOOLS_QA_OUTPUT_DIR"
* and must route every export through it. An export target written as a bare
* quoted relative directory silently depends on the git-ignored source-tree
* qa/output directory: it passes in a dirty working copy and fails (rc=16106,
* cannot write file) in a clean tracked-files-only checkout under the runner
* lane, where output_dir points at a disposable tmp directory and qa/output is
* never created.
*
* The scan covers every QA do-file INCLUDING this file, so the gate cannot be
* weakened by relocating a violation into it. That is why neither the forbidden
* literal nor a bare example of it appears anywhere in this file: the search
* pattern is assembled from char(34) at runtime, and the positive control writes
* its probe line the same way.
capture noisily {
    * Assemble the forbidden form at runtime: a double quote immediately
    * followed by the relative directory name. Kept out of the source text so
    * this file does not match its own scan.
    local dq = char(34)
    local rel_dir "output"
    local lit_pat "[`dq']`rel_dir'/"

    local literal_target_files = 0
    tempfile _lit_out
    tempname _lith
    local qa_do : dir "`pkg_dir'/qa" files "*.do"
    foreach f of local qa_do {
        shell grep -cE '`lit_pat'' "`pkg_dir'/qa/`f'" > "`_lit_out'" 2>/dev/null
        file open `_lith' using "`_lit_out'", read text
        file read `_lith' _litline
        file close `_lith'
        if real("`_litline'") > 0 {
            display as error "  LITERAL OUTPUT TARGET: qa/`f' (`_litline' line(s))"
            local ++literal_target_files
        }
    }

    * Positive control: exactly the violating probe line must match.
    tempfile _lit_ctrl
    tempname _ctrlh
    file open `_ctrlh' using "`_lit_ctrl'", write text replace
    file write `_ctrlh' "regtab, xlsx(" _char(34) "`rel_dir'/ctrl.xlsx" _char(34) ")" _n
    file write `_ctrlh' "regtab, xlsx(" _char(34) "`_lit_ctrl'.xlsx" _char(34) ")" _n
    file close `_ctrlh'
    shell grep -cE '`lit_pat'' "`_lit_ctrl'" > "`_lit_out'" 2>/dev/null
    file open `_lith' using "`_lit_out'", read text
    file read `_lith' _ctrlline
    file close `_lith'
    assert real("`_ctrlline'") == 1
    assert `literal_target_files' == 0
}
if _rc == 0 {
    display as result "  PASS: QA export targets all resolve through output_dir"
    local ++pass_count
}
else {
    display as error "  FAIL: QA suites contain literal relative output/ targets (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' qa_literal_output_targets"
}

**## Dev-path gate discrimination — forbidden tokens flagged everywhere
* Locks in the release contract: shipped files and QA tooling are both
* self-contained. Without this guard, a future scan-pattern edit could
* silently weaken the gate.
capture noisily {
    * Rebuild the token pieces (kept split so this file's own scan stays clean).
    local home_user "/home/"
    local home_user "`home_user'tpcopeland/"
    local tools_ref "~/"
    local tools_ref "`tools_ref'Stata-Tools"
    local dev_name "Stata"
    local dev_suffix "-D"
    local dev_suffix "`dev_suffix'ev"
    local dev_name "`dev_name'`dev_suffix'"
    local dev_ref "~/"
    local dev_ref "`dev_ref'`dev_name'"
    local codex_ref ".codex"
    local codex_ref "`codex_ref'/skills/"
    local examples_ref "_"
    local examples_ref "`examples_ref'examples/"
    local slash_dev "/"
    local slash_dev "`slash_dev'`dev_name'"
    local patterns_ship "`home_user'|`tools_ref'|`dev_ref'|`codex_ref'|`examples_ref'|`slash_dev'"
    local patterns_qa   "`home_user'|`tools_ref'|`dev_ref'|`codex_ref'|`examples_ref'|`slash_dev'"

    * Probe lines synthesised from the split tokens (never literals). Each mirrors
    * how the real source text would read, so the scan sees realistic content.
    local probe_machine "local p `home_user'pkg/foo.ado"
    local probe_tilde   "local p `dev_ref'/tool/check_xlsx.py"
    local probe_tools   "local p `tools_ref'/tabtools/x.do"
    local probe_shim    "local checker DIR`slash_dev'/tool/check_xlsx.py"

    tempfile _probe _gout
    foreach probe in machine tilde tools shim {
        tempname pfh
        file open `pfh' using "`_probe'", write replace text
        file write `pfh' `"`probe_`probe''"' _n
        file close `pfh'
        foreach scan in ship qa {
            shell grep -cE "`patterns_`scan''" "`_probe'" > "`_gout'" 2>/dev/null
            tempname gfh
            file open `gfh' using "`_gout'", read text
            file read `gfh' _gl
            file close `gfh'
            local cnt_`probe'_`scan' = real("`_gl'")
        }
    }

    * Forbidden tokens must be caught by BOTH the shipped and qa scans.
    assert `cnt_machine_ship' > 0 & `cnt_machine_qa' > 0
    assert `cnt_tilde_ship'   > 0 & `cnt_tilde_qa'   > 0
    assert `cnt_tools_ship'   > 0 & `cnt_tools_qa'   > 0
    * A macro-ref plus bare dev-repo token is blocked in both scans.
    assert `cnt_shim_ship' > 0
    assert `cnt_shim_qa'   > 0
}
if _rc == 0 {
    display as result "  PASS: dev-path gate flags forbidden tokens in shipped files and qa"
    local ++pass_count
}
else {
    display as error "  FAIL: dev-path gate discrimination (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' dev_gate_discrimination"
}

**## tabtools runtime r(version) is derived from the .ado header (no literal)
* tabtools.ado parses its own *! header at runtime instead of carrying a
* hardcoded version literal (which previously went stale). Verify the returned
* r(version) matches the header, and that no stale literal was reintroduced.
capture noisily {
    tempname ado_fh
    local header_version ""
    file open `ado_fh' using "`pkg_dir'/tabtools.ado", read text
    file read `ado_fh' line
    while r(eof) == 0 {
        if `"`header_version'"' == "" & strpos(`"`line'"', "Version ") > 0 {
            local header_tail = subinstr(`"`line'"', "Version ", "", 1)
            local header_version = word(`"`header_tail'"', 3)
        }
        file read `ado_fh' line
    }
    file close `ado_fh'
    assert `"`header_version'"' != ""

    * the dispatcher returns its version, derived from the header at runtime
    quietly tabtools
    assert `"`r(version)'"' != ""
    assert `"`r(version)'"' != "unknown"
    assert `"`r(version)'"' == `"`header_version'"'
}
if _rc == 0 {
    display as result "  PASS: tabtools r(version) matches the .ado header"
    local ++pass_count
}
else {
    display as error "  FAIL: tabtools version synchronization (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' tabtools_version_sync"
}

**# Fresh-install discoverability
**## Public commands resolve after net install
* stata-dev-ignore: rc-only-test — installation probe: whether each public command resolves on the adopath IS the whole content under test; `which' produces nothing else to assert
capture noisily {
    foreach cmd in tabtools table1_tc regtab effecttab stratetab hrcomptab ///
        comptab survtab crosstab {
        which `cmd'
    }
}
if _rc == 0 {
    display as result "  PASS: public commands resolve after fresh install"
    local ++pass_count
}
else {
    display as error "  FAIL: public command discoverability (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' which"
}

**## Bundled helper ado files are on adopath
* stata-dev-ignore: rc-only-test — installation probe: whether each bundled helper .ado resolves on the adopath IS the whole content under test; `findfile' produces nothing else to assert
* 1.2.1 (S3): _tabtools_visible_vars.ado and _tabtools_colwidth.ado moved
* into _tabtools_common.ado and are tombstoned under "Helpers folded into
* their host".
capture noisily {
    foreach helper in _tabtools_common.ado _tabtools_xlsx_write.ado ///
        _tabtools_collect_render.ado ///
        _tabtools_markdown_write.ado _tabtools_latex_write.ado ///
        _tabtools_xlsx_apply_styles.ado _tabtools_xlsx_build_styles.ado ///
        _tabtools_xlsx_compact_styles.ado ///
        _tabtools_csv_write.ado ///
        _tabtools_check_sinks.ado {
        findfile `helper'
    }
}
if _rc == 0 {
    display as result "  PASS: bundled helper ado files resolve after install"
    local ++pass_count
}
else {
    display as error "  FAIL: bundled helper ado files resolve after install (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' helpers"
}

**## Retired refactor helpers are not shipped
capture noisily {
    foreach helper in _tabtools_guard.ado _tabtools_settings.ado ///
        _tabtools_table_spec.ado _tabtools_render_excel.ado ///
        _tabtools_export.ado _tabtools_collect_bridge.ado {
        capture confirm file "`pkg_dir'/`helper'"
        assert _rc == 601
    }
}
if _rc == 0 {
    display as result "  PASS: retired refactor helpers are absent from the source tree"
    local ++pass_count
}
else {
    display as error "  FAIL: retired refactor helpers still present in source tree (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' retired_helpers"
}

**## Helpers folded into their host (S1), moved to qa/tools (S2) or into common (S3) in 1.2.1
* The 40 single-host helpers now live inside their host .ado as private
* subprograms, _tabtools_xlsx_read.ado (no package caller) moved to
* qa/tools/, and the 9 Mata-free multi-caller helpers moved into
* _tabtools_common.ado. None may come back as a shipped file: each is absent
* from the source tree, from every f line of the .pkg, and from the fresh
* install.
capture noisily {
    local folded _desctab_collect.ado _desctab_misscell.ado ///
        _regtab_activeb.ado _regtab_addcol.ado _regtab_addrow.ado ///
        _regtab_cellnote.ado _regtab_classes.ado _regtab_cmdopts.ado ///
        _regtab_cmdsets.ado _regtab_collabels.ado _regtab_eqkeys.ado ///
        _regtab_estats.ado _regtab_fitrec.ado _regtab_flatten.ado ///
        _regtab_frameopts.ado _regtab_fvbase.ado _regtab_fvparent.ado ///
        _regtab_keys.ado _regtab_methods.ado _regtab_mincount.ado ///
        _regtab_modelnoun.ado _regtab_mstats.ado _regtab_optstr.ado ///
        _regtab_prefopts.ado _regtab_relabel.ado _regtab_remeta.ado ///
        _regtab_rlabels.ado _regtab_role.ado _regtab_scale.ado ///
        _regtab_statrows.ado _regtab_statspec.ado _regtab_unwrap.ado ///
        _stacktab_frames.ado _tabcell_render.ado ///
        _tabtools_collect_atmatrix.ado _tabtools_fitcount.ado ///
        _tabtools_fmt_p.ado _tabtools_match_rows.ado _tabtools_set.ado ///
        _tabtools_xlsx_deferred_styles.ado _tabtools_xlsx_read.ado
    local n_folded : list sizeof folded
    assert `n_folded' == 41
    * S3: moved into _tabtools_common.ado (programs keep their global names)
    local bundled _regtab_bnotes.ado _tabtools_colwidth.ado ///
        _tabtools_export_hint.ado _tabtools_fmt_pct.ado ///
        _tabtools_smallcells_opt.ado _tabtools_smallcells_render.ado ///
        _tabtools_st_timescale.ado _tabtools_texopts.ado ///
        _tabtools_visible_vars.ado
    local n_bundled : list sizeof bundled
    assert `n_bundled' == 9
    local both : list folded & bundled
    assert "`both'" == ""
    local folded : list folded | bundled
    local n_folded : list sizeof folded
    assert `n_folded' == 50
    mata: st_local("pkgtxt", invtokens(cat(st_local("pkg_dir") + "/tabtools.pkg")', "|"))
    foreach helper of local folded {
        capture confirm file "`pkg_dir'/`helper'"
        assert _rc == 601
        capture confirm file `"`c(sysdir_plus)'_/`helper'"'
        assert _rc == 601
        assert strpos(`"|`pkgtxt'|"', "|f `helper'|") == 0
        assert strpos(`"|`pkgtxt'|"', "|F `helper'|") == 0
    }
    confirm file "`qa_dir'/tools/_tabtools_xlsx_read.ado"
}
if _rc == 0 {
    display as result "  PASS: 50 helpers folded or moved in 1.2.1 are not shipped or installed"
    local ++pass_count
}
else {
    display as error "  FAIL: a helper folded or moved in 1.2.1 is still shipped (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' folded_helpers"
}

**# Documentation reality
**## README example: table1_tc runs as displayed
capture noisily {
    sysuse auto, clear
    capture erase "table1.xlsx"
    table1_tc price mpg weight rep78, by(foreign) ///
        xlsx(table1.xlsx) sheet("Table 1") ///
        title("Table 1. Vehicle Characteristics by Origin") ///
        smd zebra
    confirm file "table1.xlsx"
    assert "`r(varlist)'" == "price mpg weight rep78"
}
if _rc == 0 {
    display as result "  PASS: README table1_tc example runs unchanged"
    local ++pass_count
}
else {
    display as error "  FAIL: README table1_tc example (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' readme_table1"
}

**## README example: regtab runs as displayed
capture noisily {
    sysuse auto, clear
    capture erase "regression.xlsx"
    generate byte expensive = (price > 6000)
    collect clear
    collect: logistic expensive mpg weight i.foreign
    regtab, xlsx(regression.xlsx) sheet("Logistic") ///
        title("Table 2. Predictors of High Price") ///
        noint boldp(0.05) zebra
    confirm file "regression.xlsx"
    assert !missing(r(N_rows))
    assert r(N_rows) > 0
}
if _rc == 0 {
    display as result "  PASS: README regtab example runs unchanged"
    local ++pass_count
}
else {
    display as error "  FAIL: README regtab example (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' readme_regtab"
}

**## README example: effecttab runs as displayed
capture noisily {
    webuse cattaneo2, clear
    capture erase "effects.xlsx"
    collect clear
    collect: teffects ipw (bweight) ///
        (mbsmoke mage medu mmarried fbaby, logit), ate
    effecttab, xlsx(effects.xlsx) sheet("ATE") ///
        effect("ATE") ///
        title("Average Treatment Effect on Birthweight") ///
        clean
    confirm file "effects.xlsx"
    assert rowsof(r(table)) >= 1
    assert colsof(r(table)) == 2
}
if _rc == 0 {
    display as result "  PASS: README effecttab example runs unchanged"
    local ++pass_count
}
else {
    display as error "  FAIL: README effecttab example (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' readme_effecttab"
}

**## README example: comptab runs as displayed
capture noisily {
    sysuse auto, clear
    capture erase "composite.xlsx"
    capture frame drop m1
    capture frame drop m2
    generate byte expensive = (price > 6000)
    collect clear
    collect: logistic expensive i.foreign
    regtab, frame(m1) noint
    collect clear
    collect: logistic expensive i.foreign mpg weight
    regtab, frame(m2) noint
    comptab m1 m2, rownames("foreign \ foreign") ///
        xlsx(composite.xlsx) sheet("Models") ///
        title("Table 3. Association with Price (OR, 95% CI)") ///
        zebra
    confirm file "composite.xlsx"
    assert r(N_frames) == 2
    assert !missing(r(N_rows))
    assert r(N_rows) > 0
}
if _rc == 0 {
    display as result "  PASS: README comptab example runs unchanged"
    local ++pass_count
}
else {
    display as error "  FAIL: README comptab example (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' readme_comptab"
}

**## README example: crosstab runs as displayed
capture noisily {
    sysuse auto, clear
    capture erase "crosstab.xlsx"
    generate byte expensive = (price > 6000)
    crosstab expensive foreign, or label ///
        xlsx(crosstab.xlsx) ///
        title("Price by Origin")
    confirm file "crosstab.xlsx"
    assert !missing(r(N))
    assert r(N) > 0
}
if _rc == 0 {
    display as result "  PASS: README crosstab example runs unchanged"
    local ++pass_count
}
else {
    display as error "  FAIL: README crosstab example (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' readme_crosstab"
}

**## README example: survtab and stratetab run as displayed
capture noisily {
    capture erase "survival.xlsx"
    capture erase "rates.xlsx"
    capture erase "rate_hienergy.dta"
    webuse drugtr, clear
    stset studytime, failure(died)
    survtab, times(5 10 15 20) by(drug) ///
        median riskset difference ///
        xlsx(survival.xlsx) sheet("KM") ///
        title("Survival by Treatment Group")
    confirm file "survival.xlsx"
    assert !missing(r(N_rows))
    assert r(N_rows) > 0
    webuse diet, clear
    stset dox, failure(fail) origin(time dob) enter(time doe) ///
        scale(365.25) id(id)
    strate hienergy, per(1) output(rate_hienergy, replace)
    stratetab, using(rate_hienergy) outcomes(1) ///
        xlsx(rates.xlsx) sheet("Rates") ///
        outlabels("CHD Death") explabels("Energy Intake") ///
        title("Incidence Rates per 1,000 Person-Years")
    confirm file "rates.xlsx"
    assert !missing(r(N_rows))
    assert r(N_rows) > 0
}
if _rc == 0 {
    display as result "  PASS: README survtab/stratetab example runs unchanged"
    local ++pass_count
}
else {
    display as error "  FAIL: README survtab/stratetab example (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' readme_surv_strate"
}

**## regtab.sthlp example runs as displayed
capture noisily {
    webuse nhanes2, clear
    collect clear
    collect: logit diabetes age female i.race bmi highbp
    capture erase "regression.xlsx"
    regtab, xlsx(regression.xlsx) sheet("Diabetes") ///
        title("Odds Ratios for Diabetes") coef(OR)
    confirm file "regression.xlsx"
    assert !missing(r(N_rows))
    assert r(N_rows) > 0
}
if _rc == 0 {
    display as result "  PASS: regtab.sthlp example runs unchanged"
    local ++pass_count
}
else {
    display as error "  FAIL: regtab.sthlp example (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' regtab_sthlp"
}

**## tabtools.sthlp example returns expected filtered command list
capture noisily {
    tabtools, category(descriptive)
    assert r(n_commands) == 3
    assert `"`r(commands)'"' == "table1_tc desctab crosstab"
    assert strpos("`r(commands)'", "corrtab") == 0
}
if _rc == 0 {
    display as result "  PASS: tabtools.sthlp category example behaves as documented"
    local ++pass_count
}
else {
    display as error "  FAIL: tabtools.sthlp category example (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' tabtools_sthlp"
}

**## tabtools set/get/clear cycle behaves for help-file workflow
capture noisily {
    tabtools set clear
    tabtools set font "Times New Roman"
    assert "$TABTOOLS_FONT" == "Times New Roman"
    tabtools set fontsize 10
    assert "$TABTOOLS_FONTSIZE" == "10"
    tabtools set borderstyle academic
    assert "$TABTOOLS_BORDER" == "academic"
    tabtools get
    tabtools set clear
    assert "$TABTOOLS_FONT" == ""
    assert "$TABTOOLS_FONTSIZE" == ""
    assert "$TABTOOLS_BORDER" == ""
}
if _rc == 0 {
    display as result "  PASS: tabtools help-file set/get/clear workflow works"
    local ++pass_count
}
else {
    display as error "  FAIL: tabtools help-file set/get/clear workflow (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' set_get_clear"
}


**# Migrated: public command inventory


local public_cmds "tabtools table1_tc desctab regtab effecttab tabcell outtab stratetab ratetab hrcomptab comptab survtab crosstab puttab stacktab tabtools_tips"
local advertised_cmds "table1_tc desctab crosstab regtab effecttab tabcell outtab stratetab ratetab survtab comptab hrcomptab puttab stacktab tabtools tabtools_tips"

**# Public Inventory

capture noisily {
    local public_ado ""
    local root_ado : dir "`pkg_dir'" files "*.ado"
    foreach f of local root_ado {
        if substr("`f'", 1, 1) != "_" {
            local public_ado : list public_ado | f
        }
    }

    local n_public : word count `public_ado'
    assert `n_public' == 16

    foreach cmd of local public_cmds {
        local ado_file "`cmd'.ado"
        local help_file "`cmd'.sthlp"
        local has_ado : list ado_file in public_ado
        assert `has_ado'
        confirm file "`pkg_dir'/`help_file'"
    }
}
if _rc == 0 {
    display as result "  PASS: source tree has exact 16-command public inventory"
    local ++pass_count
}
else {
    display as error "  FAIL: source tree public inventory drifted (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' source_inventory"
}

capture noisily {
    foreach cmd of local public_cmds {
        which `cmd'
        findfile `cmd'.sthlp
    }
}
if _rc == 0 {
    display as result "  PASS: all public commands and help files resolve after net install"
    local ++pass_count
}
else {
    display as error "  FAIL: installed public command/help resolution (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' install_resolution"
}

capture noisily {
    tempname pkgfh
    local pkg_files ""
    file open `pkgfh' using "`pkg_dir'/tabtools.pkg", read text
    file read `pkgfh' line
    while r(eof) == 0 {
        local raw = strtrim(`"`line'"')
        if substr(`"`raw'"', 1, 2) == "f " {
            local pkg_file = strtrim(substr(`"`raw'"', 3, .))
            local pkg_files : list pkg_files | pkg_file
        }
        file read `pkgfh' line
    }
    file close `pkgfh'

    foreach cmd of local public_cmds {
        local ado_file "`cmd'.ado"
        local help_file "`cmd'.sthlp"
        local has_ado : list ado_file in pkg_files
        local has_help : list help_file in pkg_files
        assert `has_ado'
        assert `has_help'
    }
}
if _rc == 0 {
    display as result "  PASS: .pkg manifest ships every public command and help file"
    local ++pass_count
}
else {
    display as error "  FAIL: .pkg public command manifest completeness (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' pkg_public_manifest"
}

**# Dispatcher Contract

capture noisily {
    tabtools
    assert r(n_commands) == 16
    local commands " `r(commands)' "
    foreach cmd of local advertised_cmds {
        assert strpos("`commands'", " `cmd' ") > 0
    }
    tabtools, category(export)
    assert r(n_commands) == 2
    local export_commands " `r(commands)' "
    assert strpos("`export_commands'", " puttab ") > 0
    assert strpos("`export_commands'", " stacktab ") > 0
}
if _rc == 0 {
    display as result "  PASS: tabtools advertises 17 current commands"
    local ++pass_count
}
else {
    display as error "  FAIL: tabtools dispatcher inventory contract (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' dispatcher_inventory"
}


**# Migrated: documentation contracts

clear all
version 17.0

capture log close _doc_contracts
capture erase "test_documentation_contracts.log"
log using "test_documentation_contracts.log", text name(_doc_contracts)

local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")

local failed_tests ""

**# Documentation Contract Checks

capture noisily {
    tempname fh
    local saw_excel_alias 0

    file open `fh' using "`pkg_dir'/regtab.sthlp", read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`line'"', "{cmd:regtab},") > 0 & ///
            strpos(`"`line'"', "{opt excel(filename)}") > 0 {
            local saw_excel_alias 1
        }
        file read `fh' line
    }
    file close `fh'

    assert `saw_excel_alias' == 1
}
if _rc == 0 {
    display as result "  PASS: regtab syntax documents excel() alias"
    local ++pass_count
}
else {
    display as error "  FAIL: regtab syntax documents excel() alias (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' regtab_excel_alias"
}

capture noisily {
    tempname fh
    local saw_optional_by 0

    file open `fh' using "`pkg_dir'/table1_tc.sthlp", read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`line'"', "{cmd:table1_tc}") > 0 & ///
            strpos(`"`line'"', "[{cmd:,} {opt by(varname)} {it:options}]") > 0 {
            local saw_optional_by 1
        }
        assert strpos(`"`line'"', "{opt table1_tc}") == 0
        file read `fh' line
    }
    file close `fh'

    assert `saw_optional_by' == 1
}
if _rc == 0 {
    display as result "  PASS: table1_tc quick-start syntax shows optional by()"
    local ++pass_count
}
else {
    display as error "  FAIL: table1_tc quick-start syntax shows optional by() (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' table1_optional_by"
}

capture noisily {
    tempname fh
    local saw_fweight_syntax 0
    local saw_weight_link 0

    file open `fh' using "`pkg_dir'/table1_tc.sthlp", read text
    file read `fh' line
    while r(eof) == 0 {
        if strpos(`"`line'"', "{cmd:[fweight=}{it:exp}{cmd:]}") > 0 {
            local saw_fweight_syntax 1
        }
        if strpos(`"`line'"', "{help weight}") > 0 {
            local saw_weight_link 1
        }
        assert strpos(`"`line'"', "{helpb svy:}") == 0
        file read `fh' line
    }
    file close `fh'

    assert `saw_fweight_syntax' == 1
    assert `saw_weight_link' == 1
}
if _rc == 0 {
    display as result "  PASS: table1_tc documents standard fweight syntax and valid SMCL links"
    local ++pass_count
}
else {
    display as error "  FAIL: table1_tc weight syntax or SMCL link contract (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' table1_weight_smcl"
}
capture noisily {
    tempfile checkout_out data_out
    shell grep -cF 'from a repository checkout' "`pkg_dir'/README.md" > "`checkout_out'" 2>/dev/null
    shell grep -cF '_data/' "`pkg_dir'/README.md" > "`data_out'" 2>/dev/null
    tempname fh
    file open `fh' using "`checkout_out'", read text
    file read `fh' checkout_hits
    file close `fh'
    file open `fh' using "`data_out'", read text
    file read `fh' data_hits
    file close `fh'
    assert real("`checkout_hits'") >= 1
    assert real("`data_hits'") >= 1
}
if _rc == 0 {
    display as result "  PASS: README labels demo as checkout-only"
    local ++pass_count
}
else {
    display as error "  FAIL: README labels demo as checkout-only (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' readme_demo_scope"
}

foreach helpfile in stratetab hrcomptab {
    capture noisily {
        tempname fh
        local saw_sketch 0
        local saw_cookbook 0

        file open `fh' using "`pkg_dir'/`helpfile'.sthlp", read text
        file read `fh' line
        while r(eof) == 0 {
            if strpos(`"`line'"', "workflow sketches") > 0 local saw_sketch 1
            if strpos(`"`line'"', "tabtools_tips") > 0 local saw_cookbook 1
            file read `fh' line
        }
        file close `fh'

        assert `saw_sketch' == 1
        assert `saw_cookbook' == 1
    }
    if _rc == 0 {
        display as result "  PASS: `helpfile' examples are scoped as sketches"
        local ++pass_count
    }
    else {
        display as error "  FAIL: `helpfile' examples are scoped as sketches (error `=_rc')"
        local ++fail_count
        local failed_tests "`failed_tests' `helpfile'_example_scope"
    }
}

log close _doc_contracts

**# Migrated: release manifest + installed-user contracts

local public_commands tabtools table1_tc desctab regtab effecttab stratetab ///
    hrcomptab comptab survtab crosstab puttab stacktab ///
    tabtools_tips
* 1.2.1: _desctab_collect.ado is folded into desctab.ado (S1) and the dead
* _tabtools_xlsx_read.ado moved to qa/tools/ (S2); both are tombstoned under "Helpers folded into their host".
local helper_files _tabtools_common.ado _tabtools_xlsx_write.ado ///
    _tabtools_collect_render.ado ///
    _tabtools_markdown_write.ado _tabtools_latex_write.ado ///
    _tabtools_xlsx_apply_styles.ado _tabtools_xlsx_build_styles.ado ///
    _tabtools_xlsx_compact_styles.ado

**# Release Manifest Contracts
**## .pkg explicitly ships every public command ado/help file and backend helper
capture noisily {
    local pkg_entries ""
    tempname fh
    file open `fh' using "`pkg_dir'/tabtools.pkg", read text
    file read `fh' line
    while r(eof) == 0 {
        local raw = strtrim(`"`line'"')
        if substr(`"`raw'"', 1, 2) == "f " {
            local entry = strtrim(substr(`"`raw'"', 3, .))
            local pkg_entries : list pkg_entries | entry
        }
        file read `fh' line
    }
    file close `fh'

    foreach cmd of local public_commands {
        local ado_file "`cmd'.ado"
        local help_file "`cmd'.sthlp"
        local has_ado : list ado_file in pkg_entries
        local has_help : list help_file in pkg_entries
        assert `has_ado'
        assert `has_help'
    }
    foreach helper of local helper_files {
        local has_helper : list helper in pkg_entries
        assert `has_helper'
    }
}
if _rc == 0 {
    display as result "  PASS: .pkg ships every public command and backend helper"
    local ++pass_count
}
else {
    display as error "  FAIL: .pkg public command/helper manifest (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' pkg_manifest_public_surface"
}

**# Installed-User Contracts
**## Fresh install resolves every public command and backend helper
* stata-dev-ignore: rc-only-test — installation probe: whether each public command and backend helper resolves on the adopath IS the whole content under test; `which'/`findfile' produce nothing else to assert
capture noisily {
    foreach cmd of local public_commands {
        which `cmd'
    }
    foreach helper of local helper_files {
        findfile `helper'
    }
}
if _rc == 0 {
    display as result "  PASS: fresh install resolves all public commands and helpers"
    local ++pass_count
}
else {
    display as error "  FAIL: fresh-install public command/helper resolution (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' installed_resolution"
}

**# Dispatcher And Documentation Contracts
**## tabtools dispatcher exposes the export category and its public commands
capture noisily {
    quietly tabtools, category(export)
    assert r(n_commands) == 2
    assert strpos("`r(commands)'", "puttab") > 0
    assert strpos("`r(commands)'", "stacktab") > 0

    quietly tabtools
    assert strpos("`r(categories)'", "export") > 0
    assert strpos("`r(commands)'", "puttab") > 0
    assert strpos("`r(commands)'", "stacktab") > 0
}
if _rc == 0 {
    display as result "  PASS: tabtools dispatcher exposes export category"
    local ++pass_count
}
else {
    display as error "  FAIL: tabtools export-category dispatcher contract (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' dispatcher_export"
}

**## tabtools.sthlp documents every dispatcher category returned by r(categories)
capture noisily {
    quietly tabtools
    local categories "`r(categories)'"

    tempname hf
    file open `hf' using "`pkg_dir'/tabtools.sthlp", read text
    file read `hf' line
    local help_text ""
    while r(eof) == 0 {
        local help_text `"`help_text' `line'"'
        file read `hf' line
    }
    file close `hf'

    foreach cat of local categories {
        assert strpos(`"`help_text'"', "{cmd:`cat'}") > 0
    }
}
if _rc == 0 {
    display as result "  PASS: tabtools.sthlp documents returned categories"
    local ++pass_count
}
else {
    display as error "  FAIL: tabtools.sthlp returned-category documentation (error `=_rc')"
    local ++fail_count
    local failed_tests "`failed_tests' sthlp_categories"
}


**# Migrated: sthlp version consistency

**# 13. Version consistency across sthlp files (I1 regression)

**## 13a. flagship-only version rule: tabtools.sthlp carries the prose version
* House standard (CLAUDE.md): the package version is recorded once, in the
* FLAGSHIP help file. The flagship tabtools.sthlp must carry a prose version
* line matching the .ado header; every sub-command / helper .sthlp must NOT
* carry one (so a stale prose version cannot drift in a secondary file). This
* loop enforces both halves: flagship match required, others must be empty.
* Accepts the prose formats in use: "{bf:Version} X.Y.Z", "{pstd}Version
* X.Y.Z{p_end}", and bare "Version X.Y.Z" (the lowercase "{* *! version ...}"
* header is skipped since regexm is case-sensitive).
capture noisily {
    * Get .ado version from first line of tabtools.ado header
    tempname fh_ado
    local ado_version ""
    file open `fh_ado' using "`pkg_dir'/tabtools.ado", read text
    file read `fh_ado' line
    * First line: *! tabtools Version X.Y.Z  YYYY/MM/DD
    local ado_version = strtrim(word(`"`line'"', 4))
    file close `fh_ado'

    * The manifest is the installed surface; inspect every shipped ado header.
    tempname manifest shipped
    local ado_date ""
    file open `fh_ado' using "`pkg_dir'/tabtools.ado", read text
    file read `fh_ado' line
    local ado_date = word(`"`line'"', 5)
    file close `fh_ado'
    file open `manifest' using "`pkg_dir'/tabtools.pkg", read text
    file read `manifest' line
    local shipped_count = 0
    local header_mismatches = 0
    while r(eof) == 0 {
        if regexm(`"`line'"', "^f ([^ ]+[.]ado)$") {
            local source = regexs(1)
            file open `shipped' using "`pkg_dir'/`source'", read text
            file read `shipped' header
            file close `shipped'
            local ++shipped_count
            if word(`"`header'"', 4) != "`ado_version'" | ///
                word(`"`header'"', 5) != "`ado_date'" {
                display as error "Shipped header mismatch: `source'"
                local ++header_mismatches
            }
        }
        file read `manifest' line
    }
    file close `manifest'
    assert `shipped_count' > 0
    assert `header_mismatches' == 0

    local sthlp_files : dir "`pkg_dir'" files "*.sthlp"
    foreach sf of local sthlp_files {
        tempname fh_ver
        local file_found = 0
        file open `fh_ver' using "`pkg_dir'/`sf'", read text
        file read `fh_ver' line
        while r(eof) == 0 {
            if regexm(`"`line'"', "Version[^0-9]*([0-9]+\.[0-9]+\.[0-9]+)") {
                local sthlp_version = regexs(1)
                assert "`sthlp_version'" == "`ado_version'"
                local file_found = 1
            }
            file read `fh_ver' line
        }
        file close `fh_ver'
        if "`sf'" == "tabtools.sthlp" {
            * the flagship must carry the (matching) prose version
            assert `file_found' == 1
        }
        else {
            * sub-command / helper help files must not carry a prose version
            assert `file_found' == 0
        }
    }
}
if _rc == 0 {
    display as result "  PASS [13a]: flagship-only .sthlp prose version matches .ado"
    local ++pass_count
}
else {
    display as error "  FAIL [13a]: .sthlp prose version flagship-only rule (rc=`=_rc')"
    local ++fail_count
}

* 13b removed in v1.7.0: tabtools_cheatsheet.sthlp was retired (merged into
* tabtools_tips), so its version-consistency check no longer applies.


**# Rendered help-file gate

* Render every shipped help file through Stata's SMCL interpreter. Source-text
* greps cannot detect directives split across source lines, because those
* defects appear only after Viewer rendering.
capture program drop _qa_sthlp_render
program define _qa_sthlp_render, rclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    local caller_log_off 0
    local render_log_open 0
    capture noisily {
        syntax anything(name=files id="help files")

        local files = subinstr(`"`files'"', char(34), "", .)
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

            tempfile rlog
            capture log off _pkgrel
            local log_off_rc = _rc
            if `log_off_rc' {
                display as error "  render: could not suspend the caller log"
                exit `log_off_rc'
            }
            local caller_log_off 1
            log using "`rlog'", replace text name(_qarender)
            local render_log_open 1
            type "`f'", smcl
            log close _qarender
            local render_log_open 0
            capture log on _pkgrel
            local log_on_rc = _rc
            if `log_on_rc' {
                display as error "  render: could not resume the caller log"
                exit `log_on_rc'
            }
            local caller_log_off 0
            local hits 0
            local nlines 0
            tempname fh
            file open `fh' using "`rlog'", read text
            file read `fh' line
            while r(eof) == 0 {
                local ++nlines
                if regexm(`"`line'"', "\{(pstd|phang|pmore|pin|p_end|psee|synopt|p2col|cmd:|it:|bf:|opt |opth |helpb |hline|title:|marker |dlgtab:|break)") | ///
                    regexm(`"`line'"', "\{helpb") {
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
    }
    local rc = _rc
    if `render_log_open' capture log close _qarender
    if `caller_log_off' capture log on _pkgrel
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

capture noisily {
    local sthlps : dir "`pkg_dir'" files "*.sthlp"
    local n_sthlps : word count `sthlps'
    assert `n_sthlps' > 0
    local paths ""
    foreach s of local sthlps {
        local paths "`paths' `pkg_dir'/`s'"
    }
    _qa_sthlp_render `paths'
    assert r(nbad) == 0

    * Positive controls: prove the oracle catches directives split after a
    * colon and before the separating space.
    tempname bfh
    local broken "`output_dir'/_render_probe.sthlp"
    file open `bfh' using "`broken'", write replace text
    file write `bfh' "{smcl}" _n
    file write `bfh' "{title:Render probe}" _n _n
    file write `bfh' "{pstd}" _n
    file write `bfh' "A directive split across a source newline: {bf:broken" _n
    file write `bfh' "directive} renders as literal markup." _n
    file close `bfh'
    _qa_sthlp_render `broken'
    assert r(nbad) == 1

    local broken_prespace "`output_dir'/_render_probe_prespace.sthlp"
    file open `bfh' using "`broken_prespace'", write replace text
    file write `bfh' "{smcl}" _n
    file write `bfh' "{title:Render probe}" _n _n
    file write `bfh' "{pstd}" _n
    file write `bfh' "A directive split before its argument: {helpb" _n
    file write `bfh' "broken} renders as literal markup." _n
    file close `bfh'
    _qa_sthlp_render `broken_prespace'
    assert r(nbad) == 1
}
local render_rc = _rc
capture erase "`broken'"
capture erase "`broken_prespace'"
if `render_rc' == 0 {
    display as result "  PASS: all shipped .sthlp files render cleanly and the positive control is detected"
    local ++pass_count
}
else {
    display as error "  FAIL: rendered .sthlp gate (rc=`render_rc')"
    local ++fail_count
}

**# Help Viewer synopt-width gate

capture noisily {
    confirm file "`sthlp_width_checker'"
    tempfile width_status width_probe_status
    shell `python_cmd' "`sthlp_width_checker'" "`pkg_dir'" ///
        --result-file "`width_status'"
    tempname width_fh
    file open `width_fh' using "`width_status'", read text
    file read `width_fh' width_line
    file close `width_fh'
    assert "`width_line'" == "PASS"

    * Positive control: synoptset 28 has a 43-character description cap.
    local width_probe "`output_dir'/_synopt_width_probe.sthlp"
    tempname width_probe_fh
    file open `width_probe_fh' using "`width_probe'", write replace text
    file write `width_probe_fh' "{smcl}" _n
    file write `width_probe_fh' "{synoptset 28 tabbed}{...}" _n
    file write `width_probe_fh' ///
        "{synopt:{opt probe}}This deliberately over-wide description must be rejected by the checker.{p_end}" _n
    file write `width_probe_fh' "{hline}" _n
    file close `width_probe_fh'
    shell `python_cmd' "`sthlp_width_checker'" "`width_probe'" ///
        --result-file "`width_probe_status'"
    file open `width_fh' using "`width_probe_status'", read text
    file read `width_fh' width_probe_line
    file close `width_fh'
    assert "`width_probe_line'" == "FAIL"
    capture erase "`width_probe'"
}
if _rc == 0 {
    display as result "  PASS: synopt descriptions fit the Viewer and the positive control is detected"
    local ++pass_count
}
else {
    display as error "  FAIL: synopt Viewer-width gate (rc=`=_rc')"
    local ++fail_count
    capture erase "`width_probe'"
}



**# Migrated: demo artifacts regenerate

* test_demo_artifacts.do - Run repo-only demo and verify produced artifacts

clear all
set more off
set varabbrev off
version 17.0


local qa_dir "`c(pwd)'"
local pkg_dir = regexr("`qa_dir'", "/qa$", "")
* Strip only the terminal package directory. A scratch parent may itself
* contain "tabtools" (for example /tmp/tabtools-audit-*/tabtools).
local repo_dir = regexr("`pkg_dir'", "/tabtools$", "")
if "`repo_dir'" == "`pkg_dir'" {
    display as error "could not derive the repository root from `pkg_dir'"
    exit 198
}
local tracked_demo_dir "`pkg_dir'/demo"
local old_pwd "`c(pwd)'"
* Derive the staging directory from a process-unique tempfile path. tempname
* alone is deterministic across sessions, while c(pid) is undefined in Stata
* 16/17 and silently collapses to an empty string in a quoted path.
tempfile _demo_stage_token
local demo_stage_root "`_demo_stage_token'_tabtools_demo_release"
local demo_stage_pkg "`demo_stage_root'/tabtools"
local demo_dir "`demo_stage_pkg'/demo"
local demo_compare "`qa_dir'/tools/compare_demo_tree.py"

local skip_count = 0
local failed_tests ""

capture confirm file "`repo_dir'/_data/cohort.dta"
local has_data = (_rc == 0)
capture confirm file "`repo_dir'/tc_schemes/stata.toc"
local has_scheme = (_rc == 0)
capture confirm file "`repo_dir'/logdoc/stata.toc"
local has_logdoc = (_rc == 0)

if !`has_data' | !`has_scheme' | !`has_logdoc' {
    display as error "  FAIL: required repo-only demo assets are not available"
    local ++fail_count
    local failed_tests "`failed_tests' demo_prerequisites"
}
else {
    capture noisily {
        shell rm -rf "`demo_stage_root'"
        shell mkdir -p "`demo_stage_pkg'"
        * Never seed the regenerated inventory with the tracked workbooks.
        shell rsync -a --exclude 'demo/demo_*.xlsx' --exclude 'qa/output/' --exclude '*.log' --exclude '*.smcl' ///
            "`pkg_dir'/" "`demo_stage_pkg'/"
        shell ln -s "`repo_dir'/_data" "`demo_stage_root'/_data"
        shell ln -s "`repo_dir'/tc_schemes" "`demo_stage_root'/tc_schemes"
        shell ln -s "`repo_dir'/logdoc" "`demo_stage_root'/logdoc"
        confirm file "`demo_dir'/demo_tabtools.do"
        confirm file "`demo_stage_root'/_data/cohort.dta"
        confirm file "`demo_stage_root'/tc_schemes/stata.toc"
        confirm file "`demo_stage_root'/logdoc/stata.toc"
    }
    local demo_stage_rc = _rc
    if `demo_stage_rc' {
        display as error "  FAIL: demo staging copy could not be created (rc=`demo_stage_rc')"
        local ++fail_count
        local failed_tests "`failed_tests' demo_stage"
    }

    **# Run Demo
    capture noisily {
        assert `demo_stage_rc' == 0
        cd "`demo_dir'"
        local seeded : dir "." files "demo_*.xlsx"
        assert `"`seeded'"' == ""
        * The demo emits its own RESULT. Give it a separate batch log
        * and verify its receipt before the suite issues its own.
        tempname profilefh
        file open `profilefh' using "profile.do", write text replace
        file write `profilefh' "set processors 1" _n
        file close `profilefh'
        tempfile demo_status
        shell "`c(sysdir_stata)'stata-mp" -b do demo_tabtools.do
        shell python3 "`qa_dir'/tools/check_suite_result.py" demo_tabtools ///
            "demo_tabtools.log" --status "`demo_status'"
        tempname statusfh
        file open `statusfh' using "`demo_status'", read text
        file read `statusfh' demo_result
        file close `statusfh'
        assert "`demo_result'" == "PASS"
        cd "`old_pwd'"
        quietly import excel using "`demo_dir'/demo_tabcell.xlsx", describe
        assert r(N_worksheet) >= 1 & !missing(r(N_worksheet))
    }
    local demo_rc = _rc
    capture cd "`old_pwd'"
    if `demo_rc' == 0 {
        display as result "  PASS: demo/demo_tabtools.do runs from demo directory"
        local ++pass_count
    }
    else {
        display as error "  FAIL: demo/demo_tabtools.do run (rc=`demo_rc')"
        local ++fail_count
        local failed_tests "`failed_tests' demo_run"
    }

    **# Verify Artifacts
    capture noisily {
        * The workbook inventory is what the demo run produced, checked three
        * ways below: it must contain every workbook the demo documents
        * (required_xlsx), equal the tracked inventory and content
        * (compare_demo_tree.py), and match the README's stated counts.
        * A hand-kept list and a literal sheet count went stale at 2.3.1:
        * the demo gained demo_ratetab/outtab/tabcell.xlsx and new sheets
        * (82 regenerated in the 13 listed workbooks, 102 in all 16) while
        * this gate still listed 13 workbooks and pinned 77, so the gate
        * was red on main from fe700833.
        local required_xlsx ///
            demo_table1.xlsx demo_desctab.xlsx demo_regtab.xlsx ///
            demo_regtab_models.xlsx demo_comptab.xlsx demo_effecttab.xlsx ///
            demo_stratetab.xlsx demo_crosstab.xlsx ///
            demo_survtab.xlsx demo_hrcomptab.xlsx demo_puttab.xlsx ///
            demo_stacktab.xlsx demo_ratetab.xlsx demo_outtab.xlsx ///
            demo_tabcell.xlsx
        local xlsx_files : dir "`demo_dir'" files "demo_*.xlsx"
        local xlsx_files : list clean xlsx_files
        local xlsx_files : list sort xlsx_files
        local _xlsx_missing : list required_xlsx - xlsx_files
        if "`_xlsx_missing'" != "" {
            display as error "  demo did not produce: `_xlsx_missing'"
        }
        assert "`_xlsx_missing'" == ""
        local n_workbooks : word count `xlsx_files'
        local tracked_xlsx : dir "`tracked_demo_dir'" files "demo_*.xlsx"
        local tracked_xlsx : list clean tracked_xlsx
        local tracked_xlsx : list sort tracked_xlsx
        if !`: list xlsx_files === tracked_xlsx' {
            display as error "  regenerated workbooks: `xlsx_files'"
            display as error "  tracked workbooks:     `tracked_xlsx'"
        }
        assert `: list xlsx_files === tracked_xlsx'
        local tracked_sheets 0
        foreach f of local tracked_xlsx {
            quietly import excel using "`tracked_demo_dir'/`f'", describe
            local tracked_sheets = `tracked_sheets' + r(N_worksheet)
        }

        local actual_sheets 0
        confirm file "`checker'"
        assert "`python_cmd'" != ""
        foreach f of local xlsx_files {
            local artifact "`demo_dir'/`f'"
            confirm file "`artifact'"
            import excel using "`artifact'", describe
            local nsheets = r(N_worksheet)
            assert !missing(`nsheets') & `nsheets' > 0
            local actual_sheets = `actual_sheets' + `nsheets'
            forvalues s = 1/`nsheets' {
                local sheet_`s' `"`r(worksheet_`s')'"'
            }
            import excel "`artifact'", cellrange(A1:A1) clear

            forvalues s = 1/`nsheets' {
                import excel using "`artifact'", sheet(`"`sheet_`s''"') clear allstring
                foreach v of varlist _all {
                    quietly count if strpos(`v', "Table X.") > 0
                    assert r(N) == 0

                    quietly count if strpos(`v', "* p<0.05") > 0 ///
                        & strpos(substr(`v', strpos(`v', "* p<0.05") + 1, .), "* p<0.05") > 0
                    assert r(N) == 0

                    quietly count if strpos(`v', ",  ") > 0 ///
                        & strpos(`v', "(") > 0 & strpos(`v', ")") > 0
                    assert r(N) == 0
                }
            }

            tempfile width_status
            shell "`python_cmd'" "`checker'" "`artifact'" --all-col-widths-fit 1 4 ///
                --quiet --result-file "`width_status'"
            tempname widthfh
            file open `widthfh' using "`width_status'", read text
            file read `widthfh' width_line
            file close `widthfh'
            assert substr("`width_line'", 1, 4) == "PASS"
        }
        * The sheet count is not derived from the README (that would be
        * vacuous) but from two independent sources that must agree: the
        * regenerated workbooks and the tracked ones. The README must then
        * state exactly that count; a demo that adds a sheet without the
        * tracked assets and README following fails here, as 3c5f99c0
        * (80 -> 82) and fe700833 (77 -> 102) would have.
        display as text "  demo: `n_workbooks' workbooks, `actual_sheets' sheets regenerated, `tracked_sheets' tracked"
        assert `actual_sheets' == `tracked_sheets'
        * The README's demo table states one sheet count per workbook
        * (a row beginning with the demo path and "N sheets"). Each must equal the sheet
        * count of the regenerated workbook, and the table must list exactly
        * the regenerated workbooks.
        local readme_wb_total 0
        foreach f of local xlsx_files {
            quietly import excel using "`demo_dir'/`f'", describe
            local _ns = r(N_worksheet)
            tempfile readme_hit
            shell grep -cE "[|] .demo/`f'. [|] `_ns' sheet" "`pkg_dir'/README.md" > "`readme_hit'"
            tempname readmefh
            file open `readmefh' using "`readme_hit'", read text
            file read `readmefh' readme_line
            file close `readmefh'
            if real(strtrim("`readme_line'")) != 1 {
                display as error "  README demo table: `f' should state `_ns' sheet(s)"
            }
            assert real(strtrim("`readme_line'")) == 1
            local ++readme_wb_total
        }
        assert `readme_wb_total' == `n_workbooks'
        tempfile readme_rows
        shell grep -cE "^[|] .demo/demo_[a-z0-9_]+[.]xlsx. [|]" "`pkg_dir'/README.md" > "`readme_rows'"
        tempname readmefh2
        file open `readmefh2' using "`readme_rows'", read text
        file read `readmefh2' readme_rows_line
        file close `readmefh2'
        assert real(strtrim("`readme_rows_line'")) == `n_workbooks'

        tempfile demo_compare_status
        shell python3 "`demo_compare'" "`tracked_demo_dir'" "`demo_dir'" ///
            --status-file "`demo_compare_status'"
        tempname democmpfh
        file open `democmpfh' using "`demo_compare_status'", read text
        file read `democmpfh' demo_compare_line
        * Surface WHY the comparison failed. The status file's later lines carry
        * the specific mismatch (which workbook, which Markdown line, which PNG
        * geometry); without echoing them a failure here says only "rc=9" and
        * the staging tree is deleted before anyone can look at it.
        if strpos(`"`demo_compare_line'"', "PASS `n_workbooks' workbooks") != 1 {
            display as error `"  demo comparison status: `demo_compare_line'"'
            local _dcl = 0
            file read `democmpfh' demo_compare_detail
            while r(eof) == 0 & `_dcl' < 12 {
                display as error `"    `demo_compare_detail'"'
                local ++_dcl
                file read `democmpfh' demo_compare_detail
            }
        }
        file close `democmpfh'
        assert strpos(`"`demo_compare_line'"', "PASS `n_workbooks' workbooks") == 1
    }
    if _rc == 0 {
        display as result "  PASS: demo workbooks are readable, width-fit, and free of release text anomalies"
        local ++pass_count
    }
    else {
        display as error "  FAIL: demo artifact verification (rc=`=_rc')"
        local ++fail_count
        local failed_tests "`failed_tests' demo_artifacts"
    }

    **# eplot integration demo runs and regenerates both forest PNGs
    * Guards the documented table-to-forest-plot workflow (regtab/comptab
    * eplotframe() -> eplot) against silent API drift. Requires the eplot
    * sibling package; its absence is a recorded release-gate failure.
    capture confirm file "`repo_dir'/eplot/eplot.pkg"
    local has_eplot = (_rc == 0)
    if !`has_eplot' {
        display as error "  SKIP: eplot demo (eplot sibling package not present in tree)"
        local ++skip_count
        local failed_tests "`failed_tests' eplot_demo_skipped"
    }
    else {
        capture noisily {
            capture shell rm -f "`demo_stage_root'/eplot"
            shell ln -s "`repo_dir'/eplot" "`demo_stage_root'/eplot"
            confirm file "`demo_stage_root'/eplot/eplot.pkg"
            * The eplot demo derives all paths from c(pwd) = repo root and writes
            * its PNGs to tabtools/demo/ under that root.
            capture erase "`demo_dir'/forest_regtab.png"
            capture erase "`demo_dir'/forest_comptab.png"
            cd "`demo_stage_root'"
            do "tabtools/demo/demo_tabtools_eplot.do"
            cd "`old_pwd'"
            * Both forest plots must regenerate as non-empty PNGs.
            foreach plot in forest_regtab forest_comptab {
                local png "`demo_dir'/`plot'.png"
                confirm file "`png'"
                tempname image
                file open `image' using "`png'", read binary
                file seek `image' eof
                file seek `image' query
                local bytes = r(loc)
                file close `image'
                assert !missing(`bytes') & `bytes' > 0
            }
            * Confirm the tracked assets exist to compare against.
            confirm file "`tracked_demo_dir'/forest_regtab.png"
            confirm file "`tracked_demo_dir'/forest_comptab.png"
        }
        local eplot_rc = _rc
        capture cd "`old_pwd'"
        if `eplot_rc' == 0 {
            display as result "  PASS: demo_tabtools_eplot.do runs and regenerates both forest PNGs"
            local ++pass_count
        }
        else {
            display as error "  FAIL: eplot integration demo (rc=`eplot_rc')"
            local ++fail_count
            local failed_tests "`failed_tests' eplot_demo"
        }
    }
}
capture cd "`old_pwd'"
capture shell rm -rf "`demo_stage_root'"


**# Migrated: golden-output baseline digests

local baseline_dir "`qa_dir'/baseline"
local summary_dir "`baseline_dir'/summaries"
local manifest_file "`baseline_dir'/baseline_manifest.tsv"


* Assert a summarize_xlsx.py verdict file says PASS. Stata's `shell` does not
* propagate the tool's exit code to _rc, so the comparison result must be read
* from the --status-file the tool writes and asserted here.
capture program drop _assert_summary_status
program define _assert_summary_status
    args status_file
    capture confirm file "`status_file'"
    if _rc {
        display as error "summary status file not written: `status_file'"
        exit 459
    }
    tempname fh
    file open `fh' using "`status_file'", read text
    file read `fh' _line
    file close `fh'
    if substr("`_line'", 1, 4) != "PASS" {
        display as error "summary comparison failed: `_line'"
        exit 9
    }
end

**# T1: Manifest lists only passing, materialized baseline summary artifacts
capture noisily {
    capture confirm file "`manifest_file'"
    assert _rc == 0

    preserve
    import delimited "`manifest_file'", varnames(1) stringcols(_all) clear
    assert _N >= 13
    forvalues i = 1/`=_N' {
        assert status[`i'] == "PASS"
        assert xlsx[`i'] != ""
        assert summary_file[`i'] != ""
        local _summary = summary_file[`i']
        capture confirm file "`pkg_dir'/`_summary'"
        assert _rc == 0
    }
    restore
}
if _rc == 0 {
    display as result "  PASS: T1 - baseline manifest summaries are present and PASS"
    local ++pass_count
}
else {
    display as error "  FAIL: T1 - baseline manifest has missing summaries or non-PASS rows (rc=`=_rc')"
    local ++fail_count
}

**# T2: Every summary carries a content-sensitive digest and never SKIP
capture noisily {
    preserve
    import delimited "`manifest_file'", varnames(1) stringcols(_all) clear
    forvalues i = 1/`=_N' {
        local _summary = "`pkg_dir'/" + summary_file[`i']
        tempname fh
        file open `fh' using "`_summary'", read text
        file read `fh' _header
        file read `fh' _row
        file close `fh'
        assert strpos(`"`_header'"', "content_digest") > 0
        assert strpos(`"`_header'"', "nonempty_text_count") > 0
        assert substr(`"`_row'"', 1, 4) == "PASS"
        assert strpos(`"`_row'"', "SKIP") == 0
    }
    restore
}
if _rc == 0 {
    display as result "  PASS: T2 - baseline summaries include payload digests with no SKIP rows"
    local ++pass_count
}
else {
    display as error "  FAIL: T2 - baseline summaries are missing digest data or contain SKIP (rc=`=_rc')"
    local ++fail_count
}

**# T3: crosstab 2x2 current output matches baseline payload digest
capture noisily {
    local xlsx "`output_dir'/_baseline_crosstab_2x2.xlsx"
    local actual "`output_dir'/_baseline_crosstab_2x2.tsv"
    capture erase "`xlsx'"
    capture erase "`actual'"
    clear
    input byte outcome byte exposure int freq
    0 0 40
    0 1 20
    1 0 10
    1 1 30
    end
    expand freq
    crosstab outcome exposure, xlsx("`xlsx'") sheet("Cross2x2") ///
        title("Refactor Baseline: crosstab 2x2")
    local status "`output_dir'/_baseline_crosstab_2x2_status.txt"
    capture erase "`status'"
    shell `python_cmd' "`summary_tool'" "`xlsx'" --sheet "Cross2x2" ///
        --result-file "`actual'" ///
        --expect-file "`summary_dir'/crosstab_2x2_chi2.tsv" ///
        --compare-columns status sheet title max_row max_col n_merges nonempty_text_count content_digest ///
        --status-file "`status'"
    _assert_summary_status "`status'"
    capture erase "`status'"
}
if _rc == 0 {
    display as result "  PASS: T3 - crosstab baseline payload reproduces"
    local ++pass_count
}
else {
    display as error "  FAIL: T3 - crosstab baseline payload changed (rc=`=_rc')"
    local ++fail_count
}

**# T4: regtab single-model current output matches baseline payload digest
capture noisily {
    local xlsx "`output_dir'/_baseline_regtab_single.xlsx"
    local actual "`output_dir'/_baseline_regtab_single.tsv"
    capture erase "`xlsx'"
    capture erase "`actual'"
    sysuse auto, clear
    collect clear
    collect: regress price mpg weight i.foreign
    regtab, xlsx("`xlsx'") sheet("Single") title("Refactor Baseline: regtab single")
    local status "`output_dir'/_baseline_regtab_single_status.txt"
    capture erase "`status'"
    shell `python_cmd' "`summary_tool'" "`xlsx'" --sheet "Single" ///
        --result-file "`actual'" ///
        --expect-file "`summary_dir'/regtab_single_model.tsv" ///
        --compare-columns status sheet title max_row max_col n_merges nonempty_text_count content_digest ///
        --status-file "`status'"
    _assert_summary_status "`status'"
    capture erase "`status'"
}
if _rc == 0 {
    display as result "  PASS: T4 - regtab baseline payload reproduces"
    local ++pass_count
}
else {
    display as error "  FAIL: T4 - regtab baseline payload changed (rc=`=_rc')"
    local ++fail_count
}

**# T5: table1_tc current output matches baseline payload digest
capture noisily {
    local xlsx "`output_dir'/_baseline_table1_auto.xlsx"
    local actual "`output_dir'/_baseline_table1_auto.tsv"
    capture erase "`xlsx'"
    capture erase "`actual'"
    sysuse auto, clear
    table1_tc, by(foreign) vars(price auto \ mpg auto \ rep78 auto \ headroom auto) ///
        xlsx("`xlsx'") sheet("Auto") title("Refactor Baseline: table1 auto")
    local status "`output_dir'/_baseline_table1_auto_status.txt"
    capture erase "`status'"
    shell `python_cmd' "`summary_tool'" "`xlsx'" --sheet "Auto" ///
        --result-file "`actual'" ///
        --expect-file "`summary_dir'/table1_tc_autodetect.tsv" ///
        --compare-columns status sheet title max_row max_col n_merges nonempty_text_count content_digest ///
        --status-file "`status'"
    _assert_summary_status "`status'"
    capture erase "`status'"
}
if _rc == 0 {
    display as result "  PASS: T5 - table1_tc baseline payload reproduces"
    local ++pass_count
}
else {
    display as error "  FAIL: T5 - table1_tc baseline payload changed (rc=`=_rc')"
    local ++fail_count
}


**# Summary
local test_count = `pass_count' + `fail_count' + `skip_count'
display ""
display as result "Results: `pass_count'/`test_count' passed, `fail_count' failed, `skip_count' skipped"
if `fail_count' > 0 | `skip_count' > 0 {
    display as error "SOME TESTS FAILED"
    display "RESULT: test_package_release tests=`test_count' pass=`pass_count' fail=`fail_count' skip=`skip_count'"
    log close _pkgrel
    exit 1
}
display as result "ALL TESTS PASSED"
display "RESULT: test_package_release tests=`test_count' pass=`pass_count' fail=`fail_count' skip=`skip_count'"
log close _pkgrel
