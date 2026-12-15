{smcl}
{vieweralsosee "qba" "help qba"}{...}
{vieweralsosee "qba_misclass" "help qba_misclass"}{...}
{vieweralsosee "qba_selection" "help qba_selection"}{...}
{vieweralsosee "qba_confound" "help qba_confound"}{...}
{vieweralsosee "qba_plot" "help qba_plot"}{...}
{viewerjumpto "Syntax" "qba_multi##syntax"}{...}
{viewerjumpto "Description" "qba_multi##description"}{...}
{viewerjumpto "Options" "qba_multi##options"}{...}
{viewerjumpto "Remarks" "qba_multi##remarks"}{...}
{viewerjumpto "Examples" "qba_multi##examples"}{...}
{viewerjumpto "Stored results" "qba_multi##results"}{...}
{title:Title}

{p2colset 5 18 20 2}{...}
{p2col:{cmd:qba_multi} {hline 2}}Multi-bias analysis combining multiple bias corrections{p_end}
{p2colreset}{...}


{marker syntax}{...}
{title:Syntax}

{p 8 18 2}
{cmd:qba_multi}
{cmd:,}
{opt a(#)} {opt b(#)} {opt c(#)} {opt d(#)}
{opt reps(#)}
[{it:misclassification_options}]
[{it:selection_options}]
[{it:confounding_options}]
[{it:options}]


{synoptset 36 tabbed}{...}
{synopthdr}
{synoptline}
{syntab:Required}
{synopt:{opt a(#)} {opt b(#)} {opt c(#)} {opt d(#)}}2x2 table cells (non-negative){p_end}
{synopt:{opt reps(#)}}Monte Carlo reps (minimum 100){p_end}

{syntab:Misclassification (requires both seca and spca)}
{synopt:{opt seca(#)}}sensitivity of classification{p_end}
{synopt:{opt spca(#)}}specificity; (0, 1]; Se + Sp > 1{p_end}
{synopt:{opt secb(#)}}Se, second stratum{p_end}
{synopt:{opt spcb(#)}}Sp, second stratum{p_end}
{synopt:{opt mc:type(exposure|outcome)}}misclass type; default {cmd:exposure}{p_end}
{synopt:{opt dist_se(distribution)}}Se distribution; default constant{p_end}
{synopt:{opt dist_sp(distribution)}}Sp distribution; default constant{p_end}
{synopt:{opt dist_se1(distribution)}}Se distribution, second stratum{p_end}
{synopt:{opt dist_sp1(distribution)}}Sp distribution, second stratum{p_end}
{synopt:{opt corr(#)}}Se/Sp correlation across strata{p_end}

{syntab:Selection bias (requires all four sel options)}
{synopt:{opt sela(#)} {opt selb(#)}}selection probs, cases; (0, 1]{p_end}
{synopt:{opt selc(#)} {opt seld(#)}}selection probs, non-cases{p_end}
{synopt:{opt dist_sela(distribution)}}sela distribution; default constant{p_end}
{synopt:{opt dist_selb(distribution)}}selb distribution; default constant{p_end}
{synopt:{opt dist_selc(distribution)}}selc distribution; default constant{p_end}
{synopt:{opt dist_seld(distribution)}}seld distribution; default constant{p_end}

{syntab:Unmeasured confounding (requires p1, p0, and rrcd or rrud)}
{synopt:{opt p1(#)}}P(conf = 1 | exposed); [0, 1]{p_end}
{synopt:{opt p0(#)}}P(conf = 1 | unexposed); [0, 1]{p_end}
{synopt:{opt rrcd(#)}}conf-disease RR (Schneeweiss); > 0{p_end}
{synopt:{opt rrud(#)}}alternate name for {opt rrcd()}{p_end}
{synopt:{opt dist_p1(distribution)}}p1 distribution; default constant{p_end}
{synopt:{opt dist_p0(distribution)}}p0 distribution; default constant{p_end}
{synopt:{opt dist_rr(distribution)}}RR distribution; default constant{p_end}

{syntab:Control}
{synopt:{opt mea:sure(OR|RR)}}measure of association; default {cmd:OR}{p_end}
{synopt:{opt or:der(string)}}cell-level correction order{p_end}
{synopt:{opt seed(#)}}random number seed{p_end}
{synopt:{opt level(#)}}interval level; default {cmd:c(level)}{p_end}
{synopt:{opt sa:ving(filename, ...)}}save Monte Carlo dataset{p_end}
{synoptline}


{marker description}{...}
{title:Description}

{pstd}
{cmd:qba_multi} chains multiple bias corrections in a single Monte Carlo
simulation framework. At each replicate, bias parameters for all active
biases are drawn from their distributions, and corrections are applied
sequentially to propagate uncertainty through the full correction chain.

{pstd}
Only biases with complete parameter sets are activated. You can correct for
any combination of one, two, or all three bias types by specifying their
parameters. At least one bias type must be specified.

{pstd}
The default order assumes classification took place after selection. See
{help qba_multi##remarks:Remarks} for choosing an order that fits the study.

{phang2}1. {bf:Misclassification} (cell-level correction){p_end}
{phang2}2. {bf:Selection bias} (cell-level correction){p_end}
{phang2}3. {bf:Unmeasured confounding} (measure-level correction, always applied last){p_end}

{pstd}
Misclassification and selection are cell-level corrections (they modify the
2x2 table counts). Confounding is a measure-level correction (it divides the
computed measure of association by the bias factor) and is always applied
after the cell-level corrections, regardless of the {opt order()} setting.

{pstd}
The reported percentile interval is a
{bf:systematic-error simulation interval}: it propagates uncertainty in the
bias parameters and nothing else. It is not a corrected confidence interval,
and it does {it:not} widen for sampling variability. Fox, MacLehose, and Lash
(2023) reserve the term {it:total-error} simulation interval for an interval
that also carries conventional random error; {cmd:qba_multi} does not offer
one, because the authors build the total-error arm for a single bias at a
time, and {helpb qba_misclass##description:qba_misclass, totalerror} provides
it for misclassification alone.

{pstd}
When misclassification is active, a replicate whose bias-adjusted cells are
not all strictly positive is discarded, matching the reference worked example
(negative {it:and} zero cells are impossible under matrix inversion). Without
misclassification the cells are only rescaled, so an observed zero cell is a
sparse table rather than an impossible one and is not discarded.


{marker options}{...}
{title:Options}

{dlgtab:Required}

{phang}
{opt a(#)}, {opt b(#)}, {opt c(#)}, {opt d(#)} specify the four cells of the
observed 2x2 table. All values must be non-negative.

{phang}
{opt reps(#)} specifies the number of Monte Carlo replications. The minimum
accepted is 100, which is a floor rather than a stability guarantee: Fox,
MacLehose, and Lash (2023) repeat the process "hundreds of thousands" of times,
and their worked summary-level examples use 10^5 to 10^6 replications. Unlike
the single-bias commands, {cmd:qba_multi} always operates in probabilistic
mode.

{dlgtab:Misclassification}

{phang}
{opt seca(#)} and {opt spca(#)} specify sensitivity and specificity of
classification. Both must be specified to activate misclassification
correction. Each must be in (0, 1] and their sum must exceed 1.

{phang}
{opt secb(#)} and {opt spcb(#)} specify Se and Sp for the second group,
enabling differential misclassification. If only one is specified, the other
defaults to its group-A counterpart. Each must be in (0, 1] and their sum
must exceed 1.

{phang}
{opt mctype(exposure|outcome)} specifies the misclassification type. Default
is {cmd:exposure}. It requires an active misclassification bias ({opt seca()}
and {opt spca()}); otherwise it is refused rather than ignored. See
{helpb qba_misclass} for details.

{phang}
{opt dist_se(distribution)} and {opt dist_sp(distribution)} specify
distributions for Se and Sp draws. If omitted, constants at {opt seca()}
and {opt spca()} are used. See {helpb qba} for distribution syntax.

{phang}
{opt dist_se1(distribution)} and {opt dist_sp1(distribution)} specify
distributions for the second group in differential mode. If omitted,
constants at {opt secb()} and {opt spcb()} are used.

{phang}
{opt corr(#)} induces a correlation in [-1, 1] between the two strata's bias
parameters (Se with Se, Sp with Sp; never Se with Sp). The default {cmd:0}
draws them independently. Dependence is imposed by a Gaussian copula, so each
marginal distribution is exactly the one requested. {opt corr()} requires
differential mode. See {helpb qba_misclass} for the full discussion.

{dlgtab:Selection bias}

{phang}
{opt sela(#)}, {opt selb(#)}, {opt selc(#)}, {opt seld(#)} specify selection
probabilities for each cell. All four must be specified to activate selection
bias correction. Each must be in (0, 1].

{phang}
{opt dist_sela(distribution)}, {opt dist_selb(distribution)},
{opt dist_selc(distribution)}, and {opt dist_seld(distribution)} specify
distributions for each selection probability. If omitted, constants at the
fixed values are used.

{dlgtab:Unmeasured confounding}

{phang}
{opt p1(#)}, {opt p0(#)}, and {opt rrcd(#)} or {opt rrud(#)} specify
confounding parameters. All three must be specified to activate confounding
correction. {opt p1()} and {opt p0()} must be in [0, 1]; {opt rrcd()} and
{opt rrud()} must be positive. {opt rrud()} is an alternate name for the same
Schneeweiss (2006) bias-factor parameter as {opt rrcd()}. With cohort risk inputs
the corrected OR is approximate. See {helpb qba_confound} for the control prevalences and odds ratio used in
external OR adjustment.

{phang}
{opt dist_p1(distribution)}, {opt dist_p0(distribution)}, and {opt dist_rr(distribution)}
specify distributions for confounding parameters. If omitted, constants at the
fixed values are used.

{dlgtab:Control}

{phang}
{opt measure(OR|RR)} specifies the measure of association. Default is
{cmd:OR}.

{phang}
{opt order(string)} specifies the order of cell-level bias corrections. Valid
entries are {cmd:misclass} and {cmd:selection}. {cmd:confound} cannot appear
in {opt order()} because confounding is always applied last at the measure
level. All active cell-level biases must appear. Default order is
{cmd:misclass selection}.

{phang}
{opt seed(#)} sets the random number seed for reproducibility. It must be an
integer from 0 to 2147483647, the range {cmd:set seed} documents; a negative
seed is refused because {cmd:set seed} would silently use its absolute value.

{phang}
{opt level(#)} specifies the confidence level for the percentile interval. The
default is the current {cmd:c(level)} setting (95 unless changed).

{phang}
{opt saving(filename, replace)} saves the Monte Carlo dataset containing
corrected cell counts and corrected measures.


{marker remarks}{...}
{title:Remarks}

{pstd}
{bf:Which biases are active?} Each bias type is activated only when its
complete parameter set is specified. Partial parameter sets (e.g., specifying
{opt seca()} without {opt spca()}) produce an error. This design lets you run
any combination: misclass only, selection + confounding, all three, etc.

{pstd}
{bf:Correction order.} Match the parameters to the stage at which each bias
operated. Undo the biases in the reverse order of the data-generating steps. For
example, if participants were selected and then exposure was classified
in the selected sample, use the default {opt order(misclass selection)}. If
exposure was classified first and selection depended on the recorded
exposure, use {opt order(selection misclass)}. Confounding correction always
comes last because it operates on the measure of association.

{pstd}
{bf:Invalid replicates.} Some draws may produce negative corrected cell
counts (from misclassification correction) or undefined measures. These
replicates are excluded. A warning is displayed when more than 20% of
replicates are invalid, suggesting the distributions may be too wide. The 20%
threshold is a package convention; Fox, Lash, and Greenland (2005) use 10% as
their diagnostic.

{pstd}
{bf:Zero cells.} When misclassification is active, a replicate with a zero or
negative misclassification-corrected cell is invalid, as in {helpb qba_misclass}. Without
misclassification the cells are only rescaled (selection) and the
measure is divided by a bias factor (confounding), so a zero observed cell in
the numerator gives a corrected OR or RR of exactly 0, as in
{helpb qba_selection}; an undefined measure (zero denominator cell) is invalid.


{marker examples}{...}
{title:Examples}

{pstd}
{bf:Example 1: All three biases with fixed parameters}

{phang2}{cmd:. qba_multi, a(136) b(297) c(1432) d(6738) reps(10000)} ///{p_end}
{phang3}{cmd:seca(.85) spca(.95)} ///{p_end}
{phang3}{cmd:sela(.9) selb(.85) selc(.7) seld(.8)} ///{p_end}
{phang3}{cmd:p1(.4) p0(.2) rrcd(2.0) seed(12345)}{p_end}

{pstd}
{bf:Example 2: Misclassification + confounding with distributions}

{phang2}{cmd:. qba_multi, a(136) b(297) c(1432) d(6738) reps(20000)} ///{p_end}
{phang3}{cmd:seca(.85) spca(.95) dist_se("trapezoidal .75 .82 .88 .95")} ///{p_end}
{phang3}{cmd:dist_sp("trapezoidal .90 .93 .97 1.0")} ///{p_end}
{phang3}{cmd:p1(.4) p0(.2) rrcd(2.0) dist_rr("uniform 1.5 3.0")} ///{p_end}
{phang3}{cmd:seed(54321) saving(multi_results, replace)}{p_end}

{pstd}
{bf:Example 3: Selection + confounding only}

{phang2}{cmd:. qba_multi, a(136) b(297) c(1432) d(6738) reps(10000)} ///{p_end}
{phang3}{cmd:sela(.9) selb(.85) selc(.7) seld(.8)} ///{p_end}
{phang3}{cmd:p1(.3) p0(.1) rrud(2.0) seed(12345)}{p_end}

{pstd}
{bf:Example 4: Reverse correction order}

{phang2}{cmd:. qba_multi, a(136) b(297) c(1432) d(6738) reps(10000)} ///{p_end}
{phang3}{cmd:seca(.85) spca(.95) sela(.9) selb(.85) selc(.7) seld(.8)} ///{p_end}
{phang3}{cmd:order(selection misclass) measure(RR) seed(12345)}{p_end}


{marker results}{...}
{title:Stored results}

{pstd}
{cmd:qba_multi} stores the following in {cmd:r()}:

{synoptset 22 tabbed}{...}
{p2col 5 22 26 2: Scalars}{p_end}
{synopt:{cmd:r(observed)}}observed measure of association{p_end}
{synopt:{cmd:r(corrected)}}median corrected measure{p_end}
{synopt:{cmd:r(mean)}}mean of corrected measures{p_end}
{synopt:{cmd:r(sd)}}standard deviation of corrected measures{p_end}
{synopt:{cmd:r(ci_lower)}}lower limit of systematic-error interval{p_end}
{synopt:{cmd:r(ci_upper)}}upper limit of systematic-error interval{p_end}
{synopt:{cmd:r(reps)}}number of replications requested{p_end}
{synopt:{cmd:r(n_valid)}}number of valid (non-missing) replications{p_end}
{synopt:{cmd:r(n_draw_invalid)}}number of draws with out-of-support parameters{p_end}
{synopt:{cmd:r(n_biases)}}number of bias types corrected (1, 2, or 3){p_end}
{synopt:{cmd:r(corr)}}Se/Sp correlation, when {opt corr()} is nonzero{p_end}

{p2col 5 22 26 2: Macros}{p_end}
{synopt:{cmd:r(measure)}}measure of association ({cmd:OR} or {cmd:RR}){p_end}
{synopt:{cmd:r(method)}}{cmd:multi-bias}{p_end}
{synopt:{cmd:r(interval)}}what {cmd:r(ci_lower)}/{cmd:r(ci_upper)} are{p_end}
{synopt:{cmd:r(order)}}cell-level correction order used{p_end}


{title:References}

{phang}
Fox MP, MacLehose RF, Lash TL. {it:Applying Quantitative Bias Analysis to}
{it:Epidemiologic Data}. 2nd ed. Cham: Springer; 2021. Chapter 12. doi:10.1007/978-3-030-82673-4


{phang}
Fox MP, MacLehose RF, Lash TL. SAS and R code for probabilistic quantitative
bias analysis for misclassified binary variables and binary unmeasured
confounders. {it:Int J Epidemiol}. 2023;52(5):1624-1633. doi:10.1093/ije/dyad053


{title:Author}

{pstd}Timothy P Copeland, Karolinska Institutet{p_end}

{hline}
