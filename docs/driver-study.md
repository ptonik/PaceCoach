# Does the driver keep the gain?

A local feasibility pilot for adult sim racers. Open [driver-study.html](../tools/driver-study.html) locally in a modern browser. It works offline and ships without participant records. The facilitator records timing and mode labels manually. The app does not verify attendance, assignments or environmental conditions.

**Primary question.** After the same practice time, does the Auto group improve more than the continuously Guided group on a quiet return 24–48 hours later? Examine the change in clean finishes alongside pace. A third group practises in Solo to measure how much the same time behind the wheel helps on its own.

## Freeze the plan before anyone drives

- Pick one car and two similarly demanding circuits A and B unfamiliar to the group. Choose short configurations where even a slower driver can complete at least five attempts in 20 minutes. Freeze the game, CSP and PaceCoach builds, session preset and start procedure. Confirm the three modes and the assistance labels in **More → Laps** on a test account.
- Run in offline practice with no opponents. Turn off the game's own ideal line, ghost, lap delta, other coaching and playback. Use the same rig and calibrated controls within each trio. Lock setup, assists, input filters, tyres, fuel, weather, track temperature and grip. Use a repeatable tyre state and disable fuel consumption and wear. Reset the preset for every block. Save all settings and teacher references separately.
- Choose **21, 24, 27 or 30** consenting adults for complete trios. Explain random assignment, follow-up, voluntary withdrawal and local data handling. Permit breaks and stopping at any time. Use only a simulator. No public-road exercises.
- Sort drivers by prior sim experience and, if available, pace on a neutral circuit. Match adjacent drivers in threes, starting with codes D01, D02 and D03. Freeze this order before generating the schedule. Keep names and contact details outside the tool.
- Draw once. Save the private allocation CSV. Each trio receives one driver per arm in a random permutation. Members share a home circuit. Home assignments alternate between A and B from a random start. Drivers first encounter the other circuit at Transfer. Keep allocation hidden until each driver's baseline ends. The CSV and score sheet are for facilitators only. Send de-identified timing records without group labels to a separate scorer if possible.

## Run the schedule

Use isolated PaceCoach data per driver and give everyone the same orientation on a third circuit. Reset the **practice** profile so baseline laps cannot earn help reductions. Load the same reference for each home circuit. Only change the assigned assistance choice. Keep the available in-car coaching settings identical. During practice, Auto may fade according to the software. Guided stays on at every corner. Solo stays quiet. No panel reviews, manual cue requests, corner repeats, extra refreshers, remembered hints or outside advice.

For **all five Solo checks**, set Solo before movement, verify silence and hide hints, racing line, ghost, delta, debriefs and reminders. Use one identical unscored Solo out-lap. Record the first five timed attempts in order, including mistakes. Keep the panel out of the driver's view through the last follow-up. If the in-app cold check ends early or restores cues, it would spoil this protocol. Use manual Solo for all five attempts.

| When | Block | Circuit | Procedure |
| --- | --- | --- | --- |
| Day 1 | Baseline | Home | Five Solo attempts before revealing the group. |
| Day 1 | Practice | Home | Start with one standard out-lap in the assigned mode. Start a 20-minute timer at the first flying lap. Stop at 20 minutes, excluding the attempt still in progress. Capture the last five completed attempts in that window, including failures, and the five actual assistance labels. |
| Day 1 | Immediate | Home | Reset. After the same five-minute break, run five Solo attempts. These also measure the change on withdrawal. |
| 24–48 hours | Return | Home | Five Solo attempts before any coaching or extra practice. Primary outcome. |
| After Return | Transfer | Other | Reset. After five minutes off, run five Solo attempts at the unseen circuit. |
| Day 7 ± 1 | Week | Home | Five Solo attempts before coaching. Transfer practice may affect this measure. |

Agree in advance to avoid outside practice on the study combinations. Keep other feedback and instructions identical. A facilitator should log failures as they happen so a reset cannot erase an attempt from the records. Never substitute the best five. Record times as integer milliseconds or m:ss.sss. Enter **X** for a cut, spin ending an attempt, DNF or reset. Leave missing attempts blank. Record unplanned changes or interruptions separately.

In Practice, copy five mode letters in chronological order. **G** is Guided, **A** Adaptive, **L** Light, **R** Route and **S** Solo. A planned Auto lap can carry any of these labels. A matched Guided block requires GGGGG and a matched Solo block requires SSSSS. Use **?** for an unknown mode. These labels describe help available on the lap. They do not prove a specific cue was delivered or noticed.

Verify assignment, actual settings, timing and conditions before marking each complete block **Matched**. Set **Mismatch** for unknown modes, extra hints, technical interruptions, wrong timing, changed conditions, unplanned practice or other deviations. Keep missing visits pending. Preserve the original group even after a deviation. A mismatched block drops out of calculations that need it. Keep later eligible outcomes in the assigned group, flag deviations separately and inspect how conclusions change when those drivers are excluded.

## Read the results

A complete matched block contributes a clean rate even when all five attempts fail. Its pace is the median clean time if at least three attempts are clean. The tool computes changes per driver first. It compares two members of each trio for each contrast, then reports the median of those within-trio differences. An absent third driver does not erase the other two. Pace and reliability can have different denominators.

- **Immediate, Return and Week.** Improvement is 100 × (baseline time − later time) / baseline time. Reliability change is later clean rate minus baseline clean rate. Subtract the second driver's changes from the first driver's changes, in percentage points.
- **Withdrawal.** Pace cost is 100 × (Immediate time − Practice time) / Practice time. Clean cost is Practice clean rate minus Immediate clean rate. The lower table shows the median costs in each arm. Positive costs mean a setback. The comparison above subtracts the first driver's cost from the second driver's cost, so a positive value favours the first arm. The Solo-attempt count uses practice windows contributing to the withdrawal clean-rate analysis. Auto may already be quiet. The break, reset, warm-up, ongoing learning and fatigue also affect this change. A slowdown alone cannot establish cue dependence.
- **Transfer.** Compare partners directly on the same unseen circuit. Report 100 × (second time − first time) / second time and first minus second clean rate. No unseen-track baseline exists.
- **Interpretation.** Preselect Auto versus Guided at Return as primary. All other contrasts are exploratory. Publish denominators, incomplete follow-up, failures and mismatches with each result. Inspect both circuit orders separately using the comparison CSV. The three comparisons share participants. Selective dropout, low completion and small samples can all distort a trend. A faster median alongside worse reliability deserves investigation.

This pilot cannot establish a general effect, isolate a single coaching feature or predict real-road driving. Repeat with a larger independent sample before making efficacy claims.

## Data handling and older studies

Records stay in memory until the tab closes. Export after each block and check the download. The study CSV preserves the roster, attempts and practice modes for resuming. The comparisons CSV contains aggregate contrasts per matched set. Protect local CSVs, restrict access to facilitators and agree a short retention period with participants before starting. Share aggregates only. Treat codes as pseudonyms and erase originals, backups and linking records at the agreed deadline.

Earlier paired CSVs with 20–30 drivers reopen in two-group mode and export with their original study schema. Keep the original protocol with equal 20-minute Auto or Solo practice and five Solo checks. The original primary comparison is Auto versus Solo at Return. There is no Practice timing row, Guided arm or withdrawal estimate. Keep these records separate from new trios.
