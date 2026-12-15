{smcl}
{vieweralsosee "qba" "help qba"}{...}
{vieweralsosee "qba_misclass" "help qba_misclass"}{...}
{vieweralsosee "qba_selection" "help qba_selection"}{...}
{vieweralsosee "qba_confound" "help qba_confound"}{...}
{vieweralsosee "qba_multi" "help qba_multi"}{...}
{viewerjumpto "Syntax" "qba_plot##syntax"}{...}
{viewerjumpto "Description" "qba_plot##description"}{...}
{viewerjumpto "Options" "qba_plot##options"}{...}
{viewerjumpto "Remarks" "qba_plot##remarks"}{...}
{viewerjumpto "Examples" "qba_plot##examples"}{...}
{viewerjumpto "Stored results" "qba_plot##results"}{...}
{title:Title}

{p2colset 5 17 19 2}{...}
{p2col:{cmd:qba_plot} {hline 2}}Visualization for quantitative bias analysis{p_end}
{p2colreset}{...}


{marker syntax}{...}
{title:Syntax}

{p 8 17 2}
{cmd:qba_plot}
{cmd:,}
{opt tor:nado} | {opt dist:ribution} | {opt tip:ping}
[{it:options}]


{synoptset 40 tabbed}{...}
{synopthdr}
{synoptline}
{syntab:Plot type (choose exactly one)}
{synopt:{opt tor:nado}}tornado sensitivity plot{p_end}
{synopt:{opt dist:ribution}}Monte Carlo histogram/density{p_end}
{synopt:{opt tip:ping}}tipping point heatmap{p_end}

{syntab:Data (tornado and tipping)}
{synopt:{opt a(#)} {opt b(#)} {opt c(#)} {opt d(#)}}2x2 table cells{p_end}
{synopt:{opt ty:pe(exposure|outcome)}}misclass type; default {cmd:exposure}{p_end}
{synopt:{opt mea:sure(OR|RR|HR|IRR|coefficient)}}estimate to plot{p_end}

{syntab:Parameters to sweep}
{synopt:{opt param1(name)} {opt range1(# #)}}first parameter and range{p_end}
{synopt:{opt param2(name)} {opt range2(# #)}}second parameter and range{p_end}
{synopt:{opt param3(name)} {opt range3(# #)}}third parameter (tornado only){p_end}
{synopt:{opt s:teps(#)}}grid steps; default {cmd:20}{p_end}

{syntab:Baseline values (for non-swept parameters)}
{synopt:{opt base_se(#)}}baseline Se; default {cmd:0.9}{p_end}
{synopt:{opt base_sp(#)}}baseline Sp; default {cmd:0.9}{p_end}
{synopt:{opt base_sela(#)}}base sel prob, exp cases{p_end}
{synopt:{opt base_selb(#)}}base sel prob, unexp cases{p_end}
{synopt:{opt base_selc(#)}}base sel prob, exp non-cases{p_end}
{synopt:{opt base_seld(#)}}base sel prob, unexp non-cases{p_end}
{synopt:{opt base_p1(#)}}baseline P(U | exposed){p_end}
{synopt:{opt base_p0(#)}}baseline P(U | unexposed){p_end}
{synopt:{opt base_rrcd(#)}}baseline confounder-disease RR{p_end}
{synopt:{opt base_rrud(#)}}baseline RR, {cmd:rrud} form{p_end}

{syntab:Distribution plot}
{synopt:{opt us:ing(filename)}}Monte Carlo dataset to read{p_end}
{synopt:{opt obs:erved(#)}}observed measure value{p_end}
{synopt:{opt nu:ll(#)}}null value for reference line{p_end}

{syntab:Graph options}
{synopt:{opt sch:eme(name)}}graph scheme; default current{p_end}
{synopt:{opt ti:tle(string)}}custom graph title{p_end}
{synopt:{opt sa:ving(filename)}}export graph to file{p_end}
{synopt:{opt name(name)}}assign name to graph window{p_end}
{synopt:{opt replace}}replace file or named graph{p_end}
{synopt:{it:twoway_options}}options passed to {cmd:twoway}{p_end}
{synoptline}


{marker description}{...}
{title:Description}

{pstd}
{cmd:qba_plot} creates three types of visualizations for quantitative bias
analysis:

{phang}
{bf:tornado} - Shows how the corrected estimate changes as each bias parameter
is varied across its range while other parameters are held at their baseline
values. This reveals which parameters have the greatest influence on the
corrected estimate. Up to three parameters can be displayed simultaneously. Each
parameter is drawn as a one-way sensitivity curve (a line, not a bar), with the
observed estimate (red dashed) and the null (gray solid) labelled at the right
edge of the plot.

{phang}
{bf:distribution} - Histogram and kernel density plot of corrected estimates
from a probabilistic bias analysis. Displays the saved systematic-error
distribution with reference lines for the observed estimate (red dashed), the
null value (gray solid), and the median (green dashed). If all nonmissing
draws are equal, the plot shows a single point with probability mass one. Requires a
saved Monte Carlo dataset from a {cmd:saving()} option.

{phang}
{bf:tipping} - Heatmap showing combinations of two bias parameters. Points are
cranberry when the corrected and observed estimates lie on opposite sides of
the null. Other points are blue when the corrected estimate is above the
observed estimate and green when it is at or below. When either estimate
equals the null, the point is colored blue or green by the same comparison.


{marker options}{...}
{title:Options}

{dlgtab:Plot type}

{phang}
{opt tornado} creates a tornado sensitivity plot. Requires {opt a()}-{opt d()}
and at least {opt param1()} with {opt range1()}.

{phang}
{opt distribution} creates a histogram/density plot. Requires {opt using()}
and {opt observed()}.

{phang}
{opt tipping} creates a tipping point heatmap. Requires {opt a()}-{opt d()},
{opt param1()} with {opt range1()}, and {opt param2()} with {opt range2()}.

{dlgtab:Data}

{phang}
{opt a(#)}, {opt b(#)}, {opt c(#)}, {opt d(#)} specify the 2x2 table cells. Required for tornado and
tipping plots.

{phang}
{opt type(exposure|outcome)} specifies the misclassification type for computing
corrected estimates when sweeping misclassification parameters. Default is
{cmd:exposure}.

{phang}
{opt measure(OR|RR|HR|IRR|coefficient)} specifies the estimate to plot. Tornado and
tipping plots support {cmd:OR} and {cmd:RR}. Distribution plots support
{cmd:OR}, {cmd:RR}, {cmd:HR}, {cmd:IRR}, and {cmd:coefficient}. When the
file contains a single corrected result variable, the command infers
the measure from its name.

{dlgtab:Parameters to sweep}

{phang}
{opt param1(name)}, {opt param2(name)}, {opt param3(name)} specify which bias
parameters to vary. Specify them in order. A third parameter requires
{opt param2()} and {opt range2()}. Recognized parameter names are:

{p2colset 12 30 32 2}{...}
{p2col:{cmd:se} or {cmd:seca}}sensitivity (misclassification){p_end}
{p2col:{cmd:sp} or {cmd:spca}}specificity (misclassification){p_end}
{p2col:{cmd:sela}}selection probability, exposed cases{p_end}
{p2col:{cmd:selb}}selection probability, unexposed cases{p_end}
{p2col:{cmd:selc}}selection probability, exposed non-cases{p_end}
{p2col:{cmd:seld}}selection probability, unexposed non-cases{p_end}
{p2col:{cmd:p1}}confounder prevalence among exposed{p_end}
{p2col:{cmd:p0}}confounder prevalence among unexposed{p_end}
{p2col:{cmd:rrcd}}confounder-disease RR (Schneeweiss formula){p_end}
{p2col:{cmd:rrud}}alternate name for {cmd:rrcd} (same bias factor){p_end}
{p2colreset}{...}

{pmore}
Note: {cmd:secb} and {cmd:spcb} (differential misclassification parameters)
are not supported in tornado or tipping plots. Use {cmd:seca}/{cmd:spca} for
nondifferential sensitivity analysis.

{phang}
{opt range1(# #)}, {opt range2(# #)}, {opt range3(# #)} specify the minimum
and maximum values for the corresponding parameter's sweep range. Sensitivity,
specificity, and selection probabilities must be in (0,1]; confounder
prevalences must be in [0,1]; and confounder relative risks must be greater
than 0.

{phang}
{opt s:teps(#)} specifies the number of grid points per parameter. Default is
{cmd:20}. Minimum is {cmd:2}. For tipping plots, the total number of computed
points is steps^2. Both types of grid plot omit misclassification points
where sensitivity plus specificity is at most one or any corrected cell is
nonpositive. These points contribute to {cmd:r(n_missing)}.

{dlgtab:Baseline values}

{phang}
{opt base_se(#)} and {opt base_sp(#)} specify baseline values for sensitivity
and specificity when those parameters are not being swept. Defaults are 0.9.

{phang}
{opt base_sela(#)} through {opt base_seld(#)} specify baseline selection
probabilities for non-swept selection parameters. Defaults are 1 (no
selection bias).

{phang}
{opt base_p1(#)}, {opt base_p0(#)}, {opt base_rrcd(#)}, and {opt base_rrud(#)} specify baseline
confounding parameters for non-swept confounding parameters. Defaults are 0.3,
0.1, 2, and unset, respectively. Specify {opt base_rrud()} to hold the
confounder-disease parameter at that value for p1/p0 sweeps; otherwise p1/p0
sweeps use {opt base_rrcd()}. Both names enter the same Schneeweiss (2006)
bias factor. With cohort risk inputs the OR curves are approximate. See
{helpb qba_confound} for the external odds-ratio parameterization.

{pmore}
Baseline values are validated on the same support as their corresponding
sweep parameters.

{dlgtab:Distribution plot}

{phang}
{opt using(filename)} specifies the Stata dataset containing Monte Carlo
results, saved by a previous {cmd:saving()} option from any {cmd:qba_*}
command. The supported names are {cmd:corrected_or}, {cmd:corrected_rr},
{cmd:corrected_hr}, {cmd:corrected_irr}, and {cmd:corrected_coefficient}. If
multiple corrected result variables are present, specify {opt measure()}.

{phang}
{opt observed(#)} specifies the observed measure value, shown as a red
dashed reference line. Required for distribution plots. On a ratio scale,
{opt observed()} and all nonmissing saved draws must be nonnegative.

{phang}
{opt null(#)} specifies the null value shown as a gray solid reference line. If
omitted, the default is {cmd:1} for ratios and {cmd:0} for coefficients. A
ratio plot requires a positive {opt null()}. A coefficient distribution
accepts any nonmissing reference value.

{dlgtab:Graph options}

{phang}
{opt scheme(name)} specifies the Stata graph scheme. Default is the current
Stata scheme.

{phang}
{opt title(string)} specifies a custom graph title. If omitted, a default
title is generated based on the plot type and measure.

{phang}
{opt saving(filename)} exports the graph to the specified file. Use with
{opt replace} to overwrite existing files. Stata requires a drawn graph for
export. With {opt nodraw}, the plot stays in memory and {opt saving()} returns
error 693.

{phang}
{opt name(name)} assigns a name to the graph window in memory. Naming the
plot preserves any existing default graph under {cmd:Graph} unless that is
the requested name. Use {opt replace} to replace an existing named graph. The
graph-style form
{cmd:name(}{it:name}{cmd:, replace)} replaces only the named graph. Overwriting
a file specified by {opt saving()} requires a separate {opt replace} option.

{phang}
{it:twoway_options} — any additional options are passed through to the
underlying {cmd:twoway} command.


{marker remarks}{...}
{title:Remarks}

{pstd}
{bf:Tipping plot parameter types.} The tipping plot computes corrected estimates
across a grid of two parameters. For correct results, both parameters should
be of the same bias type: both misclassification (e.g., {cmd:se} and {cmd:sp}) or both
confounding (e.g., {cmd:p1} and {cmd:rrcd}). Mixed parameter types (e.g., one
misclassification and one confounding) and selection parameters are not
supported and produce error 198. {cmd:rrcd} and {cmd:rrud} name the same
confounder-disease parameter, so they cannot be swept together in one tornado
or tipping plot. Every tile is classified against the observed measure, so a
tipping plot requires cells with a defined observed OR or RR (no zero cell in
its denominator); otherwise it exits with error 198.

{pstd}
{bf:Options belong to one plot type.} {opt using()} and {opt observed()} apply
to distribution plots only; {opt a()}-{opt d()}, {opt type()}, the
{opt param}{it:#}{cmd:()}/{opt range}{it:#}{cmd:()} pairs, {opt steps()}, and the
{opt base_}{it:*}{cmd:()} options apply to tornado and tipping plots only; and
the {opt base_sel}{it:*}{cmd:()} options apply to tornado plots only. An option
given with a plot type it does not belong to is refused with error 198 rather
than silently ignored.

{pstd}
{bf:Tornado plot with confounding parameters.} When sweeping confounding
parameters (p1, p0, rrcd, rrud), the correction is applied at the measure
level (dividing the observed measure by the bias factor). This uses the
observed measure computed from the 2x2 table. The non-swept confounding
parameters are held at their baseline values ({opt base_p1()},
{opt base_p0()}, and either {opt base_rrcd()} or {opt base_rrud()}).


{marker examples}{...}
{title:Examples}

{pstd}
{bf:Example 1: Tornado plot for Se and Sp}

{phang2}{cmd:. qba_plot, tornado a(136) b(297) c(1432) d(6738)} ///{p_end}
{phang3}{cmd:param1(se) range1(.7 1) param2(sp) range2(.8 1) steps(30)}{p_end}

{pstd}
{bf:Example 2: Tornado plot for confounding parameters}

{phang2}{cmd:. qba_plot, tornado a(136) b(297) c(1432) d(6738)} ///{p_end}
{phang3}{cmd:param1(p1) range1(0 .6) param2(rrcd) range2(1 4)}{p_end}

{pstd}
{bf:Example 3: Tornado with three parameters}

{phang2}{cmd:. qba_plot, tornado a(136) b(297) c(1432) d(6738)} ///{p_end}
{phang3}{cmd:param1(se) range1(.7 1) param2(sp) range2(.8 1)} ///{p_end}
{phang3}{cmd:param3(sela) range3(.5 1)}{p_end}

{pstd}
{bf:Example 4: Distribution plot from saved MC results}

{phang2}{cmd:. qba_misclass, a(136) b(297) c(1432) d(6738) seca(.85) spca(.95)} ///{p_end}
{phang3}{cmd:reps(10000) dist_se("trapezoidal .75 .82 .88 .95")} ///{p_end}
{phang3}{cmd:dist_sp("trapezoidal .90 .93 .97 1.0") seed(12345) saving(mc_results, replace)}{p_end}
{phang2}{cmd:. qba_plot, distribution using(mc_results) observed(2.15)}{p_end}

{pstd}
{bf:Example 5: Tipping point plot for misclassification (Se vs. Sp)}

{phang2}{cmd:. qba_plot, tipping a(136) b(297) c(1432) d(6738)} ///{p_end}
{phang3}{cmd:param1(se) range1(.6 1) param2(sp) range2(.6 1) steps(25)}{p_end}

{pstd}
{bf:Example 6: Tipping point plot for confounding (p1 vs. RRcd)}

{phang2}{cmd:. qba_plot, tipping a(136) b(297) c(1432) d(6738)} ///{p_end}
{phang3}{cmd:param1(p1) range1(0 .6) param2(rrcd) range2(1 5)}{p_end}

{pstd}
{bf:Example 7: Custom title and scheme}

{phang2}{cmd:. qba_plot, tornado a(136) b(297) c(1432) d(6738)} ///{p_end}
{phang3}{cmd:param1(se) range1(.7 1) title("Sensitivity of OR to Misclassification")}{p_end}


{marker results}{...}
{title:Stored results}

{pstd}
{cmd:qba_plot} stores the following in {cmd:r()}:

{synoptset 20 tabbed}{...}
{p2col 5 20 24 2: Scalars}{p_end}
{synopt:{cmd:r(n_missing)}}undefined grid points (tornado, tipping){p_end}

{p2col 5 20 24 2: Macros}{p_end}
{synopt:{cmd:r(plot_type)}}plot type ({cmd:tornado}, {cmd:distribution}, or {cmd:tipping}){p_end}
{synopt:{cmd:r(measure)}}plotted measure ({cmd:OR}, {cmd:RR}, {cmd:HR}, {cmd:IRR}, or {cmd:coefficient}){p_end}
{synopt:{cmd:r(scheme)}}graph scheme used{p_end}


{title:References}

{phang}
Fox MP, MacLehose RF, Lash TL. {it:Applying Quantitative Bias Analysis to}
{it:Epidemiologic Data}. 2nd ed. Cham: Springer; 2021. doi:10.1007/978-3-030-82673-4


{title:Author}

{pstd}Timothy P Copeland, Karolinska Institutet{p_end}

{hline}
