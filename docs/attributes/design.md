# Atribute și reflection la compile-time — propunere de design

Stare: **aprobat** pe 2026-12-25 (reflection la compile-time, sintaxa `[Nume( ... )]`, atribut necunoscut = eroare).
**Etapele 1–3 sunt făcute** (1.20.14, 1.20.15, 1.20.17); ce s-a construit altfel decât aici e în §9. Etapele 4–5 nu au
cod. Scris 2026-12-24, față de `fe5fea5`.

Convenție: codul marcat **[propus]** nu compilează azi. Tot ce e prezentat ca fapt a fost citit în cod sau
rulat cu `toolchains/fbc-modern-windows/fbc64.exe` (1.20.0, 2026-12-14); sondele sunt în §11.

## 1. Pe scurt

- **Reflection la compile-time, nu metadata la runtime.** Compilatorul parcurge câmpurile unui TYPE sau
  valorile unui ENUM și generează cod tipizat. Nimic nou în rtlib, niciun nod AST/IR nou, nicio schimbare în
  backend-uri.
- **Sintaxa atributelor: `[Nume( argumente )]` înaintea declarației**, ca în C#. `[` e azi eroare în toate
  pozițiile încercate, deci nu se strică niciun program.
- **Două construcții noi: `static for each` și `static if`.** Le execută parserul, nu preprocesorul:
  preprocesorul nu vede tipul `T` dintr-un generic (§6).
- **Câștigul măsurat e real, dar modest** (§2). Cel mai mult se câștigă la enum → text și la setările din ini.
  La JSON și la jurnal nu există azi nicio aplicație care să câștige ceva.
- **Recomandare:** etapele 1–3. Etapa 4 (OrmKit) se decide după ce 1–3 sunt folosite; etapa 5
  (`inline`/`noinline`) nu se face până nu apare un consumator.

## 2. Câtă mapare scrisă de mână există

Numărat în depozitele din `E:\ProiecteClaude\GitHub`, fără teste, exemple, `MyFbFramework` și codul terț.

| Unde | Ce s-a găsit | Ce ar rezolva reflection |
|---|---|---|
| **enum → text** | 45 de funcții `select case`, 509 cazuri, în 21 de depozite | la 260 de cazuri (51%) textul e chiar numele sau coada lui; doar 13 funcții se deduc integral, restul cer un text dat prin atribut |
| **Setări ini** | 6 aplicații cu `Load`/`Save`: 118 citiri + 116 scrieri. Alte 2 (`BatchPrintProfiles`, `BatchPrintProfilesQ`) au câte o funcție pe cheie | vezi tabelul de mai jos |
| **OrmKit** | 1 tabel într-o singură aplicație (`NPSBom/src/profile_db.bas`: 5 câmpuri, 7 rânduri). În teste și exemple: 32 de tabele, 153 de rânduri | rândurile de mapare și macrourile (137 de rânduri în `OrmKit.bi`) |
| **JsonKit** | 0 aplicații. Un singur serializator scris de mână, în `LogKit/LogKitJson.bas` (8 câmpuri, 2 condiționate) | azi, aproape nimic |
| **LogKit** | 0 aplicații | azi, nimic |

Atenție la enum: `NPSFb` și `NPSFb6H2` au aceleași 7 funcții (145 de cazuri fiecare), pentru că versiunile se
țin separat. Fără această dublură rămân 38 de funcții și 364 de cazuri.

Setările, citire cu citire:

| Aplicație | Citiri | Directe | Cu interval | Culoare | Speciale |
|---|---:|---:|---:|---:|---:|
| `NPSBom` | 5 | 4 | 0 | 0 | 1 |
| `NPSFbViewer` | 18 | 16 | 0 | 0 | 2 |
| `PlateMarks` | 24 | 11 | 6 | 3 | 4 |
| `PlateMarksF` | 24 | 10 | 6 | 3 | 5 |
| `PlateMarksF6H2` | 32 | 9 | 9 | 3 | 11 |
| `NPSEbmxViewer` | 15 | 14 | 0 | 0 | 1 |
| **Total** | **118** | **64 (54%)** | **21** | **9** | **24 (20%)** |

„Directe” înseamnă secțiune + cheie + valoare implicită. Intervalul și culoarea cer un atribut în plus.
„Speciale” rămân scrise de mână: `Window=l,t,w,h,m` (5 câmpuri într-o cheie), valori implicite calculate la
rulare, chei vechi citite din altă secțiune.

### Ce se poate fără compilator

- **Trecerea pe IniFilesKit.** Din cele opt aplicații cu setări, doar `NPSEbmxViewer` îl folosește. Celelalte șapte
  apelează direct API-ul Win32 și își repetă funcțiile ajutătoare (`IniRead`, `IniWrite`, `WriteUtf16File`,
  `SplitLongs`). Trecerea nu depinde de reflection și ar trebui să vină înaintea ei.
- **O legare `ini.Bind( "Vedere", "Axe", s.ShowAxes )`**, folosită și la citire și la scriere, ar înjumătăți
  lista (30 de rânduri → 15 în `NPSEbmxViewer`), fără compilator nou.
- Ce aduce **în plus** reflection: cheia stă lângă câmp, a doua listă dispare, iar un câmp nou nu mai poate fi
  uitat la citire sau la scriere dacă are atribut (fără atribut, biblioteca îl sare sau dă eroare, după caz).

## 3. Ce există azi în compilator

| Mecanism | Unde | Observație |
|---|---|---|
| `must_use` | `parser-decl-struct.bas:1145`, avertismentul în `ast-node-call.bas:637` | după text, la finalul antetului TYPE; nu merge pe funcții (error 3) |
| `naked`, `override` | `parser-proc.bas:601`, `:618` | după text, fiecare cu codul lui |
| `-z inline` / `-z noinline` | `fb.bi:128`, `ast-inline.bas:24` | global, nu pe funcție |
| `__FB_QUERY_SYMBOL__` | `symb-define.bas:1220` | **începutul unui reflection**: clasa, tipul, existența unui simbol sau `Tip.camp`; nu enumeră câmpuri |
| `__FB_ARG_LISTEXPAND__` | `symb-define.bas:690` | aplică un macro pe o listă; lista trebuie scrisă de mână |
| `symbUdtGetFirstField` / `NextField` | `symb-struct.bas:1056` | iterarea câmpurilor există deja intern |
| captură + replay de tokens | `parser-generic-capture.bas`, `parser-generic.bas` | mecanismul pe care se sprijină propunerea |

## 4. Sintaxa atributelor

### Variante comparate

| | Exemplu | Pro | Contra |
|---|---|---|---|
| A. cuvinte la final | `type R must_use` | există deja | la câmpuri vine după inițializator; argumentele se citesc greu; fiecare cuvânt nou trebuie rezervat pe poziție |
| B. `[[...]]` înainte | `[[Column( "x" )]] as long Id` | ca în C++ | paranteza dublă nu aduce nimic: în FreeBASIC și `[` simplu e liber |
| **C. `[...]` înainte** | `[Column( "x" )] as long Id` | cunoscut din C# / linq2db; fără ambiguități | poziție nouă de tratat în parser |
| D. `[...]` la final | `as long Id [Column( "x" )]` | aproape de A | ambiguu după un inițializator: `= s [i]` e deja indexare |

**Recomand C.** Azi `[` dă eroare la început de instrucțiune, înaintea unui TYPE sau SUB, înaintea unui câmp
(inclusiv după `:`), în ENUM, înaintea unui parametru și în `with`.

### Reguli **[propus]**

```basic
[Table( "clienti" )]                       '' pe rândul lui sau pe rândul declarației
type Client
	[Identity] as longint Id
	[Column( Length = 50 ), Unique] as string Nume
	as double Sold
end type
```

- Se pot pune pe: TYPE/UNION, câmp, ENUM, valoare de ENUM, SUB/FUNCTION (și `declare`). Oriunde altundeva: eroare.
- Argumentele sunt constante, date pe poziție sau cu nume (`Length = 50`).
- Pe o declarație multiplă (`[X] as long a, b`) atributul se aplică fiecărui câmp.
- **Un atribut necunoscut e eroare**, nu avertisment: altfel `[Colum( "x" )]` s-ar pierde în tăcere.
- Numele se caută ca orice tip, deci merge și `[OrmKit.Table( "x" )]` și `using OrmKit`.
- Doar în `-lang fb`.

### Atribute de user **[propus]**

Un atribut e un TYPE marcat cu `attribute`. Câmpurile lui sunt argumentele, inițializatorii lor sunt valorile
implicite:

```basic
type IniKey attribute
	as string Section
	as string Key
end type

type IniRange attribute
	as double Lo, Hi
end type
```

Câmpurile pot fi întregi, `single`/`double`, `boolean`, `string`/`ustring`. Un atribut nu are metode, nu se
instanțiază la rulare și nu ajunge în exe; din el rămân doar constantele citite.

### Atribute cunoscute de compilator

| Atribut | Pe | Efect | Consumator găsit |
|---|---|---|---|
| `[must_use]` | TYPE, FUNCTION | avertismentul 55, ca azi | da: `NPSEbmxViewer/ViewerSettings.bas:153` și `:171` ignoră rezultatul lui `LoadOrCreate` și `Save` |
| `[deprecated( "mesaj" )]` | TYPE, câmp, SUB/FUNCTION, valoare de ENUM | avertisment nou la folosire | niciunul azi; ieftin odată ce există tabela |
| `[inline]`, `[noinline]` | SUB/FUNCTION | vezi etapa 5 | niciunul |

`must_use`, `naked` și `override` la final rămân valabile pentru totdeauna. `naked` și `override` nu se mută:
primul schimbă corpul procedurii, al doilea e o verificare a semnăturii.

## 5. Ce se poate interoga **[propus]**

```basic
static for each f in fieldsof( T )         '' câmpurile lui T, în ordinea declarării
	...
next

static for each v in enumof( LogLevel )    '' valorile unui ENUM
	...
next

static if conditie then ... else ... end if    '' doar ramura aleasă ajunge la compilator
```

| Expresie | Rezultat |
|---|---|
| `f.Name`, `f.Index`, `f.Offset`, `f.Size` | constante |
| `f.Type` | tipul câmpului, folosibil oriunde merge un tip |
| `f.IsArray`, `f.IsBitfield`, `f.IsConst` | constante `boolean` |
| `fieldof( x, f )` | câmpul propriu-zis din `x` (se citește și se scrie) |
| `v.Name`, `v.Value` | numele (cum e scris în sursă) și valoarea din ENUM |
| `hasattr( s, A )` | `s` are atributul `A`; `s` e `f`, `v` sau un tip |
| `attrof( s, A ).Camp` | constanta din atribut; eroare dacă atributul lipsește |
| `issame( A, B )` | aceleași tipuri |
| `identof( f, "sufix" )` | nume de declarație (doar etapa 4) |

Reguli:

- **Câmpurile de bază** (`extends`) nu apar; se cer explicit cu `fieldsof( T, base )`.
- **`private`/`protected`** apar doar unde codul curent are acces la ele. Altfel ar fi o ocolire a vizibilității.
  Un câmp cu atribut la care codul nu are acces e eroare, ca să nu lipsească în tăcere.
- **Câmpurile statice, metodele și constantele** nu apar.
- **UNION anonim**: câmpurile apar, cu `f.InUnion = true`; biblioteca decide dacă le acceptă.
- **Bitfield**: `fieldof` merge la citire și scriere, dar nu la `byref` (nu are adresă); de aici `f.IsBitfield`.
- Un TYPE incomplet (declarat înainte sau chiar cel în curs de declarare) e eroare.
- În proceduri, fiecare iterație are propriul `scope`. `exit for` și `continue for` direct în `static for` sunt
  erori: altfel nu e clar la ce buclă se referă.

**În afara propunerii:** enumerarea metodelor, crearea de tipuri după nume la rulare, evaluarea de funcții la
compilare, modificarea unui tip existent.

## 6. Interacțiuni

### Preprocesorul

`#if` nu poate fi baza reflection-ului. Corpul unui generic trece prin preprocesor **o singură dată, la
declarare**, când `T` încă nu e legat; la instanțiere preprocesorul e oprit (`reclevel` ≠ 0, `pp.bas:144`).
Rezultatul de azi e greșit în tăcere:

```basic
sub Desc( of T )( byref x as T )
	#if typeof( T ) = typeof( long )
		print "long"
	#else
		print "altceva"        '' se tipărește asta, inclusiv pentru un long
	#endif
end sub
```

La fel `#if sizeof( T ) = 4`. De aceea `static for` și `static if` sunt instrucțiuni ale parserului: captura
genericului le păstrează ca tokens și se execută la fiecare instanțiere, când `T` e cunoscut. Un avertisment
pentru `#if` care numește un parametru de tip ar fi util, dar nu e făcut și nu e în nicio etapă.

### Macrouri

Un macro se expandează înainte, deci poate conține `static for`, iar atributele pot veni din macrouri.
Corpul unui `static for` nu poate conține directive `#` care depind de `f`.

### Generics

- `static for each f in fieldsof( T )` într-un generic e cazul principal. `sizeof( T )`, `offsetof( T, Nume )` și
  `typeof( T.Nume )` merg deja azi în generice.
- Metodele generice nu există (error 358), deci API-urile sunt funcții libere: `IniLoadInto( ini, s )`, nu
  `ini.LoadInto( s )`.
- **Defect găsit pe drum:** un generic declarat după overload-uri normale cu același nume le ascunde, chiar la
  potrivire exactă, fără niciun mesaj (repro în §11). Reparat în `920e2b3` (1.20.2), integrat
  în `main` cu `ee559fa`. Regula nouă: întâi overload-ul care nu cere conversie,
  apoi genericul, apoi overload-urile cu conversie. Un literal ca `3` e `INTEGER`, deci un set de overload-uri pentru
  întregi (`IniGet_`, `JsonValue`) are nevoie și de varianta `INTEGER`. Două generice nu pot avea același nume.
- Atributele de pe antetul unui generic se aplică fiecărei instanțe, dar nu pot folosi `T`; cele din corp pot.
- Adâncimea: fiecare replay ocupă un context de lexer. Un `static for` ia un nivel cât durează, nu unul pe
  iterație. (Stiva era limitată la 16 când s-a scris propunerea; azi crește după nevoie.)

### Backend-uri

Atributele de user și reflection nu ajung la backend. Codul generat e cel care s-ar fi scris de mână, deci gas,
gas64, gcc și llvm îl primesc la fel. Excepție: `noinline` (etapa 5).

### Mesaje de eroare și debugger

Lanțul „in instantiation of” primește un nivel în plus: `in field 'P' of 'Z'`. Rândul raportat e cel din corpul
`static for`. În debugger, toate iterațiile au aceleași numere de rând.

## 7. Compatibilitate

- `[` la început de declarație și `static for` / `static if` sunt azi erori, deci nu există cod valid afectat.
- **Niciun cuvânt rezervat.** `attribute`, `deprecated`, `inline`, `fieldsof`, `table`, `column` se folosesc azi ca
  nume de câmpuri și variabile și rămân libere: se recunosc doar pe poziție. `fieldof`, `attrof`, `hasattr` și
  `issame` se recunosc doar urmate de `(` și doar dacă nu există un simbol vizibil cu acel nume (ca `defer`).
- Un header cu atribute nu compilează pe un FBC-Modern mai vechi. Propun `__FB_ATTRIBUTES__`, ca bibliotecile să
  poată da un `#error` clar.
- Macrourile din OrmKit rămân; un tip poate folosi oricare din cele două căi, nu amândouă.

## 8. Înainte / după, pe codul consumatorilor

### IniFilesKit — `NPSEbmxViewer/ViewerSettings`

Azi, fiecare câmp apare în trei locuri: în TYPE, în `SettingsLoad` și în `SettingsSave`.

```basic
	s.ShowAxes = ini.GetBool("Vedere", "Axe", true)        '' SettingsLoad
	ini.SetBool("Vedere", "Axe", s.ShowAxes)               '' SettingsSave
```

**[propus]**

```basic
type ViewerSettings
	as ustring IniPath                                     '' fără atribut: nu se salvează
	[IniKey( "Fisiere", "LastFile" )]   as ustring LastFile
	[IniKey( "Fereastra", "Left" )]     as long WinLeft
	[IniKey( "Vedere", "Axe" )]         as boolean ShowAxes = true
	[IniKey( "Fisiere", "Recent" )]     as ustring Recent( 0 to 4 )    '' Recent1 .. Recent5
	...
end type

IniLoadInto( ini, s )          '' în loc de 15 citiri
IniStore( ini, s )             '' în loc de 15 scrieri
```

În IniFilesKit, o singură dată:

```basic
sub IniLoadInto( of T )( byref ini as const IniFile, byref x as T )
	static for each f in fieldsof( T )
		static if hasattr( f, IniKey ) then
			IniGet_( ini, attrof( f, IniKey ).Section, attrof( f, IniKey ).Key, fieldof( x, f ) )
		end if
	next
end sub
```

`IniGet_` e un overload pe tipul câmpului; valoarea implicită e cea pe care câmpul o are deja.

**Verificat:** codul pe care l-ar genera bucla a fost simulat cu un macro X și comparat cu `SettingsLoad` /
`SettingsSave` reale. Pe trei fișiere (lipsă, parțial cu valori, cu valori greșite) structura citită e identică și
fișierul scris e identic octet cu octet.

**Ce rămâne de mână:** textul implicit cu comentarii (`DEFAULT_INI`), `LoadOrCreate`, folderele. În
`PlateMarksF6H2`, 11 din 32 de citiri sunt speciale.

### Enum → text — `LogKit/LogKit.bas:772`

Azi: `LogLevelName`, 7 cazuri, plus `LogParseLevel`, care repetă invers aceleași nume. **[propus]**

```basic
enum LogLevel
	[Text( "TRACE" )] LOG_TRACE = 0
	[Text( "DEBUG" )] LOG_DEBUG
	...
end enum

function EnumText( of E )( byval x as E ) as string
	static for each v in enumof( E )
		static if hasattr( v, Text ) then
			if x = v.Value then return attrof( v, Text ).Value
		else
			if x = v.Value then return v.Name
		end if
	next
	return str( cint( x ) )
end function
```

Pentru `NPSErrorName` din NPSFb (35 de cazuri, text = nume) nu e nevoie de niciun atribut. Sinonimele din
`LogParseLevel` (`warning`, `none`, cifrele) rămân de mână.

### OrmKit — `NPSBom/src/profile_db.bas:11`

Azi, TYPE plus `ORM_TABLE` ... `END_ORM_TABLE` (7 rânduri). **[propus]**

```basic
[Table( "profile_type" )]
type ProfileTypeRow
	[PrimaryKey] as longint Code
	[Column( Length = 20 )] as ustring Name
	[Column( Length = 20 )] as ustring Dims
	as boolean Verified
	[Column( Length = 200 )] as ustring Note
end type
```

- Câștig de corectitudine: azi un câmp uitat se caută la rulare, din golurile dintre poziții, iar un câmp mic
  ascuns în golul de aliniere nu se vede (limită scrisă în `OrmKit/README.md`). Cu `fieldsof` nu mai poate fi uitat.
- **Partea grea:** interogările folosesc `ClientCols`, un TYPE cu câte un câmp tipizat pe coloană. Pentru el,
  `static for` trebuie să meargă **în corpul unui TYPE** și să creeze nume de câmpuri (`identof`). De aceea e etapa 4.
- `ORM_REF` cere un tip ca argument: `[References( of Client )( "Id" )]`.
- Descrierea tabelelor se construiește azi la pornire, înaintea oricărui thread, printr-un `constructor` de modul.
  Un generic nu are un echivalent dovedit; de rezolvat înainte de etapa 4.

### JsonKit și LogKit

**[propus]** `JsonFrom( x ) as Json` și `JsonTo( of T )( j ) as FB.Result( of T, ... )`, cu `[JsonName( "max_tokens" )]` și
`[JsonIgnore]`; la jurnal, `LogFields( LogInfo( "piesa" ), x )`.

- Un câmp UDT se parcurge recursiv doar dacă tipul lui are `[JsonObject]`; altfel se folosește overload-ul lui (de
  exemplu `xDecimal`).
- Câmpurile `xArray( of X )` cer un generic cu același nume ca overload-urile pe tipuri simple, deci reparația din §6.
- `LogEventToJson` are 2 câmpuri condiționate și `fields` dinamic, deci s-ar simplifica doar parțial.

Fără o aplicație care să le ceară, acestea sunt exemple, nu motive.

## 9. Implementare

**Ideea:** corpul unui `static for` se capturează ca tokens, ca un corp de generic. Pentru fiecare câmp, tokens care
îl numesc pe `f` se înlocuiesc cu constanta, tipul sau numele lui, iar textul se dă înapoi parserului.

**Stocarea atributelor:** un pointer la o listă de atribute în `FBS_VAR` (câmpuri), `FB_STRUCTEXT` sau `FBS_STRUCT`
(tipuri) și `FBS_PROC`. `FBSYMBOL` nu trebuie să crească: `FBS_VAR` împarte spațiul cu membrii mai mari ai aceluiași
UNION, iar comentariul de la `defertree` spune că un câmp în plus acolo nu costă. De verificat cu `sizeof` înainte și
după, mai ales pentru `FBS_PROC` și `FBS_CONST` (valorile de ENUM).

### Etape

Reperele de mărime sunt commit-uri existente: `must_use` ≈ 60 de rânduri în compilator, SIMD cel puțin 1.080, inline la nivel de
AST ≈ 2.200, captura genericelor 1.181. Cifrele de mai jos sunt **estimări**, nu măsurători.

| Etapă | Conținut | Mărime estimată | Risc |
|---|---|---|---|
| **1** | parsarea `[...]`, tabela de atribute, `[must_use]` și pe funcții, `[deprecated]`, `__FB_ATTRIBUTES__` | 300–450 de rânduri | mic |
| **2** | `static if`, `static for each` în proceduri, `enumof`, `issame`, atribute de user pe ENUM | 600–900 | mediu: replay în mijlocul unei proceduri |
| **3** | `fieldsof`, `fieldof`, atribute pe câmpuri și tipuri | 400–600 | mediu: vizibilitate, UNION, bitfield, tablouri |
| **4** | `static for` în corpul unui TYPE, `identof`, atribute cu parametru de tip | 400–700 | mare |
| **5** | `[inline]`, `[noinline]` pe funcție | 100–200 | mic, dar fără consumator |

### Etapa 1, așa cum a fost făcută

Documentația pentru utilizator e în `attributes.txt`. Diferențe față de text:

- **Stocarea** nu e un pointer în `FBS_VAR` / `FBS_STRUCT` / `FBS_PROC`, ci o tabelă separată (`symb-attrib.bas`), după
  adresa simbolului, plus un bit liber din `FB_SYMBSTATS`. Nicio structură a simbolurilor nu crește, iar tabela merge la
  fel pentru orice clasă de simbol. Un simbol fără atribute plătește doar testul bitului.
- **`[deprecated]` merge și pe ENUM și pe un alias** (`type Vechi as Nou`), nu doar pe TYPE, câmp, SUB/FUNCTION și
  valoare de ENUM.
- **Argumente:** doar mesajul lui `deprecated`, dat pe poziție. Argumentele cu nume, atributele de user și numele calificate
  (`[OrmKit.Table( ... )]`) vin cu etapele 2 și 3.
- **Un atribut pe un parametru** nu ajunge la parserul de atribute: rămâne error 59, ca înainte.
- Fără atribute (error 360): constructor, destructor, proprietate, operator, membru `static`, `const`, variabilă, namespace.
- Codul `[deprecated]` poate folosi alt cod `[deprecated]` fără avertismente.

Măsurat pe copii ale depozitelor, 2026-12-25:

- **Nimic nu se schimbă în codul de azi.** 588 de surse din biblioteci și aplicații, compilate cu 1.20.13 și cu 1.20.14
  (gas64), dau aceleași avertismente și același asm, octet cu octet. Timpul de compilare e același, în limita zgomotului.
- **Ce prinde `[must_use]`.** Pus de probă pe 1767 de declarații și funcții care întorc `boolean` sau un cod de stare, plus
  31 din ferestrele `.frm`, în toate bibliotecile și aplicațiile (fără TestKit): 1229 de avertismente, din care 850 în
  teste și exemple și 379 în codul de producție.

  | Codul de producție | Aplicații | Biblioteci |
  |---|---|---|
  | avertismente | 151 | 228 |
  | din care `Add` / `Put` / `Clear` ... pe containere | 68 | 42 |
  | defecte reale, confirmate cu un program de probă | 2 (5 locuri) | 1 (1 loc) |

- **Defectele reale:**
  - `PlateMarks/src/pm_check.bas:84`, același cod în `PlateMarks6H2`: un DXF ținut deschis de alt program nu se poate
    citi, iar verificarea îl arată ca „PART INEXISTENT in API” și pierde nepotrivirea de cantitate.
  - `NPSEbmxViewer/ViewerSettings.bas:153` și `:171`, `frmMain.bas:1342`: setările care nu se pot citi sau scrie se pierd
    fără niciun mesaj.
  - `JsonKit/JsonValue.bas:470`: `SetPath` pe o cale imposibilă (`"lista[9]"`, `"lista.cheie"`) nu schimbă nimic și nu
    spune nimic; README-ul nu pomenește cazul.
- **De hotărât, nu neapărat greșeli** (există o valoare de rezervă, dar nu se anunță): `PmLoadFrames` în `GuiJobs.bas:65`
  (PlateMarks, PlateMarksF, PlateMarksF6H2), `PmReadNeutralLine` în `PlateMarks6H2/src/pm_nps.bas:600`, `Bent456Frame` în
  `NPSFiles/src/nf_contour.bas:2232` și `NPSFiles6H2/src/nf_contour.bas:2579`.
- **Concluzia.** Pus peste tot, atributul e zgomot (6 locuri bune din 379). Pus doar pe funcțiile care citesc sau scriu
  fișiere, e util: pe `IniFile.Load`, `LoadOrCreate`, `Save` și `SaveAs` dă două avertismente în producție, ambele reale.
- **`[deprecated]` nu are azi niciun loc de folosire.** Singurul nume păstrat pentru cod vechi este `DECLARE_GUARD` din
  TryKit: e un macro, deci nu poate primi atribute, și nu îl folosește nicio aplicație. `HASH_MD5` și `HASH_SHA1` din
  CryptoKit sunt pentru formate vechi, deci au folosire legitimă. Atributul devine util la prima redenumire.
- Containerele au fost clasate după numele metodei; restul locurilor din producție au fost citite. 164 de surse nu se
  compilează singure în montajul de probă; ferestrele au fost compilate cu opțiunile din `.vfp`. Rămâne neacoperit
  `NPSEbmxViewer/ViewerLicense.bas`.

### Etapa 2, așa cum a fost făcută

Documentația pentru utilizator e în `reflection.txt`. Codul e în `parser-static.bas`, `parser-attrib.bas` și
`symb-attrib.bas`. Diferențe față de text:

- **`v` e un simbol, nu o substituție de tokens** (ideea de la începutul secțiunii): un CONST local fiecărei iterații,
  legat de constanta din ENUM. Regulile de vizibilitate sunt astfel cele ale limbajului, iar un lambda din corp îl vede.
- **`static if` nu reia nimic**: ramurile nealese se sar, cea aleasă se parsează pe loc. Nu are scope propriu, ca `#if`,
  și merge și la nivel de modul, cu proceduri și tipuri în ramuri. Are și `elseif`.
- **Atributele de user** se declară ca un TYPE și se caută ca orice tip, deci și `[OrmKit.Table( ... )]`. Se pun doar pe
  ENUM și pe valorile lui. Câmpurile cu valoare implicită pot lipsi; argumentele merg pe poziție sau cu nume.
- **`attrof` pe un câmp STRING** dă chiar literalul. Literalele nefolosite nu ajung în program.
- **`static for` nu poate produce CASE-uri** pentru un `select case` din jurul lui: corpul ține instrucțiuni întregi.
  Căutarea unei valori e deci un șir de IF-uri, nu un tabel de salt (`select case as const`).
- **`-pp`** dubla ghilimelele din corpul genericelor și al lambda-urilor și scria comentariile de acolo fără apostrof.
  S-ar fi văzut și în `static for`, deci sunt reparate.

Măsurat pe copii ale depozitelor, 2026-12-26:

- **Nimic nu se schimbă în codul de azi.** 1079 de surse `.bas`, compilate cu 1.20.14 și 1.20.15 (gas64), dau aceleași
  mesaje; la cele 692 care se compilează singure asm-ul e identic, în afară de numărul versiunii.
- **Acceptarea:** `LogLevelName` și `NPSErrorName`, rescrise cu `static for each`, dau aceeași ieșire pentru fiecare
  valoare din ENUM și pentru numerele din afara lui. Testele LogKit trec cu sursa rescrisă.
- **Câștigul în rânduri e mic.** Din 43 de funcții enum → text (căutate mai strict decât cele 45 din §2: cel puțin trei
  rânduri care sunt doar `case X : return "..."`), 29 s-au putut rescrie, toate cu ieșire identică:

  | | Funcții | Rânduri șterse |
  |---|---|---|
  | textul se deduce din nume | 6 | 83 |
  | textul trece într-un atribut, în ENUM | 23 | 193, minus 119 adăugate: atributul declarat în 17 fișiere, câte 7 rânduri |
  | cazurile nu sunt valori ale unui ENUM, sau sunt amestecate | 14 | 0 |

  Net: 157 de rânduri. 166 vin din `NPSFb` și `NPSFb6H2` (aceleași două liste lungi, `NPSErrorName` și
  `NPSStructName`, în fiecare); în celelalte 14 depozite la un loc se pierd 9.
- **Când merită:** lista e lungă sau textul e chiar numele. La 4–8 texte diferite de nume, `select case` rămâne mai
  simplu. Un atribut comun, declarat într-o singură bibliotecă, ar scoate cele 7 rânduri repetate în fiecare depozit.
- **Exe, compilare, viteză:** la fel. Trei exemple au exact aceeași mărime, pe gas64 și gcc. Timpul de compilare e egal în
  limita zgomotului pe 3 din 4 fișiere; `nps_fields.bas` (57 de atribute) ia cu 5–8% mai mult. `NPSErrorName` ia 67–87 ns pe
  apel în ambele forme.
- **Nicio greșeală găsită:** valorile pe care funcțiile de azi nu le tratează par lăsate intenționat, judecând după nume (`none`,
  `count`, `undefined`).
  Câștigul rămas e că o valoare nouă nu mai poate fi uitată.

### Etapa 3, așa cum a fost făcută

Documentația pentru utilizator e în `reflection.txt`. Codul e aproape tot în `parser-static.bas`. Diferențe față de text:

- **`fieldof( x, f )` nu are cod propriu de acces**: intră în parserul lui `x.camp` cu câmpul deja știut. De aceea merge
  tot ce merge după un câmp: index, `->`, `redim`, `erase`, `with`, `@`, apelul printr-un pointer la procedură.
- **`f.Type` e un tip obișnuit**, inclusiv ca argument de generic și ca apel de constructor, `f.Type( 1, 2 )`.
- **În plus față de propunere:** `f.IsConst`.
- **Două câmpuri cu același nume**, unul în bază și unul în tipul derivat, rămân distincte la `fieldsof( T, base )`.
- **Atributele de user** nu se pun pe un alias (`type A as B`), pe proceduri sau pe câmpuri `static`: error 360.
- **Un tablou se parcurge cu paranteze goale**, `for each e in fieldof( x, f )( )`, ca `for each e in x.camp( )`, de la
  1.20.18. Fără ele e error 73, ca la `x.camp`.

Măsurat pe copii ale depozitelor, 2026-12-26. `IniLoadInto` și `IniStore` au fost scrise pe o copie a lui IniFilesKit;
depozitele nu s-au schimbat.

- **Nimic nu se schimbă în codul de azi.** 1079 de surse `.bas`, compilate cu 1.20.16 și 1.20.17 (gas64), dau aceleași mesaje; la cele 692
  care se compilează singure asm-ul e identic, în afară de numărul versiunii. Informația de depanare (`-g`) e aceeași.
- **Acceptarea:** `NPSEbmxViewer/ViewerSettings`, trecut pe atribute, dă aceleași valori citite și același ini, octet cu
  octet, pe 1500 de fișiere (lipsă, parțiale, cu valori greșite, chei repetate, UTF-16, UTF-8, ANSI, CRLF, LF, CR), pe 64
  și pe 32 de biți. Testele lui de setări trec. Fișierele sunt generate: pe acest PC nu există un ini real.
- **Două aplicații nemigrate, simulate:** `PlateMarks` (intervale, culori) și `NPSFbViewer`, fiecare trecută întâi de mână pe
  IniFilesKit, apoi pe atribute. Între cele două forme: aceleași valori și același ini, pe câte 800 de fișiere.

  | Rânduri, `.bi` + `.bas` | Azi | IniFilesKit, de mână | IniFilesKit, cu atribute |
  |---|---:|---:|---:|
  | `NPSEbmxViewer` | — | 287 | 263 (-24) |
  | `PlateMarks` | 379 | 291 (-88) | 250 (-41) |
  | `NPSFbViewer` | 231 | 146 (-85) | 117 (-29) |

- **Câștigul în rânduri e mic.** Cele trei pierd 94 de rânduri, iar IniFilesKit primește 118, o singură dată. Cea mai mare
  parte din ce se șterge la `PlateMarks` și `NPSFbViewer` vine din trecerea pe IniFilesKit, nu din atribute. Un
  câștig net ar trebui să apară abia cu `PlateMarksF` și `PlateMarksF6H2`, unde lista e la fel de lungă (nesimulate).
- **Ce se câștigă de fapt:** un câmp apare într-un loc, nu în trei. Nu mai poate fi citit și uitat la scriere.
- **Exe:** `NPSEbmxViewer` 1.454.080 → 1.453.056 de octeți; celelalte două, cu 512 octeți mai mici.
- **Timpul de compilare** al fișierului cu setările: `NPSEbmxViewer` 1879 → 1879 ms, `PlateMarks` 1645 → 1726 ms,
  `NPSFbViewer` 1553 → 1615 ms (gcc -O 2).
- `NPSEbmxViewer` întreg s-a compilat doar cu un înlocuitor pentru verificarea licenței, pentru că `NPSLicenta.bi` lipsește
  de pe acest PC. Aplicația nu a fost pornită.

Pentru migrarea aplicațiilor:

- **Atributele stau într-un header mic, separat** (`IniKeys.bi`). `ViewerSettings.bi` e inclus și de fereastră, iar
  IniFilesKit nu se poate include lângă `windows.bi` (sub gcc, declarațiile Win32 se ciocnesc).
- **Aceeași ciocnire** apare între IniFilesKit și `GetModuleFileNameW` declarat în `GuiSettings.bas` și
  `ViewerSettings.bas`; se rezolvă cu `IniExeDir( )`.
- **Opțiunile lui `NPSFbViewer`** sunt câmpurile lui `SnapshotOptions`, un tip din `NPSFb`: atributele trebuie puse acolo.
  Un câmp (`ShellFrameSectionsAsDll`) nu e azi în ini.
- **Rămân scrise de mână:** `Window=l,t,w,h,m`, culorile etichetelor (o cheie cu nume propriu pentru fiecare element) și
  `FromCL`.
- **IniFilesKit citește altfel valorile stricate** decât codul de azi: `12abc` e 12 azi și valoarea implicită după migrare.
  Valorile corecte se citesc la fel (câte 800 de fișiere la fiecare din cele două aplicații).

### Teste și condiția de trecere mai departe

Fiecare etapă: `unit-tests`, `log-tests` și `warning-tests` fără eșecuri noi față de `tests/BASELINE.md`, pe gas64, gcc și
32 de biți, plus testele bibliotecilor Kit. Compilatorul trebuie să se poată recompila cu el însuși.

| Etapă | Teste proprii | Se continuă dacă |
|---|---|---|
| 1 | fiecare poziție permisă și fiecare poziție interzisă; atribut necunoscut; `warnings/` pentru `must_use` pe funcții și `deprecated`; aceleași nume folosite ca variabile; trecere prin `-pp` | bibliotecile dau aceleași avertismente ca înainte |
| 2 | enum gol, cu valori repetate, în namespace, în TYPE; `static if` cu ramura moartă necompilabilă; imbricat în generic, lambda și `for` normal; erori în corp, fără blocaj la replay | `LogLevelName` și `NPSErrorName` trec pe reflection cu aceeași ieșire pentru fiecare valoare |
| 3 | matricea de câmpuri din §5; tip incomplet; câmp fără overload potrivit; câmp `private` din afară | `NPSEbmxViewer` dă același ini, octet cu octet, iar mărimea exe-ului și timpul de compilare se măsoară înainte și după |
| 4 | TYPE cu `static for`, nume duplicate, aceeași mapare în două module | testele OrmKit trec cu ambele forme de mapare, în toate cele 5 configurații |
| 5 | gas64: apelul rămâne; gcc: `__attribute__((noinline))` în C-ul emis; llvm: atributul `noinline` | un caz real în care diferența se măsoară |

Etapa 1 e utilă și singură. Etapa 2 vine înaintea lui `fieldsof` pentru că enum-ul e cel mai răspândit consumator și nu
are complicațiile câmpurilor.

## 10. Întrebări deschise

1. **Reflection la compile-time în loc de metadata la runtime?** Recomand da. Ce se pierde: nu se poate afla
   structura unui tip primit ca `any ptr` la rulare.
2. **Sintaxa `[Nume( ... )]` înaintea declarației?** Recomand da, cu formele vechi de la final păstrate.
3. **Cuvintele:** `static for each` / `static if`, `fieldsof`, `enumof`, `fieldof`, `attrof`, `hasattr`, `issame`. Vreunul
   de schimbat?
4. **Atribut necunoscut = eroare?** Recomand da.
5. **Cât se face acum?** Recomand etapele 1–3, cu oprire după fiecare dacă nu trece condiția.
6. **Ordinea față de restul:** defectul cu genericul care ascunde overload-ul (§6) e deja reparat în `main`.
   Trecerea celor șapte aplicații pe IniFilesKit se poate face oricând, dar etapa 3 le folosește doar după ea.

## 11. Sonde

**`[` e liber.** Eroare 3, 14 sau 59, după poziție, pentru: `[Table( "x" )]` înaintea unui TYPE sau SUB, `[Column( "x" )]`
înaintea unui câmp și după `:`, `[Text( "x" )]` în ENUM, `[In]` la un parametru, `[0] = 5` în `with`. `static for each` și
`static if` dau error 4.

**`must_use` pe o funcție** (`function F1( ) as long must_use`): error 3.

**Genericul ascunde overload-ul normal** (înainte de `920e2b3`):

```basic
type U
	as long a
end type
function J overload ( byval x as longint ) as string
	return "longint"
end function
function J overload ( byref x as const string ) as string
	return "string"
end function
dim as longint n = 3 : dim as string t = "a"
print J( n ), J( t )                    '' longint   string
function J( of T )( byref x as const T ) as string
	return "generic"
end function
dim as U k
print J( n ), J( t ), J( k )            '' generic   generic   generic
```

Așteptat pe ultimul rând: `longint  string  generic`. Cu genericul declarat primul, `J( k )` dă error 58 în loc să
aleagă genericul.

**Cum s-a numărat.** Enum: funcții care întorc text și au cel puțin 3 rânduri `case IDENT : return "..."`; coincidența
ignoră majusculele și `_`. Funcțiile scrise pe mai multe rânduri sau cu tabele nu sunt prinse, deci cifra e un minim.
Setări: rândurile care citesc sau scriu chei în corpul lui `*SettingsLoad` și `*SettingsSave`.
