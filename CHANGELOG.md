# Changelog

All notable changes to SpecSwap: Forever are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- An About page under SpecSwap: Forever in the options shows how to get started and what each spec changes, and marks an equipment set or layout that no longer exists.

## [1.6.0] - 2026-12-14

### Added

- A Mount section in the options wears Carrot on a Stick, and optionally gloves with Riding Skill and boots with Mithril Spurs, from your bags while you are mounted, and puts your own items back when you dismount. `/ssf status` lists the mount settings.

## [1.5.0] - 2026-12-13

### Added

- A Don't add spells to action bars option keeps the game from rearranging your action bars when you change spec, so your bars and macros stay as you set them up. New spells you learn are not added to your bars either.

## [1.4.0] - 2026-12-13

### Added

- Slash commands to switch spec: `/ssf swap`, `/ssf primary` (`/ssf 1`), `/ssf secondary` (`/ssf 2`).
- A minimap button and an AddOns menu entry to switch spec, each with an option to hide it.

## [1.3.1] - 2026-12-13

### Fixed

- Switching spec equips the spec's equipment set again. Since 1.2.1 the set was refused because the spec switch is itself a cast; it is now equipped when a cast ends.

## [1.3.0] - 2026-12-12

### Added

- An Apply Now button on the options page applies the active spec's settings, like `/ssf apply`.

### Changed

- The options page is rebuilt with the game's own controls: settings are grouped by spec, the Options search box finds them, and the Defaults button resets them.
- Each setting now has a Don't change choice instead of an on/off checkbox per feature, so a feature can apply to one spec only. Your settings are carried over, and a feature that was turned off becomes Don't change for both specs.

## [1.2.1] - 2026-12-12

### Added

- The chat says when a spec's equipment set cannot be equipped or is only partly equipped, for example while you are casting.

## [1.2.0] - 2026-12-12

### Added

- `/ssf status` marks an equipment set or Edit Mode layout that no longer exists as not found. ([#2](https://github.com/sergeyklay/SpecSwap/pull/2))

### Changed

- A spec change made while Edit Mode is open now switches the layout when Edit Mode closes. ([#2](https://github.com/sergeyklay/SpecSwap/pull/2))

### Fixed

- Renaming an Edit Mode layout no longer unassigns it from its spec. ([#2](https://github.com/sergeyklay/SpecSwap/pull/2))
- Renaming an equipment set no longer unassigns it from its spec. ([#2](https://github.com/sergeyklay/SpecSwap/pull/2))

## [1.1.0] - 2026-12-11

### Added

- Equipping a spec's equipment set warns in chat how many of its items are not in your bags. ([#1](https://github.com/sergeyklay/SpecSwap/pull/1))
- The addon has a new icon and belongs to the Equipment addon category.

### Changed

- `/ssf status` lists what each spec swaps and which spec is active. ([#1](https://github.com/sergeyklay/SpecSwap/pull/1))
- The addon folder is now `SpecSwapForever` and the slash command is `/ssf`. Settings from 1.0.0 are not carried over, so set them up again and delete the old `SpecSwap` folder if you installed it by hand. ([#1](https://github.com/sergeyklay/SpecSwap/pull/1))

## [1.0.0] - 2026-12-11

### Added

- Switching between Primary and Secondary Spec swaps the equipment set, the Edit Mode layout, and whether the Cooldown Manager and Personal Resource Display are shown, each chosen per spec.

[Unreleased]: https://github.com/sergeyklay/SpecSwap/compare/1.6.0...HEAD
[1.6.0]: https://github.com/sergeyklay/SpecSwap/compare/1.5.0...1.6.0
[1.5.0]: https://github.com/sergeyklay/SpecSwap/compare/1.4.0...1.5.0
[1.4.0]: https://github.com/sergeyklay/SpecSwap/compare/1.3.1...1.4.0
[1.3.1]: https://github.com/sergeyklay/SpecSwap/compare/1.3.0...1.3.1
[1.3.0]: https://github.com/sergeyklay/SpecSwap/compare/1.2.1...1.3.0
[1.2.1]: https://github.com/sergeyklay/SpecSwap/compare/1.2.0...1.2.1
[1.2.0]: https://github.com/sergeyklay/SpecSwap/compare/1.1.0...1.2.0
[1.1.0]: https://github.com/sergeyklay/SpecSwap/compare/1.0.0...1.1.0
[1.0.0]: https://github.com/sergeyklay/SpecSwap/releases/tag/1.0.0
