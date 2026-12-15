# S119 Top bar brand without a hover or press effect

**Status:** Done | **Release:** v0.7.2 UI polish | **ID:** S119

**Depends on:** `2026-12-10_0900-brand-name-and-top-bar-without-section.md`

## TLDR

The brand in the top bar (logo and `GameGrid-volley`) is an `InkWell`. Hovering it with the mouse draws a hover and focus overlay over the logo and the text, and a click draws a splash; the owner finds this spoils the bar. The brand stays a link to the home page, but the mouse hover overlay, the press highlight and the splash are removed. Owner request 2026-12-14.

## Goal

A calm top bar: the brand looks the same whether the pointer is over it or not.

## Non-goals

- No change of the target of the link (`Routes.landing`), of the 48 dp tap target (S51) or of the layout.
- Keyboard focus stays visible (accessibility): the focus ring for keyboard navigation is kept.
- The user menu and the other top bar actions keep their effects.

## Legacy behaviour reference

- SCR-TOPBAR (S17), changed by S113. NEW scope: owner request.

## Behaviour

- `_Brand` in `lib/components/app_top_bar.dart`: the `InkWell` gets no hover colour, no highlight colour, no splash colour and no splash factory (`NoSplash.splashFactory`, transparent hover, highlight and splash), and `mouseCursor: SystemMouseCursors.click` so the pointer still says "link".
- Keyboard focus: the focus indicator for keyboard users stays (a visible outline via `focusColor` or a `Focus`-driven decoration shown only for keyboard traversal), so the link remains operable by keyboard.
- Behaviour on tap is unchanged: `context.go(Routes.landing)`.

## Files to create / change

| Path | Action | Purpose |
|---|---|---|
| `lib/components/app_top_bar.dart` | change | brand `InkWell` without hover, highlight and splash |
| `test/components/app_top_bar_test.dart` | change | no hover or splash effect, tap still navigates, keyboard focus still shows |

## Service API and Controller API

None.

## l10n keys

None.

## Acceptance criteria

- [ ] Hovering the brand with a mouse draws no overlay; pressing it draws no splash (widget test with a mouse pointer: the `InkWell` has transparent hover, highlight and splash colours and `NoSplash`).
- [ ] The click still navigates to the landing route; the tap target is at least 48 dp tall.
- [ ] A keyboard user still sees which element has focus (test: focus the brand with `Tab` and assert the focus colour is not transparent).
- [ ] No other top bar widget changed.

## Tests to write

- `test/components/app_top_bar_test.dart` (extended)

## Open questions

1. Default decided: keep a keyboard-only focus ring. If the owner wants no ring at all, it is a one-line change and an accessibility trade-off (WCAG 2.4.7).

## Done when

The standard checklist; the owner moves the mouse over the brand on the deployed site and sees no effect.

## Backtrack

- Files table: the tests went to a new file `test/components/app_top_bar_hover_test.dart` instead of `app_top_bar_test.dart`, which is at the 500-line soft limit. `test/CLAUDE.md` lists it.
- Keyboard focus (review fix, verifier findings 1 to 3): `theme.focusColor` (black or white at 12 % alpha, about 1.2:1 against the bar) was too weak. The focus state now returns a tint of `colorScheme.primary` at alpha 0.24 (focus checked first, so a focused link under the pointer keeps it), and a 2 dp `colorScheme.primary` ring, a foreground `DecoratedBox` that takes no layout space. The ring is drawn only while the link has focus and `FocusManager.instance.highlightMode` is `traditional` (`_BrandState` listens to the highlight mode and to the InkWell's `onFocusChange`). Measured WCAG ratios against the app bar surface: ring 6.01:1 light (`#0B5FC9` on `#FFFFFF`), 6.96:1 dark (`#5AA9FF` on `#181C23`); both at least 3:1 (test/components/app_top_bar_hover_test.dart). A mouse click leaves no ring: a pointer press does not take keyboard focus from the InkWell. A link focused with Tab and then clicked keeps its ring until focus leaves, as every Flutter focus ring does in automatic mode.
