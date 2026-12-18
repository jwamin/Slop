# Retrofuturism design rules

Used by the `designer` and `ux-expert` agents. Precedence: the project's `AGENTS.md` "Design" section, then the kit's design language, `skills/ui/design-language.md` (it refines this house style), then this file.

## Rule
Every app has **one design system** (tokens plus a short `DESIGN.md`) and **a suitable icon**. UI code uses tokens, never one-off values.

## Style
- **Colour:** bright, flat colour blocks (think 1960s-80s space-age: sunny yellow, tomato red, electric blue, mint, hot orange, deep navy/cream as neutrals). Large areas of a single colour; no gradients by default, no thin pastel UI.
- **Type:** very large, bold, geometric or rounded sans, with a small, strict scale (for example 5 sizes). Headings dominate. Body text never below the platform's comfortable reading size.
- **Proportion:** one spacing unit (for example 8) and its multiples; one or two corner radii used everywhere; blocks align to the same grid. Same thing, same size.
- **Shape:** chunky rounded rectangles, circles, stripes, simple pill buttons, thick outlines and hard offset shadows rather than soft blur.
- **Mood:** fun. Playful copy, a little motion (short, easing, optional), delightful empty states. Fun never beats clarity.

## Design system minimum
- Colour tokens with named roles (background, surface, primary, accent, text, on-primary...), light and dark where the platform needs it.
- Type scale, spacing scale, radii, outline width, shadow, motion durations.
- Reusable components for buttons, cards/blocks, inputs, headers.
- A `DESIGN.md` listing the tokens and when to use each.

## Icon
One bold shape or letterform on a colour block, from the palette. Readable at the smallest size, distinct from other apps, no fine detail or text. Keep the source (vector or master) with all exported sizes.

## Checklist (designer self-critique and UX audit)
- [ ] Only tokens used; no hard-coded colours, sizes or spacing.
- [ ] Palette is bright flat blocks; type is large with a clear hierarchy.
- [ ] Spacing and radii follow the scale; things that are alike match.
- [ ] Text contrast meets WCAG AA (4.5:1 body, 3:1 large text and UI); colour is never the only signal.
- [ ] Targets are at least 44pt / 44px; works at large text sizes; motion respects reduced-motion.
- [ ] Icon exists, is on-palette, and reads at the smallest size.
- [ ] Empty, loading and error states are designed, not default.
- [ ] Matches the kit's design language (`skills/ui/design-language.md`: palette, type, shapes, Don'ts) when it has content; departures are reported, not silent.
