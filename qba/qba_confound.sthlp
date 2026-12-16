{smcl}
{vieweralsosee "qba" "help qba"}{...}
{vieweralsosee "qba_misclass" "help qba_misclass"}{...}
{vieweralsosee "qba_selection" "help qba_selection"}{...}
{vieweralsosee "qba_multi" "help qba_multi"}{...}
{vieweralsosee "qba_plot" "help qba_plot"}{...}
{viewerjumpto "Syntax" "qba_confound##syntax"}{...}
{viewerjumpto "Description" "qba_confound##description"}{...}
{viewerjumpto "Options" "qba_confound##options"}{...}
{viewerjumpto "Remarks" "qba_confound##remarks"}{...}
{viewerjumpto "Examples" "qba_confound##examples"}{...}
{viewerjumpto "Stored results" "qba_confound##results"}{...}
{title:Title}

{p2colset 5 22 24 2}{...}
{p2col:{cmd:qba_confound} {hline 2}}Unmeasured confounding bias analysis{p_end}
{p2colreset}{...}


{marker syntax}{...}
{title:Syntax}

{p 8 22 2}
{cmd:qba_confound}
{cmd:,}
[{opt est:imate(#)} | {opt from_model}]
[{it:options}]


{synoptset 36 tabbed}{...}
{synopthdr}
{synoptline}
{syntab:Estimate source}
{synopt:{opt est:imate(#)}}observed estimate to correct{p_end}
{synopt:{opt from_model}}take the estimate from {cmd:e(b)}{p_end}
{synopt:{opt coef(coefname)}}which coefficient to correct{p_end}

{syntab:Confounding parameters}
{synopt:{opt p1(#)}}P(conf = 1 | exposed); in [0, 1]{p_end}
{synopt:{opt p0(#)}}P(conf = 1 | unexposed); in [0, 1]{p_end}
{synopt:{opt rrcd(#)}}confounder-disease RR (Schneeweiss){p_end}
{synopt:{opt rrud(#)}}alternate name for {opt rrcd()}{p_end}
{synopt:{opt conf:effect(#)}}additive effect (linear only){p_end}

{syntab:E-value}
{synopt:{opt eva:lue}}compute E-value{p_end}
{synopt:{opt ci_bound(#)}}CI bound for the E-value{p_end}
{synopt:{opt com:monoutcome}}outcome is common (>15%){p_end}

{syntab:Options}
{synopt:{opt mea:sure(OR|RR|HR|IRR)}}measure type; default {cmd:RR}{p_end}

{syntab:Probabilistic}
{synopt:{opt reps(#)}}Monte Carlo reps; minimum 100{p_end}
{synopt:{opt dist_p1(distribution)}}p1 distribution; default constant{p_end}
{synopt:{opt dist_p0(distribution)}}p0 distribution; default constant{p_end}
{synopt:{opt dist_rr(distribution)}}confounder-disease RR distribution{p_end}
{synopt:{opt dist_confeffect(distribution)}}confounder-effect distribution{p_end}
{synopt:{opt seed(#)}}random number seed{p_end}
{synopt:{opt level(#)}}confidence level; default {cmd:c(level)}{p_end}
{synopt:{opt sa:ving(filename, ...)}}save the Monte Carlo dataset{p_end}
{synoptline}


{marker description}{...}
{title:Description}

{pstd}
{cmd:qba_confound} corrects an observed measure of association for a single
binary unmeasured confounder. It implements the Schneeweiss (2006) bias
factor, eq. (1a), and optionally computes E-values
(VanderWeele & Ding 2017).

{pstd}
{bf:For ratio measures (OR, RR, HR, IRR)}, the correction divides the observed
estimate by a bias factor:

{pstd}
Using {opt rrcd()} (Schneeweiss formula):

{p 12 12 2}
BF = [p1 * (RRcd - 1) + 1] / [p0 * (RRcd - 1) + 1]

{pstd}
Using {opt rrud()} (the same bias factor, written in full-risk-ratio form):

{p 12 12 2}
BF = [p1 * RRud + (1 - p1)] / [p0 * RRud + (1 - p0)]

{pstd}
The corrected estimate is: {it:corrected = observed / BF}

{pstd}
{bf:For linear models} (when {opt from_model} is used with a linear estimation
command such as {cmd:regress}), the correction extends the additive
risk-difference model in Schneeweiss (2006, eq. 1b) to the outcome units of
the fitted coefficient.

{p 12 12 2}
corrected = observed - (p1 - p0) * confounder_effect

{pstd}
The {bf:E-value} represents the minimum strength of association that an
unmeasured confounder would need to have with both the treatment and the
outcome, conditional on measured covariates, to fully explain away the
observed effect. Larger E-values indicate greater robustness to unmeasured
confounding.

{pstd}
The E-value formula in VanderWeele and Ding (2017) Table 1 takes a {bf:risk}
ratio. Their Table 2 states what must happen first for the other ratio
measures, and {opt commonoutcome} selects it:

{p2colset 9 34 36 2}{...}
{p2col:{cmd:measure(RR)}, {cmd:measure(IRR)}}inserted directly at any outcome prevalence{p_end}
{p2col:{cmd:measure(OR)} + {opt commonoutcome}}RR is approximated by sqrt(OR){p_end}
{p2col:{cmd:measure(HR)} + {opt commonoutcome}}RR is approximated by (1-0.5^sqrt(HR)) / (1-0.5^sqrt(1/HR)){p_end}
{p2col:{cmd:measure(OR)}/{cmd:measure(HR)} alone}inserted directly; valid only for a rare outcome{p_end}
{p2colreset}{...}

{pstd}
The scale actually used is printed above the E-value, and the converted risk
ratio is returned in {cmd:r(evalue_rr)}, so an E-value is never silently a
rare-outcome approximation applied to a common-outcome estimate.

{pstd}
{opt measure(HR)} and {opt measure(IRR)} are corrected by the same bias factor
as {cmd:RR}; they exist as separate labels because the E-value conversion
differs. {opt from_model} labels {cmd:stcox} and proportional-hazards
{cmd:streg} results as {cmd:HR}, so {opt commonoutcome} applies the documented
hazard-to-risk conversion automatically. Count models retain the {cmd:RR}
label because they may represent risks or rates under the user's model.


{marker options}{...}
{title:Options}

{dlgtab:Estimate source}

{phang}
{opt estimate(#)} specifies the observed OR, RR, HR, or IRR to correct. It must
be greater than 0 and cannot be combined with {opt from_model}.

{phang}
{opt from_model} reads the point estimate and standard error from the last
estimation command ({cmd:e(b)} and {cmd:e(V)}). If the estimator reports {cmd:e(converged)==0}
or a nonzero {cmd:e(rc)}, the command stops with {cmd:r(430)}. The coefficient is automatically exponentiated
for log-scale models. Supported log-scale commands: {cmd:logistic}, {cmd:logit}, {cmd:stcox},
{cmd:poisson}, {cmd:nbreg}, {cmd:clogit}, {cmd:xtlogit}, {cmd:xtpoisson}, {cmd:xtnbreg}, {cmd:melogit}, {cmd:mepoisson},
proportional-hazards {cmd:streg}, and {cmd:glm} with log or logit link. Supported additive
commands are {cmd:regress}, {cmd:areg}, {cmd:cnsreg}, and identity-link {cmd:glm}. Other estimator
scales are rejected rather than treated as additive. A predictor in {cmd:stcox}'s
{opt tvc()} equation or a {cmd:streg} ancillary equation may have a time-dependent
effect. {opt from_model} refuses main-equation terms involving that
predictor. Other main-equation terms remain available. {cmd:cloglog} is rejected
because its exponentiated coefficient is a cumulative-hazard ratio, not a risk
ratio. {cmd:stcrreg} is rejected because it reports a subhazard ratio, for which
this command has no supported measure.

{phang}
When neither {opt estimate()} nor {opt from_model} is specified, {cmd:qba_confound} can read the
active {cmd:tmle} or {cmd:ltmle} estimation contract. It uses {cmd:e(tau)} as the observed
effect and, when available, {cmd:e(ci_lo)} and {cmd:e(ci_hi)} as confidence
limits. Current {cmd:tmle}/{cmd:ltmle} contracts are treated as additive coefficients
unless they explicitly declare an odds ratio or risk ratio through {cmd:e(measure)},
{cmd:e(effect_measure)}, or {cmd:e(qba_measure)}. An explicit declaration must identify an
OR, RR, coefficient, risk difference or mean difference. All declarations and
{opt measure()} must agree. Reversed confidence limits are ignored. A ratio contract
whose {cmd:e(ci_lo)} or {cmd:e(ci_hi)} is not positive has no usable interval, because a
ratio interval must lie in (0, inf): a note is displayed, the correction and
the point E-value still run, and {cmd:r(ci_lower)}, {cmd:r(ci_upper)}, and {cmd:r(evalue_ci)}
are not posted. Additive contracts use the subtractive confounding correction
with {opt confeffect()}; E-values are skipped because they require an OR, RR, HR, or
IRR. This integration requires a separately installed {cmd:tmle} or {cmd:ltmle} command
that leaves the active contract in {cmd:e()}; {cmd:qba_confound} only reads that contract.

{phang}
{opt coef(coefname)} specifies which coefficient to use when the estimation
results contain multiple non-constant, non-omitted predictors. Required when
the model has more than one estimable predictor; omitted/base coefficients and
the constant term are not valid targets.

{dlgtab:Confounding parameters}

{phang}
{opt p1(#)} specifies the prevalence of the unmeasured confounder among the
exposed. Must be in [0, 1].

{phang}
{opt p0(#)} specifies the prevalence of the unmeasured confounder among the
unexposed. Must be in [0, 1].

{phang}
{opt rrcd(#)} specifies the risk ratio for the association between the confounder
and the disease, using the Schneeweiss (2006) parameterization. Must be >
0. Cannot be combined with {opt rrud()}.

{phang}
{opt rrud(#)} is an alternate name for the same confounder-disease parameter as
{opt rrcd()}; both compute the Schneeweiss (2006) eq. (1a) bias factor. Must
be > 0. Cannot be combined with {opt rrcd()}.

{phang}
{opt confeffect(#)} specifies the signed additive effect of the unmeasured
confounder on the outcome scale for linear {cmd:from_model} corrections. It is
required instead of {opt rrcd()} or {opt rrud()} when the last estimation command is
linear.

{dlgtab:E-value}

{phang}
{opt evalue} computes the E-value for the point estimate and, when available, for
the CI bound closest to the null. When {opt from_model} is used, the CI bounds are
derived from the model's standard error. When {opt from_model} is not used, specify
{opt ci_bound()} to provide the relevant CI limit. E-values are not available for
linear models.

{phang}
{opt ci_bound(#)} supplies a positive CI bound for the E-value calculation. Use the
limit closest to the null (e.g., the lower bound when the point estimate is >
1). {opt from_model} derives its own interval and refuses {opt ci_bound()}.

{phang}
{opt commonoutcome} declares that the outcome is common (more than about 15%
by the end of follow-up) and applies the corresponding VanderWeele and Ding
Table 2 conversion before the E-value formula: sqrt(OR) for {opt measure(OR)},
and (1-0.5^sqrt(HR)) / (1-0.5^sqrt(1/HR)) for {opt measure(HR)}. The same
conversion is applied to the confidence limit. For {opt measure(RR)} and
{opt measure(IRR)} no conversion is required, and the option reports that it
had no effect. It requires {opt evalue}.

{dlgtab:Options}

{phang}
{opt measure(OR|RR|HR|IRR)} specifies the measure type. When {opt from_model}
is used, the measure is auto-detected from the estimation command
(logistic/logit family produces OR; {cmd:stcox} and proportional-hazards
{cmd:streg} produce HR; count models default to RR). A known hazard-ratio model
cannot be relabeled through {opt measure()}. A label that contradicts another
ratio model, such as {cmd:measure(OR)} after {cmd:poisson} or {cmd:measure(RR)} after
{cmd:logit}, is accepted with a note because the label selects the E-value
conversion. {cmd:measure(HR)} after a logit model gives no note. RR and IRR enter the E-value
formula directly, whereas with {opt commonoutcome}, HR uses the documented
hazard-to-risk conversion. With {opt estimate()}, the default is {cmd:RR}. A
linear {opt from_model} result (or an additive estimator contract) is a
coefficient, not a ratio: {opt measure()} must then be omitted or
{cmd:coefficient}, and a ratio label is refused rather than overwritten.

{dlgtab:Probabilistic}

{phang}
{opt reps(#)} specifies the number of Monte Carlo replications. The minimum
accepted is 100, which is a floor rather than a stability guarantee: Fox,
MacLehose, and Lash (2023) repeat the process "hundreds of thousands" of
times, and their worked examples use 10^5 to 10^6 replications. Specifying
{opt reps()} activates probabilistic mode, which requires
confounding parameters ({opt p1()}, {opt p0()}, and {opt rrcd()} or
{opt rrud()} for ratio measures, or {opt confeffect()} for linear models). Replicates
with an out-of-support parameter draw or an undefined corrected
measure are excluded from the summaries, and a warning is displayed when more
than 20% of replicates are excluded. The 20% threshold is a package
convention; Fox, Lash, and Greenland (2005) use 10% as their diagnostic.

{phang}
{opt dist_p1(distribution)}, {opt dist_p0(distribution)}, and {opt dist_rr(distribution)}
specify distributions for the confounding parameters. If omitted, constants at
the fixed parameter values are used. See {helpb qba} for distribution syntax.

{phang}
{opt dist_confeffect(distribution)} specifies the distribution for signed
additive confounder effects in linear {cmd:from_model} corrections.

{phang}
{opt seed(#)} sets the random number seed for reproducibility. It must be an
integer from 0 to 2147483647, the range {cmd:set seed} documents; a negative
seed is refused because {cmd:set seed} would silently use its absolute value.

{phang}
{opt level(#)} specifies the confidence level for the percentile interval and
for the CI derived from {opt from_model}. The default is the current
{cmd:c(level)} setting (95 unless changed). An active {cmd:tmle} or {cmd:ltmle}
contract supplies its own limits. The command displays their level only when
{cmd:e(level)} is available. The {opt from_model} CI uses the
critical value the model's own {cmd:r(table)} uses: Student's t with
{cmd:e(df_r)} degrees of freedom when the estimator posts a positive
{cmd:e(df_r)} (for example {cmd:regress}, {cmd:areg}, {cmd:cnsreg}), and the
standard normal otherwise. When residual degrees of freedom are zero, the point
correction remains available and the model SE and confidence limits are
omitted. When either exponentiated limit is outside the positive numeric range, the
model interval is omitted. Its E-value remains available if the log interval
crosses zero or the limit closest to the null is representable.

{phang}
{opt saving(filename, replace)} saves the Monte Carlo dataset to a Stata
file containing parameter draws and corrected estimates. If the bias factor
overflows but the corrected ratio is representable, {cmd:bias_factor} is
missing and the corrected draw is retained. If a simulation
fails, {cmd:qba_confound} restores the random number generator state. If only
the file save fails, the draws remain consumed and the results remain in {cmd:r()}.


{marker remarks}{...}
{title:Remarks}

{pstd}
{bf:rrcd() vs. rrud().} Both options enter the one Schneeweiss (2006) eq. (1a)
bias factor: p1*RR + (1-p1) is identical to p1*(RR-1) + 1, so the same
numeric value gives the same correction. For a cohort risk ratio, supply the confounder prevalences
within the two exposure groups and the confounder-disease risk ratio. Applying
this RR bias factor to an OR or HR gives an approximation that can
be poor for common outcomes. {opt commonoutcome} changes only the E-value
calculation.

{pstd}
To reproduce Greenland's (1996, eq. 1-2) external odds-ratio adjustment,
use the confounder prevalences among {it:controls} in the two exposure
groups and a common confounder-disease {it:odds ratio} within exposure
strata. With these inputs the same algebra gives the adjusted OR. For example,
with 52 versus 28 cases per 100, the observed OR is 39/14. Control
prevalences 2/3 and 1/9 and a confounder-disease OR of 6 give an
adjusted OR of 1. Cohort prevalences 0.8 and 0.2 and a risk ratio of 3
instead give an approximate OR of 1.5.

{pstd}
{bf:E-value interpretation.} An E-value of 3.0 means that an unmeasured confounder
would need to be associated with both the exposure and the outcome by a risk
ratio of at least 3.0 each (above and beyond measured covariates) to explain
away the observed effect. Weaker confounding could not fully account for the
result. VanderWeele and Ding (2017) Table 3 is explicit that there is no
universal threshold: an E-value is interpreted against the
confounder-treatment and confounder-outcome associations that are plausible in
the setting at hand, and the natural comparison is the E-value each
{it:measured} covariate would produce had it been omitted. Two- and three-fold
associations are discussed there as examples, not as cut-points, so no
robustness grade is printed.

{pstd}
{bf:E-value for the CI bound.} The E-value for the CI bound closest to the
null answers a stricter question: how strong would confounding need to be to
shift the CI to include the null? This is the more conservative assessment.

{pstd}
{bf:E-values and the rare-outcome assumption.} VanderWeele and Ding (2017)
derive the E-value on the risk-ratio scale. Applying it directly to an odds or
hazard ratio is licensed by their Table 2 only when the outcome is rare (less
than about 15% by end of follow-up); for a common outcome the direct E-value is
too large, i.e. it overstates robustness. Specify {opt commonoutcome} to apply
the Table 2 conversion instead. The scale used is printed with the E-value.

{pstd}
{bf:Choosing rare or common outcome (for example, after msm).} {cmd:qba_confound}
does not infer outcome prevalence; you make two choices, and both change the
E-value (VanderWeele and Ding 2017, Table 2).

{phang2}
1. {bf:Measure.} Report what the model estimates. A pooled-logistic odds ratio from
a person-period model such as {cmd:msm_fit} is a ratio of per-period odds. It
approximates a discrete-time hazard ratio only when the per-period risk is
small, and in that case you should specify {cmd:measure(HR)}. After {cmd:logit},
{cmd:from_model measure(HR)} is accepted for this purpose. Use {cmd:measure(OR)} only for
an odds ratio of a binary outcome measured once, such as a case-control or
cross-sectional odds ratio.

{phang2}
2. {bf:Rare or common.} Judge it from the cumulative incidence of the outcome by
the end of follow-up in the analysis population (for example, one minus the
Kaplan-Meier survival at the last time, or the risk reported by
{cmd:msm_predict}), not from the per-period event rate. Below about 15% the
outcome is rare: omit {opt commonoutcome}, and the HR or OR enters the E-value
formula directly. At 15% or more specify {opt commonoutcome}.

{pstd}
What {opt commonoutcome} then does depends on the measure from step 1. With
{cmd:measure(HR)} it applies the hazard conversion (1-0.5^sqrt(HR)) /
(1-0.5^sqrt(1/HR)) ({cmd:r(evalue_conv)} is {cmd:hrcommon}); with {cmd:measure(OR)} it applies
sqrt(OR) ({cmd:sqrtor}). The two differ: for an estimate of 2,
{cmd:measure(HR) commonoutcome} gives an E-value of 2.61 and
{cmd:measure(OR) commonoutcome} gives 2.18, so choosing the wrong measure changes
the answer. The conversion used is printed with the E-value. When unsure of
prevalence, run with and without {opt commonoutcome}; the converted E-value is the
smaller, more conservative one.

{pstd}
{bf:Bounding factor.} For an unmeasured confounder U, let RR_EU be the
exposure-confounder association and RR_UD the confounder-outcome association,
both on the risk-ratio scale. Ding and VanderWeele (2016) show that confounding
cannot inflate the observed risk ratio by more than the joint bounding factor

{p 12 12 2}
BF = (RR_EU * RR_UD) / (RR_EU + RR_UD - 1)

{pstd}
so the true risk ratio is at least RR_obs / BF for an observed RR_obs above
1. The E-value is the common strength E = RR_EU = RR_UD at which BF equals the
observed risk ratio: setting E^2 / (2E - 1) = RR_obs and solving gives

{p 12 12 2}
E-value = RR_obs + sqrt(RR_obs * (RR_obs - 1))

{pstd}
For an observed risk ratio below 1, use 1/RR_obs. The {opt rrcd()} and {opt rrud()} bias
factors above are the bias for specific values of the confounder prevalences
and strength, whereas BF is the largest bias possible for given RR_EU and
RR_UD, so for binary-confounder parameters consistent with RR_EU and RR_UD the
bias factor is bounded by BF.

{pstd}
{bf:Linear models.} When {opt from_model} detects a supported additive model (e.g.,
{cmd:regress}), the correction is subtractive rather than multiplicative. Specify
{opt confeffect()} as the signed additive confounder-outcome effect. E-values are
not computed because they require a ratio measure. Unsupported link scales
such as probit and ordered logit are rejected.

{pstd}
{bf:After tmle or ltmle.} If a separately installed {cmd:tmle} or
{cmd:ltmle} command leaves active estimation results, run
{cmd:qba_confound} without {opt estimate()} or {opt from_model}. This is
intended for post-estimation sensitivity checks on the reported causal
contrast. For additive contrasts, specify
{opt p1()}, {opt p0()}, and {opt confeffect()} to apply a subtractive
correction. If a future or custom TMLE contract posts a ratio-scale measure,
{cmd:qba_confound, evalue} will use that ratio-scale contract for E-values.


{marker examples}{...}
{title:Examples}

{pstd}
{bf:Example 1: Simple confounding correction}

{phang2}{cmd:. qba_confound, estimate(1.5) p1(.4) p0(.2) rrcd(2.0)}{p_end}

{pstd}
{bf:Example 2: E-value only (no correction)}

{phang2}{cmd:. qba_confound, estimate(2.1) evalue ci_bound(1.3)}{p_end}

{pstd}
{bf:Example 3: Correction with E-value}

{phang2}{cmd:. qba_confound, estimate(1.5) measure(OR) p1(.4) p0(.2) rrcd(2.0) evalue ci_bound(1.1)}{p_end}

{pstd}
The same estimate when the outcome is common, so the odds ratio must enter the
E-value formula as sqrt(OR):

{phang2}{cmd:. qba_confound, estimate(1.5) measure(OR) evalue ci_bound(1.1) commonoutcome}{p_end}

{pstd}
A hazard ratio with a common outcome:

{phang2}{cmd:. qba_confound, estimate(1.5) measure(HR) evalue ci_bound(1.1) commonoutcome}{p_end}

{pstd}
{bf:Example 4: From estimation results}

{phang2}{cmd:. sysuse auto, clear}{p_end}
{phang2}{cmd:. logistic foreign mpg weight}{p_end}
{phang2}{cmd:. qba_confound, from_model coef(mpg) p1(.35) p0(.15) rrcd(1.8) evalue}{p_end}

{pstd}
{bf:Example 5: From a linear model (subtractive correction)}

{phang2}{cmd:. sysuse auto, clear}{p_end}
{phang2}{cmd:. regress price mpg weight}{p_end}
{phang2}{cmd:. qba_confound, from_model coef(weight) p1(.3) p0(.1) confeffect(500)}{p_end}

{pstd}
{bf:Example 6: After tmle or ltmle (optional integration)}

{pstd}
This example requires a separately installed {cmd:tmle} command. The same
pattern applies after {cmd:ltmle} when it leaves an active estimation contract.

{phang2}{cmd:. tmle x1 x2, outcome(y) treatment(a) nolog}{p_end}
{phang2}{cmd:. qba_confound, p1(.35) p0(.15) confeffect(.25)}{p_end}

{pstd}
E-values are available only when the active contract reports a ratio-scale
effect:

{phang2}{cmd:. qba_confound, evalue}{p_end}

{pstd}
{bf:Example 7: Probabilistic with distributions}

{phang2}{cmd:. qba_confound, estimate(1.5) p1(.4) p0(.2) rrcd(2.0)} ///{p_end}
{phang3}{cmd:reps(10000) dist_p1("beta 8 12") dist_p0("beta 4 16")} ///{p_end}
{phang3}{cmd:dist_rr("trapezoidal 1.5 1.8 2.2 3.0") seed(99999)}{p_end}

{pstd}
{bf:Example 8: Using the rrud() form of the bias factor}

{phang2}{cmd:. qba_confound, estimate(1.8) p1(.5) p0(.2) rrud(2.5)}{p_end}


{marker results}{...}
{title:Stored results}

{pstd}
{cmd:qba_confound} stores the following in {cmd:r()}:

{synoptset 22 tabbed}{...}
{p2col 5 22 26 2: Scalars (simple mode)}{p_end}
{synopt:{cmd:r(observed)}}observed measure of association{p_end}
{synopt:{cmd:r(corrected)}}corrected measure, when corrected{p_end}
{synopt:{cmd:r(bias_factor)}}bias factor (ratio measures only){p_end}
{synopt:{cmd:r(ratio)}}corrected / observed (ratio measures){p_end}
{synopt:{cmd:r(p1)}}confounder prevalence among exposed{p_end}
{synopt:{cmd:r(p0)}}confounder prevalence among unexposed{p_end}
{synopt:{cmd:r(rrcd)}}confounder-disease RR (if {opt rrcd()} given){p_end}
{synopt:{cmd:r(rrud)}}confounder-disease RR (if {opt rrud()} given){p_end}
{synopt:{cmd:r(confeffect)}}additive confounder effect (linear models){p_end}
{synopt:{cmd:r(evalue)}}E-value for point estimate (if {opt evalue} given){p_end}
{synopt:{cmd:r(evalue_ci)}}E-value for CI bound (when available){p_end}
{synopt:{cmd:r(evalue_rr)}}risk ratio the E-value formula was applied to{p_end}
{synopt:{cmd:r(ci_lower)}}lower CI bound ({opt from_model} or estimator contract){p_end}
{synopt:{cmd:r(ci_upper)}}upper CI bound ({opt from_model} or estimator contract){p_end}
{synopt:{cmd:r(se)}}source-estimate SE ({opt from_model}/contract){p_end}

{p2col 5 22 26 2: Scalars (probabilistic mode)}{p_end}
{synopt:{cmd:r(observed)}}observed measure of association{p_end}
{synopt:{cmd:r(corrected)}}median corrected measure{p_end}
{synopt:{cmd:r(mean)}}mean of corrected measures{p_end}
{synopt:{cmd:r(sd)}}standard deviation of corrected measures{p_end}
{synopt:{cmd:r(ci_lower)}}lower limit of systematic-error interval{p_end}
{synopt:{cmd:r(ci_upper)}}upper limit of systematic-error interval{p_end}
{synopt:{cmd:r(reps)}}number of replications requested{p_end}
{synopt:{cmd:r(n_valid)}}number of valid (non-missing) replications{p_end}
{synopt:{cmd:r(n_draw_invalid)}}number of draws with out-of-support parameters{p_end}
{synopt:{cmd:r(evalue)}}E-value for point estimate (if {opt evalue} given){p_end}
{synopt:{cmd:r(evalue_ci)}}E-value for CI bound (when available){p_end}
{synopt:{cmd:r(evalue_rr)}}risk ratio the E-value formula was applied to{p_end}
{synopt:{cmd:r(se)}}source-estimate SE ({opt from_model}/contract){p_end}

{p2col 5 22 26 2: Macros}{p_end}
{synopt:{cmd:r(measure)}}estimand: {cmd:OR}, {cmd:RR}, {cmd:HR}, {cmd:IRR}, or {cmd:coefficient}{p_end}
{synopt:{cmd:r(method)}}{cmd:simple} or {cmd:probabilistic}{p_end}
{synopt:{cmd:r(interval)}}{cmd:r(ci_*)} interval type (probabilistic only){p_end}
{synopt:{cmd:r(evalue_conv)}}E-value conversion (if {opt evalue} given){p_end}
{synopt:{cmd:r(correction_type)}}{cmd:subtractive} (linear models only){p_end}
{synopt:{cmd:r(source)}}estimator source ({cmd:tmle} or {cmd:ltmle}), when used{p_end}
{synopt:{cmd:r(cmd)}}active estimator command, when a contract is used{p_end}
{synopt:{cmd:r(outcome)}}outcome variable of the estimator contract{p_end}
{synopt:{cmd:r(treatment)}}treatment variable of the estimator contract{p_end}
{synopt:{cmd:r(estimand)}}estimand from the active estimator contract{p_end}


{title:References}

{phang}
Fox MP, MacLehose RF, Lash TL. {it:Applying Quantitative Bias Analysis to}
{it:Epidemiologic Data}. 2nd ed. Cham: Springer; 2021. Chapter 5. doi:10.1007/978-3-030-82673-4

{phang}
Schneeweiss S. Sensitivity analysis and external adjustment for unmeasured
confounders in epidemiologic database studies of
therapeutics. {it:Pharmacoepidemiol Drug Saf}. 2006;15(5):291-303. doi:10.1002/pds.1200

{phang}
Ding P, VanderWeele TJ. Sensitivity analysis without
assumptions. {it:Epidemiology}. 2016;27(3):368-377. doi:10.1097/EDE.0000000000000457

{phang}
VanderWeele TJ, Ding P. Sensitivity analysis in observational
research: introducing the
E-value. {it:Ann Intern Med}. 2017;167(4):268-274. doi:10.7326/M16-2607

{phang}
Greenland S. Basic methods for sensitivity analysis of
biases. {it:Int J Epidemiol}. 1996;25(6):1107-1116. doi:10.1093/ije/25.6.1107


{phang}
Fox MP, MacLehose RF, Lash TL. SAS and R code for probabilistic quantitative
bias analysis for misclassified binary variables and binary unmeasured
confounders. {it:Int J Epidemiol}. 2023;52(5):1624-1633. doi:10.1093/ije/dyad053


{title:Author}

{pstd}Timothy P Copeland, Karolinska Institutet{p_end}

{hline}
