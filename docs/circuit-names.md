# Corner names

In **More → Track**, type a name, part of it, or a PaceCoach turn number.
Select a named turn to open its review. Polish and German names work with
or without diacritics. Ask accepts a name in a question such as
“Why was I slower at Brünnchen?” A section may cover several turns. Use
the T number when the app asks which one you mean.

The little arrow tile keeps its short T number. The name appears beside it
on approach. A spotter call has priority. The separate map shows the active
name at the bottom. The in-game radio keeps its short direction calls.
Named turns also appear in Learn, School and saved session reviews.

## Which version of the circuit?

1. At each detected apex PaceCoach asks CSP for the active layout's
   `ac.getTrackSectorName(progress)`. A name can cover more than one apex.
2. If available, the active layout's `data/sections.ini` supplies section
   ranges using IN, OUT and TEXT. A number by itself is insufficient.
   Files installed with the circuit remain untouched.
3. Without a local label the full clockwise Tor Poznań, Nürburgring GP and
   the complete Nordschleife have a built-in guide. A **~** in Track marks
   an approximate guide name. Poznań and GP are anchored to the first
   substantial right-hander and matched by direction and distance.
   The Nordschleife uses section windows on the full lap.
4. Sprint, tourist, endurance and combined configurations use their own
   supplied sections. Their start lines, cut-throughs and lap lengths differ.
   A missing match leaves a T number. The Poznań guide excludes kart, drift
   and reverse layouts.

Turn numbers come from the line the app detected. A mod with an extra kink
can change the numbers. Names have no effect on a speed, braking or scoring
target. New session files store named apex positions and directions. A
reconstructed replay accepts only a unique same-direction match within 45 m.
The browser reader cannot recover local sections missing from older files.

## Source notes

- [Automobilklub Wielkopolski](https://aw.poznan.pl/tor-poznan-1) and the
  [circuit plan](https://aw.poznan.pl/filemanager/photos/uploads/pages/92/tor_z_oznakowaniem_2.pdf)
  give the 4,083 m clockwise layout. Red post numbers identify marshals.
- The [walkthrough with Paweł Szkopek](https://www.scigacz.pl/Rekord,Toru,Poznan,,8211,,zrob,to,sam,8543.html)
  supplies names in lap order. Several labels, including the exit onto
  the short straight, describe a location. Local drivers use different
  names for the same turn. See [the discussion of local aliases](https://forum.scigacz.pl/about10290.html),
  [Hyundai's track description](https://www.hyundai.com/pl/pl/modele/ioniq5-n/Tor-Poznan.html)
  and [Michał Kolasiński's account](https://miatasm.com/zawsze-jest-kolejne-okrazenie-sesja-kolejna-impreza-czyli-pare-slow-o-pasji-torze-poznan/nggallery/slideshow/).
- The [Nordschleife plan](https://www.doc-scholl.de/fileadmin/website/Strecken%C3%BCbersicht/Streckenplaene/Streckenplan_N%C3%BCrburgring.pdf)
  separates official and informal names. The fallback windows adapt the
  [Nürburgring Map intervals](https://github.com/JJYing/Nurburgring-Map/blob/master/demo/corners.json)
  by JJ Ying. The MIT notice is included in `src/circuit_names.lua`.
- GP corner order was cross-checked against the [GP layout](https://irp-cdn.multiscreensite.com/ded8359b/files/uploaded/Info_Nbg-GP-Strecke.pdf)
  and the [SimHub GP A reference](https://github.com/StormFuel/simhub-turns-dash/blob/main/data/circuits/nurburgring-gp.json).
  Sponsor names can change. [The CSP SDK declarations](https://github.com/tobi/ac-tracer/blob/master/.claude/skills/csp-lua/reference/lib.lua#L2541-L2544)
  document the normalized position lookup.

The fixtures exercise the naming rules and the recording round trip.
Exact alignment still needs a drive in each installed layout.
