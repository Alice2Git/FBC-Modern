# CHANGELOG

Versiunea FBC-Modern e în `src/src/compiler/fb.bi` (`FB_VER_MAJOR` / `FB_VER_MINOR` /
`FB_VER_PATCH`) și în `src/version.mk` (`FBVERSION`); compilatorul o arată la `fbc -version`.
Lista completă, în engleză, e în `src/changelog.txt`. Compilatoarele gata făcute din `toolchains/`
arată versiunea cu care au fost reconstruite ultima dată.

## 1.20.3 — 2026-12-24

Reparat
- `-gen gas64`: un store la un offset față de o adresă calculată putea scrie la altă adresă. Peephole-ul
  care unește `lea r10, 0[r11]` cu `mov DWORD PTR 8[r10], x` lipea cele două deplasări ca text, deci
  `8` și `0[r11]` deveneau `80[r11]`. Câmpul rămânea nescris, iar valoarea ajungea peste alte date
  (segfault sau valori greșite). Se vedea mai ales la un constructor inlinat pentru un câmp imbricat,
  de exemplu `FB.Optional( of T )` cu un `T` care are constructor, de aceea `-z no-inline` îl ascundea.
- Test: `src/tests/optimizations/gas64_lea_disp.bas`.
- Compilatoarele din `toolchains/` nu au fost reconstruite, deci nu au încă reparația.

## 1.20.1 — 2026-12-22

Reparat
- `crt/locale.bi` pe Windows: categoriile LC_* aveau valorile din glibc, așa că
  `setlocale(LC_CTYPE, ...)` schimba de fapt LC_ALL, iar LC_NUMERIC era LC_COLLATE. Valorile
  Windows (LC_ALL 0, LC_COLLATE 1, LC_CTYPE 2, LC_MONETARY 3, LC_NUMERIC 4, LC_TIME 5, plus
  LC_MIN / LC_MAX) sunt acum în `crt/win32/locale.bi`. Categoriile care există doar în glibc
  (LC_MESSAGES, LC_PAPER, ...) nu mai sunt definite pe Windows.
- `struct lconv` pe Windows nu mai are cele 6 câmpuri `int_*`, pe care structura din CRT-ul
  Windows nu le are. Pe celelalte ținte nu s-a schimbat nimic.
- Test: `src/tests/crt/locale.bas`.
- Compilatoarele din `toolchains/` nu au fost reconstruite (schimbarea e doar în header-e), deci
  arată încă 1.20.0.

## 1.20.0 — 2026-12-22

Prima versiune numerotată a FBC-Modern (tag pus pe starea de dinainte de 1.20.1): fbc 1.20.0 cu
USTRING, generice, FOR EACH, containere, dată/oră, defer, lambda, inline și SIMD. Detaliile sunt
în `src/changelog.txt`.
