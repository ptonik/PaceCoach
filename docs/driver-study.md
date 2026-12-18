# Does the driver keep the gain?

A local feasibility pilot for 20–30 adult sim racers. No participant data or results ship with the project. Open [driver-study.html](../tools/driver-study.html) locally in a modern browser. No server, sign-in or network connection is needed.

## Freeze the plan before anyone drives

- Pick one car and two similarly demanding circuits A and B unfamiliar to the group. Use a short configuration so five attempts fit comfortably. Preselect the exact game, CSP and PaceCoach builds, session preset and start procedure. Use offline solo practice with no opponents, ghost, racing line, outside advice, lap delta or playback. Test that Solo actually suppresses instructions.
- Use the same rig and calibrated controls for each pair. Lock car setup, input filters, game assists, tyres, fuel, weather, track temperature and grip. Use a repeatable tyre state and disable fuel consumption and wear. Reset the preset for every block. Save the settings separately with the study plan.
- Recruit an even number of consenting adults. Explain the random assignment, follow-up, voluntary withdrawal and local data handling. Permit breaks and stopping at any time. Use only a simulator. No public-road exercises.
- Sort drivers by existing sim experience and, if available, prior pace on a neutral circuit. Pair adjacent drivers. Assign the first pair D01 and D02, then D03 and D04 and so on. Freeze this order before generating the schedule. Keep names and contact details outside the tool. A participant can retain their own code.
- Generate **once**, save the blank allocation CSV and keep it private. Within each pair, the tool randomly assigns one driver to Auto coaching and one to Solo practice. Both train on the same circuit. Pair order alternates A then B or B then A from a random start. Each pair visits the other circuit only at transfer. This balances tracks and avoids a second training condition contaminating the first. Keep allocation concealed until baseline ends.

## Run the same schedule for every driver

Use a fresh PaceCoach data folder or isolated account per driver. Give each driver the same neutral orientation on a third track. Every scored block starts with one identical unscored out-lap in Solo. Follow with the first **five timed attempts**, including cuts and failures. Do not select the best five. No hints, debriefs or reference data during these blocks.

| When | Block | Circuit | Procedure |
| --- | --- | --- | --- |
| Day 1 | Baseline | Home | Five attempts before revealing the group. |
| Day 1 | Practice | Home | Exactly 20 minutes of driving per driver. Auto uses the fixed teacher reference and adaptive in-car coaching. Solo gets no cues. No coaching outside the assigned mode, panel reviews or corner repeats. Start the clock on the first flying lap. Stop at 20 minutes without finishing the last lap. |
| Day 1 | Immediate | Home | After the same five-minute break, reset and score five Solo attempts. |
| 24–48 hours | Return | Home | Before any advice or additional practice, repeat five Solo attempts. This is the primary outcome. |
| After Return | Transfer | Other | After five minutes off, try five Solo attempts on the unseen circuit. |
| Day 7 ± 1 | Week | Home | Repeat five Solo attempts before any coaching. The intervening transfer test may affect this measure. |

Disable outside practice on the study combinations by agreement. Keep all other prompts and feedback identical between arms. Mask condition when transcribing timing files if possible. Verify actual cue mode and absence of assistance before marking a scored block **Matched**. Set **Mismatch** for changed conditions, wrong timing, unplanned practice, interference or protocol deviation. Keep no-shows pending. Record lap times as integer milliseconds or m:ss.sss. Enter X for a cut, spin ending an attempt, DNF or reset. Do not replace mistakes. A technical interruption invalidates the block, not the driver.

## Read the results

- The tool takes the median of clean times when at least three of five attempts are clean. It always computes reliability for completed, matched blocks, even for five failures. Reliability is the fraction of attempts finished cleanly.
- For Immediate, Return and Week, each driver's improvement is 100 × (baseline median − later median) / baseline median. Subtract the Solo driver's improvement from the Auto driver's improvement within each pair. Report the median of those paired differences in percentage points. For reliability, use changes in percentage points and the same paired comparison. Positive values favour Auto.
- For Transfer, compare partners on the same unseen circuit. Report 100 × (Solo median − Auto median) / Solo median and the clean-rate difference. No unseen-track baseline exists. This is a relative comparison, not an individual improvement score.
- Keep original assignments. Report each denominator, excluded blocks, incomplete follow-up and failures. Inspect both circuit orders separately using the paired CSV. Missing results and selective dropout can bias the comparison. A faster median alongside worse reliability deserves investigation.
- This is a small exploratory pilot. It cannot establish a general effect, isolate a single coaching feature or predict real-road driving. Compare against equal practice and repeat with more drivers before making public efficacy claims.

## Data handling

The page keeps records in memory until closed. Export after each block. One CSV holds the allocation and all attempts, another holds the paired comparisons. Reopen the original file to continue. Only load the tool's strict schema. Protect local CSVs, restrict access to facilitators and agree a short retention period with participants before starting. Share aggregates only. Treat participant codes as pseudonyms and erase originals, backups and any linking records at the agreed deadline.
