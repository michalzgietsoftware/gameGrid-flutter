# S119 Top bar brand without a hover or press effect

**Status:** Draft | **Release:** v0.7.2 UI polish | **ID:** S119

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
