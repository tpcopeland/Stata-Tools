*! datamvp Version 2.1.4  2026/12/16
*! Fork of mvpatterns 2.0.0 by Jeroen Weesie (STB-61: dm91)
*! Author: Timothy P Copeland, Karolinska Institutet
*! Missing value pattern analysis with enhanced features

program define datamvp, rclass byable(onecall)
    version 16.0
    * by: (2.1.1, F10).  Stata prints each group's "-> var = value" header
    * before a byable(recall) program body runs, so a safe check made in
    * the body came after the first header had shown a protected value.
    * Under safe the by variables are checked here, before any header;
    * the groups are then dispatched to the body, which is unchanged.
    if _by() {
        local _uservarabbrev `c(varabbrev)'
        set varabbrev off
        capture noisily {
            mata: st_local("_nomask_explicit", strofreal(_datamap_nomask_explicit(st_local("0"))))
            syntax [anything(everything)] [, SAFE GENerate(name) SAVE(string) GSAVing(string asis) *]
            // A second group would overwrite the first group's file or
            // frame, or fail after generating variables for just one group.
            if "`generate'" != "" | `"`macval(save)'"' != "" | `"`macval(gsaving)'"' != "" {
                di as err "generate(), save(), and gsaving() may not be combined with by:"
                exit 198
            }
            local _safe = ("`safe'" != "")
            // the body's session-default read, so the same calls fail
            if `"$DATAMAP_DQ"' != "" & !`_safe' {
                local _dqrc = 0
                if `_nomask_explicit' {
                    capture _datamap_dqdefaults
                    local _dqrc = _rc
                }
                else _datamap_dqdefaults
                if !`_dqrc' & r(safe) == 1 local _safe = 1
            }
            if `_safe' {
                if `_nomask_explicit' {
                    di as err "safe cannot be combined with nomaskrare"
                    exit 198
                }
                _datamvp_safe_gvchk `_byvars'
            }
        }
        local rc = _rc
        set varabbrev `_uservarabbrev'
        if `rc' exit `rc'
        capture noisily by `_byvars' `_byrc0': _datamvp_run `macval(0)'  // stata-dev-ignore: capture-rc — if/else branches: only one capture runs; _rc is read on the next line after the else
    }
    else capture noisily _datamvp_run `macval(0)'
    // the body posts its analytical r() before a failing graph or file
    // step; forward it on the error path too, then return the error
    local rc = _rc
    return add
    if `rc' exit `rc'
end

* safe: refuse an identifier, a date, or text holding a digit as a group
* variable, whose values datamvp prints (by headers, bytable() rows, gby()
* and over() keys).  Used by the by: dispatch above and by the body.
capture program drop _datamvp_safe_gvchk
program define _datamvp_safe_gvchk
    version 16.0
    local _gvchk : list uniq 0
    if "`_gvchk'" != "" {
        _datamap_idnames `_gvchk'
        local _bad "`r(names)'"
        foreach v of local _gvchk {
            capture confirm string variable `v'
            if !_rc {
                qui count if ustrregexm(`v', "\p{Nd}")
                if r(N) local _bad "`_bad' `v'"
            }
            else if regexm("`: format `v''", "^%-?(t|d)") local _bad "`_bad' `v'"
        }
        local _bad : list uniq _bad
        if "`_bad'" != "" {
            di as err "safe: a group variable's values are printed; `_bad' is an identifier, a date, or text holding a digit"
            exit 198
        }
    }
end

* Read the native graph's saving() option without disturbing the command's
* parsed varlist, if/in qualifiers or other graph options.
capture program drop _datamvp_graphsave
program define _datamvp_graphsave, nclass
    version 16.0
    local _vao = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax [, SAVing(string asis) *]
        c_local _passsave `"`macval(saving)'"'
    }
    local rc = _rc
    set varabbrev `_vao'
    if `rc' exit `rc'
end

* The command body: byable(recall), reached through datamvp above.
capture program drop _datamvp_run
program define _datamvp_run, rclass byable(recall) sortpreserve
    version 16.0
    local _legacy_globals : all globals
    foreach g in S_1 S_2 S_FN S_FNDATE S_1_full ReS_Call ReS_j ReS_jv ///
        ReS_jv2 ReS_i ReS_Xij Res_Xi ReS_atwl ReS_str rVANS rtmpST {
        local _had_`g' : list g in _legacy_globals
        mata: st_local("_old_" + st_local("g"), st_global(st_local("g")))
        // in Mata: a saved value ending in an unmatched ` (S_FNDATE keeps
        // only 17 characters) opened a compound quote here, r(132)
        mata: st_local("_had_" + st_local("g"), strofreal(st_local("_had_" + st_local("g")) == "1" | st_local("_old_" + st_local("g")) != ""))
    }

    local _uservarabbrev `c(varabbrev)'
    mata: st_local("_nomask_explicit", strofreal(_datamap_nomask_explicit(st_local("0"))))
    local _return_ready = 0
    local _owned_preserved = 0
    local _return_has_missby = 0
    local _anymask = 0
    local _vmask = 0
    local _npooled = 0
    local _return_has_monotone = 0
    local _return_has_corr = 0
    local _corr_frame = 0
    set varabbrev off
    capture noisily {

    // Validate supplied numbers with Stata's own parser before the
    // defaults below can turn an explicit -999999999 into an omission.
    syntax [anything(everything)] [, MINMissing(integer 0) MAXMissing(integer 0) ///
        TOP(integer 0) GROUPgap(real 0) MINCell(integer 0) *]
    foreach opt in minmissing maxmissing top groupgap mincell {
        if ``opt'' < 0 | missing(``opt'') {
            di as err "`opt'() must be non-negative"
            exit 198
        }
    }

    syntax [varlist] [if] [in] [, ///
        Minfreq(integer 1)      /// minimum frequency to display
        noTable                 /// suppress variable table
        SKip                    /// spaces every 5 vars
        SOrt                    /// sort vars by missingness
        noDrop                  /// keep vars with no missing
        Percent                 /// show percentages
        CUmulative              /// show cumulative freq/pct
        Ascending               /// sort patterns ascending
        MINMissing(integer -999999999)  /// min # missing vars in pattern
        MAXMissing(integer -999999999)  /// max # missing vars in pattern
        GENerate(name)          /// generate missingness indicators
        SAVE(string)            /// save patterns to file
        CORrelate               /// show tetrachoric correlations
        MONotone                /// test for monotone missingness
        Wide                    /// compact display
        noSUmmary               /// suppress summary statistics
        GRaph(string)           /// graph type: bar, patterns, matrix, correlation
        SCHeme(string)          /// graph scheme
        /// Enhanced graph options
        TItle(string asis)      /// graph title
        SUBtitle(string asis)   /// graph subtitle
        GName(string)           /// graph name for saving in memory
        GSAVing(string asis)    /// save graph to file
        noDRAW                  /// suppress graph display
        /// Bar chart options
        BARColor(string)        /// bar fill color
        HORizontal              /// horizontal bars (default for bar)
        VERtical                /// vertical bars
        /// Pattern chart options
        TOP(integer -999999999) /// number of top patterns to show
        /// Matrix heatmap options
        MISSColor(string)       /// color for missing values
        OBSColor(string)        /// color for observed values
        /// Correlation heatmap options
        TEXTLabels              /// show correlation values in cells
        COLORRamp(string)       /// color ramp: bluered (default), redblue, grayscale
        /// Stratification options for graphs
        GBy(varname)            /// stratify graphs by categorical variable
        OVER(varname)           /// overlay comparison by categorical variable
        STacked                 /// show stacked bar chart
        GROUPgap(real -999999999) /// gap between bar groups
        LEGendopts(string asis) /// pass-through legend options
        GRAPHOPTions(string asis) /// additional twoway options
        /// Small-cell control and missingness by group
        MINCell(integer -999999999) /// mask counts below #
        MASKrare                /// mask counts below mincell() (default 5)
        BYTable(varname)        /// percent missing by group
        VARLabels               /// variable labels on graph axes and keys
        SAFE                    /// agent-safe preset (2.0.0)
    ]

    // Overlapping ranges or wildcards must not count the same cell twice.
    local varlist : list uniq varlist

    * Session defaults from dataqa set: explicit option > session default
    // an explicit nomaskrare turns the session masking off, mincell() included
    local _safe = ("`safe'" != "")
    local _protect_ledger = 0
    if `"$DATAMAP_DQ"' != "" {
        // under nomaskrare the session string was never read (1.x); it is
        // read now only to find safe, which nomaskrare cannot turn off
        local _dqrc = 0
        if `_nomask_explicit' {
            capture _datamap_dqdefaults
            local _dqrc = _rc
        }
        else _datamap_dqdefaults
        if !`_dqrc' & r(safe) == 1 local _safe = 1
        if !`_dqrc' local _protect_ledger = (`"`r(ledger)'"' != "" | `"`r(baseledger)'"' != "")
        if !`_nomask_explicit' {
            if r(maskrare) & "`maskrare'" == "" local maskrare "maskrare"
            if `mincell' == -999999999 & r(mincell) >= 0 local mincell = r(mincell)
        }
    }
    if `mincell' == -999999999 local mincell = 0
    * safe (2.0.0, U2): maskrare with mincell(5) (a larger value wins), the
    * likely identifiers left out of the varlist (_datamap_idnames, the rule
    * datamap's exclude(auto) reads), no identifier, date or text holding a
    * digit as a group variable, and save() written with the table's
    * pooling.  Printed output and written files only; r() is not masked.
    if `_safe' {
        if `_nomask_explicit' {
            di as err "safe cannot be combined with nomaskrare"
            exit 198
        }
        local maskrare "maskrare"
        if `mincell' > 0 & `mincell' < 5 di as txt "note: safe raises mincell(`mincell') to 5"
        if `mincell' < 5 local mincell = 5
        _datamap_idnames `varlist'
        local _safe_ex "`r(names)'"
        if "`_safe_ex'" != "" {
            local varlist : list varlist - _safe_ex
            di as txt "note: safe excludes likely identifier(s): `_safe_ex'"
            if "`varlist'" == "" {
                di as err "safe: no variables left after the likely identifiers are excluded"
                exit 102
            }
        }
        local _gvchk "`gby' `over' `bytable'"
        if _by() local _gvchk "`_gvchk' `_byvars'"
        _datamvp_safe_gvchk `_gvchk'
    }
    * Mask threshold m: mincell() when given, 5 under maskrare alone.  With
    * m > 0 no count from 1 to m-1 is printed, and no percentage or
    * complement from which one could be recovered.
    local _m = `mincell'
    if "`maskrare'" != "" & `_m' == 0 local _m = 5

    * title()/subtitle() arrive asis.  Text before a top-level comma becomes
    * quoted, escaped graph lines ("a" "b" is two lines, unquoted text one
    * literal line); suboptions after it pass to the native option.
    mata: _datamvp_graph_parse("title")
    mata: _datamvp_graph_parse("subtitle")

    local _user_minmissing = (`minmissing' != -999999999)
    local _user_maxmissing = (`maxmissing' != -999999999)
    local _user_top = (`top' != -999999999)
    local _user_groupgap = (`groupgap' != -999999999)
    local _user_legendopts = (`"`legendopts'"' != "")

    if `minfreq' < 1 {
        di as err "minfreq() must be at least 1"
        exit 198
    }
    if !`_user_minmissing' local minmissing = -1
    if !`_user_maxmissing' local maxmissing = -1
    if !`_user_top' local top = 20
    if !`_user_groupgap' local groupgap = 0

    * Validate graph-related options require graph()
    if "`graph'" == "" {
        if "`scheme'" != "" {
            di as err "option {bf:scheme()} requires {bf:graph()} option"
            exit 198
        }
        if `"`macval(title)'`macval(title_sub)'"' != "" | ///
            `"`macval(subtitle)'`macval(subtitle_sub)'"' != "" {
            di as err "options {bf:title()} and {bf:subtitle()} require {bf:graph()} option"
            exit 198
        }
        if "`gname'" != "" | `"`gsaving'"' != "" | "`draw'" != "" {
            di as err "options {bf:gname()}, {bf:gsaving()}, {bf:nodraw} require {bf:graph()} option"
            exit 198
        }
        if `"`graphoptions'"' != "" {
            di as err "option {bf:graphoptions()} requires {bf:graph()} option"
            exit 198
        }
        if `_user_groupgap' | `_user_legendopts' {
            di as err "options {bf:groupgap()} and {bf:legendopts()} require {bf:graph()} option"
            exit 198
        }
    }

    * Validate bar-specific options
    if "`barcolor'" != "" | "`horizontal'" != "" | "`vertical'" != "" {
        if "`graph'" == "" | ("`graph'" != "" & !strpos(lower("`graph'"), "bar") & !strpos(lower("`graph'"), "pattern")) {
            di as err "options {bf:barcolor()}, {bf:horizontal}, {bf:vertical} require graph(bar) or graph(patterns)"
            exit 198
        }
    }
    if "`horizontal'" != "" & "`vertical'" != "" {
        di as err "cannot specify both {bf:horizontal} and {bf:vertical}"
        exit 198
    }

    * Validate matrix-specific options
    if "`misscolor'" != "" | "`obscolor'" != "" {
        if "`graph'" == "" | !strpos(lower("`graph'"), "matrix") {
            di as err "options {bf:misscolor()} and {bf:obscolor()} require graph(matrix)"
            exit 198
        }
    }

    * Validate correlation-specific options
    if "`textlabels'" != "" | "`colorramp'" != "" {
        if "`graph'" == "" | lower("`graph'") != "correlation" {
            di as err "options {bf:textlabels} and {bf:colorramp()} require graph(correlation)"
            exit 198
        }
    }
    if "`colorramp'" != "" & !inlist("`colorramp'", "bluered", "redblue", "grayscale") {
        di as err "colorramp() must be one of: bluered, redblue, grayscale"
        exit 198
    }

    if "`varlabels'" != "" {
        if "`graph'" == "" | strpos(lower("`graph'"), "pattern") {
            di as err "option {bf:varlabels} requires graph(bar), graph(matrix), or graph(correlation)"
            exit 198
        }
    }

    * Validate stratification options (gby, over, stacked)
    if "`gby'" != "" | "`over'" != "" | "`stacked'" != "" {
        if "`graph'" == "" {
            di as err "options {bf:gby()}, {bf:over()}, and {bf:stacked} require {bf:graph()} option"
            exit 198
        }
    }
    if "`gby'" != "" & "`over'" != "" {
        di as err "cannot specify both {bf:gby()} and {bf:over()}"
        exit 198
    }
    if "`stacked'" != "" {
        if "`graph'" == "" | !inlist(lower("`graph'"), "bar") {
            di as err "option {bf:stacked} requires graph(bar)"
            exit 198
        }
    }
    if "`gby'" != "" {
        capture confirm numeric variable `gby'
        if _rc != 0 {
            capture confirm string variable `gby'
            if _rc != 0 {
                di as err "gby() variable `gby' not found"
                exit 111
            }
        }
    }
    if "`over'" != "" {
        capture confirm numeric variable `over'
        if _rc != 0 {
            capture confirm string variable `over'
            if _rc != 0 {
                di as err "over() variable `over' not found"
                exit 111
            }
        }
    }

    * Validate top() option
    if `top' < 1 {
        di as err "top() must be at least 1"
        exit 198
    }

    * Sanitize file paths (security)
    local _savefile = 0
    if `"`macval(save)'"' != "" {
        if regexm(`"`macval(save)'"', "[;&|><\$\`]") | strpos(`"`macval(save)'"', char(34)) {
            di as err "save() contains invalid characters"
            exit 198
        }
        local _savefile = strpos("`save'", ".") | strpos("`save'", "/") | strpos("`save'", "\")
        if !`_savefile' {
            // frame drop accepts a list, whereas frame put needs one name.
            mata: st_local("_oneframe", strofreal(st_isname(st_local("save"))))
            if !`_oneframe' {
                di as err "save() requires a single frame name or a file path"
                exit 198
            }
            if "`save'" == c(frame) {
                di as err "save(`save'): `save' is the current frame; name another frame or a file"
                exit 198
            }
        }
    }
    local _gspec `"`macval(gsaving)'"'
    if `"`macval(graphoptions)'"' != "" {
        _datamvp_graphsave, `macval(graphoptions)'
        if `"`macval(_passsave)'"' != "" {
            if _by() | `"`macval(_gspec)'"' != "" {
                di as err "graphoptions(saving()) may not be combined with by: or gsaving()"
                exit 198
            }
            local _gspec `"`macval(_passsave)'"'
        }
    }
    if `"`macval(_gspec)'"' != "" {
        if regexm(`"`macval(_gspec)'"', "[;&|><\$\`]") {
            di as err "gsaving() contains invalid characters"
            exit 198
        }
        gettoken _gfile _grest : _gspec, parse(",")
        // Graph save strips outer blanks even inside quotes. Compare that
        // same filename before checking the suffix and the active ledger.
        local _gfile = strtrim(`"`macval(_gfile)'"')
    }
    if `_savefile' | `"`macval(_gfile)'"' != "" {
        mata: _datamvp_checkpaths(`_savefile')
        if `_sourcehit' {
            di as err "save() or gsaving() would overwrite the dataset in memory; name another file"
            exit 198
        }
        if `_outputhit' {
            di as err "save() and gsaving() require separate files"
            exit 198
        }
        // Check both paths before the first write, including the default
        // extensions Stata adds to a suffixless file name.
        if `_protect_ledger' {
            foreach dest in save _gfile {
                if "`dest'" == "save" & !`_savefile' continue
                local path : copy local `dest'
                if `"`macval(path)'"' == "" continue
                mata: st_local("_ext", pathsuffix(st_local("path")))
                if "`_ext'" == "" local path = "`path'" + cond("`dest'" == "save", ".dta", ".gph")
                _dataqa_outputok, output(`"`path'"') who(datamvp)
            }
        }
    }

    * Validate minmissing/maxmissing consistency
    if `minmissing' >= 0 & `maxmissing' >= 0 & `minmissing' > `maxmissing' {
        di as err "minmissing(`minmissing') cannot exceed maxmissing(`maxmissing')"
        exit 198
    }

    * Validate graph option
    local graphtype ""
    local matsample = 0
    local matsort = 0
    if "`graph'" != "" {
        local graphorig `"`graph'"'
        local graph = lower(strtrim(`"`graph'"'))
        gettoken graphhead graphrest : graph, parse(",")
        local graphhead = strtrim("`graphhead'")
        * Parse matrix suboptions strictly: matrix, sample(#) sort
        if "`graphhead'" == "matrix" {
            local graphtype "matrix"
            local graphrest = strtrim("`graphrest'")
            if "`graphrest'" != "" {
                if substr("`graphrest'", 1, 1) != "," {
                    di as err "graph(matrix) suboptions must follow a comma"
                    exit 198
                }
                local graphrest = strtrim(substr("`graphrest'", 2, .))
                if "`graphrest'" == "" | strpos("`graphrest'", ",") > 0 {
                    di as err "invalid graph(matrix) suboptions"
                    exit 198
                }
                local seen_sample = 0
                local seen_sort = 0
                while "`graphrest'" != "" {
                    gettoken graphopt graphrest : graphrest
                    local graphopt = strtrim("`graphopt'")
                    if regexm("`graphopt'", "^sample\(([0-9]+)\)$") {
                        if `seen_sample' {
                            di as err "sample() may be specified only once in graph(matrix)"
                            exit 198
                        }
                        local matsample = real(regexs(1))
                        if `matsample' < 1 {
                            di as err "graph(matrix) sample() must be positive"
                            exit 198
                        }
                        local seen_sample = 1
                    }
                    else if "`graphopt'" == "sort" {
                        if `seen_sort' {
                            di as err "sort may be specified only once in graph(matrix)"
                            exit 198
                        }
                        local matsort = 1
                        local seen_sort = 1
                    }
                    else {
                        di as err "graph(matrix) suboption `graphopt' not recognized"
                        di as err "Valid suboptions: sample(#) sort"
                        exit 198
                    }
                }
            }
        }
        else if "`graphrest'" != "" | !inlist("`graphhead'", "bar", "patterns", "correlation") {
            di as err "graph() must be one of: bar, patterns, matrix, correlation"
            exit 198
        }
        else {
            local graphtype "`graphhead'"
        }
    }

    * graph(matrix) plots one row per observation: no mask can apply to it
    if "`graphtype'" == "matrix" & `_m' > 0 {
        di as err "graph(matrix) plots individual observations and is not available under masking"
        di as err "drop maskrare and mincell(), or type nomaskrare to override a session default"
        exit 198
    }

    * Validate gby/over compatibility with graph type
    if "`over'" != "" & "`graphtype'" != "bar" & "`graphtype'" != "" {
        di as err "option {bf:over()} requires graph(bar)"
        exit 198
    }
    if "`gby'" != "" & "`graphtype'" != "" {
        if !inlist("`graphtype'", "bar", "patterns") {
            di as err "option {bf:gby()} requires graph(bar) or graph(patterns)"
            exit 198
        }
    }
    if `_user_top' & "`graphtype'" != "patterns" & "`graphtype'" != "" {
        di as err "option {bf:top()} applies to the pattern table and graph(patterns); not to graph(`graphtype')"
        exit 198
    }
    * Patterns shown in the table: top() when given, 20 under masking,
    * otherwise all.  The rest are pooled into one final row.
    local tabtop = .
    if `_user_top' local tabtop = `top'
    else if `_m' > 0 local tabtop = 20
    if "`bytable'" != "" {
        capture confirm variable `bytable'
        if _rc {
            di as err "bytable() variable `bytable' not found"
            exit 111
        }
    }
    if (`_user_groupgap' | `_user_legendopts') & ///
        ("`graphtype'" != "bar" | "`over'" == "") {
        di as err "options {bf:groupgap()} and {bf:legendopts()} require graph(bar) with over()"
        exit 198
    }

    * Scratch variables and names
    tempvar touse grpseq isf mv_patt mv_n ng patpct cpct order
    tempname nsmall nsmallg corrmat

    * Mark sample
    marksample touse, novarlist
    // gby() and over() restrict the whole analysis -- table, r(N), and
    // graphs -- to rows with a nonmissing group, which used to happen with
    // no word; the dropped rows are now counted in a note
    qui count if `touse'
    local _N_before = r(N)
    if "`gby'" != "" {
        markout `touse' `gby', strok
    }
    if "`over'" != "" {
        markout `touse' `over', strok
    }
    qui count if `touse'
    local N = r(N)
    if `N' < `_N_before' {
        local _gbo = strtrim("`gby' `over'")
        local _ndrop = `_N_before' - `N'
        if `_m' > 0 & `_ndrop' < `_m' {
            local _ndrop "<`_m'"
            local _anymask = 1
        }
        di as txt "note: `_ndrop' observation(s) with missing `_gbo' excluded from the analysis"
    }
    if `N' == 0 {
        di as err "no observations"
        exit 2000
    }

    * Get levels of gby/over variables for graphs
    local gby_levels ""
    local gby_nlev = 0
    local gby_isstr = 0
    if "`gby'" != "" {
        capture confirm string variable `gby'
        if _rc == 0 local gby_isstr = 1
        // Level k of `gby_levels' is group k: compare on this index, never on
        // the level text.  A float level such as 0.1 travels through levelsof
        // as .1000000014901161, which no float value equals, so every bar
        // came out missing.  group() and levelsof share the same sort order.
        tempvar gby_grp
        qui egen long `gby_grp' = group(`gby') if `touse'
        // A string level is read per group in Mata: levelsof's list of a
        // level holding a backtick or `"' could not be re-parsed, and a
        // group vanished from the panels.
        if `gby_isstr' {
            mata: _datamvp_str_levels("`gby'", "`gby_grp'", "gby")
        }
        else {
            qui levelsof `gby' if `touse', local(gby_levels)
            local gby_nlev : word count `gby_levels'
        }
        if `gby_nlev' < 2 {
            di as err "gby() variable must have at least 2 levels"
            exit 198
        }
        * Get value labels if available
        local gby_vallbl : value label `gby'
        * Pre-extract label texts (labels are lost after preserve/clear in graph code)
        forvalues _gbi = 1/`gby_nlev' {
            if !`gby_isstr' local _lev : word `_gbi' of `gby_levels'
            if `gby_isstr' {
                // set by _datamvp_str_levels
            }
            else if "`gby_vallbl'" != "" {
                local _gby_lt_`_gbi' : label `gby_vallbl' `_lev'
            }
            else {
                local _gby_lt_`_gbi' "`gby' = `_lev'"
            }
            mata: st_local("_gby_gt_`_gbi'", ///
                _datamvp_graph_text(st_local("_gby_lt_`_gbi'")))
        }
    }
    local over_levels ""
    local over_nlev = 0
    local over_isstr = 0
    if "`over'" != "" {
        capture confirm string variable `over'
        if _rc == 0 local over_isstr = 1
        // See gby(): compare on the group index, not the level text, and
        // read a string level per group in Mata.
        tempvar over_grp
        qui egen long `over_grp' = group(`over') if `touse'
        if `over_isstr' {
            mata: _datamvp_str_levels("`over'", "`over_grp'", "over")
        }
        else {
            qui levelsof `over' if `touse', local(over_levels)
            local over_nlev : word count `over_levels'
        }
        if `over_nlev' < 2 {
            di as err "over() variable must have at least 2 levels"
            exit 198
        }
        * Get value labels if available
        local over_vallbl : value label `over'
        * Pre-extract label texts
        forvalues _ovi = 1/`over_nlev' {
            if !`over_isstr' local _lev : word `_ovi' of `over_levels'
            if `over_isstr' {
                // set by _datamvp_str_levels
            }
            else if "`over_vallbl'" != "" {
                local _over_lt_`_ovi' : label `over_vallbl' `_lev'
            }
            else {
                local _over_lt_`_ovi' "`over' = `_lev'"
            }
            mata: st_local("_over_gt_`_ovi'", ///
                _datamvp_graph_text(st_local("_over_lt_`_ovi'")))
        }
    }

    * ===================================================================
    * Process variables - identify those with missing values
    * ===================================================================

    local nmvtotal = 0
    local origvarlist "`varlist'"
    local pctlist ""
    // all-numeric varlist: the missing counts, the pattern strings, the
    // monotone test and the gby()/over() bar cells come from one Mata pass
    // each (_dmvp_*), not one or two data passes per variable; a string
    // variable keeps the per-variable path
    local _allnum = 0
    capture confirm numeric variable `varlist'
    if !_rc & "`varlist'" != "" {
        local _allnum = 1
        mata: st_local("_cmiss", invtokens(strofreal(_dmvp_colmiss(st_local("varlist"), st_local("touse")), "%20.0f")))
    }
    local _vi = 0
    foreach v of local varlist {
        local ++_vi
        if `_allnum' local thismv : word `_vi' of `_cmiss'
        else {
            qui count if missing(`v') & `touse'
            local thismv = r(N)
        }
        if `thismv' > 0 | "`drop'" != "" {
            local p : display %8.0f `thismv'
            local nmv `nmv' `p'
            local vlist `vlist' `v'
            local nmvtotal = `nmvtotal' + `thismv'
            * Store percent missing for bar graph, parallel to `vlist'
            * (a `pct_<varname>' local would overflow the 31-char macro-name
            * limit for long variable names and error r(198))
            local pctlist `pctlist' `=100 * `thismv' / `N''
            // the same small-count test the variable table applies, made
            // here so it holds under notable too: Mean missing/obs x N
            // otherwise gave back the masked count of a lone variable
            if `_m' > 0 {
                local _nobs1 = `N' - `thismv'
                if (`thismv' >= 1 & `thismv' < `_m') | (`_nobs1' >= 1 & `_nobs1' < `_m') local _vmask = 1
            }
        }
        else {
            local varnomv `varnomv' `v'
        }
    }
    local varlist `vlist'

    * Sort variables by missingness if requested
    if "`sort'" != "" & "`varlist'" != "" {
        tempname sortmat
        local nv : word count `varlist'
        matrix `sortmat' = J(`nv', 2, .)
        forv i = 1/`nv' {
            local m : word `i' of `nmv'
            matrix `sortmat'[`i', 1] = `m'
            matrix `sortmat'[`i', 2] = `i'
        }
        // Break ties on input position: Mata sort() is not stable, so equal
        // missing counts came out in arbitrary order (and the order drives
        // the pattern strings and the monotone test).
        mata: st_matrix(st_local("sortmat"), sort(st_matrix(st_local("sortmat")), (-1, 2)))
        local newvarlist ""
        local newpctlist ""
        forv i = 1/`nv' {
            local idx = `sortmat'[`i', 2]
            local v : word `idx' of `varlist'
            local newvarlist `newvarlist' `v'
            local p : word `idx' of `pctlist'
            local newpctlist `newpctlist' `p'
        }
        local varlist `newvarlist'
        local pctlist `newpctlist'
    }

    * Report variables with no missing
    if "`varnomv'" != "" {
        di as txt "{p 0 20}Variables with no missing: {res}`varnomv'{txt}{p_end}" _n
    }

    local nvar : word count `varlist'
    if `nvar' == 0 {
        di as txt "No missing values found in specified variables."
        // nothing to write, draw, test, or tabulate: say which requested
        // outputs were not produced instead of skipping them in silence
        local _ign ""
        if "`generate'" != "" local _ign "`_ign' generate()"
        if `"`save'"' != "" local _ign "`_ign' save()"
        if "`graph'" != "" local _ign "`_ign' graph()"
        if "`correlate'" != "" local _ign "`_ign' correlate"
        if "`monotone'" != "" local _ign "`_ign' monotone"
        if "`bytable'" != "" local _ign "`_ign' bytable()"
        if "`_ign'" != "" {
            di as txt "note: nothing produced for" "`_ign'" " (no missing values)"
        }
        return scalar N = `N'
        return scalar N_complete = `N'
        return scalar N_incomplete = 0
        return scalar N_patterns = 1
        return scalar N_vars = 0
        return scalar max_miss = 0
        return scalar mean_miss = 0
        return scalar N_mv_total = 0
        return scalar N_patterns_pooled = 0
        return scalar mincell = `_m'
        return scalar maskrare = ("`maskrare'" != "")
        return scalar masked = `_anymask'
        if "`gby'" != "" {
            return local gby "`gby'"
            return local gby_levels `"`macval(gby_levels)'"'
        }
        if "`over'" != "" {
            return local over "`over'"
            return local over_levels `"`macval(over_levels)'"'
        }
        if "`origvarlist'" != "" {
            return local varlist_nomiss "`origvarlist'"
        }
        // A clean -exit 0- here would leave the capture block WITHOUT reaching
        // the post-block restore (capture only intercepts errors), leaking
        // -set varabbrev off- to the user; restore before exiting.
    foreach g in S_1 S_2 S_FN S_FNDATE S_1_full ReS_Call ReS_j ReS_jv ///
        ReS_jv2 ReS_i ReS_Xij Res_Xi ReS_atwl ReS_str rVANS rtmpST {
        if `_had_`g'' mata: st_global(st_local("g"), st_local("_old_" + st_local("g")))
        else macro drop `g'
    }
        set varabbrev `_uservarabbrev'
        exit 0
    }

    * ===================================================================
    * Display variable table
    * ===================================================================

    local linesize : set linesize

    if "`table'" == "" {
        local len 14
        foreach v of local varlist {
            local vlab : var label `v'
            local len = max(`len', `: ustrlen local vlab')
        }
        
        if "`wide'" != "" {
            local vlwidth = min(`linesize'-50, `len', 30)
        }
        else {
            local vlwidth = min(`linesize'-40, `len')
        }
        * Obs and Miss are sized from the largest count and always use
        * comma format; the rule spans the whole table.
        local cw = max(5, length(strtrim(string(`N', "%20.0fc"))))
        local c_obs = 24
        local c_miss = `c_obs' + `cw' + 2
        local c_pct = `c_miss' + `cw' + 1
        local c_lab = `c_pct' + 8
        local vlwidth = max(1, min(`vlwidth', `linesize' - `c_lab' - 1))
        local ndup = `c_lab' - 14 + `vlwidth'

        di as txt _n "Variable     {c |} Type" _col(`c_obs') %`cw's "Obs" ///
            _col(`c_miss') %`cw's "Miss" _col(`c_pct') %6s "%Miss" ///
            _col(`c_lab') "Variable label"
        di as txt "{hline 13}{c +}{hline `ndup'}"

        local i 0
        foreach v of local varlist {
            local ++i

            if `_allnum' {
                local _vp : list posof "`v'" in origvarlist
                local thismv : word `_vp' of `_cmiss'
            }
            else {
                qui count if missing(`v') & `touse'
                local thismv = r(N)
            }
            local nobsv = `N' - `thismv'
            local s_obs = strtrim(string(`nobsv', "%20.0fc"))
            local s_miss = strtrim(string(`thismv', "%20.0fc"))
            local s_pct = strtrim(string(100 * `thismv' / `N', "%6.1f"))
            if `_m' > 0 {
                // a small Miss (or a small Obs) is masked, and the other
                // count and the percentage are withheld because N minus
                // either would recover it
                if `thismv' >= 1 & `thismv' < `_m' {
                    local s_miss "<`_m'"
                    if `nobsv' >= 1 local s_obs "."
                    local s_pct "."
                    local _anymask = 1
                    local _vmask = 1
                }
                else if `nobsv' >= 1 & `nobsv' < `_m' {
                    // a zero Miss stays 0: it reveals nothing about N
                    local s_obs "<`_m'"
                    if `thismv' >= 1 {
                        local s_miss "."
                        local s_pct "."
                    }
                    local _anymask = 1
                    local _vmask = 1
                }
            }

            local vt : type `v'
            local vlab : var label `v'
            // the label is cut into lines and printed in Mata: -piece- and
            // display of a compound-quoted label holding `"' failed r(132)
            mata: _datamvp_pieces("vlab", `vlwidth', "_vlp")

            di as txt "{lalign 12:`v'}" "{col 14}{c |}" as res ///
                _col(16) "`:di %7s abbrev("`vt'",7)'" ///
                _col(`c_obs') %`cw's "`s_obs'" ///
                _col(`c_miss') %`cw's "`s_miss'" ///
                _col(`c_pct') %6s "`s_pct'" ///
                _col(`c_lab') _c
            if `_vlpn' > 0 mata: printf("{txt}%s\n", st_local("_vlp1"))
            else di ""

            * Rest of variable label
            forvalues j = 2/`_vlpn' {
                di as txt "{col 14}{c |}{col `c_lab'}" _c
                mata: printf("{txt}%s\n", st_local("_vlp`j'"))
            }

            * Separator line every 5 variables
            if "`skip'" != "" & `i' >= 1 & mod(`i',5) == 0 & `i' < `nvar' {
                di as txt "{hline 13}{c +}{hline `ndup'}"
            }
        }
        di as txt "{hline 13}{c BT}{hline `ndup'}"
    }

    * ===================================================================
    * Generate patterns
    * ===================================================================

    local nskip = cond("`skip'" != "", int((`nvar'-1)/5), 0)
    // a pattern wider than the line was cut by -list-, and wide patterns
    // that differ only past the cut printed identically; under -wide- they
    // are listed in display mode, which prints each pattern in full
    local _ptrunc = 0
    if `nvar' > 244 {
        di as err "too many variables (max 244)"
        exit 198
    }
    if `nvar' > 80 | 15 + `nvar' + `nskip' > `linesize' {
        if `nvar' <= 80 & 15 + `nvar' <= `linesize' {
            di as txt "(option -skip- not honored due to line width)"
            local skip
            local nskip 0
        }
        else {
            local _ptrunc = 1
            if "`wide'" == "" {
                di as txt "(patterns are wider than the line and are cut; use -wide- to list them in full)"
            }
        }
    }
    local nstr = `nvar' + `nskip'

    quietly {
        * Create pattern string and count
        gen str`nstr' `mv_patt' = "" if `touse'
        gen int `mv_n' = 0 if `touse'

        if `_allnum' {
            mata: _dmvp_patt(st_local("varlist"), st_local("touse"), st_local("mv_patt"), st_local("mv_n"), "`skip'" != "")
        }
        else {
            tokenize `varlist'
            forv i = 1/`nvar' {
                if "`skip'" != "" & `i' > 1 & mod(`i'-1,5) == 0 {
                    replace `mv_patt' = `mv_patt' + " " if `touse'
                }
                replace `mv_patt' = `mv_patt' + cond(missing(``i''), ".", "+") if `touse'
                replace `mv_n' = `mv_n' + cond(missing(``i''), 1, 0) if `touse'
            }
        }

        * Identify unique patterns
        bys `touse' `mv_patt': gen byte `grpseq' = 1 if _n == 1 & `touse' == 1
        replace `grpseq' = sum(`grpseq')
        replace `grpseq' = . if `touse' != 1

        * Frequency per pattern
        bys `grpseq': gen `isf' = (_n == 1) & `touse'
        bys `grpseq': gen long `ng' = _N if `touse'

        * Apply filters
        count if `ng' < `minfreq' & `touse'
        scalar `nsmall' = r(N)
        count if `ng' < `minfreq' & `isf' & `touse'
        scalar `nsmallg' = r(N)
        replace `isf' = 0 if `ng' < `minfreq' & `isf' & `touse'

        * Filter by number of missing variables
        if `minmissing' >= 0 {
            replace `isf' = 0 if `mv_n' < `minmissing' & `isf' & `touse'
        }
        if `maxmissing' >= 0 {
            replace `isf' = 0 if `mv_n' > `maxmissing' & `isf' & `touse'
        }

        * Use the same tie order for the table and both pattern graphs.
        local pattie "`mv_n' `mv_patt'"
        if "`ascending'" != "" {
            local pattie "-`mv_n' `mv_patt'"
            gsort `ng' `pattie'
        }
        else {
            gsort -`ng' `pattie'
        }

        * Generate percent and cumulative
        gen double `patpct' = 100 * `ng' / `N' if `touse'
        gen long `order' = _n if `isf'
        sort `order'
        gen double `cpct' = sum(`patpct' * `isf') if `touse'
    }

    * ===================================================================
    * Display patterns
    * ===================================================================

    di ""
    if `minfreq' > 1 | `minmissing' >= 0 | `maxmissing' >= 0 {
        di as txt "Missing value patterns" _c
        if `minfreq' > 1 {
            di as txt " (freq >= `minfreq')" _c
        }
        if `minmissing' >= 0 {
            di as txt " (nmiss >= `minmissing')" _c
        }
        if `maxmissing' >= 0 {
            di as txt " (nmiss <= `maxmissing')" _c
        }
        di ""
    }
    else {
        di as txt "Missing value patterns"
    }

    * Display patterns
    preserve
    local _owned_preserved = 1
    qui keep if `isf'
    qui count
    local npat = r(N)

    if `npat' == 0 {
        di as txt "(no patterns match criteria)"
    }
    else {
        qui {
            keep `mv_patt' `mv_n' `ng' `patpct' `cpct' `order'
            rename `mv_patt' _pattern
            rename `mv_n' _miss
            rename `ng' _freq
            rename `patpct' _pct
            rename `cpct' _cumpct
            format _freq %8.0fc
            format _miss %4.0f
            format _pct %7.2f
            format _cumpct %7.2f
        }

        * Pool the patterns below the mask and beyond tabtop into one final
        * row.  Without pooling the table is listed exactly as before.
        if `_m' > 0 | `tabtop' < . {
            qui gen byte _pool = 0
            if `_m' > 0 qui replace _pool = 1 if _freq < `_m'
            local _bytop = 0
            if `tabtop' < . {
                qui gen long _ord = _n
                qui gsort -_freq _ord
                qui count if _n > `tabtop' & !_pool
                local _bytop = r(N)
                qui replace _pool = 1 if _n > `tabtop'
                qui sort _ord
                qui drop _ord
            }
            // Secondary suppression: a pooled total below m would be N minus
            // the shown patterns, so the smallest shown pattern joins the
            // pool until the pooled total is at least m.
            local _pulled = 0
            if `_m' > 0 {
                qui summarize _freq if _pool, meanonly
                local _pf = r(sum)
                while `_pf' >= 1 & `_pf' < `_m' {
                    qui count if !_pool
                    if r(N) == 0 continue, break
                    qui summarize _freq if !_pool, meanonly
                    local _mn = r(min)
                    qui gen byte _cand = !_pool & _freq == `_mn'
                    qui replace _pool = 1 if _cand & sum(_cand) == 1
                    qui drop _cand
                    local ++_pulled
                    qui summarize _freq if _pool, meanonly
                    local _pf = r(sum)
                }
            }
            qui count if _pool
            local _npooled = r(N)
            // graph(patterns) draws only the patterns this table shows
            if `_m' > 0 {
                qui levelsof `order' if !_pool, local(_shownord)
            }
        }
        local _plab ""
        if `_npooled' > 0 | `_m' > 0 {
            local _pfreq = 0
            if `_npooled' > 0 {
                qui summarize _freq if _pool, meanonly
                local _pfreq = r(sum)
                qui drop if _pool
            }
            qui drop _pool
            local _nk = _N
            qui gen str20 _fs = strtrim(string(_freq, "%12.0fc"))
            qui gen str12 _ps = strtrim(string(_pct, "%7.2f"))
            qui gen double _c = sum(_pct)
            qui gen str12 _cs = strtrim(string(_c, "%7.2f"))
            if `_npooled' > 0 {
                qui set obs `=`_nk' + 1'
                if `_m' > 0 & `_bytop' == 0 & `_pulled' == 0 local _plab "other patterns (each <`_m')"
                else if `_m' > 0 & `_bytop' == 0 local _plab "other patterns (<`_m', or pooled with them)"
                else if `_m' > 0 local _plab "other patterns (beyond top `tabtop' or <`_m')"
                else local _plab "other patterns (beyond top `tabtop')"
                qui replace _pattern = "`_plab'" in L
                local _ppct = 100 * `_pfreq' / `N'
                if `_m' > 0 & `_pfreq' >= 1 & `_pfreq' < `_m' {
                    // the pooled total is itself a small cell; its share and
                    // the cumulative share after it would recover it
                    qui replace _fs = "<`_m'" in L
                    qui replace _ps = "." in L
                    qui replace _cs = "." in L
                    local _anymask = 1
                }
                else {
                    qui replace _fs = strtrim(string(`_pfreq', "%12.0fc")) in L
                    qui replace _ps = strtrim(string(`_ppct', "%7.2f")) in L
                    qui replace _cs = strtrim(string(_c[`_nk'] + `_ppct', "%7.2f")) in L
                    if `_nk' == 0 qui replace _cs = strtrim(string(`_ppct', "%7.2f")) in L
                }
                if `_m' > 0 local _anymask = 1
            }
            qui drop _freq _pct _cumpct _c
            rename _fs _freq
            rename _ps _pct
            rename _cs _cumpct
            format _freq %12s
            format _pct %8s
            format _cumpct %8s
            local _pw = max(8, `: strlen local _plab')
            format _pattern %-`_pw's
        }

        if `_ptrunc' & "`wide'" != "" {
            // -list- cuts a string to the line in any mode; print each
            // pattern whole, wrapped, with its counts on the line above
            local _pw = max(20, c(linesize) - 6)
            forvalues _r = 1/`=_N' {
                local _line `"as txt "  _miss " as res _miss[`_r']"'
                foreach _c in _freq _pct _cumpct {
                    if "`_c'" == "_pct" & "`percent'" == "" continue
                    if "`_c'" == "_cumpct" & "`cumulative'" == "" continue
                    capture confirm string variable `_c'
                    if !_rc local _cv = strtrim(`_c'[`_r'])
                    else if "`_c'" == "_freq" local _cv = strtrim(string(`_c'[`_r'], "%12.0fc"))
                    else local _cv = strtrim(string(`_c'[`_r'], "%7.2f"))
                    local _line `"`_line' as txt "  `_c' " as res "`_cv'""'
                }
                display `_line'
                local _pt = _pattern[`_r']
                local _pl : strlen local _pt
                forvalues _o = 1(`_pw')`_pl' {
                    display as res "    " substr("`_pt'", `_o', `_pw')
                }
            }
        }
        else if "`percent'" != "" & "`cumulative'" != "" {
            list _pattern _miss _freq _pct _cumpct, noobs sep(0) subvarname
        }
        else if "`percent'" != "" {
            list _pattern _miss _freq _pct, noobs sep(0) subvarname
        }
        else if "`cumulative'" != "" {
            list _pattern _miss _freq _cumpct, noobs sep(0) subvarname
        }
        else {
            list _pattern _miss _freq, noobs sep(0) subvarname
        }
    }
    restore
    local _owned_preserved = 0

    * Summarize patterns not listed
    if `nsmallg' > 0 & `minfreq' > 1 {
        local _nss = strtrim(string(scalar(`nsmall'), "%20.0fc"))
        if `_m' > 0 & scalar(`nsmall') >= 1 & scalar(`nsmall') < `_m' {
            local _nss "<`_m'"
            local _anymask = 1
        }
        if `minfreq' == 2 {
            di _n as txt "Additional: {res}`_nss'" ///
                as txt " observations with unique patterns"
        }
        else {
            di _n as txt "Additional: {res}`_nss'" ///
                as txt " observations in {res}`=scalar(`nsmallg')'" ///
                as txt " patterns with freq < `minfreq'"
        }
    }

    * ===================================================================
    * Summary statistics
    * ===================================================================

    qui count if `mv_n' == 0 & `touse'
    local ncomplete = r(N)
    qui count if `mv_n' > 0 & `touse'
    local nincomplete = r(N)
    qui count if `isf'
    local npatterns = r(N)
    qui summ `mv_n' if `touse', meanonly
    local maxmiss_obs = r(max)
    local meanmiss = r(mean)

    if "`summary'" == "" {
        local s_N = strtrim(string(`N', "%20.0fc"))
        local s_cc = strtrim(string(`ncomplete', "%20.0fc"))
        local s_ic = strtrim(string(`nincomplete', "%20.0fc"))
        local s_ccp = strtrim(string(100*`ncomplete'/`N', "%5.1f"))
        local s_icp = strtrim(string(100*`nincomplete'/`N', "%5.1f"))
        local s_max = strtrim(string(`maxmiss_obs', "%20.0fc"))
        if `_m' > 0 {
            if `N' < `_m' {
                local s_N "<`_m'"
                local _anymask = 1
            }
            // complete + incomplete = N: when either is small, both are
            // withheld, with their percentages; a zero count stays 0
            if (`ncomplete' >= 1 & `ncomplete' < `_m') | (`nincomplete' >= 1 & `nincomplete' < `_m') {
                local _z = (`ncomplete' == 0 | `nincomplete' == 0)
                local s_cc = cond(`ncomplete' >= 1 & `ncomplete' < `_m', "<`_m'", cond(`ncomplete' == 0, "0", "[suppressed]"))
                local s_ic = cond(`nincomplete' >= 1 & `nincomplete' < `_m', "<`_m'", cond(`nincomplete' == 0, "0", "[suppressed]"))
                if !`_z' {
                    local s_ccp "."
                    local s_icp "."
                }
                local _anymask = 1
            }
            // the maximum is shown only when enough observations share it
            qui count if `mv_n' == `maxmiss_obs' & `touse'
            if r(N) < `_m' {
                local s_max "[suppressed]"
                local _anymask = 1
            }
        }
        di _n as txt "{hline 50}"
        di as txt "Total observations:      " as res %10s "`s_N'"
        // a withheld share is left out, never printed as ".%"
        if "`s_ccp'" == "." di as txt "Complete cases:          " as res %10s "`s_cc'"
        else di as txt "Complete cases:          " as res %10s "`s_cc'" ///
            as txt "  (" as res %5s "`s_ccp'" as txt "%)"
        if "`s_icp'" == "." di as txt "Incomplete cases:        " as res %10s "`s_ic'"
        else di as txt "Incomplete cases:        " as res %10s "`s_ic'" ///
            as txt "  (" as res %5s "`s_icp'" as txt "%)"
        di as txt "Unique patterns:         " as res %10.0fc `npatterns'
        di as txt "Variables analyzed:      " as res %10.0fc `nvar'
        di as txt "Max missing/obs:         " as res %10s "`s_max'"
        // mean x N is the total of missing cells: beside the other
        // variables' shown Miss counts it recovers a masked one
        local s_mean = strtrim(string(`meanmiss', "%10.2f"))
        if `_m' > 0 & `_vmask' {
            local s_mean "[suppressed]"
            local _anymask = 1
        }
        di as txt "Mean missing/obs:        " as res %10s "`s_mean'"
        if `_npooled' > 0 {
            di as txt "Patterns pooled:         " as res %10.0fc `_npooled'
        }
        if `_m' > 0 di as txt "(counts below `_m' masked)"
        di as txt "{hline 50}"
    }

    * ===================================================================
    * Monotone missingness test
    * ===================================================================

    if "`monotone'" != "" {
        di _n as txt "Monotone missingness test:"
        
        * Check if pattern is monotone (once missing, all subsequent missing)
        if `_allnum' {
            mata: st_local("nmono", strofreal(_dmvp_mono(st_local("varlist"), st_local("touse")), "%20.0f"))
        }
        else {
            tempvar is_mono
            qui gen byte `is_mono' = 1 if `touse'
            tokenize `varlist'
            forv i = 1/`nvar' {
                local j = `i' + 1
                if `j' <= `nvar' {
                    qui replace `is_mono' = 0 if missing(``i'') & !missing(``j'') & `touse'
                }
            }
            qui count if `is_mono' == 1 & `touse'
            local nmono = r(N)
        }
        local pctmono = 100 * `nmono' / `N'
        
        if `nmono' == `N' {
            di as txt "  Pattern is {res}monotone{txt} (100% of observations)"
            local mono_status "monotone"
        }
        else {
            local s_mono = strtrim(string(`nmono', "%20.0fc"))
            local s_mpct = strtrim(string(`pctmono', "%5.1f"))
            if `_m' > 0 & `nmono' >= 1 & (`nmono' < `_m' | `N' - `nmono' < `_m') {
                local s_mono = cond(`nmono' >= 1 & `nmono' < `_m', "<`_m'", "all but <`_m'")
                local s_mpct "."
                local _anymask = 1
            }
            if "`s_mpct'" == "." di as txt "  Observations with monotone pattern: " as res "`s_mono'"
            else di as txt "  Observations with monotone pattern: " ///
                as res "`s_mono'" as txt " (" as res "`s_mpct'" as txt "%)"
            di as txt "  Pattern is {res}non-monotone{txt}"
            local mono_status "non-monotone"
        }
        
            local _return_has_monotone = 1
    }

    * ===================================================================
    * Correlations of missingness
    * ===================================================================

    if ("`correlate'" != "" | "`graphtype'" == "correlation") & `nvar' <= 1 {
        if "`correlate'" != "" {
            di as txt "(correlate requires at least 2 variables with missing values; skipped)"
        }
    }
    if ("`correlate'" != "" | "`graphtype'" == "correlation") & `nvar' > 1 {
        
        * Create temporary missingness indicators
        local misslist
        tokenize `varlist'
        forv i = 1/`nvar' {
            tempvar miss`i'
            qui gen byte `miss`i'' = missing(``i'') if `touse'
            local misslist `misslist' `miss`i''
        }
        
        if "`correlate'" != "" {
            di _n as txt "Tetrachoric correlations of missingness:"
            di as txt "(correlations among missingness indicators)"
        }
        
        * Try tetrachoric; retain its failure code before Pearson fallback.
        * It runs on the distinct indicator patterns with frequency weights:
        * every pairwise 2x2 table is the same, so r(Rho) is identical, but
        * the per-pair passes see a few hundred rows instead of N.
        tempname _cfr _cw
        frame put `misslist' if `touse', into(`_cfr')
        local _corr_frame = 1
        frame `_cfr' {
            qui contract `misslist', freq(`_cw')
            capture tetrachoric `misslist' [fw=`_cw']
            local tetra_rc = _rc
            if `tetra_rc' == 0 matrix `corrmat' = r(Rho)
        }
        frame drop `_cfr'
        local _corr_frame = 0
        if `tetra_rc' == 0 {
            * tetrachoric succeeded
            
            * Rename matrix rows/cols
            local rnames
            forv i = 1/`nvar' {
                local rnames `rnames' ``i''
            }
            matrix rownames `corrmat' = `rnames'
            matrix colnames `corrmat' = `rnames'
            if "`correlate'" != "" {
                matrix list `corrmat', format(%6.3f) noheader
            }

            local _return_has_corr = 1
        }
        else {
            * Fall back to pwcorr
            if "`correlate'" != "" {
                di as txt "(tetrachoric failed (rc=`tetra_rc'); using Pearson correlations)"
            }
            // too few observations (N = 1) failed -correlate- r(2001) after
            // every table had printed; the correlations are then skipped
            capture correlate `misslist' if `touse'
            local pw_rc = _rc
            if `pw_rc' {
                if "`correlate'" != "" {
                    di as txt "(correlations not computed (rc=`pw_rc'); skipped)"
                }
            }
            else {
                matrix `corrmat' = r(C)

                * Rename and display
                local rnames
                forv i = 1/`nvar' {
                    local rnames `rnames' ``i''
                }
                matrix rownames `corrmat' = `rnames'
                matrix colnames `corrmat' = `rnames'
                if "`correlate'" != "" {
                    matrix list `corrmat', format(%6.3f) noheader
                }

                local _return_has_corr = 1
            }
        }
    }

    * ===================================================================
    * Missingness by group: bytable()
    * ===================================================================

    tempname MB
    if "`bytable'" != "" {
        tempvar _bt
        qui gen byte `_bt' = `touse' & !missing(`bytable')
        qui count if `_bt'
        if r(N) == 0 {
            di as err "bytable(): no observations with nonmissing `bytable'"
            exit 2000
        }
        * one computation of missingness by group for the whole package:
        * dataprobe groupstat(pmiss ...) reads the same helper
        _datamap_missby `varlist', by(`bytable') touse(`_bt')
        local G = r(G)
        forvalues k = 1/`G' {
            mata: st_local("_bl`k'", st_global("r(lab`k')"))
        }
        tempname _NM _PM _NG
        matrix `_NM' = r(nmiss)
        matrix `_PM' = r(pmiss)
        matrix `_NG' = r(ngroup)
        matrix `MB' = J(`nvar', `G' + 2, .)
        local _cn ""
        forvalues k = 1/`G' {
            local _cn "`_cn' g`k'"
        }
        matrix colnames `MB' = `_cn' maxdiff ratio
        matrix rownames `MB' = `varlist'
        forvalues i = 1/`nvar' {
            local _hi = .
            local _lo = .
            local _shi = .
            local _slo = .
            local _nshown = 0
            forvalues k = 1/`G' {
                local _p = 100 * `_PM'[`i', `k']
                matrix `MB'[`i', `k'] = `_p'
                local _hi = cond(missing(`_hi'), `_p', max(`_hi', `_p'))
                local _lo = cond(missing(`_lo'), `_p', min(`_lo', `_p'))
                // shown cells: a group of at least m rows whose missing
                // count and complement are both zero or at least m
                local _nk = `_NG'[1, `k']
                local _mk = `_NM'[`i', `k']
                local _sh = 1
                if `_m' > 0 {
                    if `_nk' < `_m' local _sh = 0
                    if (`_mk' >= 1 & `_mk' < `_m') | (`_nk' - `_mk' >= 1 & `_nk' - `_mk' < `_m') local _sh = 0
                }
                local _show`i'_`k' = `_sh'
                if `_sh' {
                    local ++_nshown
                    local _shi = cond(missing(`_shi'), `_p', max(`_shi', `_p'))
                    local _slo = cond(missing(`_slo'), `_p', min(`_slo', `_p'))
                }
                else local _anymask = 1
            }
            matrix `MB'[`i', `G' + 1] = `_hi' - `_lo'
            matrix `MB'[`i', `G' + 2] = cond(`_lo' > 0, `_hi' / `_lo', .)
            local _sd`i' "."
            local _sr`i' "."
            // a difference needs two shown groups; one cell compares nothing
            if `_nshown' >= 2 {
                local _sd`i' = strtrim(string(`_shi' - `_slo', "%6.1f"))
                if `_slo' > 0 local _sr`i' = strtrim(string(`_shi' / `_slo', "%6.2f"))
            }
        }
        * display: variables by groups, in blocks that fit the line
        di _n as txt "Percent missing by `bytable'"
        local _per = max(1, floor((`linesize' - 14 - 20) / 9))
        local _k0 = 1
        while `_k0' <= `G' {
            local _k1 = min(`G', `_k0' + `_per' - 1)
            local _last = (`_k1' == `G')
            // group labels are abbreviated and printed in Mata: through a
            // display directive `"' broke the line and $name was expanded
            di as txt "{lalign 12:Variable}" "{col 14}{c |}" _c
            forvalues k = `_k0'/`_k1' {
                mata: _datamvp_rjust(abbrev(st_local("_bl`k'"), 8), 9)
            }
            if `_last' di as txt %10s "Max diff" %9s "Hi/Lo"
            else di ""
            forvalues i = 1/`nvar' {
                local v : word `i' of `varlist'
                local _line ""
                forvalues k = `_k0'/`_k1' {
                    local _c "."
                    if `_show`i'_`k'' local _c = strtrim(string(`MB'[`i', `k'], "%6.1f"))
                    local _line `"`_line' as res %9s "`_c'""'
                }
                if `_last' local _line `"`_line' as res %10s "`_sd`i''" %9s "`_sr`i''""'
                di as txt "{lalign 12:`=abbrev("`v'", 12)'}" "{col 14}{c |}" `_line'
            }
            local _k0 = `_k1' + 1
        }
        if `_m' > 0 di as txt "(cells from groups or counts below `_m' shown as .)"
        local _return_has_missby = 1
    }

    * The analytical payload is now complete.  Optional generate/save/graph
    * failures must not strand it, so all returns are posted at the gate below.
    local _return_ready = 1

    * Mark the exact pattern rows retained by the masked table. The
    * faceted graph extends each decision to all rows of that pattern.
    if `_m' > 0 & ((`_safe' & "`save'" != "") | "`graphtype'" == "patterns") {
        tempvar _shown
        quietly generate byte `_shown' = 0
        foreach _k of local _shownord {
            quietly replace `_shown' = 1 if `order' == `_k'
        }
    }

    * ===================================================================
    * Generate missingness indicators
    * ===================================================================

    if "`generate'" != "" {
        // names are counted in characters (a Stata name holds 32), and a
        // byte substr() cut a UTF-8 character in half
        if ustrlen("`generate'") > 23 {
            di as err "generate() stub too long (max 23 characters)"
            exit 198
        }
        local maxvlen = 32 - ustrlen("`generate'") - 1
        local _gennames ""
        tokenize `varlist'
        forv i = 1/`nvar' {
            local source_name "``i''"
            local vname = usubstr("`source_name'", 1, `maxvlen')
            local outname "`generate'_`vname'"
            if inlist("`outname'", "`generate'_pattern", "`generate'_nmiss") {
                di as err "generate() output for `source_name' conflicts with reserved summary name `outname'"
                exit 198
            }
            local collision_index = 1
            while `: list outname in _gennames' {
                local ++collision_index
                local tag "_`i'"
                if `collision_index' > 2 local tag "_`i'_`collision_index'"
                local vname = usubstr("`source_name'", 1, `maxvlen' - ustrlen("`tag'")) + "`tag'"
                local outname "`generate'_`vname'"
            }
            capture confirm new variable `outname'
            if _rc {
                local genrc = _rc
                di as err "generate() target `outname' already exists"
                exit `genrc'
            }
            local _gennames "`_gennames' `outname'"
            local _genname_`i' "`outname'"
        }

        foreach outname in `generate'_pattern `generate'_nmiss {
            capture confirm new variable `outname'
            if _rc {
                local genrc = _rc
                di as err "generate() target `outname' already exists"
                exit `genrc'
            }
        }

        * Every target has passed preflight; generation is now atomic.
        tokenize `varlist'
        forv i = 1/`nvar' {
            local outname "`_genname_`i''"
            qui gen byte `outname' = missing(``i'') if `touse'
            label var `outname' "Missing: ``i''"
        }
        qui gen str`nstr' `generate'_pattern = `mv_patt' if `touse'
        label var `generate'_pattern "Missing value pattern"
        qui gen int `generate'_nmiss = `mv_n' if `touse'
        label var `generate'_nmiss "Number of missing values"
        
        di _n as txt "Generated variables: {res}`generate'_*"
    }

    * ===================================================================
    * Save patterns to file
    * ===================================================================

    if "`save'" != "" {
        preserve
        local _owned_preserved = 1
        qui keep if `isf'
        if `_safe' qui keep if `_shown'
        qui keep `mv_patt' `mv_n' `ng' `patpct' `cpct' `order'
        qui rename `mv_patt' pattern
        qui rename `mv_n' nmiss
        qui rename `ng' freq
        qui rename `patpct' percent
        qui rename `cpct' cumpct
        * safe: the file says no more than the table.  It holds the
        * patterns the table lists by name (_shownord, the table's own
        * keep/pool decision: the top() cut, the mask, and the smallest
        * patterns pooled with them); every other pattern is left out.
        * cumpct would give the left-out counts back, so it is not written.
        * (2.1.1, F11: the file was rebuilt from the mask alone, and wrote
        * the patterns beyond top() one by one.)
        if `_safe' {
            // keep retains the caller's metadata. A frame also inherits
            // unused value-label definitions after all source columns go.
            label data ""
            label drop _all
            local _chars : char _dta[]
            foreach _char of local _chars {
                char _dta[`_char']
            }
            qui drop cumpct
        }
        qui drop `order'
        qui compress
        
        * Check if it's a frame name or filename
        if `_savefile' {
            save "`save'", replace
            di _n as txt "Patterns saved to: {res}`save'"
        }
        else {
            * Frames require Stata 16+
            if c(stata_version) >= 16 {
                // The new frame must not retain the source file as its
                // backing dataset. Otherwise a later save, replace can
                // overwrite that input with the derived pattern rows.
                macro drop S_FN S_FNDATE
                frame copy `c(frame)' `save', replace
                di _n as txt "Patterns saved to frame: {res}`save'"
            }
            else {
                save "`save'.dta", replace
                di _n as txt "Patterns saved to: {res}`save'.dta"
                di as txt "(frames require Stata 16+)"
            }
        }
        restore
        local _owned_preserved = 0
    }

    * ===================================================================
    * Graphs
    * ===================================================================

    if "`graphtype'" != "" {
        * Graph inputs below are derived data, not the caller's native file.
        macro drop S_FN S_FNDATE

        * Build common graph options
        local schemeopts = cond("`scheme'" != "", `"scheme(`scheme')"', "")
        local nameopts = cond("`gname'" != "", `"name(`gname', replace)"', "")
        local savingopts = cond(`"`gsaving'"' != "", `"saving(`gsaving')"', "")
        local drawopts = cond("`draw'" != "", "nodraw", "")

        * Set default colors if not specified
        if "`barcolor'" == "" local barcolor "navy"
        if "`misscolor'" == "" local misscolor "cranberry"
        if "`obscolor'" == "" local obscolor "navy*0.2"
        if "`colorramp'" == "" local colorramp "bluered"

        * Determine bar orientation (default horizontal for bar/patterns)
        local barcmd "graph hbar"
        local bartitle "ytitle"
        if "`vertical'" != "" {
            local barcmd "graph bar"
            local bartitle "ytitle"
        }

        * Build title/subtitle options
        * title and subtitle hold quoted, escaped graph strings, and
        * title_sub/subtitle_sub the suboptions.  With suboptions but no
        * text, the default text is kept: graph merges a later title(, ...)
        * into an earlier title(), so titleopts always follow the default.
        local titleopts ""
        if `"`macval(title_sub)'"' != "" {
            local titleopts `"title(`macval(title)', `macval(title_sub)')"'
        }
        else if `"`macval(title)'"' != "" {
            local titleopts `"title(`macval(title)')"'
        }
        local subtitleopts ""
        if `"`macval(subtitle_sub)'"' != "" {
            local subtitleopts `"subtitle(`macval(subtitle)', `macval(subtitle_sub)')"'
        }
        else if `"`macval(subtitle)'"' != "" {
            local subtitleopts `"subtitle(`macval(subtitle)')"'
        }

        * Axis and key text per variable: the name, or under varlabels the
        * variable label when it has one, escaped for graph text
        // varname holds each variable's position, so relabel() # is that
        // position; over() truncates value labels at 32 characters and
        // relabel() does not
        local _varrelabel ""
        local _varlegend ""
        tokenize `varlist'
        forv i = 1/`nvar' {
            mata: st_local("_vdisp_`i'", _datamvp_axis_text( ///
                st_local("`i'"), "`varlabels'" != ""))
            local _varrelabel `"`_varrelabel' `i' "`_vdisp_`i''""'
            local _varlegend `"`_varlegend' label(`i' "`_vdisp_`i''")"'
        }

        * -----------------------------------------------------------------
        * Bar chart: percent missing by variable
        * -----------------------------------------------------------------
        if "`graphtype'" == "bar" {
            preserve
            local _owned_preserved = 1

            * Under masking a bar is withheld when its missing count or the
            * complement is from 1 to m-1 (the rule of the variable table);
            * with gby() or over() the group size below m withholds it too
            local _gmask ""
            local _ngmask = 0
            local _nbar = 1
            if `_m' > 0 & "`gby'" == "" & "`over'" == "" {
                tokenize `varlist'
                forv i = 1/`nvar' {
                    qui count if missing(``i'') & `touse'
                    local _gk = (r(N) >= 1 & r(N) < `_m') | (`N' - r(N) >= 1 & `N' - r(N) < `_m')
                    local _gmask `_gmask' `_gk'
                    local _ngmask = `_ngmask' + `_gk'
                }
                if `_ngmask' > 0 local _anymask = 1
            }

            * Adjust label size based on number of variables
            local labsz "vsmall"
            if `nvar' > 30 local labsz "tiny"
            if `nvar' <= 10 local labsz "small"

            * Build legend options
            local legendopts_final ""
            if `"`legendopts'"' != "" {
                local legendopts_final `"legend(`legendopts')"'
            }

            * Handle gby() option - stratified bar chart with facets
            if "`gby'" != "" {
                qui {
                    * Calculate % missing for each variable within each gby level
                    local nrows = `nvar' * `gby_nlev'
                    // all-numeric: every cell in one Mata pass, before the
                    // data are cleared, in place of a restore per cell
                    tempname _GM _GN
                    if `_allnum' mata: _dmvp_grpmiss(st_local("varlist"), st_local("gby_grp"), st_local("touse"), st_local("_GM"), st_local("_GN"))
                    clear
                    set obs `nrows'
                    gen int varname = .
                    gen double pctmiss = .
                    gen int varorder = .
                    gen int gbyid = .
                    tempname gby_graph_label

                    local row = 1
                    tokenize `varlist'
                    forvalues _gbi = 1/`gby_nlev' {
                        mata: st_vlmodify(st_local("gby_graph_label"), ///
                            `_gbi', st_local("_gby_gt_`_gbi'"))
                        forv i = 1/`nvar' {
                            replace varname = `i' in `row'
                            replace varorder = `i' in `row'
                            replace gbyid = `_gbi' in `row'
                            local ++row
                        }
                    }
                    label values gbyid `gby_graph_label'

                    * Now calculate actual percentages using original data
                    * First save the tempfile we just created
                    tempfile gby_tempdata
                    save `gby_tempdata', replace

                    local row = 1
                    if `_allnum' use `gby_tempdata', clear
                    forvalues _gk = 1/`gby_nlev' {
                        forv i = 1/`nvar' {
                            if `_allnum' {
                                local nlev = `_GN'[1, `_gk']
                                local nmisslev = `_GM'[`i', `_gk']
                            }
                            else {
                                restore, preserve
                                qui count if `gby_grp' == `_gk' & `touse'
                                local nlev = r(N)
                                qui count if missing(``i'') & `gby_grp' == `_gk' & `touse'
                                local nmisslev = r(N)
                            }
                            local pctlev = 100 * `nmisslev' / `nlev'
                            if `_m' > 0 & (`nlev' < `_m' | ///
                                (`nmisslev' >= 1 & `nmisslev' < `_m') | ///
                                (`nlev' - `nmisslev' >= 1 & `nlev' - `nmisslev' < `_m')) {
                                local pctlev = .
                                local ++_ngmask
                                local _anymask = 1
                            }
                            * Load tempfile, update, save back
                            if !`_allnum' use `gby_tempdata', clear
                            qui replace pctmiss = `pctlev' in `row'
                            if !`_allnum' save `gby_tempdata', replace
                            local ++row
                        }
                    }
                    * Load final tempfile for graphing (stay in preserved state)
                    if !`_allnum' use `gby_tempdata', clear
                }

                * Set default title if not specified
                local bartitle_text = cond(`"`macval(title)'"' != "", "", `"title("Missing Values by Variable and `gby'")"')

                * Draw faceted bar chart
                if `_ngmask' > 0 {
                    quietly count if !missing(pctmiss)
                    local _nbar = r(N)
                }
                if `_ngmask' > 0 & `_nbar' == 0 {
                    di as txt "(graph not drawn: every bar comes from a count below `_m')"
                }
                else {
                    // the default title sits inside by(), so it is drawn
                    // once over the facets, not once per facet
                    `barcmd' pctmiss, over(varname, relabel(`_varrelabel') label(labsize(`labsz'))) ///
                        by(gbyid, note("") `bartitle_text' ///
                            `macval(titleopts)' `macval(subtitleopts)') ///
                        ytitle("Percent missing") ///
                        blabel(bar, format(%4.1f) size(tiny)) ///
                        bar(1, color(`barcolor')) ///
                        `schemeopts' `nameopts' `savingopts' `drawopts' `graphoptions'
                    if `_ngmask' > 0 di as txt "(graph: `_ngmask' bar(s) from counts below `_m' withheld)"
                }
            }

            * Handle over() option - grouped bar chart with overlay
            else if "`over'" != "" {
                qui {
                    * Calculate % missing for each variable within each over level
                    local nrows = `nvar' * `over_nlev'
                    // all-numeric: every cell in one Mata pass, before the
                    // data are cleared, in place of a restore per cell
                    tempname _GM _GN
                    if `_allnum' mata: _dmvp_grpmiss(st_local("varlist"), st_local("over_grp"), st_local("touse"), st_local("_GM"), st_local("_GN"))
                    clear
                    set obs `nrows'
                    gen int varname = .
                    gen double pctmiss = .
                    gen int varorder = .
                    gen int overid = .
                    tempname over_graph_label

                    local row = 1
                    tokenize `varlist'
                    forvalues _ovi = 1/`over_nlev' {
                        mata: st_vlmodify(st_local("over_graph_label"), ///
                            `_ovi', st_local("_over_gt_`_ovi'"))
                        forv i = 1/`nvar' {
                            replace varname = `i' in `row'
                            replace varorder = `i' in `row'
                            replace overid = `_ovi' in `row'
                            local ++row
                        }
                    }
                    label values overid `over_graph_label'

                    * Now calculate actual percentages using original data
                    * First save the tempfile we just created
                    tempfile over_tempdata
                    save `over_tempdata', replace

                    local row = 1
                    if `_allnum' use `over_tempdata', clear
                    forvalues _ok = 1/`over_nlev' {
                        forv i = 1/`nvar' {
                            if `_allnum' {
                                local nlev = `_GN'[1, `_ok']
                                local nmisslev = `_GM'[`i', `_ok']
                            }
                            else {
                                restore, preserve
                                qui count if `over_grp' == `_ok' & `touse'
                                local nlev = r(N)
                                qui count if missing(``i'') & `over_grp' == `_ok' & `touse'
                                local nmisslev = r(N)
                            }
                            local pctlev = 100 * `nmisslev' / `nlev'
                            if `_m' > 0 & (`nlev' < `_m' | ///
                                (`nmisslev' >= 1 & `nmisslev' < `_m') | ///
                                (`nlev' - `nmisslev' >= 1 & `nlev' - `nmisslev' < `_m')) {
                                local pctlev = .
                                local ++_ngmask
                                local _anymask = 1
                            }
                            * Load tempfile, update, save back
                            if !`_allnum' use `over_tempdata', clear
                            qui replace pctmiss = `pctlev' in `row'
                            if !`_allnum' save `over_tempdata', replace
                            local ++row
                        }
                    }
                    * Load final tempfile for graphing (stay in preserved state)
                    if !`_allnum' use `over_tempdata', clear
                }

                * Set default title if not specified
                local bartitle_text = cond(`"`macval(title)'"' != "", "", `"title("Missing Values by Variable")"')

                * Build gap option
                local gapopts ""
                if `groupgap' > 0 {
                    local gapopts "gap(`groupgap')"
                }

                * Legend options for over()
                if "`legendopts_final'" == "" {
                    local legendopts_final "legend(rows(1) position(6))"
                }

                * Draw grouped bar chart with over() levels side-by-side
                if `_ngmask' > 0 {
                    quietly count if !missing(pctmiss)
                    local _nbar = r(N)
                }
                if `_ngmask' > 0 & `_nbar' == 0 {
                    di as txt "(graph not drawn: every bar comes from a count below `_m')"
                }
                else {
                    `barcmd' pctmiss, over(overid, `gapopts') ///
                        over(varname, relabel(`_varrelabel') label(labsize(`labsz'))) ///
                        ytitle("Percent missing") ///
                        `bartitle_text' ///
                        `macval(titleopts)' `macval(subtitleopts)' ///
                        blabel(bar, format(%4.1f) size(tiny)) ///
                        asyvars ///
                        `legendopts_final' ///
                        `schemeopts' `nameopts' `savingopts' `drawopts' `graphoptions'
                    if `_ngmask' > 0 di as txt "(graph: `_ngmask' bar(s) from counts below `_m' withheld)"
                }
            }

            * Handle stacked option — each variable is a separate bar segment
            else if "`stacked'" != "" {
                qui {
                    clear
                    set obs 1
                    gen str1 grp = " "

                    tokenize `varlist'
                    forv i = 1/`nvar' {
                        local _p : word `i' of `pctlist'
                        if `_m' > 0 {
                            if `: word `i' of `_gmask'' local _p = .
                        }
                        gen double pct`i' = `_p'
                    }
                }

                * Set default title if not specified
                local bartitle_text = cond(`"`macval(title)'"' != "", "", `"title("Missing Values by Variable (Stacked)")"')

                * Build bar color options for each variable
                local baropts ""
                local ncolors : word count navy cranberry dkgreen orange teal purple olive magenta brown dkorange
                local colorlist "navy cranberry dkgreen orange teal purple olive magenta brown dkorange"
                forv i = 1/`nvar' {
                    local ci = mod(`i'-1, `ncolors') + 1
                    local thiscolor : word `ci' of `colorlist'
                    local baropts `"`baropts' bar(`i', color(`thiscolor'))"'
                }

                * Draw stacked bar chart with each variable as a segment
                if `_ngmask' > 0 {
                    local _nbar = `nvar' - `_ngmask'
                }
                if `_ngmask' > 0 & `_nbar' == 0 {
                    di as txt "(graph not drawn: every bar comes from a count below `_m')"
                }
                else {
                    `barcmd' (asis) pct1-pct`nvar', ///
                        over(grp) stack ///
                        ytitle("Percent missing") ///
                        `bartitle_text' ///
                        `macval(titleopts)' `macval(subtitleopts)' ///
                        legend(`_varlegend' rows(2) position(6) size(vsmall)) ///
                        `baropts' ///
                        `schemeopts' `nameopts' `savingopts' `drawopts' `graphoptions'
                    if `_ngmask' > 0 di as txt "(graph: `_ngmask' bar(s) from counts below `_m' withheld)"
                }
            }

            * Standard bar chart (no stratification)
            else {
                qui {
                    clear
                    set obs `nvar'
                    gen int varname = .
                    gen double pctmiss = .
                    gen int varorder = _n

                    tokenize `varlist'
                    forv i = 1/`nvar' {
                        local _p : word `i' of `pctlist'
                        if `_m' > 0 {
                            if `: word `i' of `_gmask'' local _p = .
                        }
                        replace varname = `i' in `i'
                        replace pctmiss = `_p' in `i'
                    }
                }

                * Set default title if not specified
                local bartitle_text = cond(`"`macval(title)'"' != "", "", `"title("Missing Values by Variable")"')

                if `_ngmask' > 0 {
                    quietly count if !missing(pctmiss)
                    local _nbar = r(N)
                }
                if `_ngmask' > 0 & `_nbar' == 0 {
                    di as txt "(graph not drawn: every bar comes from a count below `_m')"
                }
                else {
                    `barcmd' pctmiss, over(varname, relabel(`_varrelabel') label(labsize(`labsz'))) ///
                        ytitle("Percent missing") ///
                        `bartitle_text' ///
                        `macval(titleopts)' `macval(subtitleopts)' ///
                        blabel(bar, format(%4.1f) size(vsmall)) ///
                        bar(1, color(`barcolor')) ///
                        `schemeopts' `nameopts' `savingopts' `drawopts' `graphoptions'
                    if `_ngmask' > 0 di as txt "(graph: `_ngmask' bar(s) from counts below `_m' withheld)"
                }
            }

            restore
            local _owned_preserved = 0
        }

        * -----------------------------------------------------------------
        * Patterns: bar chart of pattern frequencies
        * -----------------------------------------------------------------
        else if "`graphtype'" == "patterns" {
            preserve
            local _owned_preserved = 1

            * Handle gby() option for patterns - faceted display
            if "`gby'" != "" {
                qui keep if `touse'

                * Count the same pattern strings used by the table within
                * each group. A pooled pattern is ineligible in every panel.
                qui {
                    tempvar _g_ng _g_ord _g_pid
                    if `_m' > 0 {
                        bysort `grpseq' (`_shown'): keep if `_shown'[_N]
                    }
                    keep `mv_patt' `mv_n' `gby_grp'
                    local _npwh = 0
                    if _N {
                        bysort `gby_grp' `mv_patt': gen long `_g_ng' = _N
                        by `gby_grp' `mv_patt': keep if _n == 1
                        keep if `_g_ng' >= `minfreq'
                        if `minmissing' >= 0 keep if `mv_n' >= `minmissing'
                        if `maxmissing' >= 0 keep if `mv_n' <= `maxmissing'
                        count if `_g_ng' < `_m'
                        local _npwh = r(N)
                        if `_npwh' > 0 local _anymask = 1
                        drop if `_g_ng' < `_m'
                    }

                    * Get group labels (use pre-extracted texts)
                    tempname pattern_gby_label
                    forvalues _gbi = 1/`gby_nlev' {
                        mata: st_vlmodify(st_local("pattern_gby_label"), ///
                            `_gbi', st_local("_gby_gt_`_gbi'"))
                    }
                    label values `gby_grp' `pattern_gby_label'

                    * Break frequency ties in the table's order.
                    local _different = 0
                    if _N {
                        gsort `gby_grp' -`_g_ng' `pattie'
                        by `gby_grp': gen long `_g_ord' = _n
                        keep if `_g_ord' <= `top'
                        gen str12 `_g_pid' = "P" + strtrim(string(`_g_ord', "%10.0f"))
                        local pat1 = `mv_patt'[1]
                        count if `_g_ord' == 1 & `mv_patt' != `mv_patt'[1]
                        local _different = r(N) > 0
                    }
                }

                * Put graph-level titles inside by() so facet labels remain visible.
                local patby_titleopts `"`macval(titleopts)'"'
                if `"`macval(title)'"' == "" {
                    local patby_titleopts `"title("Missing Value Patterns by `gby'") `macval(titleopts)'"'
                }
                local patby_subtitleopts `"`macval(subtitleopts)'"'
                if `"`macval(subtitle)'"' == "" {
                    local patby_subtitleopts `"subtitle("(Top `top' patterns per group)") `macval(subtitleopts)'"'
                }

                * Adjust label size
                local patlabsz "small"
                if `top' > 15 local patlabsz "vsmall"
                if `top' > 25 local patlabsz "tiny"

                * Truncate pattern note if too long
                local pat1_display = substr("`pat1'", 1, 80)
                if length("`pat1'") > 80 {
                    local pat1_display "`pat1_display'..."
                }

                * A by() note is repeated verbatim in every panel.
                local patnote "P1=`pat1_display'"
                if `_different' local patnote "Patterns ranked within each group"
                if _N == 0 {
                    di as txt "(graph not drawn: no group patterns meet the display criteria)"
                }
                else {
                    `barcmd' `_g_ng', over(`_g_pid', sort(`_g_ord') label(labsize(`patlabsz'))) ///
                        by(`gby_grp', note("") `macval(patby_titleopts)' ///
                            `macval(patby_subtitleopts)') ///
                        ytitle("Frequency") ///
                        blabel(bar, format(%9.0fc) size(tiny)) ///
                        note("`patnote'", size(vsmall)) ///
                        bar(1, color(`barcolor')) ///
                        `schemeopts' `nameopts' `savingopts' `drawopts' `graphoptions'
                }
                if `_npwh' > 0 di as txt "(graph: `_npwh' group pattern(s) with a frequency below `_m' withheld)"
            }

            * Standard patterns chart (no stratification)
            else {
                qui keep if `isf'
                // under masking only the patterns the table shows are drawn:
                // a pattern pooled for secondary suppression would recover
                // the pooled small total
                local _npwh = 0
                if `_m' > 0 {
                    qui count if !`_shown'
                    local _npwh = r(N)
                    qui keep if `_shown'
                }
                qui count
                local npat_graph = min(r(N), `top')

                if `npat_graph' > 0 {
                    qui {
                        * the table's order, so ties at the top() cut are
                        * drawn in the order the table lists them
                        gsort -`ng' `pattie'
                        keep in 1/`npat_graph'
                        * only the plotted columns: a user variable named
                        * patorder or patid would block the gen below
                        keep `ng' `mv_n' `mv_patt'
                        local pat1 = `mv_patt'[1]
                        gen int patorder = _n
                        * Use wider pattern ID for better display
                        gen str8 patid = "P" + string(_n)
                    }

                    * Set default title if not specified
                    local pattitle_text = cond(`"`macval(title)'"' != "", "", `"title("Most Common Missing Value Patterns")"')
                    local patsubtitle_text = cond(`"`macval(subtitle)'"' != "", "", `"subtitle("(Top `npat_graph' patterns)")"')

                    * Adjust label size based on number of patterns
                    local patlabsz "small"
                    if `npat_graph' > 15 local patlabsz "vsmall"
                    if `npat_graph' > 25 local patlabsz "tiny"

                    * Truncate pattern note if too long (max 80 chars)
                    local pat1_display = substr("`pat1'", 1, 80)
                    if length("`pat1'") > 80 {
                        local pat1_display "`pat1_display'..."
                    }

                    `barcmd' `ng', over(patid, sort(patorder) label(labsize(`patlabsz'))) ///
                        ytitle("Frequency") ///
                        `pattitle_text' `patsubtitle_text' ///
                        `macval(titleopts)' `macval(subtitleopts)' ///
                        blabel(bar, format(%9.0fc) size(vsmall)) ///
                        note("P1=`pat1_display'", size(vsmall)) ///
                        bar(1, color(`barcolor')) ///
                        `schemeopts' `nameopts' `savingopts' `drawopts' `graphoptions'
                }
                else {
                    di as txt "(no patterns to graph)"
                }
                if `_npwh' > 0 di as txt "(graph: `_npwh' pattern(s) pooled in the table withheld)"
            }

            restore
            local _owned_preserved = 0
        }

        * -----------------------------------------------------------------
        * Matrix: observation x variable missingness heatmap
        * -----------------------------------------------------------------
        else if "`graphtype'" == "matrix" {
            preserve
            local _owned_preserved = 1

            * Sample if requested or if N is large
            local use_sample = 0
            if `matsample' > 0 & `matsample' < `N' {
                local use_sample = 1
                local sample_n = `matsample'
            }
            else if `N' > 500 & `matsample' == 0 {
                local use_sample = 1
                local sample_n = 500
                di as txt "(sampling 500 observations for matrix display; use graph(matrix, sample(#)) to adjust)"
            }

            tempvar obsid missflag varid
            // tempname: a fixed name collided with a user label _varlab (r(180))
            tempname varaxis_label
            qui {
                keep if `touse'

                * The preceding frequency table reordered the rows.
                * Restore the input order before drawing or sampling.
                sort `_sortindex'

                * Sample if needed
                if `use_sample' {
                    // the display sample must not move the caller's RNG
                    local _rngstate = c(rngstate)
                    sample `sample_n', count
                    set rngstate `_rngstate'
                }

                if `matsort' sort `mv_n' `mv_patt' `_sortindex'
                else if `use_sample' sort `_sortindex'

                * Create observation ID
                gen long `obsid' = _n
                local nobs = _N

                * Reshape to long format for heatmap
                tokenize `varlist'
                forv i = 1/`nvar' {
                    gen byte `missflag'`i' = missing(``i'')
                }

                keep `obsid' `missflag'*
                reshape long `missflag', i(`obsid') j(`varid')

                * Create value labels for variable axis
                forv i = 1/`nvar' {
                    mata: st_vlmodify(st_local("varaxis_label"), ///
                        `i', st_local("_vdisp_`i'"))
                }
                label values `varid' `varaxis_label'
            }

            * Set default title if not specified
            local mattitle_text = cond(`"`macval(title)'"' != "", "", `"title("Missing Value Matrix")"')
            local matsubtitle_text = cond(`"`macval(subtitle)'"' != "", "", `"subtitle("`nobs' observations x `nvar' variables")"')

            * Dynamically size markers based on matrix dimensions
            local msize "tiny"
            if `nobs' <= 100 & `nvar' <= 20 local msize "vsmall"
            if `nobs' <= 50 & `nvar' <= 10 local msize "small"
            if `nobs' > 300 | `nvar' > 50 local msize "vtiny"

            * Adjust label size based on number of variables
            local xlabsz "tiny"
            if `nvar' <= 20 local xlabsz "vsmall"
            if `nvar' <= 10 local xlabsz "small"

            * Draw heatmap using twoway
            twoway (scatter `obsid' `varid' if `missflag' == 1, ///
                    msymbol(square) msize(`msize') mcolor(`misscolor')) ///
                   (scatter `obsid' `varid' if `missflag' == 0, ///
                    msymbol(square) msize(`msize') mcolor(`obscolor')), ///
                xlabel(1(1)`nvar', valuelabel angle(90) labsize(`xlabsz')) ///
                ylabel(, labsize(tiny) nogrid) ///
                ytitle("Observation") xtitle("Variable") ///
                `mattitle_text' `matsubtitle_text' ///
                `macval(titleopts)' `macval(subtitleopts)' ///
                legend(order(1 "Missing" 2 "Observed") rows(1) size(small) position(6)) ///
                plotregion(margin(zero)) ///
                `schemeopts' `nameopts' `savingopts' `drawopts' `graphoptions'

            restore
            local _owned_preserved = 0
        }

        * -----------------------------------------------------------------
        * Correlation: heatmap of missingness correlations
        * -----------------------------------------------------------------
        else if "`graphtype'" == "correlation" {
            if `nvar' <= 1 {
                di as err "correlation graph requires at least 2 variables"
                exit 198
            }
            if !`_return_has_corr' {
                di as err "correlation graph not drawn: the missingness correlations could not be computed (too few observations)"
                exit 2001
            }

            * Extract correlation values to locals BEFORE preserve/clear
            * (clear destroys matrices, so we need to save values first)
            forv r = 1/`nvar' {
                forv c = 1/`nvar' {
                    local corrval_`r'_`c' = `corrmat'[`r',`c']
                }
            }

            preserve
            local _owned_preserved = 1
            tempvar rowid colid corr corrlabel colorint
            qui {
                clear
                local ncells = `nvar' * `nvar'
                set obs `ncells'
                gen int `rowid' = .
                gen int `colid' = .
                gen double `corr' = .
                gen str10 `corrlabel' = ""
                local obs = 1
                forv r = 1/`nvar' {
                    forv c = 1/`nvar' {
                        replace `rowid' = `r' in `obs'
                        replace `colid' = `c' in `obs'
                        * Use pre-extracted correlation value
                        local corrval = `corrval_`r'_`c''
                        replace `corr' = `corrval' in `obs'
                        * Format correlation label
                        if abs(`corrval') < 0.01 {
                            replace `corrlabel' = "" in `obs'
                        }
                        else {
                            replace `corrlabel' = string(`corrval', "%4.2f") in `obs'
                        }
                        local ++obs
                    }
                }

                * Create color intensity variable (0-10 scale for granularity)
                gen int `colorint' = .

                * Handle missing correlations (set to 0 = neutral)
                replace `colorint' = 0 if missing(`corr')
                replace `corrlabel' = "" if missing(`corr')

                * Assign colors based on ramp selection
                if "`colorramp'" == "bluered" | "`colorramp'" == "redblue" {
                    * For positive correlations (blue)
                    replace `colorint' = 1 if `corr' >= 0 & `corr' < 0.1 & !missing(`corr')
                    replace `colorint' = 2 if `corr' >= 0.1 & `corr' < 0.2
                    replace `colorint' = 3 if `corr' >= 0.2 & `corr' < 0.3
                    replace `colorint' = 4 if `corr' >= 0.3 & `corr' < 0.4
                    replace `colorint' = 5 if `corr' >= 0.4 & `corr' < 0.5
                    replace `colorint' = 6 if `corr' >= 0.5 & `corr' < 0.6
                    replace `colorint' = 7 if `corr' >= 0.6 & `corr' < 0.7
                    replace `colorint' = 8 if `corr' >= 0.7 & `corr' < 0.8
                    replace `colorint' = 9 if `corr' >= 0.8 & `corr' < 0.9
                    replace `colorint' = 10 if `corr' >= 0.9 & !missing(`corr')
                    * For negative correlations (red)
                    replace `colorint' = -1 if `corr' < 0 & `corr' >= -0.1
                    replace `colorint' = -2 if `corr' < -0.1 & `corr' >= -0.2
                    replace `colorint' = -3 if `corr' < -0.2 & `corr' >= -0.3
                    replace `colorint' = -4 if `corr' < -0.3 & `corr' >= -0.4
                    replace `colorint' = -5 if `corr' < -0.4 & `corr' >= -0.5
                    replace `colorint' = -6 if `corr' < -0.5 & `corr' >= -0.6
                    replace `colorint' = -7 if `corr' < -0.6 & `corr' >= -0.7
                    replace `colorint' = -8 if `corr' < -0.7 & `corr' >= -0.8
                    replace `colorint' = -9 if `corr' < -0.8 & `corr' >= -0.9
                    replace `colorint' = -10 if `corr' < -0.9
                }
                else {
                    * Grayscale: use absolute value
                    replace `colorint' = round(abs(`corr') * 10) if !missing(`corr')
                }
            }

            * Set default title if not specified
            local corrtitle_text = cond(`"`macval(title)'"' != "", "", `"title("Missingness Correlation Matrix")"')

            * Build color note based on colorramp
            if "`colorramp'" == "bluered" {
                local corrnote `"note("Color intensity: stronger correlation = darker. Blue=positive, Red=negative", size(vsmall))"'
            }
            else if "`colorramp'" == "redblue" {
                local corrnote `"note("Color intensity: stronger correlation = darker. Red=positive, Blue=negative", size(vsmall))"'
            }
            else {
                local corrnote `"note("Color intensity: stronger correlation = darker", size(vsmall))"'
            }

            * Dynamically size markers based on matrix size
            local msize "large"
            if `nvar' > 10 local msize "medium"
            if `nvar' > 15 local msize "medsmall"
            if `nvar' > 20 local msize "small"
            if `nvar' > 30 local msize "vsmall"

            * Adjust label size based on number of variables
            local corrlabsz "small"
            if `nvar' > 15 local corrlabsz "vsmall"
            if `nvar' > 25 local corrlabsz "tiny"

            * Build twoway command based on color ramp
            if "`colorramp'" == "bluered" {
                * Positive = blue, Negative = red
                local pos_colors `"navy*0.1 navy*0.2 navy*0.3 navy*0.4 navy*0.5 navy*0.6 navy*0.7 navy*0.8 navy*0.9 navy"'
                local neg_colors `"cranberry*0.1 cranberry*0.2 cranberry*0.3 cranberry*0.4 cranberry*0.5 cranberry*0.6 cranberry*0.7 cranberry*0.8 cranberry*0.9 cranberry"'
            }
            else if "`colorramp'" == "redblue" {
                * Positive = red, Negative = blue
                local pos_colors `"cranberry*0.1 cranberry*0.2 cranberry*0.3 cranberry*0.4 cranberry*0.5 cranberry*0.6 cranberry*0.7 cranberry*0.8 cranberry*0.9 cranberry"'
                local neg_colors `"navy*0.1 navy*0.2 navy*0.3 navy*0.4 navy*0.5 navy*0.6 navy*0.7 navy*0.8 navy*0.9 navy"'
            }
            else {
                * Grayscale
                local pos_colors `"gs14 gs12 gs10 gs9 gs8 gs7 gs6 gs5 gs4 gs2"'
                local neg_colors `"gs14 gs12 gs10 gs9 gs8 gs7 gs6 gs5 gs4 gs2"'
            }

            * Build the scatter layers
            local twoway_cmd "twoway"
            forv i = 1/10 {
                local pcol : word `i' of `pos_colors'
                local twoway_cmd `"`twoway_cmd' (scatter `rowid' `colid' if `colorint' == `i', msymbol(square) msize(`msize') mcolor(`pcol') mlcolor(none))"'
            }
            forv i = 1/10 {
                local ncol : word `i' of `neg_colors'
                local twoway_cmd `"`twoway_cmd' (scatter `rowid' `colid' if `colorint' == -`i', msymbol(square) msize(`msize') mcolor(`ncol') mlcolor(none))"'
            }

            * Add text labels if requested
            local textlayer ""
            if "`textlabels'" != "" {
                local textlabsz "vsmall"
                if `nvar' > 10 local textlabsz "tiny"
                if `nvar' > 20 local textlabsz "half_tiny"
                local textlayer `"(scatter `rowid' `colid', msymbol(none) mlabel(`corrlabel') mlabposition(0) mlabsize(`textlabsz') mlabcolor(black))"'
            }

            * Build variable name labels for axes
            local xlabels ""
            local ylabels ""
            tokenize `varlist'
            forv i = 1/`nvar' {
                local xlabels `"`xlabels' `i' "`_vdisp_`i''""'
                local ylabels `"`ylabels' `i' "`_vdisp_`i''""'
            }

            * Execute the graph
            `twoway_cmd' `textlayer', ///
                xlabel(`xlabels', angle(45) labsize(`corrlabsz') grid) ///
                ylabel(`ylabels', angle(0) labsize(`corrlabsz') grid) ///
                xtitle("") ytitle("") ///
                `corrtitle_text' ///
                `macval(titleopts)' `macval(subtitleopts)' ///
                legend(off) ///
                aspectratio(1) ///
                plotregion(margin(zero)) ///
                `corrnote' ///
                `schemeopts' `nameopts' `savingopts' `drawopts' `graphoptions'

            restore
            local _owned_preserved = 0
        }
    }

    } // end capture noisily
    local rc = _rc
    if `_corr_frame' capture frame drop `_cfr'
    local _owned_restore_rc = 0
    if `_owned_preserved' {
        capture restore
        local _owned_restore_rc = _rc
        if `_owned_restore_rc' {
            di as err "datamvp: caller data rollback failed (rc `_owned_restore_rc')"
            if !`rc' local rc = `_owned_restore_rc'
        }
    }
    foreach g in S_1 S_2 S_FN S_FNDATE S_1_full ReS_Call ReS_j ReS_jv ///
        ReS_jv2 ReS_i ReS_Xij Res_Xi ReS_atwl ReS_str rVANS rtmpST {
        if `_had_`g'' mata: st_global(st_local("g"), st_local("_old_" + st_local("g")))
        else macro drop `g'
    }
    set varabbrev `_uservarabbrev'
    if `_return_ready' {
        return clear
        return scalar N = `N'
        return scalar N_complete = `ncomplete'
        return scalar N_incomplete = `nincomplete'
        return scalar N_patterns = `npatterns'
        return scalar N_vars = `nvar'
        return scalar max_miss = `maxmiss_obs'
        return scalar mean_miss = `meanmiss'
        return scalar N_mv_total = `nmvtotal'
        return scalar N_patterns_pooled = `_npooled'
        return scalar mincell = `_m'
        return scalar maskrare = ("`maskrare'" != "")
        return scalar masked = `_anymask'
        return local varlist "`varlist'"
        if "`varnomv'" != "" return local varlist_nomiss "`varnomv'"
        if `_return_has_missby' {
            return local bytable "`bytable'"
            return matrix miss_by = `MB'
        }
        if "`gby'" != "" {
            return local gby "`gby'"
            return local gby_levels `"`macval(gby_levels)'"'
        }
        if "`over'" != "" {
            return local over "`over'"
            return local over_levels `"`macval(over_levels)'"'
        }
        if `_return_has_monotone' {
            return local monotone_status "`mono_status'"
            return scalar N_monotone = `nmono'
            return scalar pct_monotone = `pctmono'
        }
        if `_return_has_corr' return matrix corr_miss = `corrmat'
    }
    if `rc' exit `rc'
end

capture mata: mata drop _datamvp_savepath()
capture mata: mata drop _datamvp_checkpaths()
capture mata: mata drop _dmvp_colmiss()
capture mata: mata drop _dmvp_patt()
capture mata: mata drop _dmvp_mono()
capture mata: mata drop _dmvp_grpmiss()
capture mata: mata drop _datamvp_graph_text()
capture mata: mata drop _datamvp_graph_lines()
capture mata: mata drop _datamvp_graph_parse()
capture mata: mata drop _datamvp_axis_text()
capture mata: mata drop _datamap_nomask_explicit()
capture mata: mata drop _datamvp_str_levels()
capture mata: mata drop _datamvp_pieces()
capture mata: mata drop _datamvp_rjust()
mata:
// Resolve an existing directory before folding ".." so a link and its
// target cannot give the same file two different comparison keys.
string scalar _datamvp_savepath(string scalar file, string scalar suffix)
{
    string scalar p, here, segment, parent, leaf, prefix
    string rowvector parts
    real scalar j
    if (file == "") return("")
    p = subinstr(strtrim(file), char(92), "/")
    if (pathsuffix(p) == "") p = p + suffix
    if (substr(p, 1, 2) == "~/") {
        here = pwd()
        if (_chdir("~") == 0) {
            p = pwd() + substr(p, 2, .)
            chdir(here)
        }
    }
    if (!pathisabs(p)) p = pwd() + "/" + p
    p = subinstr(p, char(92), "/")
    pathsplit(p, parent, leaf)
    if (parent != "") {
        here = pwd()
        // A trailing slash keeps a final ".." in the directory on Stata 17.
        if (_chdir(parent + "/") == 0) {
            p = pwd() + leaf
            chdir(here)
        }
    }
    prefix = (substr(p, 1, 1) == "/" ? "/" : "")
    parts = J(1, 0, "")
    while (p != "") {
        j = strpos(p, "/")
        if (!j) {
            segment = p
            p = ""
        }
        else {
            segment = substr(p, 1, j - 1)
            p = substr(p, j + 1, .)
        }
        if (segment == "." | segment == "") continue
        if (segment == "..") {
            if (cols(parts) > 1) parts = parts[|1 \ cols(parts) - 1|]  // stata-dev-ignore: shape-dispatch — removes a path segment for "..", no layout choice
            else parts = J(1, 0, "")
            continue
        }
        parts = parts, segment
    }
    p = prefix + invtokens(parts, "/")
    return(c("os") == "Unix" ? p : ustrlower(p))
}

void _datamvp_checkpaths(real scalar savefile)
{
    string scalar src, patterns, plot
    real scalar hit
    src = _datamvp_savepath(c("filename"), ".dta")
    patterns = (savefile ? _datamvp_savepath(st_local("save"), ".dta") : "")
    plot = _datamvp_savepath(st_local("_gfile"), ".gph")
    // Also protect a source opened through a link to an existing file.
    hit = (src != "" & (src == patterns | src == plot))
    if (src != "" & patterns != "" & !hit) hit = issamefile(src, patterns)
    if (src != "" & plot != "" & !hit) hit = issamefile(src, plot)
    st_local("_sourcehit", strofreal(hit))
    st_local("_outputhit", strofreal(savefile & patterns == plot))
}

// Print s right-justified in w display columns (no newline), as display
// %ws does, without passing s through a display directive.
void _datamvp_rjust(string scalar s, real scalar w)
{
	printf("{txt}%s%s", (w - udstrlen(s) > 0 ? (w - udstrlen(s)) * " " : ""), s)
}

// Cut the caller's local src into lines of at most w characters, broken at
// blanks where possible (as -piece-), into locals <pfx>1 ... and <pfx>n.
// Read and written in Mata, so a label holding `"' is never re-read as
// quote syntax.
void _datamvp_pieces(string scalar src, real scalar w, string scalar pfx)
{
	string scalar s, line, word, ch
	real scalar i, n, k
	s = st_local(src)
	n = ustrlen(s)
	k = 0
	line = ""
	word = ""
	for (i = 1; i <= n + 1; i++) {
		ch = (i <= n ? usubstr(s, i, 1) : " ")
		if (ch != " ") {
			word = word + ch
			continue
		}
		if (word == "") continue
		while (ustrlen(word) > w) {
			if (line != "") {
				k++
				st_local(pfx + strofreal(k), line)
				line = ""
			}
			k++
			st_local(pfx + strofreal(k), usubstr(word, 1, w))
			word = usubstr(word, w + 1, .)
		}
		if (word == "") continue
		if (line == "") line = word
		else if (ustrlen(line) + 1 + ustrlen(word) <= w) line = line + " " + word
		else {
			k++
			st_local(pfx + strofreal(k), line)
			line = word
		}
		word = ""
	}
	if (line != "") {
		k++
		st_local(pfx + strofreal(k), line)
	}
	st_local(pfx + "n", strofreal(k))
}

// String levels of variable v by group index g (egen group order): sets
// the caller's locals <p>_nlev, <p>_lt_<k> (the level text), and <p>_levels
// (the levels compound-quoted, for r()).  Read from the data, never through a
// levelsof list, so no level text is re-read as syntax.
void _datamvp_str_levels(string scalar v, string scalar g, string scalar p)
{
	real colvector gv, idx
	string colvector sv
	real scalar G, k, i
	string scalar lst
	gv = st_data(., g)
	G = max(select(gv, gv :< .))
	if (G >= .) G = 0
	lst = ""
	for (k = 1; k <= G; k++) {
		idx = selectindex(gv :== k)
		sv = st_sdata(idx[1], v)
		st_local("_" + p + "_lt_" + strofreal(k), sv)
		lst = lst + (k > 1 ? " " : "") + char(96) + char(34) + sv + char(34) + char(39)
	}
	st_local(p + "_nlev", strofreal(G))
	st_local(p + "_levels", lst)
}

// 1 when the options of command line s (the text after its first comma
// outside quotes and parentheses) name nomaskrare or an abbreviation of it
// as an option of their own.  Scanning the whole line read a variable
// named nomask, or nomask inside an if condition or a suboption's text, as
// the option, and switched a session's masking off (fail open).
real scalar _datamap_nomask_explicit(string scalar s)
{
	real scalar i, n, depth, inq, cq, seen
	string scalar ch, nx, top
	n = strlen(s)
	depth = 0
	inq = 0
	cq = 0
	seen = 0
	top = ""
	for (i = 1; i <= n; i++) {
		ch = substr(s, i, 1)
		nx = (i < n ? substr(s, i + 1, 1) : "")
		if (ch == char(96) & nx == char(34)) {
			cq++
			i++
			if (seen) top = top + "  "
			continue
		}
		if (cq > 0 & ch == char(34) & nx == char(39)) {
			cq--
			i++
			if (seen) top = top + "  "
			continue
		}
		if (cq == 0 & ch == char(34)) {
			inq = !inq
			if (seen) top = top + " "
			continue
		}
		if (cq > 0 | inq) {
			if (seen) top = top + " "
			continue
		}
		if (ch == "(") depth++
		else if (ch == ")" & depth > 0) depth--
		else if (ch == "," & depth == 0 & !seen) {
			seen = 1
			top = ","
			continue
		}
		if (seen) top = top + (depth > 0 | ch == "(" | ch == ")" ? " " : ch)
	}
	if (!seen) return(0)
	return(regexm(" " + strlower(top) + " ", "[ ,]nomask(r|ra|rar|rare)?[ ,]"))
}

// Escape text for a graph string: $, `, and " print literally
string scalar _datamvp_graph_text(string scalar text)
{
    text = subinstr(text, char(36), "{char 36}")
    text = subinstr(text, char(96), "{char 96}")
    text = subinstr(text, char(34), "{char 34}")
    return(text)
}

// Split the asis payload in local `name' at its first comma outside
// quotes: the text becomes graph lines in `name', the suboptions go to
// `name'_sub unchanged for the native title()/subtitle()
void _datamvp_graph_parse(string scalar name)
{
    string scalar s, c2
    real scalar i, n, depth, inq, cut

    s = st_local(name)
    n = strlen(s)
    depth = 0
    inq = 0
    cut = 0
    for (i = 1; i <= n & !cut; i++) {
        c2 = substr(s, i, 2)
        if (!inq & c2 == char(96) + char(34)) {
            depth++
            i++
        }
        else if (depth > 0 & !inq & c2 == char(34) + char(39)) {
            depth--
            i++
        }
        else if (depth == 0 & substr(s, i, 1) == char(34)) inq = !inq
        else if (depth == 0 & !inq & substr(s, i, 1) == ",") cut = i
    }
    if (cut) {
        st_local(name + "_sub", strtrim(substr(s, cut + 1, .)))
        s = substr(s, 1, cut - 1)
    }
    else st_local(name + "_sub", "")
    st_local(name, _datamvp_graph_lines(s))
}

// An asis title()/subtitle() text as quoted, escaped graph lines.
// One or more quoted strings ("..." or `"..."') are one line each, with
// the outer quotes removed; any other text is one literal line.
string scalar _datamvp_graph_lines(string scalar text)
{
    transmorphic scalar t
    string rowvector tok
    string scalar s, lq, rq, out
    real scalar i, n, ok

    s = strtrim(text)
    if (s == "") return("")
    lq = char(96) + char(34)
    rq = char(34) + char(39)
    t = tokeninit(" ", J(1, 0, ""), (char(34) + char(34), lq + rq), 0, 0)
    tokenset(t, s)
    tok = tokengetall(t)
    ok = (cols(tok) > 0)
    for (i = 1; i <= cols(tok) & ok; i++) {
        n = strlen(tok[i])
        if (n >= 4 & substr(tok[i], 1, 2) == lq &
            substr(tok[i], n - 1, 2) == rq) {
            tok[i] = substr(tok[i], 3, n - 4)
        }
        else if (n >= 2 & substr(tok[i], 1, 1) == char(34) &
            substr(tok[i], n, 1) == char(34)) {
            tok[i] = substr(tok[i], 2, n - 2)
        }
        else ok = 0
    }
    if (!ok) tok = s
    out = ""
    for (i = 1; i <= cols(tok); i++) {
        out = out + (i > 1 ? " " : "") + char(34) +
            _datamvp_graph_text(tok[i]) + char(34)
    }
    return(out)
}

// Axis/key text for one variable: its label under varlabels when the
// label is nonblank, otherwise its name
string scalar _datamvp_axis_text(string scalar vn, real scalar uselab)
{
    string scalar lab

    lab = ""
    if (uselab) lab = st_varlabel(vn)
    if (strtrim(lab) == "") lab = vn
    return(_datamvp_graph_text(lab))
}

// Missing counts of each variable in vars over the rows where touse is 1
// (all numeric).
real rowvector _dmvp_colmiss(string scalar vars, string scalar touse)
{
    real matrix V
    st_view(V, ., tokens(vars), touse)
    if (rows(V) == 0) return(J(1, cols(V), 0))
    return(colmissing(V))
}

// The pattern string of each touse row into the str variable pvar ("+"
// observed, "." missing, a space before every fifth variable with skip) and
// its missing count into nvar, built in blocks of rows (all numeric).
void _dmvp_patt(string scalar vars, string scalar touse, string scalar pvar,
    string scalar nvar, real scalar skip)
{
    real matrix V, M, C
    real colvector mn
    string colvector s
    real rowvector pos
    real scalar N, K, L, lo, hi, B, r, i, p
    st_view(V, ., tokens(vars), touse)
    N = rows(V)
    K = cols(V)
    pos = J(1, K, .)
    p = 0
    for (i = 1; i <= K; i++) {
        if (skip & i > 1 & mod(i - 1, 5) == 0) p++
        p++
        pos[i] = p
    }
    L = p
    s = J(N, 1, "")
    mn = J(N, 1, .)
    B = 100000
    for (lo = 1; lo <= N; lo = hi + 1) {
        hi = min((lo + B - 1, N))
        M = V[|lo, 1 \ hi, K|] :>= .
        mn[|lo \ hi|] = rowsum(M)
        C = J(hi - lo + 1, L, 32)
        C[., pos] = 43 :+ 3 :* M
        for (r = 1; r <= hi - lo + 1; r++) s[lo + r - 1] = char(C[r, .])
    }
    st_sstore(., pvar, touse, s)
    st_store(., nvar, touse, mn)
}

// Rows (touse) whose missingness is monotone in the order of vars: no
// variable missing where the next one is observed (all numeric).
real scalar _dmvp_mono(string scalar vars, string scalar touse)
{
    real matrix V, M
    real scalar N, K, lo, hi, B, n
    st_view(V, ., tokens(vars), touse)
    N = rows(V)
    K = cols(V)
    if (K < 2) return(N)
    n = 0
    B = 200000
    for (lo = 1; lo <= N; lo = hi + 1) {
        hi = min((lo + B - 1, N))
        M = V[|lo, 1 \ hi, K|] :>= .
        n = n + sum(rowsum(M[., 1..K-1] :& !M[., 2..K]) :== 0)
    }
    return(n)
}

// Rows of each group (1 x G, matrix ngmat) and missing counts of each
// variable in each group (K x G, nmmat); grp holds 1..G on the touse rows.
void _dmvp_grpmiss(string scalar vars, string scalar grp, string scalar touse,
    string scalar nmmat, string scalar ngmat)
{
    real matrix V, nm, u, m
    real colvector g
    real rowvector ng
    real scalar G, K, j
    st_view(V, ., tokens(vars), touse)
    st_view(g, ., grp, touse)
    K = cols(V)
    G = max(g)
    nm = J(K, G, 0)
    ng = J(1, G, 0)
    u = uniqrows(g, 1)
    ng[u[., 1]'] = u[., 2]'
    for (j = 1; j <= K; j++) {
        // length(), not rows(): select() on one row can give 1 x 0
        m = select(g, V[., j] :>= .)
        if (length(m)) {
            m = vec(m)
            u = uniqrows(m, 1)
            nm[j, u[., 1]'] = u[., 2]'
        }
    }
    st_matrix(nmmat, nm)
    st_matrix(ngmat, ng)
}
end

exit

* Version 1.5.1 (08jul2026):
* - Fixed r(198) crash on variable names >=28 chars (per-variable pct local
*   keyed by name overflowed the 31-char macro-name limit; now parallel list)
* - Fixed generate() silently overwriting one indicator when two long names
*   truncated to the same stub
* - Fixed set varabbrev off leaking to the user on the no-missing-values exit
*   path (clean exit 0 inside capture bypassed the restore)
*
* Version 1.2.1 (21mar2026):
* - Fixed varabbrev unconditionally set to on (now saves/restores user setting)
* - Fixed string gby()/over() crashes in graph code (unquoted string comparison)
* - Fixed missing correlations shown as darkest positive in correlation heatmap
* - Fixed sthlp generate() abbreviation (g: -> gen:) and nodraw (nodr: -> nodraw)
* - Removed dead summ code
*
* Version 1.2.0 (19mar2026):
* - Fixed gby()/over() crash with string variables in graph(bar) (removed dead gbyval/overval)
* - Fixed matrix heatmap x-axis showing numbers instead of variable names (added value labels)
* - Fixed correlate option not displaying tetrachoric matrix (was header-only)
* - Fixed stacked option producing no visual effect (reimplemented with multi-variable segments)
* - Fixed generate() creating variable names exceeding 32-char limit
* - Fixed early exit not returning r(varlist_nomiss) when no missing values
* - Added validation: over() requires graph(bar), gby() requires graph(bar) or graph(patterns)
*
* Version 1.1.0 (03dec2025):
* - Added gby() option for stratified graphs by categorical variable
*   - graph(bar) gby(varname): faceted bar charts comparing missingness by group
*   - graph(patterns) gby(varname): faceted pattern charts by group
* - Added over() option for overlaid group comparison in graph(bar)
*   - Shows grouped bars with each category level side-by-side
* - Added stacked option for graph(bar) to show stacked bar visualization
* - Added groupgap() option to control spacing between bar groups
* - Added legendopts() for customizing legend in grouped charts
* - New return values: r(gby), r(gby_levels), r(over), r(over_levels)
* - Improved input validation for new options
*
* Version 1.0.1 (01dec2025):
* - Fixed nodrop option logic (was inverted)
* - Added input validation for minmissing/maxmissing consistency
* - Increased generated variable name limit from 26 to 31 characters
* - Enhanced graph options:
*   - Added title(), subtitle() for custom graph titles
*   - Added gname() to name graphs in memory
*   - Added gsaving() to save graphs to files
*   - Added nodraw to suppress graph display
*   - Added barcolor() for bar/patterns charts
*   - Added vertical/horizontal options for bar orientation
*   - Added top() to control number of patterns shown
*   - Added misscolor(), obscolor() for matrix heatmap customization
*   - Added textlabels to show correlation values in cells
*   - Added colorramp() for correlation heatmap (bluered, redblue, grayscale)
* - Improved correlation heatmap with finer color gradation (10 levels)
* - Dynamic marker/label sizing based on data dimensions
* - Better pattern note truncation for long patterns
*
* Changes from mvpatterns 2.0.0 (version 1.1.0):
* - Updated to version 14
* - Added percent option
* - Added cumulative option
* - Added ascending sort option
* - Added minmissing/maxmissing filters
* - Added generate option for missingness indicators
* - Added save option to export patterns
* - Added correlate option for tetrachoric correlations
* - Added monotone missingness test
* - Added wide display option
* - Added comprehensive summary statistics
* - Added sortpreserve to maintain original sort order
* - Expanded return values
* - Increased max variables to 244 (str244)
* - Improved formatting with thousands separators
* - Added nosummary option
* - Added graph(bar) for variable missingness bar chart
* - Added graph(patterns) for pattern frequency chart
* - Added graph(matrix) for obs x var heatmap
* - Added graph(correlation) for missingness correlation heatmap
* - Added scheme() option for graphs
