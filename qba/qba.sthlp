{smcl}
{* *! version 1.2.3  16dec2026}{...}
{vieweralsosee "qba_misclass" "help qba_misclass"}{...}
{vieweralsosee "qba_selection" "help qba_selection"}{...}
{vieweralsosee "qba_confound" "help qba_confound"}{...}
{vieweralsosee "qba_multi" "help qba_multi"}{...}
{vieweralsosee "qba_plot" "help qba_plot"}{...}
{viewerjumpto "Syntax" "qba##syntax"}{...}
{viewerjumpto "Description" "qba##description"}{...}
{viewerjumpto "Commands" "qba##commands"}{...}
{viewerjumpto "Workflow" "qba##workflow"}{...}
{viewerjumpto "Distributions" "qba##distributions"}{...}
{viewerjumpto "Examples" "qba##examples"}{...}
{viewerjumpto "Stored results" "qba##results"}{...}
{viewerjumpto "References" "qba##references"}{...}
{viewerjumpto "Author" "qba##author"}{...}
{title:Title}

{p2colset 5 12 14 2}{...}
{p2col:{cmd:qba} {hline 2}}Quantitative Bias Analysis for epidemiologic data{p_end}
{p2colreset}{...}


{marker syntax}{...}
{title:Syntax}

{p 8 12 2}
{cmd:qba}
[{cmd:,} {opt v:ersion}]

{pstd}
{opt version} is accepted as a lightweight version check. {cmd:qba} displays
and stores the package version with or without this option.


{marker description}{...}
{title:Description}

{pstd}
{cmd:qba} is a suite of commands for quantitative bias analysis (QBA) in
epidemiologic studies. It implements bias analysis for three major sources of
systematic error:

{phang2}1. {bf:Misclassification} of exposure or outcome (nondifferential and differential){p_end}
{phang2}2. {bf:Selection bias} from differential study participation{p_end}
{phang2}3. {bf:Unmeasured confounding} with E-value computation{p_end}

{pstd}
{cmd:qba_misclass}, {cmd:qba_selection}, and {cmd:qba_confound} support both {bf:simple}
fixed-parameter and {bf:probabilistic} Monte Carlo modes. {cmd:qba_multi} chains
corrections in a single Monte Carlo simulation framework and has no simple
mode.

{pstd}
Methods are based on {it:Applying Quantitative Bias Analysis to Epidemiologic}
{it:Data} (Fox, MacLehose, and Lash; 2nd ed, Springer 2021).


{marker commands}{...}
{title:Commands}

{synoptset 22 tabbed}{...}
{synopt:{helpb qba_misclass}}misclassification bias analysis for 2x2 tables{p_end}
{synopt:{helpb qba_selection}}selection bias analysis for 2x2 tables{p_end}
{synopt:{helpb qba_confound}}unmeasured confounding analysis with E-values{p_end}
{synopt:{helpb qba_multi}}multi-bias analysis (all three in one run){p_end}
{synopt:{helpb qba_plot}}plots (tornado, distribution, tipping point){p_end}


{marker workflow}{...}
{title:Typical workflow}

{pstd}
{bf:Step 1: Single-bias analysis}

{pstd}
Start with individual bias analyses to understand each source of error
in isolation:

{phang2}{cmd:. qba_misclass, a(100) b(200) c(50) d(300) seca(.85) spca(.95)}{p_end}
{phang2}{cmd:. qba_selection, a(100) b(200) c(50) d(300) sela(.9) selb(.85) selc(.7) seld(.8)}{p_end}
{phang2}{cmd:. qba_confound, estimate(1.5) p1(.4) p0(.2) rrcd(2.0) evalue}{p_end}

{pstd}
{bf:Step 2: Probabilistic analysis}

{pstd}
Add uncertainty by specifying distributions for bias parameters. Save the
results for visualization:

{phang2}{cmd:. qba_misclass, a(100) b(200) c(50) d(300) seca(.85) spca(.95)} ///{p_end}
{phang3}{cmd:reps(10000) dist_se("trapezoidal .75 .82 .88 .95")} ///{p_end}
{phang3}{cmd:dist_sp("trapezoidal .90 .93 .97 1.0") seed(12345) saving(mc_misclass, replace)}{p_end}

{pstd}
{bf:Step 3: Multi-bias analysis}

{pstd}
Combine all three biases in one simulation to propagate uncertainty
through the full correction chain:

{phang2}{cmd:. qba_multi, a(100) b(200) c(50) d(300) reps(10000)} ///{p_end}
{phang3}{cmd:seca(.85) spca(.95) dist_se("trapezoidal .75 .82 .88 .95")} ///{p_end}
{phang3}{cmd:sela(.9) selb(.85) selc(.7) seld(.8)} ///{p_end}
{phang3}{cmd:p1(.4) p0(.2) rrcd(2.0) seed(12345)}{p_end}

{pstd}
{bf:Step 4: Visualize}

{phang2}{cmd:. qba_plot, distribution using(mc_misclass) observed(3)}{p_end}
{phang2}{cmd:. qba_plot, tornado a(100) b(200) c(50) d(300) param1(se) range1(.7 1) param2(sp) range2(.8 1)}{p_end}
{phang2}{cmd:. qba_plot, tipping a(100) b(200) c(50) d(300) param1(se) range1(.6 1) param2(sp) range2(.6 1)}{p_end}

{pstd}
For unmeasured confounding, {cmd:qba_confound} can also read directly from
the last estimation command, or from an active {cmd:tmle}/{cmd:ltmle}
contract left by separately installed optional commands when no
{opt estimate()} or {opt from_model} option is supplied:

{phang2}{cmd:. sysuse auto, clear}{p_end}
{phang2}{cmd:. logistic foreign mpg weight}{p_end}
{phang2}{cmd:. qba_confound, from_model coef(mpg) p1(.4) p0(.2) rrcd(2.0) evalue}{p_end}

{phang2}{cmd:. tmle x1 x2, outcome(y) treatment(a) nolog}{p_end}
{phang2}{cmd:. qba_confound, p1(.35) p0(.15) confeffect(.25)}{p_end}


{marker distributions}{...}
{title:Distributions for probabilistic analysis}

{pstd}
In probabilistic mode, bias parameters are drawn from specified distributions
at each Monte Carlo replicate. The following distributions are available:

{p2colset 9 40 42 2}{...}
{p2col:{cmd:trapezoidal} {it:min mode1 mode2 max}}trapezoidal distribution; recommended by Fox, MacLehose, and Lash for elicited expert opinion{p_end}
{p2col:{cmd:triangular} {it:min mode max}}triangular distribution{p_end}
{p2col:{cmd:uniform} {it:min max}}uniform distribution{p_end}
{p2col:{cmd:beta} {it:shape1 shape2}}Beta distribution; useful for probabilities{p_end}
{p2col:{cmd:logit-normal} {it:mean sd}}logit-normal distribution; mean and SD are on the logit scale; bounded on (0,1){p_end}
{p2col:{cmd:constant} {it:value}}fixed value (no uncertainty){p_end}

{pstd}
Distributions are specified as strings in the {opt dist_*()} options. For example,
{cmd:dist_se("trapezoidal .75 .82 .88 .95")} draws sensitivity values from a
trapezoidal distribution with minimum 0.75, modes 0.82 and 0.88, and maximum
0.95. When {opt reps()} is specified but a {opt dist_*()} option is omitted, the
corresponding fixed parameter value is used as a constant.

{pstd}
If a simulation fails before producing analytical results, the command restores
the random-number state. If only {opt saving()} fails, the simulation results
remain available in {cmd:r()} and the random-number stream stays advanced. Quote
filenames containing commas, as in {cmd:saving("study, group A.dta", replace)}.


{marker examples}{...}
{title:Examples}

{pstd}
{bf:Simple misclassification bias analysis}

{phang2}{cmd:. qba_misclass, a(100) b(200) c(50) d(300) seca(.85) spca(.95)}{p_end}

{pstd}
{bf:Probabilistic misclassification with trapezoidal distributions}

{phang2}{cmd:. qba_misclass, a(100) b(200) c(50) d(300) seca(.85) spca(.95)} ///{p_end}
{phang3}{cmd:reps(10000) dist_se("trapezoidal .75 .82 .88 .95")} ///{p_end}
{phang3}{cmd:dist_sp("trapezoidal .90 .93 .97 1.0") seed(12345) saving(mc_results, replace)}{p_end}

{pstd}
{bf:Unmeasured confounding with E-value}

{phang2}{cmd:. qba_confound, estimate(1.5) p1(.4) p0(.2) rrcd(2.0) evalue}{p_end}

{pstd}
{bf:Confounding correction from estimation results}

{phang2}{cmd:. sysuse auto, clear}{p_end}
{phang2}{cmd:. logistic foreign mpg weight}{p_end}
{phang2}{cmd:. qba_confound, from_model coef(mpg) p1(.35) p0(.15) rrcd(1.8) evalue}{p_end}

{pstd}
{bf:Optional post-estimation confounding sensitivity after tmle or ltmle}

{pstd}
This workflow requires a separately installed {cmd:tmle} or {cmd:ltmle}
command that leaves an active estimation contract in {cmd:e()}. {cmd:qba}
only reads that contract; it does not install or provide those commands.

{phang2}{cmd:. tmle x1 x2, outcome(y) treatment(a) nolog}{p_end}
{phang2}{cmd:. qba_confound, p1(.35) p0(.15) confeffect(.25)}{p_end}

{pstd}
{bf:Multi-bias analysis (all three biases)}

{phang2}{cmd:. qba_multi, a(100) b(200) c(50) d(300) reps(10000)} ///{p_end}
{phang3}{cmd:seca(.85) spca(.95) sela(.9) selb(.85) selc(.7) seld(.8)} ///{p_end}
{phang3}{cmd:p1(.4) p0(.2) rrcd(2.0) seed(12345)}{p_end}

{pstd}
{bf:Tornado plot}

{phang2}{cmd:. qba_plot, tornado a(100) b(200) c(50) d(300)} ///{p_end}
{phang3}{cmd:param1(se) range1(.7 1) param2(sp) range2(.8 1)}{p_end}

{pstd}
{bf:Tipping point plot for confounding parameters}

{phang2}{cmd:. qba_plot, tipping a(100) b(200) c(50) d(300)} ///{p_end}
{phang3}{cmd:param1(p1) range1(0 .6) param2(rrcd) range2(1 4)}{p_end}

{pstd}
{bf:Distribution plot from saved MC results}

{phang2}{cmd:. qba_plot, distribution using(mc_results) observed(3)}{p_end}


{marker results}{...}
{title:Stored results}

{pstd}
{cmd:qba} stores the following in {cmd:r()}:

{synoptset 18 tabbed}{...}
{p2col 5 18 22 2: Macros}{p_end}
{synopt:{cmd:r(version)}}package version{p_end}
{synopt:{cmd:r(commands)}}space-separated list of package commands{p_end}


{marker references}{...}
{title:References}

{phang}
Fox MP, MacLehose RF, Lash TL. {it:Applying Quantitative Bias Analysis to}
{it:Epidemiologic Data}. 2nd ed. Cham: Springer; 2021. doi:10.1007/978-3-030-82673-4

{phang}
VanderWeele TJ, Ding P. Sensitivity analysis in observational
research: introducing the E-value. {it:Ann Intern Med}. 2017;167(4):268-274. doi:10.7326/M16-2607

{phang}
Schneeweiss S. Sensitivity analysis and external adjustment for unmeasured
confounders in epidemiologic database studies of
therapeutics. {it:Pharmacoepidemiol Drug Saf}. 2006;15(5):291-303. doi:10.1002/pds.1200

{phang}
Fox MP, Lash TL, Greenland S. A method to automate probabilistic sensitivity
analyses of misclassified binary
variables. {it:Int J Epidemiol}. 2005;34(6):1370-1376. doi:10.1093/ije/dyi184

{phang}
Greenland S. Basic methods for sensitivity analysis of
biases. {it:Int J Epidemiol}. 1996;25(6):1107-1116. doi:10.1093/ije/25.6.1107


{marker author}{...}
{title:Author}

{pstd}Timothy P Copeland, Karolinska Institutet{p_end}
{pstd}Version 1.2.3, 2026-12-16{p_end}

{pstd}Report bugs and suggestions at{break}
{browse "https://github.com/tpcopeland/Stata-Tools":https://github.com/tpcopeland/Stata-Tools}{p_end}

{pstd}Check GitHub for the most up-to-date release; it may be newer than the version installed here.{p_end}

{hline}
