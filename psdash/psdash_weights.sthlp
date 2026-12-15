{smcl}
{vieweralsosee "psdash" "help psdash"}{...}
{viewerjumpto "Syntax" "psdash_weights##syntax"}{...}
{viewerjumpto "Description" "psdash_weights##description"}{...}
{viewerjumpto "Options" "psdash_weights##options"}{...}
{viewerjumpto "Examples" "psdash_weights##examples"}{...}
{viewerjumpto "Stored results" "psdash_weights##results"}{...}
{viewerjumpto "Author" "psdash_weights##author"}{...}
{title:Title}

{p2colset 5 27 29 2}{...}
{p2col:{cmd:psdash weights} {hline 2}}Assess propensity-score weight stability{p_end}
{p2colreset}{...}

{marker syntax}{...}
{title:Syntax}

{p 8 17 2}
{cmd:psdash weights} [{it:treatment}] [{it:psvar}] {ifin}
[{cmd:,} {it:options}]

{pstd}
See {help psdash##subcommands:Subcommand syntax} for the full signature and
{help psdash##options:Options} for every option, default, and interaction.

{marker description}{...}
{title:Description}

{pstd}
{cmd:psdash weights} reports weight location, dispersion, effective sample
size, tail counts, and arm-specific ESS. It can also trim, truncate, or
stabilize weights into a new variable while leaving the source weights
unchanged.

{pstd}
The complete stored-result contract, including modification diagnostics and
machine-readable positivity findings, is listed under
{help psdash##results:Stored results}.

{marker options}{...}
{title:Options}

{phang}
{opt w:var(varname)} specifies existing diagnostic weights.

{phang}
{opt trim(#)} caps weights at the requested percentile; allowed values are
50 through 99.9, and any other value, including {cmd:trim(0)}, is an error
({cmd:r(198)}). It cannot be combined with {opt truncate()} or
{opt stabilize}.

{phang}
{opt trunc:ate(#)} truncates weights at the requested positive upper
value; {cmd:truncate(0)} or a negative value is an error ({cmd:r(198)}). It cannot be
combined with {opt trim()} or {opt stabilize}.

{phang}
{opt stab:ilize} requests ATE-stabilized weights. With auto-generated ATT or
ATC weights it is rejected; with supplied weights, the scale is not verified
and a caution is printed.

{phang}
{opt gen:erate(newvar)} names the modified-weight variable. It is required with
{opt trim()}, {opt truncate()}, or {opt stabilize}, and is an error without one
of them. It may not name the treatment, the {opt wvar()} variable, or any
propensity-score or {opt psvars()} variable, even with {opt replace}.

{phang}
{opt replace} permits replacing the requested generated variable.

{phang}
{opt ref:erence(#)} selects the multi-group reference arm. For a treatment coded 0/1
only {cmd:reference(0)} is allowed.

{phang}
{opt det:ail} adds the overall weight percentile distribution. The
per-arm N, mean, SD, minimum, maximum, and ESS are always displayed.

{phang}
{opt gr:aph} requests a weight-distribution graph. Histograms show each treatment
arm's within-arm fraction: a bar's height is the number of the arm's weights
in that bin divided by all of the arm's weights. When a long tail would
flatten the bulk of the distribution, the displayed range stops at a round
value and the graph note reports how many weights lie above it and the
maximum; the omitted weights still count in their arm's denominator, so the
displayed bars of a clipped arm sum to less than one. Every reported statistic
uses all weights. A dashed line marks weight = 1 and is explained in the graph
note when 1 lies inside the displayed range.

{phang}
{opt compact} is accepted for compatibility; histograms are always scaled to
within-arm fractions, so arm sizes do not distort the comparison.

{phang}
{opt sav:ing(filename)} saves the graph.

{phang}
{opt xlabel(numlist)} sets graph x-axis labels. The largest value is the upper limit
of the displayed range; weights above it are left out of the histogram and
counted in the graph note. If some arm has no weight at or below that value,
the range is not limited and a note says so. Only numbers are accepted (no
text labels or suboptions). Supplying {cmd:xscale()} (or {cmd:xsc()}) in {opt graphoptions()}
gives the user full control of the axis: nothing is omitted, no omission
note is added, and (unless {opt xlabel()} is also given) {cmd:psdash weights}
adds no x-axis labels or range of its own.

{phang}
{opt sch:eme(schemename)} sets the graph scheme.

{phang}
{opt graphopt:ions(string)} passes additional graph options.

{phang}
{opt name(string)} names the graph in memory.

{phang}
{opt xlsx(filename)} exports weight statistics to Excel. For a binary
treatment the sheet includes p99, the maximum-to-mean weight ratio, ESS by
arm, and, when {opt generate()} is used, the modified-weight statistics.

{phang}
{opt sheet(string)} sets the Excel sheet name: at most 31 bytes (a multibyte
character counts each byte), none of {cmd::} {cmd:\} {cmd:/} {cmd:?} {cmd:*} {cmd:[} {cmd:]}
or a double quote, backtick or dollar sign, no
leading or trailing apostrophe, and not the reserved name {cmd:History} (in any
case). It is checked before any computation; an invalid name is an error
({cmd:r(198)}).

{phang}
{opt esti:mand(string)} specifies {cmd:ate}, {cmd:att}, or {cmd:atc} (case does not matter).

{phang}
{opt ext:reme(# #)} sets the lower and upper extreme-weight cutoffs; default is
{cmd:10 20}. Supply exactly two positive values in ascending order.

{phang}
{opt psv:ars(varlist)} supplies generalized propensity-score components for a
multi-group treatment. For a binary 0/1 treatment it supplies the propensity
score: one variable is taken as P(A=1|X); two follow the ascending-level order,
P(A=0|X) then P(A=1|X), are checked for range and sum-to-1, and the second is
used. A positional propensity score must then be one of the {opt psvars()}
variables, or it is an error. On the treatment-plus-{opt wvar()} route, where no
propensity score is read, {opt psvars()} is not used and a note says so.

{phang}
{opt iivwc:omponent(string)} selects the iivw weight component: {cmd:treatment},
{cmd:final}, or {cmd:visit}. It requires verified iivw metadata and cannot be
combined with {opt wvar()}.

{pstd}
{opt _panel} is reserved for calls from {cmd:psdash combined}. It selects
dashboard display settings and leaves the diagnostic calculations unchanged.

{pstd}
{opt generate()} rejects {cmd:_all} and names with Stata's temporary variable
prefix, even with {opt replace} ({cmd:r(198)}).

{marker examples}{...}
{title:Examples}

{phang2}{cmd:. sysuse auto, clear}{p_end}
{phang2}{cmd:. logit foreign mpg weight length}{p_end}
{phang2}{cmd:. predict double ps, pr}{p_end}
{phang2}{cmd:. psdash weights foreign ps, detail}{p_end}
{phang2}{cmd:. psdash weights foreign ps, trim(95) generate(iptw95)}{p_end}

{marker results}{...}
{title:Stored results}

{synoptset 32 tabbed}{...}
{p2col 5 32 34 2: Scalars}{p_end}
{synopt:{cmd:r(N)}}observations assessed{p_end}
{synopt:{cmd:r(N_treated)}}treated observations{p_end}
{synopt:{cmd:r(N_control)}}control observations{p_end}
{synopt:{cmd:r(mean_wt)}}mean weight{p_end}
{synopt:{cmd:r(sd_wt)}}weight standard deviation{p_end}
{synopt:{cmd:r(min_wt)}}minimum weight{p_end}
{synopt:{cmd:r(max_wt)}}maximum weight{p_end}
{synopt:{cmd:r(cv)}}weight coefficient of variation{p_end}
{synopt:{cmd:r(ess)}}effective sample size{p_end}
{synopt:{cmd:r(ess_pct)}}ESS percentage{p_end}
{synopt:{cmd:r(ess_treated)}}treated-arm ESS{p_end}
{synopt:{cmd:r(ess_control)}}control-arm ESS{p_end}
{synopt:{cmd:r(ess_pct_treated)}}treated-arm ESS percentage{p_end}
{synopt:{cmd:r(ess_pct_control)}}control-arm ESS percentage{p_end}
{synopt:{cmd:r(n_extreme)}}weights above the lower cutoff{p_end}
{synopt:{cmd:r(n_very_extreme)}}weights above the upper cutoff{p_end}
{synopt:{cmd:r(pct_extreme)}}percent above the lower cutoff{p_end}
{synopt:{cmd:r(max_ratio)}}maximum-to-mean weight ratio{p_end}
{synopt:{cmd:r(extreme_hi)}}lower extreme-weight cutoff{p_end}
{synopt:{cmd:r(extreme_vhi)}}upper extreme-weight cutoff{p_end}
{synopt:{cmd:r(p1)}}first weight percentile{p_end}
{synopt:{cmd:r(p5)}}fifth weight percentile{p_end}
{synopt:{cmd:r(p95)}}95th weight percentile{p_end}
{synopt:{cmd:r(p99)}}99th weight percentile{p_end}
{synopt:{cmd:r(n_ps_boundary)}}PS values at 0 or 1, if available{p_end}
{synopt:{cmd:r(n_ps_near_boundary)}}PS near boundaries, if available{p_end}
{synopt:{cmd:r(n_wt_undefined)}}undefined generated weights{p_end}
{synopt:{cmd:r(n_wt_dropped)}}rows dropped for missing weight or PS{p_end}
{synopt:{cmd:r(new_mean)}}modified-weight mean, when generated{p_end}
{synopt:{cmd:r(new_sd)}}modified-weight SD, when generated{p_end}
{synopt:{cmd:r(new_min)}}modified-weight minimum, when generated{p_end}
{synopt:{cmd:r(new_max)}}modified-weight maximum, when generated{p_end}
{synopt:{cmd:r(new_cv)}}modified-weight CV, when generated{p_end}
{synopt:{cmd:r(new_ess)}}modified-weight ESS, when generated{p_end}
{synopt:{cmd:r(new_ess_pct)}}modified ESS percentage, when generated{p_end}
{synopt:{cmd:r(K)}}number of treatment groups{p_end}
{synopt:{cmd:r(N_group_{it:<level>})}}observations in each group{p_end}
{synopt:{cmd:r(ess_group_{it:<level>})}}ESS in each treatment group{p_end}
{synopt:{cmd:r(ess_pct_group_{it:<level>})}}ESS percentage in each group{p_end}
{synopt:{cmd:r(n_warnings)}}machine-readable findings{p_end}
{synopt:{cmd:r(n_excluded)}}observations excluded{p_end}
{synopt:{cmd:r(n_estimation)}}estimation-sample observations assessed{p_end}

{p2col 5 32 34 2: Macros}{p_end}
{synopt:{cmd:r(generate)}}generated weight variable{p_end}
{synopt:{cmd:r(wvar)}}weight variable{p_end}
{synopt:{cmd:r(treatment)}}treatment variable{p_end}
{synopt:{cmd:r(estimand)}}target estimand{p_end}
{synopt:{cmd:r(source)}}input-detection source{p_end}
{synopt:{cmd:r(iivwcomponent)}}selected iivw component{p_end}
{synopt:{cmd:r(levels)}}treatment-group levels{p_end}
{synopt:{cmd:r(reference)}}reference treatment group{p_end}
{synopt:{cmd:r(warnings)}}finding labels{p_end}

{pstd}
{cmd:r(n_ps_boundary)} and {cmd:r(n_ps_near_boundary)} are posted for a
two-level treatment (any coding) when a propensity score is available.

{marker author}{...}
{title:Author}

{pstd}Timothy P Copeland, Karolinska Institutet{p_end}

{title:Also see}

{psee}
Online:  {helpb psdash}, {helpb psdash_balance}, {helpb psdash_support}

{hline}
