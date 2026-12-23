# Stigma

A screenshot editor for Linux, built on [Genoma](https://github.com/AkusenArcade/Genoma) and part of the
[Bioma](https://github.com/AkusenArcade/Bioma) ecosystem.

The stigma is the part of a flower that receives the pollen: what lands on
it is what the flower goes on from.

On Arch, from the AUR:

```
paru -S stigma     # or yay
```

Bioma's screenshot notification opens it with **Edit**. Or for this user,
from a clone:

```
./install.sh --here   # ~/.local: stigma and its desktop entry, running from this checkout
stigma <file>
```

Needs `genoma` 0.1.50 (`g.render`) and `wl-clipboard`.

## Use

| | |
|---|---|
| V | select a mark: drag moves it, its handles size it, a colour or a size changes it, Delete removes it; two clicks on a text write it again |
| C | crop: drag the part to keep (Ctrl+Z brings the rest back) |
| A, R, P, H | arrow, rectangle, pen, highlighter |
| T, N | text (Enter ends it), numbered steps |
| B | blur, for looks |
| X | redact: a solid cover, for passwords and anything secret |
| Ctrl+S | save as `…-edited.png` beside the original, which is never touched |
| Ctrl+C | copy the picture |
| Ctrl+Z, Ctrl+Shift+Z | undo, redo |
| Wheel, two fingers, 0 | zoom at the pointer or between the fingers, the whole picture again |

The round button with the flower opens the settings: the window closed by
itself once the picture is copied, or saved. The tool, the colour and the
size last used are there the next time.

Blurred text can sometimes be read back. To hide something, redact it.
