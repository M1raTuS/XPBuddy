# XPBuddy

WoW Forever addon for two friends who level together. Over Battle.net it compares your XP with your
buddy's and shouts when he levelled without you, or when his addon is switched off.

## Install

Copy this folder to `World of Warcraft\_forever_\Interface\AddOns\XPBuddy` (without `tests`).
Both players need the addon and must be Battle.net friends. Then `/xb set Name#1234` with the
buddy's BattleTag.

## How it works

- In a shared group the addons exchange level + XP (`BNSendGameData`).
- The first message of a session is compared with the snapshot saved at the end of the last shared
  session; growth in between means he levelled alone.
- No answer for 10 s while he is in your group: the addon is off. Alert, and his level (known to
  Battle.net without any addon) is checked against the snapshot.

Commands: `/xb`, `/xb set`, `/xb sync`, `/xb status`, `/xb config`, `/xb minimap`, `/xb reset`.

## Tests

```
luajit tests/test_logic.lua
luajit tests/test_sync.lua
```
