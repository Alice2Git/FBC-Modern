# FBC-Modern: bug-uri cunoscute (noiembrie 2026)

Lista bug-urilor găsite în compilatorul FBC-Modern (ramura `lambda-fixes`) în timpul lucrului la
NetKit și UserKit. Fiecare bug **nereparat** de mai jos a fost reprodus cu programul minimal din
dreptul lui, pe linux-x86_64, cu toolchain-ul `toolchains/fbc-modern-linux` de la commit-ul
`61f51d8` (după PR #1 și #2). Lista se actualizează pe măsură ce bug-urile se repară.

| # | Bug | Gravitate | Stare |
|---|---|---|---|
| 1 | `for each` peste un container întors de o funcție: memorie eliberată | **mare** (crash / date greșite) | **reparat** în sursă și în compilatoarele Windows; `fbc` Linux nereconstruit încă |
| 2 | `FB.Array` instanțiat într-un namespace cu nume de o literă (`K`, `I`...) | medie | **reparat** în sursă și în compilatoarele Windows; `fbc` Linux nereconstruit încă |
| 3 | `extern ... alias` într-un namespace e tot decorat cu namespace-ul | medie | **reparat** în sursă și în compilatoarele Windows; `fbc` Linux nereconstruit încă |
| 4 | gas64: obiectele n-au secțiunea `.note.GNU-stack` (avertisment `ld`) | mică | **reparat** în sursă; de verificat la legare pe Linux |
| 5 | `-gen gcc -O 2 -exx`: avertismente false `-Wmaybe-uninitialized` | mică | nereparat; ocolit |
| 6 | `end iif( ... )` dă „Illegal END” | foarte mică | **reparat** în sursă și în compilatoarele Windows; `fbc` Linux nereconstruit încă |
| 7 | test instabil `chrono/clocks.bas:227` | test, nu compilator | nereparat |
| 8 | gas64 Linux: structuri întoarse în registre stocate greșit | **mare** | **reparat** (PR #2) |
| 9 | `-mt`: lacătul global de șiruri serializează toate firele | **mare** (performanță) | **reparat** în sursă și în `libfbmt.a` Windows; Linux nereconstruit încă |
| 11 | gas64: `ulongint` citit printr-o referință **const** comparat cu semn | **mare** (date greșite, fără avertisment) | **reparat** în sursă și în compilatoarele Windows |
| 12 | gas64 `-exx`: crash într-o metodă cu tablouri membre după un lanț `andalso`/`orelse` | mare (crash) | **reparat** în sursă și în compilatoarele Windows |
| 13 | fbc crapă după eroarea 276 (cast non-const pe un UDT const dat unui parametru `string`) | mică (doar pe cod greșit) | **reparat** în sursă și în compilatoarele Windows |
| 14 | gas64: registre rămase ocupate după o procedură se amestecă în procedurile următoare | **mare** (crash / date greșite) | **reparat** în sursă și în compilatoarele Windows |
| 15 | `-mt` pe Windows: runtime-ul punea `GetLastError` pe 0 | medie (cod de eroare pierdut) | **reparat** în sursă și în `libfbmt.a` Windows |
| 16 | `cast( Baza, x ).camp`: nu se asambla pe gas64; cu `x` rezultatul unei funcții, gcc citea altă memorie | **mare** (date greșite, fără avertisment) | **reparat** în sursă și în compilatoarele Windows (1.20.18) |
| 17 | `for each e in x.elemente( )`, peste un câmp tablou: cod C greșit pe gcc, valori greșite sau crash pe gas64 | **mare** (date greșite, fără avertisment) | **reparat** în sursă și în compilatoarele Windows (1.20.18) |
| 10 | `boolean` **const**: `-gen gcc` dă NOT pe biți (`not true` = `true`) și `true` → 1; gas/gas64 stochează `true` ca 255 | **mare** (date greșite, fără avertisment) | **reparat** în sursă și în compilatoarele Windows; `fbc` Linux nereconstruit încă |

Nu sunt bug-uri, dar merită știute: `ThreadDetach` cere `#include "fbthread.bi"`; `command()` e gol
într-un constructor de modul; un parametru nu poate avea același nume ca o metodă sau ca o procedură
declarată înainte („Duplicated definition”); `for each` nu merge peste o listă literală `{...}`.

---

## 1. `for each` peste un container întors de o funcție — memorie eliberată

**Reparat** (noiembrie 2026): temporarele din expresia colecției trăiesc acum până la sfârșitul
buclei, ca la `WITH` (`parser-compound-for.bas`, `hExtendTempLifeTime`). Test de regresie:
`src/tests/generics/foreach-temporary.bas`. Compilatoarele Windows sunt reconstruite; `fbc` de Linux
din `toolchains/fbc-modern-linux` încă nu, deci pe Linux ocolirea de mai jos rămâne necesară până
la reconstruire. Descrierea de mai jos e păstrată ca istoric.

**Ce se întâmpla.** În `for each x in F( )`, unde `F` întoarce un container prin valoare (de exemplu
`FB.Array( of string )`), obiectul temporar întors de `F` e distrus **înainte** de buclă. Iteratorul
lucrează apoi pe memorie eliberată: crash (segmentation fault) sau date greșite.

```basic
#include once "fb/array.bi"
function Items( ) as FB.Array( of string )
	dim a as FB.Array( of string )
	for i as long = 1 to 3 : a.Push( "item" & i & string( 40, "x" ) ) : next
	return a
end function
for each it in Items( )
	print left( it, 5 )
next
print "done"
```

- `fbc b1.bas` → **Segmentation fault**, nu se afișează nimic.
- `fbc -exx b1.bas` → `runtime error 6 (out of bounds array access) at line 85 of fb/array.bi::VALUE(), 'ITEMS' accessed with invalid index = 1, must be between 0 and 0`.

**Ocolire.** Containerul se pune întâi într-o variabilă: `dim as FB.Array( of string ) v = Items( ) : for each it in v`.
În NetKit / UserKit iteratorii listelor lucrează pe o copie, așa că `for each a in DnsResolve(...).Send()` merge.

**Unde trebuie reparat.** Lowering-ul lui `for each` (desugaring-ul cu `GetIterator`) trebuie să
păstreze temporarul în viață până la sfârșitul buclei (să-l lege de o variabilă ascunsă a scope-ului
buclei), cum face C++ cu range-for. Grav pentru că pare cod corect și merge uneori.

## 2. `FB.Array` instanțiat într-un namespace cu nume de o literă

**Reparat** (noiembrie 2026). Cauza nu era instanțierea, ci o regulă a limbajului: odată declarat
`namespace K`, nicio variabilă locală nu se putea numi `k` (nici în cod obișnuit). Acum o variabilă
locală, un parametru sau o variabilă dintr-un bloc `SCOPE` poate avea numele unui namespace și îl
ascunde cât e în scope, ca în C++; `K.membru` rămâne accesibil când variabila locală nu e UDT. O
variabilă la nivel de modul cu numele namespace-ului rămâne „Duplicated definition”. Teste:
`src/tests/namespace/local-hides-namespace.bas` și `local-hides-namespace-modlevel.bas`. `fbc` de
Linux nu e încă reconstruit. Descrierea de mai jos e păstrată ca istoric.

**Ce se întâmpla.** Corpurile generice din `fb/array.bi` folosesc variabile locale `k`, `i`... La
instanțiere, un namespace al apelantului cu același nume (FreeBASIC nu ține cont de litere mari / mici)
le ascunde, iar instanțierea pică.

```basic
#include once "fb/array.bi"
namespace K
	type Item : as long v : end type
	dim shared as FB.Array( of Item ) items
end namespace
print "ok"
```

```
fb/array.bi(180) error 120: Expected period ('.'), found 'as' in 'for k as long = this.num to i+1 step -1'
  in instantiation of 'Array( of K.ITEM )'
```

Cu `namespace Q` merge. **Ocolire:** alt nume pentru namespace. **Unde trebuie reparat:** căutarea
numelor la replay-ul unui corp generic nu trebuie să vadă namespace-urile locului de instanțiere
înaintea variabilelor locale ale corpului (înrudit cu reparația din changelog pentru variabilele
numite ca un parametru de tip, `t` / `e`).

## 3. (reparat) `extern ... alias` într-un namespace e tot decorat

**Reparat** (decembrie 2026): o variabilă globală declarată în `extern "C"` / `"Windows"` ... `end extern`
primește acum `FB_SYMBSTATS_EXCLPARENT`, ca procedurile (`symbAddVar`), deci numele de legare e cel simplu
sau alias-ul. Test: `tests/namespace/extern-c-var-alias.bas`. Fbc 1.20 original avea aceeași problemă.
Tot în decembrie 2026: `extern import` nu se lega deloc pe win64 (nici gas64, nici gcc), pentru că pointerul de
import se numea `_imp__X`, forma de win32 fără prefixul ei de underscore; pe win64 e `__imp_X` (`symb-mangling.bas`).
Test: `tests/dim/extern-import-win.bas`. Și varianta **fără** `import` e reparată: pe win64, `-gen gas64` adresa
o variabilă `extern` direct (`X[rip]`), ceea ce nu ajunge într-un DLL, și crăpa la rulare (de exemplu la
`_environ` din msvcrt). Acum îi citește adresa dintr-un pointer `.refptr.X`, ca gcc (`irGas64ExternAddr` în
`ir-gas64.bas`, apelat din `astLoadVAR` / `astLoadIDX` / `astLoadOFFSET`). Test: `tests/dim/extern-dll-data-win.bas`.

```basic
namespace N
	extern "C"
		extern my_environ alias "environ" as zstring ptr ptr
	end extern
end namespace
print *N.my_environ[0] <> ""
```

```
ld: b3.o: in function `main': undefined reference to `N::environ'
```

Cu `alias` (și `extern "C"`) numele de legare ar trebui să fie exact `environ`. **Ocolire:** declarația
în afara namespace-ului. De verificat dacă și fbc 1.20 original face la fel (atunci e un bug moștenit).

## 4. (reparat) gas64: lipsește `.note.GNU-stack`

**Reparat** (decembrie 2026): `ir-gas64.bas` (`_emitend`) emite `.section .note.GNU-stack,"",@progbits` pentru
Linux și FreeBSD. Verificat în `.asm`; legarea fără avertisment trebuie confirmată pe Linux.

Orice program compilat cu `-gen gas64` pe Linux, chiar și `print "hi"`, dă la legare:

```
ld: warning: b5.o: missing .note.GNU-stack section implies executable stack
ld: NOTE: This behaviour is deprecated and will be removed in a future version of the linker
```

**Ocolire:** `-Wl -z,noexecstack` (îl folosesc scripturile de test ale kit-urilor). **Reparație:**
backend-ul gas64 trebuie să emită `.section .note.GNU-stack,"",@progbits` la sfârșitul fișierului
`.asm` pe Linux / FreeBSD (backend-ul gcc îl primește automat de la gcc).

## 5. `-gen gcc -O 2 -exx`: avertismente false `-Wmaybe-uninitialized`

Codul C generat cu `-exx` (salturi calculate pentru verificări) face gcc 13 să dea avertismente
`-Wmaybe-uninitialized` false. Reprodus pe NetKit (5 avertismente, din `nk_SysInterfaces` în
`NetUnix.bas`):

```
fbc -w all -gen gcc -O 2 -exx -c -i NetKit NetKit/tests/test_netkit.bas
```

Un program mic nu le-a reprodus. **Ocolire:** configurația `-O 2` din teste rulează fără `-exx`.

## 6. `end iif( ... )` dă „Illegal END”

**Reparat** (noiembrie 2026): după `END`, un cuvânt-cheie urmat de `(` e acum începutul codului de
ieșire, nu sfârșitul unui bloc; merg și `end len( s )`, `end cint( x )`. Test:
`src/tests/compound/end-keyword-function.bas`. Descrierea de mai jos e păstrată ca istoric.

```basic
end iif( 1 = 1, 0, 1 )        '' error 33: Illegal 'END'
```

`end (iif( 1 = 1, 0, 1 ))` și `end 1 + 0` merg. Parserul ia `END IIF` drept sfârșitul unui bloc. Probabil
moștenit din fbc original; neverificat.

## 7. Test instabil `chrono/clocks.bas:227`

`CU_ASSERT( CpuClock.ProcessTime( ).Ticks >= th.Ticks )` pică din când în când pe Linux, cu ambele
backend-uri (cam o dată la 3–7 rulări). `ProcessTime` vine din `getrusage` (microsecunde), `ThreadTime`
din `clock_gettime( CLOCK_THREAD_CPUTIME_ID )` (nanosecunde), deci timpul firului poate ieși puțin mai
mare decât al procesului. **Reparație posibilă:** pe Linux `ProcessTime` din
`clock_gettime( CLOCK_PROCESS_CPUTIME_ID )`, sau o toleranță în test.

## 8. (reparat) gas64 Linux: structuri întoarse în registre

Reparat în PR #2 (`1513fa3`, integrat în `lambda-fixes`): orice program cu `fb/chrono.bi` crăpa
compilatorul sub `-gen gas64`; structurile de 1–8 octeți suprascriau stiva apelantului; o funcție cu mai
multe `return Apel( )` întorcea rezultatul greșit. Test de regresie: `src/tests/functions/udt-result-regs.bas`.
Windows nu era afectat.

## 9. (reparat) `-mt`: lacătul global de șiruri serializa toate firele

**Ce se întâmpla.** În runtime-ul cu fire (`libfbmt`, adică orice program compilat cu `-mt` sau care
folosește `ThreadCreate`), aproape orice operație cu `string` / `ustring` (atribuirea, `mid`, `left`,
`right`, `&`, comparația, `ucase`, `instr`, trim-urile, descriptorii temporari) lua **un singur lacăt pe
proces**, `FB_STRLOCK()` (`EnterCriticalSection` pe Windows, `pthread_mutex_lock` pe Unix). Firele care
lucrau fiecare pe șirurile lui mergeau, de fapt, pe rând. 8 milioane de operații `mid` / atribuire /
`len`, împărțite pe n fire: 1,10 s pe un fir, 16,4 s pe 16 fire. Bibliotecile NPS (citirea
completă a unui proiect) nu scalau peste 2–4 fire din cauza asta.

**Ce păzea lacătul.** Doar cele două pool-uri globale de descriptori temporari: `tmpdsList` /
`fb_tmpdsTB` (`str_core.c`) și `utmpdsList` / `fb_utmpdsTB` (`ustr_core.c`), câte 256 de intrări. Tot
restul (datele șirurilor, `malloc` / `free`) ține de apelant sau e deja sigur pe fire.

**Reparația.** Un descriptor temporar se naște și moare în aceeași expresie, deci pe același fir. Cu
`ENABLE_MT` fiecare fir are acum pool-urile lui, în TLS (`FB_TLSKEY_STRTMP`, `FB_TLSKEY_USTRTMP`,
alocate la primul temporar al firului, eliberate la ieșirea lui), iar `FB_STRLOCK()` /
`FB_STRUNLOCK()` nu mai fac nimic. Verificarea „e descriptor temporar?” compară adresa cu tabelul
firului curent. `libfb` (fără `-mt`) păstrează pool-ul static, neschimbat; DOS și Xbox nu aveau
lacăt nici înainte și nu se schimbă.

**De știut.** Un `string` folosit din mai multe fire trebuie sincronizat de program (mutex), ca
înainte. Lacătul global făcea, din întâmplare, ca o singură atribuire sau citire a unui șir comun să
nu se suprapună cu alta. Codul care se baza pe asta (fără mutex) era deja greșit, dar acum poate
crăpa în loc să meargă. Un fir care nu e creat de FB (`CreateThread`, callback dintr-o bibliotecă C)
își primește pool-urile la fel, dar nu le eliberează la ieșire (cam 10 KB pe fir și tip de șir), ca
și celelalte contexte TLS ale runtime-ului.

Test de regresie: `src/tests/threads/string-temps-mt.bas` (12 fire × 3000 de iterații cu temporare
`string` și `ustring`, verificate octet cu octet, de 8 ori cu fire noi). Cu pool-ul global fără lacăt
(control negativ), testul pică la fiecare rulare.

## 10. (reparat) `boolean` const tratat ca întreg de backend-uri

**Reparat** (decembrie 2026). Toate cele trei backend-uri comparau tipul cu `FB_DATATYPE_BOOLEAN`
exact, deci un tip cu bitul de const nu era recunoscut ca boolean. Acum comparația ignoră bitul de
const: `ir-hlc.bas` (NOT, EQV/IMP, conversii, inițializatori), `ir-gas64.bas` (stocarea unei
constante, inițializatori) și `emit_x86.bas` (aceleași locuri pe 32 de biți). Testul de regresie,
`tests/boolean/boolean-const-hlc.bas`, a găsit și jumătatea de pe gas, care nu era în raportul
inițial: `-gen gas64` stoca `dim as const boolean b = true` (local) ca 255, iar `-gen gas` la fel
pentru unul `static` / `shared`; citit înapoi prin memorie (`byref`, `byval`), `b = true` dădea
`false`, `not b` dădea `true`, iar `cint( b )` dădea -255. Ocolirea din View3DKit (`b06ebbf`) nu mai
e necesară. Descrierea de mai jos e cea a raportului inițial.

### Raportul inițial: `-gen gcc`, `not` pe un `boolean` const dă NOT pe biți

Găsit în decembrie 2026 în View3DKit (`Scene.InvertSelection`), reprodus cu
`toolchains/fbc-modern-windows` de la `a4889cb`: `fbc64 -gen gcc` (cu și fără `-O 2`, cu și fără
`-exx`) și `fbc32 -gen gcc` greșesc; `-gen gas64` și `fbc32 -gen gas` sunt corecte.

**Ce se întâmplă.** Când operandul lui `not` e un `boolean` cu tipul **const** (o variabilă
`const boolean`, un câmp citit printr-un pointer `const T ptr` sau printr-un `byref as const T`, de
exemplu `operator []` const al unui container), backend-ul C emite NOT pe biți: `~x`. Booleanul e
ținut ca 0 / 1, deci `~1` = −2, adică tot `true`. `not true` dă `true`, fără eroare și fără
avertisment.

```basic
type Obj
	as long a
	as boolean Selected
end type
dim as Obj o
o.Selected = true
dim as Obj ptr p = @o
dim as const Obj ptr cp = @o
dim as const boolean cb = true
print "ptr: "; not p->Selected; "  const ptr: "; not cp->Selected; "  const boolean: "; not cb
```

- `fbc64 -gen gcc` → `ptr: false  const ptr: true  const boolean: true` (corect: toate `false`).
- C-ul generat: `(boolean)(*(boolean*)((uint8*)P$0 + 4ll) == 0ll)` pentru pointerul obișnuit, dar
  `(boolean)~(*(boolean*)((uint8*)CP$0 + 4ll))` și `(boolean)~CB$0` pentru cele const.

**Cauza (probabilă).** `ir-hlc.bas`, `_emitUop`: NOT-ul boolean e tratat (ca `expr == 0`) doar dacă
`vr->dtype = FB_DATATYPE_BOOLEAN`, comparat exact; un tip const are și bitul de const, deci condiția
nu se potrivește și se ajunge la `exprNewUOP( AST_OP_NOT, ... )` = `~`.

**Reparație probabilă.** În `_emitUop`, `typeGetDtAndPtrOnly( vr->dtype ) = FB_DATATYPE_BOOLEAN`
(sau `typeGetDtOnly`) în loc de comparația exactă. De verificat și celelalte locuri din `ir-hlc.bas`
care compară `dtype` cu `FB_DATATYPE_BOOLEAN` exact (de exemplu `EQV` / `IMP` din `_emitBop`). Test de
regresie: programul de mai sus, cu `not` pe const boolean, câmp prin pointer const și prin
`byref as const`, pe `-gen gcc`.

**Ocolire.** `(x = false)` în loc de `not x` (View3DKit `b06ebbf`).

## 14. (reparat) gas64: registre rămase ocupate după o procedură

**Reparat** (decembrie 2026). Găsit în View3DKit (`bugs/b01_gas64_regs_leak_between_procs.bas`, exemplul
`navigare_win32`): cu `fbc64 -gen gas64` (fără `-exx`) `Cam.ZoomAt` crăpa cu access violation; `-gen gcc`
era corect.

**Ce se întâmpla.** Backend-ul gas64 ține minte ce registru e ocupat (`reghandle`) și îl eliberează când
vede, în linia de asamblare emisă, că registrul a fost folosit (`reg_freeable`). Trei forme de
instrucțiuni nu erau recunoscute, deci registrul rămânea ocupat până la sfârșitul **modulului**, fiindcă
starea registrelor se reseta doar în `_emitbegin`, nu și la începutul fiecărei proceduri:

1. `ucomisd` / `ucomiss` cu operand în memorie: `if this.a < this.b then` dădea
   `ucomisd xmm2, 24[r11]`, iar r11 nu se elibera.
2. registrul de index dintr-un operand în memorie (`[rbp+r11]`) se căuta doar la `mov` și `lea`:
   `cmp QWORD PTR -2648[rbp+r11], 0` (un câmp dintr-un tablou de UDT, cu `-exx`) păstra r11.
3. `jmp reg` (saltul după `error( n )`, la adresa întoarsă de `fb_ErrorThrowEx`) nu elibera
   registrul, spre deosebire de `call reg`: `FB.Optional.Value()` și `FB.Result.Value()` /
   `Failure()` lăsau r11 ocupat în orice program care le folosește.

Procedurile de după „salvau” registrele moarte înaintea fiecărui apel
(`mov QWORD PTR -N[rbp], r10/r11`), iar mai târziu sloturile lor se amestecau cu ale registrelor vii:
în `ZoomAt`, rezultatul lui `UpDir() * k` era salvat la `-320[rbp]`, dar adunarea îl citea de la
`-296[rbp]` (slotul unui registru mort) → pointer gunoi.

**Reparația** (`ir-gas64.bas`): `reg_freeable` recunoaște `ucomisd` / `ucomiss` și registrul de index
la orice instrucțiune; `_emitjumpptr` eliberează registrul după `jmp reg`; ca plasă de siguranță,
`_emitprocbegin` resetează starea registrelor și a „camerelor” de salvare (`reg_resetall`) la fiecare
procedură. Fără resetare, o cameră rămasă de la procedura anterioară putea fi potrivită după numărul de
vreg, care repornește de la 0 în fiecare procedură. Un compilator instrumentat (registrele ocupate la
`_emitprocend`) nu mai găsește nicio scurgere în cele 2861 de fișiere din `src/tests`, cu și fără `-exx`
(înainte: 19 fișiere fără `-exx`, 2 cu `-exx`).

Test de regresie: `src/tests/structs/float-compare-regs-leak.bas` (crapă cu compilatorul vechi, fără
`-exx`).

## 15. (reparat) `-mt` pe Windows: runtime-ul ștergea `GetLastError`

**Ce se întâmpla.** Runtime-ul cu fire își citește datele pe fir cu `TlsGetValue`, care pune codul de
eroare al firului pe 0 când reușește. Cu `-exx`, intrarea și ieșirea din orice procedură FB trec pe
acolo (`fb_ErrorSetFuncName`), deci o funcție care doar împacheta un apel API pierdea codul:

```basic
extern "Windows"
	declare sub SetLastError( byval e as ulong )
	declare function GetLastError( ) as ulong
end extern
function Wrapper( ) as long
	SetLastError( 10061 )
	return -1
end function
dim as long r = Wrapper( )
print GetLastError( )        '' fbc -exx -mt: 0 în loc de 10061
```

Fără `-exx`, ajungea un șir temporar (`mid`, `&`) între apel și `GetLastError`. `WSAGetLastError`
citește același cod.

**Reparația.** `FB_TLSGET` din `src/src/rtlib/thread_ctx.c` salvează codul de eroare și îl pune la loc.
Test de regresie: `src/tests/threads/last-error.bas`.
