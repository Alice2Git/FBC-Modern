# CHANGELOG

Versiunea FBC-Modern e în `src/src/compiler/fb.bi` (`FB_VER_MAJOR` / `FB_VER_MINOR` /
`FB_VER_PATCH`) și în `src/version.mk` (`FBVERSION`); compilatorul o arată la `fbc -version`.
Lista completă, în engleză, e în `src/changelog.txt`. Compilatoarele gata făcute din `toolchains/`
arată versiunea cu care au fost reconstruite ultima dată.

## 1.20.18 — 2026-12-26

Reparat
- gas64: `cast( Baza, x ).camp`, cu `x` variabilă locală de un tip derivat din `Baza`, nu se asambla („Converting struct
  to datatype not handled 01”).
- `cast( Baza, f( ) ).camp`, cu `f` care întoarce prin valoare un tip derivat: pe gcc citea în tăcere altă memorie, pe
  gas64 nu se asambla, iar pe 32 de biți cu gas cădea compilatorul.
- `for each e in x.elemente( )`, peste un tablou care e câmp al unui obiect: pe gcc dădea cod C greșit, iar pe gas64
  valori greșite sau cădere la rulare. Merge pentru tablouri fixe și dinamice, cu `byref`, prin pointer, în `with`, în
  metode. Obiectul se evaluează o singură dată.
- `for each c in nume( 1 )`, cu `nume( )` tablou de STRING, parcurge acum elementul; înainte lua tot tabloul sau dădea
  error 58.

Teste: `src/tests/structs/cast-base-field.bas`, `src/tests/compound/foreach-field-array.bas`.

## 1.20.17 — 2026-12-26

Adăugat
- Reflection la compilare pentru câmpurile unui TYPE sau UNION, fără date sau cod în plus în program:
  - `static for each f in fieldsof( T )` repetă corpul pentru fiecare câmp; `fieldsof( T, base )` ia întâi câmpurile
    moștenite. `f.Name`, `f.Type`, `f.Index`, `f.Offset`, `f.Size`, `f.IsArray`, `f.IsBitfield`, `f.IsConst` și
    `f.InUnion` sunt cunoscute la compilare.
  - `fieldof( x, f )` e câmpul `f` al obiectului `x`, ca și cum ar fi scris `x.camp`: se citește, se scrie, se indexează,
    merge cu `redim`, `@`, `with`, parametri BYREF.
  - Se văd doar câmpurile la care codul are acces. Unul `private` cu un atribut din program e eroare, ca să nu lipsească
    în tăcere.
- Atributele declarate în program se pot pune și pe un TYPE sau UNION și pe câmpuri, inclusiv la generice.
- `__FB_ATTRIBUTES__` este acum 3. Niciun cuvânt nou nu e rezervat.
- Documentația e în `docs/attributes/reflection.txt`.

Teste: `src/tests/structs/reflection-fields.bas`, `src/tests/errors/reflection-fields-errors.bas`.

## 1.20.16 — 2026-12-26

Reparat
- `str( w )`, cu un WSTRING care are un caracter din afara codepage-ului Windows (de exemplu „ș” pe 1252), întorcea
  un șir de lungime -1, iar programul cădea. Acum caracterul devine `?`, ca la atribuirea `s = w`. Reparația e în
  runtime, deci contează pentru orice program.
- Un literal cu un astfel de caracter, într-un fișier UTF-8 cu BOM:
  - în corpul unui generic, lambda sau `static for each` făcea compilatorul să cadă; acum ajunge în program exact cum
    e scris;
  - la fel cu `-pp`. Rezultatul e acum UTF-8 cu BOM când fișierul principal e Unicode; altfel literalele Unicode apar
    ca `!"\u0219"`.
- `sizeof( !"\u0219" )` număra un caracter în plus pentru fiecare `\u` și `\U`, iar `\U` după un alt escape numeric putea
  da alt caracter.
- Un bloc deschis într-un `if` pe un singur rând (`if x then do`) și neînchis pe rândul acela dădea erori pe rânduri
  fără legătură. Acum eroarea e pe rândul lui și spune ce lipsește.
- Un `]` uitat după un atribut nu mai ascunde declarația de după el: o eroare, nu patru.
- Avertismentul 55, la un apel printr-un pointer la procedură, arată tipul rezultatului, nu un nume intern.

Teste: `src/tests/string/unicode-source.bas`, `src/tests/string/str-unconvertible.bas`,
`src/tests/errors/single-line-if-block.bas`, `src/tests/errors/attribute-missing-bracket.bas`. `src/tests/errors/test.sh`
nu mai lasă calea Windows în `generic-body-lines.txt`.

## 1.20.15 — 2026-12-26

Adăugat
- Reflection la compilare pentru ENUM, fără date sau cod în plus în program:
  - `static for each v in enumof( E )` repetă corpul pentru fiecare valoare; `v.Name` și `v.Value` sunt constante.
  - `static if` / `elseif` / `else` compilează doar ramura aleasă. Merge și în corpul unui generic, unde `#if` nu
    poate vedea tipul `T`.
  - `issame( A, B )`: sunt același tip?
  - Atribute declarate în program, pe un ENUM și pe valorile lui: `type Text attribute` ... `end type`, apoi
    `[Text( "TRACE" )] LOG_TRACE`. Se citesc cu `hasattr( v, Text )` și `attrof( v, Text ).Value`.
- `__FB_ATTRIBUTES__` este acum 2. Niciun cuvânt nou nu e rezervat.
- Documentația e în `docs/attributes/reflection.txt`.

Reparat
- `-pp`, în corpul genericelor și al lambda-urilor: ghilimelele literalelor ieșeau dublate, iar comentariile fără
  apostrof, deci fișierul rezultat afișa alt text sau nu se compila.

Teste: `src/tests/structs/reflection.bas`, `src/tests/errors/reflection-errors.bas`.

## 1.20.14 — 2026-12-25

Adăugat
- Atribute scrise înaintea declarației: `[must_use]` și `[deprecated( "mesaj" )]`. Se pun pe TYPE/UNION,
  câmpuri, ENUM și valorile lui, SUB/FUNCTION (și pe `declare`), inclusiv pe generice.
  - `[must_use] function F( ) as boolean`: avertismentul 55 apare și când se ignoră rezultatul unei funcții
    marcate, oricare i-ar fi tipul. Până acum se putea marca doar un TYPE.
  - `[deprecated( "folosește G" )] sub F( )`: folosirea lui `F` dă avertismentul nou 56, cu mesajul.
    `[deprecated] type NumeVechi as NumeNou` ajută la redenumirea unui tip.
  - Un atribut necunoscut (error 359) sau pus unde nu are voie (error 360) e eroare.
- `__FB_ATTRIBUTES__`, ca un header să poată verifica dacă are voie să folosească atribute.
- `must_use` și `deprecated` nu sunt cuvinte rezervate. `type T must_use` rămâne valabil.
- Documentația e în `docs/attributes/attributes.txt`, planul etapelor următoare în `docs/attributes/design.md`.

Schimbat
- La un apel virtual, avertismentul 55 arată numele metodei (`"P.LOAD"`), nu un nume intern
  (`"{fbfp}FN2FB8OptionalIiEER1PE$1"`).

Teste: `src/tests/warnings/attributes.bas`, `src/tests/errors/attribute-errors.bas`,
`src/tests/errors/attribute-unclosed.bas`, `src/tests/structs/attributes.bas`.

## 1.20.13 — 2026-12-25

Reparat
- `arr()` (tablou fără index) folosit ca valoare e eroare de compilare. `print arr() + 1` făcea
  compilatorul să cadă, iar `dim x as long = arr()` compila fără niciun mesaj. La fel pățeau operatorii
  unari, `abs` / `sqr` și conversiile, `iif`, `select case`, `return`, `if` / `while` / `do`, `with`,
  `on ... goto`, indicii și limitele de tablou, `*parr()`, `new T( arr() )` și atribuirea unui UDT
  (`u = uarr()`, `arr() = 1`).
- La fel `chr( arr() )`, `print zarr()` cu un tablou dintr-un tip care extinde `zstring`,
  `lbound( a, arr() )`, `poke` / `peek` și `cva_arg`.
- Rămân valide: parametrii tablou, `lbound` / `ubound`, `erase`, `redim`, `sizeof` / `typeof`,
  `get` / `put` și un constructor, `operator let` sau `operator +=` care ia un tablou.
- Test: `src/tests/errors/array-value-errors.bas`.
- `fbc64.exe` și `fbc32.exe` din `toolchains/fbc-modern-windows` sunt reconstruite la 1.20.13.
  Compilatorul Linux nu e reconstruit.

## 1.20.12 — 2026-12-25

Reparat
- Compilarea nu mai durează zeci de secunde când sursa are operatori generici globali și multe
  declarații după ei. `#include once "GlKit.bi"` cu `-mt -r`: 33 s înainte, 0,6 s acum; un test
  xSmartPtr cu TryKit: 26 s înainte, 0,4 s acum. La fiecare operație binară, numele de tipuri din
  antetul operatorului erau căutate printre parametrii de tip, iar căutarea nu se oprea la ultimul:
  continua prin toate simbolurile globale declarate după generic (headerele OpenGL și Windows).
- Din aceeași cauză, un tip declarat după generic și folosit în antetul lui trecea drept parametru de
  tip. `F( of T )( byval a as T, byval b as Real, byval c as Real )`, cu `Real` declarat mai jos, dădea
  error 340 la `F( 1, 2, 3.5 )`, iar un `operator +` pe `Box( of T )`, cu `Box` declarat mai jos, nu era
  găsit (error 20).
- Test: `src/tests/generics/infer-later-types.bas`.
- `fbc64.exe` și `fbc32.exe` din `toolchains/fbc-modern-windows` sunt reconstruite la 1.20.12 și au toate
  reparațiile de la 1.20.7 încoace. Compilatorul Linux nu e reconstruit.

## 1.20.11 — 2026-12-25

Reparat
- Un alias de tip merge în corpul unui TYPE sau UNION generic: `type Elem as T`. Înainte era luat drept
  începutul unui TYPE imbricat și dădea error 338, „Unbalanced block in generic body”.
- Instanțierile pornite una din corpul celeilalte merg până la limita documentată, `-maxinstdepth`
  (implicit 64). La 17 compilatorul cădea cu segfault, iar când lanțul trecea prin parametrii metodelor
  se oprea după 8, cu error 27. Stiva de contexte a lexerului crește acum la cerere.
- Un generic instanțiat dintr-un fișier inclus prin 15 niveluri de `#include` nu mai dă error 27.
- Teste: `src/tests/generics/type-alias-in-body.bas`, `src/tests/generics/deep-instantiation.bas`.

## 1.20.9 — 2026-12-25

Reparat
- O declarație își păstrează numele când tipul sau o expresie din ea instanțiază un generic chiar
  acolo. `b2 as Box( of long )` declara un câmp cu numele ultimului câmp din `Box`: error 18 la
  `r.b2`, iar două astfel de câmpuri dădeau error 4. La fel la CONST, la constantele unui ENUM și, dacă
  genericul are membri statici, la DIM.
- Dimensiunile unui array rămân ale lui. O limită care instanțiază un generic cu câmpuri array,
  `c( 0 to sizeof( Box( of long ) ) ) as byte`, oprea compilatorul cu segfault.
- ALIAS-ul unei proceduri, al unui TYPE cu EXTENDS sau al unei variabile EXTERN nu mai e înlocuit cu cel
  al unei metode din corpul genericului; înainte ieșea o eroare de link sau un nume greșit în codul
  obiect, fără niciun mesaj.
- Test: `src/tests/generics/instantiate-in-declaration.bas`.

## 1.20.8 — 2026-12-25

Reparat
- Corpul unui generic vede numele de unde e declarat, nu pe ale apelantului. Instanțiat dintr-o
  procedură, `g as G` lua TYPE-ul local `G` al procedurii în locul celui global, fără niciun mesaj; la
  fel un ENUM sau o constantă locală, numele din namespace-ul apelantului și cele aduse de un `using`
  al lui. Se întâmpla la TYPE și la proceduri generice, în antet și în corp, și la instanțieri
  imbricate. Fără namespace la apelant se vedea doar la un generic declarat într-un namespace.
- Un nume din namespace-ul în care e declarat genericul (sau e scris un lambda) are prioritate față de
  unul global cu același nume, ca în restul codului din namespace.
- Un lambda scris în alt lambda vede și el namespace-ul în care sunt scrise amândouă; înainte
  constantele lui dădeau error 42.
- Atenție: un generic care folosea un nume existent doar la apelant se compila din întâmplare, cu
  tipul primului apelant. Acum e un nume nedeclarat: error 14 sau 42.
- Teste: `src/tests/generics/caller-scope.bas`, `src/tests/errors/generic-caller-scope.bas`.

## 1.20.7 — 2026-12-24

Reparat
- Un lambda poate folosi un TYPE, un ENUM sau un alias de tip declarat în procedura în care e scris, în
  semnătură și în corp: `function( byref x as L ) as long`. Merge și ca argument pentru un generic,
  cu capturi, în alt lambda, într-o metodă sau într-un SCOPE de la nivel de modul. Corpul se
  compilează la nivel de modul, după sfârșitul procedurii, când numele local nu mai exista: error 59
  la parametru, apoi error 14 în corp. Acum corpul vede exact tipurile locale vizibile în locul în
  care e scris lambda-ul, inclusiv constantele unui ENUM fără prefix.
- Un tip declarat în corpul lambda-ului poate avea în continuare numele unuia din procedură; îl
  ascunde în corp.
- Variabilele locale se văd tot numai prin lista de capturi.
- Teste: `src/tests/generics/lambda-local-type.bas`, `src/tests/errors/lambda-local-type-errors.bas`.

## 1.20.5 — 2026-12-24

Reparat
- `-mt` pe Windows: runtime-ul nu mai schimbă `GetLastError`. Datele pe fir se citesc cu
  `TlsGetValue`, care pune codul de eroare pe 0, așa că un șir temporar sau, cu `-exx`, simpla ieșire
  dintr-o procedură între un apel API eșuat și `GetLastError` / `WSAGetLastError` pierdea codul.
  Găsit în NetKit, unde cu `-exx -mt` 15 teste primeau „eroare Windows (cod 0)”.
- Test: `src/tests/threads/last-error.bas`.
- `libfbmt.a` din `toolchains/fbc-modern-windows` (64 și 32 de biți) are reparația. Compilatoarele nu
  au fost reconstruite (schimbarea e doar în runtime), deci arată încă 1.20.4.

## 1.20.4 — 2026-12-24

Reparat
- Un TYPE sau ENUM declarat într-o procedură merge ca argument de tip al unui generic:
  `M( q )`, `M( of L )( q )`, `Box( of L )`, `FB.Array( of L )`. Corpul generic se compilează după ce
  procedura s-a terminat, când tipul local era deja șters: compilatorul cădea (segfault, pe orice
  backend) sau, pe gcc, scria cod C invalid. Acum tipurile locale trăiesc până la sfârșitul
  modulului, iar în codul C se declară la toplevel.
- `Box( of L )` cu L local, scris de două ori în aceeași procedură, e același tip; înainte erau două
  și `y = x` dădea error 181.
- `typeof( N.H( d ) )` și `typeof( M( of short )( 1 ) )`, cu H și M proceduri generice, dau tipul
  rezultatului (înainte error 335, respectiv error 256). La fel `sizeof` și `len`. O procedură generică
  scrisă în locul unui tip, `dim r as M( of short )`, e error 14 la linia ei.
- `F( arr() )` cu un parametru care nu e tablou e error 58. Compilatorul cădea la un parametru BYREF,
  și la procedurile normale, nu doar la cele generice; la unul BYVAL argumentul dispărea fără niciun
  mesaj.
- Teste: `src/tests/generics/local-type-arg.bas`, `src/tests/generics/typeof-generic-proc.bas`,
  `src/tests/errors/array-arg-errors.bas`, `src/tests/errors/generic-proc-as-type.bas`,
  `src/tests/errors/generic-local-type-errors.bas`.
- `fbc64.exe` și `fbc32.exe` din `toolchains/fbc-modern-windows` sunt reconstruite la 1.20.4 și au toate
  reparațiile din 1.20.2, 1.20.3 și 1.20.4. Compilatorul Linux nu e reconstruit.

## 1.20.3 — 2026-12-24

Reparat
- `-gen gas64`: un store la un offset față de o adresă calculată putea scrie la altă adresă. Peephole-ul
  care unește `lea r10, 0[r11]` cu `mov DWORD PTR 8[r10], x` lipea cele două deplasări ca text, deci
  `8` și `0[r11]` deveneau `80[r11]`. Câmpul rămânea nescris, iar valoarea ajungea peste alte date
  (segfault sau valori greșite). Se vedea mai ales la un constructor inlinat pentru un câmp imbricat,
  de exemplu `FB.Optional( of T )` cu un `T` care are constructor, de aceea `-z no-inline` îl ascundea.
- Test: `src/tests/optimizations/gas64_lea_disp.bas`.

## 1.20.2 — 2026-12-24

Reparat
- Un generic și procedurile normale cu același nume se rezolvă împreună, în orice ordine de
  declarare. Până acum conta doar ce era declarat ultimul: un generic declarat după overload-uri le
  ascundea fără niciun mesaj, chiar la potrivire exactă, iar declarat înaintea lor nu mai era încercat
  (error 99). Ordinea, la un apel fără `( of ... )`:
  1. un overload care ia argumentele fără conversie (o conversie de care ar avea nevoie și genericul
     nu contează);
  2. genericul, dacă tipurile se pot deduce și argumentele i se potrivesc;
  3. overload-urile cu conversie.

  Cu `( of ... )` scris, apelul merge mereu la generic.
- O procedură cu parametru vararg sau `as any` nu poate fi supraîncărcată, deci nici nu poate avea
  același nume cu un generic: error 4 la declarare, în ambele ordini.
- Atenție: `INTEGER` și `LONGINT` sunt tipuri diferite, iar un literal ca `3` e `INTEGER`. Cu un
  overload doar pe `LONGINT`, `J( 3 )` merge la generic; pentru întregi declară și un overload pe
  `INTEGER`.
- Teste: `src/tests/generics/overload-same-name.bas`, `src/tests/errors/generic-overload-errors.bas`.
  Detalii în `docs/generics/generics.txt`.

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
