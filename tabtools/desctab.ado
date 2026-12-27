*! desctab Version 1.2.6  2026/12/27 - Consolidated descriptive Table 1 engine
*! Author: Timothy P Copeland, Karolinska Institutet
*! Fork of -table1_mc- version 3.5 (2024-12-19) by Mark Chatfield
*! This program generates descriptive statistics tables with formatting options
*! and can export them to Excel with automatic column width calculation

program define desctab, rclass
    version 17.0
    tempname _caller_r
    _return hold `_caller_r'
    local _own_r_posted = 0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    tempname _xlsx_book _p_raw_mata _smd_raw_mata _vl_vals _vl_text

    capture noisily {

    capture putexcel close

    * Auto-load shared helper programs if not already in memory
    capture _tabtools_helpers_ready
    if !_rc capture mata: assert(findexternal("_tt_sep_parse()") != NULL)
    if !_rc capture mata: assert(_tt_bundle_build() == "1.2.6")
    if _rc {
        capture findfile _tabtools_common.ado
        if _rc == 0 {
            run "`r(fn)'"
            capture _tabtools_helpers_ready
            if !_rc capture mata: assert(_tt_bundle_build() == "1.2.6")
            if _rc {
                display as error "_tabtools_common.ado failed to load fully; reinstall tabtools"
                exit 111
            }
        }
        else {
            display as error "_tabtools_common.ado not found; reinstall tabtools"
            exit 111
        }
    }
    _tabtools_require_helpers

**# Syntax Definition
    syntax [varlist(default=none)] [if] [in] [fweight], ///
        [by(varname)]           /// Optional grouping variable
        [vars(string)]          /// Variables to display: varname vartype [varformat], vars delimited by \
        [Format(string)]        /// Default format for continuous normal/skewed variables
        [PERCFormat(string)]    /// Default format for categorical/binary variables
        [NFormat(string)]       /// Format for counts (n and N); default is %12.0fc
        [iqrmiddle(string asis)] /// Symbol between Q1 and Q3; default is ", "
        [sdleft(string asis)]   /// Symbol before SD; default is "+/-"
        [sdright(string asis)]  /// Symbol after SD; default is "" (none)
        [gsdleft(string asis)]  /// Symbol before GSD; default is " (×/"
        [gsdright(string asis)] /// Symbol after GSD; default is ")"
        [percent]               /// Report categorical vars just as % (no N)
        [MISsing]               /// Don't exclude missing values
        [pdp(integer 3)]        /// Max decimal places in p-value < 0.1 (1-10)
        [highpdp(integer 2)]    /// Max decimal places in p-value >= 0.1 (1-10)
        [test]                  /// Include column specifying which test was used
        [STATistic]             /// Give value of test statistic
        [excel(string)]         /// Excel file to save output
        [xlsx(string)]          /// Synonym for excel()
        [sheet(string)]         /// Excel sheet name
        [title(string)]         /// Table title
        [clear]                 /// Keep resulting table in memory
        [percent_n]             /// Display as % (n) rather than n (%)
        [percsign(string asis)] /// Percent sign; default is "" (none)
        [SPACElowpercent]       /// Report e.g. ( 3%) rather than (3%) (no-space is default)
        [extraspace]            /// Helps alignment in DOCX with non-monospaced fonts
        [slashN]                /// Report n/N instead of n
        [total(string)]         /// Include total column ("before" or "after" group columns)
        [catrowperc]            /// Report row % rather than column % for categorical vars
        [varlabplus]            /// Add data type description to variable labels
        [HEADERPerc]            /// Add percentage of total to sample size row
        [BORDERstyle(string)]   /// Border style: "default" or "thin"
        [wt(varname)]           /// Importance/probability weight variable (e.g., IPTW)
        [smd]                   /// Standardized mean differences column
        [smdtype(string)]       /// pair (default), population, or maxpair
        [smdpair(string asis)]  /// Two by() values the pair SMD compares
        [FOOTnote(string)]      /// Footnote text below table
        [open]                  /// Open Excel file after export
        [BOLDp(string)]         /// Bold p-values below threshold
        [zebra]                 /// Alternating row shading
        [HIGHlight(string)]     /// Highlight rows where p < threshold
        [HEADERShade]           /// Header row shading in Excel
        [FRAme(string)]         /// Store output in a named frame
        [FONT(string)]          /// Font family for Excel output
        [FONTSIZE(string)]  /// Font size in points for Excel output
        [SMDThreshold(string)]  /// SMD threshold for conditional formatting (0.1 default; -1 = disabled)
        [NOSMDHighlight]        /// No SMD highlighting (same as smdthreshold(-1))
        [HEADERColor(string)]   /// Custom header background color (R G B)
        [ZEBRAColor(string)]    /// Custom zebra stripe color (R G B)
        [csv(string)]           /// Export data as CSV file
        [MARKdown(string)]      /// Export data as Markdown file
        [MDAPPend]              /// Append Markdown table
        [LATEX(string)]         /// Export data as LaTeX (booktabs) file
        [TEXAPPend]             /// Append LaTeX table
        [texdocument]            /// Complete LaTeX document
        [texopts(string asis)]   /// LaTeX layout sub-options
        [MISSINGSummary]        /// Add missing data summary row per variable
        [SMALLCells(string)]    /// Suppress counts below threshold and prevent reconstruction
        [NOSMALLCells]          /// Ignore a session smallcells default for this call
        [CELLReplace(string asis)] /// Replace named body cells: "rowlabel" column "text" [\ ...]
        [dots]                  /// Show progress dots per variable
        [WTCompare]             /// Side-by-side crude vs weighted comparison
        [WTN]                   /// Show weighted (effective) counts in weighted columns
        [NOPvalue]              /// Suppress p-value column

**# Input Validation and Option Setup

    * boldp() and highlight() are read as text so that an option not given
    * (-1 below) cannot collide with a typed value: with -1 defaults, a
    * typed -1 was taken as no option at rc 0. Every typed value is
    * range-checked below.
    foreach _nopt in boldp highlight {
        local _nval = strtrim(`"``_nopt''"')
        if `"`_nval'"' == "" {
            local `_nopt' -1
            continue
        }
        capture confirm number `_nval'
        if _rc {
            display as error "option `_nopt'() incorrectly specified"
            exit 198
        }
        if `_nval' == -1 {
            local _nmsg "between 0 and 1"
            display as error "`_nopt'() must be `_nmsg'"
            exit 198
        }
        local `_nopt' = `_nval'
    }

    local _markdown_title `"`macval(title)'"'

    _tabtools_validate_outputs "excel()" `"`macval(xlsx)'"' `"`macval(excel)'"' ///
        `"`macval(csv)'"' `"`macval(markdown)'"' `"`macval(latex)'"'

    * Accept xlsx() as synonym for excel(); two different workbooks are two
    * destinations, so the pair is refused rather than one silently dropped.
    if `"`macval(excel)'"' != "" & `"`macval(xlsx)'"' != "" & `"`macval(excel)'"' != `"`macval(xlsx)'"' {
        display as error "xlsx() and excel() are synonyms; specify one"
        exit 198
    }
    if `"`macval(excel)'"' == "" & `"`macval(xlsx)'"' != "" mata: st_local("excel", st_local("xlsx"))

    * Resolve persistent defaults
    if `boldp' == -1 & "$TABTOOLS_BOLDP" != "" local boldp = $TABTOOLS_BOLDP

    * With neither a varlist nor vars(), describe every variable in memory
    * except the by() variable, which would only be tabulated against itself.
    * varlist(default=none) tells this case apart from an explicit varlist.
    if "`vars'" == "" & "`varlist'" == "" {
        capture unab varlist : _all
        local _unab_rc = _rc
        if `_unab_rc' & !inlist(`_unab_rc', 102, 111) exit `_unab_rc'
        if "`by'" != "" local varlist : list varlist - by
        * the weight variables are not data rows either
        if "`wt'" != "" local varlist : list varlist - wt
        if "`weight'" != "" {
            local _dflt_wv = strtrim(subinstr(`"`exp'"', "=", "", 1))
            capture confirm variable `_dflt_wv', exact
            if !_rc local varlist : list varlist - _dflt_wv
        }
    }

    /* Build vars() from varlist if not specified (U1) */
    if "`vars'" == "" & "`varlist'" != "" {
        local vars ""
        local _vcount : word count `varlist'
        forvalues _vi = 1/`_vcount' {
            local _vname : word `_vi' of `varlist'
            if `_vi' > 1 local vars "`vars' \ "
            local vars "`vars'`_vname' auto"
        }
    }

    /* Validation: Check if vars() is specified */
    if "`vars'" == "" {
        display as error "vars() or varlist required"
        exit 100
    }

    * An empty smallcells() reads as absent to syntax; refuse it (r(198))
    * rather than fall through to no masking or the session default.
    if `"`smallcells'"' == "" {
        _tabtools_smallcells_opt __empty `macval(0)'
    }
    * smallcells(# [, primary]) / nosmallcells / session default
    * (tabtools set smallcells #). After this, smallcells holds the bare
    * threshold (or nothing) and _sc_mode is full or primary.
    _tabtools_smallcells_opt, smallcells(`smallcells') `nosmallcells'
    local smallcells `"`_sc_k'"'
    local _sc_primary = ("`_sc_mode'" == "primary")

    if "`smallcells'" != "" {
        local _sc_note "Counts below `smallcells' are shown as <`smallcells'; complementary cells are shown as ≥`smallcells' to prevent exact reconstruction. Percentages are withheld for any variable carrying a suppressed count."
        if `_sc_primary' local _sc_note "Counts from 1 to `=`smallcells' - 1' are shown as <`smallcells' without a percentage (primary suppression only: no complementary cells are masked). This protects printed counts only."
        if strpos(`"`macval(footnote)'"', `"`_sc_note'"') == 0 {
            if `"`macval(footnote)'"' == "" local footnote `"`_sc_note'"'
            * A footnote in paragraphs (" \ ") gets the notice as its own
            * last paragraph.
            else if strpos(`"`macval(footnote)'"', " \ ") {
                local footnote `"`macval(footnote)' \ `_sc_note'"'
            }
            else {
                local footnote `"`macval(footnote)' `_sc_note'"'
            }
        }
    }

    /* Validation: Check if by() variable exists */
    if "`by'" != "" {
        capture confirm variable `by'
        if _rc {
            display as error "by() variable `by' not found"
            exit 111
        }
    }

    /* Check if by() variable will cause naming conflicts.
       The reshape pipeline below produces wide columns named N_<level>,
       m_<level>, _columna_<level>, _columnb_<level>. A by-variable whose own
       name starts with N_, m_, or _column* would alias one of those during
       reshape and silently corrupt the output. See "Reserved by() variable
       names" in help table1_tc (Technical notes). */
    if (substr("`by'",1,2) == "N_" | substr("`by'",1,2) == "m_" | inlist("`by'", "N", "m") | ///
        inlist("`by'", "_", "_c","_co","_col","_colu","_colum","_column","_columna","_columnb")) {
        display as error "by() variable name `by' collides with internal reshape columns"
        display as error "Reserved prefixes: N_, m_; reserved names: N, m, _, _c, _co, _col, _colu, _colum, _column, _columna, _columnb"
        display as error "Rename the variable (e.g. {bf:rename `by' grp}); see {help table1_tc##technical:help table1_tc}"
        exit 498  // User-defined error
    }

    /* Session destinations (tabtools set workbook/markdown): used only when
       sheet() asks for a sheet, so a console-, frame()- or clear-only call
       never writes to the session workbook. An explicit option wins. */
    local _sess_xlsx 0
    local _sess_md 0
    local _sess_tex 0
    if `"`macval(sheet)'"' != "" {
        _tabtools_set_sinks resolve, xlsx(`"`excel'"') markdown(`"`markdown'"') `mdappend' ///
            latex(`"`latex'"') `texappend'
        local excel `"`_ss_xlsx'"'
        local markdown `"`_ss_md'"'
        local mdappend "`_ss_mdappend'"
        local latex `"`_ss_tex'"'
        local texappend "`_ss_texappend'"
        local _sess_xlsx = `_ss_xlsx_sess'
        local _sess_md = `_ss_md_sess'
        local _sess_tex = `_ss_tex_sess'
    }

    /* Check if Excel options are properly specified */
    local has_excel = `"`macval(excel)'"' != ""  // Boolean flag for Excel option
    local has_markdown = `"`markdown'"' != ""
    local has_latex = `"`latex'"' != ""
    local has_sheet = `"`macval(sheet)'"' != ""  // Boolean flag for sheet option
    local has_title = `"`macval(title)'"' != ""  // Boolean flag for title option
    local has_open = "`open'" != ""    // Boolean flag for open option

    if "`total'" != "" & !inlist("`total'", "before", "after") {
        display as error "total() must be before or after"
        exit 198
    }

    // Default sheet name when excel() is specified but sheet() is not
    if `has_excel' & !`has_sheet' {
        local sheet "Table 1"
        local has_sheet = 1
    }

    // Validate sheet name for Excel constraints
    if `has_sheet' _tabtools_validate_sheet `"`macval(sheet)'"' "sheet()"

    // sheet() only makes sense with excel(); title() also applies to Markdown.
    if !`has_excel' & `has_sheet' {
        display as error "sheet() is only available when using excel()"
        exit 498
    }
    local has_csv = `"`macval(csv)'"' != ""
    if !`has_excel' & !`has_markdown' & !`has_latex' & !`has_csv' & `has_title' {
        display as error "title() is only available when using excel(), csv(), markdown() or latex()"
        exit 498
    }
    if `has_open' & !`has_excel' {
        display as error "open requires excel() or xlsx()"
        exit 498
    }

    /* Validate Excel file path for security */
    if `has_excel' {
        if !regexm(lower(`"`macval(excel)'"'), "\.xlsx$") {
            display as error "excel()/xlsx() must specify a .xlsx file"
            exit 198
        }
        _tabtools_validate_path `"`macval(excel)'"' "excel()"
    }
    if "`mdappend'" != "" & !`has_markdown' {
        display as error "mdappend requires markdown()"
        exit 198
    }
    if "`texappend'" != "" & !`has_latex' {
        display as error "texappend requires latex()"
        exit 198
    }
    if "`texdocument'" != "" & !`has_latex' {
        display as error "texdocument requires latex()"
        exit 198
    }
    if `"`macval(texopts)'"' != "" & !`has_latex' {
        display as error "texopts() requires latex()"
        exit 198
    }
    if `has_latex' {
        _tabtools_validate_path `"`latex'"' "latex()"
    }
    if `has_markdown' {
        _tabtools_validate_path `"`markdown'"' "markdown()"
        local _md_lower = lower(`"`markdown'"')
        if !(strmatch(`"`_md_lower'"', "*.md") | ///
             strmatch(`"`_md_lower'"', "*.markdown") | ///
             strmatch(`"`_md_lower'"', "*.qmd") | ///
             strmatch(`"`_md_lower'"', "*.rmd")) {
            display as error "markdown() must specify a .md, .markdown, .qmd, or .rmd file"
            exit 198
        }
    }
    _tabtools_check_sinks, xlsx(`"`excel'"') csv(`"`csv'"') ///
        markdown(`"`markdown'"') latex(`"`latex'"') `texappend' `texdocument' texopts(`macval(texopts)') xlsxname("excel()")
    * C2 (codex audit 2026-09-26): validate frame() before anything is
    * written. It was checked only when the frame was stored, after the CSV
    * and Markdown files, so an occupied or invalid frame returned an error
    * after an existing report had already been overwritten.
    if `"`frame'"' != "" {
        _tabtools_frame_preflight `"`frame'"' "frame()"
    }

    /* Validate pdp and highpdp options */
    if `pdp' < 1 | `pdp' > 10 {
        display as error "pdp() must be between 1 and 10"
        exit 198
    }
    if `highpdp' < 1 | `highpdp' > 10 {
        display as error "highpdp() must be between 1 and 10"
        exit 198
    }

    /* Validate borderstyle option */
    local has_borderstyle = "`borderstyle'" != ""

    // borderstyle only makes sense with excel()
    if `has_borderstyle' & !`has_excel' {
        display as error "borderstyle() is only available when using excel()"
        exit 498
    }

    // borderstyle must be a valid value
    if `has_borderstyle' & !inlist("`borderstyle'", "default", "thin", "medium", "academic") {
        display as error "borderstyle() must be default, thin, medium, or academic"
        exit 498
    }

    /* Validate weight option metadata */
    if "`wt'" != "" {
        confirm numeric variable `wt'
        if "`weight'" == "fweight" {
            display as error "wt() and fweight cannot be used together"
            exit 198
        }
    }
    local has_wt = "`wt'" != ""
    local _suppress_p = `has_wt' | "`nopvalue'" == "nopvalue"

    /* Weighted display policy. The recommended weighted table reports
       percentages (plus SMD for balance), not counts: once weighted, the
       displayed count is a function of the percentage and N (effective
       n = % × N), so "n (%)" prints the same number twice and dresses a
       synthetic quantity up as a real frequency. Counts are therefore shown
       only on request, via wtn (or percent_n):
         - standalone weighted: percent-only by default; wtn restores the
           effective count as n (%), percent_n as % (n).
         - wtcompare: crude columns always keep n (%); weighted columns are
           percent-only by default, with wtn/percent_n restoring weighted n.
       See the weighted-data Technical note in help table1_tc. */
    if "`wtn'" != "" & !`has_wt' {
        display as error "wtn requires wt() to be specified"
        exit 198
    }
    if "`wtn'" != "" & "`percent'" != "" {
        display as error "wtn and percent are incompatible (percent suppresses all counts)"
        exit 198
    }
    local _show_wtn = ("`percent_n'" != "" | "`wtn'" != "")
    if `has_wt' & !`_show_wtn' & "`wtcompare'" == "" {
        local percent "percent"
    }

    /* A percent-only cell publishes nothing BUT the percentage, and a published
       percentage releases its own denominator (the per-variable non-missing
       count). A protected block has to withhold that percentage, which would
       leave the block empty, so the combination cannot be protected and is
       refused rather than shipped as a reconstructable table. This check sits
       after the weighted default above so it catches an implicitly set
       percent, not only an explicitly requested one. wtcompare is exempt
       from that default, but its weighted columns are percent-only unless
       wtn or percent_n restores the count, so it is refused on the same
       terms. */
    if "`smallcells'" != "" & ("`percent'" != "" | ///
        (`has_wt' & "`wtcompare'" != "" & !`_show_wtn')) {
        display as error "smallcells() cannot be combined with percent-only display"
        display as error "Hint: use percent_n, wtn, or the default n (%); percentages are withheld for any variable that carries a suppressed count"
        exit 198
    }

    /* Validate new options */

    * SMD requires by() with 2+ groups
    local has_smd = "`smd'" != ""
    if `has_smd' & "`by'" == "" {
        display as error "smd option requires by() to be specified"
        exit 198
    }

    * smdtype()/smdpair() (multi-group SMD). smdtype is spelled out in full:
    * SMDThreshold already owns the abbreviation smdt.
    local smdtype = strlower(strtrim(`"`smdtype'"'))
    if "`smdtype'" != "" & !`has_smd' {
        display as error "smdtype() requires smd"
        exit 198
    }
    if `"`smdpair'"' != "" & !`has_smd' {
        display as error "smdpair() requires smd"
        exit 198
    }
    if "`smdtype'" == "" local smdtype "pair"
    if !inlist("`smdtype'", "pair", "population", "maxpair") {
        display as error "smdtype() must be pair, population, or maxpair"
        exit 198
    }
    if `"`smdpair'"' != "" & "`smdtype'" != "pair" {
        display as error "smdpair() requires smdtype(pair): population and maxpair use every group"
        exit 198
    }

    * wtcompare requires both wt() and by()
    local has_wtcompare = "`wtcompare'" != ""
    if `has_wtcompare' & !`has_wt' {
        display as error "wtcompare requires wt() to be specified"
        exit 198
    }
    if `has_wtcompare' & "`by'" == "" {
        display as error "wtcompare requires by() to be specified"
        exit 198
    }

    * Validate boldp
    local has_boldp = `boldp' != -1
    if `has_boldp' & (`boldp' <= 0 | `boldp' >= 1) {
        display as error "boldp() must be between 0 and 1"
        exit 198
    }

    * Validate highlight
    local has_highlight = `highlight' != -1
    if `has_highlight' & (`highlight' <= 0 | `highlight' >= 1) {
        display as error "highlight() must be between 0 and 1"
        exit 198
    }

    * Validate smdthreshold. Parsed as a string so an explicit
    * smdthreshold() is detectable: combined with nosmdhighlight it would
    * ask for highlighting and no highlighting at once.
    local smdthreshold = strtrim(`"`smdthreshold'"')
    if `"`smdthreshold'"' != "" {
        capture confirm number `smdthreshold'
        if _rc {
            display as error "smdthreshold() must be a number"
            exit 198
        }
        if "`nosmdhighlight'" != "" {
            display as error "nosmdhighlight and smdthreshold() may not be combined"
            exit 198
        }
    }
    else local smdthreshold = 0.1
    if "`nosmdhighlight'" != "" local smdthreshold = -1
    if `smdthreshold' != -1 & `smdthreshold' <= 0 {
        display as error "smdthreshold() must be positive or -1 to disable highlighting"
        exit 198
    }

    * Resolve formatting
    _tabtools_resolve_format, font(`"`font'"') fontsize(`fontsize') fsexplicit borderstyle(`borderstyle') headershade(`headershade')

    _tabtools_resolve_colors, headercolor(`"`headercolor'"') zebracolor(`"`zebracolor'"')

    * Initialize test tracking for methods paragraph (C5)
    local _used_ttest 0
    local _used_anova 0
    local _used_wilcoxon 0
    local _used_kw 0
    local _used_chi2 0
    local _used_fisher 0

    /* Set default formats if not specified */
    if `"`nformat'"' == "" local nformat "%12.0fc"        // Default format for counts
    * GSD precision: the geometric SD is a multiplicative factor near 1, so the
    * package-default %2.0f would print every GSD as "×/1". Without a user
    * format (format(), or a per-variable fmt1/fmt2) the GSD gets two decimals.
    local _gsd_default ""
    if `"`format'"' == "" local _gsd_default "%4.2f"
    if `"`format'"' == "" local format "%2.0f"            // Default format for continuous vars
    if `"`percformat'"' == "" local percformat "%5.0f"    // Default format for percentages
    local percsign = subinstr(strtrim(`"`percsign'"'), char(34), "", .)  // strip quotes from asis
    if `"`iqrmiddle'"' == "" local iqrmiddle `"", ""'     // Default separator for IQR
    mata: st_local("iqrmiddle_clean", _tt_strip_outer_quotes(st_local("iqrmiddle")))
    if `"`sdleft'"' == "" local sdleft `""±""'            // Default symbol before SD
    if `"`sdright'"' == "" local sdright `""""'           // Default symbol after SD (none)
    mata: st_local("sdleft_clean", _tt_strip_outer_quotes(st_local("sdleft")))
    mata: st_local("sdright_clean", _tt_strip_outer_quotes(st_local("sdright")))
    local meanSD `"mean`macval(sdleft_clean)'SD`macval(sdright_clean)'"'

    if `"`gsdleft'"' == "" local gsdleft `"" (×/""'       // Default format before GSD
    if `"`gsdright'"' == "" local gsdright `"")""'        // Default format after GSD
    mata: st_local("gsdleft_clean", _tt_strip_outer_quotes(st_local("gsdleft")))
    mata: st_local("gsdright_clean", _tt_strip_outer_quotes(st_local("gsdright")))
    local gmeanSD `"geometric mean`macval(gsdleft_clean)'GSD`macval(gsdright_clean)'"'

    /* Configure display formats for different variable types */
    local n "No."  // Column header for count (updated from just "n")
    if "`slashN'" == "slashN" local n "`n'/total"  // Modified for slashN option
    local percentage "%"  // Default percentage label

    // Handle row percentage display for categorical variables
    if "`catrowperc'" != "" {
        local percentage2 `"`percentage'"'
        local percentage2 "column `percentage'"  // Column percentage label

        // Format footnote based on options
        if "`percent_n'" == "percent_n" & "`percent'"=="" local percfootnote2 "`percentage2' (`n')"
        if "`percent_n'" != "percent_n" & "`percent'"=="" local percfootnote2 "`n' (`percentage2')"
        if "`percent'"=="percent" local percfootnote2 "`percentage2'"

        local percentage "row `percentage'"  // Row percentage label
    }

    // Standard format for percentage display
    if "`percent_n'" == "percent_n" & "`percent'"=="" local percfootnote "`percentage' (`n')"
    if "`percent_n'" != "percent_n" & "`percent'"=="" local percfootnote "`n' (`percentage')"
    if "`percent'"=="percent" local percfootnote "`percentage'"

    // Use percfootnote as default for percfootnote2 if not set
    if `"`percfootnote2'"' == "" local percfootnote2 "`percfootnote'"

**# Data Preparation

    /* Save by-variable label before any preserve (for methods paragraph) */
    local _bylab ""
    if "`by'" != "" {
        local _bylab : variable label `by'
        if `"`macval(_bylab)'"' == "" local _bylab "`by'"
    }

    /* Mark observations to include in analysis before sample-dependent validation */
    marksample touse, novarlist  // Creates indicator variable for observations that satisfy if/in conditions
    * wtcompare: the crude columns describe the unweighted cohort, so they
    * keep the records whose wt() is zero or missing (unmatched records
    * under matching weights), which the weighted columns leave out.
    tempvar _cr_touse
    if `has_wtcompare' quietly generate byte `_cr_touse' = `touse'
    if `has_wt' markout `touse' `wt'  // Exclude observations with missing weights

    /* Validate wt() only within the analysis sample */
    if `has_wt' {
        quietly count if `touse' & `wt' < 0
        if r(N) > 0 {
            display as error "wt() variable must be non-negative"
            exit 498
        }
        quietly replace `touse' = 0 if `touse' & `wt' <= 0
    }

    /* Validate that observations remain after if/in conditions */
    quietly count if `touse'
    if r(N) == 0 {
        display as error "no observations"
        exit 2000
    }

    /* Stage the analytical table in frames; no intermediate .dta files. */
    tempname _result_frame _wtc_crude_table
    local _caller_frame = c(frame)

    /* Initialize row order counter */
    local sortorder=1  // Counter to maintain the order of variables in the final table

    /* Create numeric group variable */
    tempvar groupnum  // Temporary variable for numeric group codes
    if "`by'"=="" {
        gen byte `groupnum'=1  // Create single placeholder group if no by() variable
        local total ""         // No total column needed
    }
    else {
        // Convert string by() variable to numeric if needed
        capture confirm numeric variable `by'
        * C1 (codex audit 2026-09-26): not clonevar, which re-expands the
        * variable label as macro syntax and fails r(132) on a backtick.
        * The copy keeps type, format, value label and (via Mata) the label.
        if !_rc {
            local _cv_type : type `by'
            qui generate `_cv_type' `groupnum' = `by'
            local _cv_fmt : format `by'
            format `groupnum' `_cv_fmt'
            local _cv_vl : value label `by'
            if "`_cv_vl'" != "" label values `groupnum' `_cv_vl'
            mata: st_varlabel("`groupnum'", st_varlabel("`by'"))
        }
        else {
            qui encode `by', gen(`groupnum')  // If by() is string, encode to numeric
            local _enc_labels "`_enc_labels' `groupnum'"
        }
        * Test the stored numbers. Rounded level text can turn a fraction
        * into an integer that no observation in the group actually has.
        quietly count if `touse' & !missing(`groupnum') & `groupnum' != int(`groupnum')
        if r(N) {
            display as error "by() variable must be either (i) string, or (ii) numeric and contain only non-negative integers, whether or not a value label is attached"
            exit 498
        }
        // Double storage holds every validated integer code exactly, and the
        // total sentinel c(maxlong) too. F04 (codex audit 2026-09-27): a
        // forced recast to long turned a valid code such as 3e9 into missing,
        // and the whole group silently left the table and the total.
        local _gn_type : type `groupnum'
        if "`_gn_type'" != "double" qui recast double `groupnum'
    }

    /* Validate the grouping variable */
    qui su `groupnum' if `touse', meanonly
    // Check that grouping variable values are non-negative. Read r() in the
    // expression, not as a macro: an all-missing by() leaves r(min) empty and
    // `if  < 0 {' is a parse error that closes the capture block early.
    if r(N) > 0 & r(min) < 0 {
        display as error "by() variable must be either (i) string, or (ii) numeric and contain only non-negative integers, whether or not a value label is attached"
        exit 498
    }

    /* Sentinel value for total column (replaces hardcoded 919) */
    local _total_code = c(maxlong)

    // Check if grouping variable contains the reserved sentinel value (used for totals)
    qui count if `groupnum' == `_total_code' & `touse'
    if `r(N)' > 0 {
        display as error "by() variable not allowed to take the value `_total_code' due to internal coding. Please recode to any other non-negative integer."
        exit 498
    }

    // Get unique values of the grouping variable
    _tabtools_levels `groupnum' if `touse', local(levels)
    local _group_levels "`levels'"  // Save group levels for wtcompare merge

    * The crude columns are the groups of the weighted table: a by() group
    * with no positive weight has no weighted column to sit beside.
    if `has_wtcompare' {
        tempvar _cr_ingrp
        quietly generate byte `_cr_ingrp' = 0
        foreach _crl of local levels {
            quietly replace `_cr_ingrp' = 1 if `groupnum' == `_crl'
        }
        quietly count if `_cr_touse' & !`_cr_ingrp' & !missing(`groupnum')
        if r(N) > 0 {
            display as text "note: wtcompare: `r(N)' record(s) in by() groups with no positive weight are left out of the crude columns"
        }
        quietly replace `_cr_touse' = 0 if !`_cr_ingrp'
        drop `_cr_ingrp'
    }

    /* Check that all group values are integers (re-check after recast) */
    foreach l of local levels {
        capture confirm integer number `l'
        if _rc!=0 {
            display as error "by() variable must be either (i) string, or (ii) numeric and contain only non-negative integers, whether or not a value label is attached"
            exit 498
        }
    }

    /* Determine number of groups and validate */
    local groupcount: word count `levels'  // Count number of unique groups
    // Check that by() has at least 2 groups if specified
    if `groupcount'<2 & "`by'"!="" {
        display as error "by() variable must have at least 2 levels"
        exit 498
    }

    * Group columns are named <by>_<level> (and <by>_T with total()), the
    * names frame() and clear hand back. Refuse up front a by() name too long
    * to carry them, rather than failing r(198) on an internal rename.
    if "`by'" != "" {
        local _by_plen = cond(`has_wtcompare', max(strlen("`by'"), 2), strlen("`by'"))
        local _by_maxlen = `_by_plen' + 2 * ("`total'" != "")
        foreach _bl of local levels {
            local _by_maxlen = max(`_by_maxlen', `_by_plen' + 1 + strlen("`_bl'"))
        }
        if `_by_maxlen' > 32 {
            display as error "by() variable name `by' is too long for the output column names"
            display as error "desctab names the group columns `by'_<level>" ///
                cond("`total'" != "", " and `by'_T", "") ///
                ", which must fit in 32 characters (longest here: `_by_maxlen')"
            display as error "Rename the variable to a shorter name (e.g. {bf:rename `by' grp})"
            exit 198
        }
    }

    /* Store group level values for SMD comparisons */
    tokenize `levels'
    local level1 `1'
    local level2 `2'
    local level3 `3'

    * smdpair(): map the two groups the user named to group codes. A token
    * can name a group by value (a number, numeric by() only) or by label
    * (the string value of a string by(), or the value-label text of a
    * numeric by(); an unlabelled value's label is the value itself). A
    * token that names one group by value and a DIFFERENT group by label
    * (value labels that are themselves numbers) is refused as ambiguous
    * unless the suboption values or labels says which reading to use.
    * Quotes only group a label with spaces; they do not select labels.
    local _smdpair_codes ""
    if `has_smd' & `"`macval(smdpair)'"' != "" {
        capture confirm numeric variable `by'
        local _sp_numby = !_rc
        local _sp_all : copy local smdpair
        local _sp_mode ""
        _parse comma _sp_lhs _sp_rhs : _sp_all
        if `"`macval(_sp_rhs)'"' != "" {
            local _sp_mode = strlower(strtrim(substr(`"`macval(_sp_rhs)'"', 2, .)))
            if !inlist("`_sp_mode'", "values", "labels") {
                display as error "smdpair(): the suboption must be values or labels"
                exit 198
            }
            local _sp_all : copy local _sp_lhs
        }
        local _sp_rest : copy local _sp_all
        local _sp_codes ""
        local _sp_n 0
        while `"`macval(_sp_rest)'"' != "" {
            gettoken _sp_tok _sp_rest : _sp_rest
            if `"`macval(_sp_tok)'"' == "" continue
            local ++_sp_n
            if `_sp_n' > 2 continue
            * groups named by value, and by label
            local _sp_vhit ""
            local _sp_lhit ""
            capture confirm number `_sp_tok'
            local _sp_isnum = !_rc
            foreach _l of local levels {
                if `_sp_numby' & `_sp_isnum' & "`_sp_mode'" != "labels" {
                    if `_l' == `_sp_tok' local _sp_vhit "`_sp_vhit' `_l'"
                }
                if "`_sp_mode'" != "values" | !`_sp_numby' {
                    local _sp_lab : label (`groupnum') `_l'
                    if `"`macval(_sp_lab)'"' == `"`macval(_sp_tok)'"' local _sp_lhit "`_sp_lhit' `_l'"
                }
            }
            local _sp_vhit : list retokenize _sp_vhit
            local _sp_lhit : list retokenize _sp_lhit
            if "`_sp_vhit'" != "" & "`_sp_lhit'" != "" & "`_sp_vhit'" != "`_sp_lhit'" {
                local _sp_vlab : label (`groupnum') `_sp_vhit'
                display as error `"smdpair(): `macval(_sp_tok)' is ambiguous: it is the value of the group labelled "`macval(_sp_vlab)'" and the label of the group with value `_sp_lhit'"'
                display as error `"  add values or labels to say which is meant, e.g. smdpair(`macval(_sp_all)', values)"'
                exit 198
            }
            local _sp_hit : list _sp_vhit | _sp_lhit
            if `: word count `_sp_hit'' != 1 {
                display as error `"smdpair(): `macval(_sp_tok)' does not name exactly one group of `by'"'
                exit 198
            }
            local _sp_codes "`_sp_codes' `_sp_hit'"
        }
        if `_sp_n' != 2 {
            display as error "smdpair() requires exactly two groups of by()"
            exit 198
        }
        local level1 : word 1 of `_sp_codes'
        local level2 : word 2 of `_sp_codes'
        if `level1' == `level2' {
            display as error "smdpair() must name two different groups"
            exit 198
        }
        local _smdpair_codes "`level1' `level2'"
    }

    * SMD column header and the note naming what it compares. The header is
    * the smd_str variable label, which every sink reads (console listing,
    * excel(), csv(), markdown(), frame(), clear), so a 3+ group table never
    * carries a bare "SMD". The note joins footnote() (excel, csv,
    * markdown), prints above the console table, is r(smdnote), and is the
    * frame characteristic _dta[tabtools_smdnote].
    local _smd_header "SMD"
    local _smd_note ""
    if `has_smd' {
        local _l1lab : label (`groupnum') `level1'
        local _l2lab : label (`groupnum') `level2'
        if "`smdtype'" == "pair" & `groupcount' > 2 {
            local _smd_header `"SMD (`macval(_l1lab)' vs `macval(_l2lab)')"'
            if "`_smdpair_codes'" == "" local _smd_note `"SMD compares `macval(_l1lab)' vs `macval(_l2lab)' only (the first two of `groupcount' groups)."'
            else local _smd_note `"SMD compares `macval(_l1lab)' vs `macval(_l2lab)' only (2 of `groupcount' groups, chosen with smdpair())."'
        }
        else if "`smdtype'" == "pair" & "`_smdpair_codes'" != "" {
            local _smd_header `"SMD (`macval(_l1lab)' vs `macval(_l2lab)')"'
        }
        else if "`smdtype'" == "population" {
            local _smd_header "Pop. SB"
            local _smd_note "Pop. SB: largest absolute difference between a group mean and the overall mean, in overall-sample SDs, across the `groupcount' groups (McCaffrey et al. 2013)."
        }
        else if "`smdtype'" == "maxpair" {
            local _smd_header "Max SMD"
            local _smd_note "Max SMD: largest absolute pairwise difference across the `groupcount' groups, in the root-mean of the group variances."
        }
        if `"`macval(_smd_note)'"' != "" {
            display as text `"{bf:Note:} `macval(_smd_note)'"'
            if strpos(`"`macval(footnote)'"', `"`macval(_smd_note)'"') == 0 {
                if `"`macval(footnote)'"' == "" local footnote `"`macval(_smd_note)'"'
                else if strpos(`"`macval(footnote)'"', " \ ") {
                    local footnote `"`macval(footnote)' \ `macval(_smd_note)'"'
                }
                else local footnote `"`macval(footnote)' `macval(_smd_note)'"'
            }
        }
    }

    /* Create placeholder group variable if not specified */
    if "`by'"=="" local group `groupnum'

    /* wtcompare: two-pass loop setup */
    if `has_wtcompare' {
        local _wtc_passes "crude weighted"
    }
    else {
        local _wtc_passes "single"
    }
    local _wtc_save_sortorder = `sortorder'
    local _wtc_save_has_wt = `has_wt'
    local _wtc_save_has_smd = `has_smd'

**# Fast Aggregation
    local _fast_weight ""
    if "`weight'" != "" local _fast_weight "[`weight'`exp']"

    local _fast_common_opts `"replace stub(`groupnum') totalcode(`_total_code')"'
    if "`total'" != "" local _fast_common_opts `"`_fast_common_opts' total(`total')"'
    if "`missing'" != "" local _fast_common_opts `"`_fast_common_opts' missing"'
    if "`missingsummary'" != "" local _fast_common_opts `"`_fast_common_opts' missingsummary"'
    if "`smallcells'" != "" local _fast_common_opts `"`_fast_common_opts' smallcells(`smallcells')"'
    if "`smallcells'" != "" & `_sc_primary' local _fast_common_opts `"`_fast_common_opts' scprimary"'
    if "`percent'" != "" local _fast_common_opts `"`_fast_common_opts' percent"'
    if "`percent_n'" != "" local _fast_common_opts `"`_fast_common_opts' percent_n"'
    if "`slashN'" != "" local _fast_common_opts `"`_fast_common_opts' slashN"'
    if "`catrowperc'" != "" local _fast_common_opts `"`_fast_common_opts' catrowperc"'
    if "`varlabplus'" != "" local _fast_common_opts `"`_fast_common_opts' varlabplus"'
    if "`spacelowpercent'" == "" local _fast_common_opts `"`_fast_common_opts' nospacelowpercent"'
    if "`extraspace'" != "" local _fast_common_opts `"`_fast_common_opts' extraspace"'
    if `"`format'"' != "" local _fast_common_opts `"`_fast_common_opts' format(`"`format'"')"'
    if `"`percformat'"' != "" local _fast_common_opts `"`_fast_common_opts' percformat(`"`percformat'"')"'
    if "`_gsd_default'" != "" local _fast_common_opts `"`_fast_common_opts' gsdformat(`_gsd_default')"'
    if `"`nformat'"' != "" local _fast_common_opts `"`_fast_common_opts' nformat(`"`nformat'"')"'
    if `"`iqrmiddle'"' != "" local _fast_common_opts `"`_fast_common_opts' iqrmiddle(`iqrmiddle')"'
    if `"`sdleft'"' != "" local _fast_common_opts `"`_fast_common_opts' sdleft(`sdleft')"'
    if `"`sdright'"' != "" local _fast_common_opts `"`_fast_common_opts' sdright(`sdright')"'
    if `"`gsdleft'"' != "" local _fast_common_opts `"`_fast_common_opts' gsdleft(`gsdleft')"'
    if `"`gsdright'"' != "" local _fast_common_opts `"`_fast_common_opts' gsdright(`gsdright')"'
    if `"`percsign'"' != "" local _fast_common_opts `"`_fast_common_opts' percsign(`percsign')"'

    local _fast_analysis_opts ""
    if "`smd'" != "" local _fast_analysis_opts `"`_fast_analysis_opts' smd"'
    if "`smd'" != "" & "`smdtype'" != "pair" local _fast_analysis_opts `"`_fast_analysis_opts' smdtype(`smdtype')"'
    if "`_smdpair_codes'" != "" local _fast_analysis_opts `"`_fast_analysis_opts' smdpair(`_smdpair_codes')"'
    if "`test'" != "" local _fast_analysis_opts `"`_fast_analysis_opts' test"'
    if "`statistic'" != "" local _fast_analysis_opts `"`_fast_analysis_opts' statistic"'
    if "`nopvalue'" != "" local _fast_analysis_opts `"`_fast_analysis_opts' nopvalue"'

    * Progress dots (opt-in): one dot per analysis variable about to be
    * processed. Help documents this; it was declared but unwired before.
    if "`dots'" != "" {
        local _ndelim = length(`"`vars'"') - length(subinstr(`"`vars'"', "\", "", .))
        local _nspec = `_ndelim' + 1
        display as text "Processing `_nspec' variable(s): " _continue
        forvalues _d = 1/`_nspec' {
            display as text "." _continue
        }
        display as text ""
    }

    if !`has_wtcompare' {
        local _fast_single_opts `"`_fast_common_opts' `_fast_analysis_opts'"'
        if `has_wt' local _fast_single_opts `"`_fast_single_opts' wt(`wt')"'
        _desctab_collect `_fast_weight' if `touse', ///
            by(`groupnum') vars(`vars') frame(`_result_frame') ///
            `_fast_single_opts'

        local _processed_varlist = strtrim("`r(varlist)'")
        local _resolved_has_bin = r(has_bin)
        local _resolved_has_cat = r(has_cat)
        local _resolved_has_contn = r(has_contn)
        local _resolved_has_contln = r(has_contln)
        local _resolved_has_conts = r(has_conts)
        local _used_ttest = r(used_ttest)
        local _used_anova = r(used_anova)
        local _used_wilcoxon = r(used_wilcoxon)
        local _used_kw = r(used_kwallis)
        local _used_chi2 = r(used_chi2)
        local _used_fisher = r(used_fisher)
    }
    else {
        * Resolve auto variable types once on touse so both crude and weighted
        * passes tabulate the exact same type for every variable.
        local _wtc_vars ""
        local _wtc_rest : copy local vars
        gettoken _wtc_arg _wtc_rest : _wtc_rest, parse("\")
        while `"`_wtc_arg'"' != "" {
            if `"`_wtc_arg'"' != "\" {
                local _wv : word 1 of `_wtc_arg'
                local _wt : word 2 of `_wtc_arg'
                local _wf1 : word 3 of `_wtc_arg'
                local _wf2 : word 4 of `_wtc_arg'
                if "`_wv'" != "" {
                    confirm variable `_wv'
                    if "`_wt'" == "" | "`_wt'" == "auto" {
                        _tabtools_detect_vartype `_wv' if `touse'
                        local _wt `"`result'"'
                    }
                    if `"`_wtc_vars'"' != "" local _wtc_vars `"`_wtc_vars' \ "'
                    local _wtc_vars `"`_wtc_vars'`_wv' `_wt' `_wf1' `_wf2'"'
                }
            }
            gettoken _wtc_arg _wtc_rest : _wtc_rest, parse("\")
        }

        _desctab_collect if `_cr_touse', ///
            by(`groupnum') vars(`_wtc_vars') frame(`_wtc_crude_table') ///
            `_fast_common_opts' nopvalue

        local _fast_weighted_opts `"`_fast_common_opts' `_fast_analysis_opts' wt(`wt') wtcompare"'
        /* Recommended default: weighted columns are percent-only. wtn/percent_n
           (captured in _show_wtn) restore the weighted effective count. The
           crude pass above always keeps n (%). */
        if !`_show_wtn' local _fast_weighted_opts `"`_fast_weighted_opts' percent"'
        _desctab_collect if `touse', ///
            by(`groupnum') vars(`_wtc_vars') frame(`_result_frame') ///
            `_fast_weighted_opts'

        local _processed_varlist = strtrim("`r(varlist)'")
        local _resolved_has_bin = r(has_bin)
        local _resolved_has_cat = r(has_cat)
        local _resolved_has_contn = r(has_contn)
        local _resolved_has_contln = r(has_contln)
        local _resolved_has_conts = r(has_conts)
        local _used_ttest = r(used_ttest)
        local _used_anova = r(used_anova)
        local _used_wilcoxon = r(used_wilcoxon)
        local _used_kw = r(used_kwallis)
        local _used_chi2 = r(used_chi2)
        local _used_fisher = r(used_fisher)

        frame `_wtc_crude_table' {
            capture confirm variable sort1
            if !_rc quietly replace sort1 = sort1 + 1 if sort1 >= 2

            local _wtc_merge_levels `"`_group_levels'"'
            if "`total'" != "" local _wtc_merge_levels "`_wtc_merge_levels' `_total_code'"

            * A column exists only for the levels and modes present; a column
            * that is there must rename, so a collision fails loudly.
            foreach lv of local _wtc_merge_levels {
                foreach _crpair in "`groupnum'`lv' _cr_`lv'" "_columna_`lv' _cr_columna_`lv'" ///
                    "_columnb_`lv' _cr_columnb_`lv'" "N_`lv' _cr_N_`lv'" ///
                    "_scmask_`lv' _cr_scmask_`lv'" "_scmiss_`lv' _cr_scmiss_`lv'" {
                    gettoken _crold _crnew : _crpair
                    capture confirm variable `_crold'
                    if !_rc rename `_crold' `_crnew'
                }
            }
            capture confirm variable _sc_derived
            if !_rc rename _sc_derived _cr_sc_derived
            capture confirm variable sort2
            if _rc gen sort2 = 0
            rename sort2 _cr_sort2
            rename factor _cr_factor
            rename factor_sep _cr_factor_sep
            rename cat_not_top_row _cr_cat_not_top
            rename _tt_rowkind _cr_rowkind
            keep sort1 _tt_lvlkey _cr_*
            * Stata 17 frget omits underscore-prefixed variables and cannot
            * copy strL. Use a temporary legal prefix and bounded strings.
            rename _cr_* crtmp_*
            foreach _crv of varlist crtmp_* {
                capture confirm string variable `_crv'
                if !_rc recast str2045 `_crv'
            }
        }

        frame `_result_frame' {
            capture confirm variable sort2
            if _rc gen sort2 = 0
            quietly frlink 1:1 sort1 _tt_lvlkey, frame(`_wtc_crude_table') generate(_wtc_link)
            quietly frget crtmp_*, from(_wtc_link)
            drop crtmp_sort2 crtmp_factor crtmp_factor_sep crtmp_cat_not_top crtmp_rowkind
            * Append any crude-only category rows (e.g. a level whose wt == 0
            * for every observation) so they appear on their own row instead of
            * shifting into another category.
            local _wtc_unmatched 0
            frame `_wtc_crude_table' {
                quietly frlink 1:1 sort1 _tt_lvlkey, frame(`_result_frame') generate(_wtc_back)
                quietly count if missing(_wtc_back)
                local _wtc_unmatched = r(N)
                if `_wtc_unmatched' > 0 {
                    tempfile _wtc_extra
                    preserve
                    quietly keep if missing(_wtc_back)
                    drop _wtc_back
                    rename crtmp_sort2 sort2
                    rename crtmp_factor factor
                    rename crtmp_factor_sep factor_sep
                    rename crtmp_cat_not_top cat_not_top_row
                    rename crtmp_rowkind _tt_rowkind
                    quietly save `"`_wtc_extra'"', replace
                    restore
                }
                drop _wtc_back
            }
            if `_wtc_unmatched' > 0 {
                local _wtc_preN = _N
                quietly append using `"`_wtc_extra'"'
                foreach lv of local _wtc_merge_levels {
                    capture confirm string variable `groupnum'`lv'
                    if !_rc {
                        local _wt_zero = cond(!`_show_wtn', "0`percsign'", "0 (0`percsign')")
                        quietly replace `groupnum'`lv' = `"`_wt_zero'"' if _n > `_wtc_preN' & `groupnum'`lv' == ""
                    }
                }
            }
            rename crtmp_* _cr_*
            drop _wtc_link
            sort sort1 sort2
        }
    }


**# Finalize Results Table

    /* Get value labels for group if available */
    local vallab: value label `groupnum'
    * C1 (codex audit 2026-09-26): the value label is carried across the
    * frame copy in Mata. -label save- followed by -do- re-parsed every label
    * as do-file source, so a $word expanded and a backtick broke the text.
    if "`vallab'"!="" {
        mata: `_vl_vals' = .
        mata: `_vl_text' = ""
        mata: st_vlload("`vallab'", `_vl_vals', `_vl_text')
    }

    /* Get levels of group variable for subsequent labelling */
    _tabtools_levels `groupnum' if `touse', local(levels)

    /* Load results table */
    preserve
    frame copy `_result_frame' `_caller_frame', replace
    if `_suppress_p' {
        capture drop p
        capture drop test
        capture drop statistic
    }
    if "`test'" != "test" capture drop test
    if "`statistic'" != "statistic" capture drop statistic
    if !`has_smd' capture drop smd_val

    /* Restore value labels if available */
    if "`vallab'" != "" {
        mata: st_vlmodify("`vallab'", `_vl_vals', `_vl_text')
    }

    * Whether the group variable carries its own value label. The tempname
    * label made below for the Total sentinel must not switch an unlabeled
    * by() from "by = level" headers to bare level codes.
    local _has_userlab = ("`vallab'" != "")

    /* Set up total column label */
    if "`total'" != "" {
        // If no value label exists, generate a unique tempname to avoid
        // mutating any user label of the same arbitrary name.
        if "`vallab'"=="" {
            tempname _t1tc_vallab
            local vallab `"`_t1tc_vallab'"'
        }
        label define `vallab' `_total_code' `"Total"', modify  // Add "Total" label for sentinel
        local levels "`levels' `_total_code'"  // Add sentinel to levels list
    }

    /* Apply labels to each group column */
    foreach level of local levels {
        if !`_has_userlab' & "`level'" != "`_total_code'" {
            // If no value label, use by-variable name and value
            lab var `groupnum'`level' "`by' = `level'"
            if `has_wtcompare' {
                capture confirm variable _cr_`level'
                if !_rc lab var _cr_`level' "Crude `by' = `level'"
            }
        }
        else {
            // Use value label if available
            * C1 (codex audit 2026-09-26): the value label is data;
            * macval() keeps a $word or a backtick in it from expanding.
            local lab: label `vallab' `level'
            * Set in Mata: the -lab- abbreviation is an ado wrapper that
            * runs -label `0'- and so expands the text a second time.
            mata: st_varlabel("`groupnum'`level'", st_local("lab"))
            if `has_wtcompare' {
                capture confirm variable _cr_`level'
                if !_rc mata: st_varlabel("_cr_`level'", "Crude " + st_local("lab"))
            }
        }
    }

    /* Calculate missing counts */
    foreach i of local levels {
        capture confirm variable cat_not_top_row
        if _rc quietly gen cat_not_top_row = .  // Create indicator for categorical variables once
        qui recode N_`i' .=0 if cat_not_top_row !=1  // Use N=0 for categorical vars
        qui su N_`i'  // Get maximum sample size for this group
        local _max_n_`i' = r(max)
        qui gen m_`i' = `_max_n_`i'' - N_`i'  // Calculate missing as max - observed
        label var m_`i' "`i' m"  // Label missing count columns
        if `has_wtcompare' {
            capture confirm variable _cr_N_`i'
            if !_rc {
                qui recode _cr_N_`i' .=0 if cat_not_top_row != 1
                qui su _cr_N_`i'
                local _cr_max_n_`i' = r(max)
                qui gen _cr_m_`i' = `_cr_max_n_`i'' - _cr_N_`i'
            }
        }
    }

    /* Add missing data summary rows when missingsummary specified */
    if "`missingsummary'" != "" {
        local _nobs_before = _N
        * A Missing row's percentage is its count over the column N. Beside a
        * withheld N header (<# or >=#) it releases that N (4 (33) over a
        * hidden N pins N = 12), and with it every count the N was withheld
        * to protect, so such a column prints the count alone.
        foreach _lv of local levels {
            local _sc_nhidden_`_lv' 0
            local _cr_sc_nhidden_`_lv' 0
            if "`smallcells'" != "" {
                quietly count if _tt_rowkind == 1 & _scmask_`_lv' > 0 & !missing(_scmask_`_lv')
                if r(N) > 0 local _sc_nhidden_`_lv' 1
                if `has_wtcompare' {
                    capture confirm variable _cr_scmask_`_lv'
                    if !_rc {
                        quietly count if _tt_rowkind == 1 & _cr_scmask_`_lv' > 0 & !missing(_cr_scmask_`_lv')
                        if r(N) > 0 local _cr_sc_nhidden_`_lv' 1
                    }
                }
            }
        }
        * The Missing row follows the cell format of the level rows above it:
        * percent prints the percentage alone, percent_n prints % (n), and
        * slashN prints the count over its denominator, the group N. The
        * weighted columns of wtcompare are percent-only unless wtn or
        * percent_n restores the count; its crude columns follow the options.
        local _ms_pctonly = "`percent'" != "" | (`has_wt' & "`wtcompare'" != "" & !`_show_wtn')
        local _ms_cr_pctonly = "`percent'" != ""
        local _ms_pctfirst = "`percent_n'" != ""
        forvalues _obs = 1/`_nobs_before' {
            if _tt_rowkind[`_obs'] != 3 continue
            * Check if any group (weighted or crude) has missing values for this variable
            local _any_miss 0
            foreach _lv of local levels {
                local _mval = m_`_lv'[`_obs']
                if !missing(`_mval') & `_mval' > 0 local _any_miss 1
                if `has_wtcompare' {
                    capture confirm variable _cr_m_`_lv'
                    if !_rc {
                        local _crmval = _cr_m_`_lv'[`_obs']
                        if !missing(`_crmval') & `_crmval' > 0 local _any_miss 1
                    }
                }
            }
            if `_any_miss' {
                local _new = _N + 1
                qui set obs `_new'
                qui replace factor = "   Missing" in `_new'
                qui replace factor_sep = factor_sep[`_obs'] in `_new'
                * A sub-row of its variable, like a category level: r(table)
                * carries one row per variable, never these.
                qui replace cat_not_top_row = 1 in `_new'
                qui replace _tt_rowkind = 4 in `_new'
                capture confirm variable sort1
                if !_rc quietly replace sort1 = sort1[`_obs'] in `_new'
                capture confirm variable sort2
                * Extended missing sorts after both numbered category levels
                * and the plain missing sort key used by continuous rows.
                if !_rc quietly replace sort2 = .a in `_new'
                foreach _lv of local levels {
                    local _mval = m_`_lv'[`_obs']
                    if !missing(`_mval') & `_mval' > 0 {
                        local _sc_mcode 0
                        if "`smallcells'" != "" local _sc_mcode = _scmiss_`_lv'[`_obs']
                        if `_sc_mcode' > 0 {
                            _tabtools_smallcells_render, value(`_mval') mask(`_sc_mcode') ///
                                smallcells(`smallcells') format(`nformat')
                            local _mstr `"`r(display)'"'
                        }
                        else {
                            _desctab_misscell, count(`_mval') denom(`_max_n_`_lv'') ///
                                nformat(`nformat') percformat(`percformat') ///
                                percsign(`percsign') pctonly(`_ms_pctonly') ///
                                pctfirst(`_ms_pctfirst') slash(`="`slashN'" != ""') ///
                                nhidden(`_sc_nhidden_`_lv'')
                            local _mstr `"`r(text)'"'
                        }
                        qui replace `groupnum'`_lv' = "`_mstr'" in `_new'
                        if "`smallcells'" != "" qui replace _scmask_`_lv' = `_sc_mcode' in `_new'
                    }
                    else {
                        qui replace `groupnum'`_lv' = "0" in `_new'
                    }

                    if `has_wtcompare' {
                        local _crmval = _cr_m_`_lv'[`_obs']
                        local _cr_mcode 0
                        if "`smallcells'" != "" local _cr_mcode = _cr_scmiss_`_lv'[`_obs']
                        if !missing(`_crmval') & `_crmval' > 0 & `_cr_mcode' > 0 {
                            _tabtools_smallcells_render, value(`_crmval') mask(`_cr_mcode') ///
                                smallcells(`smallcells') format(`nformat')
                            qui replace _cr_`_lv' = `"`r(display)'"' in `_new'
                        }
                        else if !missing(`_crmval') & `_crmval' > 0 {
                            _desctab_misscell, count(`_crmval') denom(`_cr_max_n_`_lv'') ///
                                nformat(`nformat') percformat(`percformat') ///
                                percsign(`percsign') pctonly(`_ms_cr_pctonly') ///
                                pctfirst(`_ms_pctfirst') slash(`="`slashN'" != ""') ///
                                nhidden(`_cr_sc_nhidden_`_lv'')
                            local _mstr `"`r(text)'"'
                            qui replace _cr_`_lv' = "`_mstr'" in `_new'
                        }
                        else qui replace _cr_`_lv' = "0" in `_new'
                        if "`smallcells'" != "" qui replace _cr_scmask_`_lv' = `_cr_mcode' in `_new'
                    }
                }
            }
        }
        if `has_wtcompare' capture drop _cr_m_*
    }

    /* Apply variable labels */
    lab var factor "Factor "
    capture lab var level "Level"  // stata-dev-ignore: capture-rc — label text only; the column is absent without categorical variables or test/statistic, which is the designed case
    capture lab var test "Test"  // stata-dev-ignore: capture-rc — label text only; the test column is absent without test/statistic
    capture lab var statistic "Statistic"  // stata-dev-ignore: capture-rc — label text only; the statistic column is absent without statistic
    if `groupcount'==1 lab var `groupnum'1 "Total"  // Simplify single group label
    capture lab var _columna_`_total_code' "T _columna_"  // Label total column components  stata-dev-ignore: capture-rc — label text only; total-column components exist only with total()
    capture lab var _columnb_`_total_code' "T _columnb_"  // stata-dev-ignore: capture-rc — label text only; total-column components exist only with total()
    capture lab var N_`_total_code' "T N_"  // stata-dev-ignore: capture-rc — label text only; the total N column exists only with total()
    capture lab var m_`_total_code' "T m_"  // stata-dev-ignore: capture-rc — label text only; the total missing-count column exists only with total()

    tempvar _sc_anyderived
    if "`smallcells'" != "" {
        quietly gen byte `_sc_anyderived' = _sc_derived == 1
        if `has_wtcompare' quietly replace `_sc_anyderived' = 1 if _cr_sc_derived == 1
        capture confirm variable p
        if !_rc quietly replace p = .d if `_sc_anyderived'
        capture confirm variable smd_val
        if !_rc quietly replace smd_val = .d if `_sc_anyderived'
        capture confirm variable test
        if !_rc quietly replace test = "Suppressed" if `_sc_anyderived'
        capture confirm variable statistic
        if !_rc quietly replace statistic = "Suppressed" if `_sc_anyderived'
    }

    /* Format p-values (skipped when wt() or nopvalue specified) */
    if `groupcount'>1 & !`_suppress_p' {
        capture confirm variable p
        if _rc quietly gen p = .  // Create p-value variable if it doesn't exist

        // Format p-values according to their magnitude and specified decimal places
        qui gen pvalue=ustrregexra(string(p, "%`=`highpdp'+2'.`highpdp'f"), "-(?=[0.,]+\z)", "") if !missing(p)  // Standard format for high p-values
        qui replace pvalue=ustrregexra(string(p, "%`=`pdp'+2'.`pdp'f"), "-(?=[0.,]+\z)", "") if p<0.10  // More decimal places for low p-values

        // Preserve direction when rounding would otherwise understate p.
        local pmax = 1 - 10^(-`highpdp')
        qui replace pvalue=">" + ustrregexra(string(`pmax', "%`=`highpdp'+2'.`highpdp'f"), "-(?=[0.,]+\z)", "") ///
            if p>`pmax' & p<1 & !missing(p)

        // Handle very small p-values
        local pmin=10^-`pdp'  // Minimum p-value to show numerically
        qui replace pvalue="<" + ustrregexra(string(`pmin', "%`=`pdp'+2'.`pdp'f"), "-(?=[0.,]+\z)", "") if p<`pmin'  // Show as <0.001 etc.

        lab var pvalue "p-value"  // Label p-value column
        if "`smallcells'" != "" quietly replace pvalue = "Suppressed" if `_sc_anyderived'
    }

    /* Format SMD column if present */
    if `has_smd' {
        capture confirm variable smd_val
        if !_rc {
            qui gen smd_str = ustrregexra(string(abs(smd_val), "%5.3f"), "-(?=[0.,]+\z)", "") if !missing(smd_val)
            if "`smallcells'" != "" quietly replace smd_str = "Suppressed" if `_sc_anyderived'
            mata: st_varlabel("smd_str", st_local("_smd_header"))
        }
    }

    /* Create a header row with variable labels */
    qui count
    local newN=r(N) + 1
    qui set obs `newN'  // Add new row for headers
    qui desc, varlist
    foreach var of varlist `r(varlist)' {
        // Add variable label as header for each column
        if "`var'" != "level" {
            capture confirm string variable `var'
            if !_rc {
                local _hdr_lab : variable label `var'
                qui replace `var' = `"`macval(_hdr_lab)'"' in `newN'
            }
        }
    }
    qui replace sort1=0 in `newN'  // Set sort order to ensure header is first

    /* Sort rows and drop unneeded variables */
    sort sort*  // Sort by primary and secondary sort variables

    drop sort*  // Remove sort variables
    * Preserve raw numeric p-values for boldp/highlight formatting. Use tempvars
    * so a user column literally named _p_raw/_smd_raw can never be clobbered.
    tempvar p_raw smd_raw
    capture confirm variable p
    if !_rc qui gen double `p_raw' = p
    capture drop p  // Drop raw p-value variable
    * Preserve raw SMD values for conditional formatting (O2)
    capture confirm variable smd_val
    * cond() keeps the extended missing: abs(.d) is ., and r(table) must
    * carry .d for an SMD withheld by smallcells(), as the help documents.
    if !_rc qui gen double `smd_raw' = cond(missing(smd_val), smd_val, abs(smd_val))
    capture drop smd_val  // Drop raw SMD values

    /* Left-justify strings except p-value */
    qui desc, varlist
    foreach var in `r(varlist)' {
        format `var' %-`=substr("`: format `var''", 2, .)'  // Set left alignment
    }
    capture format %`=`pdp'+3's _columna_*  // Format column components  stata-dev-ignore: capture-rc — layout only; _columna_* exists only when a table row produced components

    /* Reorganize columns for display */
    order N_*, seq  // Group N columns together
    order `groupnum'*, seq  // Group data columns together
    order factor `groupnum'* N_* m_*  // Set main column order
    capture order factor `groupnum'* pvalue  // Add p-value if exists  stata-dev-ignore: capture-rc — layout only; pvalue is absent under nopvalue or wt()
    capture order test, before(pvalue)  // Add test column if exists  stata-dev-ignore: capture-rc — layout only; test or its pvalue anchor is absent by design
    capture order statistic, before(pvalue)  // Add statistic column if exists  stata-dev-ignore: capture-rc — layout only; statistic or its pvalue anchor is absent by design
    * Add SMD column after pvalue
    capture order smd_str, after(pvalue)  // stata-dev-ignore: capture-rc — layout only; smd_str or its pvalue anchor is absent without smd or with nopvalue
    capture order level, after(factor)  // Add level column for categorical variables  stata-dev-ignore: capture-rc — layout only; level exists only with categorical variables

    /* Rename placeholder group variable or add group prefix */
    if `groupcount'==1 rename `groupnum'1 Total  // Simplify single group name
    else {
        * Rename each group column to <by>_<level> (<by>_T for the total)
        * directly. The former two wildcard steps (`groupnum'* -> `by'*, then
        * `by'* -> `by'_*) also renamed every internal column sharing the
        * by() prefix (by(f) hit factor_sep, by(p) turned pvalue into
        * p_value), and their intermediate <by><level> name could pass 32
        * characters.
        local _gn_len = strlen("`groupnum'")
        local _grp_cols ""
        foreach _gcol of varlist `groupnum'* {
            local _gsfx = substr("`_gcol'", `_gn_len' + 1, .)
            if "`_gsfx'" == "`_total_code'" local _gsfx "T"
            rename `_gcol' `by'_`_gsfx'
            local _grp_cols "`_grp_cols' `by'_`_gsfx'"
        }
    }
    capture rename *_`_total_code' *_T  // Rename total columns to _T  stata-dev-ignore: capture-rc — wildcard matches nothing without total(); with total() every match renames to a reserved _T suffix
    capture rename _*_`_total_code' _*_T  // Rename total column components  stata-dev-ignore: capture-rc — wildcard matches nothing without total(); with total() every match renames to a reserved _T suffix

    /* wtcompare: rename crude columns and reorder for side-by-side display */
    if `has_wtcompare' {
        * Build list of column suffixes (group levels, already renamed for total)
        * levels may include the total sentinel which was renamed to T
        local _wtc_suffixes ""
        foreach lv of local levels {
            if "`lv'" == "`_total_code'" {
                local _wtc_suffixes "`_wtc_suffixes' T"
            }
            else {
                local _wtc_suffixes `"`_wtc_suffixes' `lv'"'
            }
        }

        * Rename weighted columns: by_X -> Wt_X
        * Rename crude columns: _cr_X -> Cr_X
        foreach sfx of local _wtc_suffixes {
            * Get label for this column
            if "`sfx'" == "T" {
                local _wtc_lab "Total"
            }
            else if `_has_userlab' {
                local _wtc_lab : label `vallab' `sfx'
            }
            else {
                local _wtc_lab `"`by' = `sfx'"'
            }

            * Rename weighted group column and set label
            capture confirm variable `by'_`sfx'
            if !_rc & "`by'" != "Wt" rename `by'_`sfx' Wt_`sfx'
            capture confirm variable Wt_`sfx'
            if !_rc mata: st_varlabel("Wt_`sfx'", "Weighted " + st_local("_wtc_lab"))

            * Rename crude group column (already renamed _T by standard rename)
            capture confirm variable _cr_`sfx'
            if !_rc rename _cr_`sfx' Cr_`sfx'
            capture confirm variable Cr_`sfx'
            if !_rc mata: st_varlabel("Cr_`sfx'", "Crude " + st_local("_wtc_lab"))

            * Drop crude helper columns (not needed for display)
            capture drop _cr_columna_`sfx'
            capture drop _cr_columnb_`sfx'
            capture drop _cr_N_`sfx'
            * Also try original sentinel names (in case standard rename missed them)
            if "`sfx'" == "T" {
                capture drop _cr_columna_`_total_code'
                capture drop _cr_columnb_`_total_code'
                capture drop _cr_N_`_total_code'
            }
        }

        * Reorder: factor, Crude columns, Weighted columns, SMD
        local _wtc_ord "factor"
        capture unab _wtc_cr : Cr_*
        if !_rc local _wtc_ord "`_wtc_ord' `_wtc_cr'"
        capture unab _wtc_wt : Wt_*
        if !_rc local _wtc_ord "`_wtc_ord' `_wtc_wt'"
        order `_wtc_ord'
        capture confirm variable smd_str
        if !_rc order smd_str, last

        * Update header row values to match new labels
        foreach sfx of local _wtc_suffixes {
            capture confirm string variable Cr_`sfx'
            if !_rc {
                local _hdr_lab : variable label Cr_`sfx'
                qui replace Cr_`sfx' = `"`macval(_hdr_lab)'"' if _n == 1
            }
            capture confirm string variable Wt_`sfx'
            if !_rc {
                local _hdr_lab : variable label Wt_`sfx'
                qui replace Wt_`sfx' = `"`macval(_hdr_lab)'"' if _n == 1
            }
        }
    }

    /* Position total column if requested */
    if "`total'" == "before" {
        tokenize `levels'
        local first `1'
        if `has_wtcompare' {
            cap order Cr_T, before(Cr_`first')  // Move crude total before first crude group  stata-dev-ignore: capture-rc — layout only; the anchor column is absent when that group level has no crude column
            cap order Wt_T, before(Wt_`first')  // Move weighted total before first weighted group  stata-dev-ignore: capture-rc — layout only; the anchor column is absent when that group level has no weighted column
        }
        else {
            cap order `by'_T, before(`by'_`first')  // Move total before first group  stata-dev-ignore: capture-rc — layout only; the total column is absent when the by-prefix rename found no match
        }
        order N_T, before(N_`first')  // Reorder N columns
        order m_T, before(m_`first')  // Reorder missing columns
        order _columna_T _columnb_T, before(_columna_`first')  // Reorder column components
    }

    if "`total'" == "after" {
        tokenize `levels'
        local first `1'
        * The total sits right after the last group column, ahead of the
        * Test / Statistic / p-value columns. Anchoring it before(pvalue) put
        * it between Test or Statistic and the p-value.
        local _nlev : word count `levels'
        local _lastgrp : word `=`_nlev' - 1' of `levels'
        cap order `by'_T, after(`by'_`_lastgrp')  // stata-dev-ignore: capture-rc — layout only; under wtcompare the total is Wt_T and by_T is absent
        cap order N_T, before(m_`first')  // Reorder N columns  stata-dev-ignore: capture-rc — layout only; the anchor column may be absent
        cap order m_T, before(_columna_`first')  // Reorder missing columns  stata-dev-ignore: capture-rc — layout only; the anchor column may be absent
        cap order _columna_T _columnb_T, last  // Move column components to end  stata-dev-ignore: capture-rc — layout only; the component columns may be absent
    }

    /* Snapshot the public suppression map before internal mask variables are
       discarded. Counts refer to display cells, so a shared logical margin is
       counted once for each cell in which the user can see its marker. */
    tempname _sc_return
    local _sc_nprimary 0
    local _sc_nsecondary 0
    local _sc_nderived 0
    if "`smallcells'" != "" {
        local _sc_public_vars ""
        local _sc_mask_vars ""
        local _sc_suffixes ""
        foreach _lv of local levels {
            if "`_lv'" == "`_total_code'" local _sc_sfx "T"
            else local _sc_sfx "`_lv'"
            local _sc_suffixes "`_sc_suffixes' `_sc_sfx'"
        }

        if `has_wtcompare' {
            foreach _sc_sfx of local _sc_suffixes {
                capture confirm variable Cr_`_sc_sfx'
                if !_rc {
                    local _sc_public_vars "`_sc_public_vars' Cr_`_sc_sfx'"
                    local _sc_mask_vars "`_sc_mask_vars' _cr_scmask_`_sc_sfx'"
                }
                capture confirm variable Wt_`_sc_sfx'
                if !_rc {
                    local _sc_public_vars "`_sc_public_vars' Wt_`_sc_sfx'"
                    local _sc_mask_vars "`_sc_mask_vars' _scmask_`_sc_sfx'"
                }
            }
        }
        else if "`by'" == "" {
            local _sc_first : word 1 of `_sc_suffixes'
            local _sc_public_vars "Total"
            local _sc_mask_vars "_scmask_`_sc_first'"
        }
        else {
            foreach _sc_sfx of local _sc_suffixes {
                local _sc_public_vars "`_sc_public_vars' `by'_`_sc_sfx'"
                local _sc_mask_vars "`_sc_mask_vars' _scmask_`_sc_sfx'"
            }
        }

        local _sc_stat_vars ""
        foreach _sc_stat in pvalue test statistic smd_str {
            capture confirm variable `_sc_stat'
            if !_rc local _sc_stat_vars "`_sc_stat_vars' `_sc_stat'"
        }
        local _sc_all_vars "`_sc_public_vars' `_sc_stat_vars'"
        local _sc_ncols : word count `_sc_all_vars'
        matrix `_sc_return' = J(`=_N', `_sc_ncols', 0)

        local _sc_col 0
        local _sc_nmasks : word count `_sc_mask_vars'
        forvalues _sc_j = 1/`_sc_nmasks' {
            local ++_sc_col
            local _sc_mv : word `_sc_j' of `_sc_mask_vars'
            forvalues _sc_obs = 1/`=_N' {
                local _sc_code = `_sc_mv'[`_sc_obs']
                if missing(`_sc_code') local _sc_code 0
                matrix `_sc_return'[`_sc_obs', `_sc_col'] = `_sc_code'
                if `_sc_code' == 1 local ++_sc_nprimary
                else if `_sc_code' == 2 local ++_sc_nsecondary
                else if `_sc_code' == 3 local ++_sc_nderived
            }
        }
        foreach _sc_stat of local _sc_stat_vars {
            local ++_sc_col
            forvalues _sc_obs = 1/`=_N' {
                local _sc_code 0
                if `_sc_anyderived'[`_sc_obs'] == 1 local _sc_code 3
                matrix `_sc_return'[`_sc_obs', `_sc_col'] = `_sc_code'
                if `_sc_code' == 3 local ++_sc_nderived
            }
        }
        matrix colnames `_sc_return' = `_sc_all_vars'
    }

    /* Format N and missing counts */
    format `nformat' N_* m_*  // Apply count format to N and m columns
    * One r(table) row per analysed variable: the variable's own row, never
    * the header, N, ESS, category-level, or missing-summary sub-rows. Marked
    * here, while the row kinds are still known, and read back below.
    tempvar _rt_isvar
    qui gen byte `_rt_isvar' = (_tt_rowkind == 3)
    cap drop cat_not_top_row  // Remove helper variable
    qui replace factor = "" if _tt_rowkind == 1  // Clean up N row label
    qui replace factor = " " if factor == "Factor " & missing(_tt_rowkind)  // Clean up header
    cap drop _tt_rowkind
    cap drop _tt_lvlkey
    cap drop _cr_m_*

    /* Add percentages to header if requested */
    if "`headerperc'" != "" {
        qui {
            // Build list of visible sample-size columns after all renaming.
            local hperc_cols ""
            if `has_wtcompare' {
                foreach _pfx in Cr Wt {
                    foreach gl of local levels {
                        if "`gl'" == "`_total_code'" local _hgl "T"
                        else local _hgl "`gl'"
                        capture confirm variable `_pfx'_`_hgl'
                        if !_rc local hperc_cols "`hperc_cols' `_pfx'_`_hgl'"
                    }
                }
            }
            else if "`by'" == "" {
                capture confirm variable Total
                if !_rc local hperc_cols "Total"
            }
            else {
                foreach gl of local levels {
                    if "`gl'" == "`_total_code'" local _hgl "T"
                    else local _hgl "`gl'"
                    capture confirm variable `by'_`_hgl'
                    if !_rc local hperc_cols "`hperc_cols' `by'_`_hgl'"
                }
            }

            if "`hperc_cols'" == "" {
                noisily display as error "headerperc could not identify sample-size columns"
                exit 111
            }

            // Process each sample-size column and build numeric scratch columns.
            // Use a unique prefix (__hp_) for the scratch names so we never
            // collide with user-level group columns like by_12 produced by a
            // by-variable level == 12 — the prior `<col>2` suffix scheme could
            // alias real data columns.
            local hperc_scratch ""
            local hperc_cr_scratch ""
            local hperc_wt_scratch ""
            local hperc_main_scratch ""
            local _hpn = 0
            foreach _hcol of local hperc_cols {
                local ++_hpn
                tempvar _hp_var
                replace `_hcol' = subinstr(`_hcol', "N=", "", .) if inlist(_n, 2)
                gen double `_hp_var' = real(subinstr(`_hcol', ",", "", .)) if inlist(_n, 2)
                local hperc_scratch `"`hperc_scratch' `_hp_var'"'
                * Keyed by position in hperc_cols: a column name (e.g. a
                * long <by>_T) pushed hperc_scratch_for_<col> past the
                * 31-character macro-name limit, r(198).
                local hperc_scratch_for_`_hpn' `"`_hp_var'"'
                if `has_wtcompare' & substr("`_hcol'", 1, 3) == "Cr_" {
                    local hperc_cr_scratch `"`hperc_cr_scratch' `_hp_var'"'
                }
                else if `has_wtcompare' & substr("`_hcol'", 1, 3) == "Wt_" {
                    local hperc_wt_scratch `"`hperc_wt_scratch' `_hp_var'"'
                }
                else {
                    local hperc_main_scratch `"`hperc_main_scratch' `_hp_var'"'
                }
            }

            // Build denominator variables from total columns when present,
            // otherwise sum across the scratch columns we just built. The Cr_T
            // / Wt_T / by_T total columns were renamed to Cr_T / Wt_T / by_T
            // already; their scratch versions live under the __hp_ prefix.
            tempvar hperc_den hperc_crden hperc_wtden hperc_nmiss hperc_crnmiss hperc_wtnmiss
            if `has_wtcompare' {
                local _cr_tot_scratch ""
                local _wt_tot_scratch ""
                foreach _hcol of local hperc_cols {
                    local _hpk : list posof "`_hcol'" in hperc_cols
                    if "`_hcol'" == "Cr_T" local _cr_tot_scratch "`hperc_scratch_for_`_hpk''"
                    if "`_hcol'" == "Wt_T" local _wt_tot_scratch "`hperc_scratch_for_`_hpk''"
                }
                if "`_cr_tot_scratch'" != "" gen double `hperc_crden' = `_cr_tot_scratch' if inlist(_n, 2)
                else {
                    egen `hperc_crden' = rowtotal(`hperc_cr_scratch') if inlist(_n, 2)
                    egen `hperc_crnmiss' = rowmiss(`hperc_cr_scratch') if inlist(_n, 2)
                    replace `hperc_crden' = . if `hperc_crnmiss' > 0
                }

                if "`_wt_tot_scratch'" != "" gen double `hperc_wtden' = `_wt_tot_scratch' if inlist(_n, 2)
                else {
                    egen `hperc_wtden' = rowtotal(`hperc_wt_scratch') if inlist(_n, 2)
                    egen `hperc_wtnmiss' = rowmiss(`hperc_wt_scratch') if inlist(_n, 2)
                    replace `hperc_wtden' = . if `hperc_wtnmiss' > 0
                }
            }
            else if "`by'" == "" {
                local _hpk : list posof "Total" in hperc_cols
                local _tot_scratch `"`hperc_scratch_for_`_hpk''"'
                if "`_tot_scratch'" != "" gen double `hperc_den' = `_tot_scratch' if inlist(_n, 2)
                else {
                    egen `hperc_den' = rowtotal(`hperc_main_scratch') if inlist(_n, 2)
                    egen `hperc_nmiss' = rowmiss(`hperc_main_scratch') if inlist(_n, 2)
                    replace `hperc_den' = . if `hperc_nmiss' > 0
                }
            }
            else {
                local _by_t "`by'_T"
                local _hpk : list posof "`_by_t'" in hperc_cols
                local _tot_scratch `"`hperc_scratch_for_`_hpk''"'
                if "`_tot_scratch'" != "" gen double `hperc_den' = `_tot_scratch' if inlist(_n, 2)
                else {
                    egen `hperc_den' = rowtotal(`hperc_main_scratch') if inlist(_n, 2)
                    egen `hperc_nmiss' = rowmiss(`hperc_main_scratch') if inlist(_n, 2)
                    replace `hperc_den' = . if `hperc_nmiss' > 0
                }
            }

            // Add percentage of total to each sample-size label.
            foreach _hcol of local hperc_cols {
                local _hden `"`hperc_den'"'
                if `has_wtcompare' & substr("`_hcol'", 1, 3) == "Cr_" local _hden "`hperc_crden'"
                if `has_wtcompare' & substr("`_hcol'", 1, 3) == "Wt_" local _hden "`hperc_wtden'"
                local _hpk : list posof "`_hcol'" in hperc_cols
                local _hp_var `"`hperc_scratch_for_`_hpk''"'
                * The unrounded share goes to _tabtools_fmt_pct, the rule
                * every body percentage uses, so one share never prints two
                * ways in one table. A pre-rounding round(, 0.001) step
                * rounded binary ties up (1/80 printed 1.3 here, 1.2 in the
                * body).
                tempvar _hp_pct _hp_txt
                gen double `_hp_pct' = 100 * `_hp_var' / `_hden' ///
                    if inlist(_n, 2) & `_hden' > 0 & !missing(`_hp_var')
                _tabtools_fmt_pct `_hp_pct', format(%9.1f) generate(`_hp_txt')
                * stata-dev-ignore: unchecked-commit — appends a percentage to an existing header cell; a zero denominator or missing numerator correctly matches no row and leaves the header unchanged
                replace `_hcol' = `_hcol' + " " + "(" + `_hp_txt' + ///
                    "`percsign'" + ")" if !missing(`_hp_pct')
                drop `_hp_pct' `_hp_txt'
            }

            foreach _htmp of local hperc_scratch {
                capture drop `_htmp'
            }
            capture drop `hperc_den'
            capture drop `hperc_crden'
            capture drop `hperc_wtden'
            capture drop `hperc_nmiss'
            capture drop `hperc_crnmiss'
            capture drop `hperc_wtnmiss'

        }
    }

    /* Create header description with proper Oxford comma usage */
    qui {
        /* Build header parts */
        local header_parts = ""
        local part_count = 0

        /* Add categorical description */
        if `_resolved_has_cat' {
            if "`percent'" == "percent" {
                if "`catrowperc'" != "" local header_parts = "Row %"
                else local header_parts = "Column %"
            }
            else if "`catrowperc'" != "" {
                if "`percent_n'" == "percent_n" {
                    local header_parts = "Row % (No.)"
                }
                else {
                    local header_parts = "No. (Row %)"
                }
            }
            else {
                if "`percent_n'" == "percent_n" {
                    local header_parts = "Column % (No.)"
                }
                else {
                    local header_parts = "No. (Column %)"
                }
            }
            local part_count = 1
        }

        /* Add binary description if different from categorical */
        local _hd_n = `part_count'
        if `part_count' > 0 local _hd_1 `"`header_parts'"'
        if `_resolved_has_bin' & (!`_resolved_has_cat' | "`catrowperc'" != "") {
            local ++_hd_n
            if "`percent'" == "percent" {
                local _hd_`_hd_n' "Column %"
            }
            else if "`percent_n'" == "percent_n" {
                local _hd_`_hd_n' "Column % (No.)"
            }
            else {
                local _hd_`_hd_n' "No. (Column %)"
            }
        }

        /* Describe the mean/SD cell using the ACTIVE sdleft()/sdright()
           notation. The header used to be hardcoded "Mean (SD)" while the
           default notation renders 58.3+/-13.4, so the column caption
           contradicted every cell beneath it. Defaults give "Mean+/-SD";
           sdleft(" (") sdright(")") gives "Mean (SD)". The geometric-mean and
           median captions likewise follow gsdleft()/gsdright() and
           iqrmiddle(). */
        local meansd_label `"Mean`macval(sdleft_clean)'SD`macval(sdright_clean)'"'

        if `_resolved_has_contn' {
            local ++_hd_n
            local _hd_`_hd_n' `"`macval(meansd_label)'"'
        }
        if `_resolved_has_contln' {
            local ++_hd_n
            local _hd_`_hd_n' `"Geometric mean`macval(gsdleft_clean)'GSD`macval(gsdright_clean)'"'
        }
        if `_resolved_has_conts' {
            local ++_hd_n
            local _hd_`_hd_n' `"Median (Q1`macval(iqrmiddle_clean)'Q3)"'
        }

        /* Each row shows exactly one of these summaries, so the parts are
           alternatives joined one way: "A", "A or B", "A, B, or C". */
        local header_parts ""
        forvalues _hd_i = 1/`_hd_n' {
            if `_hd_i' == 1 local header_parts `"`_hd_1'"'
            else if `_hd_i' == `_hd_n' & `_hd_n' == 2 {
                local header_parts `"`header_parts' or `_hd_`_hd_i''"'
            }
            else if `_hd_i' == `_hd_n' {
                local header_parts `"`header_parts', or `_hd_`_hd_i''"'
            }
            else local header_parts `"`header_parts', `_hd_`_hd_i''"'
        }

        /* Apply header description */
        replace factor = `"`header_parts'"' if _n == 2
    }
    local _descriptor_row_text `"`header_parts'"'

    /* cellreplace("rowlabel" column "text" [\ ...]) (O5): overwrite a body
       cell that is structurally not reportable. The row is the one row whose
       label (leading spaces ignored) is rowlabel; the column is a position
       among the columns after the label column, or the column's header text.
       Anything that does not name exactly one cell is an error. Applied here,
       before the console listing, so every sink and frame()/clear see it. */
    local _cr_n 0
    if strtrim(`"`macval(cellreplace)'"') != "" {
        qui ds factor factor_sep _* N_* m_*, not
        local _cr_cols `r(varlist)'
        local _cr_ncols : word count `_cr_cols'
        local _cr_spec : copy local cellreplace
        while strtrim(`"`macval(_cr_spec)'"') != "" {
            local _cr_spec = strtrim(`"`macval(_cr_spec)'"')
            gettoken _cr_row _cr_spec : _cr_spec, quotes parse(" \")
            gettoken _cr_col _cr_spec : _cr_spec, quotes parse(" \")
            gettoken _cr_txt _cr_spec : _cr_spec, quotes parse(" \")
            if inlist(`"`macval(_cr_row)'"', "\", "") | inlist(`"`macval(_cr_col)'"', "\", "") | ///
                inlist(`"`macval(_cr_txt)'"', "\", "") {
                display as error `"cellreplace(): each entry is "rowlabel" column "text"; separate entries with \"'
                exit 198
            }
            * A quoted column is header text even when it looks like a
            * number (a group labelled 2004); an unquoted integer is a
            * position.
            local _cr_colq = inlist(substr(`"`macval(_cr_col)'"', 1, 1), char(34), char(96))
            mata: st_local("_cr_row", _tt_strip_outer_quotes(st_local("_cr_row")))
            mata: st_local("_cr_col", _tt_strip_outer_quotes(st_local("_cr_col")))
            mata: st_local("_cr_txt", _tt_strip_outer_quotes(st_local("_cr_txt")))
            if strtrim(`"`macval(_cr_row)'"') == "" | strtrim(`"`macval(_cr_col)'"') == "" {
                display as error "cellreplace(): a row label or column is empty"
                exit 198
            }
            local _cr_spec = strtrim(`"`macval(_cr_spec)'"')
            if `"`macval(_cr_spec)'"' != "" {
                if substr(`"`macval(_cr_spec)'"', 1, 1) != "\" {
                    display as error `"cellreplace(): separate entries with \"'
                    exit 198
                }
                local _cr_spec = substr(`"`macval(_cr_spec)'"', 2, .)
                if strtrim(`"`macval(_cr_spec)'"') == "" {
                    display as error "cellreplace(): trailing \ with no entry after it"
                    exit 198
                }
            }
            * column: a position 1..K after the label column, or header text
            local _cr_var ""
            capture confirm integer number `_cr_col'
            if !_rc & !`_cr_colq' {
                if `_cr_col' < 1 | `_cr_col' > `_cr_ncols' {
                    display as error `"cellreplace(): column `_cr_col' is outside the table (columns 1 to `_cr_ncols' after the label column)"'
                    exit 125
                }
                local _cr_var : word `_cr_col' of `_cr_cols'
            }
            else {
                local _cr_hits 0
                foreach _v of local _cr_cols {
                    local _cr_lab : variable label `_v'
                    mata: st_local("_cr_m", strofreal( ///
                        strtrim(st_local("_cr_lab")) == strtrim(st_local("_cr_col")) | ///
                        strtrim(st_sdata(1, "`_v'")) == strtrim(st_local("_cr_col"))))
                    if `_cr_m' {
                        local ++_cr_hits
                        local _cr_var `_v'
                    }
                }
                if `_cr_hits' != 1 {
                    display as error `"cellreplace(): column "`macval(_cr_col)'" matches `_cr_hits' columns; give its header text exactly or its position"'
                    exit 198
                }
            }
            tempvar _cr_hit
            mata: st_store(., st_addvar("byte", "`_cr_hit'"), ///
                (strtrim(st_sdata(., "factor")) :== strtrim(st_local("_cr_row"))) :* ///
                ((1::st_nobs()) :> 1))
            quietly count if `_cr_hit'
            if r(N) != 1 {
                display as error `"cellreplace(): row label "`macval(_cr_row)'" matches `r(N)' rows; it must name exactly one row"'
                exit 198
            }
            quietly replace `_cr_var' = `"`macval(_cr_txt)'"' if `_cr_hit'
            drop `_cr_hit'
            local ++_cr_n
        }
    }

    /* Display the table */
    qui ds factor_sep _* N_* m_*, not
    list `r(varlist)', sepby(factor_sep) noobs noheader table  // Show table with separators between variables
    * An SMCL paragraph wraps the note at word boundaries, not mid-word.
    if "`smallcells'" != "" display as text `"{p 0 0 2}`_sc_note'{p_end}"'
    drop factor_sep  // Clean up

    /* Generate data description string */
    qui {
        // Check which variable types are present
        local ybin `_resolved_has_bin'  // Binary variables
        local ycat `_resolved_has_cat'  // Categorical variables
        if "`ycat'" == "1" | "`ybin'" == "1" local ycatbin "1"  // Flag if any categorical/binary

        local ycontn `_resolved_has_contn'  // Normal continuous
        local ycontln `_resolved_has_contln'  // Log-normal continuous
        local yconts `_resolved_has_conts'  // Skewed continuous

        /* Build description for continuous variables: each continuous row
           shows one of these, joined like the header ("A, B, or C"), and
           the median uses the active iqrmiddle() separator. */
        local _dc_n 0
        if "`ycontn'" == "1" {
            local ++_dc_n
            local _dc_`_dc_n' `"`meanSD'"'
        }
        if "`ycontln'" == "1" {
            local ++_dc_n
            local _dc_`_dc_n' `"`gmeanSD'"'
        }
        if "`yconts'" == "1" {
            local ++_dc_n
            local _dc_`_dc_n' `"median (Q1`iqrmiddle_clean'Q3)"'
        }
        local ycont ""
        forvalues _dc_i = 1/`_dc_n' {
            if `_dc_i' == 1 local ycont `"`_dc_1'"'
            else if `_dc_i' == `_dc_n' & `_dc_n' == 2 local ycont `"`ycont' or `_dc_`_dc_i''"'
            else if `_dc_i' == `_dc_n' local ycont `"`ycont', or `_dc_`_dc_i''"'
            else local ycont `"`ycont', `_dc_`_dc_i''"'
        }

        /* Build complete description with both continuous and categorical */
        if "`ycont'" != "" & "`ycatbin'" !="" {
            local ymix "`ycont' for continuous measures, and `percfootnote' for categorical measures"
        }
        else if "`ycont'" != "" & "`ycatbin'" =="" {
            local ymix `"`ycont'"'
        }
        else if "`ycont'" == "" & "`ycatbin'" !="" {
            local ymix `"`percfootnote'"'
        }

        /* Add separate note for binary measures with row percentages */
        if "`catrowperc'" != "" & "`ycat'" == "1" & "`ybin'" == "1" {
            local ymix "`ymix' and `percfootnote2' for binary measures"
        }

        if `has_wtcompare' {
            local Dapa "Crude and weighted data are presented as `ymix'. P-values suppressed. SMD reflects weighted comparison."
        }
        else if `has_wt' {
            local Dapa "Weighted data are presented as `ymix'. P-values suppressed."
            if `has_smd' local Dapa "`Dapa' SMD reflects weighted comparison."
        }
        else if "`nopvalue'" == "nopvalue" {
            local Dapa "Data are presented as `ymix'. P-values suppressed."
        }
        else {
            local Dapa "Data are presented as `ymix'."
        }
        if `"`varlabplus'"' == "" {
            display "`Dapa'"
        }
        local _own_r_posted = 1
        return local Dapa "`Dapa'"
        display " "

        /* Build extended methods paragraph (C5) */
        if "`by'" != "" & !`_suppress_p' {

            * Build test list
            local _test_list ""
            if `_used_ttest' local _test_list "independent t-test"
            if `_used_anova' {
                if "`_test_list'" != "" local _test_list "`_test_list', "
                local _test_list "`_test_list'one-way ANOVA"
            }
            if `_used_wilcoxon' {
                if "`_test_list'" != "" local _test_list "`_test_list', "
                local _test_list "`_test_list'Wilcoxon rank-sum test (normal approximation)"
            }
            if `_used_kw' {
                if "`_test_list'" != "" local _test_list "`_test_list', "
                local _test_list "`_test_list'Kruskal-Wallis test"
            }
            if `_used_chi2' {
                if "`_test_list'" != "" local _test_list "`_test_list', "
                local _test_list "`_test_list'Pearson's chi-squared test"
            }
            if `_used_fisher' {
                if "`_test_list'" != "" local _test_list "`_test_list', "
                local _test_list "`_test_list'Fisher's exact test"
            }

            local _methods `"Baseline characteristics were compared between groups defined by `macval(_bylab)'."'
            local _methods `"`macval(_methods)' `Dapa'"'
            if "`_test_list'" != "" {
                local _methods `"`macval(_methods)' P-values were calculated using `_test_list'."'
            }
            local _methods `"`macval(_methods)' A two-sided p-value < 0.05 was considered statistically significant."'
            local _methods `"`macval(_methods)' Analysis performed in Stata `c(stata_version)' (StataCorp, College Station, TX)."'

            return local methods `"`macval(_methods)'"'
        }
    }

    /* Add extra space for alignment if requested */
    if `"`extraspace'"' != "" {
        // Add extra space before p-values for alignment. pvalue is absent
        // under nopvalue or wt(); when present, a failed replace must error.
        capture confirm variable pvalue, exact
        if !_rc {
            qui replace pvalue = " " + pvalue if substr(pvalue,1,1) != "<"
        }
    }

    /* Format N and missing count columns as strings */
    qui ds N_* m_*
    foreach v of varlist `r(varlist)' {
        // Convert numeric counts to formatted strings
        qui gen z`v' = ustrregexra(string(`v', "`nformat'"), "-(?=[0.,]+\z)", "") if !missing(`v'), after(`v')
        qui drop `v'
        qui rename z`v' `v'
    }

    qui drop N_* m_* _columna_* _columnb_*  // Remove unused columns

**# Build r(table) return matrix
    * Build numeric matrix from p-values and SMD values for programmatic access
    tempname _rtable
    local _rt_nrows 0
    local _rt_rnames ""
    local _rt_ncols 0
    capture confirm variable `p_raw'
    local _has_praw = !_rc
    capture confirm variable `smd_raw'
    local _has_smdraw = !_rc
    if `_has_praw' | `_has_smdraw' {
        qui count if `_rt_isvar' == 1
        local _rt_nrows = r(N)
        if `_rt_nrows' > 0 {
            local _rt_ncols = `_has_praw' + `_has_smdraw'
            matrix `_rtable' = J(`_rt_nrows', `_rt_ncols', .)
            tempname _rt_probe
            matrix `_rt_probe' = J(1, 1, 0)
            local _rt_r = 0
            forvalues _obs = 1/`=_N' {
                if `_rt_isvar'[`_obs'] != 1 continue
                local _rt_r = `_rt_r' + 1
                local _rt_c = 0
                if `_has_praw' {
                    local _rt_c = `_rt_c' + 1
                    local _pval = `p_raw'[`_obs']
                    if `_pval' < . | `_pval' == .d ///
                        matrix `_rtable'[`_rt_r', `_rt_c'] = `_pval'
                }
                if `_has_smdraw' {
                    local _rt_c = `_rt_c' + 1
                    local _sval = `smd_raw'[`_obs']
                    if `_sval' < . | `_sval' == .d ///
                        matrix `_rtable'[`_rt_r', `_rt_c'] = `_sval'
                }
                * Row name from the label, built from the cell itself so a
                * quote never enters a macro: . and space become _, commas go,
                * and quotes, backticks, $ and \ (macro-active) become _.
                local _rname = usubstr(ustrregexra(subinstr(subinstr(subinstr( ///
                    strtrim(factor[`_obs']), ".", "_", .), " ", "_", .), ",", "", .), ///
                    "[" + char(34) + char(39) + char(96) + char(36) + char(92) + char(92) + ":]", "_"), 1, 32)
                * Keep it only if matrix rownames stores it verbatim; else use
                * strtoname(), else a positional name.
                local _rt_ok 0
                if `"`_rname'"' != "" {
                    capture matrix rownames `_rt_probe' = `_rname'
                    if !_rc {
                        local _rt_back : rownames `_rt_probe'
                        if `"`_rt_back'"' == `"`_rname'"' local _rt_ok 1
                    }
                }
                if !`_rt_ok' {
                    local _rname = strtoname(`"`_rname'"')
                    capture matrix rownames `_rt_probe' = `_rname'
                    if !_rc {
                        local _rt_back : rownames `_rt_probe'
                        if `"`_rt_back'"' == `"`_rname'"' local _rt_ok 1
                    }
                }
                if !`_rt_ok' local _rname "row`_rt_r'"
                * Dedupe: a repeated label gets _2, _3, ... within 32 chars.
                local _rt_base `"`_rname'"'
                local _rt_k 1
                while `: list posof `"`_rname'"' in _rt_rnames' > 0 {
                    local ++_rt_k
                    local _rname = usubstr(`"`_rt_base'"', 1, 32 - ustrlen("_`_rt_k'")) + "_`_rt_k'"
                }
                local _rt_rnames `"`_rt_rnames' `_rname'"'
            }
            local _rt_cnames ""
            if `_has_praw' local _rt_cnames "p_value"
            if `_has_smdraw' local _rt_cnames "`_rt_cnames' smd"
            matrix rownames `_rtable' = `_rt_rnames'
            matrix colnames `_rtable' = `_rt_cnames'
        }
    }
    capture drop `_rt_isvar'

**# Export to Excel if Requested
    local _processed_varlist = strtrim("`_processed_varlist'")
    local _own_r_posted = 1
    return local varlist "`_processed_varlist'"
    if `has_smd' {
        return local smdtype "`smdtype'"
        if `"`macval(_smd_note)'"' != "" return local smdnote `"`macval(_smd_note)'"'
    }
    if `_cr_n' > 0 return scalar n_cellreplace = `_cr_n'
    if `_rt_nrows' > 0 {
        return matrix table = `_rtable'
    }

    if "`smallcells'" != "" {
        capture drop _scmask_* _scmiss_* _sc_derived
        capture drop _cr_scmask_* _cr_scmiss_* _cr_sc_derived
        capture drop `_sc_anyderived'
        char _dta[tabtools_smallcells] "`smallcells'"
        char _dta[tabtools_suppression_codes] "0 visible; 1 primary; 2 complementary; 3 derived"
        if `_sc_primary' char _dta[tabtools_suppression_scope] "printed counts only (primary); single invocation; all sinks"
        else char _dta[tabtools_suppression_scope] "exact disclosure; single invocation; all sinks"
        return scalar smallcells = `smallcells'
        return local smallcells_mode = cond(`_sc_primary', "primary", "full")
        return scalar N_primary_suppressed = `_sc_nprimary'
        return scalar N_secondary_suppressed = `_sc_nsecondary'
        return scalar N_derived_suppressed = `_sc_nderived'
        return matrix suppression = `_sc_return'
    }

    local _xlsx_ok 0
    if `"`macval(excel)'"' != "" {
        * The Excel branch reshapes the table in place: it prepends a title row
        * and a title column and drops internal columns. csv(), markdown(), and
        * frame() run AFTER this branch, so without a snapshot the same call
        * produced a different CSV/Markdown table merely because xlsx() was
        * also requested. Snapshot the sink-neutral table here and reload it
        * once the workbook is written.
        tempfile _t1_sink_snapshot
        quietly save `"`_t1_sink_snapshot'"', replace
        quietly {
            /* Add ID for sorting and prepare for export */
            gen id = _n  // Row identifier
            count
            local count `=`r(N)'+1'
            set obs `count'  // Add a row for title
            replace id = 0 if id == .  // Set ID for title row
            sort id  // Sort with title first
            drop id  // Remove ID variable

            /* Add title row */
            gen title = ""  // Title column
            order title  // Make title the first column
            replace title = `"`macval(title)'"' if _n == 1  // Set title text

            /* Add p-value header */
            capture confirm string variable pvalue
            if !_rc {
                replace pvalue = "p-value" if _n == 2  // Label p-value column
                replace pvalue = "" if _n == 3  // Clear row 3
            }

			/* The header descriptor is built ONCE, before any sink runs (see
			   _descriptor_row_text above), and is reused verbatim here. The Excel
			   path used to REBUILD it with a different join (", " instead of
			   " or "), a hardcoded "Mean (SD)" that ignored sdleft()/sdright(),
			   and a binary branch that never incremented part_count -- so a
			   binary+continuous table wrote "No. (Column %)Mean (SD)" into row 2
			   while row 3 still carried the real descriptor. Both survived into
			   the workbook; only the B2:B3 merge hid the contradiction.
			   Inserting the title row moved the descriptor from row 2 to row 3,
			   so move it back to row 2 (the merge anchor) and clear row 3. */
			replace factor = `"`_descriptor_row_text'"' if _n == 2
			replace factor = "" if _n == 3

	            /* Export to Excel — exclude internal columns */
	            local _had_p_raw = 0
	            capture confirm variable `p_raw'
	            if !_rc {
	                local _had_p_raw = 1
	                mata: `_p_raw_mata' = st_data(., "`p_raw'")
	                drop `p_raw'
	            }
	            local _had_smd_raw = 0
	            capture confirm variable `smd_raw'
	            if !_rc {
	                local _had_smd_raw = 1
	                mata: `_smd_raw_mata' = st_data(., "`smd_raw'")
	                drop `smd_raw'
	            }
            * Safety: drop any surviving internal variables before export
            * (catrowperc + slashN can leave N_* or _uwn* columns)
	            capture drop N_*
	            capture drop _columna_*
	            capture drop _columnb_*
	            capture drop m_*
	            capture drop _uwn*
		            capture noisily _tabtools_xlsx_write using `"`macval(excel)'"', sheet(`"`macval(sheet)'"') book(`_xlsx_book')
		            local _xlsx_write_rc = _rc
		            if `_had_p_raw' {
		                gen double `p_raw' = .
		                mata: st_store(., "`p_raw'", `_p_raw_mata')
		                mata: mata drop `_p_raw_mata'
		            }
		            if `_had_smd_raw' {
		                gen double `smd_raw' = .
		                mata: st_store(., "`smd_raw'", `_smd_raw_mata')
		                mata: mata drop `_smd_raw_mata'
		            }
		            if `_xlsx_write_rc' {
			                local saved_rc = `_xlsx_write_rc'
			                capture mata: `_xlsx_book'.close_book()
			                local _xlsx_close_cleanup_rc = _rc
			                capture mata: mata drop `_xlsx_book'
			                local _xlsx_drop_cleanup_rc = _rc
			                noisily display as error "Failed to export to `excel'"
	                restore
	                exit `saved_rc'
	            }

**# Calculate column widths based on content length

			/* Calculate column widths based on content */
			gen factor_length = length(factor)
			egen max_factor_length = max(factor_length) if !inrange(_n,2,3)
			egen max_factor2_length = max(factor_length) if inrange(_n,2,3)
			sum max_factor_length, d
			local factorwidth = `=ceil(`r(max)'*0.85)+2'  // Factor column width based on content
			sum max_factor2_length, d
			local factor2width = `=ceil(`r(max)'*0.85)+2'  // Factor column width based on content
			if `factor2width' > `=`factorwidth'*2' local factorwidth = `=`factorwidth'+((`factor2width'-`factorwidth')/2.5)'

			/* Ensure reasonable min/max bounds */
			if `factorwidth' < 15 local factorwidth = 15  // Minimum width
			if `factorwidth' > 60 local factorwidth = 60  // Maximum width

			/* Calculate data column widths */
			if `groupcount' == 1 {
				local _data_cols "Total"
			}
			else {
				local _data_cols ""
				if `has_wtcompare' {
					foreach var of varlist Cr_* Wt_* {
						local _data_cols `"`_data_cols' `var'"'
					}
				}
				else {
					* The group columns only, in display order: `by'_* also
					* matched an internal column sharing the prefix (smd_str
					* under by(smd)).
					foreach var of varlist * {
						if `: list var in _grp_cols' local _data_cols `"`_data_cols' `var'"'
					}
				}
			}
			* One width per data column, computed from that column's own cells
			* by the shared _tabtools_colwidth helper. A single max shared by
			* every column let one verbose group label (row 2) or one long
			* statistic push every other column out to the same width. Row 2
			* carries the group label and is text-wrapped by the header block
			* below, so it does not set the width; it contributes a damped floor
			* that keeps a long label to roughly two wrapped lines, and its
			* wrapped line count feeds the header row height.
			local _dw_ix = 0
			local _dw_hdr_lines = 1
			foreach var of local _data_cols {
				local ++_dw_ix
				local _dw_this = 12
				capture confirm variable `var'
				if !_rc {
					_tabtools_colwidth `var', firstrow(3) minwidth(12) maxwidth(30) ///
						headerrow(2) headerfloor(22)
					local _dw_this = r(width)
					if r(hlines) > `_dw_hdr_lines' local _dw_hdr_lines = r(hlines)
				}
				local _dw_`_dw_ix' = `_dw_this'
			}

			* Clean up the factor-width helper variables. Two drop calls, not
			* one: drop is all-or-nothing across its varlist, and no *_max
			* variable exists any more, so a combined "drop *_length *_max"
			* would fail as a whole and leave factor_length /
			* max_factor_length / max_factor2_length in the exported workbook.
			cap drop *_length
			cap drop *_max

            /*****************************************************************
            * Build Excel column position references
            *****************************************************************/
			qui desc
			local num_cols = `r(k)'  // Number of columns
			* Exclude internal columns from column count (not exported to Excel)
			capture confirm variable `p_raw'
			if !_rc local num_cols = `num_cols' - 1
			capture confirm variable `smd_raw'
			if !_rc local num_cols = `num_cols' - 1
			qui count
			local num_rows = `r(N)'  // Number of rows

            /* Find column position of level and data */
            local level_pos = 0
            local i = 1
            foreach var of varlist * {
                if "`var'" == "level" {
                    local level_pos = `i'  // Position of level column
                    continue, break
                }
                local i = `i' + 1
            }

            /* Find p-value column position if it exists */
            local pvalue_pos = 0
            local i = 1
            foreach var of varlist * {
                if "`var'" == "pvalue" {
                    local pvalue_pos = `i'  // Position of p-value column
                    continue, break
                }
                local i = `i' + 1
            }

            /* Find test column position if it exists */
            local test_pos = 0
            local i = 1
            foreach var of varlist * {
                if "`var'" == "test" {
                    local test_pos = `i'
                    continue, break
                }
                local i = `i' + 1
            }

            /* Find statistic column position if it exists */
            local statistic_pos = 0
            local i = 1
            foreach var of varlist * {
                if "`var'" == "statistic" {
                    local statistic_pos = `i'
                    continue, break
                }
                local i = `i' + 1
            }

            /* Find SMD column position if it exists */
            local smd_pos = 0
            local i = 1
            foreach var of varlist * {
                if "`var'" == "smd_str" {
                    local smd_pos = `i'
                    continue, break
                }
                local i = `i' + 1
            }

			local data_start_pos = 3

            /*****************************************************************
            * Apply all Excel formatting in a single Mata xl() session
            *****************************************************************/

            * Pre-extract p-value and SMD data for conditional formatting
            if `has_boldp' | `has_highlight' {
                if `pvalue_pos' > 0 {
                    forvalues _br = 4/`num_rows' {
                        capture local _pval_`_br' = `p_raw'[`_br']
                        if _rc local _pval_`_br' = .
                    }
                }
            }
            if `smd_pos' > 0 & `smdthreshold' > 0 {
                forvalues _sr = 4/`num_rows' {
                    capture local _sval_`_sr' = `smd_raw'[`_sr']
                    if _rc local _sval_`_sr' = .
                }
            }

            * Find total column position before entering Mata
            local total_col_pos = 0
            if "`total'" != "" & "`borderstyle'" != "academic" {
                local i = 1
                foreach var of varlist * {
                    if "`var'" == "`by'_T" {
                        local total_col_pos = `i'
                        continue, break
                    }
                    local i = `i' + 1
                }
            }

            * Dynamic column width calculations
            if `test_pos' > 0 {
                local _test_maxlen = 12
                forvalues _tw = 1/`=_N' {
                    local _tstr = test[`_tw']
                    local _tlen = strlen("`_tstr'")
                    if `_tlen' > `_test_maxlen' local _test_maxlen = `_tlen'
                }
                local _test_width = max(12, ceil(`_test_maxlen' * 0.85) + 2)
            }
            if `statistic_pos' > 0 {
                local _stat_maxlen = 14
                forvalues _sw = 1/`=_N' {
                    local _sstr = statistic[`_sw']
                    local _slen = strlen("`_sstr'")
                    if `_slen' > `_stat_maxlen' local _stat_maxlen = `_slen'
                }
                local _stat_width = max(14, ceil(`_stat_maxlen' * 0.85) + 2)
            }
            * SMD column: sized by its header text (row 2, merged over rows 2-3)
            * with the same 0.85 factor as the test column, floored at 8. A bare
            * "SMD", "Pop. SB" or "Max SMD" stays at 8; body cells widen it only for
            * the 10-character "Suppressed" marker.
            local _smd_width = 8
            if `smd_pos' > 0 {
                local _smd_hlen = udstrlen(smd_str[2])
                local _smd_width = max(8, ceil(`_smd_hlen' * 0.85) + 2)
                * the smallcells marker is 10 characters wide, as in the p-value column
                if "`smallcells'" != "" {
                    quietly count if smd_str == "Suppressed"
                    if r(N) > 0 local _smd_width = max(`_smd_width', 10)
                }
            }

	            capture {  // stata-dev-ignore: capture-rc — _rc is tested at the closing brace (if _rc, saved_rc), beyond the lint look-ahead window
	                * Column widths, row heights, and styles are dispatched
	                * through the shared Mata style engine. Rule columns are:
	                * op r1 r2 c1 c2 value code r g b.
	                tempname _xlsx_style_rules
	                local _font_code = -1
	                local _border_code = 1
	                if "`_hborder'" == "medium" local _border_code = 2
	                if "`_hborder'" == "thick" local _border_code = 3

	                * Column widths and row heights
	                local _xlsx_style_rule_spec "12 1 1 1 1 30 0 0 0 0"
                * Row 2 is the B2:B3 merge anchor that carries the descriptor.
                local _hdr_len = strlen(`"`_descriptor_row_text'"')
                local _hdr_lines = 1
                if `_hdr_len' > `factorwidth' * 1.2 {
                    local _hdr_lines = ceil(`_hdr_len' / (`factorwidth' * 1.2))
                }
                * Group labels wrap inside their own column width rather than
                * widening every data column, so row 2 must be tall enough for
                * the deepest wrap (_tabtools_colwidth caps that at 5 lines).
                * The descriptor's own line count is left exactly as it was.
                if `_dw_hdr_lines' > `_hdr_lines' local _hdr_lines = `_dw_hdr_lines'
                if `_hdr_lines' > 1 {
                    local _hdr_height = `_hdr_lines' * 15
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 12 2 2 1 1 `_hdr_height' 0 0 0 0"'
                }
	                local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 13 1 1 1 1 1 0 0 0 0 | 13 1 1 2 2 `factorwidth' 0 0 0 0"'
	                local _dc_ix = 0
	                foreach _dc of local _data_cols {
	                    local ++_dc_ix
	                    capture confirm variable `_dc'
	                    if !_rc {
	                        local _dc_pos = 0
	                        local _dc_i = 1
	                        foreach _dv of varlist * {
	                            if "`_dv'" == "`_dc'" {
	                                local _dc_pos = `_dc_i'
	                                continue, break
	                            }
	                            local _dc_i = `_dc_i' + 1
	                        }
	                        if `_dc_pos' > 0 & `_dc_pos' <= `num_cols' {
	                            local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 13 1 1 `_dc_pos' `_dc_pos' `_dw_`_dc_ix'' 0 0 0 0"'
	                        }
	                    }
	                }
                if `pvalue_pos' > 0 {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 13 1 1 `pvalue_pos' `pvalue_pos' 10 0 0 0 0"'
                }
                if `test_pos' > 0 {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 13 1 1 `test_pos' `test_pos' `_test_width' 0 0 0 0"'
                }
                if `statistic_pos' > 0 {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 13 1 1 `statistic_pos' `statistic_pos' `_stat_width' 0 0 0 0"'
                }
                if `smd_pos' > 0 {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 13 1 1 `smd_pos' `smd_pos' `_smd_width' 0 0 0 0"'
                }

                * Font for entire table (single row-range call)
	                local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 1 1 `num_rows' 1 `num_cols' `_fontsize' `_font_code' 0 0 0 | 1 1 1 1 `num_cols' `=`_fontsize'+2' `_font_code' 0 0 0"'

                * Title row: merge + format
	                local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 14 1 1 1 `num_cols' 0 0 0 0 0 | 4 1 1 1 1 0 1 0 0 0 | 5 1 1 1 1 0 1 0 0 0 | 6 1 1 1 1 0 2 0 0 0 | 2 1 1 1 1 0 1 0 0 0"'

                * Header rows: merge factor column across rows 2-3
	                local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 14 2 3 2 2 0 0 0 0 0 | 5 2 3 2 2 0 2 0 0 0 | 6 2 3 2 2 0 2 0 0 0 | 4 2 3 2 2 0 1 0 0 0 | 2 2 3 2 2 0 1 0 0 0"'

                * Level column header merge (if exists)
                if `level_pos' > 0 {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 14 2 3 `level_pos' `level_pos' 0 0 0 0 0 | 5 2 3 `level_pos' `level_pos' 0 2 0 0 0 | 6 2 3 `level_pos' `level_pos' 0 2 0 0 0 | 4 2 3 `level_pos' `level_pos' 0 1 0 0 0 | 2 2 3 `level_pos' `level_pos' 0 1 0 0 0"'
                }

                * Group data column headers (skip special columns)
                local data_col = `data_start_pos'
                while `data_col' <= `num_cols' {
                    local _skip = 0
                    if `data_col' == `pvalue_pos' local _skip = 1
                    if `data_col' == `test_pos' local _skip = 1
                    if `data_col' == `statistic_pos' local _skip = 1
                    if `data_col' == `smd_pos' local _skip = 1
                    if !`_skip' {
	                        local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 5 2 3 `data_col' `data_col' 0 2 0 0 0 | 6 2 3 `data_col' `data_col' 0 2 0 0 0 | 4 2 3 `data_col' `data_col' 0 1 0 0 0 | 2 2 3 `data_col' `data_col' 0 1 0 0 0"'
                    }
                    local data_col = `data_col' + 1
                }

                * P-value column header merge
                if `pvalue_pos' > 0 {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 14 2 3 `pvalue_pos' `pvalue_pos' 0 0 0 0 0 | 5 2 3 `pvalue_pos' `pvalue_pos' 0 2 0 0 0 | 6 2 3 `pvalue_pos' `pvalue_pos' 0 2 0 0 0 | 4 2 3 `pvalue_pos' `pvalue_pos' 0 1 0 0 0 | 2 2 3 `pvalue_pos' `pvalue_pos' 0 1 0 0 0"'
                }

                * Test, statistic, SMD column header merges
                if `test_pos' > 0 {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 14 2 3 `test_pos' `test_pos' 0 0 0 0 0 | 5 2 3 `test_pos' `test_pos' 0 2 0 0 0 | 6 2 3 `test_pos' `test_pos' 0 2 0 0 0 | 4 2 3 `test_pos' `test_pos' 0 1 0 0 0 | 2 2 3 `test_pos' `test_pos' 0 1 0 0 0"'
                }
                if `statistic_pos' > 0 {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 14 2 3 `statistic_pos' `statistic_pos' 0 0 0 0 0 | 5 2 3 `statistic_pos' `statistic_pos' 0 2 0 0 0 | 6 2 3 `statistic_pos' `statistic_pos' 0 2 0 0 0 | 4 2 3 `statistic_pos' `statistic_pos' 0 1 0 0 0 | 2 2 3 `statistic_pos' `statistic_pos' 0 1 0 0 0"'
                }
                if `smd_pos' > 0 {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 14 2 3 `smd_pos' `smd_pos' 0 0 0 0 0 | 5 2 3 `smd_pos' `smd_pos' 0 2 0 0 0 | 6 2 3 `smd_pos' `smd_pos' 0 2 0 0 0 | 4 2 3 `smd_pos' `smd_pos' 0 1 0 0 0 | 2 2 3 `smd_pos' `smd_pos' 0 1 0 0 0"'
                }

                * Horizontal borders
	                local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 8 2 2 2 `num_cols' 0 `_border_code' 0 0 0 | 8 4 4 2 `num_cols' 0 `_border_code' 0 0 0 | 9 `num_rows' `num_rows' 2 `num_cols' 0 `_border_code' 0 0 0"'

                * Vertical borders (skip for academic)
                if "`borderstyle'" != "academic" {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 10 2 `num_rows' 2 2 0 `_border_code' 0 0 0 | 11 2 `num_rows' 2 2 0 `_border_code' 0 0 0 | 11 2 `num_rows' `num_cols' `num_cols' 0 `_border_code' 0 0 0"'
                }

                * Total column borders
                if `total_col_pos' > 0 {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 10 2 `num_rows' `total_col_pos' `total_col_pos' 0 `_border_code' 0 0 0 | 11 2 `num_rows' `total_col_pos' `total_col_pos' 0 `_border_code' 0 0 0"'
                }

                * P-value column left border
                if `pvalue_pos' > 0 & "`borderstyle'" != "academic" {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 10 2 `num_rows' `pvalue_pos' `pvalue_pos' 0 `_border_code' 0 0 0"'
                }

                * Test/statistic/SMD column left borders
                if `test_pos' > 0 & "`borderstyle'" != "academic" {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 10 2 `num_rows' `test_pos' `test_pos' 0 `_border_code' 0 0 0"'
                }
                if `statistic_pos' > 0 & "`borderstyle'" != "academic" {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 10 2 `num_rows' `statistic_pos' `statistic_pos' 0 `_border_code' 0 0 0"'
                }
                if `smd_pos' > 0 & "`borderstyle'" != "academic" {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 10 2 `num_rows' `smd_pos' `smd_pos' 0 `_border_code' 0 0 0"'
                }

                * Header background
                if "`headershade'" != "" {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 7 2 3 2 `num_cols' 0 -1 0 0 0"'
                }

                * Center-align data columns
                if `num_rows' >= 4 {
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 5 4 `num_rows' `data_start_pos' `num_cols' 0 2 0 0 0"'
                }

                * Zebra striping
                if "`zebra'" != "" {
                    forvalues _zr = 5(2)`num_rows' {
	                        local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 7 `_zr' `_zr' 2 `num_cols' 0 -2 0 0 0"'
                    }
                }

                * Bold significant p-values
                if `has_boldp' & `pvalue_pos' > 0 {
                    forvalues _br = 4/`num_rows' {
                        if `_pval_`_br'' < . & `_pval_`_br'' < `boldp' {
	                            local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 2 `_br' `_br' `pvalue_pos' `pvalue_pos' 0 1 0 0 0"'
                        }
                    }
                }

                * Highlight significant rows
                if `has_highlight' & `pvalue_pos' > 0 {
                    forvalues _hr = 4/`num_rows' {
                        if `_pval_`_hr'' < . & `_pval_`_hr'' < `highlight' {
	                            local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 7 `_hr' `_hr' 2 `num_cols' 0 -3 0 0 0"'
                        }
                    }
                }

                * SMD conditional formatting
                if `smd_pos' > 0 & `smdthreshold' > 0 {
                    forvalues _sr = 4/`num_rows' {
                        if `_sval_`_sr'' < . & `_sval_`_sr'' > `smdthreshold' {
	                            local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 2 `_sr' `_sr' `smd_pos' `smd_pos' 0 1 0 0 0 | 7 `_sr' `_sr' `smd_pos' `smd_pos' 0 -4 0 0 0"'
                        }
                    }
                }

                * Footnote
                if `"`macval(footnote)'"' != "" {
                    local _fn_row = `num_rows' + 1
                    local _fn_fontsize = max(`_fontsize' - 2, 6)
                    mata: `_xlsx_book'.put_string(`_fn_row', 2, st_local("footnote"))
	                    local _xlsx_style_rule_spec `"`_xlsx_style_rule_spec' | 14 `_fn_row' `_fn_row' 2 `num_cols' 0 0 0 0 0 | 5 `_fn_row' `_fn_row' 2 2 0 1 0 0 0 | 6 `_fn_row' `_fn_row' 2 2 0 2 0 0 0 | 4 `_fn_row' `_fn_row' 2 2 0 1 0 0 0 | 1 `_fn_row' `_fn_row' 2 2 `_fn_fontsize' `_font_code' 0 0 0 | 3 `_fn_row' `_fn_row' 2 2 0 1 0 0 0"'
                }

	                _tabtools_xlsx_build_styles, matrix(`_xlsx_style_rules') ///
	                    rules(`_xlsx_style_rule_spec') cols(10)
	                _tabtools_xlsx_apply_styles, defer book(`_xlsx_book') sheet(`"`macval(sheet)'"') ///
	                    rules(`_xlsx_style_rules') font("`_font'") ///
	                    color1("`_headercolor'") color2("`_zebracolor'") ///
	                    color3("255 255 204") color4("255 235 205")
                mata: `_xlsx_book'.close_book()

                * xl() appends a style record for every styled cell instead of
                * reusing one per distinct format, so collapse the pools here;
                * a workbook that keeps growing would otherwise reach Stata's
                * 65,536-record ceiling and fail with r(16147).
                _tabtools_xlsx_compact_styles using `"`macval(excel)'"'
            }
	            if _rc {
	                local saved_rc = _rc
	                capture mata: `_xlsx_book'.close_book()
	                local _style_close_cleanup_rc = _rc
	                capture mata: mata drop `_xlsx_book'
	                local _style_drop_b_cleanup_rc = _rc
	                * Drop the saved-state Mata vectors so a failed Excel write
	                * does not leak temporary raw values into Mata. Without this,
	                * a retry on a different table size could hit stale vectors.
	                capture mata: mata drop `_p_raw_mata'
	                local _style_drop_p_cleanup_rc = _rc
	                capture mata: mata drop `_smd_raw_mata'
	                local _style_drop_s_cleanup_rc = _rc
                noisily display as error "Excel formatting failed with error `saved_rc'"
                restore
                exit `saved_rc'
            }
            capture mata: mata drop `_xlsx_book'

            /* Clean up temporary p-value and SMD variables */
            capture drop `p_raw'
            capture drop `smd_raw'

            capture confirm file `"`macval(excel)'"'
            if _rc {
                noisily display as error "Export command succeeded but file not found"
                restore
                exit 601
            }
            local _xlsx_ok 1
            noisily _tabtools_export_done using `"`macval(excel)'"', sheet(`"`macval(sheet)'"')

            * Restore the sink-neutral table so csv(), markdown(), and frame()
            * see the same shape they would without xlsx().
            use `"`_t1_sink_snapshot'"', clear
        }
    }

    /* Keep internal raw columns out of public outputs */
    capture drop `p_raw'
    capture drop `smd_raw'

    * CSV export (F2)
    if `"`macval(csv)'"' != "" {
        _tabtools_csv_write using `"`macval(csv)'"', reservedrow title(`"`macval(title)'"') footnote(`"`macval(footnote)'"')
        display as text `"CSV exported to `macval(csv)'"'
    }

    local _ret_markdown ""
    local _ret_markdown_rows .
    local _ret_markdown_cols .
    if `has_markdown' {
        local _mdappend_opt ""
        if "`mdappend'" != "" local _mdappend_opt "append"
        * The Markdown writer reads its header from row 2 (headerstart) and, under
        * strictheaders, does NOT fall back to variable labels. Two things have to
        * happen before it is called.
        *
        * First, GFM allows one header row while this table has two semantic
        * header levels: row 1 carries the group labels and row 2 the descriptor
        * plus each group's N. Writing row 2 alone left the reader unable to tell
        * which column is which group, so flatten both into row 2 -- "Domestic
        * (N=52)". Second, the stat columns (p-value, SMD) carry their header only
        * as a variable label (set ~l.740); if the flatten leaves their row-2 cell
        * empty, fill it in explicitly. Body rows start at row 3 (datastart), so
        * neither step can overwrite a real value.
        *
        * Snapshot first: the flatten must not reach frame().
        tempfile _t1_md_snapshot
        quietly save `"`_t1_md_snapshot'"', replace
        if _N >= 2 {
            _tabtools_visible_vars, labelvar(A)
            foreach _mdv of local _tabtools_visible_vars {
                capture confirm string variable `_mdv'
                if !_rc {
                    * C1 (codex audit 2026-09-26): evaluated as a data
                    * expression; the header text (a group value label) never
                    * passes through a macro, so it is not expanded.
                    local _e1 "strtrim(`_mdv'[1])"
                    local _e2 "strtrim(`_mdv'[2])"
                    quietly replace `_mdv' = cond(`_e1' != "" & `_e2' != "" & ///
                        `_e1' != `_e2', `_e1' + " (" + `_e2' + ")", ///
                        cond(`_e1' != "", `_e1', `_mdv')) in 2
                }
            }
        }
        capture confirm variable pvalue, exact
        if !_rc quietly replace pvalue = "p-value" if _n == 2 & strtrim(pvalue) == ""
        capture confirm variable smd_str, exact
        if !_rc quietly replace smd_str = `"`macval(_smd_header)'"' if _n == 2 & strtrim(smd_str) == ""
        * The table may have no variable A here (as for LaTeX below), and the
        * writer refuses a labelvar() that names no variable.
        local _md_labelopt ""
        capture confirm variable A, exact
        if !_rc local _md_labelopt "labelvar(A)"
        capture noisily _tabtools_markdown_write using `"`markdown'"', ///
            `_mdappend_opt' `_md_labelopt' title(`"`macval(_markdown_title)'"') footnote(`"`macval(footnote)'"') strictheaders
        if _rc {
            local _md_rc = _rc
            display as error "Failed to export Markdown to `markdown'"
            restore
            exit `_md_rc'
        }
        local _ret_markdown `"`markdown'"'
        local _ret_markdown_rows = r(n_rows)
        local _ret_markdown_cols = r(n_cols)
        quietly use `"`_t1_md_snapshot'"', clear
        display as text "Markdown exported to `markdown'"
        if `_sess_md' _tabtools_set_sinks mddone, session
    }

    * LaTeX export. Runs after the Markdown block, which restores its snapshot,
    * so the writer sees the unflattened table: row 1 carries the group
    * labels (and the stat-column headers), row 2 the descriptor and each
    * group's N, the body starts at row 3. Both rows are real header rows
    * (headerstart(1)), printed as a two-row header block. The workbook merges
    * only vertically (rows 2-3 of its own numbering, in single columns), so
    * no spans() are declared; strictheaders because row 1 already names the
    * p-value/Test/SMD columns and a variable-label fallback would repeat them.
    local _ret_latex ""
    local _ret_latex_rows .
    local _ret_latex_cols .
    if `has_latex' {
        local _texdocument_opt ""
        if "`texdocument'" != "" local _texdocument_opt "document"
        local _texappend_opt ""
        if "`texappend'" != "" local _texappend_opt "append"
        * labelvar(A) is the "A when it exists" hint the other writers take;
        * the LaTeX writer refuses a labelvar() that names no variable (a
        * missing one would shift every column), so pass it only when A is
        * there. The exported columns are the same either way.
        local _tex_labelopt ""
        capture confirm variable A, exact
        if !_rc local _tex_labelopt "labelvar(A)"
        capture noisily _tabtools_latex_write using `"`latex'"', ///
            `_texappend_opt' `_texdocument_opt' texopts(`macval(texopts)') `_tex_labelopt' headerstart(1) datastart(3) ///
            title(`"`macval(_markdown_title)'"') footnote(`"`macval(footnote)'"') strictheaders
        if _rc {
            local _tex_rc = _rc
            display as error "Failed to export LaTeX to `latex'"
            restore
            exit `_tex_rc'
        }
        local _ret_latex `"`latex'"'
        local _ret_latex_rows = r(n_rows)
        local _ret_latex_cols = r(n_cols)
        display as text "LaTeX exported to `latex'"
        if `_sess_tex' _tabtools_set_sinks texdone, session
    }

**#  Store output in frame if requested (I5)
    if `"`frame'"' != "" {
        _tabtools_frame_put `"`frame'"'
        local frame `"`_frame_name'"'
        if "`smallcells'" != "" {
            frame `frame': char _dta[tabtools_smallcells] "`smallcells'"
            frame `frame': char _dta[tabtools_suppression_codes] "0 visible; 1 primary; 2 complementary; 3 derived"
            if `_sc_primary' frame `frame': char _dta[tabtools_suppression_scope] "printed counts only (primary); single invocation; all sinks"
            else frame `frame': char _dta[tabtools_suppression_scope] "exact disclosure; single invocation; all sinks"
        }
        if `"`macval(_smd_note)'"' != "" {
            frame `frame': mata: st_global("_dta[tabtools_smdnote]", st_local("_smd_note"))
        }
        return local frame "`frame'"
    }

**#  Restore original data unless told not to
{
    if "`clear'"=="clear" restore, not
    else restore
}

    if `_xlsx_ok' {
        return local xlsx `"`macval(excel)'"'
        return local sheet `"`macval(sheet)'"'
    }
    if `"`_ret_markdown'"' != "" {
        return local markdown `"`_ret_markdown'"'
        return scalar markdown_rows = `_ret_markdown_rows'
        return scalar markdown_cols = `_ret_markdown_cols'
    }
    if `"`_ret_latex'"' != "" {
        return local latex `"`_ret_latex'"'
        return scalar latex_rows = `_ret_latex_rows'
        return scalar latex_cols = `_ret_latex_cols'
    }

    /* Open file if requested (W3) */
    if "`open'" != "" & `_xlsx_ok' {
        _tabtools_open_file `"`macval(excel)'"'
    }

    } // end capture noisily
    local _rc = _rc
    * Unconditional Mata cleanup — runs on success AND on any error path so a
    * failure mid-Excel-write cannot leak its temporary Mata vectors.
    capture mata: mata drop `_p_raw_mata'
    capture mata: mata drop `_smd_raw_mata'
    capture mata: mata drop `_vl_vals'
    capture mata: mata drop `_vl_text'
    foreach _el of local _enc_labels {
        capture label drop `_el'
        local _el_rc = _rc
    }
    * stata-dev-ignore: capture-rc — unconditional teardown after local _rc = _rc; frame may already be active or dropped
    capture frame change `_caller_frame'
    capture frame drop `_result_frame'
    capture frame drop `_wtc_crude_table'
    set varabbrev `_orig_varabbrev'
    if `_rc' {
        * Refusals before our analytic payload preserve the caller's r().
        * Published analytic returns still survive a later export failure.
        if !`_own_r_posted' {
            _return restore `_caller_r'
            return add
        }
        exit `_rc'
    }
    * The Mata cleanup above runs on the success path too, where those objects
    * exist only in the Excel branch, so both captures fail with r(111) and the
    * caller was left reading _rc == 111 after every successful call. _rc is
    * written by `capture' alone -- never by a program's exit code, so neither
    * falling off `end' nor `exit 0' clears it -- so restore it with a capture
    * that cannot fail. Guarded by test_synthesis_review.do A1 (bare call).
    capture version 17.0
    local _success_rc = _rc
end

* Folded from _desctab_collect.ado (formerly a separately autoloaded helper; see tabtools 1.2.1 changelog)
* _desctab_collect Version 1.2.0  2026/11/19
* Consolidated aggregation helper for desctab and table1_tc
* Author: Timothy P Copeland, Karolinska Institutet
* Program class: rclass
* Method: Standardized mean differences follow Yang and Dalton (2012).
* smdtype(population): McCaffrey et al. (2013) Stat Med 32:3388, sec. 4.1.2
*   eq. 5 and sec. 4.2, max_g |mean_g - mean_pop| / sd_pop, pooled mean/SD
*   unweighted under wt() (frequency-weighted under fweight).
* smdtype(maxpair): Lopez and Gutman (2017) Stat Sci 32:432, eq. 27, the
*   largest absolute pairwise difference, every pair on one shared scale:
*   sqrt(mean of the K group variances) (cobalt 4.6.3 s.d.denom="pooled").

capture program drop _desctab_collect
program define _desctab_collect, rclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    local _restore_needed 0

    capture noisily {

        capture _tabtools_helpers_ready
        if !_rc capture mata: assert(findexternal("_tt_sep_parse()") != NULL)
        if !_rc capture mata: assert(_tt_bundle_build() == "1.2.6")
        if _rc {
            capture findfile _tabtools_common.ado
            if _rc == 0 {
                run "`r(fn)'"
                capture _tabtools_helpers_ready
                if !_rc capture mata: assert(_tt_bundle_build() == "1.2.6")
                if _rc {
                    display as error "_tabtools_common.ado failed to load fully; reinstall tabtools"
                    exit 111
                }
            }
            else {
                display as error "_tabtools_common.ado not found; reinstall tabtools"
                exit 111
            }
        }

        syntax [if] [in] [fweight], BY(varname numeric) VARS(string asis) ///
            FRAme(name) ///
            [ REPLACE STUB(name) TOTAL(string) TOTALCode(real -1) ///
              WT(varname numeric) SMD TEST STATistic NOPvalue WTCompare ///
              MISsing PERCENT percent_n slashN CATROWPERC VARLABPLUS ///
              Format(string) PERCFormat(string) NFormat(string) ///
              iqrmiddle(string) sdleft(string) sdright(string) ///
              gsdleft(string) gsdright(string) GSDFormat(string) ///
              percsign(string) NOSPACElowpercent extraspace ///
              SMALLCells(string) SCPRIMary MISSINGSummary ///
              smdtype(string) smdpair(numlist min=2 max=2) ]

        * F07 (codex audit 2026-09-27): the continuous-variable tests fit
        * anova/regress on a temporary group variable. Hold the caller's
        * estimation results (e(sample) included) for the life of this
        * program; restore brings them back on success and on error.
        tempname _est_hold
        _estimates hold `_est_hold', restore nullok

        if "`smallcells'" != "" {
            capture confirm integer number `smallcells'
            if _rc {
                display as error "smallcells() must be an integer greater than or equal to 3"
                exit 198
            }
            if `smallcells' < 3 {
                display as error "smallcells() must be an integer greater than or equal to 3"
                exit 198
            }
        }

        local vars = strtrim(`"`vars'"')
        if substr(`"`vars'"', 1, 1) == `"""' & substr(`"`vars'"', -1, 1) == `"""' {
            local vars = substr(`"`vars'"', 2, length(`"`vars'"') - 2)
        }

        marksample touse, novarlist
        markout `touse' `by'

        if "`wt'" != "" {
            markout `touse' `wt'
            quietly count if `touse' & `wt' < 0
            if r(N) {
                display as error "wt() variable must be non-negative"
                exit 498
            }
            quietly replace `touse' = 0 if `touse' & `wt' <= 0
        }

        quietly count if `touse'
        if r(N) == 0 {
            display as error "no observations"
            exit 2000
        }

        if "`total'" != "" & !inlist("`total'", "before", "after") {
            display as error "total() must be before or after"
            exit 198
        }
        local include_total = "`total'" != ""
        if `totalcode' < 0 local totalcode = c(maxlong)

        if "`stub'" == "" local stub "`by'"
        capture confirm name `stub'
        if _rc {
            display as error "stub() must be a legal Stata name"
            exit 198
        }

        if `"`nformat'"' == "" local nformat "%12.0fc"
        if `"`percsign'"' == "" local percsign ""
        if `"`iqrmiddle'"' == "" local iqrmiddle ", "
        if `"`sdleft'"' == "" local sdleft "±"
        if `"`sdright'"' == "" local sdright ""
        if `"`gsdleft'"' == "" local gsdleft " (×/"
        if `"`gsdright'"' == "" local gsdright ")"

        local n "No."
        if "`slashN'" == "slashN" local n "`n'/total"
        local percentage "%"

        if "`catrowperc'" != "" {
            local percentage2 "column `percentage'"
            if "`percent_n'" == "percent_n" & "`percent'" == "" local percfootnote2 "`percentage2' (`n')"
            if "`percent_n'" != "percent_n" & "`percent'" == "" local percfootnote2 "`n' (`percentage2')"
            if "`percent'" == "percent" local percfootnote2 "`percentage2'"
            local percentage "row `percentage'"
        }

        if "`percent_n'" == "percent_n" & "`percent'" == "" local percfootnote "`percentage' (`n')"
        if "`percent_n'" != "percent_n" & "`percent'" == "" local percfootnote "`n' (`percentage')"
        if "`percent'" == "percent" local percfootnote "`percentage'"
        if `"`percfootnote2'"' == "" local percfootnote2 "`percfootnote'"

        local has_wt = "`wt'" != ""
        /* Display policy (percent-only vs n) is owned by the caller (table1_tc),
           which passes `percent' explicitly when counts should be suppressed.
           This helper no longer auto-suppresses counts for weighted data. */
        local has_fw = "`weight'" == "fweight"
        if `has_wt' & `has_fw' {
            display as error "wt() and fweight cannot be used together"
            exit 198
        }
        local fwvar ""
        if `has_fw' {
            local fwexpr = substr("`exp'", 2, .)
            tempvar _fw_materialized
            quietly generate double `_fw_materialized' = `fwexpr' if `touse'
            capture quietly summarize `by' [fw=`_fw_materialized'] if `touse'
            if _rc {
                local _fw_rc = _rc
                exit `_fw_rc'
            }
            markout `touse' `_fw_materialized'
            local fwvar `"`_fw_materialized'"'
        }
        local include_missing = "`missing'" == "missing"
        local suppress_p = `has_wt' | "`nopvalue'" == "nopvalue"

        _tabtools_levels `by' if `touse', local(group_levels)
        local groupcount : word count `group_levels'
        if `groupcount' == 0 {
            display as error "no observations"
            exit 2000
        }
        foreach _gl of local group_levels {
            capture confirm integer number `_gl'
            if _rc {
                display as error "by() variable must contain integer group values"
                exit 498
            }
            if `_gl' < 0 {
                display as error "by() variable must contain non-negative group values"
                exit 498
            }
            if `_gl' == `totalcode' {
                display as error "by() variable may not contain the reserved total code `totalcode'"
                exit 498
            }
        }

        local output_levels `"`group_levels'"'
        if `include_total' local output_levels "`output_levels' `totalcode'"
        local ngout : word count `output_levels'
        local gidx = 0
        foreach _gl of local output_levels {
            local ++gidx
            local gidx_`_gl' `gidx'
        }

        local nvars 0
        local workvars ""
        local typelist ""
        local cat_offset 0
        local any_cat 0
        local any_bin 0
        local any_contn 0
        local any_contln 0
        local any_conts 0
        local processed_varlist ""

        gettoken arg rest : vars, parse("\")
        while `"`arg'"' != "" {
            if `"`arg'"' != "\" {
                local varname   : word 1 of `arg'
                local vartype   : word 2 of `arg'
                local varformat : word 3 of `arg'
                local varformat2 : word 4 of `arg'

                if "`varname'" == "" {
                    gettoken arg rest : rest, parse("\")
                    continue
                }
                confirm variable `varname'

                if "`vartype'" == "" | "`vartype'" == "auto" {
                    _tabtools_detect_vartype `varname' if `touse'
                    local vartype `"`result'"'
                }
                if !inlist("`vartype'", "contn", "contln", "conts", "cat", "cate", "bin", "bine") {
                    display as error "-`varname' `vartype'- not allowed in vars() option"
                    display as error "Variables must be classified as contn, contln, conts, cat, cate, bin or bine"
                    exit 498
                }

                local ++nvars
                local var_`nvars' `"`varname'"'
                local processed_varlist `"`processed_varlist' `varname'"'
                local type_`nvars' `"`vartype'"'
                local fmt1_`nvars' `"`varformat'"'
                local fmt2_`nvars' `"`varformat2'"'
                local datafmt_`nvars' : format `varname'
                * C1 (codex audit 2026-09-26): labels are data. Every copy
                * and test below uses macval() or -copy local-, so a $word or
                * a backtick in a variable or value label is never expanded.
                local varlab : variable label `varname'
                if `"`macval(varlab)'"' == "" local varlab "`varname'"
                local varlab_`nvars' : copy local varlab

                local workvar `"`varname'"'
                local _is_str_cat_`nvars' 0
                if inlist("`vartype'", "cat", "cate") {
                    capture confirm numeric variable `varname'
                    if _rc {
                        tempvar _catwork
                        quietly encode `varname', gen(`_catwork')
                        local _coll_enc_labels "`_coll_enc_labels' `_catwork'"
                        local _is_str_cat_`nvars' 1
                        local workvar `"`_catwork'"'
                    }
                }
                else {
                    capture confirm numeric variable `varname'
                    if _rc {
                        display as error "`varname' must be numeric for type `vartype'"
                        exit 109
                    }
                }

                * The geometric mean, GSD, logged-data test and log-scale SMD
                * are defined for positive values only (Limpert et al. 2001).
                * Dropping zeros and negatives silently described an unstated
                * subset and counted the dropped records as Missing.
                if "`vartype'" == "contln" {
                    quietly count if `touse' & `by' < . & `workvar' <= 0
                    if r(N) > 0 {
                        display as error "contln variable `varname' has `r(N)' zero or negative value(s) in the analysis sample"
                        display as error "the geometric mean is defined for positive values only; use contn or conts, or analyse a positive transformation"
                        exit 411
                    }
                }

                if inlist("`vartype'", "bin", "bine") {
                    quietly count if `touse' & `by' < . & `workvar' < .
                    if r(N) == 0 {
                        display as error "no categories for `varname' ... cannot tabulate"
                        exit 198
                    }
                    capture assert `workvar' == 0 | `workvar' == 1 if `touse' & `by' < . & `workvar' < .
                    if _rc {
                        display as error "binary variable `varname' must be 0 (negative) or 1 (positive)"
                        display as error "Did you mean {it:cat}? Use vars(`varname' cat) for categorical"
                        exit 198
                    }
                }

                if inlist("`vartype'", "cat", "cate") {
                    quietly count if `touse' & `by' < . & (`workvar' < . | `include_missing')
                    if r(N) == 0 {
                        display as error "no categories for `varname' ... cannot tabulate"
                        exit 198
                    }
                }

                local work_`nvars' `"`workvar'"'
                local workvars `"`workvars' `workvar'"'
                local typelist `"`typelist' `vartype'"'

                if inlist("`vartype'", "cat", "cate") {
                    local any_cat 1
                    _tabtools_levels `workvar' if `touse' & `by' < . & `workvar' < ., local(_clevels) text(_cltext)
                    if `include_missing' {
                        quietly count if `touse' & `by' < . & `workvar' >= .
                        if r(N) > 0 local _clevels "`_clevels' ."
                    }
                    local cat_levels_`nvars' `"`_clevels'"'
                    local cat_nlevels_`nvars' : word count `cat_levels_`nvars''
                    local cat_start_`nvars' = `cat_offset' + 1
                    local cat_offset = `cat_offset' + `cat_nlevels_`nvars'' * `ngout'

                    local _lo = 0
                    foreach _cl of local cat_levels_`nvars' {
                        local ++_lo
                        if "`_cl'" == "." {
                            local _llab "Missing"
                        }
                        else {
                            local _clt : word `_lo' of `_cltext'
                            local _llab : label (`workvar') `_clt'
                            if `"`macval(_llab)'"' == "" local _llab "`_clt'"
                        }
                        local level_label_`nvars'_`_lo' : copy local _llab
                    }
                }
                else if inlist("`vartype'", "bin", "bine") {
                    local any_bin 1
                    local cat_levels_`nvars' "1"
                    local cat_nlevels_`nvars' 1
                    local cat_start_`nvars' = `cat_offset' + 1
                    local cat_offset = `cat_offset' + `ngout'
                    local level_label_`nvars'_1 "1"
                }
                else if "`vartype'" == "contn" {
                    local any_contn 1
                }
                else if "`vartype'" == "contln" {
                    local any_contln 1
                }
                else if "`vartype'" == "conts" {
                    local any_conts 1
                }
            }
            gettoken arg rest : rest, parse("\")
        }

        if `nvars' == 0 {
            display as error "vars() did not contain any variables"
            exit 198
        }

        local level1 : word 1 of `group_levels'
        local level2 : word 2 of `group_levels'
        * smdpair(): desctab has already mapped the user's two by() values
        * to group codes and checked them; the pair SMD compares those two.
        if "`smdpair'" != "" {
            local level1 : word 1 of `smdpair'
            local level2 : word 2 of `smdpair'
            foreach _sp in `level1' `level2' {
                if !`: list _sp in group_levels' {
                    display as error "smdpair(): `_sp' is not a level of by()"
                    exit 198
                }
            }
        }
        if "`smdtype'" == "" local smdtype "pair"
        if !inlist("`smdtype'", "pair", "population", "maxpair") {
            display as error "smdtype() must be pair, population, or maxpair"
            exit 198
        }
        local _smd_multi = ("`smdtype'" != "pair")
        local _smd_kind = cond(`has_wt', 1, cond(`has_fw', 2, 0))
        local _smd_wvar ""
        if `has_wt' {
            local _smd_wvar "`wt'"
            * Probability weights are scale-free. Their sum overflows a double
            * (summarize [aw] then fails) near 1e306, and the Mata variance
            * forms the product (sum w) * (n - 1) as well, so weights large
            * enough for that are rescaled by a power of two for the SMD;
            * dividing by 2^k is exact and every SMD is scale invariant.
            quietly summarize `wt' if `touse' & `by' < ., meanonly
            if r(N) > 0 & r(max) < . {
                if r(max) * r(N)^2 >= 1e300 {
                    tempvar _smd_ws
                    quietly generate double `_smd_ws' = `wt' / 2^ceil(ln(r(max)) / ln(2))
                    local _smd_wvar "`_smd_ws'"
                }
            }
        }
        else if `has_fw' local _smd_wvar "`fwvar'"
        local _used_ttest 0
        local _used_anova 0
        local _used_wilcoxon 0
        local _used_kw 0
        local _used_chi2 0
        local _used_fisher 0

        forvalues i = 1/`nvars' {
            local p`i' "."
            local smd`i' "."
            local test`i' ""
            local statistic`i' ""
            local nglevels 0
            local nvlevels 0

            local v `"`work_`i''"'
            local typ `"`type_`i''"'
            local orig `"`var_`i''"'
            local testvar `"`v'"'
            if "`typ'" == "contln" {
                tempvar _lnv
                quietly gen double `_lnv' = log(`v') if `touse' & `by' < . & `v' > 0
                local testvar `"`_lnv'"'
            }

            if inlist("`typ'", "contn", "contln", "conts") {
                quietly levelsof `by' if `touse' & `by' < . & `testvar' < ., local(glevels)
                local nglevels : word count `glevels'
            }
            else if inlist("`typ'", "cat", "cate") {
                quietly levelsof `by' if `touse' & `by' < . & (`v' < . | `include_missing'), local(glevels)
                local nglevels : word count `glevels'
                quietly levelsof `v' if `touse' & `by' < . & `v' < ., local(vlevels)
                local nvlevels : word count `vlevels'
                if `include_missing' {
                    quietly count if `touse' & `by' < . & `v' >= .
                    if r(N) > 0 local ++nvlevels
                }
            }
            else {
                quietly levelsof `by' if `touse' & `by' < . & `v' < ., local(glevels)
                local nglevels : word count `glevels'
                quietly levelsof `v' if `touse' & `by' < . & `v' < ., local(vlevels)
                local nvlevels : word count `vlevels'
            }

            if !`suppress_p' {
                if inlist("`typ'", "contn", "contln") & `nglevels' >= 2 {
                    * One fit supplies the label, statistic, df and p. It is
                    * weighted by the materialized weight (a weight expression
                    * such as runiform() would otherwise be redrawn here) and
                    * its sample is checked against the intended one in both
                    * directions; on a mismatch the test is left blank rather
                    * than published on a different sample.
                    tempvar _tt_exp
                    quietly generate byte `_tt_exp' = `touse' & `by' < . & `testvar' < .
                    local _tt_w ""
                    if `has_fw' local _tt_w "[fw=`fwvar']"
                    local _tt_bad 0
                    local _tt_fail 0
                    * Fit on a 1..G index of the groups, in ascending code
                    * order: factor variables refuse codes above c(maxlong)
                    * (anova r(452)), which desctab keeps as valid groups.
                    tempvar _tt_g
                    quietly egen long `_tt_g' = group(`by') if `_tt_exp'
                    if `nglevels' == 2 {
                        capture quietly regress `testvar' ib(first).`_tt_g' `_tt_w' if `touse' & `by' < . & `testvar' < .
                        if _rc == 0 {
                            * r(table) first: count below overwrites r()
                            tempname Tmat
                            matrix `Tmat' = r(table)
                            local df2 = e(df_r)
                            local _tt_dfm = e(df_m)
                            quietly count if `_tt_exp' != e(sample)
                            if r(N) == 0 & `_tt_dfm' == 1 {
                                local tstat : display %6.2f -1 * `Tmat'[3,2]
                                * a statistic that rounds to zero prints unsigned, at the same width
                                local tstat = ustrregexra(`"`tstat'"', "-(?=[0.,]+\z)", " ")
                                local p`i' = 2 * ttail(`df2', abs(`Tmat'[3,2]))
                                local _used_ttest 1
                                local test`i' "Ind. t test"
                                if "`typ'" == "contln" local test`i' "Ind. t test, logged data"
                                local statistic`i' "t(`df2')=`tstat'"
                            }
                            else local _tt_bad 1
                        }
                        else local _tt_fail 1
                    }
                    else {
                        capture quietly anova `testvar' `_tt_g' `_tt_w' if `touse' & `by' < . & `testvar' < .
                        if _rc == 0 {
                            local _tt_f = e(F)
                            local df1 = e(df_m)
                            local df2 = e(df_r)
                            quietly count if `_tt_exp' != e(sample)
                            if r(N) == 0 & `df1' == `nglevels' - 1 & `df2' > 0 & !missing(`_tt_f') {
                                local p`i' = Ftail(`df1', `df2', `_tt_f')
                                local f : display %6.2f `_tt_f'
                                * a statistic that rounds to zero prints unsigned, at the same width
                                local f = ustrregexra(`"`f'"', "-(?=[0.,]+\z)", " ")
                                local _used_anova 1
                                local test`i' "ANOVA"
                                if "`typ'" == "contln" local test`i' "ANOVA, logged data"
                                local statistic`i' "F(`df1',`df2')=`f'"
                            }
                            else local _tt_bad 1
                        }
                        else local _tt_fail 1
                    }
                    if `_tt_bad' {
                        display as text "note: the comparison test for `orig' was not computed; the fitted sample differs from the tabulated sample"
                    }
                    if `_tt_fail' {
                        display as text "note: the comparison test for `orig' was not computed; the model could not be fitted"
                    }
                    drop `_tt_g'
                }
                else if "`typ'" == "conts" & `nglevels' >= 2 {
                    if `has_fw' {
                        preserve
                        local _restore_needed 1
                        quietly keep if `touse' & `by' < . & `v' < .
                        * expand keeps n<=0 rows, so zero/missing weights must
                        * be dropped explicitly to match weighted results
                        quietly drop if missing(`fwvar') | (`fwvar') <= 0
                        quietly expand `fwvar'
                        if `nglevels' > 2 {
                            capture quietly kwallis `v', by(`by')
                            if _rc == 0 & !missing(r(chi2_adj)) {
                                local p`i' = chi2tail(r(df), r(chi2_adj))
                                local chi2 : display %6.2f r(chi2_adj)
                                * a statistic that rounds to zero prints unsigned, at the same width
                                local chi2 = ustrregexra(`"`chi2'"', "-(?=[0.,]+\z)", " ")
                                local df = r(df)
                                local _used_kw 1
                                local test`i' "Kruskal-Wallis"
                                local statistic`i' "Chi2(`df')=`chi2'"
                            }
                        }
                        if `nglevels' == 2 {
                            capture quietly ranksum `v', by(`by')
                            if _rc == 0 & !missing(r(z)) {
                                local z = r(z)
                                local p`i' = 2 * normal(-abs(`z'))
                                local z : display %6.2f `z'
                                * a statistic that rounds to zero prints unsigned, at the same width
                                local z = ustrregexra(`"`z'"', "-(?=[0.,]+\z)", " ")
                                local _used_wilcoxon 1
                                local test`i' "Wilcoxon rank-sum"
                                local statistic`i' "Z=`z'"
                            }
                        }
                        restore
                        local _restore_needed 0
                    }
                    else {
                        if `nglevels' > 2 {
                            capture quietly kwallis `v' if `touse' & `by' < . & `v' < ., by(`by')
                            if _rc == 0 & !missing(r(chi2_adj)) {
                                local p`i' = chi2tail(r(df), r(chi2_adj))
                                local chi2 : display %6.2f r(chi2_adj)
                                * a statistic that rounds to zero prints unsigned, at the same width
                                local chi2 = ustrregexra(`"`chi2'"', "-(?=[0.,]+\z)", " ")
                                local df = r(df)
                                local _used_kw 1
                                local test`i' "Kruskal-Wallis"
                                local statistic`i' "Chi2(`df')=`chi2'"
                            }
                        }
                        if `nglevels' == 2 {
                            capture quietly ranksum `v' if `touse' & `by' < . & `v' < ., by(`by')
                            if _rc == 0 & !missing(r(z)) {
                                local z = r(z)
                                local p`i' = 2 * normal(-abs(`z'))
                                local z : display %6.2f `z'
                                * a statistic that rounds to zero prints unsigned, at the same width
                                local z = ustrregexra(`"`z'"', "-(?=[0.,]+\z)", " ")
                                local _used_wilcoxon 1
                                local test`i' "Wilcoxon rank-sum"
                                local statistic`i' "Z=`z'"
                            }
                        }
                    }
                }
                else if inlist("`typ'", "cat", "cate") & `nglevels' > 1 & `nvlevels' > 1 {
                    local _cat_test_if "`touse' & `by' < ."
                    local _cat_missing_opt ""
                    local _cat_tv `"`v'"'
                    if `include_missing' {
                        local _cat_missing_opt "m"
                        * F02 (codex audit 2026-09-27): the table shows every
                        * missing code (. and .a-.z) as one Missing row, so the
                        * test must see one missing category too; tab, missing
                        * would keep .a and .b apart.
                        tempvar _cat_mtv
                        local _cat_vtype : type `v'
                        quietly generate `_cat_vtype' `_cat_mtv' = cond(missing(`v'), ., `v') ///
                            if `_cat_test_if'
                        local _cat_tv `"`_cat_mtv'"'
                    }
                    else local _cat_test_if "`_cat_test_if' & `v' < ."
                    local _cat_tw = cond(`has_fw', "[fw=`fwvar']", "[`weight'`exp']")
                    if "`typ'" == "cat" {
                        capture quietly tab `_cat_tv' `by' `_cat_tw' if `_cat_test_if', chi2 `_cat_missing_opt'
                        if _rc == 0 {
                            local p`i' = r(p)
                            local chi2 : display %6.2f r(chi2)
                            * a statistic that rounds to zero prints unsigned, at the same width
                            local chi2 = ustrregexra(`"`chi2'"', "-(?=[0.,]+\z)", " ")
                            local df = (r(r) - 1) * (r(c) - 1)
                            local _used_chi2 1
                            local test`i' "Chi-square"
                            local statistic`i' "Chi2(`df')=`chi2'"
                        }
                    }
                    else {
                        capture quietly tab `_cat_tv' `by' `_cat_tw' if `_cat_test_if', exact `_cat_missing_opt'
                        if _rc == 0 {
                            local p`i' = r(p_exact)
                            local _used_fisher 1
                            local test`i' "Fisher's exact"
                            local statistic`i' "N/A"
                        }
                    }
                }
                else if inlist("`typ'", "bin", "bine") & `nglevels' > 1 & `nvlevels' > 1 {
                    local _bin_tw = cond(`has_fw', "[fw=`fwvar']", "[`weight'`exp']")
                    if "`typ'" == "bin" {
                        capture quietly tab `v' `by' `_bin_tw' if `touse' & `by' < . & `v' < ., chi2
                        if _rc == 0 {
                            local p`i' = r(p)
                            local chi2 : display %6.2f r(chi2)
                            * a statistic that rounds to zero prints unsigned, at the same width
                            local chi2 = ustrregexra(`"`chi2'"', "-(?=[0.,]+\z)", " ")
                            local df = (r(r) - 1) * (r(c) - 1)
                            local _used_chi2 1
                            local test`i' "Chi-square"
                            local statistic`i' "Chi2(`df')=`chi2'"
                        }
                    }
                    else {
                        capture quietly tab `v' `by' `_bin_tw' if `touse' & `by' < . & `v' < ., exact
                        if _rc == 0 {
                            local p`i' = r(p_exact)
                            local _used_fisher 1
                            local test`i' "Fisher's exact"
                            local statistic`i' "N/A"
                        }
                    }
                }
            }

            * Under missing, a categorical variable's Missing level is part
            * of the distribution the table prints and the chi-square or
            * Fisher test compares, so the SMD takes it as one more level
            * (all missing codes together, as in the table): the SMD runs
            * on a 1..K index of the levels with Missing as its own level.
            local _smd_cv `"`v'"'
            if "`smd'" != "" & `include_missing' & inlist("`typ'", "cat", "cate") {
                quietly count if `touse' & `by' < . & missing(`v')
                if r(N) > 0 {
                    tempvar _smd_mc _smd_mv
                    quietly generate double `_smd_mc' = cond(missing(`v'), ., `v') if `touse' & `by' < .
                    quietly egen long `_smd_mv' = group(`_smd_mc') if `touse' & `by' < ., missing
                    local _smd_cv `"`_smd_mv'"'
                }
            }
            if "`smd'" != "" & `_smd_multi' {
                * Population SB or max pairwise SMD over every by() group.
                local _smd_y `"`testvar'"'
                if inlist("`typ'", "bin", "bine") local _smd_y `"`v'"'
                if inlist("`typ'", "cat", "cate") local _smd_y `"`_smd_cv'"'
                local _smd_class = cond(inlist("`typ'", "bin", "bine"), 1, ///
                    cond(inlist("`typ'", "cat", "cate"), 2, 0))
                tempvar _smd_sel
                quietly gen byte `_smd_sel' = `touse' & `by' < . & `_smd_y' < .
                tempname _smdm
                mata: st_numscalar("`_smdm'", _t1tcfc_smd_multi( ///
                    "`_smd_y'", "`by'", "`_smd_wvar'", "`_smd_sel'", ///
                    "`group_levels'", `_smd_kind', `_smd_class', ///
                    ("`smdtype'" == "population")))
                local smd`i' = scalar(`_smdm')
                drop `_smd_sel'
            }
            else if "`smd'" != "" & "`level1'" != "" & "`level2'" != "" {
                if inlist("`typ'", "contn", "contln", "conts") {
                    local _smd_if1 "`touse' & `by' == `level1' & `testvar' < ."
                    local _smd_if2 "`touse' & `by' == `level2' & `testvar' < ."
                    if `has_wt' {
                        quietly summarize `testvar' [aw=`_smd_wvar'] if `_smd_if1'
                        local _m1 = r(mean)
                        local _s1 = r(sd)
                        quietly summarize `testvar' [aw=`_smd_wvar'] if `_smd_if2'
                        local _m2 = r(mean)
                        local _s2 = r(sd)
                        local _poolsd = sqrt((`_s1'^2 + `_s2'^2) / 2)
                    }
                    else if `has_fw' {
                        quietly summarize `testvar' [fw=`fwvar'] if `_smd_if1'
                        local _m1 = r(mean)
                        local _s1 = r(sd)
                        local _n1 = r(N)
                        quietly summarize `testvar' [fw=`fwvar'] if `_smd_if2'
                        local _m2 = r(mean)
                        local _s2 = r(sd)
                        local _n2 = r(N)
                        local _poolsd = sqrt((`_s1'^2 + `_s2'^2) / 2)
                    }
                    else {
                        quietly summarize `testvar' [`weight'`exp'] if `_smd_if1'
                        local _m1 = r(mean)
                        local _s1 = r(sd)
                        local _n1 = r(N)
                        quietly summarize `testvar' [`weight'`exp'] if `_smd_if2'
                        local _m2 = r(mean)
                        local _s2 = r(sd)
                        local _n2 = r(N)
                        local _poolsd = sqrt((`_s1'^2 + `_s2'^2) / 2)
                    }
                    if `_poolsd' > 0 & `_poolsd' < . local smd`i' = (`_m1' - `_m2') / `_poolsd'
                }
                else if inlist("`typ'", "bin", "bine") {
                    if `has_wt' {
                        quietly summarize `v' [aw=`_smd_wvar'] if `touse' & `by' == `level1' & `v' < .
                        local _p1 = r(mean)
                        quietly summarize `v' [aw=`_smd_wvar'] if `touse' & `by' == `level2' & `v' < .
                        local _p2 = r(mean)
                    }
                    else if `has_fw' {
                        quietly summarize `v' [fw=`fwvar'] if `touse' & `by' == `level1' & `v' < .
                        local _p1 = r(mean)
                        quietly summarize `v' [fw=`fwvar'] if `touse' & `by' == `level2' & `v' < .
                        local _p2 = r(mean)
                    }
                    else {
                        quietly summarize `v' [`weight'`exp'] if `touse' & `by' == `level1' & `v' < .
                        local _p1 = r(mean)
                        quietly summarize `v' [`weight'`exp'] if `touse' & `by' == `level2' & `v' < .
                        local _p2 = r(mean)
                    }
                    local _den = sqrt((`_p1' * (1 - `_p1') + `_p2' * (1 - `_p2')) / 2)
                    if `_den' > 0 & `_den' < . local smd`i' = (`_p1' - `_p2') / `_den'
                }
                else if inlist("`typ'", "cat", "cate") {
                    * Levels observed in the two compared groups only: a level
                    * seen only in a third group has zero share in both, so it
                    * would make the pooled covariance singular and blank an
                    * SMD whose correct value is defined.
                    quietly levelsof `_smd_cv' if `touse' & inlist(`by', `level1', `level2') ///
                        & `_smd_cv' < ., local(_smd_lvls)
                    local _smd_k : word count `_smd_lvls'
                    * Level j is selected by its index in the same ascending
                    * order, never by the levelsof text: a fractional float
                    * level (0.1 prints as .1000000014901161) equals no
                    * stored value, so its share was counted as 0 and the SMD
                    * was blank at rc 0.
                    tempvar _smd_ix
                    quietly egen long `_smd_ix' = group(`_smd_cv') ///
                        if `touse' & inlist(`by', `level1', `level2') & `_smd_cv' < .
                    local _tot1 .
                    local _tot2 .
                    if `has_wt' {
                        quietly summarize `_smd_wvar' if `touse' & `by' == `level1' & `_smd_cv' < .
                        local _tot1 = r(sum)
                        quietly summarize `_smd_wvar' if `touse' & `by' == `level2' & `_smd_cv' < .
                        local _tot2 = r(sum)
                    }
                    else if `has_fw' {
                        quietly summarize `fwvar' if `touse' & `by' == `level1' & `_smd_cv' < ., meanonly
                        local _tot1 = r(sum)
                        quietly summarize `fwvar' if `touse' & `by' == `level2' & `_smd_cv' < ., meanonly
                        local _tot2 = r(sum)
                    }
                    else {
                        quietly count if `touse' & `by' == `level1' & `_smd_cv' < .
                        local _tot1 = r(N)
                        quietly count if `touse' & `by' == `level2' & `_smd_cv' < .
                        local _tot2 = r(N)
                    }

                    if `_smd_k' >= 2 & `_tot1' > 0 & `_tot2' > 0 {
                        local _smd_dims = `_smd_k' - 1
                        tempname _p1mat _p2mat _catsmd
                        matrix `_p1mat' = J(1, `_smd_dims', .)
                        matrix `_p2mat' = J(1, `_smd_dims', .)
                        forvalues _cj = 1/`_smd_dims' {
                            local _num1 0
                            local _num2 0
                            if `has_wt' {
                                quietly summarize `_smd_wvar' if `touse' & `by' == `level1' & `_smd_ix' == `_cj'
                                local _num1 = r(sum)
                                quietly summarize `_smd_wvar' if `touse' & `by' == `level2' & `_smd_ix' == `_cj'
                                local _num2 = r(sum)
                            }
                            else if `has_fw' {
                                quietly summarize `fwvar' if `touse' & `by' == `level1' & `_smd_ix' == `_cj', meanonly
                                local _num1 = r(sum)
                                quietly summarize `fwvar' if `touse' & `by' == `level2' & `_smd_ix' == `_cj', meanonly
                                local _num2 = r(sum)
                            }
                            else {
                                quietly count if `touse' & `by' == `level1' & `_smd_ix' == `_cj'
                                local _num1 = r(N)
                                quietly count if `touse' & `by' == `level2' & `_smd_ix' == `_cj'
                                local _num2 = r(N)
                            }
                            matrix `_p1mat'[1, `_cj'] = `_num1' / `_tot1'
                            matrix `_p2mat'[1, `_cj'] = `_num2' / `_tot2'
                        }
                        mata: st_numscalar("`_catsmd'", _t1tcfc_cat_smd( ///
                            st_matrix("`_p1mat'"), st_matrix("`_p2mat'")))
                        local smd`i' = scalar(`_catsmd')
                    }
                }
            }
        }

        tempname sample contnmat contamat contbmat contcmat catmat
        mata: _t1tcfc_collect_mata("`touse'", "`by'", ///
            "`workvars'", "`typelist'", "`group_levels'", "`fwvar'", "`wt'", ///
            `has_fw', `has_wt', `include_total', `include_missing', `totalcode', ///
            "`sample'", "`contnmat'", "`contamat'", "`contbmat'", "`contcmat'", "`catmat'")

        /* Build disclosure masks while every count still has numeric lineage.
           Base blocks contain the real group columns only; displayed totals
           are the corresponding row margins. Unreleased complements and
           missingness rows remain logical cells but are not public markers.
           They are still sensitive: printed level counts and the group N
           give the missing row by subtraction, and a printed percentage
           releases the non-missing denominator that gives a binary's
           negative row. Left non-exact, such a row is pinned only when the
           released cells and margins pin it, and a small one is then
           protected like a printed cell. */
        local _smallcells_active = "`smallcells'" != ""
        local _missing_summary = "`missingsummary'" != ""
        tempname sc_samplemask sc_contmask sc_catmask sc_missmask sc_denmask sc_derived
        if `_smallcells_active' {
            matrix `sc_samplemask' = J(1, `ngout', 0)
            matrix `sc_contmask' = J(`nvars', `ngout', 0)
            matrix `sc_catmask' = J(rowsof(`catmat'), 1, 0)
            matrix `sc_missmask' = J(`nvars', `ngout', 0)
            matrix `sc_denmask' = J(`nvars', `ngout', 0)
            matrix `sc_derived' = J(`nvars', 1, 0)
            * Every variable prints the same group and total N, so with more
            * than one variable a block cannot withhold them: another block's
            * levels add back up to them. A one-variable table is the only
            * block that releases them and keeps the full search.
            local _sc_fixed = cond(`nvars' > 1, "fixedmargins", "")
            * smallcells(#, primary): the engine masks printed 1..k-1 cells
            * and margins only; nothing is complementary and no block is
            * marked derived, so percentages and tests stay as computed.
            local _sc_primopt ""
            * _sc_full: the slashN-derived exactness (a hidden missing or
            * negative row released by subtraction from a printed n/N) and
            * the "derived" denominator withholding are full-mode rules. In
            * primary mode a row is exact only when it is printed, and a
            * denominator is masked only when it is itself 1..k-1.
            local _sc_full = ("`scprimary'" == "")
            if "`scprimary'" != "" {
                local _sc_primopt "primary"
                local _sc_fixed ""
            }

            forvalues i = 1/`nvars' {
                local _sctyp `"`type_`i''"'
                tempname _scC _scE _scS _scRE _scRS _scCE _scCS
                tempname _scM _scRM _scCM

                if inlist("`_sctyp'", "contn", "contln", "conts") {
                    matrix `_scC' = J(2, `groupcount', 0)
                    matrix `_scE' = J(2, `groupcount', 0)
                    matrix `_scS' = J(2, `groupcount', 0)
                    forvalues _g = 1/`groupcount' {
                        local _sc_n = `contnmat'[`i', `_g']
                        if missing(`_sc_n') local _sc_n 0
                        local _sc_m = `sample'[`_g', 3] - `_sc_n'
                        matrix `_scC'[1, `_g'] = `_sc_n'
                        matrix `_scC'[2, `_g'] = `_sc_m'
                        matrix `_scS'[1, `_g'] = 1
                        if `_missing_summary' {
                            matrix `_scE'[2, `_g'] = 1
                            matrix `_scS'[2, `_g'] = 1
                        }
                    }
                    matrix `_scRE' = (0 \ `_missing_summary' * `include_total')
                    matrix `_scRS' = (`include_total' \ `_missing_summary' * `include_total')
                    matrix `_scCE' = J(1, `groupcount', 1)
                    matrix `_scCS' = J(1, `groupcount', 1)
                    * The n row is never printed, but its summary is printed only
                    * when n is not masked, so a printed mean or median says
                    * n >= k (and an empty cell n = 0): a released lower bound.
                    * Left out, N = 4 beside a printed mean (n >= 3) and a
                    * Missing <3 pinned the missing count at 1.
                    tempname _scLB _scRLB
                    matrix `_scLB' = (J(1, `groupcount', 1) \ J(1, `groupcount', 0))
                    matrix `_scRLB' = (`include_total' \ 0)

                    capture noisily _tabtools_smallcells, counts(`_scC') exact(`_scE') ///
                        sensitive(`_scS') rowexact(`_scRE') ///
                        rowsensitive(`_scRS') colexact(`_scCE') ///
                        colsensitive(`_scCS') grandexact(`include_total') ///
                        grandsensitive(`include_total') smallcells(`smallcells') ///
                        lower(`_scLB') rowlower(`_scRLB') ///
                        `_sc_fixed' `_sc_primopt'
                    if _rc == 498 & `nvars' > 1 {
                        display as error `"variable `var_`i'': a count below `smallcells' can only be protected by withholding a group or total N, which the other variables in the table release"'
                        display as error "Hint: combine sparse levels or leave the variable out of this table"
                        exit 498
                    }
                    else if _rc exit _rc
                    matrix `_scM' = r(mask)
                    matrix `_scRM' = r(rowmask)
                    matrix `_scCM' = r(colmask)
                    local _scGM = r(totalmask)

                    forvalues _g = 1/`groupcount' {
                        matrix `sc_contmask'[`i', `_g'] = `_scM'[1, `_g']
                        matrix `sc_missmask'[`i', `_g'] = `_scM'[2, `_g']
                        local _old = `sc_samplemask'[1, `_g']
                        local _new = `_scCM'[1, `_g']
                        if `_new' == 1 | (`_new' == 2 & `_old' == 0) ///
                            matrix `sc_samplemask'[1, `_g'] = `_new'
                    }
                    if `include_total' {
                        matrix `sc_contmask'[`i', `ngout'] = `_scRM'[1, 1]
                        matrix `sc_missmask'[`i', `ngout'] = `_scRM'[2, 1]
                        local _old = `sc_samplemask'[1, `ngout']
                        if `_scGM' == 1 | (`_scGM' == 2 & `_old' == 0) ///
                            matrix `sc_samplemask'[1, `ngout'] = `_scGM'
                    }
                    if r(N_primary_suppressed) > 0 & "`scprimary'" == "" ///
                        matrix `sc_derived'[`i', 1] = 1
                }
                else {
                    local _scL = `cat_nlevels_`i''
                    local _sc_hidden = 0
                    if inlist("`_sctyp'", "bin", "bine") local _sc_hidden = 2
                    else if !`include_missing' local _sc_hidden = 1
                    local _scR = `_scL' + `_sc_hidden'
                    matrix `_scC' = J(`_scR', `groupcount', 0)
                    matrix `_scE' = J(`_scR', `groupcount', 0)
                    matrix `_scS' = J(`_scR', `groupcount', 0)

                    forvalues _r = 1/`_scL' {
                        forvalues _g = 1/`groupcount' {
                            local _scrow = `cat_start_`i'' + (`_r' - 1) * `ngout' + `_g' - 1
                            matrix `_scC'[`_r', `_g'] = `catmat'[`_scrow', 5]
                            matrix `_scE'[`_r', `_g'] = 1
                            matrix `_scS'[`_r', `_g'] = 1
                        }
                    }

                    local _sc_missrow 0
                    if inlist("`_sctyp'", "bin", "bine") {
                        local _sc_negrow = `_scL' + 1
                        local _sc_missrow = `_scL' + 2
                        forvalues _g = 1/`groupcount' {
                            local _scrow = `cat_start_`i'' + `_g' - 1
                            local _sc_pos = `catmat'[`_scrow', 5]
                            local _sc_nonmiss = `catmat'[`_scrow', 6]
                            matrix `_scC'[`_sc_negrow', `_g'] = `_sc_nonmiss' - `_sc_pos'
                            matrix `_scC'[`_sc_missrow', `_g'] = `sample'[`_g', 3] - `_sc_nonmiss'
                            matrix `_scS'[`_sc_negrow', `_g'] = 1
                            matrix `_scS'[`_sc_missrow', `_g'] = 1
                            if `_missing_summary' | (`_sc_full' & "`slashN'" == "slashN" & ///
                                (inlist("`_sctyp'", "bin", "bine") | "`catrowperc'" == "")) {
                                matrix `_scE'[`_sc_missrow', `_g'] = 1
                                matrix `_scS'[`_sc_missrow', `_g'] = 1
                            }
                            if `_sc_full' & "`slashN'" == "slashN" & ///
                                (inlist("`_sctyp'", "bin", "bine") | "`catrowperc'" == "") {
                                matrix `_scE'[`_sc_negrow', `_g'] = 1
                                matrix `_scS'[`_sc_negrow', `_g'] = 1
                            }
                        }
                    }
                    else if !`include_missing' {
                        local _sc_missrow = `_scR'
                        forvalues _g = 1/`groupcount' {
                            local _scrow = `cat_start_`i'' + `_g' - 1
                            local _sc_nonmiss = `catmat'[`_scrow', 6]
                            matrix `_scC'[`_sc_missrow', `_g'] = `sample'[`_g', 3] - `_sc_nonmiss'
                            matrix `_scS'[`_sc_missrow', `_g'] = 1
                            if `_missing_summary' | (`_sc_full' & "`slashN'" == "slashN" & "`catrowperc'" == "") {
                                matrix `_scE'[`_sc_missrow', `_g'] = 1
                                matrix `_scS'[`_sc_missrow', `_g'] = 1
                            }
                        }
                    }
                    else {
                        local _sc_li 0
                        foreach _sc_level of local cat_levels_`i' {
                            local ++_sc_li
                            if "`_sc_level'" == "." local _sc_missrow `_sc_li'
                        }
                    }

                    matrix `_scRE' = J(`_scR', 1, 0)
                    matrix `_scRS' = J(`_scR', 1, 0)
                    local _sc_row_released = `include_total' | ///
                        ("`slashN'" == "slashN" & "`catrowperc'" != "")
                    forvalues _r = 1/`_scL' {
                        matrix `_scRE'[`_r', 1] = `_sc_row_released'
                        matrix `_scRS'[`_r', 1] = `_sc_row_released'
                    }
                    forvalues _r = `=`_scL' + 1'/`_scR' {
                        matrix `_scRS'[`_r', 1] = `_sc_row_released'
                    }
                    if `_sc_missrow' > 0 & `_missing_summary' & `include_total' {
                        matrix `_scRE'[`_sc_missrow', 1] = 1
                        matrix `_scRS'[`_sc_missrow', 1] = 1
                    }
                    matrix `_scCE' = J(1, `groupcount', 1)
                    matrix `_scCS' = J(1, `groupcount', 1)

                    capture noisily _tabtools_smallcells, counts(`_scC') exact(`_scE') ///
                        sensitive(`_scS') rowexact(`_scRE') ///
                        rowsensitive(`_scRS') colexact(`_scCE') ///
                        colsensitive(`_scCS') grandexact(`include_total') ///
                        grandsensitive(`include_total') smallcells(`smallcells') ///
                        `_sc_fixed' `_sc_primopt'
                    if _rc == 498 & `nvars' > 1 {
                        display as error `"variable `var_`i'': a count below `smallcells' can only be protected by withholding a group or total N, which the other variables in the table release"'
                        display as error "Hint: combine sparse levels or leave the variable out of this table"
                        exit 498
                    }
                    else if _rc exit _rc
                    matrix `_scM' = r(mask)
                    matrix `_scRM' = r(rowmask)
                    matrix `_scCM' = r(colmask)
                    local _scGM = r(totalmask)
                    local sc_rowmask_`i' `"`_scRM'"'

                    forvalues _r = 1/`_scL' {
                        forvalues _g = 1/`groupcount' {
                            local _scrow = `cat_start_`i'' + (`_r' - 1) * `ngout' + `_g' - 1
                            matrix `sc_catmask'[`_scrow', 1] = `_scM'[`_r', `_g']
                        }
                        if `include_total' {
                            local _scrow = `cat_start_`i'' + (`_r' - 1) * `ngout' + `ngout' - 1
                            matrix `sc_catmask'[`_scrow', 1] = `_scRM'[`_r', 1]
                        }
                    }
                    if `_sc_missrow' > 0 {
                        forvalues _g = 1/`groupcount' {
                            matrix `sc_missmask'[`i', `_g'] = `_scM'[`_sc_missrow', `_g']
                            if `_sc_full' & "`slashN'" == "slashN" & ///
                                (inlist("`_sctyp'", "bin", "bine") | "`catrowperc'" == "") & ///
                                `_scM'[`_sc_missrow', `_g'] > 0 ///
                                matrix `sc_denmask'[`i', `_g'] = 3
                        }
                        if `include_total' {
                            matrix `sc_missmask'[`i', `ngout'] = `_scRM'[`_sc_missrow', 1]
                            if `_sc_full' & "`slashN'" == "slashN" & ///
                                (inlist("`_sctyp'", "bin", "bine") | "`catrowperc'" == "") & ///
                                `_scRM'[`_sc_missrow', 1] > 0 ///
                                matrix `sc_denmask'[`i', `ngout'] = 3
                        }
                    }
                    if `_sc_full' & inlist("`_sctyp'", "bin", "bine") & ///
                        "`slashN'" == "slashN" {
                        forvalues _g = 1/`groupcount' {
                            if `_scM'[`_sc_negrow', `_g'] > 0 ///
                                matrix `sc_denmask'[`i', `_g'] = 3
                        }
                        if `include_total' & `_scRM'[`_sc_negrow', 1] > 0 ///
                            matrix `sc_denmask'[`i', `ngout'] = 3
                    }
                    if "`slashN'" == "slashN" & ///
                        (inlist("`_sctyp'", "bin", "bine") | "`catrowperc'" == "") {
                        forvalues _g = 1/`ngout' {
                            local _scrow = `cat_start_`i'' + `_g' - 1
                            local _sc_denom = `catmat'[`_scrow', 6]
                            * A denominator below k is a small count itself. Full
                            * mode withholds it outright: printed as <k it is a
                            * released upper bound on the sum of the level cells
                            * (x: <3 over cells 1 and 1 pins both at k = 3, and
                            * N = 6 beside a missing <4 pins the missing count).
                            * Primary mode keeps the <k marker.
                            if `_sc_denom' > 0 & `_sc_denom' < `smallcells' ///
                                matrix `sc_denmask'[`i', `_g'] = cond(`_sc_full', 3, 1)
                        }
                    }
                    forvalues _g = 1/`groupcount' {
                        local _old = `sc_samplemask'[1, `_g']
                        local _new = `_scCM'[1, `_g']
                        if `_new' == 1 | (`_new' == 2 & `_old' == 0) ///
                            matrix `sc_samplemask'[1, `_g'] = `_new'
                    }
                    if `include_total' {
                        local _old = `sc_samplemask'[1, `ngout']
                        if `_scGM' == 1 | (`_scGM' == 2 & `_old' == 0) ///
                            matrix `sc_samplemask'[1, `ngout'] = `_scGM'
                    }
                    if r(N_primary_suppressed) > 0 & "`scprimary'" == "" ///
                        matrix `sc_derived'[`i', 1] = 1
                }
            }

            * Each block above is certified with a printed denominator counted
            * as N minus the hidden rows, which holds only while that N is
            * printed. A denominator printed beside a withheld N is a released
            * sum of the level cells the block never saw (x: <3 + 0 + <3 = 4
            * pins both cells), and a Total denominator printed beside one
            * withheld group denominator gives it back by subtraction. So a
            * column whose N header is withheld withholds its denominator,
            * and the Total withholds its own when its N or any group's
            * denominator is withheld. Every printed denominator is then N
            * minus rows the blocks treated as known.
            if `_sc_full' & "`slashN'" == "slashN" {
                forvalues i = 1/`nvars' {
                    if !(inlist("`type_`i''", "bin", "bine") | ///
                        (inlist("`type_`i''", "cat", "cate") & "`catrowperc'" == "")) continue
                    local _sc_anyden 0
                    forvalues _g = 1/`groupcount' {
                        if `sc_samplemask'[1, `_g'] > 0 ///
                            matrix `sc_denmask'[`i', `_g'] = 3
                        if `sc_denmask'[`i', `_g'] > 0 local _sc_anyden 1
                    }
                    if `include_total' {
                        if `sc_samplemask'[1, `ngout'] > 0 | `_sc_anyden' ///
                            matrix `sc_denmask'[`i', `ngout'] = 3
                    }
                }
            }
        }

        preserve
        local _restore_needed 1
        clear
        quietly set obs 0
        quietly gen str244 factor = ""
        quietly gen str244 factor_sep = ""
        quietly gen double sort1 = .
        quietly gen double sort2 = .
        quietly gen byte cat_not_top_row = .
        * stata-dev-ignore: hardcoded-tempname — scratch frame built after clear; dropped before returning the table
        quietly gen byte _tt_rowkind = .
        * stata-dev-ignore: hardcoded-tempname — scratch frame built after clear; dropped before returning the table
        quietly gen str244 _tt_lvlkey = ""
        foreach _lv of local output_levels {
            quietly gen str120 `stub'`_lv' = ""
            quietly gen double N_`_lv' = .
            quietly gen str120 _columna_`_lv' = ""
            quietly gen str120 _columnb_`_lv' = ""
            if `_smallcells_active' {
                quietly gen byte _scmask_`_lv' = 0
                quietly gen byte _scmiss_`_lv' = 0
            }
        }
        if `_smallcells_active' quietly gen byte _sc_derived = 0
        if !`suppress_p' quietly gen double p = .
        if "`smd'" != "" quietly gen double smd_val = .
        if "`test'" == "test" & !`suppress_p' quietly gen str48 test = ""
        if "`statistic'" == "statistic" & !`suppress_p' quietly gen str48 statistic = ""

        local row 0
        local sortorder 1

        local ++row
        quietly set obs `row'
        quietly replace factor = "N" in `row'
        quietly replace factor_sep = "N" in `row'
        quietly replace sort1 = `sortorder' in `row'
        quietly replace _tt_rowkind = 1 in `row'
        quietly replace _tt_lvlkey = "__N__" in `row'
        foreach _lv of local output_levels {
            local _gi = `gidx_`_lv''
            local _nval = `sample'[`_gi', 3]
            local _sc_code 0
            if `_smallcells_active' local _sc_code = `sc_samplemask'[1, `_gi']
            if `_sc_code' > 0 {
                _tabtools_smallcells_render, value(`_nval') mask(`_sc_code') ///
                    smallcells(`smallcells') format(`nformat')
                local _cell `"`r(display)'"'
                quietly replace _scmask_`_lv' = `_sc_code' in `row'
            }
            else local _cell = "N=" + ustrregexra(string(`_nval', "`nformat'"), "-(?=[0.,]+\z)", "")
            quietly replace `stub'`_lv' = `"`_cell'"' in `row'
            quietly replace N_`_lv' = `_nval' in `row'
        }
        local ++sortorder

        if `has_wt' {
            local ++row
            quietly set obs `row'
            quietly replace factor = "Effective sample size" in `row'
            quietly replace factor_sep = "ESS" in `row'
            quietly replace sort1 = `sortorder' in `row'
            quietly replace _tt_rowkind = 2 in `row'
            quietly replace _tt_lvlkey = "__ESS__" in `row'
            foreach _lv of local output_levels {
                local _gi = `gidx_`_lv''
                local _ess = `sample'[`_gi', 5]
                local _sc_code 0
                if `_smallcells_active' local _sc_code = `sc_samplemask'[1, `_gi']
                if `_sc_code' > 0 {
                    local _cell "Suppressed"
                    quietly replace _scmask_`_lv' = 3 in `row'
                }
                else local _cell = "ESS=" + ustrregexra(string(`_ess', "`nformat'"), "-(?=[0.,]+\z)", "")
                quietly replace `stub'`_lv' = `"`_cell'"' in `row'
            }
            local ++sortorder
        }

        forvalues i = 1/`nvars' {
            local typ `"`type_`i''"'
            local varlab : copy local varlab_`i'
            local fmt1 `"`fmt1_`i''"'
            local fmt2 `"`fmt2_`i''"'
            if "`fmt1'" == "" {
                if "`format'" == "" local fmt1 "`datafmt_`i''"
                else local fmt1 "`format'"
            }
            if "`fmt2'" == "" {
                * A GSD with no format of its own follows an explicit fmt1;
                * with neither, the caller's GSD default (desctab passes %4.2f
                * when format() was not given) replaces the mean's format.
                if "`typ'" == "contln" & `"`fmt1_`i''"' == "" & `"`gsdformat'"' != "" {
                    local fmt2 `"`gsdformat'"'
                }
                else local fmt2 "`fmt1'"
            }

            if inlist("`typ'", "contn", "contln", "conts") {
                local ++row
                quietly set obs `row'
                quietly replace _tt_rowkind = 3 in `row'
                quietly replace _tt_lvlkey = "__TOP__" in `row'
                if "`typ'" == "contn" {
                    local _statdesc "mean`sdleft'SD`sdright'"
                    local _factor `"`macval(varlab)', `_statdesc'"'
                }
                else if "`typ'" == "contln" {
                    local _statdesc "geometric mean`gsdleft'GSD`gsdright'"
                    local _factor `"`macval(varlab)', `_statdesc'"'
                }
                else {
                    local _factor `"`macval(varlab)', median (Q1`iqrmiddle'Q3)"'
                }
                if "`varlabplus'" == "" local _factor : copy local varlab
                quietly replace factor = `"`macval(_factor)'"' in `row'
                quietly replace factor_sep = `"`macval(_factor)'"' in `row'
                quietly replace sort1 = `sortorder' in `row'
                if `_smallcells_active' {
                    quietly replace _sc_derived = `sc_derived'[`i', 1] in `row'
                    foreach _lv of local output_levels {
                        local _gi = `gidx_`_lv''
                        quietly replace _scmiss_`_lv' = `sc_missmask'[`i', `_gi'] in `row'
                    }
                }
                if `p`i'' < . quietly replace p = `p`i'' in `row'
                if `smd`i'' < . quietly replace smd_val = `smd`i'' in `row'
                if "`test'" == "test" & "`test`i''" != "" quietly replace test = `"`test`i''"' in `row'
                if "`statistic'" == "statistic" & "`statistic`i''" != "" quietly replace statistic = `"`statistic`i''"' in `row'

                foreach _lv of local output_levels {
                    local _gi = `gidx_`_lv''
                    local _nval = `contnmat'[`i', `_gi']
                    local _a = `contamat'[`i', `_gi']
                    local _b = `contbmat'[`i', `_gi']
                    local _c = `contcmat'[`i', `_gi']
                    local _cell ""
                    local _cola ""
                    local _colb ""
                    local _sc_code 0
                    if `_smallcells_active' local _sc_code = `sc_contmask'[`i', `_gi']
                    if `_sc_code' > 0 {
                        _tabtools_smallcells_render, value(`_nval') mask(`_sc_code') ///
                            smallcells(`smallcells') format(`nformat')
                        local _cell `"`r(display)'"'
                        local _cola `"`r(display)'"'
                        quietly replace _scmask_`_lv' = `_sc_code' in `row'
                    }
                    else if `_a' < . {
                        if inlist("`typ'", "contn", "contln") {
                            local _cola = ustrregexra(string(`_a', "`fmt1'"), "-(?=[0.,]+\z)", "")
                            if "`typ'" == "contn" local _colb = `"`sdleft'"' + ustrregexra(string(`_b', "`fmt2'"), "-(?=[0.,]+\z)", "") + `"`sdright'"'
                            else local _colb = `"`gsdleft'"' + ustrregexra(string(`_b', "`fmt2'"), "-(?=[0.,]+\z)", "") + `"`gsdright'"'
                            local _cell = `"`_cola'"' + `"`_colb'"'
                        }
                        else {
                            local _cola = ustrregexra(string(`_a', "`fmt1'"), "-(?=[0.,]+\z)", "")
                            local _colb = "(" + ustrregexra(string(`_b', "`fmt2'"), "-(?=[0.,]+\z)", "") + `"`iqrmiddle'"' + ustrregexra(string(`_c', "`fmt2'"), "-(?=[0.,]+\z)", "") + ")"
                            local _cell = `"`_cola' "' + `"`_colb'"'
                        }
                    }
                    quietly replace `stub'`_lv' = `"`_cell'"' in `row'
                    quietly replace _columna_`_lv' = `"`_cola'"' in `row'
                    quietly replace _columnb_`_lv' = `"`_colb'"' in `row'
                    quietly replace N_`_lv' = `_nval' in `row'
                }
                local ++sortorder
            }
            else if inlist("`typ'", "bin", "bine") {
                local ++row
                quietly set obs `row'
                local _factor `"`macval(varlab)', `percfootnote2'"'
                if "`varlabplus'" == "" local _factor : copy local varlab
                quietly replace factor = `"`macval(_factor)'"' in `row'
                quietly replace factor_sep = `"`macval(_factor)'"' in `row'
                quietly replace sort1 = `sortorder' in `row'
                quietly replace _tt_rowkind = 3 in `row'
                quietly replace _tt_lvlkey = "__TOP__" in `row'
                if `_smallcells_active' {
                    quietly replace _sc_derived = `sc_derived'[`i', 1] in `row'
                    foreach _lv of local output_levels {
                        local _gi = `gidx_`_lv''
                        quietly replace _scmiss_`_lv' = `sc_missmask'[`i', `_gi'] in `row'
                    }
                }
                if `p`i'' < . quietly replace p = `p`i'' in `row'
                if `smd`i'' < . quietly replace smd_val = `smd`i'' in `row'
                if "`test'" == "test" & "`test`i''" != "" quietly replace test = `"`test`i''"' in `row'
                if "`statistic'" == "statistic" & "`statistic`i''" != "" quietly replace statistic = `"`statistic`i''"' in `row'

                foreach _lv of local output_levels {
                    local _gi = `gidx_`_lv''
                    local _mrow = `cat_start_`i'' + `_gi' - 1
                    local _cnt = `catmat'[`_mrow', 5]
                    local _sc_rawcnt = `_cnt'
                    local _grpN = `catmat'[`_mrow', 6]
                    local _num = `catmat'[`_mrow', 7]
                    local _den = `catmat'[`_mrow', 8]
                    // Weighted display: show effective count (weighted % x group
                    // N) so n (%) is internally consistent (n/N = weighted %).
                    // col 5 is the raw count; cols 7/8 are weighted num/denom.
                    // r(categorical) keeps the raw count for programmatic use.
                    if `has_wt' {
                        local _gw = `catmat'[`_mrow', 8]
                        if `_gw' > 0 & `_gw' < . & !missing(`_num') ///
                            local _cnt = (`_num' / `_gw') * `_grpN'
                    }
                    if `_den' <= 0 | `_den' >= . local _pct = .
                    else local _pct = 100 * `_num' / `_den'
                    local _pfmt `"`fmt1'"'
                    if "`fmt1_`i''" == "" {
                        if "`percformat'" != "" local _pfmt "`percformat'"
                        else if `_den' < 100 local _pfmt "%3.0f"
                        else local _pfmt "%5.1f"
                    }
                    local _perc ""
                    if `_pct' < . {
                        _tabtools_fmt_pct, value(`_pct') format(`_pfmt')
                        local _perc `"`r(text)'"'
                        if "`nospacelowpercent'" == "" & `_pct' < 10 & !inlist("`_perc'", "10", "10.0", "10.00") {
                            local _perc = " " + "`_perc'"
                        }
                        local _perc = "`_perc'" + `"`percsign'"'
                    }
                    local _sc_code 0
                    if `_smallcells_active' local _sc_code = `sc_catmask'[`_mrow', 1]
                    if `_sc_code' > 0 {
                        _tabtools_smallcells_render, value(`_sc_rawcnt') mask(`_sc_code') ///
                            smallcells(`smallcells') format(`nformat')
                        local _cell `"`r(display)'"'
                        local _cola `"`r(display)'"'
                        local _colb ""
                        quietly replace `stub'`_lv' = `"`_cell'"' in `row'
                        quietly replace _columna_`_lv' = `"`_cola'"' in `row'
                        quietly replace _columnb_`_lv' = "" in `row'
                        quietly replace _scmask_`_lv' = `_sc_code' in `row'
                        quietly replace N_`_lv' = `_grpN' in `row'
                        continue
                    }
                    local _nstr = ustrregexra(string(`_cnt', "`nformat'"), "-(?=[0.,]+\z)", "")
                    if "`slashN'" == "slashN" {
                        local _sc_dcode 0
                        if `_smallcells_active' local _sc_dcode = `sc_denmask'[`i', `_gi']
                        if `_sc_dcode' > 0 {
                            _tabtools_smallcells_render, value(`_grpN') mask(`_sc_dcode') ///
                                smallcells(`smallcells') format(`nformat')
                            local _sc_denstr `"`r(display)'"'
                            quietly replace _scmask_`_lv' = `_sc_dcode' in `row'
                        }
                        else local _sc_denstr = ustrregexra(string(`_grpN', "`nformat'"), "-(?=[0.,]+\z)", "")
                        local _nstr = "`_nstr'" + "/" + "`_sc_denstr'"
                    }
                    * A published percentage releases its own denominator -- the
                    * per-variable, per-group NON-MISSING count -- which the
                    * suppression engine is not told about: it is handed the
                    * group N as the column margin and leaves the hidden rows
                    * non-exact. A reader who divides a published count by its
                    * published percentage recovers that denominator and then
                    * subtracts, which reconstructs a primary-suppressed count
                    * exactly. Withhold every percentage in a block that carries
                    * a primary suppression, so what is published is exactly
                    * what the engine certified.
                    local _sc_pct_blocked 0
                    if `_smallcells_active' {
                        if `sc_derived'[`i', 1] == 1 {
                            local _sc_pct_blocked 1
                            local _perc ""
                        }
                    }
                    if "`percent_n'" == "" & "`percent'" == "" {
                        local _cola `"`_nstr'"'
                        local _colb = cond(`"`_perc'"' != "", "(`_perc')", "")
                        if `_sc_pct_blocked' local _colb ""
                    }
                    else {
                        local _cola `"`_perc'"'
                        local _colb ""
                        if `_sc_pct_blocked' local _cola `"`_nstr'"'
                    }
                    if "`percent_n'" == "percent_n" & "`percent'" == "" & !`_sc_pct_blocked' {
                        if `"`_perc'"' != "" local _colb "(`_nstr')"
                        else local _cola `"`_nstr'"'
                    }
                    * Only separate the two components when there IS a second
                    * component: percent-only cells otherwise end in a literal
                    * trailing space ("60 ") that reaches every flat sink.
                    local _cell = `"`_cola'"'
                    if `"`_colb'"' != "" local _cell = `"`_cola' "' + `"`_colb'"'
                    quietly replace `stub'`_lv' = `"`_cell'"' in `row'
                    quietly replace _columna_`_lv' = `"`_cola'"' in `row'
                    quietly replace _columnb_`_lv' = `"`_colb'"' in `row'
                    quietly replace N_`_lv' = `_grpN' in `row'
                }
                local ++sortorder
            }
            else if inlist("`typ'", "cat", "cate") {
                local top = `row' + 1
                quietly set obs `top'
                local _factor `"`macval(varlab)', `percfootnote'"'
                if "`varlabplus'" == "" local _factor : copy local varlab
                quietly replace factor = `"`macval(_factor)'"' in `top'
                quietly replace factor_sep = `"`macval(varlab)'"' in `top'
                quietly replace sort1 = `sortorder' in `top'
                quietly replace sort2 = 1 in `top'
                quietly replace _tt_rowkind = 3 in `top'
                quietly replace _tt_lvlkey = "__TOP__" in `top'
                if `_smallcells_active' {
                    quietly replace _sc_derived = `sc_derived'[`i', 1] in `top'
                    foreach _lv of local output_levels {
                        local _gi = `gidx_`_lv''
                        quietly replace _scmiss_`_lv' = `sc_missmask'[`i', `_gi'] in `top'
                    }
                }
                if `p`i'' < . quietly replace p = `p`i'' in `top'
                if `smd`i'' < . quietly replace smd_val = `smd`i'' in `top'
                if "`test'" == "test" & "`test`i''" != "" quietly replace test = `"`test`i''"' in `top'
                if "`statistic'" == "statistic" & "`statistic`i''" != "" quietly replace statistic = `"`statistic`i''"' in `top'

                foreach _lv of local output_levels {
                    local _gi = `gidx_`_lv''
                    local _mrow = `cat_start_`i'' + `_gi' - 1
                    local _grpN = `catmat'[`_mrow', 6]
                    quietly replace N_`_lv' = `_grpN' in `top'
                }

                local row = `top'
                local _lo = 0
                foreach _cl of local cat_levels_`i' {
                    local ++_lo
                    local ++row
                    if `row' < `top' local row = `top'
                    quietly set obs `row'
                    local _llab : copy local level_label_`i'_`_lo'
                    quietly replace factor = `"   `macval(_llab)'"' in `row'
                    quietly replace factor_sep = `"`macval(varlab)'"' in `row'
                    quietly replace sort1 = `sortorder' in `row'
                    quietly replace sort2 = `_lo' + 1 in `row'
                    quietly replace cat_not_top_row = 1 in `row'
                    quietly replace _tt_rowkind = 4 in `row'
                    if `_is_str_cat_`i'' mata: st_sstore(`row', "_tt_lvlkey", st_local("_llab"))
                    else quietly replace _tt_lvlkey = `"`_cl'"' in `row'

                    foreach _lv of local output_levels {
                        local _gi = `gidx_`_lv''
                        local _mrow = `cat_start_`i'' + (`_lo' - 1) * `ngout' + `_gi' - 1
                        local _cnt = `catmat'[`_mrow', 5]
                        local _sc_rawcnt = `_cnt'
                        local _grpN = `catmat'[`_mrow', 6]
                        local _num = `catmat'[`_mrow', 7]
                        if "`catrowperc'" == "" local _den = `catmat'[`_mrow', 8]
                        else local _den = `catmat'[`_mrow', 9]
                        // Weighted display: effective count (weighted % x group N)
                        // for an internally consistent n (%). col 8 is the column
                        // weighted denom regardless of catrowperc.
                        if `has_wt' {
                            local _gw = `catmat'[`_mrow', 8]
                            if `_gw' > 0 & `_gw' < . & !missing(`_num') ///
                                local _cnt = (`_num' / `_gw') * `_grpN'
                        }
                        if `_den' <= 0 | `_den' >= . local _pct = .
                        else local _pct = 100 * `_num' / `_den'
                        local _pfmt `"`fmt1'"'
                        if "`fmt1_`i''" == "" {
                            if "`percformat'" != "" local _pfmt "`percformat'"
                            else if `_den' < 100 local _pfmt "%3.0f"
                            else local _pfmt "%5.1f"
                        }
                        local _perc ""
                        if `_pct' < . {
                            _tabtools_fmt_pct, value(`_pct') format(`_pfmt')
                            local _perc `"`r(text)'"'
                            if "`nospacelowpercent'" == "" & "`extraspace'" == "" & `_pct' < 10 & !inlist("`_perc'", "10", "10.0", "10.00") {
                                local _perc = " " + "`_perc'"
                            }
                            if "`nospacelowpercent'" == "" & "`extraspace'" != "" & `_pct' < 10 & !inlist("`_perc'", "10", "10.0", "10.00") {
                                local _perc = "  " + "`_perc'"
                            }
                            local _perc = "`_perc'" + `"`percsign'"'
                        }
                        local _sc_code 0
                        if `_smallcells_active' local _sc_code = `sc_catmask'[`_mrow', 1]
                        if `_sc_code' > 0 {
                            _tabtools_smallcells_render, value(`_sc_rawcnt') mask(`_sc_code') ///
                                smallcells(`smallcells') format(`nformat')
                            local _cell `"`r(display)'"'
                            local _cola `"`r(display)'"'
                            local _colb ""
                            quietly replace `stub'`_lv' = `"`_cell'"' in `row'
                            quietly replace _columna_`_lv' = `"`_cola'"' in `row'
                            quietly replace _columnb_`_lv' = "" in `row'
                            quietly replace _scmask_`_lv' = `_sc_code' in `row'
                            continue
                        }
                        local _nstr = ustrregexra(string(`_cnt', "`nformat'"), "-(?=[0.,]+\z)", "")
                        if "`slashN'" == "slashN" {
                            local _sc_dcode 0
                            if `_smallcells_active' {
                                if "`catrowperc'" == "" local _sc_dcode = `sc_denmask'[`i', `_gi']
                                else {
                                    local _sc_rowmat `"`sc_rowmask_`i''"'
                                    local _sc_dcode = `_sc_rowmat'[`_lo', 1]
                                }
                            }
                            if "`catrowperc'" == "" local _sc_den = `_grpN'
                            else if `has_wt' {
                                local _sc_den = 0
                                forvalues _gj = 1/`groupcount' {
                                    local _mrj = `cat_start_`i'' + (`_lo' - 1) * `ngout' + `_gj' - 1
                                    local _gwj = `catmat'[`_mrj', 8]
                                    local _numj = `catmat'[`_mrj', 7]
                                    local _gnj = `catmat'[`_mrj', 6]
                                    if `_gwj' > 0 & `_gwj' < . & !missing(`_numj') {
                                        local _sc_den = `_sc_den' + (`_numj' / `_gwj') * `_gnj'
                                    }
                                }
                            }
                            else local _sc_den = `_den'
                            if `_sc_dcode' > 0 {
                                _tabtools_smallcells_render, value(`_sc_den') mask(`_sc_dcode') ///
                                    smallcells(`smallcells') format(`nformat')
                                local _sc_denstr `"`r(display)'"'
                                quietly replace _scmask_`_lv' = `_sc_dcode' in `row'
                            }
                            else local _sc_denstr = ustrregexra(string(`_sc_den', "`nformat'"), "-(?=[0.,]+\z)", "")
                            local _nstr = "`_nstr'" + "/" + "`_sc_denstr'"
                        }
                        * See the companion note above: a published percentage
                        * releases the denominator the engine models as free, so
                        * a protected block publishes counts only.
                        local _sc_pct_blocked 0
                        if `_smallcells_active' {
                            if `sc_derived'[`i', 1] == 1 {
                                local _sc_pct_blocked 1
                                local _perc ""
                            }
                        }
                        if "`percent_n'" == "" & "`percent'" == "" {
                            local _cola `"`_nstr'"'
                            local _colb = cond(`"`_perc'"' != "", "(`_perc')", "")
                            if `_sc_pct_blocked' local _colb ""
                        }
                        else {
                            local _cola `"`_perc'"'
                            local _colb ""
                            if `_sc_pct_blocked' local _cola `"`_nstr'"'
                        }
                        if "`percent_n'" == "percent_n" & "`percent'" == "" & !`_sc_pct_blocked' {
                            if `"`_perc'"' != "" local _colb "(`_nstr')"
                            else local _cola `"`_nstr'"'
                        }
                        * Only separate the two components when there IS a second
                        * component: percent-only cells otherwise end in a literal
                        * trailing space ("60 ") that reaches every flat sink.
                        local _cell = `"`_cola'"'
                        if `"`_colb'"' != "" local _cell = `"`_cola' "' + `"`_colb'"'
                        quietly replace `stub'`_lv' = `"`_cell'"' in `row'
                        quietly replace _columna_`_lv' = `"`_cola'"' in `row'
                        quietly replace _columnb_`_lv' = `"`_colb'"' in `row'
                    }
                }
                local ++sortorder
            }
        }

        capture confirm new frame `frame'
        if _rc {
            display as error "internal result frame `frame' already exists"
            exit 110
        }
        frame put *, into(`frame')
        restore
        local _restore_needed 0

        return local frame "`frame'"
        return local levels "`group_levels'"
        return local output_levels "`output_levels'"
        return scalar nvars = `nvars'
        return scalar groups = `groupcount'
        return scalar has_wt = `has_wt'
        return scalar has_cat = `any_cat'
        return scalar has_bin = `any_bin'
        return scalar has_contn = `any_contn'
        return scalar has_contln = `any_contln'
        return scalar has_conts = `any_conts'
        return scalar used_ttest = `_used_ttest'
        return scalar used_anova = `_used_anova'
        return scalar used_wilcoxon = `_used_wilcoxon'
        return scalar used_kwallis = `_used_kw'
        return scalar used_chi2 = `_used_chi2'
        return scalar used_fisher = `_used_fisher'
        if `_smallcells_active' {
            return scalar smallcells = `smallcells'
            return matrix sample_mask = `sc_samplemask'
            return matrix continuous_mask = `sc_contmask'
            return matrix categorical_mask = `sc_catmask'
            return matrix missing_mask = `sc_missmask'
            return matrix denominator_mask = `sc_denmask'
            return matrix derived_mask = `sc_derived'
        }
        else {
            return matrix sample = `sample'
            return matrix continuous_n = `contnmat'
            return matrix continuous_a = `contamat'
            return matrix continuous_b = `contbmat'
            return matrix continuous_c = `contcmat'
            return matrix categorical = `catmat'
        }
        return local varlist "`=strtrim("`processed_varlist'")'"
    }
    local rc = _rc
    if `_restore_needed' capture restore
    foreach _el of local _coll_enc_labels {
        capture label drop `_el'
        local _el_rc = _rc
    }
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
end

capture mata: mata drop _t1tcfc_group_index()
capture mata: mata drop _t1tcfc_level_index()
capture mata: mata drop _t1tcfc_wscale()
capture mata: mata drop _t1tcfc_ess()
capture mata: mata drop _t1tcfc_wquantile()
capture mata: mata drop _t1tcfc_cat_smd()
capture mata: mata drop _t1tcfc_smd_wmv()
capture mata: mata drop _t1tcfc_smd_multi()
capture mata: mata drop _t1tcfc_collect_mata()

mata:
real scalar _t1tcfc_group_index(real scalar value, real colvector levels)
{
    real scalar i

    for (i = 1; i <= rows(levels); i++) {
        if (value == levels[i]) return(i)
    }
    return(.)
}

real scalar _t1tcfc_level_index(real scalar value, real colvector levels)
{
    real scalar i

    for (i = 1; i <= rows(levels); i++) {
        if ((value >= . & levels[i] >= .) | value == levels[i]) return(i)
    }
    return(.)
}

// Power of two c with max(w)/c <= 2 (2^1023 is already a missing value in
// Stata, so the exponent stops at 1022). Weighted means, variances, quantiles,
// shares and the ESS are invariant to the scale of the weights, and dividing
// by a power of two is exact (short of underflow for a weight below about
// 1e-308 of the largest), so w/c reproduces the ratios while keeping weighted
// sums, products and squares inside the double range.
// Callers use it only as a fallback after an unscaled sum overflows.
real scalar _t1tcfc_wscale(real colvector w)
{
    real scalar m, k

    if (rows(w) == 0) return(1)
    m = max(w)
    if (m >= . | m <= 0) return(1)
    k = ceil(ln(m) / ln(2))
    if (k > 1022) k = 1022
    if (k < -1021) k = -1021
    return(2^k)
}

// Kish effective sample size (sum w)^2 / sum w^2 from rescaled weights.
real scalar _t1tcfc_ess(real colvector w)
{
    real colvector ws
    real scalar s1, s2

    if (rows(w) == 0) return(.)
    ws = w / _t1tcfc_wscale(w)
    s1 = sum(ws)
    s2 = sum(ws :* ws)
    if (s2 <= 0 | s2 >= . | s1 >= .) return(.)
    return(s1 * (s1 / s2))
}

real scalar _t1tcfc_wquantile(real colvector x, real colvector w, real scalar p)
{
    real colvector keep, ord, xs, ws
    real scalar i, target, running, total, tol

    if (rows(x) == 0) return(.)
    keep = selectindex(w :> 0)
    if (rows(keep) == 0) return(.)
    x = x[keep]
    w = w[keep]
    ord = order(x, 1)
    xs = x[ord]
    ws = w[ord]
    total = sum(ws)
    // An overflowing total would make the target missing and stop the walk
    // at the second record; rescale the weights instead.
    if (total >= .) {
        ws = ws / _t1tcfc_wscale(ws)
        total = sum(ws)
    }
    if (total <= 0 | total >= .) return(.)
    // A total below 1 is rescaled the same way: the tolerance's absolute
    // floor of 1e-10 exceeds every step of the walk when the weights are
    // tiny (all 1e-12), so the first record matched every target and each
    // quartile became the mean of the two smallest values. Dividing by a
    // power of two is exact; totals of 1 and more walk as before.
    if (total < 1) {
        ws = ws / _t1tcfc_wscale(ws)
        total = sum(ws)
    }
    target = p * total
    tol = 1e-10 * max((1, total))
    running = 0
    for (i = 1; i <= rows(xs); i++) {
        running = running + ws[i]
        if (abs(running - target) <= tol) {
            if (i < rows(xs)) return((xs[i] + xs[i + 1]) / 2)
            return(xs[i])
        }
        if (running > target) return(xs[i])
    }
    return(xs[rows(xs)])
}

real scalar _t1tcfc_cat_smd(real rowvector p1, real rowvector p2)
{
    real scalar dims, distance2
    real rowvector delta
    real matrix pooled_cov

    dims = cols(p1)
    if (dims < 1 | cols(p2) != dims) return(.)
    if (any(p1 :>= .) | any(p2 :>= .)) return(.)
    if (any(p1 :< 0) | any(p2 :< 0)) return(.)

    pooled_cov = ((diag(p1') - p1' * p1) +
                  (diag(p2') - p2' * p2)) / 2
    if (rank(pooled_cov) < dims) return(.)

    delta = p1 - p2
    distance2 = delta * invsym(pooled_cov) * delta'
    if (distance2 < 0 & distance2 > -1e-12) distance2 = 0
    if (distance2 < 0 | distance2 >= .) return(.)
    return(sqrt(distance2))
}

// Weighted mean and variance as the pair SMD forms them: summarize with
// [aw] (kind 1: n/(sum w (n - 1)) * SS), [fw] (kind 2: SS/(sum w - 1)),
// or unweighted (kind 0: SS/(n - 1)). Variance is missing when undefined.
real rowvector _t1tcfc_smd_wmv(real colvector y, real colvector w,
                               real scalar kind)
{
    real scalar n, sw, m, ss, v

    n = rows(y)
    if (n == 0) return((., .))
    sw = quadsum(w)
    if (sw <= 0 | sw >= .) return((., .))
    m = quadsum(w :* y) / sw
    ss = quadsum(w :* (y :- m):^2)
    if (kind == 2) v = (sw > 1 ? ss / (sw - 1) : .)
    else v = (n > 1 ? n / (sw * (n - 1)) * ss : .)
    return((m, v))
}

// Multi-group balance statistic for one variable (smdtype population or
// maxpair). selname marks the analysed records (in sample, by() and the
// variable nonmissing). kind: 0 unweighted, 1 wt() analytic, 2 fweight.
// cls: 0 continuous (values already on the analysis scale, log for
// contln), 1 binary 0/1, 2 categorical. pop: 1 population SB, 0 maxpair.
//
// population (McCaffrey et al. 2013, sec. 4.1.2 eq. 5; sec. 4.2 takes the
// max over groups): max_g |m_g - m_pop| / sd_pop. Group means carry the
// weights; the pooled reference is unweighted under wt() and frequency
// weighted under fweight (records replicated). Continuous sd_pop uses
// n - 1; binary sqrt(p(1 - p)); categorical takes the largest per-level
// value with sqrt(p_l(1 - p_l)), as twang 2.6.2 ps.summary.new2() does per
// factor level.
//
// maxpair (Lopez and Gutman 2017, eq. 27): max over pairs of |m_a - m_b|
// divided by one denominator shared by every pair, sqrt(mean_g var_g)
// (cobalt 4.6.3 s.d.denom = "pooled"); binary var_g = p_g(1 - p_g).
// Categorical: Yang-Dalton (2012) eq. 2 with S averaged over all K
// groups -- a tabtools extension with no published source; it reduces to
// Yang-Dalton for K = 2 and to the binary form for a two-level variable.
// Any group with no usable records (or an undefined variance) gives
// missing, never a statistic over fewer groups.
real scalar _t1tcfc_smd_multi(string scalar yname, string scalar gname,
                              string scalar wname, string scalar selname,
                              string scalar levels_string, real scalar kind,
                              real scalar cls, real scalar pop)
{
    real colvector y, g, w, wpop, idx, yl, pp, den, d
    real rowvector lv, mv, m, v
    real matrix pg, pk, S, Sinv
    real scalar G, L, k, a, b, out, val, popm, popv, dd

    lv = strtoreal(tokens(levels_string))
    G = cols(lv)
    if (G < 2) return(.)
    y = st_data(., yname, selname)
    g = st_data(., gname, selname)
    if (wname != "") w = st_data(., wname, selname)
    else w = J(rows(y), 1, 1)
    if (kind == 0) w = J(rows(y), 1, 1)
    wpop = (kind == 2 ? w : J(rows(y), 1, 1))
    for (k = 1; k <= G; k++) {
        if (!any(g :== lv[k])) return(.)
    }

    out = .
    if (cls == 0 | cls == 1) {
        m = J(1, G, .)
        v = J(1, G, .)
        for (k = 1; k <= G; k++) {
            idx = selectindex(g :== lv[k])
            mv = _t1tcfc_smd_wmv(y[idx], w[idx], kind)
            m[k] = mv[1]
            v[k] = mv[2]
        }
        if (hasmissing(m)) return(.)
        if (pop) {
            mv = _t1tcfc_smd_wmv(y, wpop, (kind == 2 ? 2 : 0))
            popm = mv[1]
            popv = mv[2]
            dd = (cls == 1 ? sqrt(popm * (1 - popm)) : sqrt(popv))
            if (dd > 0 & dd < .) out = max(abs(m :- popm)) / dd
        }
        else {
            if (cls == 1) v = m :* (1 :- m)
            if (hasmissing(v)) return(.)
            dd = sqrt(mean(v'))
            if (dd > 0 & dd < .) out = (max(m) - min(m)) / dd
        }
    }
    else {
        yl = uniqrows(y)
        L = rows(yl)
        if (L < 2) return(.)
        pg = J(L, G, .)
        for (k = 1; k <= G; k++) {
            idx = selectindex(g :== lv[k])
            for (a = 1; a <= L; a++) {
                pg[a, k] = quadsum(w[idx] :* (y[idx] :== yl[a])) / quadsum(w[idx])
            }
        }
        if (hasmissing(pg)) return(.)
        if (pop) {
            pp = J(L, 1, .)
            for (a = 1; a <= L; a++) {
                pp[a] = quadsum(wpop :* (y :== yl[a])) / quadsum(wpop)
            }
            den = sqrt(pp :* (1 :- pp))
            if (any(den :<= 0) | hasmissing(den)) return(.)
            out = max(abs(pg :- pp) :/ den)
        }
        else {
            pk = pg[|1, 1 \ L - 1, G|]
            S = J(L - 1, L - 1, 0)
            for (k = 1; k <= G; k++) {
                S = S + diag(pk[., k]) - pk[., k] * pk[., k]'
            }
            S = S / G
            if (rank(S) < L - 1) return(.)
            Sinv = invsym(S)
            for (a = 1; a < G; a++) {
                for (b = a + 1; b <= G; b++) {
                    d = pk[., a] - pk[., b]
                    val = d' * Sinv * d
                    if (val < 0 & val > -1e-12) val = 0
                    if (val < 0 | val >= .) return(.)
                    val = sqrt(val)
                    if (out >= . | val > out) out = val
                }
            }
        }
    }
    if (out >= .) return(.)
    return(out)
}

void _t1tcfc_collect_mata(
    string scalar touse_name,
    string scalar group_name,
    string scalar varlist,
    string scalar typelist,
    string scalar levels_string,
    string scalar fweight_name,
    string scalar wt_name,
    real scalar has_fw,
    real scalar has_wt,
    real scalar include_total,
    real scalar include_missing,
    real scalar total_code,
    string scalar sample_name,
    string scalar contn_name,
    string scalar conta_name,
    string scalar contb_name,
    string scalar contc_name,
    string scalar cat_name)
{
    real colvector touse, group, group_levels, xvals, wvals, dvals, yvals, mask
    real colvector base_mask, level_mask
    real colvector xcol, gid
    real colvector stat_source, disp_source
    real colvector fw, wt
    real matrix X
    string rowvector vars, types
    real matrix sample, cont_n, cont_a, cont_b, cont_c, cat, block
    real matrix cell_disp, cell_w, group_disp, group_w
    real colvector levels, rawlevels, rowden
    real scalar n, nv, ng, ngout, i, j, g, gi, li, L, is_cont, is_cat
    real scalar dispw, mean, var, ss, denom, ess
    real scalar swg, sxg, sx2g, wdevsum, ovf, nobsg, brow, pass
    real colvector wprod, wprod2, wsrc, wdev, wdev2

    st_view(touse, ., touse_name)
    st_view(group, ., group_name)
    vars = tokens(varlist)
    types = tokens(typelist)
    nv = cols(vars)
    st_view(X, ., vars)

    if (has_fw) st_view(fw, ., fweight_name)
    else fw = J(rows(group), 1, 1)
    if (has_wt) st_view(wt, ., wt_name)
    else wt = J(rows(group), 1, 1)
    if (has_wt) {
        stat_source = wt
        disp_source = J(rows(group), 1, 1)
    }
    else if (has_fw) {
        stat_source = fw
        disp_source = fw
    }
    else {
        stat_source = J(rows(group), 1, 1)
        disp_source = stat_source
    }

    group_levels = strtoreal(tokens(levels_string))'
    ng = rows(group_levels)
    ngout = ng + include_total
    n = rows(group)
    gid = J(n, 1, .)
    for (i = 1; i <= n; i++) {
        if (touse[i] == 0 | group[i] >= .) continue
        gid[i] = _t1tcfc_group_index(group[i], group_levels)
    }

    sample = J(ngout, 5, .)
    for (g = 1; g <= ng; g++) {
        sample[g, 1] = g
        sample[g, 2] = group_levels[g]
        sample[g, 3] = 0
        sample[g, 4] = 0
        sample[g, 5] = (has_wt ? 0 : .)
    }
    if (include_total) {
        sample[ngout, 1] = ngout
        sample[ngout, 2] = total_code
        sample[ngout, 3] = 0
        sample[ngout, 4] = 0
        sample[ngout, 5] = (has_wt ? 0 : .)
    }

    for (i = 1; i <= n; i++) {
        gi = gid[i]
        if (gi >= .) continue
        dispw = disp_source[i]
        sample[gi, 3] = sample[gi, 3] + dispw
        if (has_wt) {
            sample[gi, 4] = sample[gi, 4] + wt[i]
            // An overflowed sum of squares stays missing; it must not restart
            sample[gi, 5] = sample[gi, 5] + wt[i] * wt[i]
        }
        if (include_total) {
            sample[ngout, 3] = sample[ngout, 3] + dispw
            if (has_wt) {
                sample[ngout, 4] = sample[ngout, 4] + wt[i]
                sample[ngout, 5] = sample[ngout, 5] + wt[i] * wt[i]
            }
        }
    }
    if (has_wt) {
        for (g = 1; g <= ngout; g++) {
            ess = .
            if (sample[g, 5] > 0 & sample[g, 5] < . & sample[g, 4] < .) {
                ess = sample[g, 4]^2 / sample[g, 5]
                // (sum w)^2 alone can overflow while the ratio is finite
                if (ess >= .) ess = sample[g, 4] * (sample[g, 4] / sample[g, 5])
            }
            // A weighted sum overflowed: recompute from rescaled weights
            if (ess >= .) {
                if (g <= ng) ess = _t1tcfc_ess(select(wt, gid :== g))
                else ess = _t1tcfc_ess(select(wt, gid :< .))
            }
            sample[g, 5] = ess
        }
    }

    cont_n = J(nv, ngout, .)
    cont_a = J(nv, ngout, .)
    cont_b = J(nv, ngout, .)
    cont_c = J(nv, ngout, .)

    for (j = 1; j <= nv; j++) {
        is_cont = (types[j] == "contn" | types[j] == "contln" | types[j] == "conts")
        if (!is_cont) continue

        xcol = X[, j]
        if (types[j] == "conts") {
            for (g = 1; g <= ngout; g++) {
                mask = (gid :< .) :& (xcol :< .) :& (stat_source :> 0)
                if (g <= ng) mask = mask :& (gid :== g)
                if (sum(mask) > 0) {
                    xvals = select(xcol, mask)
                    wvals = select(stat_source, mask)
                    cont_n[j, g] = sum(select(disp_source, mask))
                    cont_a[j, g] = _t1tcfc_wquantile(xvals, wvals, .50)
                    cont_b[j, g] = _t1tcfc_wquantile(xvals, wvals, .25)
                    cont_c[j, g] = _t1tcfc_wquantile(xvals, wvals, .75)
                }
            }
            continue
        }

        for (g = 1; g <= ngout; g++) {
            mask = (gid :< .) :& (xcol :< .) :& (stat_source :> 0)
            if (types[j] == "contln") mask = mask :& (xcol :> 0)
            if (g <= ng) mask = mask :& (gid :== g)
            nobsg = sum(mask)
            if (nobsg == 0) continue
            xvals = select(xcol, mask)
            yvals = (types[j] == "contln" ? log(xvals) : xvals)
            wvals = select(stat_source, mask)
            dvals = select(disp_source, mask)
            cont_n[j, g] = sum(dvals)
            swg = sum(wvals)
            wprod = wvals :* yvals
            wprod2 = wvals :* (yvals:^2)
            // Mata's sum() skips missing elements, so an overflowing product
            // would silently drop out of the sum. Probability weights are
            // scale-free: rescale them when a sum or product overflows (a sum
            // of finite products can overflow on its own: x near 3000 with
            // weights near 1e300), and let a sum that still contains a
            // missing product be missing.
            ovf = (swg >= . | hasmissing(wprod) | hasmissing(wprod2))
            if (!ovf) ovf = (sum(wprod) >= . | sum(wprod2) >= .)
            if (has_wt & ovf) {
                wvals = wvals / _t1tcfc_wscale(wvals)
                swg = sum(wvals)
                wprod = wvals :* yvals
                wprod2 = wvals :* (yvals:^2)
            }
            if (swg <= 0) continue
            sxg = (hasmissing(wprod) ? . : sum(wprod))
            sx2g = (hasmissing(wprod2) ? . : sum(wprod2))
            mean = sxg / swg
            // F05 (codex audit 2026-09-27): the sum of squares is taken about
            // the mean (corrected two-pass), not as sx2 - sx^2/sw, whose two
            // nearly equal raw moments cancelled a finite SD to zero or
            // missing once the values sat far from zero. The raw-moment sum
            // sx2g still decides overflow exactly as before.
            ss = .
            if (mean < . & sx2g < .) {
                wdev = wvals :* (yvals :- mean)
                wdev2 = wdev :* (yvals :- mean)
                if (!hasmissing(wdev2)) {
                    // s^2 overflows to missing once |s| > ~1.3e154 although
                    // s * (s / swg) stays finite (rescaled huge weights)
                    wdevsum = sum(wdev)
                    ss = sum(wdev2) - wdevsum * (wdevsum / swg)
                }
            }
            if (ss < 0 & ss > -1e-8) ss = 0
            var = .
            if (has_wt) {
                if (nobsg > 1) {
                    var = (nobsg / (swg * (nobsg - 1))) * ss
                    // swg * (n - 1) alone can overflow while the ratio is finite
                    if (var >= . & ss < . & swg < .) var = (nobsg / (nobsg - 1)) / swg * ss
                }
            }
            else {
                if (swg > 1) var = ss / (swg - 1)
            }
            if (types[j] == "contln") {
                cont_a[j, g] = exp(mean)
                if (var < .) cont_b[j, g] = exp(sqrt(var))
            }
            else {
                cont_a[j, g] = mean
                if (var < .) cont_b[j, g] = sqrt(var)
            }
        }
    }

    cat = J(0, 9, .)
    for (j = 1; j <= nv; j++) {
        is_cat = (types[j] == "cat" | types[j] == "cate" | types[j] == "bin" | types[j] == "bine")
        if (!is_cat) continue

        if (types[j] == "bin" | types[j] == "bine") {
            levels = 1
        }
        else {
            xcol = X[, j]
            mask = (gid :< .) :& (xcol :< .) :& (stat_source :> 0)
            if (sum(mask) > 0) rawlevels = select(X[, j], mask)
            else rawlevels = J(0, 1, .)
            if (rows(rawlevels) > 0) levels = uniqrows(sort(rawlevels, 1))
            else levels = J(0, 1, .)
            if (include_missing) {
                mask = (gid :< .) :& (xcol :>= .) :& (stat_source :> 0)
                if (sum(mask) > 0) levels = levels \ .
            }
        }
        xcol = X[, j]
        L = rows(levels)
        if (L == 0) continue
        if (types[j] == "bin" | types[j] == "bine") {
            base_mask = (gid :< .) :& (xcol :< .) :& (stat_source :> 0)
        }
        else if (include_missing) {
            base_mask = (gid :< .) :& (stat_source :> 0)
        }
        else {
            base_mask = (gid :< .) :& (xcol :< .) :& (stat_source :> 0)
        }

        // Pass 2 runs only when a weighted total overflowed on pass 1: the
        // shares and effective counts are ratios, so the weights are
        // rescaled rather than printing a raw count with no percentage.
        wsrc = stat_source
        for (pass = 1; pass <= 2; pass++) {
            cell_disp = J(L, ngout, 0)
            cell_w = J(L, ngout, 0)
            group_disp = J(1, ngout, 0)
            group_w = J(1, ngout, 0)

            for (g = 1; g <= ngout; g++) {
                mask = base_mask
                if (g <= ng) mask = mask :& (gid :== g)
                if (sum(mask) > 0) {
                    group_disp[1, g] = sum(select(disp_source, mask))
                    group_w[1, g] = sum(select(wsrc, mask))
                }
            }
            for (li = 1; li <= L; li++) {
                if (levels[li] >= .) level_mask = base_mask :& (xcol :>= .)
                else level_mask = base_mask :& (xcol :== levels[li])
                if (sum(level_mask) == 0) continue
                for (g = 1; g <= ngout; g++) {
                    mask = level_mask
                    if (g <= ng) mask = mask :& (gid :== g)
                    if (sum(mask) > 0) {
                        cell_disp[li, g] = sum(select(disp_source, mask))
                        cell_w[li, g] = sum(select(wsrc, mask))
                    }
                }
            }

            rowden = J(L, 1, 0)
            for (li = 1; li <= L; li++) {
                for (g = 1; g <= ng; g++) rowden[li] = rowden[li] + cell_w[li, g]
            }
            if (!has_wt | pass == 2) break
            if (!(hasmissing(group_w) | hasmissing(cell_w) | hasmissing(rowden))) break
            wsrc = stat_source / _t1tcfc_wscale(select(stat_source, base_mask))
        }
        block = J(L * ngout, 9, .)
        brow = 0
        for (li = 1; li <= L; li++) {
            for (g = 1; g <= ngout; g++) {
                denom = group_w[1, g]
                brow = brow + 1
                block[brow, .] = (j, levels[li], li, g, cell_disp[li, g], group_disp[1, g], cell_w[li, g], denom, rowden[li])
            }
        }
        cat = cat \ block
    }

    if (rows(cat) == 0) cat = J(1, 9, .)

    st_matrix(sample_name, sample)
    st_matrix(contn_name, cont_n)
    st_matrix(conta_name, cont_a)
    st_matrix(contb_name, cont_b)
    st_matrix(contc_name, cont_c)
    st_matrix(cat_name, cat)
}
end

* Folded from _desctab_misscell.ado (formerly a separately autoloaded helper; see tabtools 1.2.1 changelog)
* _desctab_misscell Version 1.2.0  2026/11/19
* Text of one desctab missingsummary cell in the level rows' cell format
* Author: Timothy P Copeland, Karolinska Institutet
* Program class: rclass

/*
count(#) missing observations over denom(#), the group N. The cell follows
the format of the level rows above it:
    default      n (pct)
    pctfirst(1)  pct (n)          (percent_n)
    pctonly(1)   pct              (percent; wins over percent_n, as in the
                                   level rows)
    slash(1)     n is printed as n/denom
    nhidden(1)   the count alone: a withheld N header would be released by
                 any percentage or n/N beside it
r(text) is the cell.
*/

capture program drop _desctab_misscell
program define _desctab_misscell, rclass
    version 17.0
    local _orig_varabbrev = c(varabbrev)
    set varabbrev off
    capture noisily {
        syntax , COUNT(real) DENOM(real) NFORMAT(string) PERCFORMAT(string) ///
            [PERCSIGN(string) PCTONLY(integer 0) PCTFIRST(integer 0) ///
            SLASH(integer 0) NHIDDEN(integer 0)]
        local _n = ustrregexra(string(`count', "`nformat'"), "-(?=[0.,]+\z)", "")
        if `nhidden' local _text `"`_n'"'
        else {
            _tabtools_fmt_pct, value(`count' / `denom' * 100) format(`percformat')
            local _pct `"`r(text)'`percsign'"'
            if `slash' local _n = "`_n'/" + ustrregexra(string(`denom', "`nformat'"), "-(?=[0.,]+\z)", "")
            if `pctonly' local _text `"`_pct'"'
            else if `pctfirst' local _text `"`_pct' (`_n')"'
            else local _text `"`_n' (`_pct')"'
        }
    }
    local rc = _rc
    set varabbrev `_orig_varabbrev'
    if `rc' exit `rc'
    return local text `"`_text'"'
end
