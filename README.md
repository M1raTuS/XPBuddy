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

## Version and tamper checks

Every message carries the addon version and a fingerprint of its logic. The receiver shouts when

- the versions differ, or the buddy runs the first release or protocol 1 (old);
- the version is the same but the fingerprint is not: the logic was edited;
- the numbers contradict what the game itself knows: level of that player in the group, the XP a
  level needs (learnt from your own character), XP above the level cap, or progress going backwards.

Numbers that fail these checks never replace the saved snapshot.

This is tamper-*evident*, not tamper-proof: someone who reads the Lua can fake the fingerprint.
