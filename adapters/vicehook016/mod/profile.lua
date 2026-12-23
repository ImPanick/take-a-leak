-- Original configuration template. No game identifiers or media are supplied.
-- See docs/LUA_GAMEPLAY.md before configuring a legitimate offline target.
return {
  enabled = false,
  reviewedClothedAnimation = false,
  idleTaskHandoff = false, -- vh.anim.play clears tasks; requires a proven idle-only handoff.
  settings = { witnessHostilityProbability=0.30, victimHostilityProbability=0.60,
    maxHostileReactions=1, reactionSeed=1337 },
  npcAgencyReviewed = false, hostilityReviewed = false, fleeReviewed = false,
  input = { key="P", cancel="0x1B", controller={modifier="lb",button="rs"} },
  animation = {}, -- start/loop/ending = {dict=<documented name>, clip=<reviewed clothed clip>}
  stream = { kind="projected_arc" }, -- original overlay drawing, not a native particle asset
  sound = {}, -- optional owned/licensed mod-local files: start/loop/ending
  providers = {}, -- world, sameActor, project, visible; optional NPC/contact/native-audio hooks
}
