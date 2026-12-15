{smcl}
{vieweralsosee "psdash" "help psdash"}{...}
{viewerjumpto "Syntax" "psdash_balance##syntax"}{...}
{viewerjumpto "Description" "psdash_balance##description"}{...}
{viewerjumpto "Options" "psdash_balance##options"}{...}
{viewerjumpto "Examples" "psdash_balance##examples"}{...}
{viewerjumpto "Stored results" "psdash_balance##results"}{...}
{viewerjumpto "Author" "psdash_balance##author"}{...}
{title:Title}

{p2colset 5 27 29 2}{...}
{p2col:{cmd:psdash balance} {hline 2}}Assess covariate balance before and after weighting{p_end}
{p2colreset}{...}

{marker syntax}{...}
{title:Syntax}

{p 8 17 2}
{cmd:psdash balance} [{it:treatment}] [{it:psvar}] {ifin}
[{cmd:,} {it:options}]

{pstd}
See {help psdash##subcommands:Subcommand syntax} for the full signature and
{help psdash##options:Options} for every option, default, and interaction.

{marker description}{...}
{title:Description}

{pstd}
{cmd:psdash balance} reports standardized mean differences, variance ratios,
and optional Kolmogorov-Smirnov distances. Binary-variable variances use the
Bernoulli definition, and weighted continuous variances use a scale-invariant
unbiased weighted estimator. See {help psdash##remarks:Remarks} for the method.

{pstd}
The {bf:SMD status} column judges SMD alone. The panel verdict also counts variance
imbalance. A one-arm zero variance gives VR = 0 or an infinite ratio ({cmd:.a} in
returned matrices and maximum VR scalars); both are flagged. Both-arm zero
variances remain undefined and unflagged for VR. A covariate constant on the
analysis sample reports SMD 0, VR missing and KS 0.

{pstd}
The complete stored-result contract, including {cmd:r(balance)} and
{cmd:r(smd)}, is listed under {help psdash##results:Stored results}.

{marker options}{...}
{title:Options}

{phang}
{opt cov:ariates(varlist)} specifies covariates to assess and accepts
factor-variable and interaction notation. Base levels and omitted terms
({cmd:o.}) are not assessed. An interaction cell is a base column only when
every factor in it is at its base level; a cell such as {cmd:1b.cat#c.x} in a
design without main effects is estimated and is assessed.

{phang}
{opt w:var(varname)} specifies existing adjustment weights. It is mutually
exclusive with {opt matched}; when omitted, weights can be generated from an
available propensity score unless {opt nowvar} or {opt noweights} is specified.

{phang}
{opt match:ed} requests matched-sample standardization. It cannot be combined
with {opt wvar()}.

{phang}
{opt thr:eshold(#)} sets the absolute-SMD cutoff; default is {cmd:0.1} and
the value must be positive.

{phang}
{opt now:var} suppresses automatic weight construction.

{phang}
{opt now:eights} is a compatibility alias for {opt nowvar}.

{phang}
{opt ref:erence(#)} selects the multi-group reference arm. For a treatment coded 0/1
only {cmd:reference(0)} is allowed.

{phang}
{opt xlsx(filename)} exports the balance table to an Excel workbook. Values are
numeric cells; an infinite variance ratio ({cmd:.a}) is written as the text
{cmd:inf}, and an undefined statistic is an empty cell.

{phang}
{opt sheet(string)} sets the Excel sheet name: at most 31 bytes (a multibyte
character counts each byte), none of {cmd::} {cmd:\} {cmd:/} {cmd:?} {cmd:*} {cmd:[} {cmd:]}
or a double quote, backtick or dollar sign, no
leading or trailing apostrophe, and not the reserved name {cmd:History} (in any
case). It is checked before any computation; an invalid name is an error
({cmd:r(198)}).

{phang}
{opt love:plot} requests a Love plot of raw and, when weights are applied, adjusted
SMDs. The x axis is fitted to the data (it always includes 0, the threshold,
and every plotted SMD), the rows are spaced in proportion to the number of
covariates, and a light band marks {bf:|SMD| < }{opt threshold()}. Multi-group plots
offset the comparisons vertically within each covariate row and join each
hollow (unadjusted) marker to its solid (adjusted) marker with a thin
line. Multi-group contrasts are named with the treatment's value labels, shown
verbatim, or with numeric codes for unlabelled levels. Rows are labelled with
each covariate's variable label (factor levels as {it:label}{cmd::} {it:value label}), or with
its name when it has no label. Labels over 40 characters are shortened with
{cmd:...}; a label shared by two rows gets the variable name appended.

{phang}
{opt varn:ames} labels Love-plot rows and distribution panels with variable
names instead of variable labels.

{phang}
{opt nogr:aph} suppresses every balance graph; {opt loveplot},
{opt strategies()}, {opt distribution()}, and {opt saving()} are then ignored
with a note. Tables and stored results are unchanged.

{phang}
{opt sav:ing(filename)} saves the requested graph.

{phang}
{opt sch:eme(schemename)} sets the graph scheme. Series colours follow the
scheme in effect (or {cmd:set scheme}).

{phang}
{opt graphopt:ions(string)} passes additional graph options.

{phang}
{opt f:ormat(string)} sets the displayed numeric format; default is {cmd:%6.3f}.

{phang}
{opt ti:tle(string)} sets the table or graph title.

{phang}
{opt name(string)} names the graph in memory; default is {cmd:psdash_balance}.

{phang}
{opt ks} displays Kolmogorov-Smirnov distances: raw and, when weights are
applied, adjusted (weighted empirical CDF) columns.

{phang}
{opt esti:mand(string)} specifies {cmd:ate}, {cmd:att}, or {cmd:atc} (case does not matter).

{phang}
{opt smdm:atrix(name)} names a matrix that receives SMD results. The matrix is
also returned in {cmd:r(smd)}.

{phang}
{opt strat:egies(string)} selects a space-separated subset of {cmd:raw},
{cmd:ate}, {cmd:att}, and {cmd:atc} for the Love plot. It requires a
propensity score and a treatment coded 0/1. A strategy whose weight is
undefined for an exact 0 or 1 propensity score exits with error 459, and a
strategy whose weights are all zero in one arm (every control PS 0 under
{cmd:att}, every treated PS 1 under {cmd:atc}) exits with error 198; both
errors come after the balance table and its stored results are posted.

{phang}
{opt dist:ribution(varlist)} selects assessed covariates for distribution plots and
is available for a treatment coded 0/1 only. Each covariate gets one density
panel (weighted: solid, raw: lighter dashed, one hue per arm); panels share a
single legend. Without {opt title()} the combined figure is titled "Covariate
Distributions: Raw vs Weighted" when weights are used and "Covariate
Distributions: Treated vs Control" without weights. The figure is named
{it:name}{cmd:_dist}. With one variable the panel is the figure: it is named {it:name}{cmd:_dist}
and takes {opt title()} when given. {opt name()} must leave room for the graph suffix: at
most 27 characters with one variable, 26 with 2-9, and 25 with 10 or more; a
longer name is refused before any output ({cmd:r(198)}).

{phang}
{opt vrb:ounds(# #)} sets the lower and upper variance-ratio cutoffs; default is
{cmd:0.5 2.0}. Supply exactly two positive values in ascending order.

{phang}
{opt psv:ars(varlist)} supplies generalized propensity-score components for a
multi-group treatment. For a binary 0/1 treatment it supplies the propensity
score: one variable is taken as P(A=1|X); two follow the ascending-level order,
P(A=0|X) then P(A=1|X), are checked for range and sum-to-1, and the second is
used. A positional propensity score must then be one of the {opt psvars()}
variables, or it is an error. On the treatment-plus-{opt wvar()} route, where no
propensity score is read, {opt psvars()} is not used and a note says so.

{pstd}
{opt _panel} is reserved for calls from {cmd:psdash combined}. It selects
dashboard display settings and leaves the diagnostic calculations unchanged.

{marker examples}{...}
{title:Examples}

{phang2}{cmd:. sysuse auto, clear}{p_end}
{phang2}{cmd:. logit foreign mpg weight length}{p_end}
{phang2}{cmd:. predict double ps, pr}{p_end}
{phang2}{cmd:. psdash balance foreign ps, covariates(mpg weight length)}{p_end}
{phang2}{cmd:. psdash balance foreign ps, covariates(i.rep78 c.weight##c.length) nowvar}{p_end}

{marker results}{...}
{title:Stored results}

{synoptset 32 tabbed}{...}
{p2col 5 32 34 2: Scalars}{p_end}
{synopt:{cmd:r(N)}}observations assessed{p_end}
{synopt:{cmd:r(N_treated)}}treated observations{p_end}
{synopt:{cmd:r(N_control)}}control observations{p_end}
{synopt:{cmd:r(max_smd_raw)}}maximum raw absolute SMD{p_end}
{synopt:{cmd:r(max_smd_adj)}}maximum adjusted |SMD| (weighted){p_end}
{synopt:{cmd:r(max_vr_raw)}}most deviant raw variance ratio{p_end}
{synopt:{cmd:r(max_vr_adj)}}most deviant adjusted VR, weighted{p_end}
{synopt:{cmd:r(n_imbalanced)}}SMD above cutoff or undefined{p_end}
{synopt:{cmd:r(n_vr_imbalanced)}}variance-ratio findings{p_end}
{synopt:{cmd:r(n_vr_imbalanced_raw)}}raw variance-ratio findings{p_end}
{synopt:{cmd:r(n_vr_imbalanced_adj)}}adjusted VR findings, weighted{p_end}
{synopt:{cmd:r(n_binary_vr)}}binary covariates excluded from VR{p_end}
{synopt:{cmd:r(max_ks_raw)}}maximum raw KS distance{p_end}
{synopt:{cmd:r(max_ks_adj)}}maximum adjusted KS (weighted){p_end}
{synopt:{cmd:r(threshold)}}absolute-SMD cutoff used{p_end}
{synopt:{cmd:r(n_ps_boundary)}}PS values exactly 0 or 1{p_end}
{synopt:{cmd:r(n_ps_near_boundary)}}PS values near 0 or 1{p_end}
{synopt:{cmd:r(n_wt_undefined)}}undefined generated-weight count{p_end}
{synopt:{cmd:r(n_wt_dropped)}}rows dropped for missing weight or PS{p_end}
{synopt:{cmd:r(n_cov_incomplete)}}covariates with incomplete data{p_end}
{synopt:{cmd:r(n_cov_min)}}smallest covariate-specific sample{p_end}
{synopt:{cmd:r(K)}}number of treatment groups{p_end}
{synopt:{cmd:r(N_group_{it:<level>})}}observations in each treatment group{p_end}
{synopt:{cmd:r(n_vr_contrasts_imbalanced)}}multi-group VR findings{p_end}
{synopt:{cmd:r(n_warnings)}}machine-readable findings{p_end}
{synopt:{cmd:r(n_excluded)}}observations excluded{p_end}
{synopt:{cmd:r(n_estimation)}}estimation-sample observations assessed{p_end}

{pstd}
{cmd:r(max_smd_raw)}, {cmd:r(max_smd_adj)}, {cmd:r(max_ks_raw)}, and
{cmd:r(max_ks_adj)} are missing when no covariate has a defined value.
{p_end}

{p2col 5 32 34 2: Macros}{p_end}
{synopt:{cmd:r(treatment)}}treatment variable{p_end}
{synopt:{cmd:r(estimand)}}target estimand{p_end}
{synopt:{cmd:r(source)}}input-detection source{p_end}
{synopt:{cmd:r(varlist)}}covariates assessed{p_end}
{synopt:{cmd:r(wvar)}}weight variable{p_end}
{synopt:{cmd:r(vr_na_vars)}}binary covariates excluded from VR{p_end}
{synopt:{cmd:r(cov_miss_vars)}}covariates with incomplete data{p_end}
{synopt:{cmd:r(levels)}}treatment-group levels{p_end}
{synopt:{cmd:r(reference)}}reference treatment group{p_end}
{synopt:{cmd:r(warnings)}}finding labels{p_end}

{p2col 5 32 34 2: Matrices}{p_end}
{synopt:{cmd:r(balance)}}complete balance results{p_end}
{synopt:{cmd:r(smd)}}raw and adjusted SMDs{p_end}

{pstd}
{cmd:r(n_ps_boundary)} and {cmd:r(n_ps_near_boundary)} are posted for two-level
treatments (any coding) and not when K > 2. {cmd:r(max_vr_raw)} and
{cmd:r(max_vr_adj)} are missing when no covariate has an assessable variance
ratio (all two-level or constant).

{marker author}{...}
{title:Author}

{pstd}Timothy P Copeland, Karolinska Institutet{p_end}

{title:Also see}

{psee}
Online:  {helpb psdash}, {helpb psdash_overlap}, {helpb psdash_weights}

{hline}
