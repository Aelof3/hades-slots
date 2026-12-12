# Chronicle cutscenes

Every Chronicle chapter opens with a short cutscene: **five cinematic snapshots** of the event, each held for several seconds while its line of narration types in along the bottom of the screen. It ends on **the toll**: the historical death toll in words, then the number of souls the chapter sends you counting up fast. The player can click (or press Space/Enter) to move on, or Skip straight to the toll.

The script lives in `data/cutscenes.json`; this file is generated from it by `python3 tools/gen_cutscene_doc.py`, so edit the JSON and re-run the script rather than editing this file.

## How it plays

- **Snapshots**: each image slowly pushes in and drifts (a Ken Burns move, a different direction per shot). The next image burns in through drifting smoke with a thin glowing ember edge, rather than a plain fade.
- **Text**: a dark band across the bottom carries the narration. The outgoing line sinks and fades; the new line types on letter by letter with a soft glow, centred, in the body font. A small roman numeral (I to V) marks the shot.
- **Title**: over the first shot, the chapter title, era and place fade in at the top left.
- **Effects**: each shot has animated atmosphere drawn over the image (the `fx` list in `data/cutscenes.json`, drawn by `scripts/visual/cutscene_fx.gd`): rain, rain_light, lightning, lightning_far, mist, dust, godrays, bubbles, souls, embers, smoke, fireglow, torchglow, flicker, ash, quake (camera shake), water, sparks, flash, snow, spray, gas, petals, redsky; and post-processing that reworks the picture itself (one pass, `shaders/cutscene_post.gdshader`): heat (heat haze), caustics (underwater light), lens_rain (drops on the lens), shockwave, firelight, smoke_drift (smoke creeping in from the edges), fever (a pulsing sickly vignette), ghost (drifting double images), grief (colour draining away), film (grain, flicker, gate weave), aberration (colour split on impacts), bloom, lightshafts (from the image's brightest spot). They fade in with the shot and out with it; reduced motion / flashing tones them down.
- **The toll**: the screen sinks to black with rising embers, *THE TOLL* in the title font, the historical line beneath it, then the souls you must judge count up quickly from zero, with ticking, to the chapter's total. Then **Begin the judgment**.

## Asset spec

- **5 images per chapter, 70 in all.** 1920x1080 PNG (16:9), no text or logos in the image.
- **Path**: `assets/chronicle/cutscenes/<chapter id>/shot_<n>.webp` (or `.png`), n = 1 to 5 (for example `assets/chronicle/cutscenes/troy/shot_3.webp`). The repo keeps WebP (quality 92); the PNG originals stay local in `assets/chronicle/cutscenes_png/` (git-ignored). The game picks them up automatically. Until an image exists, the chapter's background stands in, with a different crop and colour grade per shot.
- **Style**: the game's painted gothic look (like `assets/scene/backgrounds/*.png`): dramatic light, muted palette with violet shadows, cinematic wide framing. Keep the **bottom quarter** fairly calm and dark (the narration sits there) and leave some room around the subject (the camera slowly pushes in about 10%).
- **Tone**: these are real catastrophes. Show scale, fear and grief, not gore. Distant figures, silhouettes, shrouded bodies, smoke and light carry it.

## The chapters

### I. The Great Deluge

*Age of Myth, The drowned world.* Chapter id `deluge`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | An ancient river valley at dusk: reed huts, terraced fields, cattle pens, a wall of black storm clouds massing on the horizon.<br>`assets/chronicle/cutscenes/deluge/shot_1.webp` | Before the first cities had names, the rains came, and did not stop. | mist, lightning_far, dust |
| 2 | Torrential rain over a river bursting its banks; villagers dragging livestock and children up a muddy hillside, lightning overhead.<br>`assets/chronicle/cutscenes/deluge/shot_2.webp` | Rivers left their beds. The sea crept inland. Every people that survived would remember this. | rain, lightning, lens_rain |
| 3 | A lone reed boat on a vast grey sea, rooftops and treetops barely breaking the surface, lightning splitting the sky.<br>`assets/chronicle/cutscenes/deluge/shot_3.webp` | Whole valleys vanished beneath the water. Those on the hilltops watched the world go under. | rain, lightning, mist, lens_rain |
| 4 | Underwater: silhouettes of the drowned drifting slowly down through murky green water toward a faint violet glow far below.<br>`assets/chronicle/cutscenes/deluge/shot_4.webp` | One by one, the drowned sank past the light, down and down, to the gates of the Underworld. | bubbles, godrays, caustics, lightshafts |
| 5 | The Underworld shore: a long procession of soaked, bewildered souls lit by violet torches, a brand-new gothic slot-machine cabinet waiting at the river's edge.<br>`assets/chronicle/cutscenes/deluge/shot_5.webp` | The first great procession. Your Judgment Engine was new, Lord Hades. So were they. | souls, mist, torchglow, firelight, ghost, bloom |

**The toll:** "No one counted the dead of the flood. Every people that survived remembers it." Then the counter: **126 souls** await your judgment.

### II. The Fall of Troy

*c. 1180 BCE, Ilion, on the Hellespont.* Chapter id `troy`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | Bronze Age Troy at sunset: massive sloping walls and towers above the plain, a thousand Greek ships beached along the shore below.<br>`assets/chronicle/cutscenes/troy/shot_1.webp` | For ten years the Greeks camped beneath the walls of Ilion, and the walls held. | dust, godrays |
| 2 | Night inside the city gates: a colossal wooden horse, Trojans celebrating around it with torches, garlands and wine.<br>`assets/chronicle/cutscenes/troy/shot_2.webp` | Then the besiegers sailed away, leaving a gift. Troy dragged it inside and celebrated. | torchglow, embers, firelight, bloom |
| 3 | Moonlight: armoured warriors slipping down a rope from a hatch in the horse's belly; others hauling open the great gates to a waiting army.<br>`assets/chronicle/cutscenes/troy/shot_3.webp` | In the dark, the horse opened. The gates followed. | mist, dust |
| 4 | Troy in flames: towers collapsing, silhouettes fleeing through burning streets, embers filling the sky.<br>`assets/chronicle/cutscenes/troy/shot_4.webp` | By dawn Ilion burned. Heroes and townsfolk fell side by side in the streets. | embers, smoke, fireglow, heat, smoke_drift |
| 5 | Grey dawn over the smoking ruined citadel; a line of pale shades walking down toward a misty river.<br>`assets/chronicle/cutscenes/troy/shot_5.webp` | The heroes arrive proud and bloodied. The townsfolk arrive with nothing at all. | smoke, souls, mist, smoke_drift, ghost |

**The toll:** "Legend gives no count. Ilion was never rebuilt as it had been." Then the counter: **237 souls** await your judgment.

### III. The Wrath of Thera

*c. 1600 BCE, The Aegean Sea.* Chapter id `thera`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | A rich Bronze Age harbour town on a volcanic island: painted houses, frescoes, fishing boats, a thin plume of smoke above the mountain.<br>`assets/chronicle/cutscenes/thera/shot_1.webp` | On an island in the Aegean, a rich harbour town lived beneath a sleeping mountain. | dust, godrays |
| 2 | An earthquake cracking whitewashed streets; families carrying bundles down to boats in the harbour.<br>`assets/chronicle/cutscenes/thera/shot_2.webp` | The ground shook in warning, and many fled by sea. | quake, dust |
| 3 | A colossal eruption column tearing the island apart, lightning flickering inside the black ash cloud.<br>`assets/chronicle/cutscenes/thera/shot_3.webp` | Then the mountain tore itself open in one of the greatest eruptions humanity has ever seen. | ash, lightning, fireglow, heat, shockwave, aberration |
| 4 | Towering waves rolling across a dark sea toward a distant coastline of palaces, ash falling like snow.<br>`assets/chronicle/cutscenes/thera/shot_4.webp` | Ash fell across the sea, and great waves raced toward every shore of the Aegean. | ash, mist |
| 5 | Dusk over a drowned caldera: a broken ring of cliffs around a flooded crater, faint souls rising from the water like mist.<br>`assets/chronicle/cutscenes/thera/shot_5.webp` | An island became a ring of cliffs around the sea. Its people came down to you on the tide. | ash, souls, mist, caustics, ghost |

**The toll:** "Few bodies were ever found. How many the ash and the waves took is unknown." Then the counter: **317 souls** await your judgment.

### IV. The Plague of Athens

*430 BCE, Athens, in the Peloponnesian War.* Chapter id `athens`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | Athens in golden light: the Parthenon gleaming on the Acropolis, the Long Walls stretching to the harbour of Piraeus.<br>`assets/chronicle/cutscenes/athens/shot_1.webp` | Athens is at war with Sparta. Pericles brings the whole countryside inside the Long Walls. | godrays, dust, bloom |
| 2 | Crowded tent camps packed between the walls in summer heat, refugees shoulder to shoulder, smoke from cooking fires.<br>`assets/chronicle/cutscenes/athens/shot_2.webp` | The city swells with refugees, crammed together in the summer heat. | smoke, dust, mist, smoke_drift |
| 3 | A dim courtyard turned sick ward: fevered patients on straw, a helpless physician, a temple doorway behind.<br>`assets/chronicle/cutscenes/athens/shot_3.webp` | A fever arrives from the harbour. Physicians die tending the sick, and no remedy works. | flicker, dust, fever |
| 4 | Night: funeral pyres burning along the walls, mourners in dark cloaks, sparks rising toward the stars.<br>`assets/chronicle/cutscenes/athens/shot_4.webp` | The dead are burned on any pyre that can be found. Even the temples fill with bodies. | smoke, fireglow, heat, firelight |
| 5 | A darkened room: Pericles on his deathbed, the Acropolis glimpsed through a window at dusk.<br>`assets/chronicle/cutscenes/athens/shot_5.webp` | Pericles himself is taken. Athens never quite recovers its glory. | flicker, dust, ghost |

**The toll:** "Perhaps a quarter of Athens died: estimates run from 75,000 to 100,000." Then the counter: **445 souls** await your judgment.

### V. The Burying of Pompeii

*79 CE, The Bay of Naples.* Chapter id `vesuvius`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | Pompeii on a bright morning: forum, temples, market stalls, and Vesuvius green and quiet behind the town.<br>`assets/chronicle/cutscenes/vesuvius/shot_1.webp` | Pompeii, on the Bay of Naples: a prosperous town in the shadow of a quiet green mountain. | godrays, dust, lightshafts |
| 2 | A towering pine-shaped eruption column above Vesuvius, ash darkening the sky over the rooftops.<br>`assets/chronicle/cutscenes/vesuvius/shot_2.webp` | At midday the mountain splits. A column of ash climbs miles into the sky. | ash, smoke, heat, shockwave |
| 3 | Pumice and ash raining on narrow streets, people sheltering under cushions, a roof giving way.<br>`assets/chronicle/cutscenes/vesuvius/shot_3.webp` | Stones and ash rain on the town for hours. Roofs give way under the weight. | ash, quake |
| 4 | A glowing pyroclastic surge racing down the slope toward Herculaneum's shore at night, boats on the beach.<br>`assets/chronicle/cutscenes/vesuvius/shot_4.webp` | Then searing clouds of gas and ash roll down the mountain faster than anyone can run. | embers, fireglow, smoke, heat, smoke_drift |
| 5 | The buried town under grey ash at dawn, the bay beyond, ghostly figures standing among the ruins.<br>`assets/chronicle/cutscenes/vesuvius/shot_5.webp` | Two towns vanish in a single day, sealed beneath the ash for seventeen centuries. | ash, souls, mist, ghost |

**The toll:** "Estimates run to several thousand dead across Pompeii and Herculaneum." Then the counter: **893 souls** await your judgment.

### VI. The Plague of Justinian

*541 CE, Constantinople and the Mediterranean.* Chapter id `justinian`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | Constantinople's harbour crowded with grain ships from Egypt, the great dome of Hagia Sophia rising behind.<br>`assets/chronicle/cutscenes/justinian/shot_1.webp` | 541 CE. Grain ships from Egypt crowd the harbours of Constantinople, the greatest city of the age. | godrays, water, dust, bloom |
| 2 | The dark hold of a ship: rats scurrying over sacks of grain in lantern light.<br>`assets/chronicle/cutscenes/justinian/shot_2.webp` | In their holds ride rats, and on the rats ride fleas carrying a new plague. | flicker, dust |
| 3 | A colonnaded street with the sick lying in doorways, a physician in Byzantine robes, incense smoke.<br>`assets/chronicle/cutscenes/justinian/shot_3.webp` | At its height, thousands die each day. The Emperor himself falls ill, and survives. | smoke, dust, fever |
| 4 | Workers carrying shrouded bodies into the towers of the city walls at dusk.<br>`assets/chronicle/cutscenes/justinian/shot_4.webp` | The graves run out. The dead are stacked inside the towers of the city walls. | smoke, mist |
| 5 | An old map of the Mediterranean, darkness spreading along the trade routes from port to port.<br>`assets/chronicle/cutscenes/justinian/shot_5.webp` | From Constantinople it follows the trade routes around the sea, returning again and again for two centuries. | dust, mist |

**The toll:** "Estimates range from millions to tens of millions over the pandemic's long course." Then the counter: **2,049 souls** await your judgment.

### VII. The Mongol Conquests

*1206 to 1260s, From the steppe to the Danube.* Chapter id `mongols`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | The endless steppe under an enormous sky: a sea of horsemen and round felt tents gathered around a great banner.<br>`assets/chronicle/cutscenes/mongols/shot_1.webp` | On the steppe, the tribes unite under one khan: Genghis. | dust, godrays, lightshafts |
| 2 | Horse archers sweeping across a plain at full gallop, banners streaming, dust rising.<br>`assets/chronicle/cutscenes/mongols/shot_2.webp` | His riders move faster than any army before them. | dust, smoke, duststorm |
| 3 | A walled Central Asian city under siege: catapults, fire arrows, smoke over the ramparts.<br>`assets/chronicle/cutscenes/mongols/shot_3.webp` | Cities that open their gates may be spared. Cities that resist are emptied. | embers, smoke, fireglow, heat |
| 4 | Smoke over a ruined city: an empty market, broken minarets, birds circling.<br>`assets/chronicle/cutscenes/mongols/shot_4.webp` | From China to Persia to the Danube, whole regions are depopulated. | smoke, ash, smoke_drift, grief |
| 5 | Horsemen silhouetted on a ridge before a burning horizon at dusk.<br>`assets/chronicle/cutscenes/mongols/shot_5.webp` | The largest land empire the world has seen is built within a single lifetime. | embers, fireglow, smoke, heat, bloom |

**The toll:** "Estimates of the dead run to tens of millions, perhaps 40 million or more." Then the counter: **2,743 souls** await your judgment.

### VIII. The Black Death

*1347 to 1351, Europe, the Middle East and North Africa.* Chapter id `black_death`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | A Mediterranean port at dusk: trading galleys at the quay, sailors unloading, rats running along the mooring ropes.<br>`assets/chronicle/cutscenes/black_death/shot_1.webp` | 1347. Trading galleys reach the ports of the Mediterranean carrying something deadlier than cargo. | godrays, water, lightshafts, dust_heavy, dusthaze |
| 2 | A medieval street: doors marked with painted crosses, a bell-ringer and a cart collecting the dead.<br>`assets/chronicle/cutscenes/black_death/shot_2.webp` | The plague spreads along every road and river. Doors are marked, and carts collect the dead. | mist, flicker, fever, dust |
| 3 | A procession of penitents through a town square, banners and smoke, crowds kneeling.<br>`assets/chronicle/cutscenes/black_death/shot_3.webp` | Some see God's punishment. Processions of penitents march from town to town. | smoke, flicker, dust, dusthaze |
| 4 | A churchyard at night, lit by candles, rows of shrouded bodies beside a long open trench.<br>`assets/chronicle/cutscenes/black_death/shot_4.webp` | Churchyards overflow. In some towns, half the people are gone. | flicker, mist, souls, firelight, ghost |
| 5 | An abandoned village in winter fog: empty fields, a silent church, smoke from no chimneys.<br>`assets/chronicle/cutscenes/black_death/shot_5.webp` | In four years perhaps a third of Europe dies, and the world that follows is a different one. | snow, mist, grief |

**The toll:** "25 to 50 million dead in Europe alone; perhaps 75 to 200 million across the world." Then the counter: **3,631 souls** await your judgment.

### IX. The Thirty Years' War

*1618 to 1648, The Holy Roman Empire.* Chapter id `thirty_years`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | Prague Castle, 1618: two officials thrown from a high window, an angry crowd of nobles inside the hall.<br>`assets/chronicle/cutscenes/thirty_years/shot_1.webp` | 1618. In Prague, two imperial officials are thrown from a castle window, and a war begins. | dust, flicker |
| 2 | Pike and musket formations clashing on a misty field, cannon smoke rolling over the ranks.<br>`assets/chronicle/cutscenes/thirty_years/shot_2.webp` | Catholic and Protestant crowns drag all of central Europe into a war of faith and power. | smoke, sparks, mist |
| 3 | Mercenaries looting a burning village, peasants fleeing with what they can carry.<br>`assets/chronicle/cutscenes/thirty_years/shot_3.webp` | Armies of mercenaries live off the land, plundering town after town. | embers, smoke, fireglow, heat, firelight |
| 4 | The burning of Magdeburg: a walled city in flames under a black sky, the river reflecting the fire.<br>`assets/chronicle/cutscenes/thirty_years/shot_4.webp` | Magdeburg burns. Some twenty thousand die in a single day. | embers, fireglow, smoke, heat, smoke_drift |
| 5 | Starving refugees on a frozen road past an empty church, a plague cart in the distance.<br>`assets/chronicle/cutscenes/thirty_years/shot_5.webp` | Hunger and plague follow the armies. Whole regions are left empty for a generation. | snow, mist, grief |

**The toll:** "Estimates run from 4.5 to 8 million dead." Then the counter: **4,897 souls** await your judgment.

### X. The Lisbon Earthquake

*1 November 1755, Lisbon, Portugal.* Chapter id `lisbon`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | Lisbon's grand waterfront on a bright morning, palaces and churches, crowds in their best clothes heading to Mass.<br>`assets/chronicle/cutscenes/lisbon/shot_1.webp` | 1 November 1755. All Saints' Day. Lisbon's churches are full and their candles lit. | godrays, dust |
| 2 | Inside a cathedral as the vaults crack and fall, dust pouring through shafts of light.<br>`assets/chronicle/cutscenes/lisbon/shot_2.webp` | At half past nine the earth heaves. Churches and palaces fall on the faithful. | dust, quake, shockwave, aberration, sandhaze, dust_heavy, dusthaze |
| 3 | Survivors crowding the riverbank, the harbour floor exposed as the sea draws back, ships tilted in the mud.<br>`assets/chronicle/cutscenes/lisbon/shot_3.webp` | Survivors flee to the open waterfront, and watch the sea draw back from the harbour. | mist, water, dust |
| 4 | A great wave crashing over the quay and the ships, people running from it.<br>`assets/chronicle/cutscenes/lisbon/shot_4.webp` | Then the wave comes in. | spray, quake, rain_light |
| 5 | Night: fires burning across the ruined city for days, a red sky reflected in the river.<br>`assets/chronicle/cutscenes/lisbon/shot_5.webp` | Candles toppled in the churches become fires that burn for days. | embers, fireglow, smoke, heat, firelight |

**The toll:** "Estimates for Lisbon range from 30,000 to 50,000 dead." Then the counter: **5,392 souls** await your judgment.

### XI. The Great Hunger

*1845 to 1852, Ireland.* Chapter id `famine`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | Green Irish fields of potato plants around small stone cottages under a soft grey sky.<br>`assets/chronicle/cutscenes/famine/shot_1.webp` | Ireland, 1845. For millions, the potato is almost the only food. | mist, dust, dusthaze |
| 2 | Blackened, rotting potato plants; a farmer kneeling in the field, holding a ruined tuber.<br>`assets/chronicle/cutscenes/famine/shot_2.webp` | A blight turns the fields black overnight, and it returns year after year. | mist, rain_light, lens_rain |
| 3 | A harbour where ships are loaded with sacks of grain while a hungry crowd watches from behind a line of soldiers.<br>`assets/chronicle/cutscenes/famine/shot_3.webp` | Food is still shipped away while the people who grew it go hungry. | mist, dust, dusthaze |
| 4 | Rain over a soup-kitchen queue; a family evicted, their cottage being torn down behind them.<br>`assets/chronicle/cutscenes/famine/shot_4.webp` | Families are evicted, workhouses overflow, and fever follows hunger. | rain, lens_rain |
| 5 | An emigrant ship leaving at dusk, abandoned cottages on the hillside behind.<br>`assets/chronicle/cutscenes/famine/shot_5.webp` | A million die. A million more leave on crowded ships, and Ireland is changed forever. | mist, water, souls, grief |

**The toll:** "About one million dead, and another million who left Ireland forever." Then the counter: **5,544 souls** await your judgment.

### XII. The Voice of Krakatoa

*27 August 1883, The Sunda Strait.* Chapter id `krakatoa`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | The tropical Sunda Strait: palm-fringed coasts of Java, sailing ships, and Krakatoa island smoking offshore.<br>`assets/chronicle/cutscenes/krakatoa/shot_1.webp` | 1883. In the strait between Java and Sumatra, the island of Krakatoa begins to smoke. | smoke, godrays, dust |
| 2 | A cataclysmic explosion, shock-wave rings rippling through the clouds over the sea.<br>`assets/chronicle/cutscenes/krakatoa/shot_2.webp` | On 27 August it destroys itself with the loudest sound in recorded history. | flash, quake, ash, heat, shockwave, aberration, sandhaze, dust_heavy, dusthaze |
| 3 | A towering tsunami sweeping into a coastal town of stilt houses, a lighthouse and palm trees.<br>`assets/chronicle/cutscenes/krakatoa/shot_3.webp` | Waves up to thirty metres high sweep the coasts of Java and Sumatra. | spray, quake, rain_light |
| 4 | Rafts of grey pumice drifting on a dark sea, a steamship stranded far inland in the jungle.<br>`assets/chronicle/cutscenes/krakatoa/shot_4.webp` | Ships are carried inland, and rafts of pumice drift across the ocean. | mist, water, dust, dusthaze |
| 5 | Months later: a blood-red sunset over a European city's rooftops, people staring at the sky.<br>`assets/chronicle/cutscenes/krakatoa/shot_5.webp` | For months, ash in the sky turns sunsets red around the world. | redsky, dust, bloom, lightshafts |

**The toll:** "More than 36,000 dead, most of them taken by the waves." Then the counter: **6,054 souls** await your judgment.

### XIII. The Great War

*1914 to 1918, The Western and Eastern Fronts.* Chapter id `great_war`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | A railway station in 1914: crowds cheering soldiers onto a train, flags and flowers.<br>`assets/chronicle/cutscenes/great_war/shot_1.webp` | 1914. Crowds cheer the soldiers off. Everyone says it will be over by Christmas. | smoke, dust, film, dusthaze |
| 2 | Trench lines across a cratered no man's land, barbed wire, rain and mud.<br>`assets/chronicle/cutscenes/great_war/shot_2.webp` | The armies dig in. A line of trenches runs from the sea to the Alps. | rain, mist, lens_rain, film |
| 3 | Soldiers climbing over the top into artillery smoke and flashes.<br>`assets/chronicle/cutscenes/great_war/shot_3.webp` | Machine guns and artillery turn every advance into slaughter. | sparks, smoke, flash, shockwave, smoke_drift, film, aberration |
| 4 | A yellow-green gas cloud drifting over the trenches, soldiers in gas masks.<br>`assets/chronicle/cutscenes/great_war/shot_4.webp` | Gas drifts across the mud. A few miles of ground become the deadliest on Earth. | gas, mist, film, gas_heavy, dust |
| 5 | Endless rows of white crosses across a field of red poppies under a pale sky.<br>`assets/chronicle/cutscenes/great_war/shot_5.webp` | Four years later, the guns fall silent over a continent of graves. | petals, dust, grief, film |

**The toll:** "Roughly 15 to 22 million dead, soldiers and civilians." Then the counter: **8,674 souls** await your judgment.

### XIV. The Influenza of 1918

*1918 to 1920, Every continent.* Chapter id `influenza`.

| Shot | Snapshot (image) | Narration (text on screen) | Effects |
|---|---|---|---|
| 1 | A 1918 army camp hospital: long rows of beds, nurses in white, windows open to the cold.<br>`assets/chronicle/cutscenes/influenza/shot_1.webp` | 1918. The war is ending, and a new influenza moves through the crowded army camps. | dust, godrays, fever, film, lightshafts |
| 2 | Troop ships and steam trains carrying soldiers home through a grey port.<br>`assets/chronicle/cutscenes/influenza/shot_2.webp` | Troop ships and trains carry it home to every continent. | smoke, mist, film, dust |
| 3 | A city street with people in cloth masks, a theatre's doors chained shut, a 'closed' sign.<br>`assets/chronicle/cutscenes/influenza/shot_3.webp` | Cities close their schools and theatres. People wear masks in the streets. | mist, dust, film |
| 4 | An overwhelmed hospital corridor, masked nurses, coffins stacked by the door.<br>`assets/chronicle/cutscenes/influenza/shot_4.webp` | It kills the young and healthy most of all. Coffins run short. | flicker, dust, fever, film |
| 5 | A quiet, empty street at dawn in 1920, a single figure walking, a world map ghosted in the sky behind.<br>`assets/chronicle/cutscenes/influenza/shot_5.webp` | In three waves it circles the globe, killing more people than the war itself. | mist, dust, souls, ghost, film |

**The toll:** "Estimates range from 17 to 50 million dead, and some as high as 100 million." Then the counter: **10,311 souls** await your judgment.
