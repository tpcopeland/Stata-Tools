{smcl}
{* *! datamvp (version recorded in datamap.sthlp)}{...}
{vieweralsosee "[D] codebook" "help codebook"}{...}
{vieweralsosee "[D] misstable" "help misstable"}{...}
{vieweralsosee "[MI] mi misstable" "help mi_misstable"}{...}
{viewerjumpto "Syntax" "datamvp##syntax"}{...}
{viewerjumpto "Description" "datamvp##description"}{...}
{viewerjumpto "Options" "datamvp##options"}{...}
{viewerjumpto "Examples" "datamvp##examples"}{...}
{viewerjumpto "Stored results" "datamvp##results"}{...}
{viewerjumpto "Authors" "datamvp##authors"}{...}
{hline}
help for {cmd:datamvp}
{hline}

{title:Title}

{p2colset 5 12 14 2}{...}
{p2col:{cmd:datamvp} {hline 2}}Missing value pattern analysis with enhanced features{p_end}
{p2colreset}{...}


{marker syntax}{...}
{title:Syntax}

{p 8 15 2}
{cmd:datamvp}
[{varlist}]
{ifin}
[{cmd:,} {it:options}]

{synoptset 26 tabbed}{...}
{synopthdr}
{synoptline}
{syntab:Display}
{synopt:{opt not:able}}suppress variable summary table{p_end}
{synopt:{opt sk:ip}}space variable columns in groups of 5{p_end}
{synopt:{opt so:rt}}sort variables by descending missingness{p_end}
{synopt:{opt nod:rop}}include variables with no missing values{p_end}
{synopt:{opt w:ide}}compact display for many variables{p_end}
{synopt:{opt nosu:mmary}}suppress summary statistics{p_end}

{syntab:Pattern filtering}
{synopt:{opt m:infreq(#)}}minimum pattern frequency; default is 1{p_end}
{synopt:{opt minm:issing(#)}}minimum missing values per pattern{p_end}
{synopt:{opt maxm:issing(#)}}maximum missing values per pattern{p_end}
{synopt:{opt a:scending}}sort patterns from rarest to most common{p_end}
{synopt:{opt top(#)}}patterns shown; the rest are pooled{p_end}

{syntab:Small cells}
{synopt:{opt minc:ell(#)}}mask counts below {it:#}{p_end}
{synopt:{opt mask:rare}}mask counts below {opt mincell()}, default 5{p_end}
{synopt:{opt safe}}the agent-safe preset{p_end}

{syntab:Statistics}
{synopt:{opt p:ercent}}display percentages{p_end}
{synopt:{opt cu:mulative}}display cumulative frequencies/percentages{p_end}
{synopt:{opt cor:relate}}display missingness correlations{p_end}
{synopt:{opt mon:otone}}test for monotone missingness pattern{p_end}
{synopt:{opt byt:able(varname)}}percent missing by group{p_end}

{syntab:Output}
{synopt:{opt gen:erate(stub)}}generate missingness indicator variables{p_end}
{synopt:{opt save(name)}}save pattern data to file or frame{p_end}

{syntab:Graphics}
{synopt:{opt gr:aph(type)}}graph: {cmd:bar}, {cmd:patterns}, {cmd:matrix}, or {cmd:correlation}{p_end}
{synopt:{opt sch:eme(schemename)}}graph scheme{p_end}
{synopt:{opt ti:tle(tinfo)}}graph title and its suboptions{p_end}
{synopt:{opt sub:title(tinfo)}}graph subtitle and its suboptions{p_end}
{synopt:{opt gn:ame(name)}}name the graph in memory{p_end}
{synopt:{opt gsav:ing(filename)}}save graph to file{p_end}
{synopt:{opt nodraw}}suppress graph display{p_end}
{synopt:{opt varl:abels}}label axes and keys with variable labels{p_end}
{synopt:{opt graphopt:ions(twoway_options)}}additional options passed to graph{p_end}

{syntab:Bar/Patterns graph options}
{synopt:{opt barc:olor(colorstyle)}}bar fill color; default is {cmd:navy}{p_end}
{synopt:{opt hor:izontal}}horizontal bars (default){p_end}
{synopt:{opt ver:tical}}vertical bars{p_end}

{syntab:Matrix heatmap options}
{synopt:{opt missc:olor(colorstyle)}}missing-value color{p_end}
{synopt:{opt obsc:olor(colorstyle)}}observed-value color{p_end}

{syntab:Correlation heatmap options}
{synopt:{opt textl:abels}}display correlation values in cells{p_end}
{synopt:{opt colorr:amp(type)}}correlation color scheme{p_end}

{syntab:Stratification options}
{synopt:{opt gb:y(varname)}}facet graphs by categorical var{p_end}
{synopt:{opt over(varname)}}overlay by categorical var{p_end}
{synopt:{opt st:acked}}show stacked bar chart; requires graph(bar){p_end}
{synopt:{opt group:gap(#)}}gap between bar groups; default is 0{p_end}
{synopt:{opt leg:endopts(string)}}pass-through legend options{p_end}
{synoptline}
{p2colreset}{...}

{p 4 6 2}
{cmd:by} is allowed except with {opt generate()}, {opt save()}, or
{opt gsaving()}. Run these options separately for each group with distinct
output names. See {help prefix}.


{marker description}{...}
{title:Description}

{pstd}
{cmd:datamvp} analyzes and displays missing value patterns in the data. For each
unique combination of missing and nonmissing values across the specified
variables, it shows the pattern, frequency, and number of missing
variables. Each variable counts once, in its first position.

{pstd}
In the pattern display, {cmd:+} denotes a nonmissing value and {cmd:.} denotes a missing
value. For string variables, empty strings are treated as missing. Patterns
are sorted by frequency (most common first) by default.

{pstd}
This command is a fork of {cmd:mvpatterns} by Jeroen Weesie (STB-61: dm91)
with additional features for deeper missingness analysis.


{marker options}{...}
{title:Options}

{dlgtab:Display}

{phang}
{opt notable} suppresses the variable summary table that shows observation
counts, missing counts, and percentages for each variable.

{phang}
{opt skip} inserts a space in the pattern string after every 5 variables, and
separator lines in the variable table, to enhance readability with many
variables.

{phang}
{opt sort} sorts the variables in the display and pattern by descending
missingness (most missing first).

{phang}
{opt nodrop} includes variables that have no missing values in the analysis. By
default, such variables are excluded and listed separately. When no variable
has a missing value, {cmd:datamvp} says so and stops: {opt generate()},
{opt save()}, {opt graph()}, {opt correlate}, {opt monotone}, and {opt bytable()}
produce nothing, and a note names the ones that were requested.

{phang}
{opt w:ide} uses a compact display format suitable for analyses with many
variables. When the patterns are wider than the line, which otherwise cuts
them (two patterns that differ only past the cut would print alike),
{opt wide} prints each pattern in full, wrapped, below its counts.

{phang}
{opt nosummary} suppresses the summary statistics shown at the bottom of
the output.

{dlgtab:Pattern filtering}

{phang}
{opt minfreq(#)} specifies the minimum frequency for a pattern to be
displayed. Patterns with fewer observations are summarized at the end. Default
is 1 (show all patterns).

{phang}
{opt minmissing(#)} displays only patterns with at least {it:#} missing
variables.

{phang}
{opt maxmissing(#)} displays only patterns with at most {it:#} missing
variables.

{phang}
{opt ascending} sorts patterns by ascending frequency (rarest patterns first)
instead of the default descending order.

{phang}
{opt top(#)} specifies how many of the most common patterns to display in the
pattern table and in {opt graph(patterns)}. Frequency ties at the cutoff
follow the table order in both displays. The graph shows 20 by default. The
table shows every pattern by default, and 20 under masking; patterns beyond
the table's top {it:#} are pooled into one final row,
{bf:other patterns (beyond top} {it:#}{bf:)}, or under masking
{bf:other patterns (beyond top} {it:#} {bf:or <}{it:m}{bf:)}. The minimum is 1. {opt top()}
with {opt graph(bar)}, {opt graph(matrix)}, or
{opt graph(correlation)} is an error.

{dlgtab:Statistics}

{phang}
{opt percent} adds a column showing the percentage of observations for
each pattern.

{phang}
{opt cumulative} adds a column showing cumulative frequencies or percentages.

{phang}
{opt correlate} displays tetrachoric correlations (or Pearson correlations
if {cmd:tetrachoric} is unavailable) among the missingness indicators. This
helps identify variables whose missingness tends to co-occur. When neither
can be computed (a single observation), the correlations are skipped with a
note, and {opt graph(correlation)} exits with r(2001).

{phang}
{opt monotone} tests whether the missing data pattern is monotone. A pattern is
monotone if, for each observation, once a variable is missing, all subsequent
variables (in the specified or sorted order) are also missing. Monotone
patterns are important for multiple imputation methods.

{phang}
{opt bytable(varname)} prints a table of percent missing for each analyzed
variable (rows) by each group of {it:varname} (columns), with two final
columns: the largest absolute difference between groups and the ratio of the
highest to the lowest group share. By calendar year it shows structural
missingness where a registry's coverage starts; by exposure it shows
differential missingness. Rows with {it:varname} missing are left out. Under
masking, a cell is shown as {bf:.} when its group has fewer than {it:m} rows or
its missing count, or the count observed, is between 1 and {it:m}-1, and the
two final columns use the shown cells only. The unmasked percentages, and the
two final columns over all groups, are returned in {cmd:r(miss_by)}. The
computation is shared with {help dataprobe:dataprobe, groupstat(pmiss ...)}.

{dlgtab:Small cells}

{phang}
{opt safe} is the agent-safe preset: {opt maskrare} with {opt mincell(5)} (a
larger {opt mincell()} wins), the likely identifiers (by name, as
{help datamap}'s {cmd:r(suggested_exclude)}) left out of the varlist, and no
identifier, date, or text holding a digit as a {opt bytable()}, {opt gby()},
{opt over()}, or {cmd:by} variable; with the {cmd:by} prefix the check runs
before the first group heading is printed. {opt save()} writes only the
patterns the table lists by name: patterns beyond {opt top()} (20 by default),
patterns below the mask, and the smallest ones pooled with them are left out,
and {bf:cumpct} is not written. The saved file or frame omits the source
dataset label, value labels, notes, and characteristics. {cmd:nomaskrare} is refused, and
{cmd:dataqa set agent} turns {opt safe} on for the session. It covers printed
output and written files only; {cmd:r()} and {opt generate()} are not masked, and
differencing across outputs is out of scope: a {cmd:datamvp} table read together
with a {cmd:dataprobe} or {cmd:datamap} output can give back a rare count. Identifiers
are recognized by variable name only, so an identifier under another
name (such as {it:pnr}) stays in the varlist, and an integer date with no date
format is not recognized as a date.

{phang}
{opt mincell(#)} and {opt maskrare} turn on small-cell control. The threshold
{it:m} is {opt mincell(#)} when given, and 5 with {opt maskrare} alone; either
option turns masking on, and a session default set by {help dataqa:dataqa set}
applies unless {cmd:nomaskrare} is typed. Under masking:

{phang2}o  patterns with a frequency below {it:m} are pooled into one final row,
{bf:other patterns (each <}{it:m}{bf:)}, which carries their combined frequency and
percentage, so the displayed frequencies still sum to N; a pooled total below
{it:m} prints as {bf:<}{it:m} and its percentages as {bf:.};{p_end}
{phang2}o  the table shows at most 20 patterns unless {opt top()} says otherwise; the
rest join the pooled row;{p_end}
{phang2}o  a variable's {bf:Miss} count below {it:m} prints as {bf:<}{it:m}, and its
{bf:Obs} and {bf:%Miss} as {bf:.}, because N minus either count recovers the other
(and likewise for a small {bf:Obs});{p_end}
{phang2}o  complete and incomplete counts, the {opt minfreq()} "Additional" count,
and the monotone count are masked the same way, and {bf:Max missing/obs} is
suppressed unless at least {it:m} observations share the maximum;{p_end}
{phang2}o  a zero count prints as {bf:0} with its percentage, even when the total
is small: it reveals nothing about the total;{p_end}
{phang2}o  {opt graph(bar)} withholds a bar whose missing count or complement is
from 1 to {it:m}-1 (with {opt gby()} or {opt over()}, also a bar from a group of
fewer than {it:m} rows); {opt graph(patterns)} draws only the patterns the table
shows, and with {opt gby()} omits a group's patterns with a frequency below
{it:m}; {opt graph(matrix)}, which plots individual observations, is refused
with error 198.{p_end}

{pstd}
Masking governs what is printed or drawn: no count from 1 to {it:m}-1 appears in
the output. It does not guard against differencing across the outputs of one
call, and correlations, which are not counts, are shown as computed.

{pstd}
{cmd:r(N_patterns)} still counts every pattern that passes the
filters; {cmd:r(N_patterns_pooled)} counts the pooled ones. With {opt maskrare} or {opt mincell()}
alone, {opt save()} and {opt generate()} are not masked: the saved pattern file
holds every pattern, small cells included, and belongs with the data, not in a
shared folder. Under {opt safe}, {opt save()} writes only the patterns the table
lists (see {opt safe} above); {opt generate()} is still not masked.

{dlgtab:Output}

{phang}
{opt generate(stub)} creates missingness indicator variables with the
specified stub. For each variable {it:var}, creates {it:stub}_{it:var}
(1 if missing, 0 otherwise), plus {it:stub}_pattern (the pattern string)
and {it:stub}_nmiss (count of missing values per observation). All target
names are checked before any variable is created. Existing targets and source
variables that would collide with the two reserved summary names are rejected.

{phang}
{opt save(name)} saves the pattern data. If {it:name} contains a period,
slash, or backslash, it is treated as a filename and the data is saved
as a Stata dataset. The file backing the current dataset cannot be used as
the destination. Otherwise, the name specifies a single frame. An existing
frame of that name is replaced, and naming the current frame is an error.

{dlgtab:Graphics}

{phang}
{opt graph(type)} produces a graph of the missingness structure. The following
types are available:

{phang2}
{opt graph(bar)} produces a horizontal bar chart showing the percent missing
for each variable, sorted by the variable order (or by missingness if {opt sort}
is specified). Use {opt vertical} for vertical bars.

{phang2}
{opt graph(patterns)} produces a horizontal bar chart of the most common missing
value patterns, showing their frequencies. By default shows the top 20
patterns; use {opt top(#)} to adjust. With {opt gby()}, each panel applies the pattern
filters and ranks patterns by frequency within that group. Under masking, a
panel also excludes any pattern pooled in the overall table. The graph names
the first pattern only when it is the same in every panel.

{phang2}
{opt graph(matrix)} produces an observation-by-variable heatmap showing missingness
in the order of the selected observations unless {opt sort} is specified
inside {opt graph(matrix)}. Missing values appear in red (customizable with
{opt misscolor()}), observed values in blue (customizable with {opt obscolor()}). For
large datasets (>500 observations), a random sample is drawn by
default; the sample follows the current {help set seed:seed} and leaves the random-number
state as it found it. The only accepted suboptions are:

{phang3}
{opt graph(matrix, sample(#))} specifies the number of observations to sample.

{phang3}
{opt graph(matrix, sort)} sorts observations by their missingness pattern
before display, revealing structure in the missing data.

{phang2}
{opt graph(correlation)} produces a heatmap of the correlation matrix among
missingness indicators. Use {opt textlabels} to display correlation values in
each cell. Use {opt colorramp()} to change the color scheme.

{phang}
{opt scheme(schemename)} specifies the graph scheme to use.

{phang}
{opt title(tinfo)} specifies a custom title for the graph. If not specified,
a default title is used based on the graph type. {it:tinfo} is
{it:text} [{cmd:,} {it:{help title_options}}], as in Stata's {cmd:title()}:

{phang2}
o  Each quoted string is one line: {cmd:title("Line one" "Line two")}. Use
compound quotes for text that contains double quotes, as in
{cmd:title(`"Say "hi""')}.{p_end}
{phang2}
o  Text with no quotes at all is one line: {cmd:title(Missing data)}.{p_end}
{phang2}
o  Text that mixes quoted and unquoted parts, such as {cmd:title(a "b" c)},
is drawn as one literal line. Stata's {cmd:title()} draws only part of such
text, so quote every line instead.{p_end}
{phang2}
o  Suboptions after a comma outside the quotes, such as {cmd:size()},
{cmd:color()}, {cmd:position()}, {cmd:ring()}, and {cmd:span}, are passed to
the graph's {cmd:title()}: {cmd:title("Missingness", size(large) span)}. Suboptions
with no text, as in {cmd:title(, ring(0))}, restyle the default title.{p_end}
{phang2}
o  {cmd:title("")} draws no title.{p_end}

{pmore}
Quotes, dollar signs, and backticks inside the text are printed as
written. Braces are not escaped: as in any graph text, SMCL directives in
braces, such as bold and italic markup, are interpreted.

{phang}
{opt sub:title(tinfo)} specifies a custom subtitle for the graph, with the
same rules as {opt title()}.

{phang}
{opt gname(name)} names the graph in memory, allowing you to save or manipulate
it later. The name replaces any existing graph with the same name.

{phang}
{opt gsaving(filename)} saves the graph to the specified file. Supports standard
Stata graph saving options like {cmd:gsaving(mygraph.gph, replace)}. The graph, the
{opt save()} file, and the dataset in memory must use different filenames. The same
check applies to {opt graphoptions()} with {cmd:saving()}. Pattern and graph files may not
replace a {help dataqa} session ledger, baseline ledger, active worker shard, or
their flow files (error 602).

{phang}
{opt nodraw} suppresses the display of the graph. Useful when you only want to
save the graph to a file.

{phang}
{opt varlabels} labels the variable axis of {cmd:graph(bar)} and
{cmd:graph(matrix)}, both axes of {cmd:graph(correlation)}, and the legend of
{cmd:graph(bar) stacked} with each variable's label instead of its name. A
variable with no label keeps its name. The default is variable names. Not
available with {cmd:graph(patterns)}, whose bars are patterns, not
variables. Quotes, dollar signs, and backticks in a label are printed as
written; SMCL directives in braces are interpreted, as in any graph text. The
same holds for the value labels of {opt gby()} and {opt over()}.

{phang}
{opt graphoptions(twoway_options)} specifies additional options passed directly
to the graph command. Any valid twoway or graph bar option may be specified,
including {it:note()}, {it:xsize()}, {it:ysize()}, and
{it:plotregion()} among others.

{dlgtab:Bar/Patterns graph options}

{phang}
{opt barcolor(colorstyle)} specifies the fill color for bars in {opt graph(bar)}
and {opt graph(patterns)}. Default is {cmd:navy}. Accepts any valid Stata color.

{phang}
{opt horizontal} displays bars horizontally (default for bar charts).

{phang}
{opt vertical} displays bars vertically.

{dlgtab:Matrix heatmap options}

{phang}
{opt misscolor(colorstyle)} specifies the color for missing values in
{opt graph(matrix)}. Default is {cmd:cranberry}. Accepts any valid Stata color.

{phang}
{opt obscolor(colorstyle)} specifies the color for observed (non-missing) values
in {opt graph(matrix)}. Default is {cmd:navy*0.2}. Accepts any valid Stata color.

{dlgtab:Correlation heatmap options}

{phang}
{opt textlabels} displays the correlation coefficient value in each cell of
{opt graph(correlation)}. Text size adjusts automatically based on the number
of variables.

{phang}
{opt colorramp(type)} specifies the color scheme for {opt graph(correlation)}:

{phang2}
{opt colorramp(bluered)} uses blue for positive correlations and red for negative
correlations (default).

{phang2}
{opt colorramp(redblue)} uses red for positive correlations and blue for negative
correlations.

{phang2}
{opt colorramp(grayscale)} uses a grayscale gradient where darker shades indicate
stronger correlations regardless of sign.

{dlgtab:Stratification options}

{phang}
{opt gb:y(varname)} stratifies graphs by a categorical variable, producing separate
faceted panels for each level of the variable. This allows direct comparison
of missingness patterns across groups (e.g., treatment vs control, male vs
female). Works with {opt graph(bar)} and {opt graph(patterns)}. Observations
whose {opt gby()} or {opt over()} value is missing are excluded from the whole
analysis, not only the graph: the table, the stored results such as
{cmd:r(N)}, and the graphs all use the remaining observations, and a note
reports how many were excluded.

{phang}
{opt over(varname)} overlays bars for each level of the categorical variable within
the same graph, showing grouped bars side-by-side for direct comparison. Only
works with {opt graph(bar)}. Uses value labels if available.

{phang}
{opt stacked} displays a stacked bar chart where each variable's missingness
contribution is shown as a segment. Only works with {opt graph(bar)}.

{phang}
{opt group:gap(#)} specifies the gap between bar groups when using {opt over()}. Default is
0. Values must be finite and non-negative; ordinary and extended missing values
are refused. Larger values increase spacing between groups.

{phang}
{opt leg:endopts(string)} allows customization of the legend when using {opt over()}. The
string is passed directly to the legend option of the graph
command. Example: {cmd:legendopts(rows(2) position(3))}


{marker examples}{...}
{title:Examples}

{pstd}Basic usage{p_end}
{phang2}{stata "sysuse auto, clear":. sysuse auto, clear}{p_end}
{phang2}{stata "datamvp":. datamvp}{p_end}

{pstd}Analyze specific variables with percentages{p_end}
{phang2}{stata "datamvp price mpg rep78 headroom, percent":. datamvp price mpg rep78 headroom, percent}{p_end}

{pstd}Mask small cells, pool rare patterns, and show missingness by group{p_end}
{phang2}{stata "datamvp price mpg rep78 headroom, maskrare percent bytable(foreign)":. datamvp price mpg rep78 headroom, maskrare percent bytable(foreign)}{p_end}
{phang2}{stata "datamvp price mpg rep78 headroom, top(3)":. datamvp price mpg rep78 headroom, top(3)}{p_end}

{pstd}Sort variables by missingness, show rare patterns first{p_end}
{phang2}{stata "datamvp, sort ascending":. datamvp, sort ascending}{p_end}

{pstd}Show only patterns appearing at least 5 times with cumulative stats{p_end}
{phang2}{stata "datamvp, minfreq(5) percent cumulative":. datamvp, minfreq(5) percent cumulative}{p_end}

{pstd}Filter to patterns with 1-3 missing variables{p_end}
{phang2}{stata "datamvp, minmissing(1) maxmissing(3)":. datamvp, minmissing(1) maxmissing(3)}{p_end}

{pstd}Test for monotone missingness{p_end}
{phang2}{stata "datamvp price mpg rep78 headroom trunk, monotone":. datamvp price mpg rep78 headroom trunk, monotone}{p_end}

{pstd}Show correlations among missingness indicators{p_end}
{phang2}{stata "datamvp price mpg rep78, correlate":. datamvp price mpg rep78, correlate}{p_end}

{pstd}Generate missingness indicators for further analysis{p_end}
{phang2}{stata "datamvp, generate(m)":. datamvp, generate(m)}{p_end}
{phang2}{stata "tab m_pattern":. tab m_pattern}{p_end}

{pstd}Save patterns to a frame for later use{p_end}
{phang2}{stata "datamvp, save(patterns)":. datamvp, save(patterns)}{p_end}
{phang2}{stata "frame patterns: list":. frame patterns: list}{p_end}

{pstd}Save patterns to a file{p_end}
{phang2}{stata "datamvp, save(mypatterns.dta)":. datamvp, save(mypatterns.dta)}{p_end}

{pstd}Use with by prefix{p_end}
{phang2}{stata "bysort foreign: datamvp price mpg rep78":. bysort foreign: datamvp price mpg rep78}{p_end}

{pstd}{bf:Graphics examples}{p_end}

{pstd}Bar chart of missingness by variable{p_end}
{phang2}{stata "datamvp, graph(bar) scheme(s2color)":. datamvp, graph(bar) scheme(s2color)}{p_end}

{pstd}Bar chart with variables sorted by missingness{p_end}
{phang2}{stata "datamvp, sort graph(bar)":. datamvp, sort graph(bar)}{p_end}

{pstd}Bar chart labelled with variable labels{p_end}
{phang2}{stata "datamvp, graph(bar) varlabels":. datamvp, graph(bar) varlabels}{p_end}

{pstd}Vertical bar chart with custom color{p_end}
{phang2}{stata "datamvp, graph(bar) vertical barcolor(maroon)":. datamvp, graph(bar) vertical barcolor(maroon)}{p_end}

{pstd}Pattern frequency bar chart{p_end}
{phang2}{stata "datamvp, graph(patterns)":. datamvp, graph(patterns)}{p_end}

{pstd}Show top 10 patterns with custom title{p_end}
{phang2}{stata `"datamvp, graph(patterns) top(10) title("Missing Data Patterns")"':. datamvp, graph(patterns) top(10) title("Missing Data Patterns")}{p_end}

{pstd}Missingness matrix heatmap{p_end}
{phang2}{stata "datamvp, graph(matrix)":. datamvp, graph(matrix)}{p_end}

{pstd}Matrix with 1000 sampled observations, sorted by pattern{p_end}
{phang2}{stata "datamvp, graph(matrix, sample(1000) sort)":. datamvp, graph(matrix, sample(1000) sort)}{p_end}

{pstd}Matrix with custom colors{p_end}
{phang2}{stata "datamvp, graph(matrix) misscolor(red) obscolor(green*0.2)":. datamvp, graph(matrix) misscolor(red) obscolor(green*0.2)}{p_end}

{pstd}Correlation heatmap of missingness{p_end}
{phang2}{stata "datamvp price mpg rep78 headroom, nodrop graph(correlation)":. datamvp price mpg rep78 headroom, nodrop graph(correlation)}{p_end}

{pstd}Correlation heatmap with values displayed{p_end}
{phang2}{stata "datamvp price mpg rep78 headroom, nodrop graph(correlation) textlabels":. datamvp price mpg rep78 headroom, nodrop graph(correlation) textlabels}{p_end}

{pstd}Correlation heatmap with grayscale color scheme{p_end}
{phang2}{stata "datamvp price mpg rep78 headroom, nodrop graph(correlation) colorramp(grayscale)":. datamvp price mpg rep78 headroom, nodrop graph(correlation) colorramp(grayscale)}{p_end}

{pstd}Save graph to file without displaying{p_end}
{phang2}{stata "datamvp, graph(bar) gsaving(missingness.gph, replace) nodraw":. datamvp, graph(bar) gsaving(missingness.gph, replace) nodraw}{p_end}

{pstd}Name graph in memory for later use{p_end}
{phang2}{stata "datamvp price mpg rep78 headroom, nodrop graph(correlation) gname(mycorr)":. datamvp price mpg rep78 headroom, nodrop graph(correlation) gname(mycorr)}{p_end}

{pstd}Use a specific graph scheme{p_end}
{phang2}{stata "datamvp, graph(bar) scheme(s2color)":. datamvp, graph(bar) scheme(s2color)}{p_end}

{pstd}{bf:Stratified graphics examples}{p_end}

{pstd}Compare missingness by group (faceted display){p_end}
{phang2}{stata "datamvp price mpg rep78, graph(bar) gby(foreign)":. datamvp price mpg rep78, graph(bar) gby(foreign)}{p_end}

{pstd}Overlay groups in same chart (grouped bars){p_end}
{phang2}{stata "datamvp price mpg rep78, graph(bar) over(foreign)":. datamvp price mpg rep78, graph(bar) over(foreign)}{p_end}

{pstd}Compare patterns by group{p_end}
{phang2}{stata "datamvp price mpg rep78 headroom trunk, graph(patterns) gby(foreign) top(10)":. datamvp price mpg rep78 headroom trunk, graph(patterns) gby(foreign) top(10)}{p_end}

{pstd}Stacked bar chart showing variable contributions{p_end}
{phang2}{stata "datamvp, graph(bar) stacked":. datamvp, graph(bar) stacked}{p_end}

{pstd}Grouped bars with custom legend and spacing{p_end}
{phang2}{stata "datamvp price mpg rep78, graph(bar) over(foreign) groupgap(20) legendopts(rows(1) position(6))":. datamvp price mpg rep78, graph(bar) over(foreign) groupgap(20) legendopts(rows(1) position(6))}{p_end}

{pstd}{bf:Registry data examples}{p_end}

{pstd}Missing patterns in LISA data{p_end}
{phang2}{stata "use https://raw.githubusercontent.com/tpcopeland/Stata-Tools/main/_data/lisa.dta, clear":. use _data/lisa.dta, clear}{p_end}
{phang2}{stata "datamvp disp_income employment education_level, percent sort":. datamvp disp_income employment education_level, percent sort}{p_end}

{pstd}Missing data visualization for cohort{p_end}
{phang2}{stata "use https://raw.githubusercontent.com/tpcopeland/Stata-Tools/main/_data/cohort.dta, clear":. use _data/cohort.dta, clear}{p_end}
{phang2}{stata "datamvp death_date, graph(bar)":. datamvp death_date, graph(bar)}{p_end}

{pstd}Generate missingness indicators for imputation planning{p_end}
{phang2}{stata "use https://raw.githubusercontent.com/tpcopeland/Stata-Tools/main/_data/lisa.dta, clear":. use _data/lisa.dta, clear}{p_end}
{phang2}{stata "datamvp disp_income employment, generate(m) monotone":. datamvp disp_income employment, generate(m) monotone}{p_end}


{marker results}{...}
{title:Stored results}

{pstd}
{cmd:datamvp} stores the following in {cmd:r()}:

{synoptset 20 tabbed}{...}
{p2col 5 20 24 2: Scalars}{p_end}
{synopt:{cmd:r(N)}}number of observations{p_end}
{synopt:{cmd:r(N_complete)}}number of complete cases (no missing){p_end}
{synopt:{cmd:r(N_incomplete)}}number of incomplete cases{p_end}
{synopt:{cmd:r(N_patterns)}}unique patterns after filters, pooled included{p_end}
{synopt:{cmd:r(N_vars)}}number of variables analyzed{p_end}
{synopt:{cmd:r(max_miss)}}maximum missing values in any observation{p_end}
{synopt:{cmd:r(mean_miss)}}mean missing values per observation{p_end}
{synopt:{cmd:r(N_mv_total)}}total number of missing values{p_end}
{synopt:{cmd:r(N_patterns_pooled)}}patterns pooled into the final row{p_end}
{synopt:{cmd:r(mincell)}}mask threshold in effect (0 without masking){p_end}
{synopt:{cmd:r(maskrare)}}1 when {opt maskrare} was in effect{p_end}
{synopt:{cmd:r(masked)}}1 if a table, note or graph withheld a count{p_end}

{pstd}If {opt monotone} is specified:{p_end}
{synopt:{cmd:r(N_monotone)}}observations with monotone pattern{p_end}
{synopt:{cmd:r(pct_monotone)}}percent with monotone pattern{p_end}

{p2col 5 20 24 2: Macros}{p_end}
{synopt:{cmd:r(varlist)}}variables with missing values analyzed{p_end}
{synopt:{cmd:r(varlist_nomiss)}}variables with no missing values{p_end}
{synopt:{cmd:r(monotone_status)}}{cmd:monotone} or {cmd:non-monotone} if tested{p_end}
{synopt:{cmd:r(bytable)}}the {opt bytable()} variable, if specified{p_end}

{pstd}If {opt gby()} is specified:{p_end}
{synopt:{cmd:r(gby)}}name of the gby variable{p_end}
{synopt:{cmd:r(gby_levels)}}levels of the gby variable{p_end}

{pstd}If {opt over()} is specified:{p_end}
{synopt:{cmd:r(over)}}name of the over variable{p_end}
{synopt:{cmd:r(over_levels)}}levels of the over variable{p_end}

{p2col 5 20 24 2: Matrices}{p_end}
{synopt:{cmd:r(corr_miss)}}missingness correlation matrix if requested{p_end}
{synopt:{cmd:r(miss_by)}}percent missing by {opt bytable()} group{p_end}


{marker authors}{...}
{title:Authors}

{pstd}Timothy P Copeland, Karolinska Institutet{p_end}
{pstd}Department of Clinical Neuroscience{p_end}

{pstd}
This is a fork of {cmd:mvpatterns} version 2.0.0 (STB-61: dm91) by:

{pstd}
Jeroen Weesie{break}
Dept of Sociology{break}
Utrecht University


{marker technotes}{...}
{title:Technical notes}

{pstd}
{bf:Variable limit:} The maximum number of variables that can be analyzed is 244,
due to Stata's string length limitations for pattern representation. If you
need to analyze more than 244 variables, consider splitting your analysis into
multiple runs.

{pstd}
{bf:Memory considerations:} The {opt graph(matrix)} option automatically samples
500 observations for large datasets to avoid memory issues. Use the
{cmd:sample(#)} suboption to adjust this limit.

{pstd}
{bf:Generated variable names:} When using {opt generate()}, names are shortened
and disambiguated so the complete name fits Stata's 32-character limit. The
command refuses to overwrite existing variables.


{title:Also see}

{psee}
Manual: {manlink D codebook}, {manlink D misstable}

{psee}
{space 2}Help: {help codebook}, {help misstable}, {help mi_misstable:mi misstable}
{p_end}

{hline}
