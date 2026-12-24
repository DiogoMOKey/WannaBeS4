# Gameplay tuning

## Tuning basis

All values live in `scripts/db.gd` and at the top of `scripts/fighter.gd`.

**Scale.** Lengths are written in reference units. One unit = 0.00593 m.

**Damage.** Weapon power x attack factor x 2. Sword hits have a wide shape and a thin centre line; landing both adds up.

| Area | In the game |
|---|---|
| Movement | Run 6.5 m/s (strafe 95%, back 90%), sprint x1.5 for 10 SP/s, jump 2.9 m, wall kick after a 0.2 s plant, slower for 0.3 s after landing unless you jump again |
| Dodge | 20 SP, 3.3 m, cancellable after 0.225 s; 90 SP to break a stun |
| Body volumes | Head, torso, arms and legs follow the animated skeleton; hands and feet are not hit |
| Abilities | Costs, drain, range and duration as listed in each tooltip |
| Turret | 110 HP, 23.7 m range, 120 degree arc, 2.5 s start-up, 11 damage every 0.3 s |

## Interpreted values

- Charge time: 3 s (Coil Rifle), 2 s (Shell Launcher), damage rising evenly. The launcher hits instantly.
- Which way round the sizes of the melee shapes go, and the order of push values (time, speed, slowdown).
- Follow-up attacks may start 0.15 s after the last hit of a combo step. Listed waits apply when you do not chain.
- Jet Wings: fast rise for the first 0.5 s, then the slower climb. Barrier and Steel Skin: drain starts after the listed delay.
- Body volume sizes are half-extents. Body volumes became capsules. Reserve ammunition does not include the loaded magazine.

## Estimates

- Headshots x2.5 (Coil Rifle x2) and shots from behind x1.5.
- Ground acceleration, air control, sideways wall-kick speed, SP regeneration, movement capsule, camera.
- Reload times, distance falloff curves, half self-damage from blasts, turret lifetime of 25 s and one turret at a time.
- Rotary Gun cannot sprint or dodge. Wall impact +16.
- If all three carried weapons are guns and all run dry, the current one is restocked so nobody is stuck.
- A 0.45 s get-up grace after knockdown, to stop endless juggling.
