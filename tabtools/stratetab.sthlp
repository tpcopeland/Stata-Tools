{smcl}
{viewerjumpto "Syntax" "stratetab##syntax"}{...}
{viewerjumpto "Description" "stratetab##description"}{...}
{viewerjumpto "Options" "stratetab##options"}{...}
{viewerjumpto "Examples" "stratetab##examples"}{...}
{viewerjumpto "Remarks" "stratetab##remarks"}{...}
{viewerjumpto "Stored results" "stratetab##stored"}{...}
{viewerjumpto "Also see" "stratetab##alsosee"}{...}
{viewerjumpto "Author" "stratetab##author"}{...}
{vieweralsosee "tabtools" "help tabtools"}{...}
{vieweralsosee "survtab" "help survtab"}{...}
{vieweralsosee "effecttab" "help effecttab"}{...}
{vieweralsosee "strate" "help strate"}{...}
{title:Title}

{p2colset 5 19 21 2}{...}
{p2col:{cmd:stratetab} {hline 2}}Combine strate output files and export to Excel with outcomes as columns{p_end}
{p2colreset}{...}


{marker syntax}{...}
{title:Syntax}

{p 8 17 2}
{cmd:stratetab}{cmd:,} {opt using(filelist)} {opt outcomes(integer)}
[{opt xlsx(string)} {opt excel(string)} {opt sheet(string)} {opt title(string)}
{opt outlabels(string)} {opt outcomeid:s(string)} {opt explabels(string)} {opt digits(integer 1)}
{opt eventdigits(integer 0)} {opt pydigits(integer 0)} {opt unitlabel(string)} {opt ptu:nit(string)}
{opt pyscale(real 1)} {opt ratescale(real 1000)} {opt rateratio}
{opt ratio:digits(#)} {opt foot:note(string)} {opt open} {opt zebra}
{opt border:style(string)} {opt font(string)} {opt fontsize(#)} {opt headers:hade}
{opt headerc:olor(string)} {opt zebrac:olor(string)} {opt csv(string)}
{opt mark:down(filename)} {opt mdapp:end} {opt latex(filename)} {opt texapp:end} {opt texdocument} {opt texopts(string)}
{opt fra:me(name)} {opt l:evel(#)}
{opt cf:ormat(%fmt)} {opt sep(string)} {opt small:cells(#)} {opt nosmall:cells} {opt mask:text(string)}
{opt zero:exact} {opt zeroc:ells(dash|blank[, persontime])}]


{marker description}{...}
{title:Description}

{pstd}
{cmd:stratetab} combines pre-computed {helpb strate} output files and formats them with
outcomes as column groups and exposure variables as rows. The completed table
is displayed in the Results window and can also be exported to Excel, saved as
CSV, or stored in a Stata frame. Each outcome spans three columns: Events,
Person-Years, and Rate with its confidence interval at the resolved level
(95% by default, shown in the header as, for example, "Per 1,000 PY (95% CI)").

{pstd}
The command reads multiple .dta files produced by {helpb strate}, organized by
exposure type. Files should be listed in order: all outcomes for exposure 1,
then all outcomes for exposure 2, etc. For example, with 3 outcomes and 2
exposure types: {it:out1_exp1 out2_exp1 out3_exp1 out1_exp2 out2_exp2 out3_exp2}.

{pstd}
No dataset needs to be loaded before running {cmd:stratetab}; it reads the saved
{helpb strate} output files directly and restores the caller's data, including an
empty workspace, on exit.

{pstd}
{cmd:stratetab} cannot be combined with {cmd:by:}.


{marker options}{...}
{title:Options}

{dlgtab:Required}

{phang}
{opt using(filelist)} specifies the list of strate output files to combine. File
names should be space-separated without the .dta extension; enclose a name that
contains spaces in double quotes. Files must be ordered: all outcomes for
exposure 1, all outcomes for exposure 2, etc. A file saved by {cmd:strate}
without a grouping variable contributes a single row labeled {cmd:Overall}.

{phang}
{opt outcomes(integer)} specifies the number of distinct outcomes. The total number
of files must be divisible by this number.

{dlgtab:Optional}

{phang}
{opt xlsx(string)} specifies the Excel workbook name. Must include the .xlsx
extension. {opt excel()} is accepted as a synonym; giving the two different file
names is an error (r(198)). If omitted, {cmd:stratetab} can still display the table,
write {opt csv()} or {opt markdown()}, or populate {opt frame()}.

{phang}
{opt sheet(string)} specifies the Excel sheet name. Default is {bf:Results}. When
{opt sheet()} is given without {opt xlsx()}, the session workbook set by
{cmd:tabtools set workbook} receives the sheet (and a session Markdown file set
by {cmd:tabtools set markdown} receives the table when {opt markdown()} is not
given, and likewise a session LaTeX file set by {cmd:tabtools set latex} when
{opt latex()} is not given); the first write since {cmd:tabtools set workbook} starts that workbook
over, later writes add sheets. With no session workbook either, the log says
{cmd:(tabtools: sheet() ignored; no xlsx() and no session workbook)}.

{phang}
{opt title(string)} specifies title text that appears in row 1 of the output table.

{phang}
{opt outlabels(string)} specifies outcome labels separated by backslash
({bf:\}). The number of labels must match {opt outcomes()}. If not specified,
outcomes are labeled as "Outcome 1", "Outcome 2", etc.

{phang}
{opt outcomeids(string)} supplies unique, machine-readable outcome identities
separated by backslashes, in the same order as {opt outlabels()}. The number of
identities must match {opt outcomes()}, blanks and case-insensitive duplicates
are rejected, and the identities are stored in the output frame for safe
matching by {helpb hrcomptab}. When omitted, the displayed outcome labels are
used as identities.

{phang}
{opt explabels(string)} specifies exposure group labels separated by backslash
({bf:\}). The number of labels must match the number of exposure groups (total
files / outcomes). If not specified, exposures are labeled as "Exposure 1",
"Exposure 2", etc.

{phang}
{opt digits(integer 1)} specifies the number of decimal places for rates and
confidence intervals. Must be between 0 and 10. Default is 1. A nonzero rate or
confidence limit that rounds to 0 at the decimals shown (by {opt digits()} or a
fixed {opt cformat()}) would print as a zero it is not; {cmd:stratetab} counts
such numbers in a note after the table, suggesting more decimals or a larger rate
multiplier ({opt ratescale()}). The printed cells are unchanged.

{phang}
{opt cformat(%fmt)} applies a full Stata numeric display format to each rate
and both of its limits, for example {cmd:%9.1fc} for thousands separators. It
replaces {opt digits()}; giving both is an error, as are string and date
formats. A fixed format ({cmd:f} or {cmd:fc}) is applied to the value first
rounded at its decimals by {cmd:round()}, the same rule as {opt digits()}, so
2.25 prints as 2.3 in every column.

{phang}
{opt sep(string)} sets the separator between the two limits of the rate and
rate-ratio intervals; the default is {cmd:", "}. It reaches every output,
printed as typed: console, Excel, CSV, Markdown, and {opt frame()}; see {help tabtools##sep:interval separators}.

{phang}
{opt smallcells(#)} prints an event count from 1 to #-1 as {cmd:<}# and
withholds that cell's person-years and rate ({cmd:–}); with {opt rateratio},
a ratio whose numerator or reference count is masked is withheld too. Zero is
printed. Masking governs printed output only: {cmd:r(rates)} and
{cmd:r(ratios)} keep the numbers. Masking is primary only: with several
exposures over one sample, a masked count can be recovered from another
exposure's totals. Without this option, a session default set
with {cmd:tabtools set smallcells #} applies and is echoed in the
log; {opt nosmallcells} ignores that default. # is 3 or more, or 0 for
none: {cmd:smallcells(2)} would print {cmd:<2}, which identifies a count
of 1, and is an error (198).

{phang}
{opt masktext(string)} is printed in place of a masked event count, for
example {cmd:masktext("–")}; the default is {cmd:<}#. It requires a
small-cell threshold.

{phang}
{opt zerocells(dash|blank[, persontime])} prints a cell with no events with {cmd:–}
({cmd:dash}) or nothing ({cmd:blank}) in place of its event count and its
rate and interval; person-years are still shown unless the suboption
{cmd:persontime} is given, which withholds them the same way
({cmd:zerocells(dash, persontime)} prints {cmd:–} in all three
cells). {cmd:r(rates)} keeps the numbers.

{pstd}
A row with zero person-time ({cmd:_Y} = 0) has no computable rate. Its events,
person-years, and rate cells (and, with {opt rateratio}, its rate ratio,
including the {cmd:Ref.} of a reference row, which has no rate to compare
with) are left empty in every output, it is counted in {cmd:r(N_nopt)}, and
{cmd:r(rates)} holds a missing value for it. A row with events but zero
person-time is refused (r(459)), and so is a table in which no row has
person-time.

{phang}
{opt zeroexact} prints a zero-event cell whose source file carries no
interval (as {cmd:strate} saves it) with its exact Poisson limits
(0, -ln(alpha/2)/Y), the limits {cmd:ci means, poisson} reports for a zero
count, instead of {cmd:0.0 (–)}. The level comes from the file or {opt level()}.

{phang}
{opt eventdigits(integer 0)} specifies the number of decimal places for event
counts. Must be between 0 and 10. Default is 0.

{phang}
{opt pydigits(integer 0)} specifies the number of decimal places for
person-years. Must be between 0 and 10. Default is 0. Events,
person-years, rates, limits, and ratios all round an exact half upward, as
{cmd:round()} does; stored results keep the unrounded values.

{phang}
{opt unitlabel(string)} specifies the unit label for the rate column header. Default
is "1,000", producing "Per 1,000 PY (95% CI)" at the default level; the
interval label tracks the resolved level. Keep {opt unitlabel()} synchronized
with {opt ratescale()} so the displayed label matches the scaled rate values.

{phang}
{opt ptunit(string)} names the person-time unit in the headers. The default
headers are "Person-Years (PY)" and "Per 1,000 PY (95% CI)"; {cmd:ptunit(days)}
gives "Person-days" and "Per 1,000 person-days (95% CI)". It is a label
only; {opt pyscale()} and {opt ratescale()} change the numbers.

{phang}
{opt pyscale(real 1)} divides person-years values by the specified factor. Default
is 1 (no scaling). The factor must be positive and nonmissing.

{phang}
{opt ratescale(real 1000)} multiplies rate and confidence interval values by the
specified factor. Default is 1000, displaying rates per 1000 person-years. The
factor must be positive and nonmissing.

{pmore}
{opt ratescale()} and {opt pyscale()} assume the files were saved by
{cmd:strate} with its default {cmd:per(1)}. {cmd:strate, per(}{it:k}{cmd:)}
divides the saved {cmd:_Y} by {it:k} and multiplies {cmd:_Rate}, {cmd:_Lower},
and {cmd:_Upper} by {it:k}, and the saved file records nothing that identifies
{it:k}, so {cmd:stratetab} cannot detect it; with the defaults, a
{cmd:per(1000)} file shows rates 1,000 times too high and person-years in
thousands. For such files, pass {cmd:ratescale(}1000/{it:k}{cmd:)} and
{cmd:pyscale(}1/{it:k}{cmd:)}: a {cmd:per(1000)} file needs
{cmd:ratescale(1) pyscale(0.001)} to show rates per 1,000 person-years and
person-years in years.

{phang}
{opt level(#)} verifies confidence-level provenance in the saved
{cmd:strate, output()} files. When their interval variable labels identify a
level, all files must agree and an explicit {opt level()} must match. The
option is {it:required} whenever any source lacks that metadata --
including when every source lacks it -- and {cmd:stratetab} exits with error
459 otherwise rather than assuming 95%. Mixed known/unknown or conflicting
levels are rejected. The resolved level is shown in headers, returned in
{cmd:r(ci_level)}, and stored on a requested frame.

{phang2}{opt rateratio} adds an incidence rate ratio (IRR) column per outcome. Reference
group is the first exposure group (displays "Ref."). The returned
{cmd:r(ratios)} matrix has one row per non-reference exposure category and one
column per outcome. The interval is computed
by the log-normal (Wald) method at the resolved level, the same level used for
the rate intervals and returned in {cmd:r(ci_level)}: the interval is
exp(ln IRR +/- z*sqrt(1/D1 + 1/D0)), with D1 and D0 the events of the compared
and reference groups. Each log rate has variance 1/D, as for the log SMR in
Breslow and Day (1987, eq. 2.9); the two variances add because the groups are independent
samples, the form printed in the SAS/STAT 14.1 User's Guide, STDRATE procedure,
Details: Rate, "Confidence Interval for Rate Ratio Statistic"
({browse "https://support.sas.com/documentation/cdl/en/statug/68162/HTML/default/statug_stdrate_details01.htm"}). This is
not the exact conditional interval that {helpb ir} reports.{p_end}

{pstd}
The log-normal interval assumes independent, nonoverlapping rate
estimates. Use {opt rateratio} only when the compared exposure-group rates
meet that assumption.{p_end}

{phang2}{opt ratio:digits(#)} decimal places for rate ratios (default 2).{p_end}

{phang2}{opt foot:note(string)} adds a footnote row below the table in smaller italic font.{p_end}

{phang2}{opt open} opens the Excel file in the default application after
export. Requires {opt xlsx()} or {opt excel()}.{p_end}

{phang2}{opt zebra} applies alternating light gray row shading for readability.{p_end}

{phang2}{opt border:style(string)} specifies the border style: {cmd:default},
{cmd:thin}, {cmd:medium}, or {cmd:academic}.{p_end}

{phang2}{opt font(string)} sets the Excel font family. The default is Arial
unless a session default was set with {cmd:tabtools set font}.{p_end}

{phang2}{opt fontsize(#)} sets the Excel font size in points. The default is 10
unless a session default was set with {cmd:tabtools set fontsize}.{p_end}

{phang2}{opt headers:hade} applies a background fill to the header rows.{p_end}

{phang2}{opt headerc:olor(string)} specifies a custom header color as a
supported Stata color name or RGB triplet (e.g., "200 220 240"). It is applied
when header shading is active via {opt headershade}.{p_end}

{phang2}{opt zebrac:olor(string)} specifies a custom zebra stripe color as a supported Stata
color name or RGB triplet (e.g., "245 245 255"). It is applied when {opt zebra} is
active.{p_end}

{phang2}{opt csv(string)} exports the table data as CSV. The filename must end in {cmd:.csv} and
differ from the Excel and Markdown targets. It may be used with or without
{opt xlsx()}. The CSV mirrors the workbook with {opt title()} written as the first row and
{opt footnote()} as the last row, both in the first column and the table body
between them. With {opt xlsx()} and another output, the workbook is checked first
(Excel's size limits, that its directory exists, and that an existing file is
a workbook), so a workbook that cannot be written stops {cmd:stratetab} before any
requested file or frame is replaced; a {opt footnote()} paragraph longer than an
Excel cell's 32,767 characters is refused before anything is written.{p_end}

{phang2}{opt markdown(filename)} exports the rendered table as GitHub-Flavored
Markdown. It may be used with or without {opt xlsx()}. Markdown tables have
one header row, so the outcome and statistic headers are joined as
{it:outcome}{cmd::} {it:statistic} (for example, {cmd:CV Events: Events}).{p_end}

{phang2}{opt mdappend} appends the Markdown table to an existing file; requires
{opt markdown()}.{p_end}

{phang2}{opt latex(filename)} exports the rendered table as a LaTeX {cmd:table}
float; the file must end in {cmd:.tex} and needs
{cmd:\usepackage{c -(}booktabs{c )-}} in the document preamble. Both header rows are
kept: each outcome label is a column spanner over that outcome's columns, as
the workbook merges them, above the statistic row. An existing file is
replaced. It may be used with or without {opt xlsx()}.{p_end}

{phang2}{opt texappend} appends the LaTeX table to an existing file; requires
{opt latex()}.{p_end}

{phang2}{opt texdocument} writes {opt latex()} as a complete LaTeX document
({cmd:\documentclass{c -(}article{c )-}}, {cmd:\usepackage{c -(}booktabs{c )-}}, {cmd:\begin{c -(}document{c )-}}
... {cmd:\end{c -(}document{c )-}}) that compiles on its own. By default the file holds only
the table float, meant to be {cmd:\input} into a document. With {opt texappend}, a file
that ends in {cmd:\end{c -(}document{c )-}} receives the new table just before that line,
whether or not {opt texdocument} is given; {opt texappend} {opt texdocument} on an existing file
that is not a complete document is an error.{p_end}

{phang2}{opt texopts(string)} sets the layout of the LaTeX table; see {help tabtools##texopts:LaTeX layout} in
{help tabtools}.{p_end}

{phang2}{opt fra:me(name)} stores the output dataset in a named frame. Specify
{cmd:frame(name, replace)} to replace an existing frame. The frame is created
or replaced only after every requested export has succeeded.{p_end}


{marker examples}{...}
{title:Examples}

{pstd}
The examples below are workflow sketches. They assume you have already run
{helpb strate} with {cmd:output()} to create the named .dta files in the
current working directory. For a runnable public-data workflow, see
{help tabtools_tips:tabtools_tips}.{p_end}

{pstd}
{bf:Example 1: Two outcomes by antidepressant class}

{pstd}
Combine strate output for cardiovascular events and self-harm by SSRI/SNRI
exposure:

{phang2}{cmd:. stratetab, using(rate_ssri_cv rate_ssri_selfharm rate_snri_cv rate_snri_selfharm) ///}{p_end}
{phang3}{cmd:xlsx(rates.xlsx) outcomes(2) ///}{p_end}
{phang3}{cmd:outlabels(CV Event \ Self-Harm) ///}{p_end}
{phang3}{cmd:explabels(SSRI \ SNRI) ///}{p_end}
{phang3}{cmd:title("Incidence Rates per 1,000 Person-Years")}{p_end}

{pstd}
{bf:Example 2: Multiple exposure definitions}

{pstd}
Full table comparing time-varying and cumulative dose exposures:

{phang2}{cmd:. stratetab, using(cv_tv selfharm_tv ///}{p_end}
{phang3}{cmd:cv_dose selfharm_dose) ///}{p_end}
{phang3}{cmd:xlsx(rates.xlsx) outcomes(2) sheet(Rates) ///}{p_end}
{phang3}{cmd:title(Table 2. Unadjusted rates by antidepressant exposure) ///}{p_end}
{phang3}{cmd:outlabels(CV Event \ Self-Harm) ///}{p_end}
{phang3}{cmd:explabels(Time-Varying Class \ Cumulative Dose)}{p_end}

{pstd}
{bf:Example 3: Custom scaling}

{pstd}
Display rates per 100 person-years with person-years in 1000s:

{phang2}{cmd:. stratetab, using(rate_ssri_cv rate_ssri_selfharm rate_snri_cv rate_snri_selfharm) ///}{p_end}
{phang3}{cmd:xlsx(rates.xlsx) outcomes(2) ///}{p_end}
{phang3}{cmd:ratescale(100) unitlabel(100) pyscale(1000) ///}{p_end}
{phang3}{cmd:explabels(SSRI \ SNRI)}{p_end}

{pstd}
{bf:Example 4: Two decimal places for rates}

{phang2}{cmd:. stratetab, using(rate_ssri_cv rate_ssri_selfharm rate_snri_cv rate_snri_selfharm) ///}{p_end}
{phang3}{cmd:xlsx(rates.xlsx) outcomes(2) ///}{p_end}
{phang3}{cmd:outlabels(CV Event \ Self-Harm) explabels(SSRI \ SNRI) digits(2)}{p_end}


{marker remarks}{...}
{title:Remarks}

{pstd}
{bf:File ordering}

{pstd}
Files must be listed with all outcomes for exposure 1 first, then all outcomes
for exposure 2, etc. The order of outcomes within each exposure group
determines the column order in the output.

{pstd}
Within each exposure group, all outcome files must have the same category
labels. {cmd:stratetab} aligns later outcomes to the category labels from the first
outcome file for that exposure and rejects files with missing, duplicated, or
unmatched category labels. With a value label attached, each code that can
carry a Stata value label must have a nonblank label. Fractional codes and
codes outside the range of {cmd:long} use their numeric values.

{pstd}
When {opt rateratio} is specified, categories in exposures 2, 3, ... are matched to
exposure 1 by category label before IRRs are computed. If the category sets do
not match uniquely, the command exits with an error rather than comparing rows
by position.

{pstd}
For example, with 3 outcomes (O1, O2, O3) and 2 exposures (E1, E2), list files
as:

{phang2}O1_E1 O2_E1 O3_E1 O1_E2 O2_E2 O3_E2{p_end}

{pstd}
{bf:Label validation}

{pstd}
If {opt outlabels()} is specified, the number of labels must exactly match
{opt outcomes()}. If {opt explabels()} is specified, the number of labels must match the
number of exposure groups (total files / outcomes).


{marker stored}{...}
{title:Stored results}

{pstd}
{cmd:stratetab} stores the following in {cmd:r()}:

{synoptset 18 tabbed}{...}
{p2col 5 18 22 2: Scalars}{p_end}
{synopt:{cmd:r(N_rows)}}number of rows in the output table{p_end}
{synopt:{cmd:r(N_exposures)}}number of exposure groups{p_end}
{synopt:{cmd:r(N_outcomes)}}number of outcomes{p_end}
{synopt:{cmd:r(ci_level)}}confidence level carried by the source intervals{p_end}
{synopt:{cmd:r(smallcells)}}small-cell threshold applied (0 = none){p_end}
{synopt:{cmd:r(N_nopt)}}cells with zero person-time (no rate; printed empty){p_end}
{synopt:{cmd:r(markdown_rows)}}body rows written to Markdown{p_end}
{synopt:{cmd:r(markdown_cols)}}columns written to Markdown{p_end}
{synopt:{cmd:r(latex_rows)}}body rows written to LaTeX{p_end}
{synopt:{cmd:r(latex_cols)}}columns written to LaTeX{p_end}

{p2col 5 18 22 2: Matrices}{p_end}
{synopt:{cmd:r(rates)}}numeric incidence-rate matrix{p_end}
{synopt:{cmd:r(ratios)}}incidence rate ratio matrix; see {it:Options}{p_end}

{p2col 5 18 22 2: Macros}{p_end}
{synopt:{cmd:r(xlsx)}}Excel filename (if exported){p_end}
{synopt:{cmd:r(sheet)}}sheet name (if exported){p_end}
{synopt:{cmd:r(csv)}}CSV filename (if exported){p_end}
{synopt:{cmd:r(frame)}}frame name (when {cmd:frame()} specified){p_end}
{synopt:{cmd:r(outcome_ids)}}machine-readable outcome identities{p_end}
{synopt:{cmd:r(markdown)}}Markdown filename (if exported){p_end}
{synopt:{cmd:r(latex)}}LaTeX filename (if exported){p_end}
{synopt:{cmd:r(methods)}}methods paragraph with rate and CI provenance{p_end}


{marker references}{...}
{title:References}

{phang}
Breslow NE, Day NE. 1987. {it:Statistical Methods in Cancer Research, Volume II: The}
{it:Design and Analysis of Cohort Studies}. IARC Scientific Publications
No. 82. Lyon: International Agency for Research on Cancer.{p_end}


{marker author}{...}
{title:Author}

{pstd}Timothy P Copeland, Karolinska Institutet{p_end}

{marker alsosee}{...}
{title:Also see}

{psee}
{helpb tabtools}, {helpb survtab}, {helpb effecttab},
{helpb tabtools_tips}, {helpb strate}
{p_end}

{hline}
