# Fonts

| File | Font | Source | Licence |
|---|---|---|---|
| `rnddnd_font_alegreyasans_extrabold_v1.ttf` | Alegreya Sans ExtraBold 2.004, The Alegreya Sans Project Authors | github.com/huertatipografica/Alegreya-Sans, via Google Fonts | SIL Open Font License 1.1 (`AlegreyaSans_OFL.txt`) |
| `rnddnd_font_alegreyasans_medium_v1.ttf` | Alegreya Sans Medium 2.004 | same | SIL Open Font License 1.1 (`AlegreyaSans_OFL.txt`) |
| `rnddnd_font_alegreyasans_mediumitalic_v1.ttf` | Alegreya Sans Medium Italic 2.004 | same | SIL Open Font License 1.1 (`AlegreyaSans_OFL.txt`) |
| `rnddnd_font_grenzegotisch_bold_v1.ttf` | Grenze Gotisch Bold 1.002, The Grenze Gotisch Project Authors | github.com/Omnibus-Type/Grenze-Gotisch, via Google Fonts | SIL Open Font License 1.1 (`GrenzeGotisch_OFL.txt`) |

Alegreya Sans: everything you read and every button. Grenze Gotisch: a hero's name on their own sheet, nothing else. Shown to Duff
on his own screenshot before they went in (Jan 1 2027, "Mix 2 and 3", then a yes to building it).
Numbers stand as tall as capitals: both fonts hang them by default ("d20" read as "d2o"), so their `.import` files turn on the
font's own `lnum` feature (1819178349). `test_ui_numbers_stand_up` checks it. The files hold Western European letters; anything else in a player's name
comes from the phone's own font.
The logo's letters are still Cinzel: that file moved to `tools/town/src/fonts/`, beside `logo.py`, and no longer ships.
