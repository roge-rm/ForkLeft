# ForkLeft

ForkLeft is a forklift simulation game for Android. Work through a career as an independent lift truck operator, starting with a basic forklift and working your way up. There are 10 different trucks to choose from (unlocked as you go), working on 12 different work sites. See below for more details on both.

Please open an issue here to report any problems you have or join [my discord](https://discord.gg/9Wun47jGC6) and chat about it in the #forkleft channel.

Please note: this is in no way intended to train you on how to use a fork lift and this game does not it any way translate to skills in real life.

Enjoy!
Dan

---

## Screenshots

<table>
  <tr>
    <td align="center"><img src="screenshots/warehouse.png" width="400" height="180" alt="First-person view of a carton pallet between the racks at Cedar Wholesale"><br>Handle carton pallets in Cedar’s narrow aisles</td>
    <td align="center"><img src="screenshots/alder.png" width="400" height="180" alt="First-person view lining up adjustable forks with a stillage at Alder Machine Works"><br>Shift and space the forks for Alder’s offset pockets</td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/reach.png" width="400" height="180" alt="Third-person view of the Reach Truck with its mast raised to the top rack at Northline Cold Storage"><br>Extend the forks to Northline’s 4.10 m shelf</td>
    <td align="center"><img src="screenshots/trial.png" width="400" height="180" alt="First-person view waiting for a worker on the Pine Market pedestrian crossing"><br>Wait for staff at the Pine Market crossing</td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/containers.png" width="400" height="180" alt="First-person view of the yellow spreader with the lock button showing Locked at Port Mason"><br>Lock the spreader onto a container</td>
    <td align="center"><img src="screenshots/port-stack.png" width="400" height="180" alt="Third-person view of the container handler holding an empty container above stack S1"><br>Line up the container over stack S1</td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/night.png" width="400" height="180" alt="First-person view of the headlights and blue spot lighting the wet yard at Juniper Freight"><br>Use the truck lights on a rainy night at Juniper</td>
    <td align="center"><img src="screenshots/job-board.png" width="400" height="180" alt="The job board showing the freight, truck and night premium for a Riverbend contract"><br>Check the load, truck and pay before booking a shift</td>
  </tr>
</table>

---

## Installing

### Android

Get the APK from [Releases](https://github.com/roge-rm/ForkLeft/releases). It's for 64-bit ARM phones and tablets with Android 7.0 or newer.

From 0.18.0, you can also add [my F-Droid repo](https://hunke.ws/fdroid/repo?fingerprint=80438B253C257BCCE05CDCB9E3AC9B6174C2250659962B14FCBE7F32FD42D53E) and install ForkLeft there.

New versions install over the old one and keep your careers. A debug build uses a different key, so uninstall it before installing a release. That clears its saves.

### Linux and Windows

From 0.18.0, [Releases](https://github.com/roge-rm/ForkLeft/releases) include x86-64 and ARM64 Linux AppImages and Debian packages. Make the AppImage executable before opening it. On 64-bit Windows, run the installer or unzip the portable build and open `ForkLeft.exe`.

If you already use [my apt repo](https://hunke.ws/apt/), run:

```sh
sudo apt update
sudo apt install forkleft
```

### Browser

[Play ForkLeft](https://play.hunke.ws/forkleft/) from 0.18.0 in a browser with WebGL 2. Careers and settings are saved in that browser. You can use the keyboard or the on-screen controls.

## Career

Career has three slots. Each one has its own name, operator, cash and trucks. A new career starts with an Orientation shift that walks through the controls. You can skip it.

Dispatch opens on the freight office. Job board has the day's offers. Each one shows the site, the loads, the pay, the deadline, the truck it needs and a map of the route. Pick one and tap Start shift. Next day gets a new board.

Pay is a call-out fee, an amount for every load the client accepts and a bonus for a good shift. Running costs, transport, rental and any stock you wrote off come off the invoice. A shift is graded with one to three stars:

- One star for every load delivered.
- Two with no drops or hard contacts.
- Three when also at or under the target time.

Each client has a standing from 0 to 5, shown on the Clients page in the office. Stars raise it, and write-offs and missed deadlines lower it. At 3 the client offers better-paid work, and at 5 a standing contract. Holt Lifting, a rival outfit, sometimes works the same site with you on a two-crew shift.

Some shifts bring something extra: a rush add-on over the radio, a fragile surprise, a blocked aisle, a misplaced pallet or a safety walk. From Day 8 some shifts are at night, and from Day 10 it can rain at the outdoor sites. Both pay a bit more. Wet paint and steel plates grip less, and mud gets slicker.

### Worksites

| Site | What's there |
|---|---|
| Cedar Wholesale | The first warehouse. Receiving, shelf work, high racks, glass and trailer loading at D2. |
| Juniper Freight | An outdoor freight yard with a shuttle crossing the road. |
| Alder Machine Works | A machine shop with offset stillages on raised press stands. |
| Pine Market Produce | Cooler lanes and crate returns. Staff cross at the painted crossing. |
| Riverbend Building Supply | Bagged stock to pickup stalls and long timber bundles. |
| Northline Cold Storage | Cold rooms behind airlock doors and freezer racks up to 4.10 m. |
| Foundry Cross-dock | Trailers to unload and stamped manifests at the desk. |
| Willow Timber | Board bundles and mill parts through mud and gravel. |
| Meridian Beverage Plant | Fragile glass over dock plates and empty cases back to bottling. |
| Port Mason Intermodal | Rail shed skids, then empty containers to inspect and stack. |
| Granite Precast | Long castings onto dunnage, in crane order. |
| Redstone Steel Service Centre | Coils and machine skids at three load centres. |

### Trucks

The Mini Electric is yours from the start. The rest open over the career at the Dealer, to buy or rent for a shift. You can trade in the Mini for the Compact.

| Truck | Capacity | What it's for |
|---|---:|---|
| Mini Electric | 600 kg | Small loads and tight spots. |
| Compact | 700 kg | Side shift and adjustable forks for narrow slots and offset loads. |
| LPG Counterbalance | 1,100 kg | Heavier freight indoors and across the yard. |
| Stand-up Electric | 800 kg | A short stand-up truck for working inside trailers. |
| Reach Truck | 850 kg | A tall mast and a reach slide for high racks. |
| Pneumatic Diesel | 1,550 kg | Air tires for wet and broken ground. |
| Rough-terrain Nimble | 1,650 kg | Mud and gravel. |
| Rough-terrain Heavy | 2,600 kg | Heavier loads on rough ground. |
| Heavy Diesel | 7,500 kg | Steel coils, castings and machine skids. |
| Empty Container Handler | 4,500 kg | Grips containers by their corner fittings. |

The Dealer also sells upgrades for each truck you own: a fork camera, grip tires, a blue spot, a fork laser, a quieter drive and paint. Hard contacts wear a truck down. A worn truck lifts slower and costs more to run until you pay for a Service.

## Time trials and Practice

Time trials run on eight courses, each with the trucks that fit it. Every truck earns its own gold, silver or bronze medal, and a ghost of your best run drives alongside you.

Practice has eight lessons:

- Reverse parking
- Floor lift
- Shelf lift
- Fork fit
- Drive lock and Park
- Reach slide at height
- Stand-up trailer stamp
- Container locks

Shift hints link to the lesson that covers them.

## Controls

Hold the phone in landscape. Steering is on the left. Slide left or right to steer.

Drive is on the right. Slide up for forward and down for reverse. Push against the way you're moving to brake, and keep holding to change direction once you've stopped. Let go to coast.

- Lift and Tilt sit above drive. Hold just off centre for slow, fine movement, or slide to the end for full speed. Push Tilt up to tip the mast forward.
- Slide your thumb out through the side of the drive box to lock the speed while you work the mast. Tap the centre to let it go.
- Hold Brake under steering to stop and hold the truck. Slide right from Brake to set the parking brake.
- The icons under steering are Rear, Front, Camera and Snap back. Drag on the screen to look around.
- The Compact has an extra pad for side shift and fork spacing. The Reach truck has one for the reach slide.

On a computer:

| Keys | What they do |
|---|---|
| WASD or arrows | Drive and steer |
| Space | Brake |
| E and Q | Lift and lower |
| R and F | Tilt forward and back |
| P | Parking brake |
| H | Hold the speed |
| J and L | Side shift |
| I and K | Spread and narrow the forks |
| U and O | Reach slide |
| C | Change camera |
| B | Look behind |
| Escape | Pause |

Right-drag to look around.

## Graphics and sound

There are cab and chase cameras. The cab view follows the truck as it pitches and rolls. The trucks and operators were modelled in Blender. You can change your operator's body, face, hair, glasses, hard hat and workwear.

Each truck has its own engine, motor and hydraulic sounds. Wood, steel and cartons each sound different when they hit something. Each site has its own background sounds.

The radio shuffles 15 original tracks I made in Acidulous and fades from one to the next. Music and Effects have their own volume in Settings.

## Building

ForkLeft uses Godot 4.7.2 with the Compatibility renderer and Jolt physics. The build scripts default to the Godot editor in a SnapRacers checkout beside this one. Set `FORKLEFT_GODOT` to use another editor and `FORKLEFT_GODOT_TEMPLATES` to point to a directory containing `4.7.2.stable` and its export templates.

```sh
tools/build-android.sh             # arm64 debug APK
tools/build-android.sh --emulator  # x86_64 APK for the emulator
tools/build-android.sh --release   # signed release APK in build/
tools/build-web.sh                 # browser build in build/web/
tools/build-release.sh             # APK, web, Linux and Windows builds with checksums
```

The radio's songs aren't in the repo. The build script copies them in from `FORKLEFT_MUSIC` when it's set. Without them the game builds and plays with the radio off.

The release build reads its key from `../Keys/forkleft-keystore.properties`, or from `FORKLEFT_SIGNING_PROPERTIES`. The worksite sound effects are baked into `audio/worksite.res`. Rebuild them with `build/godot/godot --headless --path . -s tools/bake-worksite-audio.gd`.

The game code is in `scripts`. Truck, operator and menu models are made by the Blender scripts in `art/blender` and loaded from `art/models`.

## Testing

The tests in `tests` run headless and drive the game with real physics:

```sh
build/godot/godot --headless --path . --fixed-fps 60 -s tests/paid_shift.gd
```

They cover driving, lifting and dropping loads, every site and truck, the career, the economy, menus and the touch controls. `tests/career_balance.gd` simulates long careers to check pay and when each truck can be bought.

## Licence

ForkLeft is free software under the GNU General Public License, version 3 or later. See [LICENSE](LICENSE).

Copyright © 2026 Dan Hunke.

It uses the [Godot Engine](https://godotengine.org), under the MIT licence. 
