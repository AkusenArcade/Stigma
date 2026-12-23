# Stigma — plan

Decided with Akusen on 2026-12-23. The suite's screenshot editor
(`dev.akusen.stigma`), written in Luau on Genoma.

## Decisions

1. **Opened** by an *Edit* action in Bioma's screenshot notification, beside
   *Open folder*; also `stigma FILE` and "Open with". Each file its own
   window. Nothing opens by itself after a shot.
2. **Tools**: select, crop, arrow, rectangle, pen, highlighter, text,
   numbered steps, blur, redact. Every mark stays an object: moved,
   recoloured, removed; undo and redo.
3. **Saving**: Ctrl+S writes `NAME-edited.png` beside the original, never
   over it. Ctrl+C copies. The window stays open after either; closed with
   work not saved, it asks for a second press.
4. **Hiding**: two tools. Blur is for looks and can sometimes be undone by
   who wants to; redact is a solid cover: the file holds no trace of what
   was under it.
5. **Colours**: red, yellow, green, white and black, fixed, so a mark reads
   on any picture; and the theme's primary.
6. **Glyph**: a flower with its pistil, on a violet tile.

## Phases

0. **Genoma**: `g.render`, nodes drawn into a PNG at the picture's full
   size. *Built 2026-12-23* (Genoma 9942c03).
1. **The editor**: every tool, saving, copying. *Built 2026-12-23.* Tried
   with a synthetic pointer and keyboard in a headless Stroma.
2. **Bioma**: the notification's Edit action. *Built 2026-12-23.*
3. **Comfort**: handles on arrows and frames, a text written again (two
   clicks), the settings cell (close once copied, close once saved; both
   off), the tool, colour and size kept; a copy that outlives the window
   (wl-copy). *Built 2026-12-23*, tried as phase 1.
4. **Packaging**: `packaging/aur/PKGBUILD` ready; it waits for Akusen's try
   and a Genoma release with `g.render` (0.1.50).
