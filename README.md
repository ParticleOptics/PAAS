# PAAS data analysis

The PAAS-4λ measures the acoustic response to modulated light absorption. The
lock-in amplifier records the in-phase and quadrature components, X and Y,
and the signal magnitude, R. The analysis separates the aerosol contribution
from the instrumental background, normalises the signal by laser power and
calibration sensitivity, and calculates wavelength-resolved absorption and
the absorption Ångström exponent (AAE).

This document follows that conversion from recorded data to the saved
campaign statistics. The explanations of resonance and microphone-humidity
corrections are adapted from the manuscript Supplementary Information (SI).

## Running the analysis

In [run/run_campaign.m](PAAS%20main/run/run_campaign.m), select the instrument, campaign,
absorption method (`corr_method`), averaging interval in hours (`time_av`)
and diagnostic figures. On first use, copy
[config/local_config.example.json](PAAS%20main/config/local_config.example.json) to
`config/local_config.json` and enter the input and output directories. Local
paths are excluded from version control.

[config/instrument_config.json](PAAS%20main/config/instrument_config.json) contains the
scientific settings: relay states, calibration constants, phase targets,
power attenuation, rejected periods and clock corrections. Instrument
defaults are loaded first; campaign settings override fields with the same
name. Dated wavelength-specific overrides are then applied during processing.

Run the campaign script in MATLAB. It resolves paths relative to its own
location. The principal output is `TT_statistics`, saved as
`<campaign>_PAAS_statistics_<time_av>h_average.mat` in the configured output
directory. Changing a setting does not regenerate an existing result; the
analysis must be rerun.

## Local folders for calibration and frequency scans

Each user creates their own `PAAS main/config/local_config.json` from
`local_config.example.json`. For each instrument, set these fields alongside
its campaign settings:

```json
"PAAS-4L-02-004": {
  "no2_calibration_data_folder": "/path/to/calibration/data",
  "no2_calibration_results_folder": "/path/to/calibration/results",
  "frequency_scan_data_folder": "/path/to/scans/data",
  "frequency_scan_results_folder": "/path/to/scans/results"
}
```

`PAAS_NO2_calibration.m` selects these folders using the dataset's
`instrument_id`. `PAAS_Scan_Plot.m` uses its selected `instrument_id`.
The calibration JSON stores input filenames and scan MAT filenames, not
personal directory paths. Absolute paths, `~/` paths, and paths relative to
`local_config.json` are supported for these four fields. Missing settings
produce an error identifying the field to fill in. Output folders are
created when the script runs; input data must already exist.

For the 10 December instrument-004 calibration, run
`PAAS characterization/run_calibration_004.m`. Its intervals and phase
targets are in `calibration_periods.json`. Adding folders for an instrument
does not enable corrections: microphone RH and scan-anchored resonance
corrections remain restricted to instrument 005. The personal local config
is ignored by Git; share the example config and scientific settings.

## Recorded data and time alignment

[load_raw_data.m](PAAS%20main/src/io/load_raw_data.m) imports the CSV files in the selected
folder, concatenates their records and sorts them by `TimeStamp`.
[import_PAAS.m](PAAS%20main/src/io/import_PAAS.m) checks the number of fields in each row.
Malformed records are omitted through a temporary validated copy, with their
number reported in a warning. The original files remain unchanged.

The quantities needed to interpret the signal are:

| Recorded quantity | Role in the analysis |
|---|---|
| `X`, `Y`, `R` | Lock-in signal components and magnitude, in volts |
| `Power` | Laser power in watts, subject to the configured attenuation correction |
| `Laser`, `Laser_WaveLength` | Acquisition channel and wavelength in nanometres |
| `Laser_Frequency`, `Lockin_Phasing`, `Lockin_Gain` | Modulation frequency, electronic phase setting and gain |
| `Temperature`, `Humidity` | Downstream temperature in °C and relative humidity in percent |
| `Relay1`, `Relay2` | Identification of sample and particle-free background periods |
| `TimeStamp` | Instrument time, interpreted using the campaign clock settings |

Clock corrections precede sample/background selection.
[apply_time_corrections.m](PAAS%20main/src/processing/apply_time_corrections.m) assigns the
input time zone, applies configured index-based and dated shifts, then applies
any time-zone conversion, constant offset and linear clock drift. The result
is sorted again. Hyytiälä is expressed on a fixed UTC+2 clock; the configured
summer-time shifts are distinct from a change of the instrument clock to UTC.
Duplicated times during an autumn clock change require the documented
occurrence-specific treatment. Index-based shifts depend on the imported
record ordering and must be checked when the input collection changes.

## Phase reference, calibration and laser power

The complex signal is

$$
Z=X+iY.
$$

The phase reference determines which component is interpreted as absorption.
For configured channels and periods,
[apply_raw_corrections.m](PAAS%20main/src/processing/apply_raw_corrections.m) rotates the
signal from the recorded lock-in setting to the calibration target:

$$
Z'=Z\exp(i\Delta\phi),\qquad
\Delta\phi=\phi_{\rm target}-\phi_{\rm lockin}.
$$

The rotation mixes X and Y but preserves their vector magnitude. The recorded
lock-in setting is distinct from the measured signal phase, which is obtained
from `atan2(Y,X)`. A common target applies only to the channels and dates
specified in the configuration.

Laser-power readings are rescaled from the recorded power-meter attenuation
to the wavelength-specific target:

$$
P=P_{\rm raw}\,10^{(A_{\rm target}-A_{\rm raw})/10},
$$

where A is attenuation in decibels. Dated optical configurations can override
the instrument-level target. This changes the absorption coefficient because
the signal is subsequently divided by P.

The gain and calibration conversion in
[calculate_b_abs.m](PAAS%20main/src/physics/calculate_b_abs.m) is

$$
g=\frac{G_{\rm calibration}}{G_{\rm lockin}},\qquad
Z_c=\frac{gZ'}{P C_{\rm cell}},\qquad
R_c=\frac{gR}{P C_{\rm cell}}.
$$

Here Ccell is the calibration-derived cell constant, and the converted
components have units of inverse metres. The code retains the raw field name
`Calbration_CellConstant`. The cell constant and its associated gain and
laser-power convention must be used together. The empirical calibration
already contains the modulation and lock-in amplitude conventions; no
additional Fourier or peak-to-RMS factor is applied to aerosol absorption.

The PAAS-4L-02-005 configuration uses the pooled 515 nm calibration,
`c_cell_soll = 76654` at gain 300, for all wavelengths within the configured
periods. There is no separate 405 nm override. Photolysis treatment belongs to the NO₂ calibration that
determines Ccell; it is not applied again to ambient aerosol signals.

The code also supports campaign-specific `signal_corrections`, each
with a wavelength, period and dimensionless factor multiplying X, Y and R.
These entries represent separately quantified signal changes. Their physical
basis must be distinct from the scan-based resonance correction to avoid
applying the same adjustment twice. Overlapping factors multiply; an empty
list applies no scaling.

### Rejected measurements

Documented interlock-failure periods have their laser power set to `NaN`.
Where a minimum-power filter is configured, the reference is a high-state
percentile calculated separately for each channel:

$$
P_{{\rm min},\lambda}
=f_{\rm min}\operatorname{percentile}_{p}(P_\lambda).
$$

Power below this threshold is also set to `NaN`, preventing division by
near-zero power from producing large absorption artefacts. Payerne uses
`f_min = 0.5` and the 90th percentile. The pre-filter power is retained as
`Power_before_quality_filter` for diagnostics, and the routine reports the
threshold and number of rejected records.

Sample and background states are instrument-specific. In the analysis,
all records before the first valid background are removed. A `(0,0)` relay
record restarts this exclusion until the next background, for every campaign.

## Background subtraction and absorption

Background contributions can have a different phase from the aerosol signal.
Subtracting X and Y in the complex domain preserves this distinction. With
the default `corr_method = 3`, the aerosol-relevant signal is the real part
of the background-subtracted vector, aligned with the calibrated phase axis.

The code averages valid, power- and gain-normalised observations separately
for each laser within each contiguous sample or background relay block.
A block also ends at a backward timestamp or a data gap longer than five
minutes. This permits variable block lengths and missing wavelength records
without combining separate operating periods.

Each block is assigned its midpoint time. The background at a sample midpoint
is linearly interpolated between the surrounding background means:

$$
Z_{\rm net}(t)=\overline{Z}_{c,\rm sample}(t)-Z_{c,\rm BG}(t),
\qquad b_{\rm abs}=\operatorname{Re}\{Z_{\rm net}\}.
$$

The nearer background receives greater weight. At the midpoint between two
backgrounds, this equals their arithmetic mean. Outside the available range,
or between backgrounds separated by more than
`maximum_background_pair_gap_hours` (six hours by default), the nearer
available endpoint is used. This avoids imposing a linear background drift
across a long outage. The diagnostic phase is `arg(Z_net)`, reported in degrees.

Other methods retain different parts of the signal:

| `corr_method` | Quantity before any resonance or STP correction |
|---|---|
| `1` | Mean recorded R minus interpolated background R, after normalisation |
| `2` | Magnitude of the sample mean complex signal minus magnitude of the interpolated background |
| `3` | Real component of the complex difference |
| `4` | Magnitude of the complex difference |

These quantities are not interchangeable near zero absorption. In
particular, taking a magnitude removes the sign of a weak signal. Negative
values from method 3 are retained in the absorption statistics, although they
cannot enter the logarithmic AAE fit.

## Temperature and humidity corrections

Temperature and humidity can change the acoustic response and microphone
sensitivity. The following two corrections are implemented
for PAAS-4L-02-005, used in the Pallas and Hyytiälä analysis. They are assigned
in separate calls in `run_campaign.m`; neither call overwrites the recorded
X, Y or R. Other instruments do not receive these corrections.

### Microphone sensitivity to humidity

The sensitivity of the microphone can increase with RH, enhancing the
measured photoacoustic signal. The SI adopts the Knowles EK-series typical
coefficient of kH = 0.02 dB per percentage point RH, specified without
condensation, for the EK-3029 microphone used in PAAS-4λ. The related
measurements of [Langridge et al. (2013)](https://doi.org/10.1080/02786826.2013.827324)
support the need to distinguish microphone sensitivity from aerosol-related
humidity effects; their measured response is not substituted for the
manufacturer coefficient.

To correct for this effect, the microphone signal is normalised to a
calibration reference RH:

$$
F_H(H)=10^{-k_H(H-H_\ast)/20},\qquad Z_H=F_H(H)Z'.
$$

H is measured downstream RH in percent. The reference H* = 1.554% is the
equivalent RH retaining the pooled 515 nm NO₂-calibration slope. Downstream RH
is used as a proxy for conditions at the microphone, without conversion using
an assumed temperature offset.

`add_microphone_rh_factors.m` assigns the factor. In the absorption calculation,
sample and background records are corrected separately before averaging and
complex subtraction. The same factor scales X, Y and R, preserving phase.
Missing RH, RH below zero or RH at or above 100% produces an undefined factor.
The same sensitivity treatment is applied in the background statistics.

Uncertainty from applying a typical manufacturer coefficient to the
individual microphone and from using downstream RH as a proxy has not been
quantified. This correction does not compensate for evaporation of
particle-bound water or for humidity-induced changes in resonance frequency.

### Acoustic resonance and temperature

Gas temperature changes shift the acoustic resonance frequency through a
change in the speed of sound. For fixed gas composition and cell geometry,
f₀ is approximately proportional to the square root of absolute temperature.
At a fixed modulation frequency, detuning reduces the photoacoustic response
relative to its resonant maximum. This physical argument follows the SI and
[Miklós et al. (2001)](https://doi.org/10.1063/1.1353198).

Frequency scans with NO₂-containing gas provide sufficient absorption to
characterise the resonance. The scan analysis fits an ordinary
Lorentzian to the squared lock-in magnitude:

$$
R^2(f)=\frac{R_0^2}{1+[2Q(f-f_0)/f_0]^2},\qquad
Q=\frac{f_0}{\Delta f},
$$

where Δf is the full width at half maximum of R². A lower Q corresponds to a
broader resonance and reduces sensitivity to shifts in f₀. As in the SI,
Q = 22 near 25 °C gives an amplitude within approximately 5% of its maximum
for temperature changes of about ±4.5 K, if modulation initially matches the
resonance. The scan fit has no fitted background term or prior background
subtraction. Numerical convergence alone does not establish a suitable
reference: the measured curve and residuals must also support the fit.

To correct for detuning, the analysis estimates the resonance from an accepted
scan and the downstream temperature, then calculates the inverse Lorentzian
amplitude response:

$$
f_0(T)=f_{0,s}\frac{c_{\rm target}(T)}{c_{\rm source}(T_s)},\qquad
F_R=\sqrt{1+\left[\frac{2Q(f_{\rm mod}-f_0)}{f_0}\right]^2}.
$$

The subscript s denotes the reference scan. For unchanged composition and
approximately constant heat-capacity ratio, the frequency ratio reduces to
the square root of T/Ts. Both temperatures use the downstream sensor without
an assumed offset. The dry ideal-gas sound speed includes
temperature-dependent N₂ and O₂ heat capacities; synthetic air is represented
by 79% N₂ and 21% O₂. An N₂ scan is converted to an air-equivalent resonance
through the sound-speed ratio. Its Q is retained as an approximation; no
additional absolute air/N₂ cell-constant factor is applied.

`add_resonance_response_factors.m` assigns F_R from each record's temperature
and modulation frequency. `calculate_b_abs.m` applies the mean factor for the
valid sample records **after** complex background subtraction. Thus the fit
uses R² to determine the resonance shape, but the correction acts on voltage
amplitude through the square root above. In the background statistics,
differences are scaled after subtraction using the mean factor of the pair.

Temperature scaling is a model assumption between measured references. It
does not establish that downstream temperature represents the acoustically
relevant temperature exactly, or explain every shift between scans. No
RH-dependent resonance correction is applied in this operational workflow.

### Reference scans and calibration ramps

The `scan_anchored_temperature` mode reads the campaign’s
`anchor_file` (`resonance_anchors.csv` for Hyytiälä or
`resonance_anchors_pallas.csv` for Pallas) from
the instrument-level `frequency_scan_results_folder` in `local_config.json`.
Supply the accepted anchor table and scan MAT files in that folder; measurement
files are not included in this repository. An anchor identifies its source file,
scan ID, wavelength, timestamp, carrier
composition, mean downstream temperature, fitted f₀ and Q. In the manifest,
`carrier_n2_fraction` denotes the NO₂-in-N₂ bottle fraction of the dry
bottle/synthetic-air mixture: zero denotes air and one denotes pure N₂
carrier, rather than the total molecular N₂ fraction of air.

Each accepted scan is used until the next reference becomes available. The
first reference is also used for earlier records. References are not carried
across the Hyytiälä window replacement on 18 November 2025: the first accepted
scan with the new windows is applied back to their installation. There is no
interpolation between scan references.

In `PAAS characterization/PAAS_Scan_Plot.m`, set
`review_anchors = true` to review the fits and choose **Add anchor** for a
suitable scan. Specify its carrier gas or mixture fraction. Existing
source-file/scan-ID entries require explicit replacement. The writer validates
and sorts the table, rejects duplicate times and backs up the previous CSV.
The scan output folder and campaign `frequency_scan_results_folder` must
refer to the same location. Adding a file alone does not accept a new anchor;
existing campaign outputs also require reprocessing.

NO₂ calibration ramps use their explicitly assigned scan MAT file, rather
than the chronological campaign manifest. The calibration routine
refits its measured R to the R² model and calculates each step's correction
from its temperature and modulation frequency. The mean factor scales both
the net signal and its standard error. These routine ramps use N₂ for both
the bottle carrier and dilution gas, so their carrier composition is constant.
The N₂/synthetic-air mixture experiments require their separate composition
assignments. A calibration configured without frequency correction remains
uncorrected.

## NO₂ concentration settings for calibration

In `PAAS characterization/calibration_periods.json`, the preferred input is
`NO2_conc_per_step_ppb`, with one supplied NO₂ mole fraction in ppb for each
`NO2_periods` interval, in the same order. For example:

```json
"NO2_conc_per_step_ppb": [540, 108, 216, 324, 432, 540]
```

These concentrations precede photolysis and include any applicable MFC gas
conversion. The routine does not add another MFC correction. Explicit values
take precedence over optional flow metadata; their count and finite,
nonnegative values are validated. Entries without this field retain the
legacy calculation `bottle_conc * NO2_flow / total_flow`, where total flow
can be scalar or per-step. Background intervals remain defined separately.

The maintained entries omit `bottle_conc`, `total_flow`, `NO2_flow` and
`flow_percent_reference`; define new calibrations with the concentration
array above. The flow-based fallback only supports older configurations.
Carrier-gas composition and actual cell flow remain separate physical inputs: neither
can be inferred from NO₂ concentration alone. The concentration array does
not enable synthetic-air mixture corrections in the routine's N₂-only
resonance calculation. Plot labels and the photolysis postprocessing use
the same resolved concentrations.

## Conversion to standard temperature

[correct_to_stp.m](PAAS%20main/src/physics/correct_to_stp.m) expresses absorption at
273.15 K, assuming the measurement pressure equals the reference pressure.
Downstream temperatures at duplicate timestamps are first averaged and then
linearly interpolated to sample-block times, with extrapolation at the ends.
The implemented density conversion is

$$
b_{\rm abs,STP}=b_{\rm abs}
\frac{T_{\rm downstream}+273.15+5}{273.15},
$$

with downstream temperature in °C. The +5 K term is an assumed cell-to-sensor
offset retained in this density conversion. It is not a measured offset and
is not used in the resonance correction. There is no measured-pressure
correction. The STP conversion and the acoustic correction address different
effects: number density and detuning, respectively.

## Statistics, background variability and AAE

[compute_statistics.m](PAAS%20main/src/statistics/compute_statistics.m) groups the
sample-block absorption values into regular intervals for each wavelength.
It calculates the mean, standard deviation, standard error (SD divided by
the square root of the number of non-missing values), median, 25th and 75th
percentiles, minimum and maximum. These describe the distribution of retained
block values; they are not a complete calibration or model uncertainty budget.

[compute_bg_statistics.m](PAAS%20main/src/statistics/compute_bg_statistics.m) estimates
background stability from successive background means. Background records
are grouped separately for each channel using gaps longer than five minutes.
Differences are excluded when consecutive background means are separated by
more than `maximum_background_pair_gap_hours`. For `time_av > 0.5` h, the remaining differences are
averaged to that interval; otherwise the block differences are retained. Their
mean, standard deviation, RMSE and interquartile range are then calculated. The background routine does not apply the STP conversion.
The signed X component supplies the AAE screening threshold; R is retained as a phase-insensitive diagnostic.

The AAE plot fits a power law in logarithmic coordinates,

$$
b_{{\rm abs},\lambda}\propto\lambda^{-\mathrm{AAE}},
\qquad b_{{\rm abs},\lambda}>2\,\mathrm{RMSE}_{{\rm BG},\lambda}.
$$

Only finite channel values above their own threshold enter the fit. **At least
two wavelengths are required; all installed wavelengths need not pass.** The
participating wavelength set can therefore change with time. The threshold
limits background-dominated ratios but does not quantify all uncertainty in
AAE. The plotting routine converts absorption and thresholds to Mm⁻¹; the
saved absorption timetable remains in m⁻¹.

## Outputs and reproducibility

The run script can generate instrument diagnostics, background differences,
a comparison of background X and R, absorption and AAE time series, and
monthly distributions. Plotting does not change the saved absorption
statistics. The monthly plot groups the selected `time_av` means by month;
its six-hour label is appropriate only when the analysis was run with
`time_av = 6`.

`TT_statistics` contains wavelength-labelled fields such as `mean_405`,
`std_405`, `sem_405` and `median_405`. AAE and the background diagnostics are
calculated separately and are not added to that timetable by the run script.
The export also stores the resonance configuration and the exact
anchor-manifest text and path when the correction is configured.

For a reproducible campaign result, retain the input-file inventory, code
revision, scientific configuration, selected method, averaging interval and
clock convention. Also retain the accepted anchor
table and microphone-RH settings. Check the import warnings, retained blocks,
power thresholds and diagnostic figures when regenerating outputs. Raw files
remain unchanged; scientific settings belong in version-controlled
configuration and code, while machine-specific paths remain local.

## Checking the corrections

Run `run_correction_tests` after adding `PAAS main/tests` to the MATLAB path.
These checks use synthetic signals and temporary anchor tables; they require
neither campaign measurements nor `local_config.json`. They cover resonance
amplitude scaling, window-change references, carrier conversion, microphone
RH sensitivity, background subtraction, phase preservation and startup filtering.

For an additional check against the configured calibration measurements, run
`test_calibration_resonance_data(datafolder)`, where `datafolder` contains the
raw calibration CSV files. This check also requires the reference scan MAT
files and the scan-folder setting in `local_config.json`. It reads the data
without regenerating saved calibration results.
