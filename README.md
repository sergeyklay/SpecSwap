# SpecSwap: Forever

SpecSwap: Forever is a World of Warcraft: Forever addon that changes your gear and UI when you switch between your Primary and Secondary Spec.

For each spec you can choose:

* an equipment set to equip
* an Edit Mode layout to activate
* whether the Cooldown Manager is shown or hidden
* whether the Personal Resource Display is shown or hidden

Each of these is set to Don't change until you pick a value. The equipment set goes on when you change spec or type `/ssf apply`, not when you log in.

SpecSwap: Forever can also keep the game from putting spells on your action bars when you change spec: check Don't add spells to action bars in the options. While it is checked, new spells from a trainer are not added to your bars either.

Mount gear can go on automatically while you ride. In the Mount section of the options, choose a trinket slot for Carrot on a Stick, and check Wear riding gloves and boots for gloves with Riding Skill and boots with Mithril Spurs. They come out of your bags when you mount, not on a flight path, and your own items go back on when you dismount. If you save an equipment set while mounted, the set saves the mount gear you are wearing.

Some trinkets work, or work better, only in certain places, and they can go on automatically there. In the Zone Trinkets section of the options, choose a trinket slot for the Argent Dawn trinket: Seal of the Dawn, Rune of the Dawn or the Argent Dawn Commission comes out of your bags in the Plaguelands, Stratholme and Scholomance. In each spec's section, Priests, Paladins and Druids can choose a slot for Royal Seal of Eldre'Thalas, which goes on where its bonus works, and every class can choose one for Jewel of the Guard Captain or Cleansed Vilebranch Icon, which goes on in forests and grasslands. Your own trinket goes back on when you leave, unless another of them takes the slot there. If two of them, or one of them and Carrot on a Stick, want the same slot, the one higher in the options goes on. If you save an equipment set while one of them is on, the set saves it.

## Installation

Install SpecSwap: Forever with the CurseForge app, or download the zip from CurseForge and extract it to `World of Warcraft\_forever_\Interface\AddOns\`.

## Usage

Open Options > AddOns > SpecSwap: Forever and pick what each spec should change. The settings are also found by the search box in Options. They are saved per profile, and the Profiles page under SpecSwap: Forever shares them between characters. The About page next to it shows how to get started and what each spec changes.

* `/ssf` opens the options.
* `/ssf apply` applies the active spec's settings again, including the equipment set.
* `/ssf status` prints what each spec swaps and which spec is active, marks an equipment set or layout that no longer exists as not found, lists your mount gear and zone trinket settings, and says whether the game adds spells to your action bars.
* `/ssf swap` switches to your other spec.
* `/ssf primary` or `/ssf 1` switches to your Primary Spec, and `/ssf secondary` or `/ssf 2` to your Secondary Spec.

SpecSwap: Forever also has a minimap button and an entry in the AddOns menu by the minimap. Left-click either one to switch to your other spec, or right-click it to open the options. Hovering over it shows your active spec. Show minimap button and show in AddOns menu at the top of the options hide or show each of them at once.

## License

SpecSwap: Forever is released under the MIT License, see `LICENSE`. The bundled Ace3 libraries are covered by `Libs/Ace3-LICENSE.txt`.
