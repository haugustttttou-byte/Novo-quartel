# Project memory

## Product intent & audience

- Personal productivity/finance app in Portuguese (pt-BR UI), Next.js framework.
- Organized into named "Setores" (sectors): Setor 01 "O Moedor" (focus grinder with timer), Setor 02 "Missões" (mission cards with zones, micropassos), Setor 03 "O Cofre" (finance: contas, metas, registros), Setor 05 "Sorteio" (random mission picker). A "Vitrine" exists as a separate concept (goal showcase linked to metas).
- Core currency: PA (pontos/rewards). Rewards are configurable per mission/session rather than fixed.
- Single-user personal tool; data persists in Supabase.

## Brand personality & voice

- Dark-themed, gamified tone; sections have playful Brazilian-Portuguese names (Moedor, Cofre, Vitrine).
- UI copy and user-facing messages are in Portuguese.

## Visual design & UX direction

- Dark theme, existing colors/navigation preserved as baseline.
- Pattern for editing: pencil (lápis) button on cards opens an inline edit form (used in Missões and Cofre cards).
- Missions display badge "+X PA" when they carry a custom reward.
- Cofre totals (Saldo Total, Em Metas, Livre, total "A Pagar") recompute live after edits.

## Decisions, constraints & rationale

- Editable duration (min) and reward (PA) fields throughout, with quick buttons acting as shortcuts that prefill the fields (not override custom values).
- Completing the Moeder session (timer or "Concluir Agora") credits exactly the configured PA and logs it in history.
- Mission edit form preserves already-completed micropassos; new-mission form also includes duration/PA fields.
- Cofre: editing contas (nome, valor, vencimento), metas (nome, valor alvo — metas linked to Vitrine note cost must be edited there), and registros (valor/descrição) recalculates balances immediately.
- Sorteio: drawn mission card has configurable "Recompensa ao concluir (PA)" alongside duration selector; label shows the configured value instead of fixed "+1 XP"; starting it pushes duration/PA into the timer/reward.
- All new fields default gracefully for pre-existing data; no data duplication or migration issues.
- Supabase is the persistence layer; state changes sync there as before.
- After syntax/build errors, verification step: run syntax check and project build until it compiles cleanly before reporting done.

## Open questions & assumptions

- "Setor 04" naming not yet observed — sector numbering may have a gap or an unmentioned sector exists.
- Relationship between Vitrine costs and linked metas: assumed one-way (edit cost in Vitrine only); exact sync behavior unverified.
- PA has no confirmed redemption economy beyond the Vitrine/metadisplay.