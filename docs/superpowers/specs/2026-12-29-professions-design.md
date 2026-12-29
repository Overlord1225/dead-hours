# Profession buffs and debuffs: design

Approved by the owner in chat on 2026-12-29.

Each profession keeps its starting items and, except the unemployed, its starting skill level. The unemployed gets no starting level and is the challenge character.

| Profession (id) | Buff | Debuff |
|---|---|---|
| Unemployed (`unemployed`) | All skills gain XP 30% faster | Stamina drains 15% faster |
| Security guard (`security_guard`) | Melee hits do 10% more damage | Rest drains 20% faster |
| Athlete (`athlete`) | Stamina drains 25% slower | Food drains 20% faster |
| Burglar (`burglar`) | Zombies notice them from 20% less far | Carries 15% less weight |
| Park ranger (`park_ranger`) | Food and water drain 15% slower | Their walls and barricades are 15% weaker |
| Carpenter (`carpenter`) | Building and crafting cost 25% fewer materials | Runs 10% slower |

- The modifiers last for the character's life, including after respawn.
- They apply on top of skill effects.
- The character screen and the skills screen show each profession's buff and debuff.

## Left to the builder

- How a 25% saving rounds on small recipes (a recipe never costs zero of a material it needs).
- Keeping the host in charge wherever it already decides the value.
- Old saves and settings load unchanged; existing characters get their profession's modifiers.
