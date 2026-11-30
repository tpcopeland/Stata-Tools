{smcl}
{viewerjumpto "Syntax" "crosstab##syntax"}{...}
{viewerjumpto "Description" "crosstab##description"}{...}
{viewerjumpto "Options" "crosstab##options"}{...}
{viewerjumpto "Examples" "crosstab##examples"}{...}
{viewerjumpto "Stored results" "crosstab##stored"}{...}
{viewerjumpto "Also see" "crosstab##alsosee"}{...}
{viewerjumpto "Author" "crosstab##author"}{...}
{vieweralsosee "tabtools" "help tabtools"}{...}
{vieweralsosee "tabulate twoway" "help tabulate twoway"}{...}
{title:Title}

{phang}
{bf:crosstab} {hline 2} Cross-tabulation table with association measures for Excel,
Markdown, and LaTeX export

{marker syntax}{title:Syntax}

{p 4 8 2}{cmd:crosstab} {it:rowvar} {it:colvar} [{it:if}] [{it:in}] {cmd:[fweight=}{it:exp}{cmd:]},
[{opt xlsx(filename)} {opt excel(filename)} {opt col:pct} {opt row:pct} {opt total:pct}
{opt or} {opt rr} {opt rd} {opt tr:end} {opt coch:ran} {opt ex:act} {opt fi:sher}
{opt lab:el} {opt mis:sing} {opt smallc:ells(#[, primary])} {opt nosmallc:ells} {opt l:evel(#)}
{opt dig:its(#)}
{opt sheet(string)} {opt title(string)} {opt foot:note(string)}
{opt font(string)} {opt fontsize(#)} {opt border:style(string)} {opt bold:p(#)} {opt zebra}
{opt headers:hade} {opt headerc:olor(string)} {opt zebrac:olor(string)}
{opt csv(filename)} {opt mark:down(filename)} {opt mdapp:end} {opt latex(filename)} {opt texapp:end} {opt texdocument} {opt texopts(string)}
{opt fra:me(name)} {opt open}]{p_end}

{marker description}{title:Description}

{pstd}{cmd:crosstab} generates a formatted cross-tabulation table with
frequencies, percentages, and association measures (OR, RR, RD). {it:rowvar}
and {it:colvar} must be numeric categorical variables. The command supports
Pearson's chi-squared test, Fisher's exact test (auto-selected when any
expected cell count is below 5), and a Spearman rank-correlation trend test.
If an auto-selected Fisher's exact test cannot be computed for the table
({cmd:tabulate} stops with a memory or margin-size error, as on larger r x c
tables), Pearson's chi-squared test is reported instead and the test row and
{cmd:r(methods)} say so; an explicit {opt exact} or {opt fisher} request that
cannot be computed is an error. A table whose row or column variable has a
single level has no test of association: the test row reads "No test of
association", {cmd:r(chi2)} and {cmd:r(p)} are not stored, and
{cmd:r(methods)} states that no test was performed. Test and trend
p-values print by the package rule shared with {helpb regtab}: {cmd:< 0.001}
below 0.001, three decimals below 0.10, two decimals from 0.10, and
{cmd:> 0.99} above 0.99.{p_end}

{marker options}{title:Options}

{synoptset 20 tabbed}{...}
{synoptline}
{syntab:Percentages}
{synopt:{opt col:pct}}column percentages (default){p_end}
{synopt:{opt row:pct}}row percentages; see exclusivity rules below{p_end}
{synopt:{opt total:pct}}total percentages; see exclusivity rules below{p_end}
{syntab:Association measures}
{synopt:{opt or}}odds ratio with CI; requires a 2x2 table{p_end}
{synopt:{opt rr}}risk ratio with CI; requires a 2x2 table{p_end}
{synopt:{opt rd}}risk difference with CI; requires a 2x2 table{p_end}
{synopt:{opt tr:end}}Spearman trend test across ordered columns{p_end}
{synopt:{opt coch:ran}}Cochran-Armitage trend test for a binary rowvar{p_end}
{syntab:Tests}
{synopt:{opt ex:act}}force Fisher's exact test{p_end}
{synopt:{opt fi:sher}}force Fisher's exact test (synonym for {opt exact}){p_end}
{syntab:Content}
{synopt:{opt lab:el}}use value labels for row and column headers{p_end}
{synopt:{opt mis:sing}}treat missing values as a category{p_end}
{synopt:{opt smallc:ells(#[, primary])}}protect sparse counts{p_end}
{synopt:{opt nosmallc:ells}}ignore a session {cmd:tabtools set smallcells} default{p_end}
{synopt:{opt level(#)}}set the confidence level; default is {cmd:c(level)}{p_end}
{synopt:{opt dig:its(#)}}set decimals for percentages and measures{p_end}
{syntab:Output}
{synopt:{opt sheet(string)}}Excel sheet name (default {cmd:"Crosstab"}){p_end}
{synopt:{opt title(string)}}title row in the exported table{p_end}
{synopt:{opt foot:note(string)}}add a footnote below the table{p_end}
{syntab:Formatting}
{synopt:{opt font(string)}}set the Excel font family{p_end}
{synopt:{opt fontsize(#)}}set the Excel font size in points{p_end}
{synopt:{opt border:style(string)}}border style: {cmd:default}, {cmd:thin}, {cmd:medium}, or {cmd:academic}{p_end}
{synopt:{opt bold:p(#)}}bold result rows below a p threshold{p_end}
{synopt:{opt zebra}}alternating row shading{p_end}
{synopt:{opt headers:hade}}shade the header row{p_end}
{synopt:{opt headerc:olor(string)}}set the header fill color{p_end}
{synopt:{opt zebrac:olor(string)}}set alternating-row fill color{p_end}
{synoptline}
{synopt:{opt xlsx(filename)}}export to Excel; filename must end in {cmd:.xlsx}{p_end}
{synopt:{opt excel(filename)}}synonym for {opt xlsx(filename)}; specify one, not both{p_end}
{synopt:{opt csv(filename)}}also export the output dataset as CSV{p_end}
{synopt:{opt markdown(filename)}}export as GitHub-Flavored Markdown{p_end}
{synopt:{opt mdappend}}append the Markdown table to an existing file{p_end}
{synopt:{opt latex(filename)}}export as a LaTeX (booktabs) table{p_end}
{synopt:{opt texapp:end}}append the LaTeX table to an existing file{p_end}
{synopt:{opt texdocument}}write a complete LaTeX document{p_end}
{synopt:{opt texopts(string)}}LaTeX layout sub-options{p_end}
{synopt:{opt fra:me(name)}}store output in a named Stata frame{p_end}
{synopt:{opt open}}open Excel output; requires {opt xlsx()} or {opt excel()}{p_end}

{pstd}{cmd:crosstab} supports {help weight:fweight}s only, written in the standard
form {cmd:[fweight=}{it:exp}{cmd:]}, where {it:exp} is a variable or expression
giving the integer frequency each observation represents (for example
{cmd:[fweight=count]}). When you request {opt or},
{opt rr}, or {opt rd}, the command internally recodes the first observed level
of {it:rowvar} and {it:colvar} to 0 and the second observed level to 1 before
calling Stata's {helpb cc} or {helpb cs}. The reported measures therefore
compare the second observed column level versus the first for the second
observed row level versus the first. Observed levels follow Stata's numeric
level order, not value-label display order; use the variable coding that
matches the direction you want to report. If a requested association measure or
its confidence interval is undefined, for example because a required 2x2 cell
count is zero, {cmd:crosstab} exits with an error instead of silently omitting
the measure or printing a missing limit. A column with no events gives a risk
ratio of 0 whose log-scale interval does not exist, so {opt rr} is refused for
it; {opt rd} alone is still reported.{p_end}

{phang}
{opt level(#)} sets the confidence level for requested {opt or}, {opt rr}, and
{opt rd} intervals. The default is {cmd:c(level)}; the resolved level is shown
in output, returned in {cmd:r(ci_level)}, and stored on a requested frame.{p_end}


{pstd}
{it:Detailed option contracts}{p_end}

{phang}
{opt bold:p(#)} bold test and trend rows when p-values fall below the threshold; must be between 0
and 1{p_end}

{phang}
{opt border:style(string)} border style: {cmd:default}, {cmd:thin}, {cmd:medium}, or {cmd:academic}{p_end}

{phang}
{opt coch:ran} Cochran-Armitage trend test for a binary {it:rowvar}; see
{help crosstab##trendnote:Trend tests}{p_end}

{phang}
{opt col:pct} column percentages (default); may not be combined with {opt rowpct} or {opt totalpct}{p_end}

{phang}
{opt csv(filename)} also export the output dataset as CSV. {it:filename} must end in {cmd:.csv} and differ from the
Excel, Markdown, and LaTeX targets. The CSV mirrors the
workbook with {opt title()} written as the first row and {opt footnote()} as
the last row, both in the first column and the table body between them.
With {opt xlsx()} and another output, the workbook is checked first (Excel's
size limits, that its directory exists, and that an existing file is a
workbook), so a workbook that cannot be written stops {cmd:crosstab} before any
requested file or frame is replaced; a {opt footnote()} longer than an Excel cell's 32,767
characters is refused before anything is written.{p_end}

{phang}
{opt dig:its(#)} decimal places for percentages and association measures
(default 1, range 0-6). A percentage above 0 and below 100 never prints as 0
or 100: where the format would round it there, it gains one decimal at a time,
up to two or the format's own decimals if more ({cmd:0.3}, {cmd:0.04},
{cmd:99.6}), and if it still reads 0 or 100 prints {cmd:<0.01} or {cmd:>99.99}
at that precision. A true 0 or 100 prints as before.{p_end}

{phang}
{opt ex:act} force Fisher's exact test{p_end}

{phang}
{opt excel(filename)} synonym for {opt xlsx(filename)}; specifying both is an error{p_end}

{phang}
{opt fi:sher} force Fisher's exact test (synonym for {opt exact}){p_end}

{phang}
{opt headerc:olor(string)} custom header color as a supported Stata color name or RGB triplet{p_end}

{phang}
{opt headers:hade} apply background fill to the header row{p_end}

{phang}
{opt lab:el} use value labels for row and column headers{p_end}

{phang}
{opt markdown(filename)} export the rendered table as GitHub-Flavored Markdown; may be combined with
Excel, CSV, and frame exports{p_end}

{phang}
{opt mdappend} append the Markdown table to an existing file; requires {opt markdown()}{p_end}

{phang}
{opt latex(filename)} export the rendered table as a LaTeX {cmd:table} float with {cmd:booktabs} rules; {it:filename} must end in
{cmd:.tex}, and an existing file is replaced. The file needs {cmd:\usepackage}{c -(}{cmd:booktabs}{c )-} in the
document preamble and nothing else. May be combined with Excel, CSV, Markdown, and frame exports. A table with many columns can run past the text width: set it in a smaller font or wrap it in {cmd:\resizebox}. The association-measure and test rows under the table carry text in their first column only and span the table width.{p_end}

{phang}
{opt texapp:end} append the LaTeX table to an existing file; requires {opt latex()}{p_end}

{phang}
{opt texdocument} writes {opt latex()} as a complete LaTeX document
({cmd:\documentclass{c -(}article{c )-}}, {cmd:\usepackage{c -(}booktabs{c )-}},
{cmd:\begin{c -(}document{c )-}} ... {cmd:\end{c -(}document{c )-}}) that compiles on its own.
By default the file holds only the table float, meant to be {cmd:\input} into a
document. With {opt texappend}, a file that ends in {cmd:\end{c -(}document{c )-}} receives
the new table just before that line, whether or not {opt texdocument} is given;
{opt texappend} {opt texdocument} on an existing file that is not a complete
document is an error.{p_end}

{phang}
{opt texopts(string)} sets the layout of the LaTeX table; see {help tabtools##texopts:LaTeX layout} in {help tabtools}.{p_end}

{phang}
{opt mis:sing} include observations with missing values as separate categories; system missing is
labelled {cmd:Missing}, while extended missing values remain distinct and are
labelled {cmd:Missing (.a)} through {cmd:Missing (.z)}.{p_end}

{phang}
{opt open} open the Excel file after export; requires {opt xlsx()} or {opt excel()}{p_end}

{phang}
{opt row:pct} row percentages; may not be combined with {opt colpct} or {opt totalpct}{p_end}

{phang}
{opt sheet(string)} Excel sheet name (default {cmd:"Crosstab"}). After
{cmd:tabtools set workbook} (or {cmd:markdown} or {cmd:latex}), a call that gives {opt sheet()} without
{opt xlsx()} (or {opt markdown()} or {opt latex()}) writes to the session target and says so in the log; see
{helpb tabtools}.{p_end}

{phang}
{opt smallc:ells(#[, primary])} protect exact counts below {it:#}; {it:#} must be an
integer of at least 3, and an empty {cmd:smallcells()} is an error, not a request for no
masking (that is {opt nosmallcells}). With {cmd:primary}, only printed counts from 1 to {it:#}-1 (cells and
margins) are masked, as {cmd:<#} without a percentage; no complementary cells are added and
tests and association measures are shown as computed. See
{help crosstab##smallcells:Small-cell disclosure control}. After {cmd:tabtools set smallcells},
a call without {opt smallcells()} uses the session default and says so in the log.{p_end}

{phang}
{opt nosmallc:ells} ignore a session {cmd:tabtools set smallcells} default for this call; may
not be combined with {opt smallcells()}.{p_end}

{phang}
{opt title(string)} title row in the exported table{p_end}

{phang}
{opt total:pct} total percentages; may not be combined with {opt colpct} or {opt rowpct}{p_end}

{phang}
{opt tr:end} Test for trend across ordered columns via Spearman rank correlation ( {it:fweight}s
honored).{p_end}

{phang}
{opt xlsx(filename)} export to Excel; filename must end in {cmd:.xlsx}{p_end}

{phang}
{opt zebra} alternating row shading{p_end}

{phang}
{opt zebrac:olor(string)} custom zebra color as a supported Stata color name or RGB triplet{p_end}


{phang}
{opt foot:note(string)} footnote row below the table. The literal token {cmd:\}, with a
space on each side, separates paragraphs, one row (Markdown: paragraph) each.{p_end}

{phang}
{opt fra:me(name[, replace])} store the output dataset in a named Stata frame; specify
{cmd:frame(name, replace)} to replace an existing frame{p_end}

{phang}
{opt font(string)} sets the Excel font family. The default is Arial unless a
session default was set with {cmd:tabtools set font}.{p_end}

{phang}
{opt fontsize(#)} sets the Excel font size in points, an integer from 1 through 72. The default is 10 unless
a session default was set with {cmd:tabtools set fontsize}.{p_end}

{marker smallcells}{title:Small-cell disclosure control}

{pstd}
{opt smallcells(#)} applies exact-disclosure protection to the two-way count
block and every released margin before display strings, tests, returns, or
exports are built. Positive counts below {it:#} are primary suppressions shown
as {cmd:<#}. Additional counts or margins are shown as {cmd:≥#} when needed to
prevent exact reconstruction. Structural zeros remain visible.{p_end}

{pstd}
{cmd:smallcells(}{it:#}{cmd:, primary)} protects printed counts only: a printed cell or
margin from 1 to {it:#}-1 is shown as {cmd:<#} without its percentage, and nothing else is
masked, so a masked count may be recoverable from its row or column total. The footnote
names the mode and {cmd:r(smallcells_mode)} is {cmd:primary}.{p_end}

{pstd}
After safety is certified, individually redundant complementary markers are
removed in a deterministic pass. Each remaining {cmd:≥#} is necessary in the
final protected table because revealing it would make at least one primary
count exact. The resulting set is irredundant, but not guaranteed globally
minimum.{p_end}

{pstd}
A percentage is withheld when its numerator or denominator is protected. If
the table contains a primary suppression, the chi-squared or Fisher test and
requested OR, RR, RD, or trend results are shown as {cmd:Suppressed} and
returned as extended missing {cmd:.d}. Protected counts in {cmd:r(table)} are
{cmd:.p} for primary and {cmd:.s} for complementary suppression. The same
redacted payload is used by the console, Excel, CSV, Markdown, and frame
sinks.{p_end}

{pstd}
The command adds the footnote "Counts below # are shown as <#; complementary
cells are shown as ≥# to prevent exact reconstruction." If protection cannot
be certified, {cmd:crosstab} exits before writing a sink. The option protects
one invocation; it does not certify anonymization or account for linkage
across separate releases.{p_end}

{marker trendnote}{title:Trend tests}

{pstd}{cmd:crosstab} offers two trend tests, and they answer different questions. {opt trend}
runs a {bf:Spearman rank-correlation} test — a general ordinal-by-ordinal
association across the ordered column levels — and is the right default when
both variables are ordinal. {opt cochran} runs the classic {bf:Cochran-Armitage} test (Armitage 1955) for
a {bf:linear trend in a binary outcome across an ordered exposure}: {it:rowvar} must be
binary (the outcome), and the ordered {it:colvar} supplies the column
scores. Column scores are the numeric {it:colvar} values, so recoding {it:colvar} (for
example, to dose levels) changes the assumed spacing. The two options are
mutually exclusive; both store their p-value in {cmd:r(p_trend)} and label the trend
row accordingly. {it:fweight}s are honored by both. Neither may be combined
with {opt missing}, because a missing category has no place in the column
order; the combination exits with an error.{p_end}

{marker examples}{title:Examples}

{pstd}{bf:Example 1: Basic 2x2 table with OR}{p_end}
{phang2}{cmd:. sysuse auto, clear}{p_end}
{phang2}{cmd:. gen byte expensive = (price > 6000)}{p_end}
{phang2}{cmd:. crosstab expensive foreign, or label ///}{p_end}
{phang3}{cmd:xlsx(crosstab.xlsx) title("Price by Origin")}{p_end}

{pstd}{bf:Example 2: Risk ratios and trend test}{p_end}
{phang2}{cmd:. crosstab expensive foreign, rr rd trend label ///}{p_end}
{phang3}{cmd:xlsx(crosstab.xlsx) sheet("RR") ///}{p_end}
{phang3}{cmd:title("Risk Ratios and Trend Test")}{p_end}

{pstd}{bf:Example 3: Cochran-Armitage trend for a binary outcome across an ordered exposure}{p_end}
{phang2}{cmd:. sysuse auto, clear}{p_end}
{phang2}{cmd:. gen byte expensive = (price > 6000)}{p_end}
{phang2}{cmd:. crosstab expensive rep78, cochran label}{p_end}

{pstd}{bf:Example 4: Console preview}{p_end}
{phang2}{cmd:. crosstab rep78 foreign, label}{p_end}

{pstd}{bf:Example 5: Row percentages with Fisher's exact test}{p_end}
{phang2}{cmd:. crosstab rep78 foreign, rowpct fisher label ///}{p_end}
{phang3}{cmd:xlsx(crosstab.xlsx) sheet("Fisher") ///}{p_end}
{phang3}{cmd:title("Repair Record by Origin") zebra}{p_end}

{pstd}{bf:Example 6: Protect a sparse 2x2 table}{p_end}
{phang2}{cmd:. clear}{p_end}
{phang2}{cmd:. input byte outcome byte exposure int frequency}{p_end}
{phang2}{cmd:. 0 0 2}{p_end}
{phang2}{cmd:. 0 1 8}{p_end}
{phang2}{cmd:. 1 0 6}{p_end}
{phang2}{cmd:. 1 1 4}{p_end}
{phang2}{cmd:. end}{p_end}
{phang2}{cmd:. crosstab outcome exposure [fw=frequency], or ///}{p_end}
{phang3}{cmd:smallcells(5) frame(crosstab_safe, replace)}{p_end}

{marker stored}{title:Stored results}

{synoptset 15 tabbed}{...}
{p2col 5 15 19 2: Scalars}{p_end}
{synopt:{cmd:r(N)}}total observations{p_end}
{synopt:{cmd:r(ci_level)}}confidence level used for association intervals{p_end}
{synopt:{cmd:r(chi2)}}Pearson chi-squared statistic{p_end}
{synopt:{cmd:r(p)}}p-value of the test (absent if one row/column level){p_end}
{synopt:{cmd:r(or)}}odds ratio (2x2){p_end}
{synopt:{cmd:r(rr)}}risk ratio (2x2){p_end}
{synopt:{cmd:r(rd)}}risk difference (2x2){p_end}
{synopt:{cmd:r(p_trend)}}trend p-value (Spearman or Cochran-Armitage){p_end}
{synopt:{cmd:r(chi2_trend)}}Cochran-Armitage trend chi-squared statistic (1 df){p_end}
{synopt:{cmd:r(z_trend)}}Cochran-Armitage trend z statistic{p_end}
{synopt:{cmd:r(markdown_rows)}}body rows written to Markdown{p_end}
{synopt:{cmd:r(markdown_cols)}}columns written to Markdown{p_end}
{synopt:{cmd:r(latex_rows)}}body rows written to LaTeX{p_end}
{synopt:{cmd:r(latex_cols)}}columns written to LaTeX{p_end}
{synopt:{cmd:r(smallcells)}}requested threshold when {opt smallcells()} is used{p_end}
{synopt:{cmd:r(N_primary_suppressed)}}primary values hidden{p_end}
{synopt:{cmd:r(N_secondary_suppressed)}}complementary values hidden{p_end}
{synopt:{cmd:r(N_derived_suppressed)}}dependent non-count cells hidden{p_end}

{p2col 5 15 19 2: Matrices}{p_end}
{synopt:{cmd:r(table)}}frequency matrix with {cmd:.p}/{cmd:.s} markers{p_end}
{synopt:{cmd:r(suppression)}}body-cell suppression codes{p_end}

{pstd}
{cmd:r(suppression)} uses 0 for visible, 1 for primary, and 2 for
complementary count cells.{p_end}

{p2col 5 15 19 2: Macros}{p_end}
{synopt:{cmd:r(methods)}}methods paragraph for manuscript text{p_end}
{synopt:{cmd:r(trend_method)}}trend test method{p_end}
{synopt:{cmd:r(smallcells_mode)}}{cmd:full} or {cmd:primary} (with {opt smallcells()}){p_end}
{synopt:{cmd:r(xlsx)}}Excel filename (if exported){p_end}
{synopt:{cmd:r(sheet)}}sheet name (if exported){p_end}
{synopt:{cmd:r(frame)}}frame name (if specified){p_end}
{synopt:{cmd:r(markdown)}}Markdown filename (if exported){p_end}
{synopt:{cmd:r(latex)}}LaTeX filename (if exported){p_end}

{pstd}
With {opt smallcells()}, a protected {cmd:r(N)} is returned as {cmd:.p} or
{cmd:.s}; protected test and association results are {cmd:.d}. A requested
frame carries characteristics {cmd:tabtools_smallcells},
{cmd:tabtools_suppression_codes}, and
{cmd:tabtools_suppression_scope}.{p_end}

{marker references}{...}
{title:References}

{phang}
Armitage P. 1955. Tests for linear trends in proportions and
frequencies. {it:Biometrics} 11: 375-386. doi:10.2307/3001775.{p_end}

{marker alsosee}{title:Also see}

{psee}
{helpb tabtools},
{helpb tabtools_tips}, {helpb tabulate twoway}
{p_end}

{marker author}{title:Author}

{pstd}Timothy P Copeland, Karolinska Institutet{p_end}

{hline}
