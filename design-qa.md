# Design QA

- Source visual truth: `artifacts/source-dark-council.png`
- Implementation screenshot: `artifacts/game-night-refactor.png`
- Full comparison: `artifacts/design-comparison-final.png`
- Focused comparison: `artifacts/design-comparison-focus.png`
- Source viewport: 853 x 1844
- Implementation viewport: 1080 x 2400, Android API 35 emulator
- State: source is daytime discussion; implementation is a privacy-safe first-night automatic action. The shared game shell, table, timeline, progress, and action hierarchy are compared.

**Findings**

- No actionable P0, P1, or P2 mismatch remains.
- Typography: the final pass uses system serif faces for the phase title, seat numbers, and timeline heading; body and controls retain a readable sans-serif face. Weight, wrapping, and contrast remain legible at the emulator density.
- Spacing and layout: the implementation preserves the dominant circular table, radial 12-seat layout, lower timeline, and sticky action region without clipping. It intentionally uses more breathing room than the concept's populated daytime state.
- Colors and tokens: charcoal background, muted gold outlines, wine-red primary actions, off-white text, green alive state, and dimmed secondary text match the selected direction.
- Image and icon fidelity: there are no missing content images. Decorative chair backs and the custom wolf crest are reduced to Material shield iconography so the production UI remains sharp and consistent at every density.
- Copy and content: the night shell deliberately shows only the generic night status, public seats, and the human player's lawful private history. No other role, current actor, internal role phase, or completion progress appears.

**Patches Made**

- Added serif display typography to phase headings, seat numbers, and section headings after the first emulator comparison.
- Preserved sans-serif body copy for long-form readability.

**Implementation Checklist**

- Verified home, API pool, API editor, game creation, identity confirmation, persisted resume, and night transition on Android API 35.
- Verified background/resume restores the same safe night view and invalidates in-flight automation responses.
- Verified the rendered UI tree contains no other-player role, current actor, or action-progress labels.
- Verified no crash-buffer entries during the tested flow.
- Verified source and implementation together in full-view and focused comparisons.

**Follow-up Polish**

- P3: richer chair/seat ornamentation could be introduced later as density-aware raster assets, but it is not required for usability or identity.

final result: passed
