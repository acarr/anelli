---
category: feature
section: Auto-Switch
releasenote: "Auto-switch moves to another account before the active one runs out"
---
When Auto-Switch is on, Anelli runs claude-swap's own auto-switch engine
and restarts it if it stops. The switch point and the choice of account are
saved to claude-swap. Notifications say when the active account is near its
limit (once per limit window), when auto-switch changes accounts, and,
if you turn it on, when a nearly used-up limit resets.
While auto-switch is off, its other settings are greyed out.
