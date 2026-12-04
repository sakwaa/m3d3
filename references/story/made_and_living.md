# Made and living: ideas after *Do Androids Dream of Electric Sheep?*

Chosen by the user on 2026-12-04: three of the novel's ideas fit the world and the character look
(used-future townsfolk, dead machines, the kept week). These are the ideas only, in our own form.
No names, coined words, characters, scenes or tests are taken from the book, and none of the
book's words appear in the game.
Story bible: `~/workspace/mstory/Story/story.md` (untouched; move these across when ready).

## What the novel does (summary)
Philip K. Dick, 1968. After a war, Earth is dusty and half-emptied. Living animals are so rare
that owning one is the measure of a decent life, and people secretly keep artificial ones. Androids
pass as human; what gives them away is a lack of empathy. Abandoned rooms fill up with useless
junk that seems to breed by itself. The book asks what makes something alive and real, and finds
the answer in caring for others.

## 1. Made vs living: the collectors
**Our version.** The collectors are *made*: perfect likenesses of townspeople, built by (or for)
the keeping god. They can do everything a person does except feel for someone else. That is
already how the bible describes them ("all alike, polite, strange, their dialogue slightly off").
Now it has a reason.

- They keep things because they can't care for them: safekeeping without tending.
- The town can't tell who is made. Aspect learns to tell through small kindnesses, not tests:
  a collector won't help an animal, won't notice a hurt friend, answers a grief with an offer.
- The friend who "lingers near the collectors" in Act 1: fear that a friend might be made, or
  might be *becoming* like them by hoarding.
- Restoring a god never "kills" them (bible: gods are restored, not killed). Open question:
  what happens to the made ones at the end? Do they wind down, gain something, or just go home?

**For the game.**
- Collector NPCs share one body build and one costume, with tiny tells (a too-even walk cycle,
  eyes that glow the wrong colour for a moment, the same idle on the same beat). The townsfolk
  presets (char_styles TOWNSFOLK) stay individual; the collectors are the exception.
- Dialogue: a `collector` voice that answers feelings with offers. Talk rules can flag *who
  noticed what*, so Aspect's kindnesses (helping, waiting, listening) are what unlock tells.
- A "who's made?" side thread across the kept week: someone in town might secretly be a made copy
  standing in for a person who handed themselves over.

### Where androids come from in the novel (background)
Built first as soldiers for the war that emptied Earth, then adapted into servants for the Mars
colonies: every emigrant gets one, a reward for leaving. A big manufacturer makes them, each model
harder to tell from a person. They are organic (grown, not metal); only a bone-marrow test or an
empathy test shows what they are. Some kill their owners and flee to Earth, where bounty hunters
are paid to track them down. Made on purpose: a war product turned labour product turned perk.

### Our collectors: pseudo-organic, people remade (user, 2026-12-04)
Not built from nothing: **townspeople whose living parts have been replaced, piece by piece,
with biomechanical ones** (cyborg in principle; no designs taken from any reference). The new
parts are grown and fitted, not bolted on: half flesh, half mechanism.

- **The injections.** A body rejects the new parts unless it takes regular injections that let
  it synthesise them as its own. The injections **change the bone marrow**: that is what a
  marrow test would find, and the one sure proof that someone has been remade.
- This answers open question 1: the collectors were people, remade (not hollowed out, not built
  from scratch).

Decided too (user accepted all five, 2026-12-04):
- **Why people agree.** It's the keeping god's offer of safekeeping applied to the body: parts
  that won't age, tire or fail, so *you* won't change. The protagonist's lie ("if nothing
  changes, nothing can be taken from me"), in flesh. Fits the bible's recruitment by visions.
- **What it costs.** The more that's replaced, the less they feel for others. Empathy goes with
  the living parts, so a lightly remade person can still be reached and a heavily remade one
  can't. That gives a scale, not a switch, and makes them people who can be helped back.
- **Dependency.** The injections come only from the collectors (the keeping god's storehouse
  under the square). Miss them and the parts start to reject: a reason they keep gathering, and
  a clock on anyone Aspect tries to free.
- **The parts themselves.** Grown from the dead machines' materials: verdigris bronze under the
  skin at joints, a lens for an eye, a too-smooth patch of skin. It ties them to the Permivors
  and the townsfolk's scavenged bronze, and gives the art small visual tells.
- **The marrow in play.** The healer (or the former collector) can read it. A late story beat
  could have a friend tested, or Aspect.

**Our version.** Untended places fill up with clutter and dust *on their own*: broken pots
multiply, a doorway silts up, gardens choke, rubbish drifts into corners. Tending pushes it back.
This is the story's answer (home is work and care) as something you can see on screen, and the
reverse of the keeping god: it hoards, so everything it doesn't tend rots.

- The ruined future (world B) is this taken to its end: storehouses overflowing, the rest
  buried in it.
- In the kept week it creeps between visits: a place you leave alone gets worse by water day; a
  place you helped stays clear.

**For the game.**
- A clutter layer per zone (a brush or PropSpec, per [[build-as-brushes]]): drift heaps, dust
  over the ground paint, broken-prop scatter, rising with a zone's neglect value. The set-piece
  and auto-dress builders already place props; neglect would add or remove a set.
- Neglect value per place, saved in GameState; it rises over the week and falls when Aspect or a
  helped townsperson tends it (sweeping, mending, clearing a channel).
- Look: the junk is the dead machines' leftovers (bronze scrap, cogs, cracked lenses) and the
  town's own broken things, never a generic trash texture.

## 3. Real vs made animals
**Our version.** Living animals are rare and treasured. Many households keep *made* animals:
clockwork pets built from dead-machine parts, worn as status and quietly passed off as real. The
glowing animals Aspect hunts (wildlife design) may be the last truly living ones of their kind.

- The hunting design (kill, glowing ones drop a grip piece) becomes a moral question: is the
  glow life itself? One option: a glowing animal can be *spared* or *followed* instead, and the
  grip piece comes from what it leads you to. Needs a decision before the first species is built.
- Made pets give townspeople small stories: the potter's "cat" that never eats, a family
  saving up for a living bird, a made bird winding down that someone wants mended.
- The sentinel enemies (dead machines that still move) sit at the far end of the same scale:
  made things that kept going without anyone tending them.

**For the game.**
- Made animals: our bird and lizard rigs with machine parts (bronze plates, a key on the back, a
  lens eye), a slightly stiff idle, a wind-down state. They can't be hunted; they can be mended.
- Living animals keep the soft, organic motion and the glow.

## 4. The broadcast (user, 2026-12-04)
**In the novel.** A cheerful TV and radio show runs almost round the clock, one beaming host
joking with guests; it turns out the host is a made being and the show sets out to unmask
people's shared faith as a fake. Alongside it, a TV-like box people hold to share one figure's
suffering. Broadcast as the voice of the made: constant, cheerful, eating away at real feeling.

**Our version.** The collectors' own broadcast: a cheerful voice that never stops, carried through
town from horn speakers and screen-boxes grown from dead-machine lenses. Always on, always
friendly, always offering safekeeping. It spreads as the collectors recruit: none at the
festival, a speaker in the square after it, more each week. Restored places fall quiet.

**For the game.**
- Props: a horn speaker on a post or a wall bracket (verdigris bronze, a lens glowing green when
  live); a screen-box in a window or on a stall, its lens flickering with the broadcast.
- Sound: a muffled, cheerful voice loop with no words you can make out (the in-game script
  never ships English), the same patter on the same beat each day of the kept week.
- World state: how many speakers are live = how far recruitment has got; silencing or mending
  them is part of freeing a place.
- Townsfolk idles: the heavily remade stop and face the nearest speaker when it swells.

## Open questions
1. ~~Are the collectors made by the keeping god, or townspeople it hollowed out?~~ Decided:
   townspeople remade with biomechanical parts (see above), for the reasons, costs and
   dependency above. Still open: can being remade be undone?
2. The glowing animals: hunt, spare, or both (a choice)?
3. Does junk spread through the kept week only, or across the real calendar too?
4. Does Aspect (dark face, glowing eyes, never says much) ever wonder if they are made?
   The wanderer's look already invites it.

## Sources
- Philip K. Dick, *Do Androids Dream of Electric Sheep?* (Doubleday, 1968). Themes only.
- [Wikipedia: Do Androids Dream of Electric Sheep?](https://en.wikipedia.org/wiki/Do_Androids_Dream_of_Electric_Sheep%3F)
