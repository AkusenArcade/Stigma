# Stigma

A screenshot editor for Linux, built on [Genoma](https://github.com/AkusenArcade/Genoma) and part of the
[Bioma](https://github.com/AkusenArcade/Bioma) ecosystem.

The stigma is the part of a flower that receives the pollen: what lands on
it is what the flower goes on from.

Bioma's screenshot notification opens it with **Edit**. By hand:

```
./install.sh --here   # ~/.local: stigma and its desktop entry, running from this checkout
stigma <file>
```

Needs a `genoma` with `g.render` (after 0.1.49).

## Use

| | |
|---|---|
| V | select a mark: drag moves it, a colour or a size changes it, Delete removes it |
| C | crop: drag the part to keep (Ctrl+Z brings the rest back) |
| A, R, P, H | arrow, rectangle, pen, highlighter |
| T, N | text (Enter ends it), numbered steps |
| B | blur, for looks |
| X | redact: a solid cover, for passwords and anything secret |
| Ctrl+S | save as `…-edited.png` beside the original, which is never touched |
| Ctrl+C | copy the picture |
| Ctrl+Z, Ctrl+Shift+Z | undo, redo |
| Wheel, 0 | zoom at the pointer, the whole picture again |

Blurred text can sometimes be read back. To hide something, redact it.
