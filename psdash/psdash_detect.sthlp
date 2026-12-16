{smcl}
{vieweralsosee "psdash" "help psdash"}{...}
{viewerjumpto "Syntax" "psdash_detect##syntax"}{...}
{viewerjumpto "Description" "psdash_detect##description"}{...}
{viewerjumpto "Options" "psdash_detect##options"}{...}
{viewerjumpto "Examples" "psdash_detect##examples"}{...}
{viewerjumpto "Stored results" "psdash_detect##results"}{...}
{viewerjumpto "Author" "psdash_detect##author"}{...}
{title:Title}

{p2colset 5 26 28 2}{...}
{p2col:{cmd:psdash detect} {hline 2}}Inspect the resolved diagnostic inputs{p_end}
{p2colreset}{...}

{marker syntax}{...}
{title:Syntax}

{p 8 17 2}
{cmd:psdash detect} [{it:treatment}] [{it:psvar}] {ifin}
[{cmd:,} {it:options}]

{pstd}
See {help psdash##subcommands:Subcommand syntax} for the full signature and
{help psdash##options:Options} for every option and detection rule.

{marker description}{...}
{title:Description}

{pstd}
{cmd:psdash detect} resolves treatment, propensity score, covariates, weights,
estimand, multi-group metadata, and longitudinal producer metadata without
running diagnostic calculations. It is the inspection form of
{cmd:psdash combined, dryrun}.

{pstd}
The complete return contract is listed under
{help psdash##results:Stored results}.

{pstd}
If the requested sample is empty, or no observation has usable resolved inputs,
the command exits with {cmd:r(2000)} instead of returning a partial detection.

{pstd}
If the dataset carries a saved {cmd:tmle} or {cmd:ltmle} contract while a
{cmd:teffects}, {cmd:logit}, {cmd:probit}, or {cmd:mlogit} fit is active, the two
propensity models are ambiguous and detection without variables is an error; name the
treatment and propensity-score variables explicitly.

{pstd}
After {cmd:teffects} or {cmd:mlogit}, detection checks the treatment codes
against the fitted levels. If you recode the treatment, refit the model
before requesting predictions.

{marker options}{...}
{title:Options}

{phang}
{opt cov:ariates(varlist)} supplies covariates instead of auto-detecting them and
accepts factor-variable and interaction notation.

{phang}
{opt w:var(varname)} supplies an existing diagnostic weight variable. Without it,
weights generated after a {cmd:teffects}, {cmd:logit}, {cmd:probit}, or {cmd:mlogit} fit
with {cmd:[pweight=]} or {cmd:[iweight=]} are the inverse-probability weight times the
fit's sampling weight. An {cmd:[fweight=]} is a row count, not a multiplier, so it is
never folded: when psdash reads a {cmd:teffects}, {cmd:logit}, {cmd:probit}, or
{cmd:mlogit} fit with {cmd:[fweight=]} and would generate weights from it, the
command exits with an error. To include the frequency weight, {cmd:expand} the
data, or name the treatment and PS and give {opt wvar()}. When the treatment and
PS are named, psdash does not read the fit, so no sampling weight is folded.

{phang}
{opt esti:mand(string)} specifies {cmd:ate}, {cmd:att}, or {cmd:atc} (any case; {cmd:r(estimand)}
is returned in lower case); when omitted, the detector uses the
supported estimation or producer context. After {cmd:iivw_weight}, {cmd:msm_weight},
{cmd:tte_weight}, or {cmd:ltmle} without {opt wvar()}, a value that disagrees with the
producer's estimand is an error, because the producer's weight targets its own estimand.

{phang}
{opt ref:erence(#)} selects the multi-group reference arm; it takes one level. For a
treatment coded 0/1 only {cmd:reference(0)} is allowed. After {cmd:teffects ..., atet} on a
treatment not coded 0/1, the default reference is the fit's control arm {cmd:e(control)}
when there are two levels and its ATET target arm {cmd:e(treated)} when there are
more. A conflicting {opt reference()} requires an explicit {opt estimand()}.

{phang}
{opt psv:ars(varlist)} supplies generalized propensity-score components, one per
treatment level in ascending order. For a treatment coded 0/1 with two variables, they
are P(A=0|X) then P(A=1|X), and a positional propensity score must be the
second. After {cmd:teffects}, {cmd:tmle}, or {cmd:ltmle}, which supply their own scores,
{opt psvars()} without a treatment variable is an error.

{pstd}
Each score component must have a distinct variable name. Detection checks
the score range in the analysis sample and requires nonnegative supplied
weights with positive weight in each arm. These checks also apply to
{cmd:combined, dryrun}. An active producer must supply its own contract
version. Saved dataset metadata cannot substitute for a missing fit version.

{marker examples}{...}
{title:Examples}

{phang2}{cmd:. sysuse auto, clear}{p_end}
{phang2}{cmd:. logit foreign mpg weight length}{p_end}
{phang2}{cmd:. predict double ps, pr}{p_end}
{phang2}{cmd:. psdash detect foreign ps, covariates(mpg weight length)}{p_end}
{phang2}{cmd:. psdash detect ps, covariates(i.rep78 c.weight##c.length)}{p_end}

{marker results}{...}
{title:Stored results}

{synoptset 32 tabbed}{...}
{p2col 5 32 34 2: Scalars}{p_end}
{synopt:{cmd:r(n_covariates)}}number of covariates resolved{p_end}
{synopt:{cmd:r(psvar_auto)}}automatic-PS indicator{p_end}
{synopt:{cmd:r(multigroup)}}multi-group treatment indicator{p_end}
{synopt:{cmd:r(longitudinal)}}longitudinal-contract indicator{p_end}
{synopt:{cmd:r(K)}}group count, multigroup{p_end}
{synopt:{cmd:r(n_estimation)}}estimation-sample observations{p_end}
{synopt:{cmd:r(n_excluded)}}observations outside {cmd:e(sample)}{p_end}

{p2col 5 32 34 2: Macros}{p_end}
{synopt:{cmd:r(source)}}input-detection source{p_end}
{synopt:{cmd:r(treatment)}}treatment variable{p_end}
{synopt:{cmd:r(psvar)}}propensity-score variable{p_end}
{synopt:{cmd:r(covariates)}}covariates resolved{p_end}
{synopt:{cmd:r(wvar)}}diagnostic weight variable{p_end}
{synopt:{cmd:r(weight_role)}}role of {cmd:r(wvar)} after msm{p_end}
{synopt:{cmd:r(estimand)}}target estimand{p_end}
{synopt:{cmd:r(levels)}}treatment-group levels, multigroup{p_end}
{synopt:{cmd:r(reference)}}reference group, multigroup{p_end}
{synopt:{cmd:r(iivwcomponent)}}selected iivw component{p_end}
{synopt:{cmd:r(id)}}longitudinal identifier{p_end}
{synopt:{cmd:r(riskvar)}}msm risk-set indicator{p_end}
{synopt:{cmd:r(psexact)}}tte constant-action marker{p_end}
{synopt:{cmd:r(period)}}period variable{p_end}
{synopt:{cmd:r(regime)}}regime metadata{p_end}
{synopt:{cmd:r(method)}}producer method metadata{p_end}
{synopt:{cmd:r(contract_version)}}producer contract version{p_end}

{pstd}
{cmd:r(n_estimation)} counts observations in the estimation sample and
{cmd:r(n_excluded)} counts requested observations outside {cmd:e(sample)}, both
after {cmd:teffects}/{cmd:logit}/{cmd:probit}/{cmd:mlogit} auto-detection.

{pstd}
{cmd:r(weight_role)} is {cmd:analysis}, {cmd:treatment}, or {cmd:user-supplied}. {cmd:r(riskvar)} is set
when the producer supplies a risk-set indicator (msm). {cmd:r(id)}, {cmd:r(period)},
{cmd:r(regime)}, {cmd:r(method)}, {cmd:r(contract_version)}, and {cmd:r(riskvar)} are
posted only for longitudinal contracts ({cmd:r(longitudinal)}=1). So is
{cmd:r(psexact)}, when the producer marks constant-action scores (tte).

{marker author}{...}
{title:Author}

{pstd}Timothy P Copeland, Karolinska Institutet{p_end}

{title:Also see}

{psee}
Online:  {helpb psdash}, {helpb psdash_combined}

{hline}
