# SpecSwap: Forever

SpecSwap: Forever is a World of Warcraft: Forever addon that changes your gear and UI when you switch between your Primary and Secondary Spec.

For each spec you can choose:

* an equipment set to equip
* an Edit Mode layout to activate
* whether the Cooldown Manager is shown or hidden
* whether the Personal Resource Display is shown or hidden

Each of these is set to Don't change until you pick a value.

## Installation

Install SpecSwap: Forever with the CurseForge app, or download the zip from CurseForge and extract it to `World of Warcraft\_forever_\Interface\AddOns\`.

## Usage

Open Options > AddOns > SpecSwap: Forever and pick what each spec should change. The settings are also found by the search box in Options. They are saved per profile, and the Profiles page under SpecSwap: Forever shares them between characters.

* `/ssf` opens the options.
* `/ssf apply` applies the active spec's settings again, including the equipment set.
* `/ssf status` prints what each spec swaps and which spec is active, and marks an equipment set or layout that no longer exists as not found.

## When changes are applied

* Gear is equipped only on a spec change or `/ssf apply`, never at login.
* If items of an equipment set are not in your bags, for example in the bank, the chat says how many are missing.
* If you are casting, the set is equipped when the cast ends.
* If the game cannot equip the set, the chat says so.
* A spec change during combat is applied when combat ends.
* A layout change that arrives while Edit Mode is open is applied when Edit Mode closes.
* Renaming an equipment set or an Edit Mode layout keeps it assigned to its spec.

## License

SpecSwap: Forever is released under the MIT License, see `LICENSE`. The bundled Ace3 libraries are covered by `Libs/Ace3-LICENSE.txt`.
