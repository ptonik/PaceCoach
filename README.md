# No Notes

![No Notes · A good coach knows when to shut up.](docs/no-notes.jpg)

**A driving coach for Assetto Corsa on PC.** Learn a corner with the radio on.
See if you can keep the pace when it goes quiet.

In **Auto**, the coach gives you less help at each turn as you get consistent.
In the pits, call the mistake before you see the telemetry. In **Solo**, run
three clean laps without cues. Compare the times with your last unaided stint.

[Install](#install) · [First drive](#first-run-checklist) · [Drive without cues](#drive-without-cues) · [Learn from a mistake](#learn-from-a-mistake) · [Find a teacher](#getting-a-teacher) · [Replay a session](#replaying-a-session) · [Troubleshooting](#quick-fixes)

![Read the lap before revealing the times. The three traces and chase view use the scripted learner's recorded passes.](docs/instinct-preview.png)

*Lap four. Which turn cost you the most time? Pick a turn, then call what
you felt. The replay reveals both answers together.*

## Inside No Notes

- **Coach** asks for two predictions before the pit debrief when the traces
  are clear. A correct guess earns credit for the turn and the measured
  difference. “Not sure” records an attempt. Skipping leaves the score
  untouched. Turn questions off under **More → Settings**.
- **Driver** keeps a portrait of your most recent 12 clean laps here. It
  looks for recurring patterns, tracks how much radio you actually hear,
  and separates your Solo reads from your overall accuracy. The challenge
  logbook includes One Shot, The Professor and Sunday Driver.
- **Still got it?** appears before old hints on your next visit. Take three
  quiet laps or resume coaching. If you drive off, the existing choice
  resumes. A cold comparison waits for a new visit.
- **Stuck at the same pace?** Ten comparable clean laps with a repeated
  difference can unlock a two-lap refresher. Only the selected turn gets
  coached. Three Solo laps follow. If there is no matched Solo baseline,
  three more come first. A missed cue, changed reference or compromised
  comparison stops the check without claiming a gain.
- **[Named turns](docs/circuit-names.md)** follow your installed layout.
  Find Duża Patelnia on Tor Poznań or the Karussell on the Nürburgring.
  Try the Polish aliases in **More → Track** and **Ask**.

## Coaching you can see without looking

![Two moments on the way into a tight corner: amber bars filling as the brake point comes closer, then red bars and a red line because the car is arriving too fast.](docs/see-it-coming.png)

*Drawn from the app's own output on a scripted lap at 32:9. This is not a
game screenshot.*

The HUD card is small, and you are looking at the road. So the most
important message, **are you going to make this corner**, is also shown
where you are already looking:

- **Brake bars** stand on both sides of the road. They fill with amber over
  the last two seconds and are full at the moment the co-driver says "brake".
  While you brake they empty as you reach the corner's speed. **Red and
  wider** means you need more brake than the benchmark uses here.
- **The line on the road** now follows your speed. Red is where *you* have to
  be braking. Arrive faster and it comes closer. When you are late it gets
  wider.
- **"Too fast!"** is said once, before turn-in, when braking hard may no
  longer be enough. Brake in a straight line and turn once the car slows.

It learns from you. A corner you left the road in warns sooner until you
have taken it cleanly at that speed. A speed you have already made it at is
never called too fast. The warning belongs to Guided turns. The bars also
stay on Light turns. Route and Solo show nothing.

In the scripted runs, a driver who brakes late left the road 64 times and
was warned before 52 of them, about a second before turn-in. Version 0.15.1
gave its usual brake call and no warning at any of them. Most of the rest are the second bend of a chicane, which
has no straight to warn on. A careful driver never heard it.

The bars need a game restart after updating. Move them closer or further
apart, or switch them off, under **More → Settings**.

## A first session

1. **Park and open School.** Start with Turn. Predict which line leaves the
   best exit, try three apexes, then compare your own times. Keep the entry
   speed similar. The app records the result and leaves judging the line to you.
2. **Drive a stint in Auto.** When a turn clicks, the coach gradually stops
   talking there. Bind a wheel button under **More → Settings** to ask for
   help at one turn. That lap leaves the unaided comparison.
3. **Park and open Ask.** Try “Why am I slow at T2?” or “What changed on my
   fastest lap?” The offline coach answers a small set of questions from your
   laps, remembers follow-ups and links to the relevant drill. The same
   questions are available as buttons when typing is unavailable.
4. **Open the debrief.** Double-click **Review latest session.bat** in the
   extracted release. Scrub your two passes, switch on the ghost, try a blind
   exit-speed comparison or save a PNG. Take one experiment into the next run.
5. **Come back before warming up.** In **Driver**, start a cold check before
   moving. Log three clear Solo laps. Try it again after a week, or take the
   brake-marker exercise to a different circuit.

**School** covers grip and balance, threshold braking, apex choice, throttle,
brake release, linked turns, racecraft and independent pace. Getting the
question right, logging an experiment and passing a measured check are
separate. Racecraft starts with a knowledge check. Five School challenges include three
repeatable exits, a frozen personal target and a three-lap graduation drive.
In Settings, **Chase my best** switches the on-track lead car to the best
saved before this session. It stays hidden on Solo laps.

**Driver** records observations of brake point and release, line, throttle,
steering and exit speed across cars and tracks. It keeps up to 360 clean laps
within 1 MiB in `driver-profile.txt`. Cold checks use the last eligible Solo
group from a previous session on this combination. A week away unlocks a
seven-day return check. A transfer check compares repeatability of brake
markers at comparable approaches across combinations. It never compares
raw lap times across different circuits.

The check uses fuel, tyre compound, temperature and wear, track temperature,
wetness, grip, assists and your optional setup name where available.
A known mismatch blocks a pace verdict. Unknown fields are disclosed.
The rolling **Progress** medians are descriptive and use all eligible Solo
laps. Use **Driver** for the stricter comparison.

## Practise with another car

In an offline session with AI, open **School → Race** while parked. Answer
the question and choose **Follow**, **Share** or **Order change**. If the
encounter happens naturally, return to School after a valid lap. You can
compare the estimated gap to the same AI car at entry, apex and exit.
There is no in-car instruction to overtake. Contact, clearance and race
position cannot be inferred from these measurements. The exercise needs
offline status, AI identification and live positions. It stays off in Solo.

## Drive without cues

Open **Panel → Progress**. Auto is on by default. It remembers your level for
this car and track. You can also choose **Guided** or **Solo** for the session
and return to **Auto** at any time.

| Level | Help available while driving |
| --- | --- |
| Guided | Your usual coaching, reminders and visual aids |
| Light | Directions and braking cues, including lift points |
| Route | Turn directions and distance |
| Solo | Only the spotter, if enabled |

**How to earn less help.** Each corner has its own progression, saved
in `.corners.txt`. Two clear passes within 0.18 s of the target at both
the exit and the end of the segment can earn a quieter step. A missed turn
brings a reminder back. Two consecutive misses move that corner down a
level. **Held solo** means two successful quiet passes there. Watch the
tiles in **Progress**. A lap with different cue levels is **Adaptive**.
It counts toward practice, outside both Guided and Solo timing groups.

The full-lap gate also checks for three clean laps within 1.2% of recent
pace and unresolved corners. Two invalid laps or laps over 2.4% off pace
bring help back. A substantial repeated corner loss can do the same even on
a quick lap. Changes take effect at a timing line after the game confirms
validity. **Quiet radio** in Auto is earned one turn at a time. A turn keeps
every technique prompt until you have a clean pass on target there. After
that, spoken technique stays at your focus turn. A miss brings it all back.
An alongside warning takes priority.

The pace target uses the fastest three-lap median within your last nine
clean, clear laps, or your latest clean time until there are three. Memory
Laps are a separate route-assisted exercise. Traffic, pit visits, AI driving,
corner repeats and mixed or incomplete attempts do not advance the count.

**How to tell if it stuck.** Check three things in Progress.

- **Pace.** Compare your last three clean Solo laps with the previous three.
  Both numbers are medians. A change within 0.1% reads as steady. The last
  three clean Guided laps give a separate baseline.
- **Consistency.** Compare the spread between fastest and slowest in each
  group. A smaller spread means you repeated the pace more closely.
- **Clean finishes.** Invalid attempts stay in the clean rate for the last
  ten eligible Solo attempts. Traffic and skipped laps stay out.

**Review a turn.** The panel looks for the biggest slowdown of at least
0.08 seconds in a comparable segment. If there is none, it can show a gain
instead. Jump straight into Learn to examine it. Before you have six clean
Solo laps, it can compare your latest three against three Guided laps.
Missing or patched timestamps and segments that span the timing line are
left out. Segment medians need not add up to the whole-lap median.

The app keeps up to 60 lap summaries in the local `.progress.txt` file for
the same car, track and sampling grid. Only assistance from No Notes is tracked.
Compare similar fuel, tyres, weather, setup and game assists. A faster time
alone cannot tell you what caused it.

## Try one corner

1. **Listen on the way in.** The first lap is for learning the route. An
   estimate gives you a line and braking points before you have a reference.
2. **Check the exit.** Open **No Notes Panel → Coach** in the pits. Pick up
   the next exercise, see the two timing splits and compare the last pass
   with the reference. If you gained at turn-in and lost it on the straight,
   the corner still needs work.
3. **Repeat the good one.** Hold one input steady, change another, then
   repeat. Learn breaks the loss down from turn-in to apex, exit and the
   following straight. If you improved the split but gave it back on exit,
   the coach flags the trade. A corner repeat ends too soon to verify the
   straight. Use a full lap for confirmation.

In the 30-lap demo, the first hairpin costs 1.47 seconds. The recording
starts after braking begins. Even when the time improves, the coach
cannot verify where braking started. Look for an explanation at T2 instead.

> **Preview build · 0.16.0**
>
> The synthetic driver sees a fully rendered focus instruction or a spoken
> cue that actually starts. Muted Guided and Solo receive the same input.
> A second driver model can forget, experiment independently and tire.
> These runs test software behaviour.
> Human learning and Windows compatibility still need validation. The
> [pilot plan](docs/driver-study.md) and [local score sheet](tools/driver-study.html)
> assign 21–30 participants in trios to Auto, Guided and Solo practice,
> then compare their driving without help.
> If something looks wrong, include Diagnostics and the
> [session report](#the-session-report).

## Learn from a mistake

**What would you bet on?** Two passes reach the same apex speed after
different entries. Which leaves faster? In the [offline
replay](#replaying-a-session), choose **Read the lap → Try it** and make
your call. Jump between the two runs after the reveal. Check the time through
the segment too. The fastest exit and the fastest segment can tell different
stories.

**Back in the pits**, open **Panel → Learn** or choose **Why this corner?**
on the Coach tab. Pick a turn without changing your active lesson.

- **What happened?** Look for a pattern. A lock-up on laps 2 and 4 counts
  twice even if the detector fires several times on one lap. Before there
  is a timing reference, the car's own signals can already give you a drill.
- **Why might it matter?** A sliding front tyre can make it harder to turn.
  The signal by itself cannot tell you how much time that cost.
- **Try one change.** For a lock-up, keep your marker and lower peak brake
  pressure slightly. Leave the line alone for this attempt.
- **Check it.** Can you turn in on line twice without another lock-up?
  Once you hit a practice target, the card asks you to repeat it.

Car signals cover the last five lap numbers including the current lap.
Timing reviews use up to six recent passes with the same reference and
split length. A corner repeat ends at the exit. A full segment includes the
straight after it. Use **See car signals** or **See timing evidence** when
both are available. The next session can bring back a question about a
recurring issue or a correction on the same car, circuit and turn.

### Try a memory lap

1. Save a clean lap, stop corner repeat and pick a turn in **Learn**.
   Select **Try a memory lap**. The app remembers your best lap and its
   exit speed at that moment.
2. On the next crossing of the timing line, drive one lap by feel.
   No Notes hides its driving line, cones, ghost and technique prompts.
   Route calls and the spotter stay available if enabled. Your usual
   settings return automatically at the next crossing.
3. When parked, go back to **Learn**. Did that exit feel slower, close or
   faster? Commit to a guess or choose **Reveal**. Compare the exit speed
   with the lap gap. Within 2 km/h counts as close.

An invalid lap, detected traffic or missing exit data skips the comparison.
You can cancel from **Learn** at any time.

## What you need

- Assetto Corsa on PC, with **Content Manager** and **Custom Shaders Patch
  (CSP)**. Use a recent CSP version. The app checks what it needs at start-up
  and tells you if something is missing.

## Install

### Quick install

1. Close Assetto Corsa. Unpack the preview archive, then double-click
   **Install No Notes.bat**. If you downloaded the source from GitHub, the
   installer is inside the `install` folder.
2. Start a session. Open **No Notes** and **No Notes Panel** from the app
   bar at the right edge of the screen. **No Notes Map** is optional.
3. Keep the main window open while driving so the app can record your laps.

**Upgrading from PaceCoach?** Your existing settings and lap files stay where
they are. The app still uses the `PaceCoach` folder and Lua entry point.
Leave those names in place. The installer finds Assetto Corsa through Steam
or asks for the path. It moves the previous app folder aside and includes
**PaceCheck**, a small diagnostic app for startup problems.

The release archive includes **Update No Notes from GitHub.bat**. It follows
the repository's main branch. To try the preview before it merges, run the
installer from the preview archive instead.

### By hand

1. Copy the whole folder into `assettocorsa\apps\lua\` and name it
   `PaceCoach`, so that you end up with
   `assettocorsa\apps\lua\PaceCoach\manifest.ini`.
   CSP runs the Lua file named after the folder.
   `PaceCoach` works, and so does `PaceCoach-main` (what GitHub's ZIP unpacks
   to). Any other name will not start, and neither will a folder nested
   inside another folder. Delete older copies first.
2. Start any session. Move the mouse to the right edge of the screen to open
   the app bar and click **No Notes**. Open **No Notes Panel** too, and
   **No Notes Map** if you want the map on screen while driving.
3. Drag the windows where you want them. The HUD scales with its width.

**Make it big enough to read.** Everything in the HUD scales with the width
of its window, and the default is small on a large or ultrawide screen. Drag
the corner of the No Notes window until you can read the card at a glance
without looking away from the road.

### What you get, and when

| When | What switches on |
|---|---|
| From the first corner | Corner calls, the brake cue, the map, mistake tips, and an **estimated** driving line, brake points, cones and corner strip worked out from the shape of the track |
| After your first complete lap | Live coaching, feedback after every corner, a focus corner, the lead car. A lap with an off in it is enough to start; a clean lap (no more than two wheels off) also counts as your best |
| With an AI car of the same model in the session | A teacher lap: real targets, the pace level, the licence ladder |

The label above the turn tells you which reference is active. **Panel →
Coach** shows your next exercise and session stats. A practice lap with a
trip off the track can get coaching started, but it never becomes a best lap.

## Updates

A few seconds after it starts, the app asks this repository whether there is a
newer version. If there is, it downloads the files that changed, checks every
one of them against the published size and checksum, and installs them the
next time the car stands still. The new version is used from the next time
you start the game. A note on the HUD tells you when that happened.

- It talks to `raw.githubusercontent.com` only: one small request per session
  to look, and more only when there is something to download.
- If anything about a download looks wrong, nothing is installed.
- **Panel → More → Settings → Updates** has both switches (look for updates;
  install without asking), the current state, and **Check for updates** /
  **Update now** buttons.
- If your CSP build cannot download files, the panel says so; use
  **Update No Notes from GitHub.bat** instead.

## Getting a teacher

The teacher is the fastest clean lap of another car of the **same model** as
yours. The easiest source is the game's own AI:

1. In Content Manager, set up a **Weekend, Race or Track Day** on your track.
2. Add **one to three AI opponents in the same car as you**. A strength
   around 90 to 100% works well.
3. Drive. The app records their laps in the background. After one or two of
   their laps you will see and hear **"Teacher lap recorded"**.

The teacher is saved per car and track, so you only need to do this once. In
later sessions, including solo practice, it is there from the first corner.
If an AI driver later sets a faster clean lap, it replaces the old one.

**Panel → More → Teacher** shows which benchmark is in use, your gap to it, your last
pass through every corner, and the target for every corner.

If you beat the teacher, the limit lap becomes the benchmark (see "Past the
teacher" below). Without any teacher, the coach works against the limit lap
built on your own best lap as soon as you have one: it asks every corner for
the grip you showed in your best one. The brake cue stays with the cautious
estimate until there is a teacher.

### A lap from a faster friend

If a friend uses No Notes with the same car and track, they can send you
their lap file from `Documents\Assetto Corsa\PaceCoach\`. Put it in the same
folder on your PC and change the ending of its name from `.txt` to
`.teacher.txt`. The faster of that lap and the AI lap is used.

## First run checklist

Pick an original Kunos track and a slow car.

**Part 1: on your own (about 10 minutes)**

1. **Panel → More → Diagnostics.** The self-test should say all checks passed. The
   live values (speed, throttle, brake, position) should change as you drive.
2. **Panel → More → Track.** The map should look like the track. Check that the
   number of corners and their directions match what you see from the car.
   A yellow label marks the active turn. The chequered stripe marks the timing line.
3. **Drive a calm lap.** Before each corner you should see the card and hear
   the direction, then "brake".
4. **Lock the brakes once and put four wheels off once.** A tip should appear
   for each.
5. **Finish one clean lap.** You should see "Reference lap saved". Leave the
   session, come back with the same car and track, and the best lap should
   still be listed under **Panel → More → Laps**.

**Part 2: with a teacher (about 10 minutes)**

6. Start a session with one to three AI opponents in the same car.
   **Panel → More → Teacher** should say it is watching that many cars.
7. After their first full lap or two you should get "Teacher lap recorded".
   The card should now show a gear and a speed for each corner, and a thin
   speed bar should appear under it.
8. Drive two laps. You should hear "turn in" at the main corners, and a live
   cue such as "ease off the brake" when you are well off the teacher's
   pace. Expect a coloured line on track and feedback on the clearer
   stretches between corners.
9. At the end of a lap the note should name your biggest loss and a focus
   corner. **Panel → Coach** should show the same focus, your skill scores
   and the training steps.

If something is wrong, send two things: a screenshot of **Panel →
Diagnostics**, and the last lines of
`Documents\Assetto Corsa\logs\custom_shaders_patch.log`.

### Quick fixes

| What you see | What to do |
|---|---|
| The app is in the list but its windows stay empty | The game is not running the app's code, which nearly always means the folder is named wrong, nested, or an older copy is still there. Run the installer (see Install), or open **PaceCheck** from the app bar and send a screenshot of it. |
| Left and right are the wrong way round | Panel → More → Settings → "Swap left and right" |
| No voice | Panel → More → Settings → "Test the voice". Check Diagnostics for the voice status. The on-screen card works without sound. |
| "This track has no ideal line" | The track has no AI line (some mod tracks). Lap recording and mistake tips still work; corner callouts and coaching cannot. |
| Brake cue feels far too early (no teacher yet) | Normal at first: the app starts cautious and trusts the car more as it sees you corner and brake harder. A teacher lap fixes this properly. |
| Brake cue feels too late or too early (with a teacher) | Change "Brake cue earlier by" in Settings. |
| Corners are called too early or too late | Panel → More → Settings → "Call corners ... before braking". Lower is later. |
| The coach talks too much | Panel → More → Settings: switch off "turn in", the line advice, praise, or all live coaching. The beginner HUD already limits it to two cues per corner. |
| No teacher appears | The AI cars must be the same model as yours, and one of them has to finish a clean lap without visiting the pits. Panel → More → Teacher shows how many cars are being watched. |
| Corner repeat does nothing | It needs a focus corner (drive a lap or two with a benchmark) and an offline practice session with no other cars. It starts the next time you approach that corner at speed. |
| No brake bars | Restart the game once after updating. Panel → More → Diagnostics shows their status. "Waiting for the game to draw them" means this CSP build does not call the app for full-screen drawing. |
| The HUD is too small to read | Drag the corner of the No Notes window. Everything scales with its width. |
| "Estimated line and brake points" will not go away | The coach is waiting for one complete lap. It does not have to be clean. |
| No line on the track | Panel → More → Teacher shows the line's status. If it reports an error, send it to me; the rest of the app is unaffected. Meanwhile the game's own "Ideal line" assist is a good substitute. |
| "Update failed" in Settings | Nothing was changed. Try "Check for updates" again later, or run **Update No Notes from GitHub.bat**. |

## Reading the HUD

- **Arrow and words**: the next corner, its direction and how sharp it is.
  From sharpest to gentlest: hairpin, tight, medium, fast, kink.
- **Big number**: distance to where the corner starts.
- **EXIT**: you are still on the way out of this corner. The co-driver stays
  with it, shows the next corner as a small preview, and only calls it once
  you are out. If braking for the next one is very close it speaks anyway.
- **After a mistake** (a slide, a lock-up, four wheels off) it keeps quiet
  until you have the car back, then calls the corner ahead again.
- **Second line**: with a teacher, the gear and the slowest speed to aim for.
- **Countdown** fills over the last 200 m. Check whether it says **brake**
  or **lift**. The countdown clears once you have started the action.
- **FOCUS** is the change to make on this approach. Each filled dot is a
  successful attempt. When a driving cue takes over, it gets the whole card.
- **Speed bar** compares your speed with the reference at the same spot.
  Right is faster, left is slower. The time split tells you whether it paid off.
- **Feedback** waits for room. A turn instruction takes priority over past
  results. If you miss a result, review it in the pits.

### What the coach says while you drive

The card changes colour and shows the cue, with one line of reason under it.

| Cue | When | What to do |
|---|---|---|
| **BRAKE HARDER** | You are braking, but too gently to make the corner at this speed | Press harder now |
| **EASE OFF** | Still braking although you are already well under the teacher's speed | Release the brake and let the car roll in |
| **TOO EARLY** | On the brakes long before the teacher's brake point | Come off, and wait for the "brake" call |
| **NO BRAKE** | Braking for a corner the teacher only lifts for | Just lift off the throttle |
| **TURN IN** | You are reaching the teacher's turn-in point | Turn now, one smooth movement |
| **WAIT** | On the throttle mid-corner, before the teacher | Hold on until the car is turned |
| **FULL THROTTLE** | The exit is open and you are not flat out | All the way down |
| **STAY FLAT** | Lifting on a straight where the teacher is still flat out | Keep it down until the brake call |
| **MOVE LEFT / RIGHT** | More than 2.5 m off the teacher's line on the way to a corner | Use the road |

It never says more than two of these per corner on the beginner HUD (three
otherwise, "turn in" not counted), leaves a pause between them, and says
nothing at all while you are sorting out a slide.

Beginner mode (the default) shows only the above. Switch it off in Settings
to add the delta to your best lap and to the teacher, and two pairs of pedal
bars: yours on top, the teacher's below, red for brake and green for throttle.

Without a teacher, the brake point and corner speeds are **estimates** worked
out from the shape of the track and the grip the app has seen so far. They are
deliberately cautious.

## The lesson plan

**Panel → Coach** opens with the next exercise, the evidence from the last
pass and a target. A timing exercise checks two gaps to the reference, one
at the exit and one on the following straight. Both must be small enough.
Repeat mode ends at the exit and shows a single target.

Use **Previous turn** and **Next turn** to inspect other corners without
changing your lesson. **Follow focus** comes back to the coach's pick.
White is your speed, blue is the reference. The red strips below show the
reference brake input above your own. The six most recent attempts read
left to right. The yellow underline marks the latest one. A negative time
means you were quicker. **OUT** means the pass left the track and earns no
time or progress. A pass in traffic sits out the comparison entirely.

- **Focus corner.** The corner with the biggest typical loss over your last
  three passes, and its most common cause. One bad pass does not count for
  much. The instruction moves in steps: a brake point that is 60 m too early
  is moved 25 m at a time, not all at once.
- **How a focus ends.** A verified correction needs two matching attempts,
  a measured input change, comparable approach speeds, a sound exit and a
  gain that lasts down the straight. Multiple changes or missing measurements
  can leave the explanation open. The coach can move on and return later.
- **How to do it.** Under the instruction are two or three lines on the
  technique, and a **speed trace** of your last pass through the focus corner
  against the benchmark, with the braking of both marked underneath.
- **Same thing every lap.** When no corner is losing much but your brake
  point in one of them moves around by more than 15 m from lap to lap, that
  becomes the lesson: pick a marker and use it. Being repeatable comes before
  being faster.
- **Training steps**, in the order a beginner should take them: stay on the
  track, brake at the right place, carry the speed, get on the power, be
  consistent. Each shows how far along you are.
- **Skills** cover braking, corner speed, exits, line, smooth hands and
  consistency. A dash means there is too little data to score that skill.
- **Ideal lap**: the best you have driven through every part of the track,
  added up. It is a lap you have already driven, only not in one go.
- **Where the time goes**: every corner, biggest typical loss first.
- **Sessions**: one line per session with this car and track.

## In the passenger seat

Four things a coach does that are not talking. All of them need a benchmark:
a teacher lap, a shared lap, or (driving alone) your own limit lap.

- **Corner repeat.** Ten tries at one corner in five minutes instead of ten
  laps in twenty. Press **Repeat this corner** in Panel → Coach (or bind a
  wheel button in Settings). As you next approach the focus corner the app
  remembers the car's state; after every attempt it shows the time lost
  ("Try 4: T3 +0.21 s, best +0.12 s") and puts you back before the corner at
  the same speed. Stuck in the gravel, it puts you back too. When the corner
  is sorted it moves to the next focus corner the next time you reach it.
  Offline practice with no other cars only: the game does not allow it
  elsewhere, and the app says so. Laps do not count while it is on.
- **Lead car.** A pale car drawn on the track a little over a second ahead
  of you, driving the benchmark's line. Its tail lights up red when the
  benchmark is on the brakes. It is tied to where you are, so it never
  drives away: follow it, brake when it brakes.
- **Cones and your brake marker.** For the corners coming up: a white cone
  on the outside where the benchmark turns in, a yellow one on the inside at
  the apex, a green one on the outside at the exit. An **orange board on
  both sides of the road with a stripe across it** is your own brake marker:
  one step later than where you last braked for this corner, never later
  than the benchmark, and back by 10 m after you miss the corner. The thin
  red bar is where you have to brake at the speed you carry now.
- **Corner strip** on the HUD, from 120 m before the brake point to the
  exit. The dim red and green shapes are the benchmark's brake and throttle
  through the corner ahead; the white marks are your own feet as you go; the
  white line is the car. B, T, A and X mark brake point, turn-in, apex and
  exit. Top left is the speed to aim for at the apex, and after the apex how
  far off it you were.

Each has its own switch in Panel → More → Settings.

## Race licences

One fast lap gets you a grid slot. A race, and above all a long one, is won
by doing nearly that lap again and again, in traffic, without a mistake.

- **Spotter.** With other cars on track it says "car left" or "car right"
  when one is alongside, "three wide" when there is one on each side, and
  "clear" when they have gone. The card names the occupied side and lights up that edge.
- **No coaching in a fight.** While a car is alongside or within 25 m ahead,
  the live coach says nothing, and a corner taken in traffic is left out of
  the lesson plan: it says nothing about how you drive it alone.
- **Stint coach.** A lap within 1.2% of your best, with no more than two
  wheels off, is "in the window". The end-of-lap note counts them in a row,
  and 3, 5, 10 and 20 in a row are marked. Going to the pits ends the stint.
- **Licence** (Panel → Coach), for this car on this track:

  | Licence | Clean laps in a row | Training steps | Best lap within | In the window in a row |
  |---|---|---|---|---|
  | D: track ready | 3 | | | |
  | C: club racer | 5 | 3 of 5 | 6% of the limit lap | |
  | B: racer | 10 | 4 of 5 | 3% | 5 |
  | A: endurance ready | 20 | 5 of 5 | 1.5% | 10 |
  | Pro | 20 | 5 of 5 | 0.5% | 20 |

  The panel lists what you still need for the next one. Pace needs someone
  to be measured against, so without a teacher or a shared lap the ladder
  stops at D.

What a licence here means: you can drive this car on this track quickly and
keep doing it. What it does not mean: that you are ready for a real endurance
race. Night, rain, tyre wear, fuel, pit stops and racing against people who
fight back are not covered, and no app replaces the hours.

## Coaching stages

These stages determine what you practise. The separate assistance levels
in Progress control how much you hear. Panel → Coach shows your training
stage based on your pace level or the steps you have completed.

1. **Foundations** (Rookie, Novice): losses from running off, braking at the
   wrong place and missing the line are picked first, even when a slow apex
   costs more on paper. One live cue per corner, plus "turn in".
2. **Technique** (Club racer, Front runner): everything about corner speed,
   throttle and steering counts fully, and "same brake point every lap"
   lessons begin. Two live cues per corner.
3. **The limit** (Expert and up): trail braking and "find the limit".

## Replaying a session

**From the release ZIP**, open **Review latest session.bat** or drop a
`.session.txt` file onto **Review No Notes.html**. Add the matching
`.txt` for the teacher ghost. This runs locally. The launcher caches one
review in `%LOCALAPPDATA%\PaceCoach\Latest review.html`. The offline reader
reconstructs the lap from recorded data. It has no original radio or HUD.

**From source**, use Bash, LuaJIT, ffmpeg and Python 3 to generate a replay
with reconstructed calls and HUD, or to run the scripted demo.

```sh
tools/make_replay.sh demo.html 30
```

For your own session, leave **Keep the last laps of each session** enabled.
The app saves up to 20 laps next to the report. Replace the sample
paths below with your session and matching car/track files.

```sh
tools/make_replay.sh my-session.html --session my-car.session.txt --combo my-car.txt
```

Open the HTML file in a browser. Select a turn and press **L** to loop it.
Use **[** and **]** to switch laps at the same spot. Compare the solid pedal
traces with the dashed reference and check your exit speed. **Space** pauses
playback. **Shift + Left/Right** steps a frame. Click a caption to hear it again.

**Call the lap** opens a blind comparison when the recording supports it.
Choose a turn and a measured signal, or skip to the debrief. The score for
this browser exercise lasts for the page visit. The chase camera renders
the logged motion against stylized scenery. A browser with canvas capture
and WebM recording can save a silent vertical highlight locally.

**Ask** in the replay answers a limited set of questions from the local
measurements after the reveal. Typed questions work offline. Read-aloud
requires an installed English voice. Mic input is optional and appears
only in a supported top-level secure page with an on-device English pack.
There is no network recognition fallback.

**First Solo** jumps to the first quiet lap in a mixed session. The
**Driving solo** strip lets you replay any lap by assistance level. Its
statistics use only the laps in that file. Older recordings without mode
labels can still play but cannot establish a Solo result.

**Read the lap** uses two consecutive valid laps with the same reference type.
The choices come from your own measured exit speeds. You can try it solo.
The page skips incomplete, ambiguous or nearly identical examples. From 0.12.0
onwards detected traffic is excluded. In the demo, the learner and its pedal
inputs are scripted.

The yellow car is yours. The white ghost follows the teacher from the
matching file, or your fastest valid lap in the session if there is no
teacher. Without a valid reference, you can still replay your own driving.
The graph keeps that reference even when the coach moves on to the limit lap.

The source build runs the current app again over your saved laps. The calls can differ from
what you heard in the car. Lap validity is recorded, but the file lacks the
individual lock-ups, slides and track-limit events.

## The session report

After every lap the app writes the session up as plain text in
`Documents\Assetto Corsa\PaceCoach\<track>__<car>.report.txt`: laps, best
lap, benchmark, pace level, the focus corner, where the time goes, skills,
what the coach said, mistakes, the grip it has seen, and anything the game
build is missing. When there is a lesson, the report also records the
observation, explanation, exercise and check. Panel → Coach shows the exact path. It is the file to send
when you want a second opinion on your driving, or when something looks
wrong.

## Past the teacher

The AI is a decent driver, not a great one. Once your best lap is faster than
every real lap the app has, it stops comparing you with a lap somebody drove
and builds one instead.

- **The limit lap** follows the line of your own best lap. Its speed comes
  from the most cornering, braking and acceleration this car has been seen to
  produce: by the teacher, by a friend's lap, and by the grip meter while you
  drive. Braking and turning share the tyre, so it brakes into the corner the
  way a fast driver does. It is never slower than your real lap anywhere, and
  never more than 8% faster at any point.
- **"Find the limit."** When no corner is losing time against it, the coach
  picks a corner and asks for a little more: brake a touch later, carry a
  little more speed. Two tries, then the next corner.
- **The limit moves.** Corner harder than anything seen before and the limit
  lap rises in every corner of that speed range, which gives the coach new
  losses to work on. The ladder has no top rung you can stand on.
- **Trail braking.** When the benchmark keeps the brake on into the corner
  and you let go early, the feedback says so.
- **Pace level** (Panel → Coach): your best lap as a share of the limit lap.
  Rookie, Novice (within 10%), Club racer (6%), Front runner (3%), Expert
  (1.5%), On the limit (0.5%).

What this is not: a world record. The limit lap only knows the grip somebody
has actually shown in this car. To be measured against a truly fast driver
you need one of their laps, and there are two ways to get it:

- **A shared lap.** A few seconds after start the app asks this repository
  for `laps/<track>__<car>.txt`. If someone has put a lap file there it is
  downloaded, kept for offline use, and used whenever it is the fastest lap
  the app has. [laps/README.md](laps/README.md) says how to share yours.
  Most cars and tracks have none yet.
- **A friend's file**, as described under "A lap from a faster friend".

## How to practise with it

A plan for your first sessions. Stay on one car and one track: a slow,
forgiving car (for example the Abarth 500 or the BMW M3 E30) on a short track
(for example Magione or Vallelunga Club). Get a teacher lap early.

1. **Learn where the track goes.** Drive slowly. Listen to the calls and look
   as far ahead as you can. Goal: three clean laps in a row (training step 1).
2. **Do what the focus says, and only that.** One corner, one change. Leave
   the rest of the lap alone until the coach moves on.
3. **Brake in a straight line.** Brake when the cue comes, firmly, with the
   wheel straight. Ease off the pedal as the car slows. If you hear "too
   early" or "ease off", you are giving time away before the corner.
4. **Slow in, fast out.** Finish your braking, turn at "turn in", wait until
   you can see the exit, then squeeze the throttle as you straighten the
   wheel. Goal: no "wait", no "full throttle".
5. **Use all the road.** Start each corner from the outside edge, touch the
   inside at the middle, and let the car run back to the outside on the way
   out. Follow the line on the track and listen for "move left / right".
6. **Be consistent.** Three laps within half a second of each other is the
   last training step. Then look at "Where the time goes" and start again
   from the top of that list.

Two habits that help more than anything else: look where you want to go, not
at the bonnet, and change one thing at a time.

## Settings

Panel → More → Settings.

- **Beginner HUD**: one thing at a time. Off adds deltas and pedal bars.
- **Show mistake tips**: also covers the feedback after each corner.
- **Spoken corner callouts**, **Sound at the brake cue**,
  **Beep instead of "brake"**, **Say "throttle"**, **Volume**.
- **Live coaching while I drive**, **Say "turn in"**,
  **Say "move left / right"**, **Focus corner**, **Tell me when a corner
  goes well**.
- **Brake cue earlier by**: extra warning time, 0 to 1 second.
- **Call corners ... before braking**: how early a corner is announced,
  2 to 6 seconds.
- **Brake bars beside the road** and how far from the middle they stand.
- **Line turns red where I have to brake at my own speed**. Off: the line
  shows where the benchmark brakes.
- **Driving line on the track**, **Pedal bars on the advanced HUD**,
  **Speed bar against the benchmark**.
- **Corner repeat** and the button for it, **Lead car**, **Cones and my
  brake marker**, **Corner strip on the HUD**.
- **I use a gamepad**: turns off the steering-smoothness check and the
  steering feedback after corners.
- **Keep the last laps of each session**, **Download a shared fast lap**.
- **Spotter**: calls for cars alongside.
- **Speeds in mph**.
- **Swap left and right**: only if callouts are mirrored.
- **Updates**: see above.

Your laps and your history are saved in `Documents\Assetto Corsa\PaceCoach\`,
a few small files per car and track. Updating or reinstalling the app does
not touch them.

The personal notebook uses `driver-profile.txt` for clean laps,
`driver-reads.txt` for the latest 200 prediction outcomes and
`driver-challenges.txt` for dated achievements. Keep separate data folders
when sharing a simulator. The pilot instructions cover this setup.

## For tinkering

The `tests`, `tools`, `install` and `extras` folders are not used by the
game. With LuaJIT installed:

```
luajit tests/run.lua            # logic tests
luajit tests/smoke.lua          # whole app against a stand-in for the game
luajit tests/practice.lua       # feedback, goals, repeat cues and corner review
luajit tests/learning.lua       # diagnoses, corrections and evidence
luajit tests/incidents.lua      # recurring car signals and traffic
luajit tests/study.lua          # Learn, memory lap, debrief and next session
luajit tests/support.lua        # automatic progression and recovery
luajit tests/adaptive.lua       # live modes, spotter, saved history and report
luajit tests/earned_radio.lua   # full radio for a beginner, quiet only after a clean pass
luajit tests/arrival.lua        # too-fast warning, brake bars, live line and their fallbacks
luajit tests/graduation.lua     # quiet control, frozen driver, wheel help and pit navigation
luajit tests/profile.lua        # condition matching, retention and transfer
luajit tests/evidence.lua       # verified inputs, trade-offs and missing signals
luajit tests/school.lua         # lessons and challenges
luajit tests/engineer.lua       # pit questions and comparison rules
node tests/debrief.cjs          # matched playheads, local ghost and trend
node tests/review.cjs           # local import and reconstruction
node tests/driver-study.cjs     # allocation, data entry and pilot analysis
luajit tests/racecraft.lua      # offline AI, sampling and invalid-lap guards
luajit tests/diagnosis.lua      # two blind predictions, clarity checks and scoring
luajit tests/identity.lua       # recent history, strengths and repeat patterns
luajit tests/return_check.lua   # first screen, pit exit and three Solo laps
luajit tests/plateau.lua        # cue delivery and recheck
luajit tests/challenges.lua     # achievements, dates and frozen targets
luajit tests/circuit_names.lua  # aliases, layouts, display and saved anchors
luajit tests/retention.lua 42   # synthetic controls, 20 practice and six quiet laps
node tests/instinct.cjs         # blind comparisons and chase camera
node tests/pit_chat.cjs         # offline answers and local-only speech
luajit tests/solo_split.lua     # comparable corner segments
luajit tests/independence_board.lua  # progress display and text fallback
node tests/independence.cjs     # replay trends, radio transitions and seeking
node tests/read_lap.cjs         # replay questions, ties and missing samples
luajit tests/map_layout.lua     # map sizing, crowded corners and fallback APIs
luajit tests/replay.lua         # matching teacher, solo and invalid sessions
luajit tests/story.lua 45       # prints what the coach says to a simulated learner, lap by lap
tools/make_replay.sh out.html   # the same session as a page you can watch (needs ffmpeg, python3)
tools/make_voice.sh [voice]     # regenerate the voice clips (macOS)
luajit tools/make_update.lua "what is new"   # refresh update.txt before a commit
```

`update.txt` is the list the in-app updater reads. The tests fail when it does
not match the files, so it cannot be forgotten. The main tuning values live in
`src/config.lua`. The coaching copy lives in `src/strings.lua` and the
Learn modules in `src/learning.lua`, `src/incidents.lua` and `src/recall.lua`. Only
`src/sim.lua` reads game state.

## License

MIT. See [LICENSE](LICENSE).
